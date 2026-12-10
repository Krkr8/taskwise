import 'package:drift/drift.dart' show Variable;

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:taskwise/data/db/app_database.dart';
import 'package:taskwise/data/repositories/list_repository.dart';
import 'package:taskwise/sync/record_codec.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import 'test_db.dart';

void main() {
  late AppDatabase db;
  late FakeClock clock;
  late ListRepository lists;

  setUp(() {
    db = openTestDatabase();
    clock = FakeClock(DateTime(2026, 12, 9, 20));
    lists = ListRepository(db, deviceId: 'dev', clock: clock.call);
  });
  tearDown(() => db.close());

  Future<List<(String, String)>> outbox() async => [
    for (final row in await db.select(db.syncOutbox).get())
      (row.recordType, row.recordId),
  ];

  test('lists come back in their order, and are queued for sync', () async {
    final b = await lists.createList('Films', ListType.films, 0xFF0000FF);
    final a = await lists.createList('Anime', ListType.anime, 0xFF00FF00);
    expect(a.sortOrder, greaterThan(b.sortOrder));
    final shown = await lists.watchLists().first;
    expect(shown.map((l) => l.name), ['Films', 'Anime']);
    expect(await outbox(), containsAll([('list', a.id), ('list', b.id)]));
  });

  test('items of a list, with their fields', () async {
    final list = await lists.createList('Anime', ListType.anime, 1);
    final item = await lists.addItem(list.id, '  Frieren ');
    expect(item.title, 'Frieren');
    await lists.saveItem(item.copyWith(rating: () => 9, whereToWatch: 'TV'));
    final shown = await lists.watchItems(list.id).first;
    expect(shown.single.rating, 9);
    expect(shown.single.whereToWatch, 'TV');
    expect(shown.single.updatedByDevice, 'dev');
    expect(await outbox(), contains(('listItem', item.id)));
  });

  test('+1 episode moves the progress and counts today', () async {
    final list = await lists.createList('Anime', ListType.anime, 1);
    final item = await lists.addItem(list.id, 'Frieren');
    await lists.addEpisode(item.id);
    clock.advance(const Duration(minutes: 30));
    await lists.addEpisode(item.id);
    final after = await lists.getItem(item.id);
    expect(after!.season, 1);
    expect(after.episode, 2);
    expect(after.status, ItemStatus.watching);
    final logs = await lists.watchLogs().first;
    expect(logs, hasLength(1));
    expect(logs.single.day, LocalDate(2026, 12, 9));
    expect(logs.single.episodes, 2);
    // Tomorrow is a new log.
    clock.advance(const Duration(hours: 5));
    await lists.addEpisode(item.id);
    expect(await lists.watchLogs().first, hasLength(2));
  });

  test('the next season starts at episode 0', () async {
    final list = await lists.createList('Series', ListType.series, 1);
    final item = await lists.addItem(list.id, 'Dark');
    await lists.addEpisode(item.id);
    await lists.nextSeason(item.id);
    final after = await lists.getItem(item.id);
    expect((after!.season, after.episode), (2, 0));
  });

  test(
    'rating an episode twice keeps one record; two devices agree on it',
    () async {
      final list = await lists.createList('Series', ListType.series, 1);
      final item = await lists.addItem(list.id, 'Dark');
      await lists.savePart(item.id, season: 1, episode: 3, rating: () => 7);
      await lists.savePart(item.id, season: 1, episode: 3, notes: 'Wow');
      await lists.savePart(item.id, season: 1, rating: () => 8);
      final parts = await lists.watchParts(item.id).first;
      expect(parts, hasLength(2));
      final episode = parts.firstWhere((p) => p.kind == PartKind.episode);
      expect((episode.rating, episode.notes), (7, 'Wow'));
      expect(parts.firstWhere((p) => p.kind == PartKind.season).rating, 8);
      final other = ListRepository(db, deviceId: 'other', clock: clock.call);
      expect(other.partId(item.id, 1, 3), episode.id);
    },
  );

  test(
    'deleting a list removes everything in it, and Undo brings it back',
    () async {
      final list = await lists.createList('Series', ListType.series, 1);
      final keep = await lists.createList('Films', ListType.films, 1);
      final item = await lists.addItem(list.id, 'Dark');
      final film = await lists.addItem(keep.id, 'Dune');
      await lists.addEpisode(item.id);
      await lists.savePart(item.id, season: 1, rating: () => 8);
      clock.advance();
      final deletedAt = await lists.deleteList(list.id);
      expect((await lists.watchLists().first).map((l) => l.id), [keep.id]);
      expect(await lists.watchAllItems().first, [
        isA<ListItem>().having((i) => i.id, 'id', film.id),
      ]);
      expect(await lists.watchParts(item.id).first, isEmpty);
      expect(await lists.watchLogs().first, isEmpty);

      clock.advance();
      await lists.restoreList(list.id, deletedAt);
      expect(await lists.watchLists().first, hasLength(2));
      expect(await lists.watchItems(list.id).first, hasLength(1));
      expect(await lists.watchParts(item.id).first, hasLength(1));
      expect(await lists.watchLogs().first, hasLength(1));
    },
  );

  test('Undo of an item doesn\'t bring back a part deleted earlier', () async {
    final list = await lists.createList('Series', ListType.series, 1);
    final item = await lists.addItem(list.id, 'Dark');
    await lists.savePart(item.id, season: 1, rating: () => 8);
    await lists.savePart(item.id, season: 2, rating: () => 6);
    clock.advance();
    await lists.deletePart(lists.partId(item.id, 2, null));
    clock.advance();
    final at = await lists.deleteItem(item.id);
    await lists.restoreItem(item.id, at);
    final parts = await lists.watchParts(item.id).first;
    expect(parts.map((p) => p.season), [1]);
  });

  test('Undo of a list doesn\'t bring back an item deleted in the same '
      'millisecond', () async {
    final list = await lists.createList('Films', ListType.films, 1);
    final gone = await lists.addItem(list.id, 'Dune');
    final kept = await lists.addItem(list.id, 'Heat');
    await lists.deleteItem(gone.id); // The clock doesn't move.
    final at = await lists.deleteList(list.id);
    await lists.restoreList(list.id, at);
    final items = await lists.watchItems(list.id).first;
    expect(items.map((i) => i.id), [kept.id]);
  });

  test('Undo of a list wins over its own delete in sync when another '
      'device stamped an item ahead of this clock', () async {
    final list = await lists.createList('Films', ListType.films, 1);
    final item = await lists.addItem(list.id, 'Heat');
    await db.customUpdate(
      'UPDATE list_items SET updated_at = ? WHERE id = ?',
      variables: [
        Variable.withInt(
          clock().add(const Duration(minutes: 2)).millisecondsSinceEpoch,
        ),
        Variable.withString(item.id),
      ],
    );
    final at = await lists.deleteList(list.id);
    await lists.restoreList(list.id, at);
    final revived = (await lists.watchItems(list.id).first).single;
    expect(revived.updatedAt.isAfter(at), isTrue);
  });

  test('Undo of an item doesn\'t bring back a part deleted in the same '
      'millisecond', () async {
    final list = await lists.createList('Series', ListType.series, 1);
    final item = await lists.addItem(list.id, 'Dark');
    await lists.savePart(item.id, season: 1, rating: () => 8);
    await lists.savePart(item.id, season: 2, rating: () => 6);
    await lists.deletePart(lists.partId(item.id, 2, null));
    final at = await lists.deleteItem(item.id);
    await lists.restoreItem(item.id, at);
    final parts = await lists.watchParts(item.id).first;
    expect(parts.map((p) => p.season), [1]);
  });

  test('deleting a season removes it and its episodes, keeps the rest and '
      'the progress; Undo brings them back', () async {
    final list = await lists.createList('Series', ListType.series, 1);
    final item = await lists.addItem(list.id, 'Dark');
    await lists.addEpisode(item.id);
    await lists.savePart(item.id, season: 1, rating: () => 8);
    await lists.savePart(item.id, season: 1, episode: 3, notes: 'Wow');
    await lists.savePart(item.id, season: 2, rating: () => 6);
    final at = await lists.deleteSeason(item.id, 1);
    final parts = await lists.watchParts(item.id).first;
    expect(parts.map((p) => (p.season, p.episode)), [(2, null)]);
    expect((await lists.getItem(item.id))!.episode, 1);
    await lists.restoreSeason(item.id, 1, at);
    expect(await lists.watchParts(item.id).first, hasLength(3));
  });

  test('a title goes on its type\'s shelf, the same on every device', () async {
    final a = await lists.addTitle(ListType.anime, ' Frieren ');
    final b = await lists.addTitle(ListType.anime, 'Dandadan');
    final film = await lists.addTitle(ListType.films, 'Dune');
    expect(a.title, 'Frieren');
    expect(a.listId, b.listId);
    expect(a.listId, lists.shelfId(ListType.anime));
    expect(film.listId, lists.shelfId(ListType.films));
    final shelves = await lists.getLists();
    expect(shelves.map((l) => l.type), [ListType.anime, ListType.films]);
    final other = ListRepository(db, deviceId: 'other', clock: clock.call);
    expect(other.shelfId(ListType.anime), a.listId);
  });

  test('a deleted shelf comes back with the next title', () async {
    final a = await lists.addTitle(ListType.series, 'Dark');
    await lists.deleteList(a.listId);
    final b = await lists.addTitle(ListType.series, 'Severance');
    expect(b.listId, a.listId);
    expect((await lists.getLists()).single.deleted, isFalse);
  });

  test(
    'Start watching moves a watch-later entry to its kind\'s shelf',
    () async {
      final later = await lists.createList('Later', ListType.watchLater, 1);
      final item = await lists.addItem(later.id, 'Frieren');
      await lists.startWatching(item.id, ListType.anime);
      final moved = await lists.getItem(item.id);
      expect(moved!.listId, lists.shelfId(ListType.anime));
      expect(moved.kind, ListType.anime);
      expect(moved.status, ItemStatus.watching);
      expect(await lists.watchItems(later.id).first, isEmpty);
    },
  );

  test('Pick for me picks from one watch later list, not started', () async {
    final later = await lists.createList('Later', ListType.watchLater, 1);
    final other = await lists.createList('Other', ListType.watchLater, 1);
    final a = await lists.addItem(later.id, 'A');
    final b = await lists.addItem(later.id, 'B');
    final seen = await lists.addItem(later.id, 'Seen');
    await lists.saveItem(seen.copyWith(status: ItemStatus.completed));
    await lists.addItem(other.id, 'C');
    final picks = {
      for (var i = 0; i < 40; i++)
        (await lists.pickRandom(listId: later.id, random: Random(i)))?.id,
    };
    expect(picks, {a.id, b.id});
    final empty = await lists.createList('Empty', ListType.watchLater, 1);
    expect(await lists.pickRandom(listId: empty.id), isNull);
  });

  test('ticking an episode moves the progress and starts the show', () async {
    final item = await lists.addTitle(ListType.anime, 'Frieren');
    await lists.tickEpisode(item.id, 1, 7);
    var after = (await lists.getItem(item.id))!;
    expect((after.season, after.episode), (1, 7));
    expect(after.status, ItemStatus.watching);
    await lists.tickEpisode(item.id, 1, 3);
    after = (await lists.getItem(item.id))!;
    expect((after.season, after.episode), (1, 2));
  });

  test('a whole season is marked watched; its episode count is kept', () async {
    final item = await lists.addTitle(ListType.series, 'Dark');
    await lists.addSeason(item.id, 1, episodeCount: 10);
    await lists.setEpisodeCount(item.id, 1, 12);
    final season = (await lists.watchParts(item.id).first).single;
    expect(season.episodeCount, 12);
    await lists.markSeasonWatched(item.id, 1);
    final after = (await lists.getItem(item.id))!;
    expect((after.season, after.episode), (1, 12));
  });

  test('a new title can start with its seasons and episodes', () async {
    final show = await lists.addTitle(
      ListType.series,
      'Dark',
      seasons: 3,
      episodes: 8,
    );
    final parts = await lists.watchParts(show.id).first;
    expect(parts.map((p) => (p.season, p.episodeCount)), [
      (1, 8),
      (2, 8),
      (3, 8),
    ]);
    final film = await lists.addTitle(
      ListType.films,
      'Dune',
      seasons: 1,
      episodes: 3,
    );
    expect((await lists.watchParts(film.id).first).single.episodeCount, 3);
    final bare = await lists.addTitle(ListType.anime, 'Frieren');
    expect(await lists.watchParts(bare.id).first, isEmpty);
  });

  test('Completed marks every episode of every season watched', () async {
    final show = await lists.addTitle(
      ListType.series,
      'Dark',
      seasons: 3,
      episodes: 8,
    );
    await lists.setEpisodeCount(show.id, 3, 6);
    await lists.tickEpisode(show.id, 1, 2);
    await lists.setStatus(show.id, ItemStatus.completed);
    final after = (await lists.getItem(show.id))!;
    expect(after.status, ItemStatus.completed);
    expect((after.season, after.episode), (3, 6));
    // Another status leaves the progress alone.
    await lists.setStatus(show.id, ItemStatus.onHold);
    final held = (await lists.getItem(show.id))!;
    expect((held.status, held.season, held.episode), (ItemStatus.onHold, 3, 6));
  });

  test('the number of seasons grows with the last count and shrinks with '
      'Undo', () async {
    final show = await lists.addTitle(
      ListType.series,
      'Dark',
      seasons: 2,
      episodes: 10,
    );
    await lists.setEpisodeCount(show.id, 2, 8);
    await lists.setSeasonCount(show.id, 4);
    var parts = await lists.watchParts(show.id).first;
    expect(parts.map((p) => (p.season, p.episodeCount)), [
      (1, 10),
      (2, 8),
      (3, 8),
      (4, 8),
    ]);

    await lists.tickEpisode(show.id, 4, 2);
    await lists.rateEpisode(show.id, 3, 1, 9);
    final change = await lists.setSeasonCount(show.id, 2);
    parts = await lists.watchParts(show.id).first;
    expect(parts.map((p) => p.season), [1, 2]);
    // The progress was past the last season left: all of it is watched.
    var item = (await lists.getItem(show.id))!;
    expect((item.season, item.episode), (2, 8));

    await lists.undoSeasonCount(show.id, change);
    parts = await lists.watchParts(show.id).first;
    expect(parts.map((p) => (p.season, p.episode)), [
      (1, null),
      (2, null),
      (3, null),
      (3, 1),
      (4, null),
    ]);
    item = (await lists.getItem(show.id))!;
    expect((item.season, item.episode), (4, 2));
  });

  test('rating an episode, and clearing it, keeps only rated ones', () async {
    final item = await lists.addTitle(ListType.anime, 'Frieren');
    await lists.rateEpisode(item.id, 1, 4, 8);
    var parts = await lists.watchParts(item.id).first;
    expect(parts.single.rating, 8);
    await lists.rateEpisode(item.id, 1, 4, null);
    parts = await lists.watchParts(item.id).first;
    expect(parts, isEmpty);
  });

  test('search finds items in every list, ignoring case', () async {
    final a = await lists.createList('Anime', ListType.anime, 1);
    final f = await lists.createList('Films', ListType.films, 1);
    await lists.addItem(a.id, 'Frieren');
    await lists.addItem(f.id, 'Free Solo');
    final gone = await lists.addItem(f.id, 'Frozen');
    await lists.deleteItem(gone.id);
    final found = await lists.search('FR').first;
    expect(found.map((i) => i.title).toSet(), {'Frieren', 'Free Solo'});
    expect(await lists.search('').first, isEmpty);
  });

  test('fields from a newer app survive an edit here', () async {
    final list = await lists.createList('Anime', ListType.anime, 1);
    final item = await lists.addItem(list.id, 'Frieren');
    final codec = RecordCodec(db);
    await codec.write('listItem', {
      ...item.toJson(),
      'coverTint': 'p1',
      'updatedAt': '2026-12-09T19:00:01.000Z',
    });
    await lists.saveItem(item.copyWith(notes: 'Edited'));
    final stored = await codec.read('listItem', item.id);
    expect(stored!['coverTint'], 'p1');
    expect(stored['notes'], 'Edited');
  });

  test('stats over the lists', () async {
    final anime = await lists.createList('Anime', ListType.anime, 1);
    final item = await lists.addItem(anime.id, 'Frieren');
    await lists.addEpisode(item.id);
    await lists.saveItem(
      (await lists.getItem(item.id))!.copyWith(rating: () => 8),
    );
    final stats = await lists.watchStats().first;
    expect(stats.episodesThisMonth, 1);
    expect(stats.minutesWatched, 24);
    expect(stats.averageRating, 8);
  });

  test('stats update when an episode is added later', () async {
    final anime = await lists.createList('Anime', ListType.anime, 1);
    final item = await lists.addItem(anime.id, 'Frieren');
    final seen = <int>[];
    final sub = lists.watchStats().listen((s) => seen.add(s.episodesThisMonth));
    await pumpEventQueue();
    await lists.addEpisode(item.id);
    await pumpEventQueue(times: 50);
    await sub.cancel();
    expect(seen.last, 1);
  });

  test(
    'lists are the account\'s data: asked about, and removed with it',
    () async {
      final list = await lists.createList('Films', ListType.films, 1);
      final item = await lists.addItem(list.id, 'Dune');
      await lists.addEpisode(item.id);
      await lists.savePart(item.id, season: 1, rating: () => 8);
      expect(await db.hasUserData(), isTrue, reason: 'only lists here');

      await db.deleteSyncedData(deviceId: 'dev');
      expect(await lists.getLists(), isEmpty);
      for (final table in ['list_items', 'list_parts', 'watch_logs']) {
        final rows = await db.customSelect('SELECT id FROM $table').get();
        expect(rows, isEmpty, reason: table);
      }
      expect(await db.hasUserData(), isFalse);
    },
  );

  test(
    'an item that arrives after its list was deleted stays hidden',
    () async {
      // Another device added it offline while this one deleted the list.
      final list = await lists.createList('Anime', ListType.anime, 1);
      final seen = <List<String>>[];
      final sub = lists.watchAllItems().listen(
        (items) => seen.add([for (final i in items) i.title]),
      );
      final early = await lists.addItem(list.id, 'Early');
      await lists.saveItem(
        early.copyWith(
          schedule: () => ContinuingSchedule(
            rule: RecurrenceRule(
              frequency: Frequency.weekly,
              start: LocalDate(2026, 10, 20),
            ).toString(),
            minutes: 1200,
            remind: true,
          ),
        ),
      );
      await pumpEventQueue();
      expect(seen.last, ['Early']);

      // The list's tombstone arrives from the other device, without its
      // children (they reach that device only later).
      await db.customUpdate(
        'UPDATE task_lists SET deleted = 1 WHERE id = ?',
        variables: [Variable.withString(list.id)],
        updates: {db.taskLists},
      );
      final late = ListItem(
        id: 'late',
        listId: list.id,
        title: 'Late',
        createdAt: clock.current,
        updatedAt: clock.current,
      );
      await lists.saveItem(late);
      await pumpEventQueue(times: 50);
      await sub.cancel();

      expect(seen.last, isEmpty, reason: 'no reminder, no stats, no search');
      expect(await lists.getItem(early.id), isNull);
      expect(await lists.getItem('late'), isNull);
      expect(await lists.watchItems(list.id).first, isEmpty);
      expect((await lists.watchStats().first).rated, 0);
    },
  );

  test('items can be put in any order', () async {
    final list = await lists.createList('Films', ListType.films, 1);
    final a = await lists.addItem(list.id, 'A');
    final b = await lists.addItem(list.id, 'B');
    final c = await lists.addItem(list.id, 'C');
    await lists.reorderItems(list.id, [c.id, a.id, b.id]);
    expect((await lists.watchItems(list.id).first).map((i) => i.title), [
      'C',
      'A',
      'B',
    ]);
  });
}
