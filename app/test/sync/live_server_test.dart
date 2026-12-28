// App devices syncing through the real TypeScript server (server/): one
// person with two devices, then two people.
// Skipped unless TASKWISE_TEST_SERVER is set; run it with:
//
//   (cd server && DATABASE_URL=:memory: SETUP_SECRET=live-test-secret \
//      MCP_PUBLIC_URL=http://localhost:8787 PORT=8787 npm run dev) &
//   TASKWISE_TEST_SERVER=http://localhost:8787 \
//     TASKWISE_TEST_SETUP_SECRET=live-test-secret flutter test --tags live
//
// CI runs it against a fresh in-memory server. The test creates the account
// if it doesn't exist yet.
@Tags(['live'])
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:taskwise/data/db/app_database.dart';
import 'package:taskwise/data/repositories/lesson_repository.dart';
import 'package:taskwise/data/repositories/list_repository.dart';
import 'package:taskwise/data/repositories/settings_repository.dart';
import 'package:taskwise/data/repositories/task_repository.dart';
import 'package:taskwise/encryption/vault.dart';
import 'package:taskwise/photos/photo_codec.dart';
import 'package:taskwise/photos/photo_service.dart';
import 'package:taskwise/sync/sync_api.dart';
import 'package:taskwise/sync/sync_engine.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../data/test_db.dart';

final _server = Platform.environment['TASKWISE_TEST_SERVER'];
final _secret = Platform.environment['TASKWISE_TEST_SETUP_SECRET'] ?? '';
const _user = 'live-test';
const _password = 'live test password';

class _Device {
  _Device(this.db, this.id, this.engine, this.clock);

  final AppDatabase db;
  final String id;
  final SyncEngine engine;
  final FakeClock clock;

  TaskRepository get tasks =>
      TaskRepository(db, deviceId: id, clock: clock.call);

  Future<Task?> task(String id) => tasks.getTask(id);

  ListRepository get lists =>
      ListRepository(db, deviceId: id, clock: clock.call);

  LessonRepository get lessons =>
      LessonRepository(db, deviceId: id, clock: clock.call);

  /// Photos through [api] (the engine's unless given) and [vault].
  PhotoService photos({SyncApi? api, Vault? vault}) => PhotoService(
    lists: lists,
    context: () => (api: api ?? engine.api, vault: vault),
    clock: clock.call,
    autoRun: false,
  );
}

/// A poster-like picture, as a file a person would pick.
final Uint8List _poster = img.encodePng(
  img.Image(width: 300, height: 450)..clear(img.ColorRgb8(30, 80, 160)),
);

/// Whether this server stores photos (the PHOTOS_S3_* variables are set).
Future<bool> _photosOn(SyncApi api) async {
  try {
    await api.photoQuota();
    return true;
  } on SyncHttpException catch (e) {
    if (e.code == 'photos_not_configured') return false;
    rethrow;
  }
}

typedef _Tool = Future<Map<String, Object?>> Function(
  String name,
  Map<String, Object?>,
);

/// Connects a local AI bot to the account, with lists and semesters, as its
/// program and the sign-in page do it; null when the server's connector is off.
Future<_Tool?> _connectAssistant() async {
  final server = Uri.parse(_server!);
  final random = Random.secure();
  String base64(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');
  final verifier = base64([for (var i = 0; i < 32; i++) random.nextInt(256)]);
  final hash = await Sha256().hash(utf8.encode(verifier));
  const client = {
    'client_id': 'taskwise-local-ai',
    'redirect_uri': 'http://127.0.0.1:9/callback',
  };
  // The way back leads to the bot's own address, where nobody listens here.
  final approval = http.Request('POST', server.resolve('/oauth/authorize'))
    ..followRedirects = false
    ..bodyFields = {
      ...client,
      'response_type': 'code',
      'code_challenge': base64(hash.bytes),
      'code_challenge_method': 'S256',
      'scope':
          'tasks:read tasks:write lists:read lists:write '
          'semesters:read semesters:write',
      'username': _user,
      'password': _password,
      'access': 'write',
      'more': 'yes',
    };
  final approved = await approval.send();
  if (approved.statusCode == 404) return null;
  final back = Uri.parse(approved.headers['location']!);
  final tokens = await http.post(
    server.resolve('/oauth/token'),
    body: {
      ...client,
      'grant_type': 'authorization_code',
      'code': back.queryParameters['code'],
      'code_verifier': verifier,
    },
  );
  final token = (jsonDecode(tokens.body) as Map)['access_token'];
  return (String name, Map<String, Object?> arguments) async {
    final answer = await http.post(
      server.resolve('/mcp'),
      headers: {
        'authorization': 'Bearer $token',
        'content-type': 'application/json',
        'accept': 'application/json, text/event-stream',
        'mcp-protocol-version': '2025-11-25',
      },
      body: jsonEncode({
        'jsonrpc': '2.0',
        'id': 1,
        'method': 'tools/call',
        'params': {'name': name, 'arguments': arguments},
      }),
    );
    final result =
        (jsonDecode(answer.body) as Map)['result'] as Map<String, Object?>;
    final text = ((result['content']! as List).first as Map)['text'] as String;
    expect(result['isError'], isNot(true), reason: text);
    return (jsonDecode(text) as Map).cast<String, Object?>();
  };
}

Future<_Device> _signIn(
  String name,
  DateTime start, {
  String username = _user,
  String? deviceId,
}) async {
  final clock = FakeClock(start);
  final db = openTestDatabase();
  final ownId = await ensureThisDevice(
    db,
    type: DeviceType.linux,
    name: name,
    clock: clock.call,
  );
  // Pretend to be a device another account also has.
  final id = deviceId ?? ownId;
  final api = SyncApi(baseUrl: _server!);
  final login = await api.login(
    username: username,
    password: _password,
    deviceId: id,
    deviceName: name,
    deviceType: DeviceType.linux,
  );
  return _Device(
    db,
    id,
    SyncEngine(db: db, api: api.withToken(login.token), deviceId: id),
    clock,
  );
}

void main() {
  setUpAll(() async {
    final server = _server;
    if (server == null) return;
    final api = SyncApi(baseUrl: server);
    await api.health();
    try {
      await api.setup(
        setupSecret: _secret,
        username: _user,
        password: _password,
      );
    } on SyncHttpException catch (e) {
      if (e.code != 'conflict') rethrow; // Already set up by an earlier run.
    }
  });

  test('two devices stay in step through the real server', () async {
    // Use "now" so records are newer than any from earlier runs.
    final start = DateTime.now().toUtc();
    final laptop = await _signIn('Live laptop', start);
    final phone = await _signIn('Live phone', start);

    // Create on the laptop, with a subtask, a tag, a reminder.
    final t = await laptop.tasks.createTask(
      title: 'Live task',
      dueDate: LocalDate(2026, 12, 1),
      dueTimeMinutes: 600,
    );
    await laptop.tasks.addSubtask(t.id, 'Step one');
    final tag = await laptop.tasks.findOrCreateTag('live');
    await laptop.tasks.setTaskTags(t.id, {tag.id});
    await laptop.engine.sync();

    await phone.engine.sync();
    final entry = (await phone.tasks.watchEntries().first).firstWhere(
      (e) => e.task.id == t.id,
    );
    expect(entry.task.title, 'Live task');
    expect(entry.task.dueTimeMinutes, 600);
    expect(entry.subtaskCount, 1);
    expect(entry.tagIds, {tag.id});

    // Limit it to the phone, from the phone.
    phone.clock.advance();
    await phone.tasks.setTaskTargets(t.id, all: false, deviceIds: {phone.id});
    await phone.engine.sync();
    await laptop.engine.sync();
    expect((await laptop.task(t.id))!.notifyAllDevices, isFalse);
    expect((await laptop.tasks.watchAllTaskTargets().first)[t.id], {phone.id});

    // Concurrent edits: the later one wins on both.
    laptop.clock.advance(const Duration(minutes: 1));
    await laptop.tasks.saveTask(
      (await laptop.task(t.id))!.copyWith(title: 'From laptop'),
    );
    phone.clock.advance(const Duration(minutes: 2));
    await phone.tasks.saveTask(
      (await phone.task(t.id))!.copyWith(title: 'From phone'),
    );
    await laptop.engine.sync();
    await phone.engine.sync();
    await laptop.engine.sync();
    expect((await laptop.task(t.id))!.title, 'From phone');
    expect((await phone.task(t.id))!.title, 'From phone');

    // Synced settings.
    laptop.clock.advance(const Duration(minutes: 3));
    await SettingsRepository(
      laptop.db,
      deviceId: laptop.id,
      clock: laptop.clock.call,
    ).setWeekStart(WeekStart.monday);
    await laptop.engine.sync();
    await phone.engine.sync();
    expect(
      (await SettingsRepository(
        phone.db,
        deviceId: phone.id,
      ).loadSettings()).weekStart,
      WeekStart.monday,
    );

    // Delete on the phone.
    phone.clock.advance(const Duration(minutes: 4));
    await phone.tasks.deleteTask(t.id);
    await phone.engine.sync();
    await laptop.engine.sync();
    expect((await laptop.task(t.id))!.deleted, isTrue);

    // Revoking the phone stops it.
    await laptop.engine.api.revokeDevice(phone.id);
    await expectLater(
      phone.engine.sync(),
      throwsA(isA<SyncHttpException>().having((e) => e.status, 'status', 401)),
    );

    await laptop.db.close();
    await phone.db.close();
  }, skip: _server == null ? 'Set TASKWISE_TEST_SERVER to run' : false);

  test('lists stay in step through the real server', () async {
    final start = DateTime.now().toUtc();
    final laptop = await _signIn('Live laptop', start);
    final phone = await _signIn('Live phone', start);

    final list = await laptop.lists.createList(
      'Live anime',
      ListType.anime,
      0xFF1E88E5,
    );
    final show = await laptop.lists.addItem(list.id, 'Live show');
    await laptop.lists.addEpisode(show.id);
    await laptop.lists.savePart(
      show.id,
      season: 1,
      episode: 1,
      rating: () => 9,
    );
    await laptop.engine.sync();

    await phone.engine.sync();
    expect(
      (await phone.lists.getLists()).map((l) => l.name),
      contains('Live anime'),
    );
    final mirrored = (await phone.lists.getItem(show.id))!;
    expect((mirrored.season, mirrored.episode), (1, 1));
    expect((await phone.lists.watchParts(show.id).first).single.rating, 9);
    expect((await phone.lists.watchLogs().first).single.episodes, 1);

    // Deleting the list on the phone removes it on the laptop.
    phone.clock.advance(const Duration(minutes: 1));
    await phone.lists.deleteList(list.id);
    await phone.engine.sync();
    await laptop.engine.sync();
    expect(
      (await laptop.lists.getLists()).map((l) => l.id),
      isNot(contains(list.id)),
    );
    expect(await laptop.lists.getItem(show.id), isNull);

    await laptop.db.close();
    await phone.db.close();
  }, skip: _server == null ? 'Set TASKWISE_TEST_SERVER to run' : false);

  test('a photo goes from one device to the other', () async {
    final start = DateTime.now().toUtc();
    final laptop = await _signIn('Live laptop', start);
    final phone = await _signIn('Live phone', start);
    if (!await _photosOn(laptop.engine.api)) {
      markTestSkipped('The server has no photo storage (PHOTOS_S3_*)');
      return;
    }
    final before = (await laptop.engine.api.photoQuota()).usedBytes;
    final list = await laptop.lists.createList('Live films', ListType.films, 1);
    final film = await laptop.lists.addItem(list.id, 'Live film');
    final laptopPhotos = laptop.photos();
    final id = await laptopPhotos.addPhoto(film.id, _poster);
    await laptopPhotos.run();
    expect(await laptop.lists.photos.pending(id), isNull);
    await laptop.engine.sync();
    final mine = (await laptop.lists.photos.cached(id))!.bytes;
    final mineThumb = (await laptop.lists.photos.cached(photoThumbId(id)))!;
    final quota = await laptop.engine.api.photoQuota();
    // Counted at what the storage holds: the photo and its thumbnail.
    expect(quota.usedBytes, before + mine.length + mineThumb.bytes.length);

    await phone.engine.sync();
    expect((await phone.lists.getItem(film.id))!.photoId, id);
    // A list row gets the thumbnail only.
    final row = await phone.photos().loadThumb(id);
    expect((row as PhotoReady).bytes, mineThumb.bytes);
    expect(await phone.lists.photos.cached(id), isNull);
    final shown = await phone.photos().load(id);
    expect(shown, isA<PhotoReady>());
    expect((shown as PhotoReady).bytes, mine);

    // Removing it frees its space and the server forgets it.
    await laptop.photos().removePhoto(film.id);
    await laptopPhotos.run();
    expect((await laptop.engine.api.photoQuota()).usedBytes, before);
    await expectLater(
      laptop.engine.api.photoDownload(id),
      throwsA(
        isA<SyncHttpException>().having((e) => e.code, 'code', 'not_found'),
      ),
    );
    await laptop.lists.deleteList(list.id);
    await laptop.engine.sync();
    await laptop.db.close();
    await phone.db.close();
  }, skip: _server == null ? 'Set TASKWISE_TEST_SERVER to run' : false);

  test('the lists are the same for an assistant and the app', () async {
    final assistant = await _connectAssistant();
    if (assistant == null) return markTestSkipped('The connector is off.');
    final laptop = await _signIn('Live laptop', DateTime.now().toUtc());
    addTearDown(laptop.db.close);
    final name = 'Live show ${DateTime.now().microsecondsSinceEpoch}';

    // The assistant adds a series and rates an episode; the app has it, on
    // its own hidden list and with its own season records.
    final made = await assistant('create_list_item', {
      'type': 'series',
      'title': name,
      'seasons': [10, 8],
    });
    final id = made['id']! as String;
    await assistant('update_episodes', {
      'item_id': id,
      'watched_up_to': {'season': 1, 'episode': 4},
      'episodes': [
        {'season': 1, 'episode': 2, 'rating': 4.5},
      ],
    });
    await laptop.engine.sync();
    var item = (await laptop.lists.getItem(id))!;
    expect(item.title, name);
    expect(item.listId, laptop.lists.shelfId(ListType.series));
    expect(item.status, ItemStatus.watching);
    expect((item.season, item.episode), (1, 4));
    final parts = await laptop.lists.watchParts(id).first;
    expect(
      [for (final p in parts) (p.season, p.episode, p.episodeCount, p.rating)],
      [(1, null, 10, null), (1, 2, null, 9), (2, null, 8, null)],
    );

    // The app goes on; the assistant sees that.
    await laptop.lists.rateEpisode(id, 1, 2, 6);
    await laptop.lists.setStatus(id, ItemStatus.completed);
    await laptop.engine.sync();
    final seen = await assistant('get_list_item', {'item_id': id});
    expect(seen['status'], 'completed');
    expect(seen['watched_up_to'], {'season': 2, 'episode': 8});
    expect(seen['average_episode_rating'], 3);

    // Deleted there, restored in the app, and the other way round.
    await assistant('delete_list_entry', {'kind': 'item', 'id': id});
    await laptop.engine.sync();
    expect(await laptop.lists.getItem(id), isNull);
    await assistant('restore_list_entry', {'kind': 'item', 'id': id});
    await laptop.engine.sync();
    item = (await laptop.lists.getItem(id))!;
    await laptop.lists.deleteItem(id);
    await laptop.engine.sync();
    final restored = await assistant('restore_list_entry', {
      'kind': 'item',
      'id': id,
    });
    expect((restored['seasons']! as List), hasLength(2));
    await laptop.engine.sync();
    expect(await laptop.lists.watchParts(id).first, hasLength(3));
  }, skip: _server == null ? 'Set TASKWISE_TEST_SERVER to run' : false);

  test('semesters are the same for an assistant and the app', () async {
    final assistant = await _connectAssistant();
    if (assistant == null) return markTestSkipped('The connector is off.');
    final laptop = await _signIn('Live laptop', DateTime.now().toUtc());
    addTearDown(laptop.db.close);

    // The assistant adds a semester with a subject, marks a class and adds
    // an exam; the app has all of it and counts the same.
    final semester = await assistant('create_semester', {
      'name': 'Live semester',
      'start': '2026-10-01',
      'end': '2027-01-31',
      'grading_system': 'bologna',
    });
    final semesterId = semester['id']! as String;
    final made = await assistant('create_subject', {
      'semester_id': semesterId,
      'name': 'Live maths',
      'credits': 6,
      'class_times': [
        {'weekday': 'monday', 'start': '10:00', 'end': '11:30', 'room': '12'},
      ],
    });
    final id = made['id']! as String;
    await assistant('mark_class', {
      'subject_id': id,
      'date': '2026-11-02',
      'mark': 'absent',
    });
    await assistant('create_grade_item', {
      'subject_id': id,
      'name': 'Midterm',
      'full_mark': 40,
      'score': 34,
      'date': '2026-11-20',
      'time': '09:00',
    });
    await laptop.engine.sync();
    final inApp = (await laptop.lessons.watchSemester(semesterId).first)!;
    final subject = (await laptop.lessons.getSubject(id))!;
    var marks = await laptop.lessons.watchMarks(id).first;
    var items = await laptop.lessons.watchGradeItems(id).first;
    expect(inApp.grading, GradingScale.preset(GradingSystem.bologna));
    expect(absences(subject, inApp, marks).absent, 1);
    expect(subjectGrade(items, inApp.grading)!.band!.label, 'B');

    // The app marks the same class again and grades another exam: one mark,
    // and the assistant sees the same grade as the app.
    await laptop.lessons.markClass(
      id,
      LocalDate(2026, 11, 2),
      subject.classTimes.single.id,
      MarkState.attended,
    );
    final last = await laptop.lessons.addGradeItem(id, 'Final', fullMark: 60);
    await laptop.lessons.saveGradeItem(last.copyWith(score: () => 30));
    await laptop.engine.sync();
    marks = await laptop.lessons.watchMarks(id).first;
    items = await laptop.lessons.watchGradeItems(id).first;
    expect(marks, hasLength(1));
    final seen = await assistant('get_subject', {'subject_id': id});
    final absent = (seen['absences']! as Map)['absent'];
    final grade = seen['grade_so_far']! as Map;
    expect(absent, absences(subject, inApp, marks).absent);
    expect(grade['percent'], subjectGrade(items, inApp.grading)!.percent);
    expect(grade['band'], subjectGrade(items, inApp.grading)!.band!.label);

    // Deleted in the app, restored by the assistant, with all of it.
    await laptop.lessons.deleteSemester(semesterId);
    await laptop.engine.sync();
    await assistant('restore_semester_entry', {
      'kind': 'semester',
      'id': semesterId,
    });
    await laptop.engine.sync();
    expect(await laptop.lessons.watchGradeItems(id).first, hasLength(2));
    // The other test counts on an account without semesters.
    await assistant('delete_semester_entry', {
      'kind': 'semester',
      'id': semesterId,
    });
    await laptop.engine.sync();
    expect(await laptop.lessons.getSubject(id), isNull);
  }, skip: _server == null ? 'Set TASKWISE_TEST_SERVER to run' : false);

  test('a semester stays in step through the real server', () async {
    final start = DateTime.now().toUtc();
    final laptop = await _signIn('Live laptop', start);
    final phone = await _signIn('Live phone', start);

    final today = LocalDate.fromDateTime(start);
    final semester = await laptop.lessons.createSemester(
      name: 'Live semester',
      colorValue: 0xFF00897B,
      start: today.addDays(-30),
      end: today.addDays(60),
      totalCredits: 30,
      grading: GradingScale.preset(GradingSystem.bologna),
    );
    final subject = await laptop.lessons.addSubject(
      semester.id,
      'Live maths',
      credits: 6,
    );
    const slot = ClassTime(id: 'a', weekday: 1, start: 600, end: 690);
    await laptop.lessons.saveSubject(subject.copyWith(classTimes: [slot]));
    await laptop.lessons.markClass(
      subject.id,
      today.addDays(-7),
      'a',
      MarkState.absent,
    );
    await laptop.lessons.addLecture(subject.id, 'Live limits');
    await laptop.lessons.addGradeItem(subject.id, 'Live quiz', fullMark: 10);
    await laptop.engine.sync();

    await phone.engine.sync();
    expect((await phone.lessons.getSemesters()).single.name, 'Live semester');
    final mirrored =
        (await phone.lessons.watchSubjects(semester.id).first).single;
    expect((mirrored.name, mirrored.classTimes.single.id), ('Live maths', 'a'));
    expect(
      (await phone.lessons.watchMarks().first).single.state,
      MarkState.absent,
    );
    expect(await phone.lessons.watchLectures(subject.id).first, hasLength(1));
    expect(await phone.lessons.watchGradeItems().first, hasLength(1));

    // Deleted on the phone: gone on the laptop; the phone's Undo brings it
    // back on both.
    phone.clock.advance(const Duration(minutes: 1));
    final at = await phone.lessons.deleteSemester(semester.id);
    await phone.engine.sync();
    await laptop.engine.sync();
    expect(await laptop.lessons.getSemesters(), isEmpty);
    expect(await laptop.lessons.watchSubjects().first, isEmpty);

    phone.clock.advance(const Duration(minutes: 1));
    await phone.lessons.restoreSemester(semester.id, at);
    await phone.engine.sync();
    await laptop.engine.sync();
    expect((await laptop.lessons.getSemesters()).single.id, semester.id);
    expect(await laptop.lessons.watchMarks().first, hasLength(1));
    expect(await laptop.lessons.watchGradeItems().first, hasLength(1));

    await laptop.db.close();
    await phone.db.close();
  }, skip: _server == null ? 'Set TASKWISE_TEST_SERVER to run' : false);

  test('a new device is let in by one that is signed in', () async {
    final start = DateTime.now().toUtc();
    final laptop = await _signIn('Link laptop', start);
    final api = laptop.engine.api;
    final link = await api.createDeviceLink();
    expect((await api.deviceLinkStatus(link.id)).asking, isNull);

    final id = 'linked-${start.microsecondsSinceEpoch}';
    Future<({String token, String code})> ask() => SyncApi(baseUrl: _server!)
        .askToJoin(
          linkToken: link.token,
          deviceId: id,
          deviceName: 'Linked phone',
          deviceType: DeviceType.android,
        );
    final asked = await ask();
    final phone = SyncApi(baseUrl: _server!, token: asked.token);
    expect(await phone.joinResult(), isNull);
    final asking = (await api.deviceLinkStatus(link.id)).asking!;
    expect(
      (asking.name, asking.type, asking.code),
      ('Linked phone', DeviceType.android, asked.code),
    );
    final linkInvalid = throwsA(
      isA<SyncHttpException>().having((e) => e.code, 'code', 'link_invalid'),
    );
    await expectLater(ask(), linkInvalid);

    expect((await api.approveDeviceLink(link.id)).id, id);
    expect((await api.deviceLinkStatus(link.id)).approved, isTrue);
    final login = (await phone.joinResult())!;
    expect(login.device.name, 'Linked phone');
    expect(login.account!.username, _user);
    expect((await phone.devices()).map((d) => d.id), contains(id));

    // Refused, and taken back.
    final second = await api.createDeviceLink();
    await api.cancelDeviceLink(second.id);
    await expectLater(api.deviceLinkStatus(second.id), linkInvalid);
    await phone.withdrawJoin();
    await expectLater(phone.joinResult(), linkInvalid);
    await laptop.db.close();
  }, skip: _server == null ? 'Set TASKWISE_TEST_SERVER to run' : false);

  test('two people on one server never see each other’s tasks', () async {
    final start = DateTime.now().toUtc();
    final friendName = 'friend-${start.microsecondsSinceEpoch}';
    final ownerLaptop = await _signIn('Owner laptop', start);
    final ownerApi = ownerLaptop.engine.api;

    // The owner invites a friend, who makes an account.
    final invite = await ownerApi.createInvite('Live friend');
    final outside = SyncApi(baseUrl: _server!);
    expect((await outside.linkInfo(invite.token)).invite, isTrue);
    await outside.acceptInvite(
      linkToken: invite.token,
      username: friendName,
      password: _password,
    );
    await expectLater(
      outside.linkInfo(invite.token),
      throwsA(
        isA<SyncHttpException>().having((e) => e.code, 'code', 'link_invalid'),
      ),
    );

    // Two devices each; the friend's first has the owner's device id.
    final ownerPhone = await _signIn('Owner phone', start);
    final friendLaptop = await _signIn(
      'Friend laptop',
      start,
      username: friendName,
      deviceId: ownerLaptop.id,
    );
    final friendPhone = await _signIn(
      'Friend phone',
      start,
      username: friendName.toUpperCase(),
    );
    final mine = await ownerLaptop.tasks.createTask(title: 'The owner’s');
    final theirs = await friendLaptop.tasks.createTask(title: 'The friend’s');
    for (final d in [ownerLaptop, friendLaptop, ownerPhone, friendPhone]) {
      await d.engine.sync();
    }
    expect((await ownerPhone.task(mine.id))!.title, 'The owner’s');
    expect(await ownerPhone.task(theirs.id), isNull);
    expect((await friendPhone.task(theirs.id))!.title, 'The friend’s');
    expect(await friendPhone.task(mine.id), isNull);
    expect(friendPhone.engine.serverDevices, hasLength(2));

    // Only the owner manages people.
    await expectLater(
      friendPhone.engine.api.people(),
      throwsA(
        isA<SyncHttpException>().having((e) => e.code, 'code', 'owner_only'),
      ),
    );
    final friend = (await ownerApi.people()).people.singleWhere(
      (p) => p.username == friendName,
    );
    expect(friend.devices, 2);

    // Paused, resumed.
    Matcher fails(String code) =>
        throwsA(isA<SyncHttpException>().having((e) => e.code, 'code', code));
    await ownerApi.setPersonPaused(friend.id, true);
    await expectLater(friendPhone.engine.sync(), fails('account_paused'));
    await ownerApi.setPersonPaused(friend.id, false);
    await friendPhone.engine.sync();

    // A new password, with a link.
    final reset = await ownerApi.createResetLink(friend.id, _password);
    expect(
      await outside.resetPassword(
        linkToken: reset.token,
        password: 'a new live password',
        signOutDevices: false,
      ),
      friendName,
    );
    await friendPhone.engine.sync();
    await friendPhone.engine.api.changePassword(
      currentPassword: 'a new live password',
      newPassword: _password,
      signOutOthers: true,
    );
    await expectLater(friendLaptop.engine.sync(), fails('unauthorized'));
    // The owner's device with the same id isn't signed out by that.
    await ownerLaptop.engine.sync();

    // Removed, and brought back.
    await ownerApi.removePerson(friend.id, _password);
    await expectLater(friendPhone.engine.sync(), fails('unauthorized'));
    await ownerApi.restorePerson(friend.id);
    final again = await _signIn('Friend again', start, username: friendName);
    await again.engine.sync();
    expect((await again.task(theirs.id))!.title, 'The friend’s');
    await ownerApi.removePerson(friend.id, _password);

    for (final d in [
      ownerLaptop,
      ownerPhone,
      friendLaptop,
      friendPhone,
      again,
    ]) {
      await d.db.close();
    }
  }, skip: _server == null ? 'Set TASKWISE_TEST_SERVER to run' : false);

  test('an encrypted account: the server never sees a title', () async {
    final start = DateTime.now().toUtc();
    final name = 'sealed-${start.microsecondsSinceEpoch}';
    final owner = await _signIn('Owner', start);
    final invite = await owner.engine.api.createInvite('Sealed');
    await SyncApi(baseUrl: _server!).acceptInvite(
      linkToken: invite.token,
      username: name,
      password: _password,
    );
    final laptop = await _signIn('Laptop', start, username: name);
    final phone = await _signIn('Phone', start, username: name);
    final task = await laptop.tasks.createTask(title: 'A sealed title');
    await laptop.tasks.addSubtask(task.id, 'A sealed step');
    final shows = await laptop.lists.createList(
      'A sealed list',
      ListType.series,
      0xFF1E88E5,
    );
    final show = await laptop.lists.addItem(shows.id, 'A sealed show');
    final photosOn = await _photosOn(laptop.engine.api);
    final plainPhoto = photosOn
        ? await laptop.photos().addPhoto(show.id, _poster)
        : null;
    if (photosOn) await laptop.photos().run();
    await laptop.engine.sync();

    SyncEngine unlocked(_Device d, Vault vault) => SyncEngine(
      db: d.db,
      deviceId: d.id,
      vault: vault,
      api: SyncApi(
        baseUrl: _server!,
        token: d.engine.api.token,
        keyId: vault.keyId,
      ),
    );
    Matcher fails(String code) =>
        throwsA(isA<SyncHttpException>().having((e) => e.code, 'code', code));
    Future<String> onServer(SyncApi api) async =>
        (await api.pull(since: 0)).changes.join('\n');

    final made = await createVault('a long encryption key');
    await laptop.engine.api.turnOnEncryption(
      keyId: made.vault.keyId,
      wrapped: made.wrapped.toJson(),
      password: _password,
    );
    final laptopEngine = unlocked(laptop, made.vault);
    expect(await onServer(laptopEngine.api), contains('A sealed title'));
    await laptopEngine.convert(plain: false);
    expect((await laptopEngine.api.encryption()).remaining, 0);
    expect(await onServer(laptopEngine.api), isNot(contains('A sealed')));
    if (plainPhoto != null) {
      // The photo is uploaded again, sealed, under a new id.
      laptop.clock.advance(const Duration(minutes: 1));
      await laptop.photos(api: laptopEngine.api, vault: made.vault).run();
      await laptopEngine.sync();
      final sealedPhoto = (await laptop.lists.getItem(show.id))!.photoId!;
      expect(sealedPhoto, isNot(plainPhoto));
      final raw = await laptopEngine.api.getPhotoBytes(
        await laptopEngine.api.photoDownload(sealedPhoto),
      );
      expect(sealedPhotoKey(raw!), made.vault.keyId);
      await expectLater(
        laptopEngine.api.photoDownload(plainPhoto),
        fails('not_found'),
      );
    }

    // The phone has to unlock first; its edit waits until then.
    final edit = await phone.tasks.createTask(title: 'A sealed edit');
    await expectLater(phone.engine.sync(), fails('encryption_key'));
    final info = await phone.engine.api.encryption();
    final wrapped = WrappedKeys.fromJson(info.keyId!, info.wrapped!);
    expect(await unlockVault(wrapped, 'a wrong encryption key'), isNull);
    final phoneEngine = unlocked(
      phone,
      (await unlockVault(wrapped, made.recoveryCode))!,
    );
    await phoneEngine.sync();
    expect((await phone.task(task.id))!.title, 'A sealed title');
    expect((await phone.lists.getItem(show.id))!.title, 'A sealed show');
    if (plainPhoto != null) {
      final photo = (await phone.lists.getItem(show.id))!.photoId!;
      final locked = await phone.photos(api: phoneEngine.api).load(photo);
      expect(locked, isA<PhotoLocked>());
      final opened = await phone
          .photos(api: phoneEngine.api, vault: phoneEngine.vault)
          .load(photo);
      expect(opened, isA<PhotoReady>());
      expect(
        (opened as PhotoReady).bytes,
        (await laptop.lists.photos.cached(photo))!.bytes,
      );
    }
    await laptopEngine.sync();
    expect((await laptop.task(edit.id))!.title, 'A sealed edit');
    expect(await onServer(laptopEngine.api), isNot(contains('A sealed')));

    // Off again: everything is readable, and plain devices sync.
    await expectLater(
      laptopEngine.api.turnOffEncryption(_password),
      fails('conflict'),
    );
    expect(await laptopEngine.convert(plain: true), isEmpty);
    // Readable, each with its sealed copy as proof until it is off.
    expect(await onServer(laptopEngine.api), contains('encCopy'));
    await laptopEngine.api.turnOffEncryption(_password);
    await expectLater(phoneEngine.sync(), fails('encryption_key'));
    expect(await onServer(laptop.engine.api), contains('A sealed edit'));
    expect(await onServer(laptop.engine.api), isNot(contains('encCopy')));
    expect((await laptop.engine.api.pull(since: 0)).resets, 0);
    await phone.engine.sync();

    final person = (await owner.engine.api.people()).people.singleWhere(
      (p) => p.username == name,
    );
    await owner.engine.api.removePerson(person.id, _password);
    for (final d in [owner, laptop, phone]) {
      await d.db.close();
    }
  }, skip: _server == null ? 'Set TASKWISE_TEST_SERVER to run' : false);
}
