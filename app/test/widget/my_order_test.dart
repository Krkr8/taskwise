// "My order", links in notes and the keyboard shortcuts, in every design.
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskwise/data/app_settings.dart';
import 'package:taskwise/data/repositories/task_repository.dart';
import 'package:taskwise/state/providers.dart';
import 'package:taskwise/ui/shared/tasks/task_order.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import 'app_test.dart' show appTest;

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));

Future<void> _myOrder(WidgetTester tester) async {
  await _container(tester).read(taskSortProvider.notifier).set(TaskSort.manual);
  await tester.pumpAndSettle();
}

/// The titles on the page from top to bottom.
List<String> _shown(WidgetTester tester, List<String> titles) =>
    [...titles]..sort(
      (a, b) => tester
          .getTopLeft(find.text(a).first)
          .dy
          .compareTo(tester.getTopLeft(find.text(b).first).dy),
    );

Finder _handle(String title) => find.descendant(
  of: find.ancestor(of: find.text(title), matching: find.byType(OrderHandle)),
  matching: find.byIcon(Icons.drag_indicator),
);

Future<void> _dragTo(
  WidgetTester tester,
  String title,
  double dy, {
  PointerDeviceKind kind = PointerDeviceKind.touch,
}) async {
  final gesture = await tester.startGesture(
    tester.getCenter(_handle(title)),
    kind: kind,
  );
  await tester.pump(const Duration(milliseconds: 20));
  for (var i = 0; i < 10; i++) {
    await gesture.moveBy(Offset(0, dy / 10));
    await tester.pump(const Duration(milliseconds: 20));
  }
  await gesture.up();
  await tester.pumpAndSettle();
}

void main() {
  const titles = ['Alpha', 'Bravo', 'Charlie'];

  Future<List<Task>> three(WidgetTester tester, TaskRepository repo) async {
    final tasks = [for (final t in titles) await repo.createTask(title: t)];
    await tester.pumpAndSettle();
    return tasks;
  }

  for (final design in AppDesign.values) {
    appTest('${design.name}: a task is dragged to another place', (
      tester,
      repo,
    ) async {
      final tasks = await three(tester, repo);
      expect(find.byIcon(Icons.drag_indicator), findsNothing);
      await _myOrder(tester);
      expect(find.byIcon(Icons.drag_indicator), findsNWidgets(3));
      final before = _shown(tester, titles);

      final height =
          tester.getCenter(_handle(before[1])).dy -
          tester.getCenter(_handle(before[0])).dy;
      await _dragTo(tester, before[0], height * 1.2);
      final after = [before[1], before[0], before[2]];
      expect(_shown(tester, titles), after);

      // Past the end of its section: it stays in it, at the edge.
      await _dragTo(
        tester,
        after[0],
        height * 5,
        kind: PointerDeviceKind.mouse,
      );
      expect(_shown(tester, titles), [before[0], before[2], before[1]]);

      // It's saved, not only shown.
      final saved = [for (final t in tasks) (await repo.getTask(t.id))!]
        ..sort((a, b) => orderOf(a).compareTo(orderOf(b)));
      expect(saved.map((t) => t.title), [before[0], before[2], before[1]]);
      expect(tester.takeException(), isNull);
    }, design: design);

    appTest('${design.name}: the links in the notes open', (
      tester,
      repo,
    ) async {
      final opened = <String>[];
      const channel = MethodChannel('plugins.flutter.io/url_launcher');
      final messenger = tester.binding.defaultBinaryMessenger
        ..setMockMethodCallHandler(channel, (call) async {
          final url = (call.arguments as Map)['url'] as String;
          opened.add(url);
          return !url.contains('broken');
        });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await repo.createTask(
        title: 'Read',
        notes: 'https://example.com/a, then https://broken.example.com',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Read'));
      await tester.pumpAndSettle();

      final link = find.widgetWithText(ActionChip, 'example.com/a');
      await tester.scrollUntilVisible(
        link,
        200,
        scrollable: find
            .ancestor(
              of: find.widgetWithText(TextField, 'Read'),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      await tester.tap(link);
      await tester.pumpAndSettle();
      expect(opened, ['https://example.com/a']);
      expect(find.text("Couldn't open the link."), findsNothing);

      await tester.tap(find.widgetWithText(ActionChip, 'broken.example.com'));
      await tester.pumpAndSettle();
      expect(find.text("Couldn't open the link."), findsOneWidget);
    }, design: design);
  }

  appTest('finished tasks and other orders have no handle', (
    tester,
    repo,
  ) async {
    final tasks = await three(tester, repo);
    await repo.setDone(tasks.first.id, done: true);
    await _container(tester)
        .read(collapsedGroupsProvider.notifier)
        .toggle(TaskGroup.completed);
    await _myOrder(tester);
    expect(find.text('Alpha'), findsWidgets);
    expect(find.byIcon(Icons.drag_indicator), findsNWidgets(2));

    await _container(tester)
        .read(taskSortProvider.notifier)
        .set(TaskSort.title);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.drag_indicator), findsNothing);
  });

  appTest('a screen reader moves a task with actions', (tester, repo) async {
    final semantics = tester.ensureSemantics();
    await three(tester, repo);
    await _myOrder(tester);
    final before = _shown(tester, titles);
    final node = tester.getSemantics(_handle(before[1]));
    final up = node.getSemanticsData().customSemanticsActionIds!.firstWhere(
      (id) => CustomSemanticsAction.getAction(id)!.label == 'Move up',
    );
    tester.binding.performSemanticsAction(
      SemanticsActionEvent(
        type: SemanticsAction.customAction,
        nodeId: node.id,
        viewId: tester.view.viewId,
        arguments: up,
      ),
    );
    await tester.pumpAndSettle();
    expect(_shown(tester, titles), [before[1], before[0], before[2]]);
    semantics.dispose();
  });

  for (final design in [AppDesign.classic, AppDesign.slate]) {
    appTest('${design.name}: keyboard shortcuts', (tester, repo) async {
      await three(tester, repo);
      Future<void> press(LogicalKeyboardKey key, {bool ctrl = true}) async {
        if (ctrl) await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(key);
        if (ctrl) await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();
      }

      bool focused(String hint) => tester
          .widget<EditableText>(
            find.descendant(
              of: find.widgetWithText(TextField, hint),
              matching: find.byType(EditableText),
            ),
          )
          .focusNode
          .hasFocus;

      final container = _container(tester);
      await press(LogicalKeyboardKey.digit2);
      expect(container.read(shellTabProvider), ShellTab.calendar);
      await press(LogicalKeyboardKey.keyN);
      expect(container.read(shellTabProvider), ShellTab.tasks);
      expect(focused('Add a task and press Enter'), isTrue);
      await press(LogicalKeyboardKey.keyF);
      expect(focused('Search tasks'), isTrue);

      await tester.tap(find.text('Alpha'));
      await tester.pumpAndSettle();
      expect(container.read(selectedTaskIdProvider), isNotNull);
      await press(LogicalKeyboardKey.escape, ctrl: false);
      expect(container.read(selectedTaskIdProvider), isNull);
    }, design: design);
  }
}
