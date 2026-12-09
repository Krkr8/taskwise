import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:taskwise/data/db/app_database.dart';
import 'package:taskwise/data/repositories/lesson_repository.dart';
import 'package:taskwise/data/repositories/list_repository.dart';
import 'package:taskwise/data/repositories/settings_repository.dart';
import 'package:taskwise/l10n/app_localizations.dart';
import 'package:taskwise/state/providers.dart';
import 'package:taskwise/ui/shared/lists/lists_home_page.dart';

import '../../data/test_db.dart';

/// The Lists tab on its own, with an in-memory database.
class ListsTestApp {
  ListsTestApp._(this.tester, this.db, this.clock);

  final WidgetTester tester;
  final AppDatabase db;
  final FakeClock clock;

  ListRepository get lists =>
      ListRepository(db, deviceId: 'dev', clock: clock.call);

  LessonRepository get lessons =>
      LessonRepository(db, deviceId: 'dev', clock: clock.call);

  SettingsRepository get settings =>
      SettingsRepository(db, deviceId: 'dev', clock: clock.call);

  static Future<ListsTestApp> start(
    WidgetTester tester, {
    String locale = 'en',
    Size size = const Size(390, 844),
    List<Override> overrides = const [],
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final db = openTestDatabase(forWidgets: true);
    final clock = FakeClock(DateTime(2026, 12, 9, 20));
    final app = ListsTestApp._(tester, db, clock);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          deviceIdProvider.overrideWithValue('dev'),
          clockProvider.overrideWithValue(clock.call),
          ...overrides,
        ],
        child: MaterialApp(
          locale: Locale(locale),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const ListsHomePage(),
        ),
      ),
    );
    addTearDown(() async {
      // Lets drift's stream queries close before the database does.
      await tester.pumpWidget(const SizedBox());
      await db.close();
    });
    await app.settle();
    return app;
  }

  /// Database work runs outside the fake clock: give it real time, then
  /// let the widgets catch up.
  Future<void> settle() async {
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pumpAndSettle();
    }
  }

  Future<void> tap(Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await settle();
  }

  Future<void> tapText(String text) => tap(find.text(text).last);

  Future<void> type(Finder field, String text, {bool submit = false}) async {
    await tester.ensureVisible(field);
    await tester.enterText(field, text);
    if (submit) await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle();
  }

  /// Settles until [finder] finds something (work off the fake clock, like
  /// shrinking a photo, takes a while).
  Future<void> waitFor(Finder finder) async {
    for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
      await settle();
    }
  }

  /// Runs database work for a test's setup or checks.
  Future<T> run<T>(Future<T> Function() work) async =>
      (await tester.runAsync(work)) as T;
}
