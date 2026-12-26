import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:taskwise/data/db/app_database.dart';
import 'package:taskwise/data/repositories/category_repository.dart';
import 'package:taskwise/data/repositories/lesson_repository.dart';
import 'package:taskwise/data/repositories/list_repository.dart';
import 'package:taskwise/data/repositories/place_repository.dart';
import 'package:taskwise/data/repositories/reminder_repository.dart';
import 'package:taskwise/data/repositories/settings_repository.dart';
import 'package:taskwise/data/repositories/task_repository.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import 'test_db.dart';

/// Devices' clocks differ. An edit must be stamped after the version it
/// changes even when that version, from a device whose clock runs ahead, is
/// "later" than this device's now: otherwise it loses last-write-wins and
/// the devices stay different.
void main() {
  late AppDatabase db;
  late FakeClock clock;

  /// How far the other device's clock is ahead.
  const ahead = Duration(minutes: 10);
  const me = 'a-this-device';

  late TaskRepository tasks;
  late ReminderRepository reminders;
  late CategoryRepository categories;
  late PlaceRepository places;
  late ListRepository lists;
  late LessonRepository lessons;
  late SettingsRepository settings;

  /// The same database seen by [device], as if its rows were pulled.
  void use(String device) {
    tasks = TaskRepository(db, deviceId: device, clock: clock.call);
    reminders = ReminderRepository(db, deviceId: device, clock: clock.call);
    categories = CategoryRepository(db, deviceId: device, clock: clock.call);
    places = PlaceRepository(db, deviceId: device, clock: clock.call);
    lists = ListRepository(db, deviceId: device, clock: clock.call);
    lessons = LessonRepository(db, deviceId: device, clock: clock.call);
    settings = SettingsRepository(db, deviceId: device, clock: clock.call);
  }

  Future<Map<String, Map<String, Object?>>> rows() async => {
    for (final (table, _, where) in AppDatabase.syncedTables)
      for (final row
          in await db.customSelect('SELECT * FROM $table${where ?? ''}').get())
        '$table/${row.data['id']}': row.data,
  };

  /// Makes rows with [make] on a device that is [ahead], then changes them
  /// with [edit] on this one, and checks that every changed row is stamped
  /// after the version it replaces. Returns how many rows changed.
  Future<int> expectLaterStamps<T>(
    Future<T> Function() make,
    Future<void> Function(T made) edit,
  ) async {
    clock.advance(ahead);
    use('z-other-device');
    final made = await make();
    clock.advance(-ahead);
    use(me);
    final before = await rows();
    await edit(made);
    final after = await rows();
    var changed = 0;
    for (final MapEntry(key: id, value: old) in before.entries) {
      final now = after[id]!;
      if ('$now' == '$old') continue;
      changed++;
      expect(
        now['updated_at']! as int,
        greaterThan(old['updated_at']! as int),
        reason: '$id was stamped before the version it replaces',
      );
      expect(now['updated_by_device'], me, reason: id);
    }
    return changed;
  }

  setUp(() {
    db = openTestDatabase();
    clock = FakeClock(DateTime.utc(2026, 12, 26, 9));
  });
  tearDown(() => db.close());

  Future<Task> task() => tasks.createTask(title: 'Buy milk');

  test('tasks', () async {
    expect(
      await expectLaterStamps(
        task,
        (t) => tasks.saveTask(t.copyWith(title: 'Buy bread')),
      ),
      1,
    );
    expect(
      await expectLaterStamps(task, (t) => tasks.setDone(t.id, done: true)),
      1,
    );
    expect(await expectLaterStamps(task, (t) => tasks.deleteTask(t.id)), 1);
    expect(
      await expectLaterStamps(() async {
        final t = await task();
        await tasks.deleteTask(t.id);
        return t;
      }, (t) => tasks.restoreTask(t.id)),
      1,
    );
  });

  test(
    'completing a repeating task, undoing it and completing again',
    () async {
      expect(
        await expectLaterStamps(
          () async {
            final t = await tasks.createTask(
              title: 'Water the plants',
              dueDate: LocalDate(2026, 12, 26),
            );
            await tasks.addSubtask(t.id, 'Balcony');
            return (await tasks.saveTask(
              t.copyWith(recurrenceRule: () => 'FREQ=DAILY'),
            ))!;
          },
          (t) async {
            final done = await tasks.setDone(t.id, done: true);
            await tasks.undoCompletion(t.id, done);
            await tasks.setDone(t.id, done: true);
          },
        ),
        1,
      );
    },
  );

  test('subtasks, tags and devices of a task', () async {
    expect(
      await expectLaterStamps(
        () async {
          final t = await task();
          return [
            (await tasks.addSubtask(t.id, 'One')).id,
            (await tasks.addSubtask(t.id, 'Two')).id,
            (await tasks.addSubtask(t.id, 'Three')).id,
          ];
        },
        (ids) async {
          await tasks.renameSubtask(ids[0], 'First');
          await tasks.setSubtaskDone(ids[1], done: true);
          await tasks.deleteSubtask(ids[2]);
        },
      ),
      3,
    );
    expect(
      await expectLaterStamps(() async {
        final t = await task();
        final tag = await tasks.findOrCreateTag('errands');
        await tasks.setTaskTags(t.id, {tag.id});
        return t;
      }, (t) => tasks.setTaskTags(t.id, {})),
      1,
    );
    expect(
      await expectLaterStamps(() async {
        final t = await task();
        await tasks.setTaskTargets(t.id, all: false, deviceIds: {'phone'});
        return t;
      }, (t) => tasks.setTaskTargets(t.id, all: true)),
      2,
    );
  });

  test('reminders', () async {
    Future<Reminder> atPlace() async => reminders.addLocation(
      (await task()).id,
      latitude: 33.3,
      longitude: 44.4,
      radiusMeters: 200,
      trigger: LocationTrigger.arrive,
    );
    expect(
      await expectLaterStamps(
        atPlace,
        (r) => reminders.updateLocation(
          r.id,
          latitude: 33.4,
          longitude: 44.5,
          radiusMeters: 300,
          trigger: LocationTrigger.leave,
        ),
      ),
      1,
    );
    expect(await expectLaterStamps(atPlace, (r) => reminders.delete(r.id)), 1);
  });

  test('categories, with the tasks in them', () async {
    Future<Category> withTask() async {
      final category = await categories.createCategory('Home', 1);
      await tasks.createTask(title: 'Clean', categoryId: category.id);
      return category;
    }

    expect(
      await expectLaterStamps(
        withTask,
        (c) => categories.updateCategory(c.id, name: 'House'),
      ),
      1,
    );
    expect(
      await expectLaterStamps(withTask, (c) => categories.deleteCategory(c.id)),
      2,
    );
  });

  test('places, with the reminders at them', () async {
    Future<Place> withReminder() async {
      final place = await places.createPlace(
        name: 'Home',
        latitude: 33.3,
        longitude: 44.4,
      );
      await reminders.addLocation(
        (await task()).id,
        placeId: place.id,
        radiusMeters: 200,
        trigger: LocationTrigger.arrive,
      );
      return place;
    }

    expect(
      await expectLaterStamps(
        withReminder,
        (p) => places.updatePlace(p.id, name: 'House'),
      ),
      1,
    );
    expect(
      await expectLaterStamps(withReminder, (p) => places.deletePlace(p.id)),
      2,
    );
  });

  test('lists, items and parts', () async {
    Future<(TaskList, ListItem)> withItem() async {
      final list = await lists.createList('Series', ListType.series, 1);
      final item = await lists.addItem(list.id, 'Frieren');
      await lists.savePart(item.id, season: 1, rating: () => 8);
      return (list, item);
    }

    expect(
      await expectLaterStamps(withItem, (made) async {
        final (list, item) = made;
        await lists.saveList(list.copyWith(name: 'Shows'));
        await lists.saveItem(item.copyWith(title: 'Sousou no Frieren'));
        await lists.savePart(item.id, season: 1, rating: () => 9);
      }),
      3,
    );
    expect(
      await expectLaterStamps(
        withItem,
        (made) => lists.deletePart(lists.partId(made.$2.id, 1, null)),
      ),
      1,
    );
    // Undo, though the delete is stamped ahead of this clock.
    expect(
      await expectLaterStamps(() async {
        final (list, item) = await withItem();
        return (list.id, await lists.deleteList(list.id));
      }, (deleted) => lists.restoreList(deleted.$1, deleted.$2)),
      3,
    );
  });

  test('semesters, subjects, classes, lectures and grades', () async {
    final day = LocalDate(2026, 12, 27);
    expect(
      await expectLaterStamps(
        () async {
          final semester = await lessons.createSemester(
            name: 'Autumn',
            colorValue: 1,
            start: LocalDate(2026, 10, 1),
            end: LocalDate(2027, 1, 31),
            grading: GradingScale.preset(GradingSystem.bologna),
          );
          final subject = await lessons.addSubject(semester.id, 'Physics');
          await lessons.markClass(subject.id, day, 's1', MarkState.attended);
          await lessons.markClass(subject.id, day, 's2', MarkState.attended);
          final lecture = await lessons.addLecture(subject.id, 'Waves');
          final grade = await lessons.addGradeItem(
            subject.id,
            'Quiz 1',
            fullMark: 10,
          );
          return (semester, subject, lecture, grade);
        },
        (made) async {
          final (semester, subject, lecture, grade) = made;
          await lessons.saveSemester(semester.copyWith(name: 'Fall'));
          await lessons.saveSubject(subject.copyWith(name: 'Physics 1'));
          await lessons.markClass(subject.id, day, 's1', MarkState.absent);
          await lessons.markClass(subject.id, day, 's2', null);
          await lessons.saveLecture(lecture.copyWith(title: 'Sound'));
          await lessons.saveGradeItem(grade.copyWith(name: 'Quiz one'));
        },
      ),
      6,
    );
  });

  test('settings that sync', () async {
    expect(
      await expectLaterStamps(
        () => settings.setWeekStart(WeekStart.monday),
        (_) => settings.setWeekStart(WeekStart.saturday),
      ),
      1,
    );
  });

  test('two edits in the same millisecond', () async {
    use(me);
    final t = await task();
    final first = await tasks.saveTask(t.copyWith(title: 'Buy bread'));
    final second = await tasks.saveTask(t.copyWith(title: 'Buy eggs'));
    expect(second!.updatedAt.isAfter(first!.updatedAt), isTrue);
  });

  test('the usual edit is stamped now', () async {
    use(me);
    final t = await task();
    clock.advance();
    final saved = await tasks.saveTask(t.copyWith(title: 'Buy bread'));
    expect(saved!.updatedAt, clock());
    final queued = await db
        .customSelect(
          'SELECT updated_at FROM sync_outbox WHERE record_id = ?',
          variables: [Variable.withString(t.id)],
        )
        .getSingle();
    expect(queued.data['updated_at'], clock().millisecondsSinceEpoch);
  });
}
