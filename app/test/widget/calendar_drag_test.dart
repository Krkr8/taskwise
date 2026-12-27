// Dragging a task to another day in the calendar, with the mouse or a finger,
// in every design.
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskwise/data/app_settings.dart';
import 'package:taskwise/data/repositories/task_repository.dart';
import 'package:taskwise/state/providers.dart';
import 'package:taskwise/ui/shared/calendar/day_drop_target.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import 'app_test.dart' show appTest;

final _tuesday = LocalDate(2026, 10, 20);
final _thursday = LocalDate(2026, 10, 22);
const _title = 'Water the plants';

Future<Task> _open(
  WidgetTester tester,
  TaskRepository repo, {
  bool month = false,
  String? rule,
}) async {
  final task = await repo.createTask(
    title: _title,
    dueDate: _tuesday,
    dueTimeMinutes: 10 * 60,
  );
  if (rule != null) {
    await repo.saveTask(task.copyWith(recurrenceRule: () => rule));
  }
  ProviderScope.containerOf(tester.element(find.byType(MaterialApp)))
      .read(shellTabProvider.notifier)
      .select(ShellTab.calendar);
  await tester.pumpAndSettle();
  if (month) {
    final text = find.text('Month');
    await tester.tap(
      text.evaluate().isEmpty ? find.byTooltip('Month') : text.first,
    );
    await tester.pumpAndSettle();
  }
  return task;
}

Finder _chip() => find.byWidgetPredicate(
  (w) => w is DraggableTask && w.item.task.title == _title && w.enabled,
);

Finder _day(LocalDate day) =>
    find.byWidgetPredicate((w) => w is DayDropTarget && w.day == day);

Future<void> _drag(
  WidgetTester tester,
  LocalDate to, {
  PointerDeviceKind kind = PointerDeviceKind.mouse,
  Duration hold = const Duration(milliseconds: 50),
}) async {
  final gesture = await tester.startGesture(
    tester.getCenter(_chip().first),
    kind: kind,
  );
  await tester.pump(hold);
  final end = tester.getCenter(_day(to));
  final start = tester.getCenter(_chip().first);
  for (var i = 1; i <= 8; i++) {
    await gesture.moveTo(Offset.lerp(start, end, i / 8)!);
    await tester.pump(const Duration(milliseconds: 20));
  }
  await gesture.up();
  await tester.pumpAndSettle();
}

void main() {
  for (final design in AppDesign.values) {
    for (final month in [false, true]) {
      appTest(
        '${design.name} ${month ? 'month' : 'week'}: a task moves to another '
        'day, and Undo moves it back',
        (tester, repo) async {
          final task = await _open(tester, repo, month: month);
          await _drag(tester, _thursday);

          var saved = (await repo.getTask(task.id))!;
          expect(saved.dueDate, _thursday);
          expect(saved.dueTimeMinutes, 10 * 60);
          expect(find.textContaining('Moved'), findsOneWidget);
          expect(
            find.descendant(of: _day(_thursday), matching: _chip()),
            findsOneWidget,
          );

          await tester.tap(find.text('Undo'));
          await tester.pumpAndSettle();
          saved = (await repo.getTask(task.id))!;
          expect(saved.dueDate, _tuesday);
          expect(saved.dueTimeMinutes, 10 * 60);
        },
        design: design,
      );
    }
  }

  appTest('a repeat counts from the new day, and Undo brings it back', (
    tester,
    repo,
  ) async {
    final rule = RecurrenceRule(
      frequency: Frequency.weekly,
      start: _tuesday,
    ).toString();
    final task = await _open(tester, repo, rule: rule);
    await _drag(tester, _thursday);
    var saved = (await repo.getTask(task.id))!;
    expect(saved.dueDate, _thursday);
    expect(
      saved.recurrenceRule,
      RecurrenceRule.tryParse(rule)!.withStart(_thursday).toString(),
    );

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    saved = (await repo.getTask(task.id))!;
    expect((saved.dueDate, saved.recurrenceRule), (_tuesday, rule));
  });

  appTest('done tasks and repeats that do not exist yet stay put', (
    tester,
    repo,
  ) async {
    final task = await _open(tester, repo, rule: 'DTSTART=20261020;FREQ=DAILY');
    // The real one only, not the days it will repeat on.
    expect(_chip(), findsOneWidget);
    await repo.setDone(task.id, done: true);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: _day(_tuesday), matching: _chip()),
      findsNothing,
    );
  });

  appTest('dropping it on its own day changes nothing', (tester, repo) async {
    final task = await _open(tester, repo);
    final before = (await repo.getTask(task.id))!.updatedAt;
    await _drag(tester, _tuesday);
    expect((await repo.getTask(task.id))!.updatedAt, before);
    expect(find.text('Undo'), findsNothing);
  });

  appTest('a click that slips by a pixel or two still opens the task', (
    tester,
    repo,
  ) async {
    await _open(tester, repo);
    final at = tester.getCenter(_chip());
    final gesture = await tester.startGesture(
      at,
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveBy(const Offset(2, 1));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(
      ProviderScope.containerOf(tester.element(find.byType(MaterialApp)))
          .read(calendarSelectedTaskIdProvider),
      isNotNull,
    );
  });

  appTest('a finger that swipes scrolls instead', (tester, repo) async {
    final task = await _open(tester, repo);
    await _drag(tester, _thursday, kind: PointerDeviceKind.touch);
    expect((await repo.getTask(task.id))!.dueDate, _tuesday);
  });

  for (final design in AppDesign.values) {
    for (final month in [false, true]) {
      appTest(
        '${design.name} ${month ? 'month' : 'week'}: a finger moves a task '
        'after holding it',
        (tester, repo) async {
          final task = await _open(tester, repo, month: month);
          await _drag(
            tester,
            _thursday,
            kind: PointerDeviceKind.touch,
            hold: const Duration(milliseconds: 600),
          );
          final saved = (await repo.getTask(task.id))!;
          expect((saved.dueDate, saved.dueTimeMinutes), (_thursday, 10 * 60));
          expect(find.textContaining('Moved'), findsOneWidget);
        },
        design: design,
      );
    }
  }
}
