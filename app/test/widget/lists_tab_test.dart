// The Lists tab in every design: shown by default, hidden from Settings,
// and opened by a continuing-series notification even while hidden.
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
import 'package:taskwise/ui/shared/location/map_providers.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

final _now = DateTime(2026, 12, 9, 9);

typedef _App = ({
  WidgetTester tester,
  ProviderContainer container,
  SettingsRepository settings,
});

void main() {
  void listsTest(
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

  listsTest('the Lists tab is there by default and opens the lists', (
    app,
  ) async {
    expect(const AppSettings().showListsTab, isTrue);
    await app.tester.tap(find.text('Lists').last);
    await settle(app.tester);
    expect(app.container.read(shellTabProvider), ShellTab.lists);
    expect(find.byKey(const ValueKey('lists-filter-all')), findsOneWidget);
    expect(app.tester.takeException(), isNull);
  });

  listsTest('the Lists tab on a wide screen', (app) async {
    await app.tester.tap(find.text('Lists').last);
    await settle(app.tester);
    expect(find.byKey(const ValueKey('lists-filter-all')), findsOneWidget);
    expect(app.tester.takeException(), isNull);
  }, size: const Size(1280, 800));

  listsTest('hiding the tab while it is open goes back to Tasks', (app) async {
    app.container.read(shellTabProvider.notifier).select(ShellTab.lists);
    await settle(app.tester);
    await app.tester.runAsync(() => app.settings.setShowListsTab(false));
    await settle(app.tester);
    expect(app.container.read(shellTabProvider), ShellTab.tasks);
    expect(find.text('Lists'), findsNothing);
    expect(find.byKey(const ValueKey('lists-filter-all')), findsNothing);
    expect(app.tester.takeException(), isNull);
  });

  listsTest('a notification opens a list item even with the tab hidden', (
    app,
  ) async {
    await app.tester.runAsync(() => app.settings.setShowListsTab(false));
    final repo = app.container.read(listRepositoryProvider);
    // One write at a time, letting the widgets' queries catch up between
    // them: a query the first write wakes runs on the test's fake clock and
    // would hold the database while the second write waits on real time.
    final list = (await app.tester.runAsync(
      () => repo.createList('Anime', ListType.anime, 0xFF1E88E5),
    ))!;
    await settle(app.tester);
    final item = (await app.tester.runAsync(
      () => repo.addItem(list.id, 'One Piece'),
    ))!;
    await settle(app.tester);
    app.container
        .read(openTaskRequestProvider.notifier)
        .request(listTaskId(item.id));
    await settle(app.tester);
    expect(find.byKey(const ValueKey('item-rating')), findsOneWidget);
    expect(find.text('One Piece'), findsWidgets);
    expect(app.container.read(openTaskRequestProvider), isNull);
    expect(app.tester.takeException(), isNull);
  });

  listsTest('Settings has the switch, and still opens', (app) async {
    app.container.read(shellTabProvider.notifier).select(ShellTab.settings);
    await settle(app.tester);
    final toggle = find.widgetWithText(SwitchListTile, 'Show the Lists tab');
    final settingsList = find
        .descendant(
          of: find.byType(ListView).first,
          matching: find.byType(Scrollable),
        )
        .first;
    await app.tester.scrollUntilVisible(toggle, 200, scrollable: settingsList);
    // Up to the top, clear of the phone's bottom bar.
    await app.tester.ensureVisible(toggle);
    await app.tester.pumpAndSettle();
    await app.tester.tap(toggle);
    await settle(app.tester);
    expect(
      (await app.tester.runAsync(app.settings.loadSettings))!.showListsTab,
      isFalse,
    );
    expect(app.container.read(shellTabProvider), ShellTab.settings);
    expect(find.text('Lists'), findsNothing);
  });
}

class _NoGeocoder implements Geocoder {
  @override
  String get attribution => 'test';

  @override
  Future<List<GeocodeResult>> search(String query, {String? language}) async =>
      const [];
}
