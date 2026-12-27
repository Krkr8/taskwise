// Checks the texts in shared/test/fixtures/push_plan.json against the app's.
// See shared/test/push_plan_fixtures_test.dart; UPDATE_FIXTURES=1 writes them.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:taskwise/data/app_settings.dart';
import 'package:taskwise/l10n/app_localizations.dart';
import 'package:taskwise/notifications/reminder_scheduler.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

typedef _Json = Map<String, Object?>;

void main() {
  final file = File('../shared/test/fixtures/push_plan.json');
  final fixtures = jsonDecode(file.readAsStringSync()) as _Json;
  final update = Platform.environment.containsKey('UPDATE_FIXTURES');

  setUpAll(initializeDateFormatting);

  for (final item in (fixtures['texts']! as List<Object?>).cast<_Json>()) {
    test('due ${item['occurrence']}, shown ${item['fireAt']}', () {
      final task = Task.fromJson(item['task']! as _Json);
      final planned = PlannedNotification(
        id: 1,
        taskId: task.id,
        title: task.title,
        occurrence: LocalDate.parse(item['occurrence']! as String),
        fireAt: DateTime.parse(item['fireAt']! as String),
      );
      final actual = {
        for (final language in ['en', 'ar'])
          for (final format in TimeFormat.values)
            '$language ${format.name}': notificationBody(
              lookupAppLocalizations(Locale(language)),
              planned,
              const [],
              format,
              extra: [task],
            ),
      };
      if (update) item['text'] = actual;
      expect(actual, item['text']);
    });
  }

  if (update) {
    tearDownAll(() {
      const encoder = JsonEncoder.withIndent('  ');
      file.writeAsStringSync('${encoder.convert(fixtures)}\n');
    });
  }
}
