import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:taskwise/background/background_sync.dart';
import 'package:taskwise/data/db/app_database.dart';
import 'package:taskwise/data/repositories/lesson_repository.dart';
import 'package:taskwise/data/repositories/list_repository.dart';
import 'package:taskwise/data/repositories/settings_repository.dart';
import 'package:taskwise/data/repositories/task_repository.dart';
import 'package:taskwise/encryption/vault.dart';
import 'package:taskwise/platform/app_target.dart';
import 'package:taskwise/platform/web_push.dart';
import 'package:taskwise/state/providers.dart';
import 'package:taskwise/sync/sync_api.dart';
import 'package:taskwise/sync/sync_controller.dart';
import 'package:taskwise/sync/token_store.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../data/test_db.dart';
import 'fake_server.dart';

const _key = 'a long encryption key';

/// One device of the person: its own database and keychain.
class _Device {
  _Device(this.server);

  final push = _PushKeys();

  FakeSyncServer server;
  late final AppDatabase db;
  late final String id;
  final tokens = MemoryTokenStore();
  final clock = FakeClock(DateTime.utc(2026, 12, 1, 9));
  late ProviderContainer container;

  /// Everything this device has sent.
  final sent = StringBuffer();

  SyncController get controller =>
      container.read(syncControllerProvider.notifier);
  SyncState get state => container.read(syncControllerProvider);
  TaskRepository get tasks =>
      TaskRepository(db, deviceId: id, clock: clock.call);
  ListRepository get lists =>
      ListRepository(db, deviceId: id, clock: clock.call);
  LessonRepository get lessons =>
      LessonRepository(db, deviceId: id, clock: clock.call);
  SettingsRepository get settings => SettingsRepository(db, deviceId: id);

  Future<void> open() async {
    db = openTestDatabase();
    addTearDown(db.close);
    id = await ensureThisDevice(db, type: DeviceType.linux, name: 'PC');
    await launch();
    addTearDown(() => container.dispose());
  }

  Future<void> launch() async {
    container = ProviderContainer(
      overrides: [
        webPushClientProvider.overrideWithValue(push),
        databaseProvider.overrideWithValue(db),
        deviceIdProvider.overrideWithValue(id),
        deviceTypeProvider.overrideWithValue(DeviceType.linux),
        tokenStoreProvider.overrideWithValue(tokens),
        syncHttpClientProvider.overrideWithValue(_Recorder(this)),
      ],
    );
    container.listen(syncControllerProvider, (_, _) {});
    await settle();
  }

  Future<void> relaunch() async {
    container.dispose();
    await launch();
  }

  Future<void> settle() async {
    for (var i = 0; i < 30; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    await controller.syncNow();
  }

  Future<void> signIn({LocalDataChoice choice = LocalDataChoice.cancel}) async {
    await controller.signIn(
      serverUrl: 'sync.test',
      username: server.username,
      password: server.password,
      deviceName: 'PC',
      onOtherAccountData: () async => choice,
    );
    await settle();
  }

  Future<String> turnOn([String key = _key]) async {
    final made = await createVault(key);
    await controller.turnOnEncryption(
      vault: made.vault,
      wrapped: made.wrapped,
      password: server.password,
    );
    return made.recoveryCode;
  }

  Future<Task> add(String title) => tasks.createTask(title: title);

  Future<Set<String>> titles() async => {
    for (final e in await tasks.watchEntries().first) e.task.title,
  };

  Future<int> queued() async => (await db.select(db.syncOutbox).get()).length;
}

class _PushKeys extends NoWebPushClient {
  List<int>? key;

  @override
  Future<void> setPushKey(List<int>? key) async => this.key = key;
}

class _Recorder extends http.BaseClient {
  _Recorder(this.device);
  final _Device device;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    if (request is http.Request) device.sent.writeln(request.body);
    return device.server.client.send(request);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeSyncServer server;

  setUp(() {
    debugKeyStretch = (memory: 64, iterations: 1);
    server = FakeSyncServer();
  });
  tearDown(() => debugKeyStretch = null);

  Future<_Device> device({bool signedIn = true}) async {
    final d = _Device(server);
    await d.open();
    if (signedIn) await d.signIn();
    return d;
  }

  String stored() => jsonEncode([
    for (final (_, record) in server.records.values) record,
    server.wrapped,
  ]);

  test('two devices exchange tasks, and the server holds no title', () async {
    final pc = await device();
    await pc.add('Buy milk');
    await pc.settle();
    expect(stored(), contains('Buy milk'));

    final code = await pc.turnOn();
    expect(pc.state.encrypted, isTrue);
    expect(pc.state.phase, SyncPhase.idle);
    expect(server.keyId, isNotNull);
    expect(stored(), isNot(contains('Buy milk')), reason: 'sealed at once');

    final phone = await device();
    expect(phone.state.phase, SyncPhase.locked);
    expect(phone.state.encrypted, isTrue);
    expect(await phone.titles(), isEmpty);

    expect(await phone.controller.unlock('not the key'), UnlockResult.wrong);
    expect(phone.state.phase, SyncPhase.locked);
    expect(await phone.controller.unlock(_key), UnlockResult.ok);
    await phone.settle();
    expect(phone.state.phase, SyncPhase.idle);
    expect(await phone.titles(), {'Buy milk'});

    await phone.add('Call Sam');
    await phone.settle();
    await pc.settle();
    expect(await pc.titles(), {'Buy milk', 'Call Sam'});
    expect(stored(), isNot(contains('Call Sam')));

    // A third device with the recovery code.
    final web = await device();
    expect(await web.controller.unlock(code.toLowerCase()), UnlockResult.ok);
    await web.settle();
    expect(await web.titles(), {'Buy milk', 'Call Sam'});

    for (final d in [pc, phone, web]) {
      final text = d.sent.toString();
      expect(text, isNot(contains(_key)));
      expect(text, isNot(contains(code)));
      expect(text, isNot(contains(d.tokens.vault!.split('.').last)));
    }
    expect(phone.sent.toString(), isNot(contains('Call Sam')));
  });

  test('it stays unlocked after a restart, and in the background', () async {
    final pc = await device();
    await pc.turnOn();
    final phone = await device();
    await phone.controller.unlock(_key);
    await phone.relaunch();
    expect(phone.state.encrypted, isTrue);
    expect(phone.state.phase, SyncPhase.idle);

    await pc.add('From the PC');
    await pc.settle();
    await syncOnceInBackground(phone.container);
    expect(await phone.titles(), {'From the PC'});
  });

  test(
    'a locked device keeps its edits and sends them once unlocked',
    () async {
      final pc = await device();
      final phone = await device();
      await pc.turnOn();

      await phone.add('Written offline');
      await phone.settle();
      expect(phone.state.phase, SyncPhase.locked);
      expect(await phone.queued(), greaterThan(0));
      await syncOnceInBackground(phone.container);
      expect(await phone.queued(), greaterThan(0));
      expect(phone.controller.pushContext, isNull);

      await phone.controller.unlock(_key);
      await phone.settle();
      expect(await phone.queued(), 0);
      await pc.settle();
      expect(await pc.titles(), {'Written offline'});
      expect(stored(), isNot(contains('Written')));
    },
  );

  test(
    'a push at the moment encryption turns on is sent again, sealed',
    () async {
      final pc = await device();
      final phone = await device();
      await phone.add('Just then');
      server.onPush = () async {
        server.onPush = null;
        await pc.turnOn();
      };
      await phone.settle();
      expect(phone.state.phase, SyncPhase.locked);
      expect(await phone.queued(), greaterThan(0));
      expect(stored(), isNot(contains('Just then')));
      await phone.controller.unlock(_key);
      await phone.settle();
      await pc.settle();
      expect(await pc.titles(), {'Just then'});
    },
  );

  group('the server says encryption is off', () {
    Future<_Device> tampered() async {
      final pc = await device();
      await pc.turnOn();
      server
        ..keyId = null
        ..wrapped = null;
      await pc.add('Secret');
      await pc.settle();
      return pc;
    }

    test('nothing readable is sent until the person agrees', () async {
      final pc = await tampered();
      expect(pc.state.phase, SyncPhase.encryptionOff);
      expect(pc.state.encrypted, isTrue);
      expect(pc.tokens.vault, isNotNull, reason: 'it keeps its key');
      await pc.relaunch();
      expect(pc.state.phase, SyncPhase.encryptionOff);
      await syncOnceInBackground(pc.container);
      expect(pc.sent.toString(), isNot(contains('Secret')));

      await pc.controller.acceptEncryptionOff();
      await pc.settle();
      expect(pc.state.phase, SyncPhase.idle);
      expect(pc.state.encrypted, isFalse);
      expect(pc.tokens.vault, isNull);
      expect(stored(), contains('Secret'));
    });

    test('not even after it signed the device out', () async {
      final pc = await tampered();
      for (final d in server.devices.values) {
        d['deleted'] = true;
      }
      await pc.settle();
      expect(pc.state.phase, SyncPhase.signedOut);
      expect(pc.tokens.vault, isNull, reason: 'the key goes with the token');
      await pc.signIn();
      expect(pc.state.phase, SyncPhase.encryptionOff);
      expect(pc.controller.pushContext, isNull);
      await syncOnceInBackground(pc.container);
      expect(pc.sent.toString(), isNot(contains('Secret')));
      expect(await pc.titles(), {'Secret'});
    });

    test('not even if it says the person is someone else', () async {
      final pc = await tampered();
      server.claimedName = 'sam';
      await pc.controller.signOut();
      await pc.signIn(choice: LocalDataChoice.merge);
      expect(pc.state.phase, SyncPhase.encryptionOff);
      expect(pc.sent.toString(), isNot(contains('Secret')));
    });
  });

  group('cut short', () {
    test('half-way through sealing: the next start finishes it', () async {
      final pc = await device();
      for (var i = 0; i < 5; i++) {
        await pc.add('Task $i');
      }
      await pc.settle();
      server.onSwap = () => throw http.ClientException('closed');
      await pc.turnOn();
      expect(pc.state.encrypted, isTrue);
      expect(stored(), contains('Task 3'));
      server.onSwap = null;
      await pc.relaunch();
      expect(stored(), isNot(contains('Task 3')));
    });

    test('another unlocked device finishes it too', () async {
      final pc = await device();
      await pc.add('Task');
      await pc.settle();
      server.onSwap = () => throw http.ClientException('closed');
      await pc.turnOn();
      server.onSwap = null;
      final phone = await device();
      await phone.controller.unlock(_key);
      await phone.settle();
      expect(stored(), isNot(contains('"Task"')));
      expect(await phone.titles(), {'Task'});
    });

    test('the answer to turning it on gets lost', () async {
      final pc = await device();
      await pc.add('Task');
      server.loseTurnOnAnswer = true;
      await pc.turnOn();
      expect(pc.state.encrypted, isTrue);
      expect(Vault.decode(pc.tokens.vault!)!.keyId, server.keyId);
      expect(stored(), isNot(contains('"Task"')));
    });

    test(
      '...and the app is closed: the next start still has the key',
      () async {
        final pc = await device();
        await pc.add('Task');
        await pc.settle();
        final made = await createVault(_key);
        // As far as turning it on got: the key is here, the server has been
        // told, and nothing else happened.
        await pc.tokens.writeVault(made.vault.encode());
        server
          ..keyId = made.vault.keyId
          ..wrapped = made.wrapped.toJson();
        await pc.relaunch();
        await pc.settle();
        expect(pc.state.phase, SyncPhase.idle);
        expect(pc.state.encrypted, isTrue);
        expect(stored(), isNot(contains('"Task"')));
      },
    );

    test('half-way through turning it off: it is sealed again', () async {
      final pc = await device();
      for (var i = 0; i < 3; i++) {
        await pc.add('Task $i');
      }
      await pc.turnOn();
      // The last step fails (as if the app was closed before it).
      server.onSwap = () => server.password = 'changed meanwhile';
      await expectLater(
        pc.controller.turnOffEncryption('a long password'),
        throwsA(isA<SyncHttpException>()),
      );
      server.onSwap = null;
      await pc.settle();
      expect(pc.state.encrypted, isTrue);
      expect(stored(), isNot(contains('Task 1')));
    });
  });

  group('refused', () {
    test('a wrong password changes nothing', () async {
      final pc = await device();
      await pc.add('Task');
      final made = await createVault(_key);
      await expectLater(
        pc.controller.turnOnEncryption(
          vault: made.vault,
          wrapped: made.wrapped,
          password: 'wrong password',
        ),
        throwsA(
          isA<SyncHttpException>().having(
            (e) => e.code,
            'code',
            'wrong_password',
          ),
        ),
      );
      await pc.settle();
      expect(pc.state.phase, SyncPhase.idle);
      expect(pc.state.encrypted, isFalse);
      expect(pc.tokens.vault, isNull);
      expect(stored(), contains('Task'));
    });

    test('another device was first', () async {
      final pc = await device();
      final phone = await device();
      await pc.turnOn();
      await expectLater(
        phone.turnOn('another key entirely'),
        throwsA(isA<SyncHttpException>()),
      );
      await phone.settle();
      expect(phone.state.phase, SyncPhase.locked);
      expect(phone.tokens.vault, isNull);
      expect(await phone.controller.unlock(_key), UnlockResult.ok);
    });

    test('offline', () async {
      final pc = await device();
      server.offline = true;
      await expectLater(pc.turnOn(), throwsA(isA<SyncNetworkException>()));
      server.offline = false;
      await pc.settle();
      expect(pc.state.encrypted, isFalse);
      expect(pc.state.phase, SyncPhase.idle);
    });
  });

  test('a new encryption key: the old one no longer opens it', () async {
    final pc = await device();
    final oldCode = await pc.turnOn();
    await pc.add('Task');
    await pc.settle();
    final made = await pc.controller.newEncryptionKey('the second key');
    await expectLater(
      pc.controller.changeEncryptionKey(
        wrapped: made.wrapped,
        password: 'wrong password',
      ),
      throwsA(isA<SyncHttpException>()),
    );
    await pc.controller.changeEncryptionKey(
      wrapped: made.wrapped,
      password: server.password,
    );
    await pc.settle();
    expect(pc.state.phase, SyncPhase.idle);

    final phone = await device();
    expect(await phone.controller.unlock(_key), UnlockResult.wrong);
    expect(await phone.controller.unlock(oldCode), UnlockResult.wrong);
    expect(await phone.controller.unlock('the second key'), UnlockResult.ok);
    await phone.settle();
    expect(await phone.titles(), {'Task'});
  });

  test(
    'turning it off: readable again, and the other device asks first',
    () async {
      final pc = await device();
      final phone = await device();
      await pc.turnOn();
      await phone.settle();
      await phone.controller.unlock(_key);
      await pc.add('Task');
      await pc.settle();
      await phone.settle();

      await expectLater(
        pc.controller.turnOffEncryption('wrong password'),
        throwsA(isA<SyncHttpException>()),
      );
      expect(stored(), isNot(contains('"Task"')));

      await pc.controller.turnOffEncryption(server.password);
      await pc.settle();
      expect(pc.state.encrypted, isFalse);
      expect(pc.state.phase, SyncPhase.idle);
      expect(pc.tokens.vault, isNull);
      expect(stored(), contains('"Task"'));

      await phone.add('Meanwhile');
      await phone.settle();
      expect(phone.state.phase, SyncPhase.encryptionOff);
      expect(stored(), isNot(contains('Meanwhile')));
      await phone.controller.acceptEncryptionOff();
      await phone.settle();
      await pc.settle();
      expect(await pc.titles(), {'Task', 'Meanwhile'});
      expect(await phone.titles(), {'Task', 'Meanwhile'});
    },
  );

  test('starting over uploads what the device still has', () async {
    final pc = await device();
    await pc.add('Kept');
    await pc.turnOn();
    final phone = await device(); // Never unlocked.
    // The PC forgot its key, and nobody knows it.
    await pc.controller.signOut();
    await pc.signIn();
    expect(pc.state.phase, SyncPhase.locked);
    await expectLater(
      pc.controller.startOver('wrong password'),
      throwsA(isA<SyncHttpException>()),
    );
    await pc.controller.startOver(server.password);
    await pc.settle();
    expect(pc.state.phase, SyncPhase.idle);
    expect(pc.state.encrypted, isFalse);
    expect(stored(), contains('Kept'));

    await phone.settle();
    expect(phone.state.phase, SyncPhase.encryptionOff);
    await phone.controller.acceptEncryptionOff();
    await phone.settle();
    expect(await phone.titles(), {'Kept'});
  });

  test('starting over on an unlocked device; others upload theirs', () async {
    final pc = await device();
    final phone = await device();
    await pc.turnOn();
    await pc.add('From the PC');
    await pc.settle();
    await phone.settle();
    await phone.controller.unlock(_key);
    await phone.settle();
    await phone.db.delete(phone.db.tasks).go();
    await phone.db.delete(phone.db.syncOutbox).go();
    await phone.controller.startOver(server.password);
    await phone.settle();
    expect(stored(), isNot(contains('From the PC')));
    await pc.settle();
    expect(pc.state.phase, SyncPhase.encryptionOff);
    await pc.controller.acceptEncryptionOff();
    await pc.settle();
    expect(stored(), contains('From the PC'));

    // And on the device that starts over itself.
    await pc.turnOn();
    await pc.controller.startOver(server.password);
    await pc.settle();
    expect(stored(), contains('From the PC'));
  });

  test(
    'started over and encrypted again elsewhere: the new key, nothing lost',
    () async {
      final pc = await device();
      final phone = await device();
      await pc.turnOn();
      await phone.settle();
      await phone.controller.unlock(_key);
      await phone.add('On the phone');
      await phone.settle();
      await pc.controller.startOver(server.password);
      await pc.db.delete(pc.db.tasks).go();
      await pc.turnOn('a second long key');
      await phone.settle();
      expect(phone.state.phase, SyncPhase.locked);
      expect(await phone.controller.unlock(_key), UnlockResult.wrong);
      expect(
        await phone.controller.unlock('a second long key'),
        UnlockResult.ok,
      );
      await phone.settle();
      expect(await phone.titles(), {'On the phone'});
      expect(
        server.records.values.where((r) => r.$2['id'] != null),
        isNotEmpty,
      );
      await pc.settle();
      expect(await pc.titles(), {'On the phone'});
    },
  );

  test('signing out, or in as someone else, forgets the key', () async {
    final pc = await device();
    await pc.add('Mine');
    await pc.turnOn();
    await pc.controller.signOut();
    expect(pc.tokens.vault, isNull);
    expect(pc.state.encrypted, isFalse);

    final other = FakeSyncServer(username: 'sam');
    pc.server = other;
    await pc.signIn(choice: LocalDataChoice.merge);
    expect(pc.state.phase, SyncPhase.idle);
    expect(pc.state.encrypted, isFalse);
    expect(other.records, isNotEmpty);

    // And back: locked again, with the key needed.
    pc.server = server;
    await pc.signIn(choice: LocalDataChoice.remove);
    expect(pc.state.phase, SyncPhase.locked);
    expect(await pc.controller.unlock(_key), UnlockResult.ok);
    await pc.settle();
    expect(await pc.titles(), {'Mine'});
  });

  test('the service worker has the push key while unlocked', () async {
    debugAppTargetOverride = AppTarget.web;
    addTearDown(() => debugAppTargetOverride = null);
    final pc = await device();
    expect(pc.push.key, isNull);
    await pc.turnOn();
    await pc.settle();
    expect(pc.push.key, await Vault.decode(pc.tokens.vault!)!.pushKey());

    await pc.controller.turnOffEncryption(server.password);
    await pc.settle();
    expect(pc.push.key, isNull);

    await pc.turnOn();
    await pc.settle();
    expect(pc.push.key, isNotNull);
    await pc.controller.signOut();
    expect(pc.push.key, isNull);

    await pc.signIn();
    await pc.controller.unlock(_key);
    await pc.settle();
    expect(pc.push.key, isNotNull);
    // Removed on another device.
    for (final d in server.devices.values) {
      d['deleted'] = true;
    }
    await pc.settle();
    await pumpEventQueue();
    expect(pc.state.phase, SyncPhase.signedOut);
    expect(pc.push.key, isNull);
  });

  test('one unreadable record does not stop the others', () async {
    final pc = await device();
    final phone = await device();
    await pc.turnOn();
    await phone.settle();
    await phone.controller.unlock(_key);
    await pc.add('First');
    await pc.add('Second');
    await pc.settle();
    final broken = server.records.entries.firstWhere((e) => e.key.$1 == 'task');
    server.records[broken.key] = (
      broken.value.$1,
      {...broken.value.$2, 'updatedAt': '2026-12-09T00:00:00.000Z'},
    );
    await phone.settle();
    expect(phone.state.phase, SyncPhase.idle);
    expect(await phone.titles(), hasLength(1));
  });

  /// [enc] with one character changed: it no longer opens.
  String tamper(String enc) {
    final i = enc.length - 10;
    return enc.replaceRange(i, i + 1, enc[i] == 'A' ? 'B' : 'A');
  }

  (String, String) taskAt(String title) => server.records.entries
      .firstWhere((e) => e.key.$1 == 'task' && e.value.$2['title'] == title)
      .key;

  test('turning it off with a record that no longer opens', () async {
    final pc = await device();
    await pc.add('Kept');
    await pc.add('Other');
    await pc.settle();
    final at = taskAt('Kept');
    await pc.turnOn();
    final (seq, record) = server.records[at]!;
    server.records[at] = (
      seq,
      {...record, 'enc': tamper(record['enc']! as String)},
    );

    await pc.controller.turnOffEncryption(server.password);
    await pc.settle();
    expect(server.keyId, isNull);
    expect(pc.state.encrypted, isFalse);
    // This device still had it, so it goes back.
    expect(stored(), allOf(contains('Kept'), contains('Other')));
    final phone = await device();
    expect(await phone.titles(), {'Kept', 'Other'});
  });

  group('readable records on an encrypted account', () {
    test('once all is sealed, made-up ones are refused', () async {
      final pc = await device();
      final phone = await device();
      await pc.add('Real');
      await pc.settle();
      final at = taskAt('Real');
      final plain = server.records[at]!.$2;
      await pc.turnOn();
      await phone.controller.unlock(_key);
      await phone.settle();
      await pc.settle();
      expect(await phone.titles(), {'Real'});

      final later = DateTime.utc(2026, 12, 20).toIso8601String();
      void makeUp(String id, String title) => server.put('task', {
        ...plain,
        'id': id,
        'title': title,
        'updatedAt': later,
      });
      makeUp('made-up', 'Fake');
      makeUp(plain['id']! as String, 'Changed');
      for (final d in [pc, phone]) {
        await d.settle();
        expect(d.state.phase, SyncPhase.idle);
        expect(await d.titles(), {'Real'});
      }
      // Not sealed into the account either, on the next start.
      await pc.relaunch();
      expect(stored(), contains('Fake'));

      // And in the background.
      makeUp('made-up-2', 'Fake 2');
      await syncOnceInBackground(phone.container);
      expect(await phone.titles(), {'Real'});
    });

    test(
      'another device turning it off: its records carry the proof',
      () async {
        final pc = await device();
        final phone = await device();
        await pc.add('One');
        await pc.add('Two');
        await pc.turnOn();
        await phone.settle();
        await phone.controller.unlock(_key);
        await phone.settle();
        await phone.settle();

        // The PC's turn-off stops after making the records readable.
        server.onSwap = () => server.password = 'changed meanwhile';
        await expectLater(
          pc.controller.turnOffEncryption('a long password'),
          throwsA(isA<SyncHttpException>()),
        );
        server.onSwap = null;
        server.password = 'a long password';
        expect(stored(), contains('One'));

        // A made-up one, and one whose proof was changed.
        final two = taskAt('Two');
        final (seq, record) = server.records[two]!;
        server.records[two] = (
          seq,
          {...record, 'encCopy': tamper(record['encCopy']! as String)},
        );
        final later = DateTime.utc(2026, 12, 20).toIso8601String();
        server.put(
          'task',
          {...record, 'id': 'made-up', 'title': 'Fake', 'updatedAt': later}
            ..remove('encCopy'),
        );

        // The phone reads everything again.
        await phone.db.delete(phone.db.tasks).go();
        await phone.db.delete(phone.db.syncOutbox).go();
        await phone.settings.setSyncSeq(0);
        await phone.settle();
        expect(phone.state.phase, SyncPhase.idle);
        expect(await phone.titles(), {'One'});

        // The PC sealed what it could again; on its next start, the rest.
        server.records.remove(('task', 'made-up'));
        server.records[two] = (seq, record);
        await pc.relaunch();
        expect(stored(), isNot(contains('"One"')));
        expect(stored(), isNot(contains('encCopy')));
      },
    );
  });

  test(
    'a device away while someone started over uploads what it has',
    () async {
      final phone = await device();
      await phone.add('On the phone');
      await phone.settle();
      final pc = await device();
      await pc.turnOn();
      // The PC loses everything, and nobody knows the key.
      await pc.controller.signOut();
      await pc.db.delete(pc.db.tasks).go();
      await pc.db.delete(pc.db.syncOutbox).go();
      await pc.signIn();
      expect(pc.state.phase, SyncPhase.locked);
      await pc.controller.startOver(server.password);
      await pc.settle();
      expect(stored(), isNot(contains('On the phone')));

      // The phone never knew about any of it.
      await phone.settle();
      await phone.settle();
      expect(stored(), contains('On the phone'));
      expect(await phone.queued(), 0);
      final web = await device();
      expect(await web.titles(), {'On the phone'});
    },
  );

  test('a big upload goes in parts the server takes', () async {
    final pc = await device();
    await pc.turnOn();
    final before = pc.sent.length;
    for (var i = 0; i < 8; i++) {
      await pc.tasks.createTask(title: 'Task $i', notes: 'x' * 200000);
    }
    await pc.settle();
    expect(await pc.queued(), 0);
    final longest = pc.sent
        .toString()
        .substring(before)
        .split('\n')
        .map((line) => line.length)
        .reduce((a, b) => a > b ? a : b);
    expect(longest, lessThan(1024 * 1024));
  });

  test('an account without encryption sends what 1.7.1 sent', () async {
    final pc = await device();
    await pc.add('Plain');
    await pc.settle();
    expect(pc.state.encrypted, isFalse);
    expect(stored(), contains('Plain'));
    expect(server.requests.where((r) => r.contains('encryption')), isEmpty);
  });

  test(
    'lists are sealed too, open on the other device, and turn readable',
    () async {
      final pc = await device();
      final films = await pc.lists.createList(
        'Secret films',
        ListType.films,
        1,
      );
      final item = await pc.lists.addItem(films.id, 'Hidden title');
      await pc.lists.savePart(item.id, season: 1, notes: 'Part notes');
      await pc.lists.addEpisode(item.id);
      await pc.settle();
      expect(stored(), contains('Hidden title'));

      await pc.turnOn();
      expect(stored(), isNot(contains('Hidden title')));
      expect(stored(), isNot(contains('Secret films')));
      expect(stored(), isNot(contains('Part notes')));

      final phone = await device();
      expect(await phone.controller.unlock(_key), UnlockResult.ok);
      await phone.settle();
      expect((await phone.lists.getItem(item.id))?.title, 'Hidden title');
      expect(
        (await phone.lists.watchLists().first).single.name,
        'Secret films',
      );

      await pc.controller.turnOffEncryption(server.password);
      await pc.settle();
      expect(stored(), contains('Hidden title'));
    },
  );

  test('lessons are sealed too and open on the other device', () async {
    final pc = await device();
    final semester = await pc.lessons.createSemester(
      name: 'Secret semester',
      colorValue: 1,
      start: LocalDate(2026, 2, 1),
      end: LocalDate(2026, 6, 1),
      grading: GradingScale.preset(GradingSystem.bologna),
    );
    final subject = await pc.lessons.addSubject(semester.id, 'Hidden subject');
    await pc.lessons.addLecture(subject.id, 'Hidden lecture');
    await pc.lessons.addGradeItem(subject.id, 'Hidden exam', fullMark: 60);
    await pc.settle();
    expect(stored(), contains('Hidden subject'));

    await pc.turnOn();
    for (final text in [
      'Secret semester',
      'Hidden subject',
      'Hidden lecture',
      'Hidden exam',
    ]) {
      expect(stored(), isNot(contains(text)));
    }

    final phone = await device();
    expect(await phone.controller.unlock(_key), UnlockResult.ok);
    await phone.settle();
    expect(
      (await phone.lessons.getSubject(subject.id))?.name,
      'Hidden subject',
    );
  });
}
