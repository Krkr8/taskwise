import 'package:flutter/material.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../../../state/providers.dart';
import 'item_page.dart';
import 'lists_home_page.dart';
import 'lists_skin.dart';

/// The Lists tab of a design's shell, in the design's [skin].
Widget listsTab(ListsSkin skin) =>
    ListsSkinScope(skin: skin, child: const ListsHomePage());

/// The Lists tab's navigation icons (outlined, selected).
const listsTabIcons = (
  Icons.collections_bookmark_outlined,
  Icons.collections_bookmark,
);

/// Opens the item a continuing-series notification is for, over whatever
/// tab is showing (the Lists tab may be hidden). Returns false when [id] is
/// a task's id.
bool openListItemRequest(BuildContext context, String id, ListsSkin skin) {
  final itemId = listItemIdOf(id);
  if (itemId == null) return false;
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ListsSkinScope(
        skin: skin,
        child: ItemPage(itemId: itemId),
      ),
    ),
  );
  return true;
}

/// The tab a shell shows for [index] in [tabs], and back.
extension ShellTabs on List<ShellTab> {
  int indexOfTab(ShellTab tab) {
    final i = indexOf(tab);
    return i < 0 ? 0 : i;
  }
}
