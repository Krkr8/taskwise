import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../../../state/providers.dart';
import '../tasks/labels.dart';
import '../theme/tokens.dart';
import 'item_page.dart';
import 'lessons/lesson_labels.dart';
import 'lessons/mark_buttons.dart';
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

/// A calendar tap on [id] shown on [date]: a class offers Attended, Absent
/// and Cancelled for that day, and Open subject (2.0.0); anything else from
/// the Lists tab opens as with [openListItemRequest]. False for a task.
bool openCalendarListItem(
  BuildContext context,
  String id,
  LocalDate? date,
  ListsSkin skin,
) {
  final target = parseListTarget(id);
  if (target is ClassTarget && date != null) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => ClassMarkSheet(
        subjectId: target.subjectId,
        slotId: target.slotId,
        date: date,
        onOpenSubject: () {
          Navigator.of(sheetContext).pop();
          openListItemRequest(context, id, skin);
        },
      ),
    );
    return true;
  }
  return openListItemRequest(context, id, skin);
}

/// One class on one day: its subject, when it is, and its mark.
class ClassMarkSheet extends ConsumerWidget {
  const ClassMarkSheet({
    super.key,
    required this.subjectId,
    required this.slotId,
    required this.date,
    required this.onOpenSubject,
  });

  final String subjectId;
  final String slotId;
  final LocalDate date;
  final VoidCallback onOpenSubject;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final subject = ref.watch(subjectProvider(subjectId)).value;
    final slot = subject?.classTimes.where((t) => t.id == slotId).firstOrNull;
    final format = ref.watch(appSettingsProvider).timeFormat;
    final today = ref.watch(todayProvider);
    final marks =
        ref.watch(classMarksProvider(subjectId)).value ?? const <ClassMark>[];
    final state = marks
        .where((m) => m.date == date && m.slotId == slotId)
        .firstOrNull
        ?.state;
    if (subject == null || slot == null) return const SizedBox(height: 120);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Spacing.lg,
          0,
          Spacing.lg,
          Spacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(subject.name, style: theme.textTheme.titleLarge),
            const SizedBox(height: Spacing.xs),
            Text(
              [
                l10n.relativeDate(date, today),
                l10n.timeRange(slot, format),
                if (slot.room case final room? when room.isNotEmpty) room,
              ].join(' · '),
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: Spacing.md),
            LabelledMarkButtons(
              state: state,
              onChanged: (next) => ref
                  .read(lessonRepositoryProvider)
                  .markClass(subjectId, date, slotId, next),
            ),
            const SizedBox(height: Spacing.sm),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                key: const ValueKey('open-subject'),
                onPressed: onOpenSubject,
                icon: const Icon(Icons.open_in_new_rounded),
                label: Text(l10n.lessonsOpenSubject),
              ),
            ),
          ],
        ),
      ),
    );
  }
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
