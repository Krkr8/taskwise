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

/// The Lists tab: the person's lists, the month's stats, a search over
/// every list and "Pick something for me". Shared by every design; the look
/// comes from the [ListsSkin] above it.
class ListsHomePage extends ConsumerStatefulWidget {
  const ListsHomePage({super.key});

  @override
  ConsumerState<ListsHomePage> createState() => _ListsHomePageState();
}

class _ListsHomePageState extends ConsumerState<ListsHomePage> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _addList() async {
    final result = await showListEditor(context);
    if (result == null) return;
    await ref
        .read(listRepositoryProvider)
        .createList(result.name, result.type, result.colorValue);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final skin = ListsSkinScope.of(context);
    final lists = ref.watch(listsProvider).value ?? const <TaskList>[];
    final items = ref.watch(allListItemsProvider).value ?? const <ListItem>[];
    final stats = ref.watch(listStatsProvider).value;
    final semesterCount = ref.watch(semestersProvider).value?.length ?? 0;
    final counts = <String, int>{};
    for (final item in items) {
      counts[item.listId] = (counts[item.listId] ?? 0) + 1;
    }

    final searching = _query.trim().isNotEmpty;
    final results = searching
        ? ref.watch(listSearchProvider(_query)).value ?? const <ListItem>[]
        : const <ListItem>[];
    final listById = {for (final l in lists) l.id: l};

    String hours(int minutes) {
      if (minutes == 0) return '0';
      final h = minutes / 60;
      return h >= 10 ? '${h.round()}' : h.toStringAsFixed(1);
    }

    final statTiles = [
      (
        'stat-episodes',
        l10n.listsStatsEpisodes,
        '${stats?.episodesThisMonth ?? 0}',
      ),
      ('stat-hours', l10n.listsStatsHours, hours(stats?.minutesWatched ?? 0)),
      (
        'stat-rating',
        l10n.listsStatsRating,
        stats?.averageRating == null
            ? l10n.listsStatsNone
            : '${(stats!.averageRating! / 2).toStringAsFixed(1)} ★',
      ),
    ];

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'lists-add',
        onPressed: _addList,
        icon: const Icon(Icons.add),
        label: Text(l10n.listsAdd),
      ),
      body: SafeArea(
        // The tab's own width (a desktop shell has a rail beside it).
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            return ListView(
              padding: centeredPadding(
                width,
                const EdgeInsets.fromLTRB(
                  Spacing.lg,
                  Spacing.lg,
                  Spacing.lg,
                  96,
                ),
              ),
              children: [
                skin.pageTitle(context, l10n.navLists),
                const SizedBox(height: Spacing.md),
                TextField(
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
                const SizedBox(height: Spacing.md),
                if (searching) ...[
                  if (results.isEmpty)
                    skin.emptyState(
                      context,
                      icon: Icons.search_off,
                      text: l10n.listsNoResults,
                    ),
                  for (final item in results)
                    skin.itemRow(context, (
                      title: item.title,
                      done: item.done,
                      favourite: item.favourite,
                      subtitle: listById[item.listId]?.name ?? '',
                      leading: switch (item.photoId) {
                        final String photo => ItemPhotoThumb(photoId: photo),
                        null => Icon(
                          listTypeIcon(
                            listById[item.listId]?.type ?? ListType.custom,
                          ),
                        ),
                      },
                      trailing: null,
                      rating: null,
                      onTap: () => pushListsPage<void>(
                        context,
                        ItemPage(itemId: item.id),
                      ),
                    )),
                ] else ...[
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (i, (key, label, value))
                            in statTiles.indexed) ...[
                          if (i > 0) const SizedBox(width: Spacing.sm),
                          Expanded(
                            child: KeyedSubtree(
                              key: ValueKey(key),
                              child: skin.statTile(
                                context,
                                label: label,
                                value: value,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: Spacing.md),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: OutlinedButton.icon(
                      onPressed: () => showPickDialog(context, ref),
                      icon: const Icon(Icons.casino_outlined),
                      label: Text(l10n.listsPick),
                    ),
                  ),
                  const SizedBox(height: Spacing.md),
                  Wrap(
                    spacing: Spacing.md,
                    runSpacing: Spacing.md,
                    children: [
                      SizedBox(
                        key: const ValueKey('lessons-card'),
                        width: width < Breakpoints.compact
                            ? double.infinity
                            : skin.cardExtent,
                        child: skin.listCard(context, (
                          name: l10n.lessonsTitle,
                          colorValue: lessonsCardColor,
                          typeLabel: l10n.lessonsCardType,
                          icon: lessonsIcon,
                          countLabel: l10n.lessonsSemesterCount(semesterCount),
                          onTap: () =>
                              pushListsPage<void>(context, const LessonsPage()),
                        )),
                      ),
                      for (final list in lists)
                        SizedBox(
                          width: width < Breakpoints.compact
                              ? double.infinity
                              : skin.cardExtent,
                          child: skin.listCard(context, (
                            name: list.name,
                            colorValue: list.colorValue,
                            typeLabel: l10n.listTypeName(list.type),
                            icon: listTypeIcon(list.type),
                            countLabel: l10n.listsItemCount(
                              counts[list.id] ?? 0,
                            ),
                            onTap: () => pushListsPage<void>(
                              context,
                              ListPage(listId: list.id),
                            ),
                          )),
                        ),
                    ],
                  ),
                  if (lists.isEmpty) ...[
                    const SizedBox(height: Spacing.md),
                    skin.emptyState(
                      context,
                      icon: Icons.playlist_add_rounded,
                      text: l10n.listsEmpty,
                    ),
                  ],
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

/// "Pick something for me": a random item not started yet, with Another
/// and Open.
Future<void> showPickDialog(BuildContext context, WidgetRef ref) async {
  final l10n = context.l10n;
  final repo = ref.read(listRepositoryProvider);
  final lists = {
    for (final l in ref.read(listsProvider).value ?? const <TaskList>[])
      l.id: l,
  };
  var pick = await repo.pickRandom();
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
                  final next = await repo.pickRandom();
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
