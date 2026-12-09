import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../../../../state/providers.dart';
import '../../tasks/labels.dart';
import '../../theme/tokens.dart';
import '../lists_skin.dart';
import 'lesson_labels.dart';
import 'lesson_widgets.dart';
import 'lessons_page.dart';
import 'semester_editor.dart';
import 'subject_editor.dart';
import 'subject_page.dart';

/// One semester: its subjects with their absence, lecture and grade
/// summaries, the credits and the semester's average.
class SemesterPage extends ConsumerWidget {
  const SemesterPage({super.key, required this.semesterId});

  final String semesterId;

  Future<void> _edit(BuildContext context, WidgetRef ref, Semester s) async {
    final draft = await showSemesterEditor(
      context,
      today: ref.read(todayProvider),
      defaults: ref.read(appSettingsProvider).lessonDefaults,
      semester: s,
    );
    if (draft == null) return;
    await ref
        .read(lessonRepositoryProvider)
        .saveSemester(
          s.copyWith(
            name: draft.name,
            colorValue: draft.colorValue,
            start: draft.start,
            end: draft.end,
            totalCredits: () => draft.totalCredits,
            grading: draft.grading,
          ),
        );
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, Semester s) async {
    final l10n = context.l10n;
    if (!await confirmLessonDelete(
      context,
      title: l10n.lessonsDeleteSemester,
      name: s.name,
    )) {
      return;
    }
    if (!context.mounted) return;
    final repo = ref.read(lessonRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final at = await repo.deleteSemester(s.id);
    navigator.pop();
    showLessonUndo(
      messenger,
      l10n.lessonsSemesterDeleted,
      l10n.undo,
      () => repo.restoreSemester(s.id, at),
    );
  }

  Future<void> _addSubject(BuildContext context, WidgetRef ref) async {
    final draft = await showSubjectEditor(
      context,
      defaults: ref.read(appSettingsProvider).lessonDefaults,
    );
    if (draft == null) return;
    final repo = ref.read(lessonRepositoryProvider);
    final subject = await repo.addSubject(
      semesterId,
      draft.name,
      credits: draft.credits,
      absenceLimit: draft.absenceLimit,
      remindMinutes: draft.remindMinutes,
    );
    if (draft.notes.isNotEmpty) {
      await repo.saveSubject(subject.copyWith(notes: draft.notes));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final skin = ListsSkinScope.of(context);
    final semester = ref.watch(semesterProvider(semesterId)).value;
    if (semester == null) return Scaffold(appBar: AppBar());

    final subjects =
        ref.watch(subjectsProvider(semesterId)).value ?? const <Subject>[];
    final marks = ref.watch(allClassMarksProvider).value ?? const <ClassMark>[];
    final lectures = ref.watch(allLecturesProvider).value ?? const <Lecture>[];
    final items = ref.watch(allGradeItemsProvider).value ?? const <GradeItem>[];

    Iterable<T> of<T>(Iterable<T> all, String Function(T) parent, Subject s) =>
        all.where((x) => parent(x) == s.id);

    final semesterAverage = average([
      for (final s in subjects)
        (
          credits: s.credits,
          grade: subjectGrade(
            of(items, (i) => i.subjectId, s),
            semester.grading,
          ),
        ),
    ]);

    return Scaffold(
      appBar: AppBar(
        title: Text(semester.name),
        actions: [
          IconButton(
            tooltip: l10n.lessonsEditSemester,
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => _edit(context, ref, semester),
          ),
          IconButton(
            tooltip: l10n.lessonsDeleteSemester,
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _delete(context, ref, semester),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'semester-add',
        onPressed: () => _addSubject(context, ref),
        icon: const Icon(Icons.add),
        label: Text(l10n.lessonsAddSubject),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          return ListView(
            padding: centeredPadding(
              width,
              const EdgeInsets.fromLTRB(Spacing.lg, Spacing.md, Spacing.lg, 96),
            ),
            children: [
              Text(
                l10n.semesterDates(semester),
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: Spacing.md),
              Wrap(
                spacing: Spacing.md,
                runSpacing: Spacing.md,
                children: [
                  skin.statTile(
                    context,
                    label: l10n.lessonsCredits,
                    value: creditsValue(l10n, semester, subjects),
                  ),
                  skin.statTile(
                    context,
                    label: l10n.lessonsGrading,
                    value: l10n.systemName(semester.grading.system),
                  ),
                  if (semesterAverage != null)
                    KeyedSubtree(
                      key: const ValueKey('semester-average'),
                      child: skin.statTile(
                        context,
                        label: l10n.lessonsAverage,
                        value: '${l10n.number(semesterAverage)}%',
                      ),
                    ),
                ],
              ),
              skin.sectionHeader(context, l10n.lessonsSubjectsHeader),
              if (subjects.isEmpty)
                skin.emptyState(
                  context,
                  icon: lessonsIcon,
                  text: l10n.lessonsNoSubjects,
                )
              else
                for (final subject in subjects)
                  Padding(
                    padding: const EdgeInsets.only(bottom: Spacing.md),
                    child: skin.panel(
                      context,
                      child: InkWell(
                        key: ValueKey('subject-${subject.id}'),
                        onTap: () => pushListsPage<void>(
                          context,
                          SubjectPage(subjectId: subject.id),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(Spacing.md),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      subject.name,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                  ),
                                  if (subject.credits > 0)
                                    Text(
                                      '${l10n.number(subject.credits)} '
                                      '${l10n.lessonsCreditsShort}',
                                    ),
                                ],
                              ),
                              const SizedBox(height: Spacing.sm),
                              SubjectSummary(
                                subject: subject,
                                semester: semester,
                                marks: of(marks, (m) => m.subjectId, subject),
                                lectures: of(
                                  lectures,
                                  (l) => l.subjectId,
                                  subject,
                                ),
                                gradeItems: of(
                                  items,
                                  (i) => i.subjectId,
                                  subject,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}
