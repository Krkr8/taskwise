import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:taskwise/data/app_settings.dart';
import 'package:taskwise/data/backup.dart';
import 'package:taskwise/data/repositories/category_repository.dart';
import 'package:taskwise/data/repositories/lesson_repository.dart';
import 'package:taskwise/data/repositories/list_repository.dart';
import 'package:taskwise/data/repositories/settings_repository.dart';
import 'package:taskwise/data/repositories/task_repository.dart';
import 'package:taskwise/encryption/vault.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import 'test_db.dart';

void main() {
  test(
    'export, then import into an empty device, gives the same data',
    () async {
      final a = openTestDatabase();
      final clock = FakeClock();
      final tasks = TaskRepository(a, deviceId: 'a', clock: clock.call);
      final home = await CategoryRepository(
        a,
        deviceId: 'a',
        clock: clock.call,
      ).createCategory('Home', 0xFF43A047);
      final task = await tasks.createTask(
        title: 'Water the plants',
        dueDate: LocalDate(2026, 10, 21),
        categoryId: home.id,
      );
      await tasks.addSubtask(task.id, 'Balcony');
      await tasks.setTaskTags(task.id, {
        (await tasks.findOrCreateTag('home')).id,
      });
      await SettingsRepository(
        a,
        deviceId: 'a',
        clock: clock.call,
      ).setWeekStart(WeekStart.monday);
      final gone = await tasks.createTask(title: 'Deleted one');
      await tasks.deleteTask(gone.id);

      final json = await Backup(a, deviceId: 'a', clock: clock.call).export();
      final decoded = jsonDecode(json) as Map<String, Object?>;
      expect(decoded['format'], 'taskwise-backup');
      expect(json, isNot(contains('Deleted one')));

      final b = openTestDatabase();
      final report = await Backup(b, deviceId: 'b').import(json);
      expect(report.added, 6); // setting, category, tag, task, subtask, link
      expect(report.skipped, 0);

      final restored = TaskRepository(b, deviceId: 'b');
      final copy = (await restored.getTask(task.id))!;
      expect(copy.title, 'Water the plants');
      expect(copy.categoryId, home.id);
      expect(
        (await restored.watchSubtasks(task.id).first).single.title,
        'Balcony',
      );
      expect(
        (await SettingsRepository(b, deviceId: 'b').loadSettings()).weekStart,
        WeekStart.monday,
      );
      // Imported records go to the other devices on the next sync.
      expect(await b.select(b.syncOutbox).get(), hasLength(6));

      // Exporting again gives the same records.
      final again = jsonDecode(await Backup(b, deviceId: 'b').export()) as Map;
      expect(again['records'], decoded['records']);
      await a.close();
      await b.close();
    },
  );

  test(
    'a newer edit on this device is kept; a deleted task comes back',
    () async {
      final db = openTestDatabase();
      final clock = FakeClock();
      final tasks = TaskRepository(db, deviceId: 'd', clock: clock.call);
      final edited = await tasks.createTask(title: 'Old title');
      final deleted = await tasks.createTask(title: 'Call grandma');
      final backup = Backup(db, deviceId: 'd', clock: clock.call);
      final json = await backup.export();

      clock.advance();
      await tasks.saveTask(edited.copyWith(title: 'New title'));
      await tasks.deleteTask(deleted.id);
      clock.advance();

      final report = await backup.import(json);
      expect(report, (added: 0, updated: 1, kept: 1, skipped: 0));
      expect((await tasks.getTask(edited.id))!.title, 'New title');
      final back = (await tasks.getTask(deleted.id))!;
      expect(back.deleted, isFalse);
      expect(back.updatedAt.isAfter(deleted.updatedAt), isTrue);
      await db.close();
    },
  );

  test(
    'wrong files and newer formats are refused; bad records skipped',
    () async {
      final db = openTestDatabase();
      final backup = Backup(db, deviceId: 'd');
      Matcher refused(BackupProblem p) => throwsA(
        isA<BackupException>().having((e) => e.problem, 'problem', p),
      );
      expect(backup.import('not json'), refused(BackupProblem.notABackup));
      expect(backup.import('{"a": 1}'), refused(BackupProblem.notABackup));
      expect(
        backup.import(
          '{"format": "taskwise-backup", "version": 2, "records": []}',
        ),
        refused(BackupProblem.tooNew),
      );
      final report = await backup.import(
        jsonEncode({
          'format': 'taskwise-backup',
          'version': 1,
          'records': [
            {
              'type': 'spaceship',
              'record': {'id': 'x'},
            },
            {
              'type': 'task',
              'record': {'id': 'y'},
            },
            'nonsense',
          ],
        }),
      );
      expect(report.skipped, 3);
      expect(await db.select(db.tasks).get(), isEmpty);
      await db.close();
    },
  );

  group("the server's nightly copy", () {
    final task = {
      'id': 't1',
      'title': 'Water the plants',
      'createdAt': '2026-12-25T10:00:00.000Z',
      'updatedAt': '2026-12-25T10:00:00.000Z',
      'updatedByDevice': 'phone',
      'deleted': false,
    };
    // As server/scripts/nightly.ts writes it.
    String copy(Map<String, Object?> record) => jsonEncode({
      'format': 'taskwise-backup',
      'version': 1,
      'createdAt': '2026-12-26T03:00:00.000Z',
      'records': [
        {'type': 'task', 'record': record},
      ],
    });

    test('is imported', () async {
      final db = openTestDatabase();
      final report = await Backup(db, deviceId: 'd').import(copy(task));
      expect(report, (added: 1, updated: 0, kept: 0, skipped: 0));
      final restored = await TaskRepository(db, deviceId: 'd').getTask('t1');
      expect(restored?.title, 'Water the plants');
      await db.close();
    });

    test('of an encrypted account opens with its key only', () async {
      final vault = (await createVault('correct horse battery')).vault;
      final other = (await createVault('another long secret')).vault;
      final sealed = copy(await vault.seal('task', task));
      expect(sealed, isNot(contains('Water')));

      final db = openTestDatabase();
      for (final wrong in [null, other]) {
        final report = await Backup(
          db,
          deviceId: 'd',
          vault: wrong,
        ).import(sealed);
        expect(report, (added: 0, updated: 0, kept: 0, skipped: 1));
      }
      expect(await db.select(db.tasks).get(), isEmpty);

      final report = await Backup(
        db,
        deviceId: 'd',
        vault: vault,
      ).import(sealed);
      expect(report, (added: 1, updated: 0, kept: 0, skipped: 0));
      final restored = await TaskRepository(db, deviceId: 'd').getTask('t1');
      expect(restored?.title, 'Water the plants');
      await db.close();
    });
  });

  test('lists are in the backup', () async {
    final a = openTestDatabase();
    final lists = ListRepository(a, deviceId: 'a');
    final films = await lists.createList('Films', ListType.films, 1);
    final item = await lists.addItem(films.id, 'Dune');
    await lists.addEpisode(item.id);
    await lists.savePart(item.id, season: 1, rating: () => 8);
    final json = await Backup(a, deviceId: 'a').export();

    final b = openTestDatabase();
    final report = await Backup(b, deviceId: 'b').import(json);
    expect(report.added, 4); // list, item, part, watch log
    final copy = ListRepository(b, deviceId: 'b');
    expect((await copy.getItem(item.id))?.title, 'Dune');
    expect(await copy.watchParts(item.id).first, hasLength(1));
    expect(await copy.watchLogs().first, hasLength(1));
    await a.close();
    await b.close();
  });

  test('lessons are in the backup', () async {
    final a = openTestDatabase();
    final lessons = LessonRepository(a, deviceId: 'a');
    final semester = await lessons.createSemester(
      name: 'Spring',
      colorValue: 1,
      start: LocalDate(2026, 2, 1),
      end: LocalDate(2026, 6, 1),
      grading: GradingScale.preset(GradingSystem.semester),
    );
    final subject = await lessons.addSubject(semester.id, 'Maths');
    await lessons.markClass(
      subject.id,
      LocalDate(2026, 2, 2),
      'mo',
      MarkState.absent,
    );
    await lessons.addLecture(subject.id, 'Limits');
    await lessons.addGradeItem(subject.id, 'Final', fullMark: 60);
    final json = await Backup(a, deviceId: 'a').export();

    final b = openTestDatabase();
    final report = await Backup(b, deviceId: 'b').import(json);
    expect(report.added, 5);
    final copy = LessonRepository(b, deviceId: 'b');
    expect((await copy.getSubject(subject.id))?.name, 'Maths');
    expect(await copy.watchMarks().first, hasLength(1));
    await a.close();
    await b.close();
  });

  test('a backup can only change the settings that sync', () async {
    final db = openTestDatabase();
    final settings = SettingsRepository(db, deviceId: 'd');
    await settings.setSyncAccount(
      serverUrl: 'https://mine.example',
      username: 'me',
    );
    Future<String> device() =>
        ensureThisDevice(db, type: DeviceType.linux, name: 'laptop');
    final deviceId = await device();
    Map<String, Object?> setting(String key, String value) => {
      'type': 'setting',
      'record': {
        'id': key,
        'value': value,
        'updatedAt': '2030-01-01T00:00:00.000Z',
        'deleted': false,
        'updatedByDevice': 'x',
      },
    };
    final report = await Backup(db, deviceId: 'd').import(
      jsonEncode({
        'format': 'taskwise-backup',
        'version': 1,
        'records': [
          setting(SettingKeys.serverUrl, 'https://attacker.example'),
          setting(SettingKeys.syncUsername, 'attacker'),
          setting(SettingKeys.thisDeviceId, 'stolen'),
          setting(SettingKeys.theme, 'dark'),
          setting(SettingKeys.weekStart, 'monday'),
        ],
      }),
    );

    expect(report.added, 1);
    expect(report.skipped, 4);
    final sync = await settings.getSyncSettings();
    expect(sync.serverUrl, 'https://mine.example');
    expect(sync.username, 'me');
    expect(await device(), deviceId);
    final loaded = await settings.loadSettings();
    expect(loaded.theme, isNot(ThemePreference.dark));
    expect(loaded.weekStart, WeekStart.monday);
    await db.close();
  });

  test('an imported place radius stays within the limits', () async {
    final db = openTestDatabase();
    await Backup(db, deviceId: 'd').import(
      jsonEncode({
        'format': 'taskwise-backup',
        'version': 1,
        'records': [
          {
            'type': 'setting',
            'record': {
              'id': SettingKeys.defaultLocationRadius,
              'value': '-5',
              'updatedAt': '2030-01-01T00:00:00.000Z',
            },
          },
        ],
      }),
    );
    final settings = await SettingsRepository(db, deviceId: 'd').loadSettings();
    expect(settings.defaultLocationRadius, minLocationRadius);
    await db.close();
  });
}
