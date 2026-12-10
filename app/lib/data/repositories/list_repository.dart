import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../db/app_database.dart';
import 'json_records.dart';
import 'photo_repository.dart';
import 'repository_base.dart';

/// What [ListRepository.setSeasonCount] did, for Undo: the seasons it
/// deleted (with their delete times) and the progress before, if it moved.
typedef SeasonCountChange = ({
  List<(int, DateTime)> removed,
  Progress? progress,
});

/// Reads and writes the Lists tab: lists, their items, seasons and episodes
/// ([ListPart]) and the episodes watched per day ([WatchLog]).
///
/// Each row keeps its record as JSON (`data`); a save merges into what's
/// stored, so fields from a newer app version survive. Every write lands in
/// the sync outbox through the database triggers.
class ListRepository extends RepositoryBase with JsonRecords {
  ListRepository(super.db, {required super.deviceId, super.clock})
    : photos = PhotoRepository(db, clock: clock);

  /// This device's photo cache and outbox.
  final PhotoRepository photos;

  // ----------------------------------------------------------- reading

  Stream<List<TaskList>> watchLists() =>
      (db.select(db.taskLists)..where((l) => l.deleted.not())).watch().map(
        (rows) => rows.map(toList).toList()..sort(_bySortOrder),
      );

  /// One-shot reads (also safe inside a transaction, unlike a stream).
  Future<List<TaskList>> getLists() async =>
      (await (db.select(
          db.taskLists,
        )..where((l) => l.deleted.not())).get()).map(toList).toList()
        ..sort(_bySortOrder);

  Future<List<ListItem>> _getItems([String? listId]) async =>
      (await _liveItems(listId: listId).get())..sort(_itemOrder);

  /// Live items (optionally one [id], or those of [listId]). An item
  /// counts only while it and its list do: deleting a list tombstones the
  /// items this device knows, and one another device added meanwhile
  /// arrives later, live; this keeps it out everywhere (no reminder, stats
  /// or search) without writing anything.
  Selectable<ListItem> _liveItems({String? id, String? listId}) => db
      .customSelect(
        'SELECT i.* FROM list_items i '
        'JOIN task_lists l ON l.id = i.list_id AND l.deleted = 0 '
        'WHERE i.deleted = 0'
        '${id == null ? '' : ' AND i.id = ?'}'
        '${listId == null ? '' : ' AND i.list_id = ?'}',
        variables: [
          if (id != null) Variable.withString(id),
          if (listId != null) Variable.withString(listId),
        ],
        readsFrom: {db.listItems, db.taskLists},
      )
      .asyncMap((row) async => toItem(await db.listItems.mapFromRow(row)));

  Stream<List<ListItem>> watchItems(String listId) =>
      _liveItems(listId: listId)
          .watch()
          .map((items) => items..sort(_itemOrder));

  Stream<List<ListItem>> watchAllItems() =>
      _liveItems().watch().map((items) => items..sort(_itemOrder));

  /// The item, or null if it, or its list, doesn't exist or is deleted.
  Future<ListItem?> getItem(String id) => _liveItems(id: id).getSingleOrNull();

  Stream<ListItem?> watchItem(String id) =>
      _liveItems(id: id).watchSingleOrNull();

  /// Seasons first, then episodes, in order.
  Stream<List<ListPart>> watchParts(String itemId) =>
      (db.select(
        db.listParts,
      )..where((p) => p.itemId.equals(itemId) & p.deleted.not())).watch().map(
        (rows) => rows.map(toPart).toList()
          ..sort((a, b) {
            final bySeason = a.season.compareTo(b.season);
            if (bySeason != 0) return bySeason;
            return (a.episode ?? -1).compareTo(b.episode ?? -1);
          }),
      );

  Stream<List<WatchLog>> watchLogs() =>
      (db.select(db.watchLogs)..where((l) => l.deleted.not())).watch().map(
        (rows) => rows.map(toLog).toList(),
      );

  /// Items whose title contains [query], ignoring case, in every list.
  Stream<List<ListItem>> search(String query) {
    final needle = query.trim().toLowerCase();
    if (needle.isEmpty) return Stream.value(const []);
    return watchAllItems().map(
      (items) => [
        for (final item in items)
          if (item.title.toLowerCase().contains(needle)) item,
      ],
    );
  }

  /// [statsFor] over everything, again whenever lists change.
  Stream<ListStats> watchStats() => db
      .customSelect(
        'SELECT 1',
        readsFrom: {db.taskLists, db.listItems, db.watchLogs},
      )
      .watch()
      .asyncMap((_) => _stats());

  Future<ListStats> _stats() async {
    final today = this.today();
    return statsFor(
      lists: await getLists(),
      items: await _getItems(),
      logs: (await (db.select(
        db.watchLogs,
      )..where((l) => l.deleted.not())).get()).map(toLog).toList(),
      month: LocalDate(today.year, today.month, 1),
    );
  }

  // ----------------------------------------------------------- lists

  Future<TaskList> createList(String name, ListType type, int colorValue) =>
      db.transaction(() async {
        final lists = await getLists();
        final list = TaskList(
          id: newId(),
          name: Task.validateTitle(name),
          type: type,
          colorValue: colorValue,
          sortOrder: lists.isEmpty ? 0 : lists.last.sortOrder + 1,
          updatedAt: now(),
          updatedByDevice: deviceId,
        );
        await _put('list', list.toJson());
        return list;
      });

  Future<void> saveList(TaskList list) => _put(
    'list',
    list
        .copyWith(
          name: Task.validateTitle(list.name),
          updatedAt: now(),
          updatedByDevice: () => deviceId,
        )
        .toJson(),
  );

  /// Tombstones the list with everything in it; returns the time to pass
  /// to [restoreList] for Undo.
  Future<DateTime> deleteList(String id) => db.transaction(() async {
    final at = await _deleteTime(
      'SELECT updated_at AS t FROM task_lists WHERE id = ?1 '
      'UNION ALL SELECT updated_at FROM list_items WHERE list_id = ?1 '
      'UNION ALL SELECT p.updated_at FROM list_parts p '
      'JOIN list_items i ON i.id = p.item_id WHERE i.list_id = ?1 '
      'UNION ALL SELECT l.updated_at FROM watch_logs l '
      'JOIN list_items i ON i.id = l.item_id WHERE i.list_id = ?1',
      id,
    );
    await _tombstone(db.taskLists, id, at);
    final items = await (db.select(
      db.listItems,
    )..where((i) => i.listId.equals(id) & i.deleted.not())).get();
    for (final item in items) {
      await _deleteItemWithChildren(item.id, at);
    }
    return at;
  });

  /// Brings back what [deleteList] removed at [deletedAt].
  Future<void> restoreList(String id, DateTime deletedAt) =>
      db.transaction(() async {
        await _revive(db.taskLists, id, deletedAt);
        final items = await (db.select(
          db.listItems,
        )..where((i) => i.listId.equals(id))).get();
        for (final item in items) {
          await _restoreItemWithChildren(item.id, deletedAt);
        }
      });

  // ----------------------------------------------------------- items

  Future<ListItem> addItem(
    String listId,
    String title, {
    ItemStatus status = ItemStatus.planned,
  }) => db.transaction(() async {
    final at = now();
    final item = ListItem(
      id: newId(),
      listId: listId,
      title: Task.validateTitle(title),
      status: status,
      sortOrder: await _nextItemOrder(listId),
      createdAt: at,
      updatedAt: at,
      updatedByDevice: deviceId,
    );
    await _put('listItem', item.toJson());
    return item;
  });

  Future<void> saveItem(ListItem item) => _put(
    'listItem',
    item
        .copyWith(
          title: Task.validateTitle(item.title),
          updatedAt: now(),
          updatedByDevice: () => deviceId,
        )
        .toJson(),
  );

  /// Live items that have a photo.
  Future<List<ListItem>> itemsWithPhotos() async => [
    for (final item in await _getItems())
      if (item.photoId != null) item,
  ];

  /// Gives the item another photo (null: none); a new one must be stored
  /// and queued already. When the new one is waiting to upload, the old one
  /// stays on the server until it's up (and comes back if the server
  /// refuses it); otherwise the old one is deleted now.
  Future<void> setPhoto(String itemId, String? photoId) => db.transaction(
    () async {
      final item = await getItem(itemId);
      if (item == null || item.photoId == photoId) return;
      await saveItem(item.copyWith(photoId: () => photoId));
      final old = item.photoId;
      if (old == null) return;
      // What the old photo replaced itself, if it never got up.
      final oldOp = await photos.pending(old);
      final before = oldOp?.op == PhotoOp.upload.name ? oldOp?.replaces : null;
      final newOp = photoId == null ? null : await photos.pending(photoId);
      if (newOp?.op == PhotoOp.upload.name) {
        await photos.setReplaces(photoId!, before ?? old);
        if (oldOp?.op == PhotoOp.upload.name) {
          await photos.queue(old, PhotoOp.delete);
        }
      } else {
        await photos.queue(old, PhotoOp.delete);
        if (before != null) await photos.queue(before, PhotoOp.delete);
      }
    },
  );

  /// Tombstones the item, its seasons, episodes and logs; returns the time
  /// to pass to [restoreItem] for Undo.
  Future<DateTime> deleteItem(String id) => db.transaction(() async {
    final at = await _deleteTime(
      'SELECT updated_at AS t FROM list_items WHERE id = ?1 '
      'UNION ALL SELECT updated_at FROM list_parts WHERE item_id = ?1 '
      'UNION ALL SELECT updated_at FROM watch_logs WHERE item_id = ?1',
      id,
    );
    await _deleteItemWithChildren(id, at);
    return at;
  });

  Future<void> restoreItem(String id, DateTime deletedAt) =>
      db.transaction(() => _restoreItemWithChildren(id, deletedAt));

  /// Puts the items of [listId] in the order of [ids] (by hand).
  Future<void> reorderItems(String listId, List<String> ids) =>
      db.transaction(() async {
        final items = {for (final i in await _getItems(listId)) i.id: i};
        for (final (index, id) in ids.indexed) {
          final item = items[id];
          if (item != null && item.sortOrder != index) {
            await saveItem(item.copyWith(sortOrder: index));
          }
        }
      });

  /// One more episode watched: progress +1 (a first episode starts season
  /// 1 and the status "watching") and today's count +1.
  Future<void> addEpisode(String itemId) => db.transaction(() async {
    final item = await getItem(itemId);
    if (item == null) return;
    await saveItem(
      item.copyWith(
        season: () => item.season ?? 1,
        episode: () => (item.episode ?? 0) + 1,
        status: item.status == ItemStatus.planned
            ? ItemStatus.watching
            : item.status,
      ),
    );
    final day = today();
    final id = derivedId('watch/$itemId/${day.toIso()}');
    final row = await (db.select(
      db.watchLogs,
    )..where((l) => l.id.equals(id))).getSingleOrNull();
    final before = row == null || row.deleted ? 0 : toLog(row).episodes;
    await _put(
      'watchLog',
      WatchLog(
        id: id,
        itemId: itemId,
        day: day,
        episodes: before + 1,
        updatedAt: now(),
        updatedByDevice: deviceId,
      ).toJson(),
    );
  });

  /// Moves the progress to the next season's start.
  Future<void> nextSeason(String itemId) => db.transaction(() async {
    final item = await getItem(itemId);
    if (item == null) return;
    await saveItem(
      item.copyWith(season: () => (item.season ?? 0) + 1, episode: () => 0),
    );
  });

  // ----------------------------------------------------------- titles

  /// The hidden list that holds every title of [type] (2.0.0): one per
  /// type, with the same id on every device, so two devices adding a title
  /// write one list.
  String shelfId(ListType type) => derivedId('shelf/${type.name}');

  static const _shelfNames = {
    ListType.series: 'Series',
    ListType.anime: 'Anime',
    ListType.films: 'Films',
  };

  static const _shelfColors = {
    ListType.series: 0xFF3F51B5,
    ListType.anime: 0xFFE91E63,
    ListType.films: 0xFF795548,
  };

  /// Makes sure the shelf of [type] exists and is live; its id.
  Future<String> _ensureShelf(ListType type) async {
    final id = shelfId(type);
    final row = await (db.select(
      db.taskLists,
    )..where((l) => l.id.equals(id))).getSingleOrNull();
    if (row != null && !row.deleted) return id;
    await _put(
      'list',
      TaskList(
        id: id,
        name: _shelfNames[type] ?? type.name,
        type: type,
        colorValue: _shelfColors[type] ?? 0xFF607D8B,
        sortOrder: 0,
        updatedAt: now(),
        updatedByDevice: deviceId,
      ).toJson(),
    );
    return id;
  }

  /// A new series, anime or film: its card goes straight on the Lists tab,
  /// with [seasons] seasons of [episodes] episodes each (a film's parts are
  /// the episodes of its one season).
  Future<ListItem> addTitle(
    ListType type,
    String title, {
    int seasons = 0,
    int? episodes,
  }) {
    assert(type.isTitle, 'only series, anime and films are titles');
    return db.transaction(() async {
      final shelf = await _ensureShelf(type);
      final item = await addItem(shelf, title);
      for (var n = 1; n <= seasons; n++) {
        await addSeason(item.id, n, episodeCount: episodes);
      }
      return item;
    });
  }

  /// Sets the status; Completed also marks every episode of every season
  /// watched (`progressAllWatched`).
  Future<void> setStatus(String itemId, ItemStatus status) =>
      db.transaction(() async {
        final item = await getItem(itemId);
        if (item == null) return;
        final all = status == ItemStatus.completed
            ? progressAllWatched(item, await watchParts(itemId).first)
            : null;
        await saveItem(
          item.copyWith(
            status: status,
            season: all == null ? null : () => all.season,
            episode: all == null ? null : () => all.episode,
          ),
        );
      });

  /// Makes a show [count] seasons long: new seasons get the last season's
  /// episode count; seasons past [count] are deleted (as [deleteSeason]),
  /// and progress past them becomes "all watched". Pass the result to
  /// [undoSeasonCount] for Undo.
  Future<SeasonCountChange> setSeasonCount(String itemId, int count) =>
      db.transaction(() async {
        final item = await getItem(itemId);
        final seasons = <int, int?>{
          for (final p in await watchParts(itemId).first)
            if (p.kind == PartKind.season) p.season: p.episodeCount,
        };
        final numbers = seasons.keys.toList()..sort();
        final last = numbers.isEmpty ? null : seasons[numbers.last];
        for (var n = 1; n <= count; n++) {
          if (!seasons.containsKey(n)) {
            await addSeason(itemId, n, episodeCount: last);
          }
        }
        final removed = <(int, DateTime)>[
          for (final n in numbers.where((n) => n > count))
            (n, await deleteSeason(itemId, n)),
        ];
        Progress? before;
        if (item != null && (item.season ?? 0) > count && count > 0) {
          before = (season: item.season!, episode: item.episode ?? 0);
          final kept = (await getItem(itemId))!;
          await saveItem(
            kept.copyWith(
              season: () => count,
              episode: () => seasons[count] ?? last ?? 0,
            ),
          );
        }
        return (removed: removed, progress: before);
      });

  /// Undoes [setSeasonCount]'s deletes (and its progress change).
  Future<void> undoSeasonCount(String itemId, SeasonCountChange change) =>
      db.transaction(() async {
        for (final (season, at) in change.removed) {
          await restoreSeason(itemId, season, at);
        }
        final before = change.progress;
        final item = await getItem(itemId);
        if (before != null && item != null) {
          await saveItem(
            item.copyWith(
              season: () => before.season,
              episode: () => before.episode,
            ),
          );
        }
      });

  /// Turns a watch-later entry into a title of [kind] and starts it.
  Future<void> startWatching(String itemId, ListType kind) =>
      db.transaction(() async {
        final item = await getItem(itemId);
        if (item == null) return;
        final shelf = await _ensureShelf(kind);
        await saveItem(
          item.copyWith(
            listId: shelf,
            kind: () => kind,
            status: ItemStatus.watching,
            sortOrder: await _nextItemOrder(shelf),
          ),
        );
      });

  /// Something not started yet from the watch later list [listId]; null if
  /// there's nothing.
  Future<ListItem?> pickRandom({required String listId, Random? random}) async {
    final candidates = [
      for (final item in await _getItems(listId))
        if (item.status == ItemStatus.planned && !item.done) item,
    ];
    if (candidates.isEmpty) return null;
    return candidates[(random ?? Random()).nextInt(candidates.length)];
  }

  /// The tick of [episode] in [season] was tapped (see
  /// `progressAfterTick`); a show not started yet starts.
  Future<void> tickEpisode(String itemId, int season, int episode) =>
      db.transaction(() async {
        final item = await getItem(itemId);
        if (item == null) return;
        await _setProgress(item, progressAfterTick(item, season, episode));
      });

  /// Every episode of [season] is watched (it needs its episode count).
  Future<void> markSeasonWatched(String itemId, int season) =>
      db.transaction(() async {
        final item = await getItem(itemId);
        if (item == null) return;
        final row =
            await (db.select(db.listParts)
                  ..where((p) => p.id.equals(partId(itemId, season, null))))
                .getSingleOrNull();
        final count = row == null || row.deleted
            ? 0
            : toPart(row).episodeCount ?? 0;
        final next = progressAfterSeason(item, season, count);
        if (next != null) await _setProgress(item, next);
      });

  Future<void> _setProgress(ListItem item, Progress progress) => saveItem(
    item.copyWith(
      season: () => progress.season,
      episode: () => progress.episode,
      status: item.status == ItemStatus.planned
          ? ItemStatus.watching
          : item.status,
    ),
  );

  /// A season with [episodeCount] episodes.
  Future<void> addSeason(String itemId, int season, {int? episodeCount}) =>
      savePart(itemId, season: season, episodeCount: () => episodeCount);

  Future<void> setEpisodeCount(String itemId, int season, int? count) =>
      savePart(itemId, season: season, episodeCount: () => count);

  /// Rates an episode; null clears it (an episode without a rating or a
  /// note isn't kept).
  Future<void> rateEpisode(
    String itemId,
    int season,
    int episode,
    int? rating,
  ) => db.transaction(() async {
    final id = partId(itemId, season, episode);
    final row = await (db.select(
      db.listParts,
    )..where((p) => p.id.equals(id))).getSingleOrNull();
    final notes = row == null || row.deleted ? '' : toPart(row).notes;
    if (rating == null && notes.trim().isEmpty) {
      if (row != null && !row.deleted) await deletePart(id);
      return;
    }
    await savePart(
      itemId,
      season: season,
      episode: episode,
      rating: () => rating,
    );
  });

  // ----------------------------------------------------------- parts

  /// The id of a season (no [episode]) or an episode; the same on every
  /// device, so two devices rating it write one record.
  String partId(String itemId, int season, int? episode) =>
      derivedId('part/$itemId/$season/${episode ?? 'season'}');

  /// Creates or updates a season (no [episode]) or an episode.
  Future<void> savePart(
    String itemId, {
    required int season,
    int? episode,
    int? Function()? rating,
    String? notes,
    String? title,
    int? Function()? episodeCount,
  }) => db.transaction(() async {
    final id = partId(itemId, season, episode);
    final row = await (db.select(
      db.listParts,
    )..where((p) => p.id.equals(id))).getSingleOrNull();
    final current = row == null || row.deleted
        ? ListPart(
            id: id,
            itemId: itemId,
            kind: episode == null ? PartKind.season : PartKind.episode,
            season: season,
            episode: episode,
            updatedAt: now(),
          )
        : toPart(row);
    await _put(
      'listPart',
      current
          .copyWith(
            rating: rating,
            notes: notes,
            title: title,
            episodeCount: episodeCount,
            deleted: false,
            updatedAt: now(),
            updatedByDevice: () => deviceId,
          )
          .toJson(),
    );
  });

  Future<void> deletePart(String id) => _tombstone(db.listParts, id, now());

  static const _ofSeason =
      "item_id = ? AND json_extract(data, '\$.season') = ?";

  /// Tombstones a season's rating and notes and its episodes' (the
  /// progress stays); returns the time to pass to [restoreSeason] for Undo.
  Future<DateTime> deleteSeason(String itemId, int season) =>
      db.transaction(() async {
        final vars = [Variable.withString(itemId), Variable.withInt(season)];
        final at = await deleteTime(
          'SELECT updated_at AS t FROM list_parts WHERE $_ofSeason',
          vars,
        );
        await tombstoneWhere(db.listParts, _ofSeason, vars, at);
        return at;
      });

  Future<void> restoreSeason(String itemId, int season, DateTime deletedAt) =>
      reviveWhere(db.listParts, _ofSeason, [
        Variable.withString(itemId),
        Variable.withInt(season),
      ], deletedAt);

  // ----------------------------------------------------------- rows

  static const _envelope = {'id', 'updatedAt', 'deleted', 'updatedByDevice'};

  /// A row's record: its JSON with the envelope from the columns.
  static Map<String, Object?> recordOf({
    required String data,
    required String id,
    required DateTime updatedAt,
    required bool deleted,
    required String? updatedByDevice,
  }) => {
    ...(jsonDecode(data) as Map).cast<String, Object?>(),
    'id': id,
    'updatedAt': JsonFields.dateTime(updatedAt),
    'deleted': deleted,
    'updatedByDevice': updatedByDevice,
  };

  static String dataOf(Map<String, Object?> record) => jsonEncode({
    for (final MapEntry(:key, :value) in record.entries)
      if (!_envelope.contains(key)) key: value,
  });

  static Map<String, Object?> listJson(TaskListRow r) => recordOf(
    data: r.data,
    id: r.id,
    updatedAt: r.updatedAt,
    deleted: r.deleted,
    updatedByDevice: r.updatedByDevice,
  );

  static Map<String, Object?> itemJson(ListItemRow r) => recordOf(
    data: r.data,
    id: r.id,
    updatedAt: r.updatedAt,
    deleted: r.deleted,
    updatedByDevice: r.updatedByDevice,
  );

  static Map<String, Object?> partJson(ListPartRow r) => recordOf(
    data: r.data,
    id: r.id,
    updatedAt: r.updatedAt,
    deleted: r.deleted,
    updatedByDevice: r.updatedByDevice,
  );

  static Map<String, Object?> logJson(WatchLogRow r) => recordOf(
    data: r.data,
    id: r.id,
    updatedAt: r.updatedAt,
    deleted: r.deleted,
    updatedByDevice: r.updatedByDevice,
  );

  static TaskList toList(TaskListRow r) => TaskList.fromJson(listJson(r));
  static ListItem toItem(ListItemRow r) => ListItem.fromJson(itemJson(r));
  static ListPart toPart(ListPartRow r) => ListPart.fromJson(partJson(r));
  static WatchLog toLog(WatchLogRow r) => WatchLog.fromJson(logJson(r));

  static Insertable<TaskListRow> listCompanion(Map<String, Object?> json) =>
      TaskListsCompanion.insert(
        id: json['id']! as String,
        updatedAt: JsonFields.parseRequiredDateTime(json['updatedAt']),
        deleted: Value(json['deleted'] as bool? ?? false),
        updatedByDevice: Value(json['updatedByDevice'] as String?),
        data: dataOf(json),
      );

  static Insertable<ListItemRow> itemCompanion(Map<String, Object?> json) =>
      ListItemsCompanion.insert(
        id: json['id']! as String,
        listId: json['listId'] as String? ?? '',
        updatedAt: JsonFields.parseRequiredDateTime(json['updatedAt']),
        deleted: Value(json['deleted'] as bool? ?? false),
        updatedByDevice: Value(json['updatedByDevice'] as String?),
        data: dataOf(json),
      );

  static Insertable<ListPartRow> partCompanion(Map<String, Object?> json) =>
      ListPartsCompanion.insert(
        id: json['id']! as String,
        itemId: json['itemId'] as String? ?? '',
        updatedAt: JsonFields.parseRequiredDateTime(json['updatedAt']),
        deleted: Value(json['deleted'] as bool? ?? false),
        updatedByDevice: Value(json['updatedByDevice'] as String?),
        data: dataOf(json),
      );

  static Insertable<WatchLogRow> logCompanion(Map<String, Object?> json) =>
      WatchLogsCompanion.insert(
        id: json['id']! as String,
        itemId: json['itemId'] as String? ?? '',
        updatedAt: JsonFields.parseRequiredDateTime(json['updatedAt']),
        deleted: Value(json['deleted'] as bool? ?? false),
        updatedByDevice: Value(json['updatedByDevice'] as String?),
        data: dataOf(json),
      );

  /// Stores [json] as a record of [type], keeping fields the stored row
  /// has and this version doesn't know.
  Future<void> _put(String type, Map<String, Object?> json) async {
    final table = switch (type) {
      'list' => 'task_lists',
      'listItem' => 'list_items',
      'listPart' => 'list_parts',
      'watchLog' => 'watch_logs',
      _ => throw ArgumentError.value(type, 'type'),
    };
    final stored = await db
        .customSelect(
          'SELECT data FROM $table WHERE id = ?',
          variables: [Variable.withString(json['id']! as String)],
        )
        .getSingleOrNull();
    final merged = {
      if (stored != null)
        ...(jsonDecode(stored.read<String>('data')) as Map)
            .cast<String, Object?>(),
      ...json,
    };
    switch (type) {
      case 'list':
        await db
            .into(db.taskLists)
            .insertOnConflictUpdate(listCompanion(merged));
      case 'listItem':
        await db
            .into(db.listItems)
            .insertOnConflictUpdate(itemCompanion(merged));
      case 'listPart':
        await db
            .into(db.listParts)
            .insertOnConflictUpdate(partCompanion(merged));
      case 'watchLog':
        await db
            .into(db.watchLogs)
            .insertOnConflictUpdate(logCompanion(merged));
    }
  }

  /// The time for a delete of [id]: now, or just after the newest change
  /// [rowsSql] finds (one `t` column), if that is now or later. Undo then
  /// brings back only this delete's tombstones, never one made earlier in
  /// the same millisecond, and the delete wins over those changes in sync.
  Future<DateTime> _deleteTime(String rowsSql, String id) async {
    final row = await db
        .customSelect(
          'SELECT MAX(t) AS newest FROM ($rowsSql)',
          variables: [Variable.withString(id)],
        )
        .getSingle();
    final at = now();
    final newest = row.read<int?>('newest');
    return newest != null && newest >= at.millisecondsSinceEpoch
        ? DateTime.fromMillisecondsSinceEpoch(newest + 1, isUtc: at.isUtc)
        : at;
  }

  Future<void> _tombstone(
    TableInfo<Table, Object?> table,
    String id,
    DateTime at,
  ) => db.customUpdate(
    'UPDATE ${table.actualTableName} SET deleted = 1, updated_at = ?, '
    'updated_by_device = ? WHERE id = ? AND deleted = 0',
    variables: [
      Variable.withInt(at.millisecondsSinceEpoch),
      Variable.withString(deviceId),
      Variable.withString(id),
    ],
    updates: {table},
  );

  /// Undoes a [_tombstone] made at [at] (and only that one).
  Future<void> _revive(
    TableInfo<Table, Object?> table,
    String id,
    DateTime at,
  ) => db.customUpdate(
    'UPDATE ${table.actualTableName} SET deleted = 0, updated_at = ?, '
    'updated_by_device = ? WHERE id = ? AND deleted = 1 AND updated_at = ?',
    variables: [
      // After [at] even when it's ahead of this clock, so Undo wins in sync.
      Variable.withInt(reviveTime(at).millisecondsSinceEpoch),
      Variable.withString(deviceId),
      Variable.withString(id),
      Variable.withInt(at.millisecondsSinceEpoch),
    ],
    updates: {table},
  );

  /// How long a deleted item's photo stays on the server, for Undo.
  static const photoKeptAfterDelete = Duration(minutes: 10);

  Future<void> _deleteItemWithChildren(String id, DateTime at) async {
    // Read the row itself: a list being deleted is already gone.
    final row = await (db.select(
      db.listItems,
    )..where((i) => i.id.equals(id))).getSingleOrNull();
    final photo = row == null || row.deleted ? null : toItem(row).photoId;
    if (photo != null) {
      // A photo still waiting to upload keeps what it replaces (for Undo),
      // and that one goes too.
      final op = await photos.pending(photo);
      final replaces = op?.op == PhotoOp.upload.name ? op?.replaces : null;
      final later = at.add(photoKeptAfterDelete);
      await photos.queue(
        photo,
        PhotoOp.delete,
        notBefore: later,
        replaces: replaces,
      );
      if (replaces != null) {
        await photos.queue(replaces, PhotoOp.delete, notBefore: later);
      }
    }
    await _tombstone(db.listItems, id, at);
    for (final table in <TableInfo<Table, Object?>>[
      db.listParts,
      db.watchLogs,
    ]) {
      await db.customUpdate(
        'UPDATE ${table.actualTableName} SET deleted = 1, updated_at = ?, '
        'updated_by_device = ? WHERE item_id = ? AND deleted = 0',
        variables: [
          Variable.withInt(at.millisecondsSinceEpoch),
          Variable.withString(deviceId),
          Variable.withString(id),
        ],
        updates: {table},
      );
    }
  }

  Future<void> _restoreItemWithChildren(String id, DateTime at) async {
    await _revive(db.listItems, id, at);
    if ((await getItem(id))?.photoId case final photo?) {
      final cancelled = await photos.cancelDelete(photo);
      final copy = await photos.cached(photo);
      if (cancelled != null) {
        // Its delete was still waiting. If it never got up, it goes up
        // now, still replacing what it replaced.
        if (cancelled.replaces case final replaced?) {
          await photos.cancelDelete(replaced);
        }
        if (copy != null && copy.sealedKey == null) {
          await photos.queue(
            photo,
            PhotoOp.upload,
            replaces: cancelled.replaces,
          );
        }
      } else if (copy != null && await photos.pending(photo) == null) {
        // The delete ran: this device uploads its copy again.
        await photos.queue(photo, PhotoOp.upload);
      }
    }
    for (final table in <TableInfo<Table, Object?>>[
      db.listParts,
      db.watchLogs,
    ]) {
      await db.customUpdate(
        'UPDATE ${table.actualTableName} SET deleted = 0, updated_at = ?, '
        'updated_by_device = ? WHERE item_id = ? AND deleted = 1 '
        'AND updated_at = ?',
        variables: [
          Variable.withInt(now().millisecondsSinceEpoch),
          Variable.withString(deviceId),
          Variable.withString(id),
          Variable.withInt(at.millisecondsSinceEpoch),
        ],
        updates: {table},
      );
    }
  }

  Future<int> _nextItemOrder(String listId) async {
    final items = await _getItems(listId);
    return items.isEmpty ? 0 : items.map((i) => i.sortOrder).reduce(max) + 1;
  }

  static int _bySortOrder(TaskList a, TaskList b) {
    final byOrder = a.sortOrder.compareTo(b.sortOrder);
    return byOrder != 0 ? byOrder : a.id.compareTo(b.id);
  }

  static int _itemOrder(ListItem a, ListItem b) {
    final byOrder = a.sortOrder.compareTo(b.sortOrder);
    return byOrder != 0 ? byOrder : a.createdAt.compareTo(b.createdAt);
  }
}
