import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:taskwise_shared/taskwise_shared.dart';

import '../l10n/app_localizations.dart';
import '../state/providers.dart';

/// What list reminders are made from: continuing series, and the classes
/// and exams of Lessons. A null part isn't loaded yet (so it plans none).
typedef ListReminderData = ({
  List<ListItem>? items,
  List<Semester>? semesters,
  List<Subject>? subjects,
  List<ClassMark>? marks,
  List<GradeItem>? gradeItems,
});

/// [ListReminderData], changing whenever one of its parts does: the
/// reminder planners listen to it.
final listReminderDataProvider = Provider<ListReminderData>(
  (ref) => (
    items: ref.watch(allListItemsProvider).value,
    semesters: ref.watch(semestersProvider).value,
    subjects: ref.watch(allSubjectsProvider).value,
    marks: ref.watch(allClassMarksProvider).value,
    gradeItems: ref.watch(allGradeItemsProvider).value,
  ),
);

/// Waits until every part of [ListReminderData] is loaded (the background
/// run plans right away).
Future<void> loadListReminderData(
  T Function<T>(ProviderListenable<T> provider) read,
) => Future.wait([
  read(allListItemsProvider.future),
  read(semestersProvider.future),
  read(allSubjectsProvider.future),
  read(allClassMarksProvider.future),
  read(allGradeItemsProvider.future),
]);

/// Tasks and reminders for the notification planners (ids `list:…`; see
/// [listReminderSources] and [lessonReminderSources]), and the cancelled
/// classes to [LessonSkip].
typedef ListReminderPlan = ({
  List<Task> tasks,
  List<Reminder> reminders,
  LessonSkip skip,
});

ListReminderPlan listReminderPlan(
  ListReminderData data,
  AppLocalizations l10n,
  DateTime now,
) {
  final today = LocalDate.fromDateTime(now);
  final series = listReminderSources(
    data.items ?? const [],
    today: today,
    title: (item) => l10n.listsNewEpisode(item.title),
  );
  final lessons = lessonReminderSources(
    semesters: data.semesters ?? const [],
    subjects: data.subjects ?? const [],
    marks: data.marks ?? const [],
    gradeItems: data.gradeItems ?? const [],
    today: today,
    classTitle: (subject, slot) => classTitle(l10n, subject, slot),
    examTitle: (item, subject) =>
        l10n.lessonsExamTitle(item.name, subject.name),
  );
  return (
    tasks: [...series.tasks, ...lessons.tasks],
    reminders: [...series.reminders, ...lessons.reminders],
    skip: lessons.skip,
  );
}

/// "Maths · 12": a class's name in notifications and the calendar.
String classTitle(AppLocalizations l10n, Subject subject, ClassTime slot) =>
    switch (slot.room?.trim()) {
      final room? when room.isNotEmpty => l10n.lessonsClassTitle(
        subject.name,
        room,
      ),
      _ => subject.name,
    };
