import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:taskwise/data/app_settings.dart';
import 'package:taskwise/data/db/app_database.dart';
import 'package:taskwise/data/repositories/category_repository.dart';
import 'package:taskwise/data/repositories/reminder_repository.dart';
import 'package:taskwise/data/repositories/settings_repository.dart';
import 'package:taskwise/data/repositories/task_repository.dart';
import 'package:taskwise/platform/app_target.dart';
import 'package:taskwise/platform/web_push.dart';
import 'package:taskwise/state/providers.dart';
import 'package:taskwise/sync/sync_controller.dart';
import 'package:taskwise/sync/token_store.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../data/test_db.dart';
import 'fake_server.dart';

/// One address; who answers depends on [current] (one fake per account).
class _Switch extends http.BaseClient {
  _Switch(this.current);
  FakeSyncServer current;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      current.client.send(request);
}

/// A device where one person signed out and another signs in must not upload
/// the first one's tasks to the second one's account unasked.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeSyncServer sam;
  late FakeSyncServer alex;
  late _Switch client;
  late AppDatabase db;
  late MemoryTokenStore tokens;
  late ProviderContainer container;
  late String deviceId;

  SyncController controller() =>
      container.read(syncControllerProvider.notifier);
  SyncState state() => container.read(syncControllerProvider);
  TaskRepository tasks() => TaskRepository(db, deviceId: deviceId);
  SettingsRepository settings() => SettingsRepository(db, deviceId: deviceId);

  Future<void> settle() async {
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    await controller().syncNow();
  }

  Future<void> start() async {
    container = ProviderContainer(
      overrides: [
        webPushClientProvider.overrideWithValue(const NoWebPushClient()),
        databaseProvider.overrideWithValue(db),
        deviceIdProvider.overrideWithValue(deviceId),
        deviceTypeProvider.overrideWithValue(DeviceType.linux),
        tokenStoreProvider.overrideWithValue(tokens),
        syncHttpClientProvider.overrideWithValue(client),
      ],
    );
    container.listen(syncControllerProvider, (_, _) {});
    await settle();
  }

  /// Signs in to [who]; returns whether it worked, and how often it asked.
  Future<({bool signedIn, int asked})> signIn(
    FakeSyncServer who, {
    LocalDataChoice answer = LocalDataChoice.cancel,
    String? username,
    void Function()? onAsked,
  }) async {
    client.current = who;
    var asked = 0;
    final signedIn = await controller().signIn(
      serverUrl: 'sync.test',
      username: username ?? who.username,
      password: who.password,
      deviceName: 'PC',
      onOtherAccountData: () async {
        asked++;
        onAsked?.call();
        return answer;
      },
    );
    await settle();
    return (signedIn: signedIn, asked: asked);
  }

  Future<List<String>> localTasks() async =>
      [for (final e in await tasks().watchEntries().first) e.task.title]
        ..sort();
  List<String> tasksAt(FakeSyncServer server) => [
    for (final MapEntry(key: (type, _), value: (_, record))
        in server.records.entries)
      if (type == 'task') record['title']! as String,
  ]..sort();

  void addAt(FakeSyncServer server, String title) {
    final task = Task(
      id: 'task-$title',
      title: title,
      createdAt: DateTime.utc(2026, 11),
      updatedAt: DateTime.utc(2026, 11),
    );
    server.records[('task', task.id)] = (++server.seq, task.toJson());
  }

  setUp(() async {
    sam = FakeSyncServer(username: 'sam');
    alex = FakeSyncServer(username: 'alex');
    client = _Switch(sam);
    db = openTestDatabase();
    tokens = MemoryTokenStore();
    deviceId = await ensureThisDevice(db, type: DeviceType.linux, name: 'PC');
    await start();
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  /// Sam used this device and signed out; Sam's tasks are still here.
  Future<void> samWasHere() async {
    await signIn(sam);
    final task = await tasks().createTask(title: "Sam's task");
    await tasks().addSubtask(task.id, 'Step');
    await ReminderRepository(
      db,
      deviceId: deviceId,
    ).addAbsolute(task.id, DateTime.utc(2027));
    await settings().setWeekStart(WeekStart.saturday);
    await settings().setLanguage(AppLanguage.ar);
    await settle();
    await controller().signOut();
    // Not synced any more.
    await tasks().createTask(title: "Sam's later task");
    addAt(alex, "Alex's task");
  }

  test('never signed in: no question, and the tasks upload', () async {
    await tasks().createTask(title: 'Made before');
    final result = await signIn(sam);
    expect(result, (signedIn: true, asked: 0));
    expect(tasksAt(sam), ['Made before']);
  });

  test('the same account again: no question, whatever the case', () async {
    await samWasHere();
    final result = await signIn(sam, username: ' SAM ');
    expect(result, (signedIn: true, asked: 0));
    expect(tasksAt(sam), ["Sam's later task", "Sam's task"]);
  });

  test('another account: nothing is uploaded before the answer', () async {
    await samWasHere();
    final result = await signIn(
      alex,
      answer: LocalDataChoice.merge,
      onAsked: () {
        expect(tasksAt(alex), ["Alex's task"]);
        expect(alex.requests, isNot(contains('POST /sync')));
        expect(state().connected, isFalse);
      },
    );
    expect(result.asked, 1);
  });

  test('remove: only the new account’s tasks, here and there', () async {
    await samWasHere();
    final result = await signIn(alex, answer: LocalDataChoice.remove);
    expect(result, (signedIn: true, asked: 1));
    expect(tasksAt(alex), ["Alex's task"]);
    expect(await localTasks(), ["Alex's task"]);
    expect(alex.records.keys.map((k) => k.$1).toSet(), {'task'});
    expect(await db.select(db.subtasks).get(), isEmpty);
    expect(await db.select(db.reminders).get(), isEmpty);
    expect(await db.select(db.syncOutbox).get(), isEmpty);
    // The synced settings were Sam's; this device's own ones stay.
    final now = await settings().loadSettings();
    expect(now.weekStart, isNot(WeekStart.saturday));
    expect(now.language, AppLanguage.ar);
    expect((await db.select(db.devices).get()).single.id, deviceId);
    // Sam's account still has what it had.
    expect(tasksAt(sam), ["Sam's task"]);
    expect(state().username, 'alex');
  });

  test('merge: everything goes to the new account', () async {
    await samWasHere();
    final result = await signIn(alex, answer: LocalDataChoice.merge);
    expect(result, (signedIn: true, asked: 1));
    final all = ["Alex's task", "Sam's later task", "Sam's task"];
    expect(tasksAt(alex), all);
    expect(await localTasks(), all);
  });

  test('cancel: signed out as before, and the tasks stay', () async {
    await samWasHere();
    final result = await signIn(alex);
    expect(result, (signedIn: false, asked: 1));
    expect(state().connected, isFalse);
    expect(tokens.token, isNull);
    expect(alex.devices[deviceId]!['deleted'], isTrue);
    expect(tasksAt(alex), ["Alex's task"]);
    expect(await localTasks(), ["Sam's later task", "Sam's task"]);
    // They are still Sam's.
    expect((await signIn(sam)).asked, 0);
  });

  test('with no tasks left there is nothing to ask', () async {
    await signIn(sam);
    final task = await tasks().createTask(title: 'Gone');
    await settle();
    await tasks().deleteTask(task.id);
    await settle();
    await controller().signOut();
    final result = await signIn(alex);
    expect(result, (signedIn: true, asked: 0));
    // Not even as deleted.
    expect(alex.records, isEmpty);
  });

  test('categories alone are worth asking about', () async {
    await signIn(sam);
    await CategoryRepository(
      db,
      deviceId: deviceId,
    ).createCategory('Work', 0xFF336699);
    await settle();
    await controller().signOut();
    expect((await signIn(alex)).asked, 1);
  });

  test('another server counts as another account', () async {
    await samWasHere();
    await controller().signIn(
      serverUrl: 'other.test',
      username: 'sam',
      password: sam.password,
      deviceName: 'PC',
      onOtherAccountData: () async => LocalDataChoice.remove,
    );
    await settle();
    // What was only on this device went.
    expect(await localTasks(), ["Sam's task"]);
  });

  test('an install that signed in before 1.6.0 is known too', () async {
    await samWasHere();
    await signIn(sam);
    await (db.delete(
      db.settings,
    )..where((s) => s.id.equals(SettingKeys.syncDataOwner))).go();
    container.dispose();
    await start();
    await controller().signOut();
    expect((await signIn(alex)).asked, 1);
  });

  test('refused token, then another person signs in: asked', () async {
    await samWasHere();
    await signIn(sam);
    sam.devices[deviceId]!['deleted'] = true;
    await controller().syncNow();
    expect(state().phase, SyncPhase.signedOut);
    final result = await signIn(alex);
    expect(result, (signedIn: false, asked: 1));
    expect(state().phase, SyncPhase.signedOut);
    expect(state().username, 'sam');
  });

  test(
    'another browser tab signed in as someone else: this one stops',
    () async {
      debugAppTargetOverride = AppTarget.web;
      addTearDown(() => debugAppTargetOverride = AppTarget.linux);
      await signIn(sam);
      // The other tab, with the same database and token store.
      await settings().setSyncAccount(
        serverUrl: 'https://sync.test',
        username: 'alex',
      );
      tokens.token = null;
      await tasks().createTask(title: "Alex's task");
      sam.requests.clear();
      await controller().syncNow();
      expect(sam.requests, isEmpty);
      expect(state().phase, SyncPhase.signedOut);
      expect(state().username, 'alex');
    },
  );
}
