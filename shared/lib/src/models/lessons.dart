import 'dart:convert';

import 'local_date.dart';
import 'sync_record.dart';

/// Equality by JSON, for the Lessons records (their `toJson` lists every
/// field in a fixed order).
mixin _JsonValue {
  Map<String, Object?> toJson();

  @override
  bool operator ==(Object other) =>
      other.runtimeType == runtimeType &&
      jsonEncode((other as _JsonValue).toJson()) == jsonEncode(toJson());

  @override
  int get hashCode => jsonEncode(toJson()).hashCode;
}

T _parseEnum<T extends Enum>(List<T> values, Object? value, T fallback) =>
    values.firstWhere((v) => v.name == value, orElse: () => fallback);

double? _num(Object? value) => (value as num?)?.toDouble();

LocalDate? _date(Object? value) =>
    value == null ? null : LocalDate.parse(value as String);

/// How a semester turns marks into grades. A system from a newer app reads
/// as [custom].
enum GradingSystem {
  custom,
  bologna,
  semester;

  static GradingSystem parse(Object? value) =>
      _parseEnum(values, value, GradingSystem.custom);
}

/// A grade from [min] percent up (to the next band).
final class GradeBand with _JsonValue {
  const GradeBand({required this.label, required this.min});

  factory GradeBand.fromJson(Map<String, Object?> json) => GradeBand(
    label: json['label'] as String? ?? '',
    min: _num(json['min']) ?? 0,
  );

  /// Shown as written, except the preset keys (`excellent`, `veryGood`,
  /// `good`, `fair`, `pass`, `fail`), which the app translates.
  final String label;
  final double min;

  @override
  Map<String, Object?> toJson() => {'label': label, 'min': min};
}

/// A semester's grading: its system, pass mark and grade bands. Every
/// semester keeps its own copy, so editing it (or the defaults) never
/// changes another semester.
final class GradingScale with _JsonValue {
  const GradingScale({
    required this.system,
    required this.passMark,
    this.bands = const [],
  });

  factory GradingScale.fromJson(Map<String, Object?> json) {
    final system = GradingSystem.parse(json['system']);
    return GradingScale(
      system: system,
      passMark: _num(json['passMark']) ?? 50,
      bands: [
        for (final b in json['bands'] as List<Object?>? ?? const [])
          GradeBand.fromJson((b! as Map).cast<String, Object?>()),
      ],
    );
  }

  /// The scale a system starts with.
  factory GradingScale.preset(GradingSystem system) => switch (system) {
    GradingSystem.custom => const GradingScale(
      system: GradingSystem.custom,
      passMark: 50,
    ),
    GradingSystem.bologna => const GradingScale(
      system: GradingSystem.bologna,
      passMark: 50,
      bands: [
        GradeBand(label: 'A', min: 90),
        GradeBand(label: 'B', min: 80),
        GradeBand(label: 'C', min: 70),
        GradeBand(label: 'D', min: 60),
        GradeBand(label: 'E', min: 50),
        GradeBand(label: 'FX', min: 45),
        GradeBand(label: 'F', min: 0),
      ],
    ),
    GradingSystem.semester => const GradingScale(
      system: GradingSystem.semester,
      passMark: 50,
      bands: [
        GradeBand(label: 'excellent', min: 90),
        GradeBand(label: 'veryGood', min: 80),
        GradeBand(label: 'good', min: 70),
        GradeBand(label: 'fair', min: 60),
        GradeBand(label: 'pass', min: 50),
        GradeBand(label: 'fail', min: 0),
      ],
    ),
  };

  final GradingSystem system;

  /// Percent needed to pass.
  final double passMark;
  final List<GradeBand> bands;

  /// The band [percent] falls in (the highest one it reaches).
  GradeBand? bandFor(double percent) {
    GradeBand? best;
    for (final band in bands) {
      if (percent >= band.min && (best == null || band.min > best.min)) {
        best = band;
      }
    }
    return best;
  }

  GradingScale copyWith({
    GradingSystem? system,
    double? passMark,
    List<GradeBand>? bands,
  }) => GradingScale(
    system: system ?? this.system,
    passMark: passMark ?? this.passMark,
    bands: bands ?? this.bands,
  );

  @override
  Map<String, Object?> toJson() => {
    'system': system.name,
    'passMark': passMark,
    'bands': [for (final b in bands) b.toJson()],
  };
}

/// What new semesters and subjects start with (Lessons → Defaults). A
/// synced setting; changing it never changes what was already made.
final class LessonDefaults with _JsonValue {
  const LessonDefaults({
    this.system = GradingSystem.semester,
    this.scales = const {},
    this.absenceLimit = 15,
    this.remindMinutes,
  });

  factory LessonDefaults.fromJson(Map<String, Object?> json) => LessonDefaults(
    system: GradingSystem.parse(json['system']),
    scales: {
      for (final MapEntry(:key, :value)
          in (json['scales'] as Map? ?? const {}).entries)
        if (GradingSystem.values.any((s) => s.name == key))
          GradingSystem.parse(key): GradingScale.fromJson(
            (value as Map).cast<String, Object?>(),
          ),
    },
    absenceLimit: json['absenceLimit'] as int? ?? 15,
    remindMinutes: json['remindMinutes'] as int?,
  );

  /// The defaults stored in [text]; the built-in ones when it's missing or
  /// can't be read.
  static LessonDefaults parse(String? text) {
    if (text == null || text.isEmpty) return const LessonDefaults();
    try {
      return LessonDefaults.fromJson(
        (jsonDecode(text) as Map).cast<String, Object?>(),
      );
    } on Object {
      return const LessonDefaults();
    }
  }

  final GradingSystem system;

  /// Edited scales; a system missing here uses its preset.
  final Map<GradingSystem, GradingScale> scales;

  /// Percent of classes a new subject may miss.
  final int absenceLimit;

  /// Minutes before a class a new subject reminds; null for no reminder.
  final int? remindMinutes;

  GradingScale scaleFor(GradingSystem system) =>
      scales[system] ?? GradingScale.preset(system);

  LessonDefaults copyWith({
    GradingSystem? system,
    Map<GradingSystem, GradingScale>? scales,
    int? absenceLimit,
    int? Function()? remindMinutes,
  }) => LessonDefaults(
    system: system ?? this.system,
    scales: scales ?? this.scales,
    absenceLimit: absenceLimit ?? this.absenceLimit,
    remindMinutes: remindMinutes != null ? remindMinutes() : this.remindMinutes,
  );

  String encode() => jsonEncode(toJson());

  @override
  Map<String, Object?> toJson() => {
    'system': system.name,
    'scales': {
      for (final s in GradingSystem.values)
        if (scales[s] case final scale?) s.name: scale.toJson(),
    },
    'absenceLimit': absenceLimit,
    'remindMinutes': remindMinutes,
  };
}

/// A semester (Lists → Lessons). Synced as record type `semester`.
final class Semester with _JsonValue implements SyncRecord {
  const Semester({
    required this.id,
    required this.name,
    required this.colorValue,
    required this.start,
    required this.end,
    this.totalCredits,
    required this.grading,
    this.sortOrder = 0,
    required this.updatedAt,
    this.deleted = false,
    this.updatedByDevice,
  });

  factory Semester.fromJson(Map<String, Object?> json) => Semester(
    id: json['id']! as String,
    name: json['name'] as String? ?? '',
    colorValue: json['colorValue'] as int? ?? 0xFF607D8B,
    start: LocalDate.parse(json['start']! as String),
    end: LocalDate.parse(json['end']! as String),
    totalCredits: _num(json['totalCredits']),
    grading: switch (json['grading']) {
      final Map<Object?, Object?> g => GradingScale.fromJson(
        g.cast<String, Object?>(),
      ),
      _ => GradingScale.preset(GradingSystem.custom),
    },
    sortOrder: json['sortOrder'] as int? ?? 0,
    updatedAt: JsonFields.parseRequiredDateTime(json['updatedAt']),
    deleted: json['deleted'] as bool? ?? false,
    updatedByDevice: json['updatedByDevice'] as String?,
  );

  @override
  final String id;
  final String name;
  final int colorValue;

  /// First and last day of classes.
  final LocalDate start;
  final LocalDate end;

  /// Credits the semester should add up to; null when not set.
  final double? totalCredits;
  final GradingScale grading;
  final int sortOrder;
  @override
  final DateTime updatedAt;
  @override
  final bool deleted;
  @override
  final String? updatedByDevice;

  Semester copyWith({
    String? name,
    int? colorValue,
    LocalDate? start,
    LocalDate? end,
    double? Function()? totalCredits,
    GradingScale? grading,
    int? sortOrder,
    DateTime? updatedAt,
    bool? deleted,
    String? Function()? updatedByDevice,
  }) => Semester(
    id: id,
    name: name ?? this.name,
    colorValue: colorValue ?? this.colorValue,
    start: start ?? this.start,
    end: end ?? this.end,
    totalCredits: totalCredits != null ? totalCredits() : this.totalCredits,
    grading: grading ?? this.grading,
    sortOrder: sortOrder ?? this.sortOrder,
    updatedAt: updatedAt ?? this.updatedAt,
    deleted: deleted ?? this.deleted,
    updatedByDevice: updatedByDevice != null
        ? updatedByDevice()
        : this.updatedByDevice,
  );

  @override
  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'colorValue': colorValue,
    'start': start.toIso(),
    'end': end.toIso(),
    'totalCredits': totalCredits,
    'grading': grading.toJson(),
    'sortOrder': sortOrder,
    'updatedAt': JsonFields.dateTime(updatedAt),
    'deleted': deleted,
    'updatedByDevice': updatedByDevice,
  };
}

/// A weekly class of a subject: [weekday] 1 (Monday) to 7, [start] and
/// [end] in minutes after midnight.
final class ClassTime with _JsonValue {
  const ClassTime({
    required this.id,
    required this.weekday,
    required this.start,
    required this.end,
    this.room,
  });

  factory ClassTime.fromJson(Map<String, Object?> json) => ClassTime(
    id: json['id']! as String,
    weekday: json['weekday']! as int,
    start: json['start']! as int,
    end: json['end']! as int,
    room: json['room'] as String?,
  );

  /// Stays the same when the time or room changes, so marks keep counting.
  final String id;
  final int weekday;
  final int start;
  final int end;
  final String? room;

  ClassTime copyWith({
    int? weekday,
    int? start,
    int? end,
    String? Function()? room,
  }) => ClassTime(
    id: id,
    weekday: weekday ?? this.weekday,
    start: start ?? this.start,
    end: end ?? this.end,
    room: room != null ? room() : this.room,
  );

  @override
  Map<String, Object?> toJson() => {
    'id': id,
    'weekday': weekday,
    'start': start,
    'end': end,
    'room': room,
  };
}

/// A subject of a semester. Synced as record type `subject`.
final class Subject with _JsonValue implements SyncRecord {
  const Subject({
    required this.id,
    required this.semesterId,
    required this.name,
    this.credits = 0,
    this.classTimes = const [],
    this.absenceLimit = 15,
    this.remindMinutes,
    this.notes = '',
    this.sortOrder = 0,
    required this.updatedAt,
    this.deleted = false,
    this.updatedByDevice,
  });

  factory Subject.fromJson(Map<String, Object?> json) => Subject(
    id: json['id']! as String,
    semesterId: json['semesterId']! as String,
    name: json['name'] as String? ?? '',
    credits: _num(json['credits']) ?? 0,
    classTimes: [
      for (final c in json['classTimes'] as List<Object?>? ?? const [])
        ClassTime.fromJson((c! as Map).cast<String, Object?>()),
    ],
    absenceLimit: json['absenceLimit'] as int? ?? 15,
    remindMinutes: json['remindMinutes'] as int?,
    notes: json['notes'] as String? ?? '',
    sortOrder: json['sortOrder'] as int? ?? 0,
    updatedAt: JsonFields.parseRequiredDateTime(json['updatedAt']),
    deleted: json['deleted'] as bool? ?? false,
    updatedByDevice: json['updatedByDevice'] as String?,
  );

  @override
  final String id;
  final String semesterId;
  final String name;
  final double credits;
  final List<ClassTime> classTimes;

  /// Percent of classes that may be missed.
  final int absenceLimit;

  /// Minutes before each class it reminds; null for no reminder.
  final int? remindMinutes;
  final String notes;
  final int sortOrder;
  @override
  final DateTime updatedAt;
  @override
  final bool deleted;
  @override
  final String? updatedByDevice;

  Subject copyWith({
    String? semesterId,
    String? name,
    double? credits,
    List<ClassTime>? classTimes,
    int? absenceLimit,
    int? Function()? remindMinutes,
    String? notes,
    int? sortOrder,
    DateTime? updatedAt,
    bool? deleted,
    String? Function()? updatedByDevice,
  }) => Subject(
    id: id,
    semesterId: semesterId ?? this.semesterId,
    name: name ?? this.name,
    credits: credits ?? this.credits,
    classTimes: classTimes ?? this.classTimes,
    absenceLimit: absenceLimit ?? this.absenceLimit,
    remindMinutes: remindMinutes != null ? remindMinutes() : this.remindMinutes,
    notes: notes ?? this.notes,
    sortOrder: sortOrder ?? this.sortOrder,
    updatedAt: updatedAt ?? this.updatedAt,
    deleted: deleted ?? this.deleted,
    updatedByDevice: updatedByDevice != null
        ? updatedByDevice()
        : this.updatedByDevice,
  );

  @override
  Map<String, Object?> toJson() => {
    'id': id,
    'semesterId': semesterId,
    'name': name,
    'credits': credits,
    'classTimes': [for (final c in classTimes) c.toJson()],
    'absenceLimit': absenceLimit,
    'remindMinutes': remindMinutes,
    'notes': notes,
    'sortOrder': sortOrder,
    'updatedAt': JsonFields.dateTime(updatedAt),
    'deleted': deleted,
    'updatedByDevice': updatedByDevice,
  };
}

/// How a class went. A state from a newer app reads as [attended].
enum MarkState {
  attended,
  absent,
  cancelled;

  static MarkState parse(Object? value) =>
      _parseEnum(values, value, MarkState.attended);
}

/// One class marked attended, absent or cancelled. Synced as record type
/// `classMark`; its id is derived from the subject, date and class time,
/// so two devices marking the same class make the same record.
final class ClassMark with _JsonValue implements SyncRecord {
  const ClassMark({
    required this.id,
    required this.subjectId,
    required this.date,
    required this.slotId,
    required this.state,
    required this.updatedAt,
    this.deleted = false,
    this.updatedByDevice,
  });

  factory ClassMark.fromJson(Map<String, Object?> json) => ClassMark(
    id: json['id']! as String,
    subjectId: json['subjectId']! as String,
    date: LocalDate.parse(json['date']! as String),
    slotId: json['slotId']! as String,
    state: MarkState.parse(json['state']),
    updatedAt: JsonFields.parseRequiredDateTime(json['updatedAt']),
    deleted: json['deleted'] as bool? ?? false,
    updatedByDevice: json['updatedByDevice'] as String?,
  );

  @override
  final String id;
  final String subjectId;
  final LocalDate date;

  /// The [ClassTime.id] of the class.
  final String slotId;
  final MarkState state;
  @override
  final DateTime updatedAt;
  @override
  final bool deleted;
  @override
  final String? updatedByDevice;

  ClassMark copyWith({
    MarkState? state,
    DateTime? updatedAt,
    bool? deleted,
    String? Function()? updatedByDevice,
  }) => ClassMark(
    id: id,
    subjectId: subjectId,
    date: date,
    slotId: slotId,
    state: state ?? this.state,
    updatedAt: updatedAt ?? this.updatedAt,
    deleted: deleted ?? this.deleted,
    updatedByDevice: updatedByDevice != null
        ? updatedByDevice()
        : this.updatedByDevice,
  );

  @override
  Map<String, Object?> toJson() => {
    'id': id,
    'subjectId': subjectId,
    'date': date.toIso(),
    'slotId': slotId,
    'state': state.name,
    'updatedAt': JsonFields.dateTime(updatedAt),
    'deleted': deleted,
    'updatedByDevice': updatedByDevice,
  };
}

/// How far a lecture got, in order.
enum LectureStatus {
  none,
  attended,
  studied,
  revised;

  static LectureStatus parse(Object? value) =>
      _parseEnum(values, value, LectureStatus.none);
}

/// A lecture of a subject, with its links and notes. Synced as record type
/// `lecture`.
final class Lecture with _JsonValue implements SyncRecord {
  const Lecture({
    required this.id,
    required this.subjectId,
    required this.title,
    this.date,
    this.status = LectureStatus.none,
    this.links = const [],
    this.notes = '',
    this.sortOrder = 0,
    required this.updatedAt,
    this.deleted = false,
    this.updatedByDevice,
  });

  factory Lecture.fromJson(Map<String, Object?> json) => Lecture(
    id: json['id']! as String,
    subjectId: json['subjectId']! as String,
    title: json['title'] as String? ?? '',
    date: _date(json['date']),
    status: LectureStatus.parse(json['status']),
    links: [
      for (final l in json['links'] as List<Object?>? ?? const [])
        if (l is String) l,
    ],
    notes: json['notes'] as String? ?? '',
    sortOrder: json['sortOrder'] as int? ?? 0,
    updatedAt: JsonFields.parseRequiredDateTime(json['updatedAt']),
    deleted: json['deleted'] as bool? ?? false,
    updatedByDevice: json['updatedByDevice'] as String?,
  );

  @override
  final String id;
  final String subjectId;
  final String title;
  final LocalDate? date;
  final LectureStatus status;

  /// Slides, PDFs, recordings: web addresses.
  final List<String> links;
  final String notes;
  final int sortOrder;
  @override
  final DateTime updatedAt;
  @override
  final bool deleted;
  @override
  final String? updatedByDevice;

  Lecture copyWith({
    String? title,
    LocalDate? Function()? date,
    LectureStatus? status,
    List<String>? links,
    String? notes,
    int? sortOrder,
    DateTime? updatedAt,
    bool? deleted,
    String? Function()? updatedByDevice,
  }) => Lecture(
    id: id,
    subjectId: subjectId,
    title: title ?? this.title,
    date: date != null ? date() : this.date,
    status: status ?? this.status,
    links: links ?? this.links,
    notes: notes ?? this.notes,
    sortOrder: sortOrder ?? this.sortOrder,
    updatedAt: updatedAt ?? this.updatedAt,
    deleted: deleted ?? this.deleted,
    updatedByDevice: updatedByDevice != null
        ? updatedByDevice()
        : this.updatedByDevice,
  );

  @override
  Map<String, Object?> toJson() => {
    'id': id,
    'subjectId': subjectId,
    'title': title,
    'date': date?.toIso(),
    'status': status.name,
    'links': links,
    'notes': notes,
    'sortOrder': sortOrder,
    'updatedAt': JsonFields.dateTime(updatedAt),
    'deleted': deleted,
    'updatedByDevice': updatedByDevice,
  };
}

/// What a grade item is. Stored by [jsonName] (`final` is a Dart keyword).
enum GradeKind {
  quiz('quiz'),
  midterm('midterm'),
  finalExam('final'),
  assignment('assignment'),
  other('other');

  const GradeKind(this.jsonName);

  final String jsonName;

  static GradeKind parse(Object? value) =>
      values.firstWhere((k) => k.jsonName == value, orElse: () => other);
}

/// A graded part of a subject (a quiz, the midterm, the final…), each with
/// its own full mark. With a [date] it's also an exam date. Synced as record
/// type `gradeItem`.
final class GradeItem with _JsonValue implements SyncRecord {
  const GradeItem({
    required this.id,
    required this.subjectId,
    required this.name,
    this.kind = GradeKind.other,
    this.score,
    required this.fullMark,
    this.date,
    this.timeMinutes,
    this.remindMinutes,
    this.sortOrder = 0,
    required this.updatedAt,
    this.deleted = false,
    this.updatedByDevice,
  });

  factory GradeItem.fromJson(Map<String, Object?> json) => GradeItem(
    id: json['id']! as String,
    subjectId: json['subjectId']! as String,
    name: json['name'] as String? ?? '',
    kind: GradeKind.parse(json['kind']),
    score: _num(json['score']),
    fullMark: _num(json['fullMark']) ?? 0,
    date: _date(json['date']),
    timeMinutes: json['timeMinutes'] as int?,
    remindMinutes: json['remindMinutes'] as int?,
    sortOrder: json['sortOrder'] as int? ?? 0,
    updatedAt: JsonFields.parseRequiredDateTime(json['updatedAt']),
    deleted: json['deleted'] as bool? ?? false,
    updatedByDevice: json['updatedByDevice'] as String?,
  );

  @override
  final String id;
  final String subjectId;
  final String name;
  final GradeKind kind;

  /// Null until graded.
  final double? score;
  final double fullMark;

  /// The exam's day and time (minutes after midnight; null for all day).
  final LocalDate? date;
  final int? timeMinutes;

  /// Minutes before the exam it reminds; null for no reminder.
  final int? remindMinutes;
  final int sortOrder;
  @override
  final DateTime updatedAt;
  @override
  final bool deleted;
  @override
  final String? updatedByDevice;

  GradeItem copyWith({
    String? name,
    GradeKind? kind,
    double? Function()? score,
    double? fullMark,
    LocalDate? Function()? date,
    int? Function()? timeMinutes,
    int? Function()? remindMinutes,
    int? sortOrder,
    DateTime? updatedAt,
    bool? deleted,
    String? Function()? updatedByDevice,
  }) => GradeItem(
    id: id,
    subjectId: subjectId,
    name: name ?? this.name,
    kind: kind ?? this.kind,
    score: score != null ? score() : this.score,
    fullMark: fullMark ?? this.fullMark,
    date: date != null ? date() : this.date,
    timeMinutes: timeMinutes != null ? timeMinutes() : this.timeMinutes,
    remindMinutes: remindMinutes != null ? remindMinutes() : this.remindMinutes,
    sortOrder: sortOrder ?? this.sortOrder,
    updatedAt: updatedAt ?? this.updatedAt,
    deleted: deleted ?? this.deleted,
    updatedByDevice: updatedByDevice != null
        ? updatedByDevice()
        : this.updatedByDevice,
  );

  @override
  Map<String, Object?> toJson() => {
    'id': id,
    'subjectId': subjectId,
    'name': name,
    'kind': kind.jsonName,
    'score': score,
    'fullMark': fullMark,
    'date': date?.toIso(),
    'timeMinutes': timeMinutes,
    'remindMinutes': remindMinutes,
    'sortOrder': sortOrder,
    'updatedAt': JsonFields.dateTime(updatedAt),
    'deleted': deleted,
    'updatedByDevice': updatedByDevice,
  };
}
