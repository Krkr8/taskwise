// Checks shared/test/fixtures/recurrence.json against the repeat rules here.
// The server has its own copy of these rules for the Claude connector
// (server/src/mcp/recurrence.ts) and checks itself against the same file
// (server/test/mcp-recurrence.test.ts), so the two can't drift apart.
//
// The shifts depend on the computer's time zone; run all of them with
//   for z in Asia/Baghdad America/New_York Europe/London; do TZ=$z dart test; done
import 'dart:convert';
import 'dart:io';

import 'package:taskwise_shared/taskwise_shared.dart';
import 'package:test/test.dart';

typedef _Json = Map<String, Object?>;

void main() {
  final fixtures = jsonDecode(
    File('test/fixtures/recurrence.json').readAsStringSync(),
  ) as _Json;
  List<_Json> cases(String name) =>
      (fixtures[name]! as List<Object?>).cast<_Json>();

  for (final item in cases('rules')) {
    test('rule ${item['rule']}', () {
      final rule = RecurrenceRule.parse(item['rule']! as String);
      expect(rule.toString(), item['text']);
      final next = (item['next']! as _Json).map(
        (after, _) =>
            MapEntry(after, rule.nextAfter(LocalDate.parse(after))?.toIso()),
      );
      expect(next, item['next']);
      final moved = item['withStart']! as _Json;
      expect(
        rule.withStart(LocalDate.parse(moved['start']! as String)).toString(),
        moved['text'],
      );
    });
  }

  test('invalid rules', () {
    for (final text in (fixtures['invalid']! as List<Object?>).cast<String>()) {
      expect(RecurrenceRule.tryParse(text), isNull, reason: text);
    }
  });

  // The date TaskRepository._spawnNext in the app picks. The ids there come
  // from the app's uuid package (RepositoryBase.derivedId).
  for (final item in cases('copies')) {
    test('next copy of ${item['rule']} on ${item['today']}', () {
      final yesterday = LocalDate.parse(item['today']! as String).addDays(-1);
      final due = switch (item['dueDate']) {
        final String iso => LocalDate.parse(iso),
        _ => null,
      };
      final after = due == null || due.isBefore(yesterday) ? yesterday : due;
      final rule = RecurrenceRule.parse(item['rule']! as String);
      expect(rule.nextAfter(after)?.toIso(), item['nextDate']);
    });
  }

  // Fixed reminders move by whole days on the clock (_shiftDays in the app).
  for (final item in cases('shifts')) {
    test(
      'shift ${item['at']} by ${item['days']} days in ${item['zone']}',
      () {
        final local = DateTime.parse(item['at']! as String).toLocal();
        final moved = DateTime(
          local.year,
          local.month,
          local.day + (item['days']! as int),
          local.hour,
          local.minute,
        ).toUtc();
        expect(moved.toIso8601String(), item['expected']);
      },
      skip: Platform.environment['TZ'] == item['zone']
          ? false
          : 'needs TZ=${item['zone']}',
    );
  }
}
