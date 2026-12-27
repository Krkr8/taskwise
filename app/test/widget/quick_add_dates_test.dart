// Dates typed in quick add, in every design. What counts as a date is
// tested in shared/test/logic/quick_add_test.dart.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskwise/app.dart';
import 'package:taskwise/data/app_settings.dart';
import 'package:taskwise/data/db/app_database.dart';
import 'package:taskwise/data/repositories/reminder_repository.dart';
import 'package:taskwise/data/repositories/settings_repository.dart';
import 'package:taskwise/data/repositories/task_repository.dart';
import 'package:taskwise/main.dart' show configureIntl;
import 'package:taskwise/state/providers.dart';
import 'package:taskwise/ui/designs/design.dart';
import 'package:taskwise/ui/shared/tasks/add_task.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../data/test_db.dart';

/// Tuesday 2026-10-20, 09:00 local.
final _now = DateTime(2026, 10, 20, 9);

class _App {
  _App(this.tester, this.db);

  final WidgetTester tester;
  final AppDatabase db;

  late final tasks = TaskRepository(db, deviceId: 'test', clock: () => _now);
  late final reminders = ReminderRepository(db, deviceId: 'test');

  // Every design has its own QuickAddField.
  final quickAdd = find.byWidgetPredicate(
    (w) => '${w.runtimeType}' == 'QuickAddField',
  );
  late final field = find.descendant(
    of: quickAdd,
    matching: find.byType(TextField),
  );

  Future<void> type(String text) async {
    await tester.enterText(field, text);
    await tester.pumpAndSettle();
  }

  Future<void> enter() async {
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
  }

  Future<List<Task>> all() async => [
    for (final e in (await tester.runAsync(() => tasks.watchEntries().first))!)
      e.task,
  ];

  Future<List<Reminder>> remindersOf(Task task) async =>
      (await tester.runAsync(() => reminders.watchForTask(task.id).first))!;
}

void _appTest(
  String description,
  Future<void> Function(_App app) body, {
  AppDesign design = AppDesign.classic,
  AppLanguage language = AppLanguage.en,
  DefaultReminder reminder = DefaultReminder.none,
}) => testWidgets(description, (tester) async {
  configureIntl();
  tester.view
    ..physicalSize = const Size(400, 800)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final db = openTestDatabase(forWidgets: true);
  final stored = SettingsRepository(db, deviceId: 'test');
  await stored.setLanguage(language);
  await stored.setOpenNewTaskDetails(false);
  await stored.setDefaultReminder(reminder);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        deviceIdProvider.overrideWithValue('test'),
        clockProvider.overrideWithValue(() => _now),
        todayProvider.overrideWithValue(LocalDate.fromDateTime(_now)),
        initialSettingsProvider.overrideWithValue(
          AppSettings(
            language: language,
            openNewTaskDetails: false,
            defaultReminder: reminder,
          ),
        ),
        appDesignProvider.overrideWithValue(design),
      ],
      child: const TaskwiseApp(),
    ),
  );
  await tester.pumpAndSettle();
  await body(_App(tester, db));
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(Duration.zero);
  await db.close();
});

void main() {
  for (final design in AppDesign.values) {
    _appTest('${design.name}: shows the date, then adds the task with it', (
      app,
    ) async {
      expect(find.byType(InputChip), findsNothing);
      await app.type('Math homework tomorrow 5pm');
      expect(find.text('Due: Tomorrow, 5:00 PM'), findsOneWidget);
      await app.enter();
      final task = (await app.all()).single;
      expect(task.title, 'Math homework');
      expect(task.dueDate, LocalDate(2026, 10, 21));
      expect(task.dueTimeMinutes, 17 * 60);
      // Ready for the next one.
      expect(find.byType(InputChip), findsNothing);
      expect(app.tester.widget<TextField>(app.field).focusNode!.hasFocus, true);
    }, design: design);
  }

  _appTest('× keeps the words in the title, for this task only', (app) async {
    await app.type('Watch The Day After Tomorrow');
    await app.tester.tap(
      find.byTooltip('Not a date: keep the words in the title'),
    );
    await app.tester.pumpAndSettle();
    expect(find.byType(InputChip), findsNothing);
    // More typing doesn't bring it back.
    await app.type('Watch the film The Day After Tomorrow');
    expect(find.byType(InputChip), findsNothing);
    await app.enter();
    var task = (await app.all()).single;
    expect(task.title, 'Watch the film The Day After Tomorrow');
    expect(task.dueDate, isNull);
    await app.tasks.deleteTask(task.id);

    await app.type('Pay rent tomorrow');
    expect(find.text('Due: Tomorrow'), findsOneWidget);
    await app.enter();
    task = (await app.all()).single;
    expect(task.title, 'Pay rent');
  });

  _appTest('Arabic', (app) async {
    await app.type('اتصل بسام بكرة الساعة ٥ مساءً');
    expect(find.textContaining('غدًا، 5:00'), findsOneWidget);
    await app.enter();
    final task = (await app.all()).single;
    expect(task.title, 'اتصل بسام');
    expect(task.dueDate, LocalDate(2026, 10, 21));
    expect(task.dueTimeMinutes, 17 * 60);
  }, language: AppLanguage.ar);

  group('the default reminder', () {
    _appTest('is added to a task with a time', (app) async {
      await app.type('Call Sam at 5pm');
      await app.enter();
      final task = (await app.all()).single;
      final reminder = (await app.remindersOf(task)).single;
      expect(reminder.minutesBeforeDue, 15);
    }, reminder: DefaultReminder.min15);

    _appTest('not to one without', (app) async {
      await app.type('Call Sam tomorrow');
      await app.enter();
      final task = (await app.all()).single;
      expect(await app.remindersOf(task), isEmpty);
    }, reminder: DefaultReminder.min15);

    _appTest('also to a task added at a time in the calendar', (app) async {
      // What a tap on an hour does.
      final element = app.tester.element(app.quickAdd);
      final added = addTaskOnDate(
        element,
        element as WidgetRef,
        LocalDate(2026, 10, 22),
        timeMinutes: 600,
      );
      await app.tester.pumpAndSettle();
      expect(find.text('Add a task on Thu, Oct 22, 10:00 AM'), findsOneWidget);
      await app.tester.enterText(
        find.widgetWithText(TextField, 'Task title'),
        'Gym tomorrow',
      );
      await app.tester.tap(find.text('Add'));
      await app.tester.pumpAndSettle();
      expect(await added, isNotNull);
      final task = (await app.all()).single;
      // The day was picked: the words are only words.
      expect(task.title, 'Gym tomorrow');
      expect(task.dueDate, LocalDate(2026, 10, 22));
      expect(await app.remindersOf(task), hasLength(1));
    }, reminder: DefaultReminder.min15);
  });
}
