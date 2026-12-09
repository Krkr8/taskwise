import 'dart:math';

import '../models/enums.dart';
import '../models/lessons.dart';
import '../models/local_date.dart';
import '../models/reminder.dart';
import '../models/task.dart';
import 'calendar.dart';
import 'lists.dart';

/// One class on one day.
final class ClassOccurrence {
  const ClassOccurrence(this.date, this.slot);

  final LocalDate date;
  final ClassTime slot;

  @override
  bool operator ==(Object other) =>
      other is ClassOccurrence && other.date == date && other.slot == slot;

  @override
  int get hashCode => Object.hash(date, slot);
}

/// Every class of [subject] in [semester] (between [from] and [to] when
/// given), by date, then start time.
List<ClassOccurrence> classOccurrences(
  Subject subject,
  Semester semester, {
  LocalDate? from,
  LocalDate? to,
}) {
  final first = from == null || from.isBefore(semester.start)
      ? semester.start
      : from;
  final last = to == null || to.isAfter(semester.end) ? semester.end : to;
  final out = <ClassOccurrence>[];
  for (final slot in subject.classTimes) {
    if (slot.weekday < 1 || slot.weekday > 7) continue;
    var date = first.addDays((slot.weekday - first.weekday) % 7);
    while (!date.isAfter(last)) {
      out.add(ClassOccurrence(date, slot));
      date = date.addDays(7);
    }
  }
  out.sort((a, b) {
    final byDate = a.date.compareTo(b.date);
    return byDate != 0 ? byDate : a.slot.start.compareTo(b.slot.start);
  });
  return out;
}

enum AbsenceLevel { ok, warn, over }

final class AbsenceSummary {
  const AbsenceSummary({
    required this.absent,
    required this.attended,
    required this.total,
    required this.percent,
    required this.level,
    required this.other,
  });

  final int absent;
  final int attended;

  /// Every class in the semester minus the cancelled ones.
  final int total;

  /// Absent of [total], in percent; null without classes.
  final double? percent;
  final AbsenceLevel level;

  /// Marks that don't match a class any more (its time moved to another
  /// day): shown, not counted.
  final List<ClassMark> other;
}

/// "Absent 3 of 32 · 9%": [AbsenceLevel.warn] from 80% of the subject's
/// limit, [AbsenceLevel.over] at the limit.
AbsenceSummary absences(
  Subject subject,
  Semester semester,
  Iterable<ClassMark> marks,
) {
  final classes = {
    for (final o in classOccurrences(subject, semester)) (o.date, o.slot.id),
  };
  var absent = 0;
  var attended = 0;
  var cancelled = 0;
  final other = <ClassMark>[];
  for (final mark in marks) {
    if (mark.deleted || mark.subjectId != subject.id) continue;
    if (!classes.contains((mark.date, mark.slotId))) {
      other.add(mark);
      continue;
    }
    switch (mark.state) {
      case MarkState.absent:
        absent++;
      case MarkState.attended:
        attended++;
      case MarkState.cancelled:
        cancelled++;
    }
  }
  other.sort((a, b) => a.date.compareTo(b.date));
  final total = classes.length - cancelled;
  final percent = total <= 0 ? null : absent * 100 / total;
  final limit = subject.absenceLimit;
  final level = percent == null || absent == 0
      ? AbsenceLevel.ok
      : percent >= limit
      ? AbsenceLevel.over
      : percent >= limit * 0.8
      ? AbsenceLevel.warn
      : AbsenceLevel.ok;
  return AbsenceSummary(
    absent: absent,
    attended: attended,
    total: max(total, 0),
    percent: percent,
    level: level,
    other: other,
  );
}

/// How far the lectures got: the mean of attended (1), studied (2) and
/// revised (3) out of 3. 0 without lectures.
double lectureProgress(Iterable<Lecture> lectures) {
  final live = lectures.where((l) => !l.deleted).toList();
  if (live.isEmpty) return 0;
  final stages = live.fold<int>(0, (sum, l) => sum + l.status.index);
  return stages / (3 * live.length);
}

final class SubjectGrade {
  const SubjectGrade({
    required this.percent,
    required this.band,
    required this.passed,
    required this.scored,
    required this.full,
  });

  /// Of the graded items, so far.
  final double percent;
  final GradeBand? band;
  final bool passed;

  /// Points scored, and the full marks of every item (graded or not).
  final double scored;
  final double full;
}

/// The grade so far, from the graded [items]; null when none is graded.
/// A score above its full mark counts as full; items with no full mark are
/// left out.
SubjectGrade? subjectGrade(Iterable<GradeItem> items, GradingScale scale) {
  var scored = 0.0;
  var gradedFull = 0.0;
  var full = 0.0;
  for (final item in items) {
    if (item.deleted || item.fullMark <= 0) continue;
    full += item.fullMark;
    if (item.score case final score?) {
      scored += score.clamp(0, item.fullMark);
      gradedFull += item.fullMark;
    }
  }
  if (gradedFull == 0) return null;
  final percent = scored * 100 / gradedFull;
  return SubjectGrade(
    percent: percent,
    band: scale.bandFor(percent),
    passed: percent >= scale.passMark,
    scored: scored,
    full: full,
  );
}

/// The average of the graded subjects, weighed by their credits; a plain
/// average when none has credits. Null when nothing is graded.
double? average(Iterable<({double credits, SubjectGrade? grade})> subjects) {
  final graded = [
    for (final s in subjects)
      if (s.grade case final g?)
        (credits: max(s.credits, 0.0), percent: g.percent),
  ];
  if (graded.isEmpty) return null;
  final credits = graded.fold<double>(0, (sum, s) => sum + s.credits);
  if (credits == 0) {
    return graded.fold<double>(0, (sum, s) => sum + s.percent) / graded.length;
  }
  return graded.fold<double>(0, (sum, s) => sum + s.percent * s.credits) /
      credits;
}

/// What it takes to reach a percentage of a subject's full marks.
sealed class Needed {
  const Needed();
}

final class AlreadyThere extends Needed {
  const AlreadyThere();
}

final class OutOfReach extends Needed {
  const OutOfReach();
}

/// [points] out of the [ofRemaining] full marks not graded yet.
final class NeedPoints extends Needed {
  const NeedPoints(this.points, this.ofRemaining);

  final double points;
  final double ofRemaining;
}

/// What the items not graded yet need for [target] percent of all the
/// full marks. Null when the subject has no full marks.
Needed? needed(Iterable<GradeItem> items, {required double target}) {
  var full = 0.0;
  var scored = 0.0;
  var remaining = 0.0;
  for (final item in items) {
    if (item.deleted || item.fullMark <= 0) continue;
    full += item.fullMark;
    if (item.score case final score?) {
      scored += score.clamp(0, item.fullMark);
    } else {
      remaining += item.fullMark;
    }
  }
  if (full == 0) return null;
  final need = target * full / 100 - scored;
  if (need <= 0) return const AlreadyThere();
  if (need > remaining) return const OutOfReach();
  return NeedPoints(need, remaining);
}

/// Whether the planned notification of a task id on a date is left out (a
/// cancelled class).
typedef LessonSkip = bool Function(String taskId, LocalDate occurrence);

const _dayCodes = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];

String _compact(LocalDate date) => date.toIso().replaceAll('-', '');

/// Class and exam reminders, as tasks and reminders the notification
/// planners understand (like [listReminderSources]), and which class
/// occurrences to [LessonSkip] because they're cancelled.
({List<Task> tasks, List<Reminder> reminders, LessonSkip skip})
lessonReminderSources({
  required Iterable<Semester> semesters,
  required Iterable<Subject> subjects,
  required Iterable<ClassMark> marks,
  required Iterable<GradeItem> gradeItems,
  required LocalDate today,
  required String Function(Subject subject, ClassTime slot) classTitle,
  required String Function(GradeItem item, Subject subject) examTitle,
}) {
  final semesterById = {
    for (final s in semesters)
      if (!s.deleted) s.id: s,
  };
  final subjectById = {
    for (final s in subjects)
      if (!s.deleted && semesterById.containsKey(s.semesterId)) s.id: s,
  };
  final tasks = <Task>[];
  final reminders = <Reminder>[];

  for (final subject in subjectById.values) {
    final before = subject.remindMinutes;
    final semester = semesterById[subject.semesterId]!;
    if (before == null || semester.end.isBefore(today)) continue;
    for (final slot in subject.classTimes) {
      final next = classOccurrences(
        subject.copyWith(classTimes: [slot]),
        semester,
        from: today,
      ).firstOrNull;
      if (next == null) continue;
      final id = classTaskId(subject.id, slot.id);
      tasks.add(
        Task(
          id: id,
          title: classTitle(subject, slot),
          dueDate: next.date,
          dueTimeMinutes: slot.start,
          recurrenceRule:
              'DTSTART=${_compact(next.date)};FREQ=WEEKLY;INTERVAL=1;'
              'BYDAY=${_dayCodes[slot.weekday - 1]};'
              'UNTIL=${_compact(semester.end)}',
          createdAt: subject.updatedAt,
          updatedAt: subject.updatedAt,
        ),
      );
      reminders.add(
        Reminder(
          id: '$id:r',
          taskId: id,
          kind: ReminderKind.time,
          minutesBeforeDue: before,
          updatedAt: subject.updatedAt,
        ),
      );
    }
  }

  for (final item in gradeItems) {
    final subject = subjectById[item.subjectId];
    final date = item.date;
    final before = item.remindMinutes;
    if (item.deleted || subject == null || date == null || before == null) {
      continue;
    }
    final id = examTaskId(item.id);
    tasks.add(
      Task(
        id: id,
        title: examTitle(item, subject),
        dueDate: date,
        dueTimeMinutes: item.timeMinutes,
        createdAt: item.updatedAt,
        updatedAt: item.updatedAt,
      ),
    );
    reminders.add(
      Reminder(
        id: '$id:r',
        taskId: id,
        kind: ReminderKind.time,
        minutesBeforeDue: before,
        updatedAt: item.updatedAt,
      ),
    );
  }

  final cancelled = {
    for (final m in marks)
      if (!m.deleted && m.state == MarkState.cancelled)
        (classTaskId(m.subjectId, m.slotId), m.date),
  };
  return (
    tasks: tasks,
    reminders: reminders,
    skip: (taskId, date) => cancelled.contains((taskId, date)),
  );
}

/// Classes (minus cancelled ones) and exams from [from] to [to], as
/// calendar items under their `list:` ids. They're `projected`, so the
/// calendars neither tick them off nor move them.
Map<LocalDate, List<CalendarItem>> lessonCalendarItems({
  required Iterable<Semester> semesters,
  required Iterable<Subject> subjects,
  required Iterable<ClassMark> marks,
  required Iterable<GradeItem> gradeItems,
  required LocalDate from,
  required LocalDate to,
  required String Function(Subject subject, ClassTime slot) classTitle,
  required String Function(GradeItem item, Subject subject) examTitle,
}) {
  final semesterById = {
    for (final s in semesters)
      if (!s.deleted) s.id: s,
  };
  final subjectById = {
    for (final s in subjects)
      if (!s.deleted && semesterById.containsKey(s.semesterId)) s.id: s,
  };
  final cancelled = {
    for (final m in marks)
      if (!m.deleted && m.state == MarkState.cancelled)
        (m.subjectId, m.slotId, m.date),
  };
  final byDay = <LocalDate, List<CalendarItem>>{};
  void add(Task task, LocalDate date) => (byDay[date] ??= []).add(
    CalendarItem(task: task, date: date, projected: true),
  );

  for (final subject in subjectById.values) {
    final semester = semesterById[subject.semesterId]!;
    for (final o in classOccurrences(subject, semester, from: from, to: to)) {
      if (cancelled.contains((subject.id, o.slot.id, o.date))) continue;
      add(
        Task(
          id: classTaskId(subject.id, o.slot.id),
          title: classTitle(subject, o.slot),
          dueDate: o.date,
          dueTimeMinutes: o.slot.start,
          createdAt: subject.updatedAt,
          updatedAt: subject.updatedAt,
        ),
        o.date,
      );
    }
  }
  for (final item in gradeItems) {
    final subject = subjectById[item.subjectId];
    final date = item.date;
    if (item.deleted || subject == null || date == null) continue;
    if (date.isBefore(from) || date.isAfter(to)) continue;
    add(
      Task(
        id: examTaskId(item.id),
        title: examTitle(item, subject),
        dueDate: date,
        dueTimeMinutes: item.timeMinutes,
        createdAt: item.updatedAt,
        updatedAt: item.updatedAt,
      ),
      date,
    );
  }
  for (final items in byDay.values) {
    items.sort(compareCalendarItems);
  }
  return byDay;
}
