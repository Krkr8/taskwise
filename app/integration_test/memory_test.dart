// How much memory the app uses (resident set size, RSS): at start, with
// 2,000 tasks, and while tasks are added from the quick-add field with
// "Open details of a new task" on and off. See docs/performance.md.
//
// In a profile build (like the real app; the numbers to go by):
//
//   cd app && flutter drive --profile -d linux \
//     --driver=test_driver/integration_test.dart \
//     --target=integration_test/memory_test.dart
//
// Add --dart-define=TASKS=<n> for another number of tasks, and
// --dart-define=ADDS=<n> for how many tasks each step adds (20). The test
// framework runs inside the app, so the numbers are a few MB above a real
// release build's.
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:taskwise/data/db/app_database.dart';
import 'package:taskwise/state/providers.dart';

import 'helpers.dart';
import 'performance_test.dart' show seed, taskCount;

/// How many tasks each step adds.
const adds = int.fromEnvironment('ADDS', defaultValue: 20);

const _mb = 1024 * 1024;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('memory use', (tester) async {
    final rows = <(String, int)>[];
    void note(String step) => rows.add((step, ProcessInfo.currentRss));

    // A database file on a background isolate, as in the real app.
    final dir = await Directory.systemTemp.createTemp('taskwise-memory');
    final db = await startApp(
      tester,
      database: AppDatabase(
        NativeDatabase.createInBackground(File('${dir.path}/memory.sqlite')),
      ),
      openNewTaskDetails: true,
    );
    final container = containerOf(tester);
    note('started, no tasks');

    await seed(db, container.read(todayProvider));
    await waitUntil(
      tester,
      () =>
          (container.read(taskEntriesProvider).value?.length ?? 0) >= taskCount,
      what: 'the seeded tasks',
    );
    note('$taskCount tasks in the list');

    Future<void> addTasks(String look, {required bool phone}) async {
      for (var i = 1; i <= adds; i++) {
        final title = 'Memory $look $i';
        await _quickAdd(tester, title);
        // The details' title field.
        expect(find.widgetWithText(TextField, title), findsOneWidget);
        if (phone) {
          // The details are a page of their own: go back to the list.
          await tester.binding.handlePopRoute();
        } else {
          container.read(selectedTaskIdProvider.notifier).select(null);
        }
        await settle(tester);
      }
    }

    // Desktop: the details open in the panel beside the list.
    expect(find.byIcon(Icons.close), findsNothing);
    await addTasks('desktop', phone: false);
    note('+$adds tasks, details open (desktop)');

    // Phone: the details open as a page.
    tester.view
      ..devicePixelRatio = 2
      ..physicalSize = const Size(390, 844) * 2;
    await settle(tester);
    await addTasks('phone', phone: true);
    note('+$adds tasks, details open (phone)');

    await container
        .read(settingsRepositoryProvider)
        .setOpenNewTaskDetails(false);
    await settle(tester);
    for (var i = 1; i <= adds; i++) {
      await _quickAdd(tester, 'Memory closed $i');
    }
    note('+$adds tasks, details closed (phone)');

    // Once more with the details: memory that keeps growing would be a leak.
    await container
        .read(settingsRepositoryProvider)
        .setOpenNewTaskDetails(true);
    await settle(tester);
    await addTasks('phone again', phone: true);
    note('+$adds tasks, details open again (phone)');

    final first = rows.first.$2;
    final table = StringBuffer()
      ..writeln('| step | RSS (MB) | change (MB) |')
      ..writeln('|---|---|---|');
    for (final (step, rss) in rows) {
      final change = (rss - first) / _mb;
      table.writeln(
        '| $step | ${(rss / _mb).toStringAsFixed(1)} | '
        '${change >= 0 ? '+' : ''}${change.toStringAsFixed(1)} |',
      );
    }
    table.writeln(
      '\nPeak RSS: ${(ProcessInfo.maxRss / _mb).toStringAsFixed(1)} MB',
    );
    // ignore: avoid_print
    print(table);

    tester.view.reset();
    await tester.pumpWidget(const SizedBox.shrink());
    await db.close();
    await dir.delete(recursive: true);
  }, timeout: const Timeout(Duration(minutes: 15)));
}

/// Adds a task from the quick-add field, typing as the keyboard would
/// (enterText doesn't reach the field in a profile build).
Future<void> _quickAdd(WidgetTester tester, String title) async {
  final field = find.widgetWithText(TextField, 'Add a task and press Enter');
  await tester.tap(field);
  await settle(tester);
  tester.state<EditableTextState>(
      find.descendant(of: field, matching: find.byType(EditableText)),
    )
    ..userUpdateTextEditingValue(
      TextEditingValue(
        text: title,
        selection: TextSelection.collapsed(offset: title.length),
      ),
      SelectionChangedCause.keyboard,
    )
    ..performAction(TextInputAction.done);
  await settle(tester);
}
