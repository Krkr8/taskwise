import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskwise/data/db/app_database.dart';
import 'package:taskwise/data/repositories/settings_repository.dart';
import 'package:taskwise/l10n/app_localizations.dart';
import 'package:taskwise/main.dart' show configureIntl;
import 'package:taskwise/platform/app_target.dart';
import 'package:taskwise/platform/web_launch_params.dart';
import 'package:taskwise/state/providers.dart';
import 'package:taskwise/sync/sync_controller.dart';
import 'package:taskwise/sync/token_store.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../data/test_db.dart';
import '../sync/fake_server.dart';

final accountTestNow = DateTime.utc(2026, 11, 2, 9);

/// A page around [FakeSyncServer] for tests of the account screens. [home] is
/// shown under a button, so the page under test can be popped.
class AccountTestApp {
  AccountTestApp(this.tester, this.server, this.db, this.container);

  final WidgetTester tester;
  final FakeSyncServer server;
  final AppDatabase db;
  final ProviderContainer container;

  /// What the page returned when it closed.
  Object? popped;

  SyncState get sync => container.read(syncControllerProvider);

  Future<void> open(Widget page, {Locale locale = const Locale('en')}) async {
    configureIntl();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async =>
                    popped = await Navigator.of(context)
                        .push<Object?>(MaterialPageRoute(builder: (_) => page)),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await settle();
  }

  /// Pumps while async work (database, fake HTTP) completes.
  Future<void> settle() async {
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 400));
    }
  }

  Future<void> tap(String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.pump();
    await tester.tap(find.text(text));
    await settle();
  }

  Future<void> type(String label, String text) =>
      tester.enterText(find.widgetWithText(TextField, label), text);
}

/// [signedIn]: start signed in to the server.
void accountTest(
  String description,
  Future<void> Function(AccountTestApp app) body, {
  bool signedIn = false,
  bool web = false,
  FakeSyncServer Function()? makeServer,
  List<Object> overrides = const [],
}) => testWidgets(description, (tester) async {
  final savedTarget = debugAppTargetOverride;
  if (web) debugAppTargetOverride = AppTarget.web;
  debugPageOrigin = Uri.parse('https://t.example/app/');
  tester.view
    ..physicalSize = const Size(900, 1400)
    ..devicePixelRatio = 1;
  addTearDown(() {
    debugAppTargetOverride = savedTarget;
    debugPageOrigin = null;
    tester.view.reset();
  });
  final server = makeServer?.call() ?? FakeSyncServer();
  final db = openTestDatabase();
  final type = web ? DeviceType.web : DeviceType.linux;
  final container = (await tester.runAsync(() async {
    final deviceId = await ensureThisDevice(db, type: type, name: 'My PC');
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        deviceIdProvider.overrideWithValue(deviceId),
        deviceTypeProvider.overrideWithValue(type),
        tokenStoreProvider.overrideWithValue(MemoryTokenStore()),
        syncHttpClientProvider.overrideWithValue(server.client),
        clockProvider.overrideWithValue(() => accountTestNow),
        ...overrides.cast(),
      ],
    );
    container.listen(syncControllerProvider, (_, _) {});
    await Future<void>.delayed(const Duration(milliseconds: 20));
    if (signedIn) {
      final controller = container.read(syncControllerProvider.notifier);
      await controller.signIn(
        serverUrl: 'https://my.example',
        username: server.username,
        password: server.password,
        deviceName: 'My PC',
        onOtherAccountData: () async => LocalDataChoice.cancel,
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await controller.syncNow();
    }
    return container;
  }))!;
  await body(AccountTestApp(tester, server, db, container));
  await tester.pumpWidget(const SizedBox.shrink());
  container.dispose();
  await tester.pump(const Duration(seconds: 5));
  await tester.runAsync(db.close);
});
