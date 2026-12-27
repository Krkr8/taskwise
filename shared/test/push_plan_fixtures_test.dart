// Checks shared/test/fixtures/push_plan.json against the reminder plan here.
// The server plans the reminders of tasks it changed itself (Claude's, and
// Done on a browser reminder) with its own copy of these rules
// (server/src/push/plan.ts) and checks itself against the same file, so the
// two can't drift apart. Times are what clocks show, in any time zone.
//
// After changing a rule on purpose, write the file again with
//   UPDATE_FIXTURES=1 dart test test/push_plan_fixtures_test.dart
// and the texts in it with the test of the same name in app/.
import 'dart:convert';
import 'dart:io';

import 'package:taskwise_shared/taskwise_shared.dart';
import 'package:test/test.dart';

typedef _Json = Map<String, Object?>;

void main() {
  final file = File('test/fixtures/push_plan.json');
  final fixtures = jsonDecode(file.readAsStringSync()) as _Json;
  final update = Platform.environment.containsKey('UPDATE_FIXTURES');

  for (final item in (fixtures['plans']! as List<Object?>).cast<_Json>()) {
    test('${item['name']}', () {
      final plan = buildPushPlan(
        tasks: [Task.fromJson(item['task']! as _Json)],
        reminders: [
          for (final reminder in (item['reminders']! as List<Object?>))
            Reminder.fromJson(reminder! as _Json),
        ],
        notifiesDevice: (_) => true,
        now: DateTime.parse(item['now']! as String),
        allDayMinutes: item['allDayMinutes']! as int,
        body: (p) => p.occurrence.toIso(),
      );
      final actual = [
        for (final p in plan)
          {
            'key': p.key,
            'fireAt': p.fireAt.toLocal().toIso8601String().substring(0, 16),
            'occurrence': p.body,
          },
      ];
      if (update) item['plan'] = actual;
      expect(actual, item['plan']);
    });
  }

  if (update) {
    tearDownAll(() {
      const encoder = JsonEncoder.withIndent('  ');
      file.writeAsStringSync('${encoder.convert(fixtures)}\n');
    });
  }
}
