import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../../../state/providers.dart';
import '../tasks/labels.dart';
import '../theme/tokens.dart';
import 'item_page.dart';
import 'item_photo.dart';
import 'lessons/lesson_labels.dart';
import 'lessons/lessons_page.dart';
import 'list_editor.dart';
import 'list_labels.dart';
import 'list_page.dart';
import 'lists_skin.dart';
import 'new_title_dialog.dart';
import 'rating_stars.dart';

/// Which cards the Lists tab shows.
enum ListsFilter { all, anime, series, films, watchLater }

/// The Lists tab (2.0.0): a card for every series, anime and film, one for
/// each Watch later list and one for Semesters, with filter chips and a
/// search over everything. Shared by every design; the look comes from the
/// [ListsSkin] above it.
class ListsHomePage extends ConsumerStatefulWidget {
  const ListsHomePage({super.key});

  @override
  ConsumerState<ListsHomePage> createState() => _ListsHomePageState();
}

class _ListsHomePageState extends ConsumerState<ListsHomePage> {
  final _search = TextEditingController();
  String _query = '';
  ListsFilter _filter = ListsFilter.all;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final l10n = context.l10n;
    final choice = await showModalBottomSheet<ListType>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (type, label) in [
              (ListType.anime, l10n.listsNewAnime),
              (ListType.series, l10n.listsNewSeries),
              (ListType.films, l10n.listsNewFilm),
              (ListType.watchLater, l10n.listsNewWatchLater),
            ])
              ListTile(
                key: ValueKey('add-${type.name}'),
                leading: Icon(listTypeIcon(type)),
                title: Text(label),
                onTap: () => Navigator.of(sheetContext).pop(type),
              ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    final repo = ref.read(listRepositoryProvider);
    if (choice == ListType.watchLater) {
      final result = await showListEditor(context);
      if (result == null) return;
      await repo.createList(
        result.name,
        ListType.watchLater,
        result.colorValue,
      );
      return;
    }
    final title = await showNewTitleDialog(context, choice);
    if (title == null) return;
    await repo.addTitle(
      choice,
      title.title,
      seasons: title.seasons,
      episodes: title.episodes,
    );
  }

  bool _shows(ListType type) => switch (_filter) {
    ListsFilter.all => true,
    ListsFilter.anime => type == ListType.anime,
    ListsFilter.series => type == ListType.series,
    ListsFilter.films => type == ListType.films,
    ListsFilter.watchLater => type.isWatchLater,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final skin = ListsSkinScope.of(context);
    final lists = ref.watch(listsProvider).value ?? const <TaskList>[];
    final items = ref.watch(allListItemsProvider).value ?? const <ListItem>[];
    final semesterCount = ref.watch(semestersProvider).value?.length ?? 0;
    final listById = {for (final l in lists) l.id: l};
    final counts = <String, int>{};
    for (final item in items) {
      counts[item.listId] = (counts[item.listId] ?? 0) + 1;
    }

    final searching = _query.trim().isNotEmpty;
    final results = searchListItems(items, _query);

    final watchLater = [
      for (final list in lists)
        if (list.type.isWatchLater && _shows(list.type)) list,
    ];
    // The cards, sorted; not needed while search results show.
    final titles = searching
        ? const <({ListItem item, TaskList list})>[]
        : ([
            for (final item in items)
              if (listById[item.listId] case final list?
                  when list.type.isTitle && _shows(list.type))
                (item: item, list: list),
          ]..sort(_byStatusThenTitle));

    final filterLabels = {
      ListsFilter.all: l10n.listsFilterAll,
      ListsFilter.anime: l10n.listTypeAnime,
      ListsFilter.series: l10n.listTypeSeries,
      ListsFilter.films: l10n.listTypeFilms,
      ListsFilter.watchLater: l10n.listTypeWatchLater,
    };

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'lists-add',
        onPressed: _add,
        icon: const Icon(Icons.add),
        label: Text(l10n.listsAddAny),
      ),
      body: SafeArea(
        // The tab's own width (a desktop shell has a rail beside it).
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final cardWidth = width < Breakpoints.compact
                ? double.infinity
                : skin.cardExtent;
            Widget card(Key key, ListCardData data) => SizedBox(
              key: key,
              width: cardWidth,
              child: skin.listCard(context, data),
            );
            final cards = <Widget Function()>[
              if (_filter == ListsFilter.all)
                () => card(const ValueKey('lessons-card'), (
                  name: l10n.lessonsTitle,
                  colorValue: lessonsCardColor,
                  typeLabel: l10n.lessonsCardType,
                  icon: lessonsIcon,
                  countLabel: l10n.lessonsSemesterCount(semesterCount),
                  onTap: () =>
                      pushListsPage<void>(context, const LessonsPage()),
                )),
              for (final list in watchLater)
                () => card(ValueKey('list-${list.id}'), (
                  name: list.name,
                  colorValue: list.colorValue,
                  typeLabel: l10n.listTypeWatchLater,
                  icon: listTypeIcon(ListType.watchLater),
                  countLabel: l10n.listsItemCount(counts[list.id] ?? 0),
                  onTap: () =>
                      pushListsPage<void>(context, ListPage(listId: list.id)),
                )),
              for (final (:item, :list) in titles)
                () => card(ValueKey('title-${item.id}'), (
                  name: item.title,
                  colorValue: list.colorValue,
                  typeLabel: l10n.listTypeName(list.type),
                  icon: listTypeIcon(list.type),
                  countLabel: [
                    l10n.itemSubtitle(item, list.type),
                    if (item.rating case final r?)
                      '★ ${RatingStars.starsText(r)}',
                  ].join(' · '),
                  onTap: () =>
                      pushListsPage<void>(context, ItemPage(itemId: item.id)),
                )),
            ];
            final padding = centeredPadding(
              width,
              const EdgeInsets.fromLTRB(Spacing.lg, Spacing.lg, Spacing.lg, 96),
            );
            // Cards side by side, as many as fit; built only when they
            // scroll into view (hundreds of titles).
            final room = width - padding.horizontal;
            final perRow = cardWidth.isInfinite
                ? 1
                : math.max(
                    1,
                    ((room + Spacing.md) / (cardWidth + Spacing.md)).floor(),
                  );
            Widget cardRow(int row) {
              final first = row * perRow;
              final last = math.min(first + perRow, cards.length);
              final Widget content = perRow == 1
                  ? Align(
                      alignment: AlignmentDirectional.topStart,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: room),
                        child: cards[first](),
                      ),
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (var i = first; i < last; i++) ...[
                          if (i > first) const SizedBox(width: Spacing.md),
                          cards[i](),
                        ],
                      ],
                    );
              return row == 0
                  ? content
                  : Padding(
                      padding: const EdgeInsets.only(top: Spacing.md),
                      child: content,
                    );
            }

            final rows = <Widget Function()>[
              () => skin.pageTitle(context, l10n.navLists),
              () => const SizedBox(height: Spacing.md),
              () => TextField(
                controller: _search,
                decoration: InputDecoration(
                  labelText: l10n.listsSearchHint,
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: searching
                      ? IconButton(
                          tooltip: l10n.close,
                          icon: const Icon(Icons.close),
                          onPressed: () => setState(() {
                            _search.clear();
                            _query = '';
                          }),
                        )
                      : null,
                ),
                onChanged: (text) => setState(() => _query = text),
              ),
              () => const SizedBox(height: Spacing.md),
              if (searching) ...[
                if (results.isEmpty)
                  () => skin.emptyState(
                    context,
                    icon: Icons.search_off,
                    text: l10n.listsNoResults,
                  ),
                for (final item in results)
                  () => skin.itemRow(context, (
                    title: item.title,
                    done: item.done,
                    favourite: item.favourite,
                    subtitle: switch (listById[item.listId]) {
                      final list? when list.type.isTitle => l10n.listTypeName(
                        list.type,
                      ),
                      final list? => list.name,
                      null => '',
                    },
                    leading: switch (item.photoId) {
                      final String photo => ItemPhotoThumb(photoId: photo),
                      null => Icon(
                        listTypeIcon(
                          listById[item.listId]?.type ?? ListType.watchLater,
                        ),
                      ),
                    },
                    trailing: null,
                    rating: null,
                    onTap: () =>
                        pushListsPage<void>(context, ItemPage(itemId: item.id)),
                  )),
              ] else ...[
                () => SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final f in ListsFilter.values)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(
                            end: Spacing.sm,
                          ),
                          child: ChoiceChip(
                            key: ValueKey('lists-filter-${f.name}'),
                            label: Text(filterLabels[f]!),
                            selected: _filter == f,
                            onSelected: (_) => setState(() => _filter = f),
                          ),
                        ),
                    ],
                  ),
                ),
                () => const SizedBox(height: Spacing.md),
                for (var row = 0; row * perRow < cards.length; row++)
                  () => cardRow(row),
                if (titles.isEmpty && watchLater.isEmpty) ...[
                  () => const SizedBox(height: Spacing.md),
                  () => skin.emptyState(
                    context,
                    icon: Icons.playlist_add_rounded,
                    text: l10n.listsEmpty,
                  ),
                ],
              ],
            ];
            return ListView.builder(
              padding: padding,
              itemCount: rows.length,
              itemBuilder: (context, index) => rows[index](),
            );
          },
        ),
      ),
    );
  }
}

const _statusOrder = [
  ItemStatus.watching,
  ItemStatus.planned,
  ItemStatus.onHold,
  ItemStatus.completed,
  ItemStatus.dropped,
];

int _byStatusThenTitle(
  ({ListItem item, TaskList list}) a,
  ({ListItem item, TaskList list}) b,
) {
  final byStatus = _statusOrder
      .indexOf(a.item.status)
      .compareTo(_statusOrder.indexOf(b.item.status));
  if (byStatus != 0) return byStatus;
  return a.item.title.toLowerCase().compareTo(b.item.title.toLowerCase());
}

/// "Pick for me": a random entry of the watch later list [listId] not
/// started yet, with Another and Open.
Future<void> showPickDialog(
  BuildContext context,
  WidgetRef ref,
  String listId,
) async {
  final l10n = context.l10n;
  final repo = ref.read(listRepositoryProvider);
  final lists = {
    for (final l in ref.read(listsProvider).value ?? const <TaskList>[])
      l.id: l,
  };
  var pick = await repo.pickRandom(listId: listId);
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setState) {
        final item = pick;
        return AlertDialog(
          title: Text(l10n.listsPick),
          content: item == null
              ? Text(l10n.listsPickNothing)
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: Theme.of(dialogContext).textTheme.headlineSmall,
                    ),
                    if (lists[item.listId] case final list?) Text(list.name),
                  ],
                ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(l10n.close),
            ),
            if (item != null) ...[
              TextButton(
                onPressed: () async {
                  final next = await repo.pickRandom(listId: listId);
                  setState(() => pick = next);
                },
                child: Text(l10n.listsPickAnother),
              ),
              FilledButton(
                onPressed: () {
                  Navigator.of(dialogContext).pop();
                  pushListsPage<void>(context, ItemPage(itemId: item.id));
                },
                child: Text(l10n.listsOpen),
              ),
            ],
          ],
        );
      },
    ),
  );
}
