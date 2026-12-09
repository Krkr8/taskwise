import 'package:flutter/material.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../../tasks/labels.dart';
import '../../theme/tokens.dart';
import '../lists_skin.dart';
import 'lesson_labels.dart';

/// Asks "Delete “name” and everything in it?"; true when the person agrees.
Future<bool> confirmLessonDelete(
  BuildContext context, {
  required String title,
  required String name,
}) async {
  final l10n = context.l10n;
  final sure = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: Text(l10n.listsDeleteConfirm(name)),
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
  return sure == true;
}

/// A "… deleted" snack bar with Undo.
void showLessonUndo(
  ScaffoldMessengerState messenger,
  String text,
  String undo,
  VoidCallback onUndo,
) {
  messenger.showSnackBar(
    SnackBar(
      content: Text(text),
      action: SnackBarAction(label: undo, onPressed: onUndo),
    ),
  );
}

MeterLevel meterLevelOf(AbsenceLevel level) => switch (level) {
  AbsenceLevel.ok => MeterLevel.normal,
  AbsenceLevel.warn => MeterLevel.warn,
  AbsenceLevel.over => MeterLevel.over,
};

/// The absence bar, the lecture bar and the grade of a subject, shown on
/// the semester page and at the top of the subject page.
class SubjectSummary extends StatelessWidget {
  const SubjectSummary({
    super.key,
    required this.subject,
    required this.semester,
    required this.marks,
    required this.lectures,
    required this.gradeItems,
  });

  final Subject subject;
  final Semester semester;
  final Iterable<ClassMark> marks;
  final Iterable<Lecture> lectures;
  final Iterable<GradeItem> gradeItems;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final skin = ListsSkinScope.of(context);
    final theme = Theme.of(context);
    final absence = absences(subject, semester, marks);
    final grade = subjectGrade(gradeItems, semester.grading);
    final liveLectures = lectures.where((l) => !l.deleted).toList();
    final limit = subject.absenceLimit <= 0 ? 1 : subject.absenceLimit;

    final absenceLabel = absence.percent == null
        ? l10n.lessonsNoClasses
        : [
            l10n.lessonsAbsent(
              '${absence.absent}',
              '${absence.total}',
              l10n.number(absence.percent!),
            ),
            if (absence.level == AbsenceLevel.warn) l10n.lessonsAbsenceWarn,
            if (absence.level == AbsenceLevel.over) l10n.lessonsAbsenceOver,
          ].join('\n');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        KeyedSubtree(
          key: ValueKey('absence-${subject.id}'),
          child: skin.meter(
            context,
            value: (absence.percent ?? 0) / limit,
            level: meterLevelOf(absence.level),
            label: absenceLabel,
          ),
        ),
        if (liveLectures.isNotEmpty) ...[
          const SizedBox(height: Spacing.sm),
          skin.meter(
            context,
            value: lectureProgress(liveLectures),
            label: l10n.lessonsLecturesProgress(
              l10n.number(lectureProgress(liveLectures) * 100),
            ),
          ),
        ],
        if (grade != null) ...[
          const SizedBox(height: Spacing.sm),
          Text(
            [
              if (grade.band case final band?)
                l10n.lessonsGradeWithBand(
                  l10n.number(grade.percent),
                  l10n.bandName(band),
                )
              else
                l10n.lessonsGradeSoFar(l10n.number(grade.percent)),
              grade.passed ? l10n.lessonsPassing : l10n.lessonsFailing,
            ].join(' · '),
            key: ValueKey('grade-${subject.id}'),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: grade.passed ? null : theme.colorScheme.error,
            ),
          ),
        ],
      ],
    );
  }
}
