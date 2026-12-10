// Classes and exams in every design's calendar (with its filter), the
// "Classes this week" section and the optional Today strip (new episodes
// and exams) in every design's task list.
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
import 'package:taskwise/ui/shared/lists/lists_tab.dart';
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

  lessonsTest('a class in the calendar offers its marks and its subject', (
    app,
  ) async {
    await maths(app);
    await openTab(app, ShellTab.calendar);
    // A phone's week columns shorten titles ("Ma…").
    final chip = find.textContaining('Ma');
    expect(chip, findsWidgets);

    await app.tester.tap(chip.first);
    await settle(app.tester);
    expect(find.byType(ClassMarkSheet), findsOneWidget);
    await app.tester.tap(find.byKey(const ValueKey('mark-attended')));
    await settle(app.tester);
    final marks = app.container.read(allClassMarksProvider).value!;
    expect(marks.single.state, MarkState.attended);
    expect(marks.single.date, LocalDate(2026, 12, 9));

    await app.tester.tap(find.byKey(const ValueKey('open-subject')));
    await settle(app.tester);
    expect(find.byType(SubjectPage), findsOneWidget);
    expect(app.tester.takeException(), isNull);
  });

  lessonsTest('on a wide screen a class offers its marks too', (app) async {
    await maths(app);
    await openTab(app, ShellTab.calendar);
    await app.tester.tap(find.textContaining('Maths').first);
    await settle(app.tester);
    expect(find.byType(ClassMarkSheet), findsOneWidget);
    await app.tester.tap(find.byKey(const ValueKey('open-subject')));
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

  lessonsTest('this week\'s classes have their own section, with buttons', (
    app,
  ) async {
    await maths(app);
    await openTab(app, ShellTab.tasks);
    expect(
      find.textContaining(RegExp('^classes this week', caseSensitive: false)),
      findsOneWidget,
    );
    expect(find.text('Maths'), findsOneWidget);
    expect(find.text('Attended'), findsOneWidget);
    expect(find.text('Absent'), findsOneWidget);
    expect(find.text('Cancelled'), findsOneWidget);

    await app.tester.tap(find.text('Absent'));
    await settle(app.tester);
    var marks = app.container.read(allClassMarksProvider).value!;
    expect(marks.single.state, MarkState.absent);
    // A marked class stays in the section.
    expect(find.text('Maths'), findsOneWidget);

    // Tapping the chosen one again clears it.
    await app.tester.tap(find.text('Absent'));
    await settle(app.tester);
    marks = app.container.read(allClassMarksProvider).value!;
    expect(marks, isEmpty);

    // Collapsing the section hides the classes.
    await write(
      app,
      () => app.container
          .read(collapsedGroupsProvider.notifier)
          .toggle(TaskGroup.classes),
    );
    expect(find.text('Maths'), findsNothing);
    expect(
      find.textContaining(RegExp('^classes this week', caseSensitive: false)),
      findsOneWidget,
    );
    expect(app.tester.takeException(), isNull);
  });

  lessonsTest('the section comes after Today, and a class opens its subject', (
    app,
  ) async {
    await maths(app);
    await write(
      app,
      () => app.container
          .read(taskRepositoryProvider)
          .createTask(title: 'Buy bread', dueDate: LocalDate(2026, 12, 9)),
    );
    await openTab(app, ShellTab.tasks);
    expect(
      app.tester.getTopLeft(find.text('Buy bread')).dy,
      lessThan(app.tester.getTopLeft(find.text('Maths')).dy),
    );
    await app.tester.tap(find.text('Maths'));
    await settle(app.tester);
    expect(find.byType(SubjectPage), findsOneWidget);
  });

  lessonsTest('no classes this week, no section', (app) async {
    await openTab(app, ShellTab.tasks);
    expect(
      find.textContaining(RegExp('^classes this week', caseSensitive: false)),
      findsNothing,
    );
  });

  lessonsTest('the Today strip is off by default, and has no classes', (
    app,
  ) async {
    await maths(app);
    expect(const AppSettings().showLessonsInTasks, isFalse);
    await write(app, () => app.settings.setShowLessonsInTasks(true));
    expect(app.container.read(todayExtrasProvider), isEmpty);
  });

  lessonsTest('Settings turns the Today strip on', (app) async {
    await openTab(app, ShellTab.settings);
    final toggle = find.text('New episodes and exams in Today');
    await app.tester.scrollUntilVisible(
      toggle,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    // Centred, so no bottom bar covers it.
    await Scrollable.ensureVisible(app.tester.element(toggle), alignment: 0.5);
    await app.tester.pumpAndSettle();
    await app.tester.tap(toggle);
    await settle(app.tester);
    expect(app.container.read(appSettingsProvider).showLessonsInTasks, isTrue);
  });
}

class _NoGeocoder implements Geocoder {
  @override
  String get attribution => 'test';

  @override
  Future<List<GeocodeResult>> search(String query, {String? language}) async =>
      const [];
}
