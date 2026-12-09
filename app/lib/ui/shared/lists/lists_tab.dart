import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../../../state/providers.dart';
import 'item_page.dart';
import 'lessons/subject_page.dart';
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

/// Opens what a `list:` id is for (a continuing series' item, or the
/// subject of a class or an exam) over whatever tab is showing (the Lists
/// tab may be hidden). Returns false when [id] is a task's id.
bool openListItemRequest(BuildContext context, String id, ListsSkin skin) {
  final target = parseListTarget(id);
  if (target == null) return false;
  final Widget page = switch (target) {
    ItemTarget(:final itemId) => ItemPage(itemId: itemId),
    ClassTarget(:final subjectId) => SubjectPage(subjectId: subjectId),
    ExamTarget(:final gradeItemId) => ExamSubjectPage(gradeItemId: gradeItemId),
  };
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ListsSkinScope(skin: skin, child: page),
    ),
  );
  return true;
}

/// The subject page of the exam [gradeItemId] belongs to.
class ExamSubjectPage extends ConsumerWidget {
  const ExamSubjectPage({super.key, required this.gradeItemId});

  final String gradeItemId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(allGradeItemsProvider).value;
    final item = items?.where((i) => i.id == gradeItemId).firstOrNull;
    if (item == null) return Scaffold(appBar: AppBar());
    return SubjectPage(subjectId: item.subjectId);
  }
}

/// The tab a shell shows for [index] in [tabs], and back.
extension ShellTabs on List<ShellTab> {
  int indexOfTab(ShellTab tab) {
    final i = indexOf(tab);
    return i < 0 ? 0 : i;
  }
}
