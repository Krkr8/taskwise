import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../state/providers.dart';
import '../../tasks/labels.dart';
import '../../theme/tokens.dart';
import '../lists_skin.dart';
import 'lesson_defaults_page.dart';
import 'lesson_labels.dart';
import 'mark_buttons.dart';
import 'semester_editor.dart';
import 'semester_page.dart';
import 'subject_page.dart';

/// Lessons: today's classes (one tap marks them), the exams coming up, and
/// the semesters. Opened from the Lessons card on the Lists tab.
class LessonsPage extends ConsumerWidget {
  const LessonsPage({super.key});

  Future<void> _addSemester(BuildContext context, WidgetRef ref) async {
    final draft = await showSemesterEditor(
      context,
      today: ref.read(todayProvider),
      defaults: ref.read(appSettingsProvider).lessonDefaults,
    );
    if (draft == null) return;
    await ref
        .read(lessonRepositoryProvider)
        .createSemester(
          name: draft.name,
          colorValue: draft.colorValue,
          start: draft.start,
          end: draft.end,
          totalCredits: draft.totalCredits,
          grading: draft.grading,
        );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final skin = ListsSkinScope.of(context);
    final today = ref.watch(todayProvider);
    final timeFormat = ref.watch(appSettingsProvider).timeFormat;
    final semesters = ref.watch(semestersProvider).value ?? const <Semester>[];
    final subjects = ref.watch(allSubjectsProvider).value ?? const <Subject>[];
    final todayClasses = ref.watch(todayClassesProvider);
    final marks = ref.watch(allClassMarksProvider).value ?? const <ClassMark>[];
    final items = ref.watch(allGradeItemsProvider).value ?? const <GradeItem>[];
    final repo = ref.read(lessonRepositoryProvider);
    final subjectById = {for (final s in subjects) s.id: s};
    final semesterById = {for (final s in semesters) s.id: s};

    MarkState? markOf(Subject subject, ClassOccurrence at) => marks
        .where(
          (m) =>
              m.subjectId == subject.id &&
              m.date == at.date &&
              m.slotId == at.slot.id,
        )
        .firstOrNull
        ?.state;

    final exams =
        [
          for (final item in items)
            if (item.date case final date?
                when !date.isBefore(today) &&
                    subjectById[item.subjectId] != null)
              item,
        ]..sort((a, b) {
          final byDate = a.date!.compareTo(b.date!);
          return byDate != 0
              ? byDate
              : (a.timeMinutes ?? -1).compareTo(b.timeMinutes ?? -1);
        });

    final overall = average([
      for (final subject in subjects)
        if (semesterById[subject.semesterId] case final semester?)
          (
            credits: subject.credits,
            grade: subjectGrade(
              items.where((i) => i.subjectId == subject.id),
              semester.grading,
            ),
          ),
    ]);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.lessonsTitle),
        actions: [
          IconButton(
            tooltip: l10n.lessonsDefaults,
            icon: const Icon(Icons.tune_rounded),
            onPressed: () =>
                pushListsPage<void>(context, const LessonDefaultsPage()),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'lessons-add',
        onPressed: () => _addSemester(context, ref),
        icon: const Icon(Icons.add),
        label: Text(l10n.lessonsAddSemester),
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
              if (overall != null)
                KeyedSubtree(
                  key: const ValueKey('lessons-average'),
                  child: skin.statTile(
                    context,
                    label: l10n.lessonsAverageAll,
                    value: '${l10n.number(overall)}%',
                  ),
                ),
              if (todayClasses.isNotEmpty) ...[
                skin.sectionHeader(context, l10n.lessonsToday),
                for (final c in todayClasses)
                  skin.itemRow(context, (
                    title: c.subject.name,
                    done: false,
                    favourite: false,
                    subtitle: [
                      '${l10n.clockTime(c.at.slot.start, timeFormat)}–'
                          '${l10n.clockTime(c.at.slot.end, timeFormat)}',
                      ?c.at.slot.room,
                    ].join(' · '),
                    leading: null,
                    trailing: MarkButtons(
                      state: markOf(c.subject, c.at),
                      onChanged: (state) => repo.markClass(
                        c.subject.id,
                        c.at.date,
                        c.at.slot.id,
                        state,
                      ),
                    ),
                    rating: null,
                    onTap: () => pushListsPage<void>(
                      context,
                      SubjectPage(subjectId: c.subject.id),
                    ),
                  )),
              ],
              if (exams.isNotEmpty) ...[
                skin.sectionHeader(context, l10n.lessonsUpcomingExams),
                for (final exam in exams.take(5))
                  skin.itemRow(context, (
                    title: l10n.lessonsExamTitle(
                      exam.name,
                      subjectById[exam.subjectId]!.name,
                    ),
                    done: false,
                    favourite: false,
                    subtitle: [
                      l10n.relativeDate(exam.date!, today),
                      if (exam.timeMinutes case final m?)
                        l10n.clockTime(m, timeFormat),
                    ].join(', '),
                    leading: Icon(kindIcon(exam.kind)),
                    trailing: null,
                    rating: null,
                    onTap: () => pushListsPage<void>(
                      context,
                      SubjectPage(subjectId: exam.subjectId),
                    ),
                  )),
              ],
              skin.sectionHeader(context, l10n.lessonsSemesters),
              if (semesters.isEmpty)
                skin.emptyState(
                  context,
                  icon: lessonsIcon,
                  text: l10n.lessonsEmpty,
                )
              else
                Wrap(
                  spacing: Spacing.md,
                  runSpacing: Spacing.md,
                  children: [
                    for (final semester in semesters)
                      SizedBox(
                        width: width < Breakpoints.compact
                            ? double.infinity
                            : skin.cardExtent,
                        child: skin.listCard(context, (
                          name: semester.name,
                          colorValue: semester.colorValue,
                          typeLabel: l10n.semesterDates(semester),
                          icon: lessonsIcon,
                          countLabel: creditsLabel(
                            l10n,
                            semester,
                            subjects.where((s) => s.semesterId == semester.id),
                          ),
                          onTap: () => pushListsPage<void>(
                            context,
                            SemesterPage(semesterId: semester.id),
                          ),
                        )),
                      ),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }
}

/// "24 / 30": the credits of [subjects], of the semester's total when it
/// has one.
String creditsValue(
  AppLocalizations l10n,
  Semester semester,
  Iterable<Subject> subjects,
) {
  final credits = subjects.fold<double>(0, (sum, s) => sum + s.credits);
  final total = semester.totalCredits;
  final done = l10n.number(credits);
  return total == null ? done : l10n.lessonsCreditsOf(done, l10n.number(total));
}

/// "Credits: 24 / 30".
String creditsLabel(
  AppLocalizations l10n,
  Semester semester,
  Iterable<Subject> subjects,
) => '${l10n.lessonsCredits}: ${creditsValue(l10n, semester, subjects)}';
