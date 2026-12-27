// Checks shared/test/fixtures/lessons.json against the rules here. The
// server has its own copy of them for the assistants
// (server/src/mcp/lessons.ts and server/src/push/refresh.ts) and checks
// itself against the same file, so the two can't drift apart. Times are what
// clocks show, in any time zone.
//
// After changing a rule on purpose, write the file again with
//   UPDATE_FIXTURES=1 dart test test/lessons_fixtures_test.dart
// The ids in it are the app's: app/test/data/list_ids_fixtures_test.dart.
import 'dart:convert';
import 'dart:io';

import 'package:taskwise_shared/taskwise_shared.dart';
import 'package:test/test.dart';

typedef _Json = Map<String, Object?>;

final _t = DateTime.utc(2026, 1, 1);

void main() {
  final file = File('test/fixtures/lessons.json');
  final fixtures = jsonDecode(file.readAsStringSync()) as _Json;
  final update = Platform.environment.containsKey('UPDATE_FIXTURES');
  Iterable<_Json> list(_Json from, String name) =>
      (from[name]! as List<Object?>).cast<_Json>();

  void check(_Json item, String field, Object? actual) {
    if (update) item[field] = actual;
    expect(actual, item[field], reason: field);
  }

  GradingScale scaleOf(_Json json) =>
      GradingScale.preset(GradingSystem.parse(json['system']));

  Semester semesterOf(_Json json) => Semester(
    id: 'sem',
    name: 'Spring',
    colorValue: 1,
    start: LocalDate.parse(json['start']! as String),
    end: LocalDate.parse(json['end']! as String),
    grading: GradingScale.preset(GradingSystem.custom),
    updatedAt: _t,
  );

  Subject subjectOf(_Json json) => Subject(
    id: 'math',
    semesterId: 'sem',
    name: 'Maths',
    classTimes: [
      for (final c in list(json, 'classTimes')) ClassTime.fromJson(c),
    ],
    absenceLimit: json['absenceLimit'] as int? ?? 15,
    remindMinutes: json['remind'] as int?,
    updatedAt: _t,
  );

  List<ClassMark> marksOf(_Json json) => [
    for (final m in list(json, 'marks'))
      ClassMark(
        id: '$m',
        subjectId: 'math',
        date: LocalDate.parse(m['date']! as String),
        slotId: m['slotId']! as String,
        state: MarkState.parse(m['state']),
        updatedAt: _t,
      ),
  ];

  test('the scales systems start with', () {
    for (final item in list(fixtures, 'scales')) {
      check(item, 'scale', scaleOf(item).toJson());
    }
  });

  for (final item in list(fixtures, 'absences')) {
    test('absences: ${item['name']}', () {
      final sum = absences(subjectOf(item), semesterOf(item), marksOf(item));
      check(item, 'result', {
        'absent': sum.absent,
        'attended': sum.attended,
        'total': sum.total,
        'percent': sum.percent,
        'level': sum.level.name,
        'other': sum.other.length,
      });
    });
  }

  for (final item in list(fixtures, 'grades')) {
    test('grades: ${item['name']}', () {
      final items = [
        for (final (i, g) in list(item, 'items').indexed)
          GradeItem(
            id: 'g$i',
            subjectId: 'math',
            name: 'g$i',
            score: (g['score'] as num?)?.toDouble(),
            fullMark: (g['fullMark']! as num).toDouble(),
            updatedAt: _t,
          ),
      ];
      final scale = scaleOf(item);
      final grade = subjectGrade(items, scale);
      check(
        item,
        'grade',
        grade == null
            ? null
            : {
                'percent': grade.percent,
                'band': grade.band?.label,
                'passed': grade.passed,
                'scored': grade.scored,
                'full': grade.full,
              },
      );
      check(item, 'needed', [
        for (final target in [scale.passMark, 70.0, 100.0])
          switch (needed(items, target: target)) {
            null => null,
            AlreadyThere() => 'already_there',
            OutOfReach() => 'out_of_reach',
            NeedPoints(:final points, :final ofRemaining) => [
              points,
              ofRemaining,
            ],
          },
      ]);
    });
  }

  test('averages', () {
    for (final item in list(fixtures, 'averages')) {
      check(
        item,
        'average',
        average([
          for (final s
              in (item['subjects']! as List<Object?>).cast<List<Object?>>())
            (
              credits: (s[0]! as num).toDouble(),
              grade: s[1] == null
                  ? null
                  : SubjectGrade(
                      percent: (s[1]! as num).toDouble(),
                      band: null,
                      passed: true,
                      scored: 0,
                      full: 0,
                    ),
            ),
        ]),
      );
    }
  });

  for (final item in list(fixtures, 'plans')) {
    test('reminders: ${item['name']}', () {
      final now = DateTime.parse(item['now']! as String);
      final sources = lessonReminderSources(
        semesters: [semesterOf(item)],
        subjects: [subjectOf(item)],
        marks: marksOf(item),
        gradeItems: [
          for (final g in list(item, 'items'))
            GradeItem(
              id: g['id']! as String,
              subjectId: 'math',
              name: g['name']! as String,
              fullMark: 10,
              date: g['date'] == null
                  ? null
                  : LocalDate.parse(g['date']! as String),
              timeMinutes: g['time'] as int?,
              remindMinutes: g['remind'] as int?,
              updatedAt: _t,
            ),
        ],
        today: LocalDate.fromDateTime(now),
        // As list_reminders.dart in the app writes them.
        classTitle: (subject, slot) =>
            slot.room == null ? subject.name : '${subject.name} · ${slot.room}',
        examTitle: (item, subject) => '${item.name}: ${subject.name}',
      );
      final plan = buildPushPlan(
        tasks: sources.tasks,
        reminders: sources.reminders,
        notifiesDevice: (_) => true,
        now: now,
        skip: sources.skip,
        body: (p) => p.occurrence.toIso(),
      );
      check(item, 'plan', [
        for (final p in plan)
          {
            'key': p.key,
            'taskId': p.taskId,
            'title': p.title,
            'fireAt': p.fireAt.toLocal().toIso8601String().substring(0, 16),
            'occurrence': p.body,
          },
      ]);
    });
  }

  if (update) {
    tearDownAll(() {
      const encoder = JsonEncoder.withIndent('  ');
      file.writeAsStringSync('${encoder.convert(fixtures)}\n');
    });
  }
}
