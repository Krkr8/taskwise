// Classes and exams in every design's calendar (with its filter) and the
// optional Today strip in every design's task list.
import 'package:drift/drift.dart' show DatabaseConnection, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskwise/app.dart';
import 'package:taskwise/data/app_settings.dart';
import 'package:taskwise/data/db/app_database.dart';
import 'package:taskwise/data/repositories/settings_repository.dart';
import 'package:taskwise/location/geocoder.dart';
import 'package:taskwise/main.dart' show configureIntl;
import 'package:taskwise/state/providers.dart';
import 'package:taskwise/ui/shared/lists/lessons/subject_page.dart';
import 'package:taskwise/ui/shared/location/map_providers.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

// Wednesday 9 December 2026, 9:00.
final _now = DateTime(2026, 12, 9, 9);

typedef _App = ({
  WidgetTester tester,
  ProviderContainer container,
  SettingsRepository settings,
});

void main() {
  void lessonsTest(
    String description,
    Future<void> Function(_App app) body, {
    Size size = const Size(390, 844),
  }) {
    for (final design in AppDesign.values) {
      testWidgets('${design.name}: $description', (tester) async {
        configureIntl();
        driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
        tester.view
          ..physicalSize = size
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final db = AppDatabase(
          DatabaseConnection(
            NativeDatabase.memory(),
            closeStreamsSynchronously: true,
          ),
        );
        final settings = SettingsRepository(db, deviceId: 'test');
        await settings.setLanguage(AppLanguage.en);
        await settings.setDesign(design);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              databaseProvider.overrideWithValue(db),
              deviceIdProvider.overrideWithValue('test'),
              clockProvider.overrideWithValue(() => _now),
              todayProvider.overrideWithValue(LocalDate.fromDateTime(_now)),
              initialSettingsProvider.overrideWithValue(
                AppSettings(language: AppLanguage.en, design: design),
              ),
              geocoderProvider.overrideWithValue(_NoGeocoder()),
              mapTilesEnabledProvider.overrideWithValue(false),
            ],
            child: const TaskwiseApp(),
          ),
        );
        await tester.pumpAndSettle();
        final container = ProviderScope.containerOf(
          tester.element(find.byType(MaterialApp)),
        );
        await body((tester: tester, container: container, settings: settings));
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
        await db.close();
      });
    }
  }

  /// Lets database work finish, then the widgets catch up.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pumpAndSettle();
    }
  }

  /// One write per run, letting the widgets' queries catch up in between.
  Future<T> write<T>(_App app, Future<T> Function() work) async {
    final result = (await app.tester.runAsync(work)) as T;
    await settle(app.tester);
    return result;
  }

  /// A semester with "Maths" on Wednesdays at 10:00 (today is one).
  Future<Subject> maths(_App app) async {
    final repo = app.container.read(lessonRepositoryProvider);
    final semester = await write(
      app,
      () => repo.createSemester(
        name: 'Autumn',
        colorValue: 0xFF3949AB,
        start: LocalDate(2026, 11, 2),
        end: LocalDate(2027, 2, 26),
        grading: GradingScale.preset(GradingSystem.semester),
      ),
    );
    final subject = await write(
      app,
      () => repo.addSubject(semester.id, 'Maths'),
    );
    final withClass = subject.copyWith(
      classTimes: const [
        ClassTime(
          id: 'wed',
          weekday: DateTime.wednesday,
          start: 10 * 60,
          end: 11 * 60,
        ),
      ],
    );
    await write(app, () => repo.saveSubject(withClass));
    return withClass;
  }

  Future<void> openTab(_App app, ShellTab tab) async {
    app.container.read(shellTabProvider.notifier).select(tab);
    await settle(app.tester);
  }

  lessonsTest('a class shows in the calendar and opens its subject', (
    app,
  ) async {
    await maths(app);
    await openTab(app, ShellTab.calendar);
    // A phone's week columns shorten titles ("Ma…").
    final chip = find.textContaining('Ma');
    expect(chip, findsWidgets);

    await app.tester.tap(chip.first);
    await settle(app.tester);
    expect(find.byType(SubjectPage), findsOneWidget);
    expect(app.tester.takeException(), isNull);
  });

  lessonsTest('on a wide screen a class opens its subject too', (app) async {
    await maths(app);
    await openTab(app, ShellTab.calendar);
    await app.tester.tap(find.textContaining('Maths').first);
    await settle(app.tester);
    expect(find.byType(SubjectPage), findsOneWidget);
    expect(app.tester.takeException(), isNull);
  }, size: const Size(1280, 800));

  lessonsTest('the calendar filter hides and shows classes', (app) async {
    await maths(app);
    await openTab(app, ShellTab.calendar);
    expect(find.textContaining('Ma'), findsWidgets);

    await app.tester.tap(find.byTooltip('Show in the calendar'));
    await settle(app.tester);
    await app.tester.tap(find.text('Tasks only').last);
    await settle(app.tester);
    expect(find.textContaining('Ma'), findsNothing);
    expect(app.container.read(appSettingsProvider).calendarFilter, 'tasks');

    await app.tester.tap(find.byTooltip('Show in the calendar'));
    await settle(app.tester);
    await app.tester.tap(find.text('Autumn').last);
    await settle(app.tester);
    expect(find.textContaining('Ma'), findsWidgets);
    expect(app.tester.takeException(), isNull);
  });

  lessonsTest('the Today strip is off by default', (app) async {
    await maths(app);
    expect(const AppSettings().showLessonsInTasks, isFalse);
    await openTab(app, ShellTab.tasks);
    expect(find.textContaining('Maths'), findsNothing);
  });

  lessonsTest('Settings turns the Today strip on', (app) async {
    await openTab(app, ShellTab.settings);
    final toggle = find.text('Show lessons in Tasks');
    await app.tester.scrollUntilVisible(
      toggle,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    // Centred, so no bottom bar covers it.
    await Scrollable.ensureVisible(
      app.tester.element(toggle),
      alignment: 0.5,
    );
    await app.tester.pumpAndSettle();
    await app.tester.tap(toggle);
    await settle(app.tester);
    expect(app.container.read(appSettingsProvider).showLessonsInTasks, isTrue);
  });

  lessonsTest('the Today strip shows today\'s class with no tasks today', (
    app,
  ) async {
    await maths(app);
    await write(app, () => app.settings.setShowLessonsInTasks(true));
    await openTab(app, ShellTab.tasks);
    expect(find.text('Maths'), findsOneWidget);
    expect(
      find.textContaining(RegExp('^today', caseSensitive: false)),
      findsWidgets,
    );

    // Marking it from the strip.
    await app.tester.tap(find.byTooltip('Attended'));
    await settle(app.tester);
    final marks = app.container.read(allClassMarksProvider).value!;
    expect(marks.single.state, MarkState.attended);

    // Collapsing Today hides it.
    await write(
      app,
      () => app.container
          .read(collapsedGroupsProvider.notifier)
          .toggle(TaskGroup.today),
    );
    expect(find.text('Maths'), findsNothing);
    expect(app.tester.takeException(), isNull);
  });

  lessonsTest('the Today strip sits under the Today header with tasks', (
    app,
  ) async {
    await maths(app);
    await write(app, () => app.settings.setShowLessonsInTasks(true));
    await write(
      app,
      () => app.container
          .read(taskRepositoryProvider)
          .createTask(title: 'Buy bread', dueDate: LocalDate(2026, 12, 9)),
    );
    await openTab(app, ShellTab.tasks);
    expect(find.text('Maths'), findsOneWidget);
    expect(find.text('Buy bread'), findsOneWidget);
    expect(
      app.tester.getTopLeft(find.text('Maths')).dy,
      lessThan(app.tester.getTopLeft(find.text('Buy bread')).dy),
    );
    await app.tester.tap(find.text('Maths'));
    await settle(app.tester);
    expect(find.byType(SubjectPage), findsOneWidget);
  });
}

class _NoGeocoder implements Geocoder {
  @override
  String get attribution => 'test';

  @override
  Future<List<GeocodeResult>> search(String query, {String? language}) async =>
      const [];
}
