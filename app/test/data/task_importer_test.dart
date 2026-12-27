import 'package:flutter_test/flutter_test.dart';
import 'package:taskwise/data/db/app_database.dart';
import 'package:taskwise/data/repositories/task_repository.dart';
import 'package:taskwise/data/task_importer.dart';
import 'package:taskwise/notifications/time_zones.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import 'test_db.dart';

void main() {
  late AppDatabase db;
  late TaskRepository tasks;
  late TaskImporter importer;
  var now = DateTime(2026, 12, 26, 15);

  setUp(() {
    now = DateTime(2026, 12, 26, 15);
    db = openTestDatabase();
    tasks = TaskRepository(db, deviceId: 'me', clock: () => now);
    importer = TaskImporter(db, deviceId: 'me', clock: () => now);
  });
  tearDown(() => db.close());

  List<ImportedTask> file() => [
    ImportedTask(
        key: 'a',
        title: 'Essay',
        notes: 'Two pages',
        dueDate: LocalDate(2026, 12, 30),
        dueTimeMinutes: 600,
        priority: Priority.high,
        category: 'Uni',
        tags: ['Study', 'study ', 'home'],
        rule: RecurrenceRule.parse('DTSTART=20261230;FREQ=WEEKLY'),
      )
      ..addSubtask(ImportedTask(key: 'a1', title: 'Read'))
      ..addSubtask(ImportedTask(key: 'a2', title: 'Write', done: true)),
    ImportedTask(
      key: 'b',
      title: 'Exam',
      dueDate: LocalDate(2027, 1, 5),
      category: 'uni',
      reminders: [0, 1440],
    ),
    ImportedTask(
      key: 'c',
      title: 'Old',
      done: true,
      completedAt: DateTime.utc(2026, 1, 1, 10),
      dueDate: LocalDate(2026, 1, 1),
      dueTimeMinutes: 60,
    ),
  ];
  Future<TaskImportResult> add() => importer.add(
    ImportSource.todoist,
    file(),
    colors: [1, 2],
    defaultReminder: 15,
  );
  Future<Map<String, Task>> stored() async => {
    for (final e in await tasks.watchEntries().first) e.task.title: e.task,
  };
  Future<int> live(String table) async =>
      (await db
              .customSelect(
                'SELECT COUNT(*) AS n FROM $table WHERE deleted = 0',
              )
              .getSingle())
          .read<int>('n');

  test('stores tasks with everything that belongs to them', () async {
    final result = await add();
    expect((result.added, result.kept), (3, 0));
    final all = await stored();
    final essay = all['Essay']!;
    expect(essay.notes, 'Two pages');
    expect(essay.dueDate, LocalDate(2026, 12, 30));
    expect(essay.dueTimeMinutes, 600);
    expect(essay.priority, Priority.high);
    expect(essay.recurrenceRule, 'DTSTART=20261230;FREQ=WEEKLY');
    expect(all['Exam']!.categoryId, essay.categoryId);
    expect(all['Old']!.completedAt, DateTime.utc(2026, 1, 1, 10));
    expect(
      [
        for (final s in await tasks.watchSubtasks(essay.id).first)
          (s.title, s.done),
      ],
      [('Read', false), ('Write', true)],
    );
    expect((await tasks.watchTags().first).map((t) => t.name), [
      'home',
      'Study',
    ]);
    expect(await tasks.watchTaskTagIds(essay.id).first, hasLength(2));

    final reminders = {
      for (final r in await db.select(db.reminders).get())
        (r.taskId, r.minutesBeforeDue),
    };
    // The default for the one with a time, the file's own for the exam, and
    // none for a finished task.
    expect(reminders, {
      (essay.id, 15),
      (all['Exam']!.id, 0),
      (all['Exam']!.id, 1440),
    });
  });

  test('uses the categories and tags that are there', () async {
    await db
        .into(db.categories)
        .insert(
          CategoriesCompanion.insert(
            id: 'mine',
            name: 'UNI',
            colorValue: 5,
            updatedAt: now,
          ),
        );
    final tag = await tasks.findOrCreateTag('Home');
    final result = await add();
    expect((await stored())['Essay']!.categoryId, 'mine');
    expect(
      await tasks.watchTaskTagIds((await stored())['Essay']!.id).first,
      contains(tag.id),
    );
    // Undo leaves them alone.
    await importer.undo(result);
    expect(await live('categories'), 1);
    expect((await tasks.watchTags().first).map((t) => t.name), ['Home']);
  });

  test('the same file again adds nothing and keeps edits', () async {
    await add();
    final essay = (await stored())['Essay']!;
    await tasks.saveTask(essay.copyWith(title: 'My essay'));
    now = now.add(const Duration(days: 1));
    final again = await add();
    expect((again.added, again.kept), (0, 3));
    expect(again.records, isEmpty);
    expect((await stored()).keys, containsAll(['My essay', 'Exam', 'Old']));
    expect(await live('tasks'), 3);
  });

  test('undo takes it back, and importing again brings it back', () async {
    final result = await add();
    await importer.undo(result);
    expect(await stored(), isEmpty);
    expect(await live('categories'), 0);
    expect(await tasks.watchTags().first, isEmpty);

    // The clock hasn't moved: still newer than the deletion.
    final again = await add();
    expect((again.added, again.kept), (3, 0));
    final essay = (await stored())['Essay']!;
    expect(await tasks.watchSubtasks(essay.id).first, hasLength(2));
    expect(await tasks.watchTaskTagIds(essay.id).first, hasLength(2));
    expect(await live('categories'), 1);
  });

  test('two devices that import the same file make the same records', () async {
    final other = openTestDatabase();
    addTearDown(other.close);
    await add();
    await TaskImporter(
      other,
      deviceId: 'other',
      clock: () => now,
    ).add(ImportSource.todoist, file(), colors: [1, 2], defaultReminder: 15);
    for (final table in [
      'tasks',
      'subtasks',
      'tags',
      'task_tags',
      'reminders',
      'categories',
    ]) {
      Future<List<String>> ids(AppDatabase db) => db
          .customSelect('SELECT id FROM $table ORDER BY id')
          .map((row) => row.read<String>('id'))
          .get();
      expect(await ids(other), await ids(db), reason: table);
    }
  });

  test('times of other zones, for calendar files', () {
    final utc = DateTime.utc(2027, 1, 5, 9);
    expect(fromTimeZone(utc, 'UTC'), utc.toLocal());
    expect(
      fromTimeZone(utc, 'Asia/Baghdad')!.toUtc(),
      DateTime.utc(2027, 1, 5, 6),
    );
    expect(fromTimeZone(utc, 'Arab Standard Time'), isNull);
  });
}
