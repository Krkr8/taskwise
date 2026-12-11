import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../../../state/providers.dart';
import '../tasks/labels.dart';
import '../theme/tokens.dart';
import 'item_page.dart';
import 'item_photo.dart';
import 'list_editor.dart';
import 'list_labels.dart';
import 'lists_home_page.dart';
import 'lists_skin.dart';

enum ListSort { manual, title, rating, recent }

/// A Watch later list: its entries, a field to add more, Pick for me and
/// sort.
class ListPage extends ConsumerStatefulWidget {
  const ListPage({super.key, required this.listId});

  final String listId;

  @override
  ConsumerState<ListPage> createState() => _ListPageState();
}

class _ListPageState extends ConsumerState<ListPage> {
  final _add = TextEditingController();
  final _addFocus = FocusNode();
  ItemStatus? _status;
  ListSort _sort = ListSort.manual;

  @override
  void dispose() {
    _add.dispose();
    _addFocus.dispose();
    super.dispose();
  }

  Future<void> _addItem() async {
    final title = _add.text.trim();
    if (title.isEmpty) return;
    _add.clear();
    _addFocus.requestFocus();
    await ref.read(listRepositoryProvider).addItem(widget.listId, title);
  }

  Future<void> _edit(TaskList list) async {
    final result = await showListEditor(context, list: list);
    if (result == null) return;
    await ref
        .read(listRepositoryProvider)
        .saveList(
          list.copyWith(name: result.name, colorValue: result.colorValue),
        );
  }

  Future<void> _delete(TaskList list) async {
    final l10n = context.l10n;
    final sure = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.listsDelete),
        content: Text(l10n.listsDeleteConfirm(list.name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    final repo = ref.read(listRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final at = await repo.deleteList(list.id);
    if (mounted) Navigator.of(context).pop();
    messenger.showSnackBar(
      SnackBar(
        content: Text(l10n.listsDeleted),
        action: SnackBarAction(
          label: l10n.undo,
          onPressed: () => repo.restoreList(list.id, at),
        ),
      ),
    );
  }

  List<ListItem> _sorted(List<ListItem> items) {
    final shown = [
      for (final item in items)
        if (_status == null || item.status == _status) item,
    ];
    switch (_sort) {
      case ListSort.manual:
        shown.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      case ListSort.title:
        shown.sort(
          (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        );
      case ListSort.rating:
        shown.sort((a, b) => (b.rating ?? 0).compareTo(a.rating ?? 0));
      case ListSort.recent:
        shown.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    }
    return shown;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final skin = ListsSkinScope.of(context);
    final lists = ref.watch(listsProvider).value;
    final list = lists?.where((l) => l.id == widget.listId).firstOrNull;
    final items =
        ref.watch(listItemsProvider(widget.listId)).value ?? const <ListItem>[];
    final width = MediaQuery.sizeOf(context).width;

    if (list == null) {
      return Scaffold(appBar: AppBar());
    }
    final type = list.type;
    final shown = _sorted(items);
    final reorderable = _sort == ListSort.manual && _status == null;

    // Rows without a photo keep the photo's place when others have one.
    final anyPhoto = shown.any((item) => item.photoId != null);

    Widget row(ListItem item) => skin.itemRow(context, (
      title: item.title,
      done: false,
      favourite: item.favourite,
      subtitle: l10n.itemSubtitle(item, type),
      leading: switch (item.photoId) {
        final String photo => ItemPhotoThumb(photoId: photo),
        null when anyPhoto => const ItemPhotoThumb.gap(),
        // As wide as a checkbox, so the title lines up in every design.
        null => SizedBox(
          width: 40,
          child: Icon(listTypeIcon(item.kind ?? ListType.watchLater)),
        ),
      },
      trailing: null,
      rating: null,
      onTap: () => pushListsPage<void>(context, ItemPage(itemId: item.id)),
    ));

    final padding = centeredPadding(
      width,
      const EdgeInsets.symmetric(horizontal: Spacing.md),
    );

    final headerContent = Padding(
      padding: const EdgeInsets.only(top: Spacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _add,
            focusNode: _addFocus,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              labelText: l10n.listsAddItemHint,
              prefixIcon: const Icon(Icons.add),
            ),
            onSubmitted: (_) => _addItem(),
          ),
          const SizedBox(height: Spacing.sm),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              key: const ValueKey('pick-for-me'),
              onPressed: items.isEmpty
                  ? null
                  : () => showPickDialog(context, ref, widget.listId),
              icon: const Icon(Icons.casino_outlined),
              label: Text(l10n.listsPick),
            ),
          ),
          if (statusesFor(type).isNotEmpty) ...[
            const SizedBox(height: Spacing.sm),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final status in [null, ...statusesFor(type)])
                    Padding(
                      padding: const EdgeInsetsDirectional.only(
                        end: Spacing.sm,
                      ),
                      child: FilterChip(
                        label: Text(
                          status == null
                              ? l10n.listsStatusAll
                              : l10n.statusName(status),
                        ),
                        selected: _status == status,
                        onSelected: (_) => setState(() => _status = status),
                      ),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: Spacing.sm),
        ],
      ),
    );
    final header = Padding(padding: padding, child: headerContent);

    Widget body;
    if (shown.isEmpty) {
      body = ListView(
        children: [
          header,
          skin.emptyState(
            context,
            icon: listTypeIcon(type),
            text: l10n.listsListEmpty,
          ),
        ],
      );
    } else if (reorderable) {
      body = ReorderableListView.builder(
        header: headerContent,
        padding: padding.copyWith(bottom: Spacing.xl),
        buildDefaultDragHandles: false,
        itemCount: shown.length,
        onReorderItem: (from, to) {
          final ids = [for (final i in shown) i.id];
          ids.insert(to, ids.removeAt(from));
          ref.read(listRepositoryProvider).reorderItems(widget.listId, ids);
        },
        itemBuilder: (context, index) => ReorderableDelayedDragStartListener(
          key: ValueKey(shown[index].id),
          index: index,
          child: row(shown[index]),
        ),
      );
    } else {
      body = ListView.builder(
        padding: const EdgeInsets.only(bottom: Spacing.xl),
        itemCount: shown.length + 1,
        itemBuilder: (context, index) => index == 0
            ? header
            : Padding(padding: padding, child: row(shown[index - 1])),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(list.name),
        actions: [
          PopupMenuButton<ListSort>(
            tooltip: l10n.listsSort,
            icon: const Icon(Icons.sort),
            initialValue: _sort,
            onSelected: (sort) => setState(() => _sort = sort),
            itemBuilder: (_) => [
              for (final sort in ListSort.values)
                CheckedPopupMenuItem(
                  value: sort,
                  checked: sort == _sort,
                  child: Text(switch (sort) {
                    ListSort.manual => l10n.listsSortManual,
                    ListSort.title => l10n.listsSortTitle,
                    ListSort.rating => l10n.listsSortRating,
                    ListSort.recent => l10n.listsSortRecent,
                  }),
                ),
            ],
          ),
          IconButton(
            tooltip: l10n.listsEdit,
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => _edit(list),
          ),
          IconButton(
            tooltip: l10n.listsDelete,
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _delete(list),
          ),
        ],
      ),
      body: SafeArea(top: false, child: body),
    );
  }
}
