import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../../../../data/app_settings.dart';
import '../../../../l10n/app_localizations.dart';
import '../../tasks/labels.dart';

/// Names for the Lessons screens.
extension LessonLabels on AppLocalizations {
  String systemName(GradingSystem system) => switch (system) {
    GradingSystem.custom => lessonsSystemCustom,
    GradingSystem.bologna => lessonsSystemBologna,
    GradingSystem.semester => lessonsSystemSemester,
  };

  /// A band's label; the preset keys are translated.
  String bandName(GradeBand band) => switch (band.label) {
    'excellent' => lessonsBandExcellent,
    'veryGood' => lessonsBandVeryGood,
    'good' => lessonsBandGood,
    'fair' => lessonsBandFair,
    'pass' => lessonsBandPass,
    'fail' => lessonsBandFail,
    final label => label,
  };

  String kindName(GradeKind kind) => switch (kind) {
    GradeKind.quiz => lessonsKindQuiz,
    GradeKind.midterm => lessonsKindMidterm,
    GradeKind.finalExam => lessonsKindFinal,
    GradeKind.assignment => lessonsKindAssignment,
    GradeKind.other => lessonsKindOther,
  };

  String lectureStatusName(LectureStatus status) => switch (status) {
    LectureStatus.none => lessonsStatusNone,
    LectureStatus.attended => lessonsStatusAttended,
    LectureStatus.studied => lessonsStatusStudied,
    LectureStatus.revised => lessonsStatusRevised,
  };

  String markName(MarkState state) => switch (state) {
    MarkState.attended => lessonsMarkAttended,
    MarkState.absent => lessonsMarkAbsent,
    MarkState.cancelled => lessonsMarkCancelled,
  };

  /// "Wednesday, 10:00 AM–11:30 AM".
  String classTimeText(ClassTime slot, TimeFormat format) => lessonsClassTime(
    weekdayName(slot.weekday),
    clockTime(slot.start, format),
    clockTime(slot.end, format),
  );

  /// "10:00 AM–11:30 AM".
  String timeRange(ClassTime slot, TimeFormat format) =>
      '${clockTime(slot.start, format)}–${clockTime(slot.end, format)}';

  /// A reminder choice: none, at the start, or minutes, an hour or a day
  /// before.
  String remindName(int? minutes) => switch (minutes) {
    null => lessonsNoReminder,
    0 => lessonsRemindAtStart,
    60 => lessonsRemindHour,
    1440 => lessonsRemindDay,
    final m => lessonsRemindMinutes(m),
  };

  /// "Mon, Feb 1, 2027".
  String longDate(LocalDate date) =>
      DateFormat.yMMMEd(localeName).format(date.atLocalTime());

  /// "1 Feb – 15 Jun 2027".
  String semesterDates(Semester semester) {
    final short = DateFormat.MMMd(localeName);
    final long = DateFormat.yMMMd(localeName);
    return '${short.format(semester.start.atLocalTime())} – '
        '${long.format(semester.end.atLocalTime())}';
  }

  /// "75" or "72.5": a percent or a mark without a trailing ".0".
  String number(double value) {
    final rounded = (value * 10).round() / 10;
    return rounded == rounded.roundToDouble()
        ? '${rounded.round()}'
        : rounded.toStringAsFixed(1);
  }
}

/// Class reminder choices.
const classRemindChoices = <int?>[null, 0, 10, 15, 30, 60];

/// Exam reminder choices.
const examRemindChoices = <int?>[null, 0, 60, 1440];

IconData kindIcon(GradeKind kind) => switch (kind) {
  GradeKind.quiz => Icons.quiz_outlined,
  GradeKind.midterm => Icons.assignment_outlined,
  GradeKind.finalExam => Icons.school_outlined,
  GradeKind.assignment => Icons.edit_note_rounded,
  GradeKind.other => Icons.grade_outlined,
};

const lessonsIcon = Icons.school_rounded;

/// The colour of the Lessons card on the Lists tab.
const lessonsCardColor = 0xFF3949AB;
