import 'dart:async';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskwise/data/app_settings.dart';
import 'package:taskwise/data/db/app_database.dart';
import 'package:taskwise/data/repositories/category_repository.dart';
import 'package:taskwise/data/repositories/place_repository.dart';
import 'package:taskwise/data/repositories/reminder_repository.dart';
import 'package:taskwise/data/repositories/settings_repository.dart';
import 'package:taskwise/data/repositories/task_repository.dart';
import 'package:taskwise/desktop/window_hidden.dart';
import 'package:taskwise/logging/app_log.dart';
import 'package:taskwise/platform/app_target.dart';
import 'package:taskwise/platform/page_reload.dart';
import 'package:taskwise/platform/web_push.dart';
import 'package:taskwise/state/providers.dart';
import 'package:taskwise/sync/sync_api.dart';
import 'package:taskwise/sync/sync_controller.dart';
import 'package:taskwise/sync/sync_engine.dart';
import 'package:taskwise/sync/token_store.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../data/test_db.dart';
import 'fake_server.dart';

class _CountingPush extends NoWebPushClient {
  _CountingPush();
  int unsubscribes = 0;

  @override
  Future<void> unsubscribe() async => unsubscribes++;
}

void main() {
  // The controller listens to app lifecycle events.
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeSyncServer server;
  late AppDatabase db;
  late MemoryTokenStore tokens;
  late ProviderContainer container;
  late String deviceId;
  late _CountingPush push;

  Future<ProviderContainer> start() async {
    push = _CountingPush();
    final c = ProviderContainer(
      overrides: [
        webPushClientProvider.overrideWithValue(push),
        databaseProvider.overrideWithValue(db),
        deviceIdProvider.overrideWithValue(deviceId),
        deviceTypeProvider.overrideWithValue(DeviceType.linux),
        tokenStoreProvider.overrideWithValue(tokens),
        syncHttpClientProvider.overrideWithValue(server.client),
      ],
    );
    // Keep the controller alive and let it load the saved account.
    c.listen(syncControllerProvider, (_, _) {});
    await _settle(c);
    return c;
  }

  SyncController controller() =>
      container.read(syncControllerProvider.notifier);
  SyncState state() => container.read(syncControllerProvider);

  Future<void> signIn({String? secret}) => controller().signIn(
    serverUrl: 'sync.test',
    username: server.username,
    password: server.password,
    deviceName: 'My laptop',
    onOtherAccountData: () async => LocalDataChoice.cancel,
    setupSecret: secret,
  );

  setUp(() async {
    server = FakeSyncServer();
    db = openTestDatabase();
    tokens = MemoryTokenStore();
    deviceId = await ensureThisDevice(
      db,
      type: DeviceType.linux,
      name: 'Fedora Laptop',
    );
    container = await start();
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  test('starts not connected', () {
    expect(state().loaded, isTrue);
    expect(state().connected, isFalse);
  });

  test('signing in uploads existing tasks and names the device', () async {
    final task = await TaskRepository(
      db,
      deviceId: deviceId,
    ).createTask(title: 'Made before sync');
    // Pretend it predates the outbox (a v1 database).
    await db.customStatement('DELETE FROM sync_outbox');

    await signIn();
    await _settle(container);

    expect(state().connected, isTrue);
    expect(state().serverUrl, 'https://sync.test');
    expect(state().phase, SyncPhase.idle);
    expect(state().lastSyncedAt, isNotNull);
    expect(tokens.token, startsWith('tw_'));
    expect(server.record('task', task.id)!['title'], 'Made before sync');
    expect(server.devices[deviceId]!['name'], 'My laptop');
    final local = await db.select(db.devices).getSingle();
    expect(local.name, 'My laptop');
  });

  test('stays signed in after a restart', () async {
    await signIn();
    container.dispose();
    container = await start();
    expect(state().connected, isTrue);
    expect(state().username, server.username);
  });

  test('wrong password throws and stays disconnected', () async {
    await expectLater(
      controller().signIn(
        serverUrl: 'sync.test',
        username: server.username,
        password: 'nope',
        deviceName: 'x',
        onOtherAccountData: () async => LocalDataChoice.cancel,
      ),
      throwsA(isA<SyncHttpException>().having((e) => e.status, 'status', 401)),
    );
    expect(state().connected, isFalse);
    expect(tokens.token, isNull);
  });

  test('a revoked device ends up signed out, keeping its data', () async {
    await signIn();
    await _settle(container);
    server.devices[deviceId]!['deleted'] = true;
    await controller().syncNow();
    expect(state().phase, SyncPhase.signedOut);
    expect(state().connected, isTrue); // Shows "Sign in again".
    expect(tokens.token, isNull);
  });

  test('offline, then back', () async {
    await signIn();
    await _settle(container);
    server.offline = true;
    await controller().syncNow();
    expect(state().phase, SyncPhase.offline);
    server.offline = false;
    await controller().syncNow();
    expect(state().phase, SyncPhase.idle);
  });

  test('signing out revokes this device and forgets the account', () async {
    await signIn();
    await _settle(container);
    await controller().signOut();
    expect(state().connected, isFalse);
    expect(tokens.token, isNull);
    expect(server.devices[deviceId]!['deleted'], isTrue);
    final saved = await SettingsRepository(
      db,
      deviceId: deviceId,
    ).getSyncSettings();
    expect(saved.serverUrl, isNull);
  });

  test('a sync with nothing to send is one request', () async {
    await signIn();
    await _settle(container);
    server.requests.clear();
    await controller().syncNow();
    expect(server.requests, ['GET /sync']);
    expect(state().serverDevices!.single.id, deviceId);
    expect(state().account, (
      username: 'owner',
      owner: true,
      assistants: false,
    ));
  });

  test('many pages still end with the devices and the account', () async {
    await signIn();
    await _settle(container);
    final engine = SyncEngine(
      db: db,
      api: SyncApi(
        baseUrl: 'https://sync.test',
        token: tokens.token,
        client: server.client,
      ),
      deviceId: deviceId,
      pullLimit: 1,
    );
    for (var i = 0; i < 3; i++) {
      await TaskRepository(db, deviceId: deviceId).createTask(title: 'Task $i');
    }
    SyncAccount? account;
    engine.onAccount = (a) => account = a;
    await engine.sync();
    expect(account, (username: 'owner', owner: true, assistants: false));
    expect(engine.serverDevices, hasLength(1));
  });

  test('a server from before accounts is asked for its devices', () async {
    server.beforeAccounts = true;
    await signIn();
    await _settle(container);
    server.requests.clear();
    await controller().syncNow();
    expect(server.requests, ['GET /sync', 'GET /devices']);
    expect(state().serverDevices!.single.id, deviceId);
    expect(state().account, isNull);
    expect(state().phase, SyncPhase.idle);
  });

  test('a paused account stays signed in and syncs again later', () async {
    await signIn();
    await _settle(container);
    server.paused = true;
    await controller().syncNow();
    expect(state().phase, SyncPhase.paused);
    expect(tokens.token, isNotNull);
    server.paused = false;
    await controller().syncNow();
    expect(state().phase, SyncPhase.idle);
  });

  test('syncs every minute in view, every 5 minutes out of it', () {
    const minute = Duration(minutes: 1);
    expect(syncIntervalFor(null), minute);
    expect(syncIntervalFor(AppLifecycleState.resumed), minute);
    // Another window has the focus; Taskwise may still be in view.
    expect(syncIntervalFor(AppLifecycleState.inactive), minute);
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.detached,
    ]) {
      expect(syncIntervalFor(state), minute * 5);
    }
    // In the tray: Windows doesn't report that as hidden.
    expect(
      syncIntervalFor(AppLifecycleState.inactive, windowHidden: true),
      minute * 5,
    );
  });

  testWidgets('hidden for 10 minutes: 2 syncs, and one on coming back', (
    tester,
  ) async {
    // Lets the time pass, and the database and the fake server work.
    Future<void> pass([Duration time = Duration.zero]) async {
      await tester.pump(time);
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump();
      }
    }

    unawaited(signIn());
    await pass();
    await pass(const Duration(seconds: 3));
    int syncs() => server.requests.where((r) => r == 'GET /sync').length;

    void become(AppLifecycleState state) =>
        tester.binding.handleAppLifecycleStateChanged(state);
    become(AppLifecycleState.inactive);
    become(AppLifecycleState.hidden);
    var before = syncs();
    for (var i = 0; i < 10; i++) {
      await pass(const Duration(minutes: 1));
    }
    expect(syncs() - before, 2);

    before = syncs();
    become(AppLifecycleState.inactive);
    become(AppLifecycleState.resumed);
    await pass();
    expect(syncs() - before, 1);

    before = syncs();
    for (var i = 0; i < 3; i++) {
      await pass(const Duration(minutes: 1));
    }
    expect(syncs() - before, 3);

    // Closed to the tray on Windows, which Flutter doesn't report.
    addTearDown(() => windowHidden.value = false);
    windowHidden.value = true;
    before = syncs();
    for (var i = 0; i < 10; i++) {
      await pass(const Duration(minutes: 1));
    }
    expect(syncs() - before, 2);
    container.dispose();
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('a change here goes to the server after 2 seconds', (
    tester,
  ) async {
    Future<void> pass([Duration time = Duration.zero]) async {
      await tester.pump(time);
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump();
      }
    }

    unawaited(signIn());
    await pass();
    await pass(const Duration(seconds: 3));
    final tasks = TaskRepository(db, deviceId: deviceId);
    final task = (await tester.runAsync(
      () => tasks.createTask(title: 'Buy bread'),
    ))!;
    await pass();
    expect(server.record('task', task.id), isNull);
    await pass(const Duration(seconds: 2));
    expect(server.record('task', task.id)!['title'], 'Buy bread');

    // Once is enough: what the server has isn't sent again.
    await pass(const Duration(seconds: 3));
    server.requests.clear();
    await pass(const Duration(seconds: 10));
    expect(server.requests, isEmpty);

    // A second change of the same task goes too.
    await tester.runAsync(() => tasks.setDone(task.id, done: true));
    await pass(const Duration(seconds: 2));
    expect(server.record('task', task.id)!['done'], isTrue);
    container.dispose();
    await tester.pump(const Duration(seconds: 3));
  });

  group('signing out with "remove my tasks"', () {
    late AppTarget? savedTarget;
    late int reloads;

    setUp(() {
      savedTarget = debugAppTargetOverride;
      reloads = 0;
      debugReloadPage = () => reloads++;
    });
    tearDown(() {
      debugAppTargetOverride = savedTarget;
      debugReloadPage = null;
    });

    Future<void> addData() async {
      final tasks = TaskRepository(db, deviceId: deviceId);
      final task = await tasks.createTask(title: 'Private task');
      await tasks.addSubtask(task.id, 'Step');
      final tag = await tasks.findOrCreateTag('home');
      await tasks.setTaskTags(task.id, {tag.id});
      await CategoryRepository(
        db,
        deviceId: deviceId,
      ).createCategory('Work', 0xFF336699);
      await ReminderRepository(
        db,
        deviceId: deviceId,
      ).addAbsolute(task.id, DateTime.utc(2026, 12, 1, 9));
      await PlaceRepository(
        db,
        deviceId: deviceId,
      ).createPlace(name: 'Home', latitude: 52.5, longitude: 13.4);
      await SettingsRepository(
        db,
        deviceId: deviceId,
      ).setLanguage(AppLanguage.ar);
    }

    Future<Map<String, int>> rowCounts() async => {
      for (final table in db.allTables)
        table.actualTableName:
            (await db
                    .customSelect(
                      'SELECT COUNT(*) AS n FROM ${table.actualTableName}',
                    )
                    .getSingle())
                .read<int>('n'),
    };

    test('on the web it empties the database and the stored log, '
        'then reloads the page', () async {
      debugAppTargetOverride = AppTarget.web;
      final store = MemoryKeyValueStore();
      appLog.useStore(store);
      appLog.info('test', 'a line');
      await signIn();
      await _settle(container);
      await addData();
      final before = await rowCounts();
      for (final table in [
        'tasks',
        'subtasks',
        'categories',
        'tags',
        'task_tags',
        'reminders',
        'places',
        'devices',
        'settings',
      ]) {
        expect(before[table], greaterThan(0), reason: table);
      }

      await controller().signOut(removeLocalData: true);
      await pumpEventQueue();

      expect(server.devices[deviceId]!['deleted'], isTrue);
      expect(tokens.token, isNull);
      expect((await rowCounts()).values, everyElement(0));
      expect(store.values, isEmpty);
      expect(reloads, 1);
    });

    test('without it the web keeps everything', () async {
      debugAppTargetOverride = AppTarget.web;
      await signIn();
      await _settle(container);
      await addData();
      await controller().signOut();
      final after = await rowCounts();
      expect(after['tasks'], greaterThan(0));
      expect(after['places'], greaterThan(0));
      expect(reloads, 0);
    });

    test('web sign-out drops the push subscription, even offline', () async {
      debugAppTargetOverride = AppTarget.web;
      await signIn();
      await _settle(container);
      server.offline = true;
      await controller().signOut();
      expect(push.unsubscribes, 1);
      expect(state().connected, isFalse);
    });

    test('native sign-out leaves the push client alone', () async {
      debugAppTargetOverride = AppTarget.linux;
      await signIn();
      await _settle(container);
      await controller().signOut();
      expect(push.unsubscribes, 0);
    });

    test('native apps never remove data on sign-out', () async {
      debugAppTargetOverride = AppTarget.linux;
      await signIn();
      await _settle(container);
      await addData();
      await controller().signOut(removeLocalData: true);
      final after = await rowCounts();
      expect(after['tasks'], greaterThan(0));
      expect(after['settings'], greaterThan(0));
      expect(reloads, 0);
    });
  });

  test('rename and remove devices go through the server', () async {
    await signIn();
    await _settle(container);
    server.devices['other'] = {
      'id': 'other',
      'name': 'Old phone',
      'type': 'ios',
      'lastSeenAt': null,
      'updatedAt': '2026-11-01T10:00:00.000Z',
      'deleted': false,
      'updatedByDevice': null,
    };
    await controller().renameDevice('other', 'Work phone');
    expect((await _deviceNames(db)), containsAll(['My laptop', 'Work phone']));
    await controller().removeDevice('other');
    final live = await (db.select(
      db.devices,
    )..where((d) => d.deleted.not())).get();
    expect(live.map((d) => d.name), ['My laptop']);
  });

  test('the main device: hand it on, take it back with the password', () async {
    await signIn();
    await _settle(container);
    server.devices['other'] = {
      'id': 'other',
      'name': 'iPhone',
      'type': 'ios',
      'lastSeenAt': null,
      'updatedAt': '2026-11-01T10:00:00.000Z',
      'deleted': false,
      'updatedByDevice': null,
    };
    Future<String?> mainId() async => (await (db.select(
      db.devices,
    )..where((d) => d.isMain)).getSingleOrNull())?.id;

    await controller().syncNow();
    expect(await mainId(), deviceId); // The first device to sign in.

    await controller().makeMain('other');
    expect(await mainId(), 'other');
    // No longer main: managing others is refused.
    await expectLater(
      controller().removeDevice('other'),
      throwsA(isA<SyncHttpException>().having((e) => e.status, 'status', 403)),
    );

    await expectLater(
      controller().claimMain('wrong'),
      throwsA(
        isA<SyncHttpException>().having(
          (e) => e.code,
          'code',
          'wrong_password',
        ),
      ),
    );
    expect(state().phase, isNot(SyncPhase.signedOut));
    await controller().claimMain(server.password);
    expect(await mainId(), deviceId);
  });

  test('the banner can be dismissed for good', () async {
    await controller().dismissBanner();
    container.dispose();
    container = await start();
    expect(state().bannerDismissed, isTrue);
  });
}

Future<List<String>> _deviceNames(AppDatabase db) async => [
  for (final d in await db.select(db.devices).get()) d.name,
];

/// Lets pending async work (loading, the first sync) finish.
Future<void> _settle(ProviderContainer container) async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
  final controller = container.read(syncControllerProvider.notifier);
  await controller.syncNow();
}
