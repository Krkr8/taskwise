import 'package:flutter_test/flutter_test.dart';
import 'package:taskwise/data/db/app_database.dart';
import 'package:taskwise/data/repositories/list_repository.dart';
import 'package:taskwise/data/repositories/settings_repository.dart';
import 'package:taskwise/data/repositories/task_repository.dart';
import 'package:taskwise/sync/sync_api.dart';
import 'package:taskwise/sync/sync_engine.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../data/test_db.dart';
import 'fake_server.dart';

/// One app install signed in to [server].
class _Device {
  _Device._(this.db, this.id, this.engine, this.clock);

  static Future<_Device> signIn(FakeSyncServer server, String name) async {
    final clock = FakeClock(DateTime.utc(2026, 12, 9, 9));
    final db = openTestDatabase();
    final id = await ensureThisDevice(
      db,
      type: DeviceType.linux,
      name: name,
      clock: clock.call,
    );
    final api = SyncApi(baseUrl: 'https://sync.test', client: server.client);
    final login = await api.login(
      username: server.username,
      password: server.password,
      deviceId: id,
      deviceName: name,
      deviceType: DeviceType.linux,
    );
    final engine = SyncEngine(
      db: db,
      api: api.withToken(login.token),
      deviceId: id,
    );
    return _Device._(db, id, engine, clock);
  }

  final AppDatabase db;
  final String id;
  final SyncEngine engine;
  final FakeClock clock;

  ListRepository get lists =>
      ListRepository(db, deviceId: id, clock: clock.call);
  TaskRepository get tasks =>
      TaskRepository(db, deviceId: id, clock: clock.call);
  SettingsRepository get settings => SettingsRepository(db, deviceId: id);

  Future<Set<String>> queuedTypes() async => {
    for (final row in await db.select(db.syncOutbox).get()) row.recordType,
  };
}

void main() {
  late FakeSyncServer server;
  late _Device laptop;
  late _Device phone;

  setUp(() async {
    server = FakeSyncServer();
    laptop = await _Device.signIn(server, 'Laptop');
    phone = await _Device.signIn(server, 'Phone');
  });

  tearDown(() async {
    await laptop.db.close();
    await phone.db.close();
  });

  test(
    'lists, items, seasons and watched episodes reach the other device',
    () async {
      final list = await laptop.lists.createList('Anime', ListType.anime, 1);
      final item = await laptop.lists.addItem(list.id, 'Frieren');
      await laptop.lists.addEpisode(item.id);
      await laptop.lists.savePart(item.id, season: 1, rating: () => 9);
      final report = await laptop.engine.sync();
      expect(report.pushed, 4);

      await phone.engine.sync();
      expect((await phone.lists.watchLists().first).single.name, 'Anime');
      final there = await phone.lists.getItem(item.id);
      expect((there!.title, there.episode), ('Frieren', 1));
      expect((await phone.lists.watchParts(item.id).first).single.rating, 9);
      expect((await phone.lists.watchLogs().first).single.episodes, 1);
      expect(await phone.queuedTypes(), isEmpty);
    },
  );

  test('deleting a list on one device removes it everywhere', () async {
    final list = await laptop.lists.createList('Films', ListType.films, 1);
    final item = await laptop.lists.addItem(list.id, 'Dune');
    await laptop.engine.sync();
    await phone.engine.sync();

    phone.clock.advance();
    await phone.lists.deleteList(list.id);
    await phone.engine.sync();
    await laptop.engine.sync();
    expect(await laptop.lists.watchLists().first, isEmpty);
    expect(await laptop.lists.getItem(item.id), isNull);
  });

  test('an older server: tasks sync, lists wait until it is updated', () async {
    server.types = null; // Before 1.9.0: no `types`, unknown types are a 400.
    await laptop.tasks.createTask(title: 'Buy milk');
    final list = await laptop.lists.createList('Films', ListType.films, 1);
    await laptop.lists.addItem(list.id, 'Dune');

    await laptop.engine.sync();
    expect(server.records.keys.map((k) => k.$1).toSet(), {'task'});
    expect(await laptop.queuedTypes(), {'list', 'listItem'});
    // Still waiting on the next sync.
    await laptop.engine.sync();
    expect(await laptop.queuedTypes(), {'list', 'listItem'});

    server.types = FakeSyncServer.allTypes;
    await laptop.engine.sync();
    expect(await laptop.queuedTypes(), isEmpty);
    expect(server.records.keys.map((k) => k.$1).toSet(), {
      'task',
      'list',
      'listItem',
    });
  });

  test('a server swapped for an older one: the same sync still sends tasks '
      'and keeps the lists', () async {
    await laptop.engine.sync(); // Learns the server takes lists.
    server.types = null;
    await laptop.tasks.createTask(title: 'Buy milk');
    final list = await laptop.lists.createList('Films', ListType.films, 1);
    await laptop.lists.addItem(list.id, 'Dune');

    await laptop.engine.sync();
    expect(server.records.keys.map((k) => k.$1).toSet(), {'task'});
    expect(await laptop.queuedTypes(), {'list', 'listItem'});
  });

  test(
    'a new device on an updated server sends lists on its first sync',
    () async {
      final list = await laptop.lists.createList('Films', ListType.films, 1);
      await laptop.lists.addItem(list.id, 'Dune');
      await laptop.engine.sync();
      expect(await laptop.queuedTypes(), isEmpty);
    },
  );
}
