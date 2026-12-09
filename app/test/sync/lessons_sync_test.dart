import 'package:flutter_test/flutter_test.dart';
import 'package:taskwise/data/db/app_database.dart';
import 'package:taskwise/data/repositories/lesson_repository.dart';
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
  LessonRepository get lessons =>
      LessonRepository(db, deviceId: id, clock: clock.call);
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

  Future<(Semester, Subject)> semesterOn(_Device device) async {
    final semester = await device.lessons.createSemester(
      name: 'Spring',
      colorValue: 1,
      start: LocalDate(2026, 2, 1),
      end: LocalDate(2026, 6, 1),
      grading: GradingScale.preset(GradingSystem.bologna),
    );
    final subject = await device.lessons.addSubject(semester.id, 'Maths');
    return (semester, subject);
  }

  test('a semester with everything in it reaches the other device', () async {
    final (_, subject) = await semesterOn(laptop);
    final day = LocalDate(2026, 2, 2);
    await laptop.lessons.markClass(subject.id, day, 'mo', MarkState.absent);
    await laptop.lessons.addLecture(subject.id, 'Limits');
    await laptop.lessons.addGradeItem(subject.id, 'Final', fullMark: 60);
    expect((await laptop.engine.sync()).pushed, 5);

    await phone.engine.sync();
    expect((await phone.lessons.getSubject(subject.id))?.name, 'Maths');
    expect(
      (await phone.lessons.watchMarks().first).single.state,
      MarkState.absent,
    );
    expect(await phone.lessons.watchLectures(subject.id).first, hasLength(1));
    expect(await phone.lessons.watchGradeItems().first, hasLength(1));
    expect(await phone.queuedTypes(), isEmpty);
  });

  test('two devices marking the same class agree on one mark', () async {
    final (_, subject) = await semesterOn(laptop);
    await laptop.engine.sync();
    await phone.engine.sync();
    final day = LocalDate(2026, 2, 2);
    await laptop.lessons.markClass(subject.id, day, 'mo', MarkState.absent);
    phone.clock.advance();
    await phone.lessons.markClass(subject.id, day, 'mo', MarkState.cancelled);
    await laptop.engine.sync();
    await phone.engine.sync();
    await laptop.engine.sync();
    for (final device in [laptop, phone]) {
      final marks = await device.lessons.watchMarks().first;
      expect(marks.single.state, MarkState.cancelled);
    }
  });

  test('deleting a semester on one device removes it everywhere', () async {
    final (semester, subject) = await semesterOn(laptop);
    await laptop.lessons.addGradeItem(subject.id, 'Final', fullMark: 60);
    await laptop.engine.sync();
    await phone.engine.sync();

    phone.clock.advance();
    await phone.lessons.deleteSemester(semester.id);
    await phone.engine.sync();
    await laptop.engine.sync();
    expect(await laptop.lessons.watchSemesters().first, isEmpty);
    expect(await laptop.lessons.getSubject(subject.id), isNull);
    expect(await laptop.lessons.watchGradeItems().first, isEmpty);
  });

  test(
    'a 1.9.0 server: lists sync, lessons wait until it is updated',
    () async {
      server.types = FakeSyncServer.allTypes.take(13).toList();
      await semesterOn(laptop);
      final films = await laptop.lists.createList('Films', ListType.films, 1);
      await laptop.engine.sync();
      expect(await laptop.queuedTypes(), {'semester', 'subject'});
      expect(server.records.keys.map((k) => k.$1), contains('list'));

      server.types = FakeSyncServer.allTypes;
      await laptop.engine.sync();
      expect(await laptop.queuedTypes(), isEmpty);
      expect(films.name, 'Films');
    },
  );
}
