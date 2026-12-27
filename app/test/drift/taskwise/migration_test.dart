// dart format width=80
// ignore_for_file: unused_import
import 'package:drift/drift.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:taskwise/data/db/app_database.dart';
import 'package:flutter_test/flutter_test.dart';

import 'generated/schema.dart';

import 'generated/schema_v1.dart' as v1;
import 'generated/schema_v2.dart' as v2;

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;

  setUpAll(() {
    verifier = SchemaVerifier(GeneratedHelper());
  });

  group('simple database migrations', () {
    // These simple tests verify all possible schema updates with a simple (no
    // data) migration. This is a quick way to ensure that written database
    // migrations properly alter the schema.
    const versions = GeneratedHelper.versions;
    for (final (i, fromVersion) in versions.indexed) {
      group('from $fromVersion', () {
        for (final toVersion in versions.skip(i + 1)) {
          test('to $toVersion', () async {
            final schema = await verifier.schemaAt(fromVersion);
            final db = AppDatabase(schema.newConnection());
            await verifier.migrateAndValidate(db, toVersion);
            await db.close();
          });
        }
      });
    }
  });

  test('v1 to v3 keeps the data and queues synced rows for upload', () async {
    final schema = await verifier.schemaAt(1);
    final old = schema.rawDatabase;
    old
      ..execute(
        'INSERT INTO tasks (id, title, notes, priority, done, '
        'notify_all_devices, created_at, updated_at, deleted) '
        "VALUES ('t1', 'Old task', '', 'none', 0, 1, 1000, 2000, 0)",
      )
      ..execute(
        'INSERT INTO settings (id, value, synced, updated_at, deleted) '
        "VALUES ('week_start', 'monday', 1, 3000, 0), "
        "('theme', 'dark', 0, 3000, 0)",
      )
      ..execute(
        'INSERT INTO devices (id, name, type, updated_at, deleted) '
        "VALUES ('d1', 'Laptop', 'linux', 1000, 0)",
      );

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 3);

    // Raw SQL: the current table class has columns v3 doesn't (v5 skipped).
    final task = await db.customSelect('SELECT title FROM tasks').getSingle();
    expect(task.read<String>('title'), 'Old task');
    Future<List<String>> outbox() async => [
      for (final row in await db.select(db.syncOutbox).get())
        '${row.recordType}:${row.recordId}@${row.updatedAt}',
    ];
    // Devices and device-only settings are not synced as records.
    expect(
      await outbox(),
      unorderedEquals(['task:t1@2000', 'setting:week_start@3000']),
    );

    // From now on the triggers queue every write.
    await db.customStatement('DELETE FROM sync_outbox');
    await db.customStatement(
      'UPDATE tasks SET updated_at = '
      "${DateTime.utc(2026, 11, 2).millisecondsSinceEpoch} WHERE id = 't1'",
    );
    await db.customStatement(
      "UPDATE settings SET value = 'light', updated_at = 4000 WHERE id = 'theme'",
    );
    expect(await outbox(), [
      'task:t1@${DateTime.utc(2026, 11, 2).millisecondsSinceEpoch}',
    ]);
    await db.close();
  });

  test('v3 to v4 keeps reminders and adds an empty label', () async {
    final schema = await verifier.schemaAt(3);
    schema.rawDatabase.execute(
      'INSERT INTO reminders (id, task_id, kind, latitude, longitude, '
      'radius_meters, "trigger", updated_at, deleted) '
      "VALUES ('r1', 't1', 'location', 33.3, 44.4, 30, 'arrive', 1000, 0)",
    );
    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 4);
    // Not through `db.reminders`, which has columns of later versions.
    final row = await db.customSelect('SELECT * FROM reminders').getSingle();
    expect(row.data['latitude'], 33.3);
    expect(row.data['label'], equals(null));
    await db.close();
  });

  test('v4 to v5 keeps tasks and marks none skipped', () async {
    final schema = await verifier.schemaAt(4);
    schema.rawDatabase.execute(
      'INSERT INTO tasks (id, title, done, created_at, updated_at, deleted) '
      "VALUES ('t1', 'Old', 1, 1000, 1000, 0)",
    );
    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 5);
    final row = await db.select(db.tasks).getSingle();
    expect(row.done, isTrue);
    expect(row.skipped, isFalse);
    await db.close();
  });

  test('v5 to v6 keeps tasks and syncs new list rows', () async {
    final schema = await verifier.schemaAt(5);
    schema.rawDatabase.execute(
      'INSERT INTO tasks (id, title, done, skipped, created_at, updated_at, '
      "deleted) VALUES ('t1', 'Old', 0, 0, 1000, 1000, 0)",
    );
    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 6);
    expect((await db.select(db.tasks).getSingle()).title, 'Old');
    await db.delete(db.syncOutbox).go();
    await db
        .into(db.taskLists)
        .insert(
          TaskListsCompanion.insert(
            id: 'l1',
            updatedAt: DateTime.utc(2026, 12, 9),
            data: '{}',
          ),
        );
    final queued = await db.select(db.syncOutbox).getSingle();
    expect((queued.recordType, queued.recordId), ('list', 'l1'));
    await db.close();
  });

  test('v6 to v7 keeps lists and syncs new lesson rows', () async {
    final schema = await verifier.schemaAt(6);
    schema.rawDatabase.execute(
      'INSERT INTO task_lists (id, updated_at, deleted, data) '
      "VALUES ('l1', 1000, 0, '{\"name\":\"Films\"}')",
    );
    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 7);
    expect((await db.select(db.taskLists).getSingle()).id, 'l1');
    await db.delete(db.syncOutbox).go();
    await db
        .into(db.semesters)
        .insert(
          SemestersCompanion.insert(
            id: 's1',
            updatedAt: DateTime.utc(2026, 12, 9),
            data: '{}',
          ),
        );
    final queued = await db.select(db.syncOutbox).getSingle();
    expect((queued.recordType, queued.recordId), ('semester', 's1'));
    await db.close();
  });

  test('v6 to v7 pulls everything again, so lessons another device made '
      'while this one ran 1.9.0 (and skipped them) arrive', () async {
    final schema = await verifier.schemaAt(6);
    schema.rawDatabase.execute(
      'INSERT INTO settings (id, value, synced, updated_at, deleted) '
      "VALUES ('sync_seq', '412', 0, 1000, 0)",
    );
    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 7);
    final seq = await (db.select(
      db.settings,
    )..where((s) => s.id.equals('sync_seq'))).getSingle();
    expect(seq.value, '0');
    expect(await db.select(db.syncOutbox).get(), isEmpty);
    await db.close();
  });

  test('v7 to v8 keeps lists and adds photo tables that never sync', () async {
    final schema = await verifier.schemaAt(7);
    schema.rawDatabase.execute(
      'INSERT INTO list_items (id, updated_at, deleted, list_id, data) '
      "VALUES ('i1', 1000, 0, 'l1', '{\"title\":\"Dune\"}')",
    );
    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 8);
    expect((await db.select(db.listItems).getSingle()).id, 'i1');
    await db.delete(db.syncOutbox).go();
    await db
        .into(db.photoCache)
        .insert(
          PhotoCacheCompanion.insert(
            id: 'p1',
            bytes: Uint8List.fromList([1, 2, 3]),
            usedAt: 1000,
          ),
        );
    await db
        .into(db.photoOps)
        .insert(
          PhotoOpsCompanion.insert(photoId: 'p1', op: 'upload', notBefore: 0),
        );
    expect(await db.select(db.syncOutbox).get(), isEmpty);
    await db.close();
  });

  test('v8 to v9 keeps the photo outbox; nothing replaces another', () async {
    final schema = await verifier.schemaAt(8);
    schema.rawDatabase.execute(
      'INSERT INTO photo_ops (photo_id, op, not_before, attempts) '
      "VALUES ('p1', 'upload', 5, 1)",
    );
    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 9);
    final op = await db.select(db.photoOps).getSingle();
    expect(
      (op.photoId, op.op, op.notBefore, op.attempts),
      ('p1', 'upload', 5, 1),
    );
    expect(op.replaces, null);
    await db.close();
  });

  test('v9 to v10 keeps tasks, without a place in "My order", and pulls '
      'everything again', () async {
    final schema = await verifier.schemaAt(9);
    schema.rawDatabase
      ..execute(
        'INSERT INTO tasks (id, title, created_at, updated_at) '
        "VALUES ('t1', 'Buy milk', 1000, 1000)",
      )
      ..execute(
        'INSERT INTO settings (id, value, synced, updated_at, deleted) '
        "VALUES ('sync_seq', '412', 0, 1000, 0)",
      );
    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 10);
    final task = await db.select(db.tasks).getSingle();
    expect((task.title, task.position), ('Buy milk', null));
    final seq = await (db.select(
      db.settings,
    )..where((s) => s.id.equals('sync_seq'))).getSingle();
    expect(seq.value, '0');
    await db.close();
  });

  test('v10 to v11 keeps reminders, at every visit and any hour, and pulls '
      'everything again', () async {
    final schema = await verifier.schemaAt(10);
    schema.rawDatabase
      ..execute(
        'INSERT INTO reminders (id, task_id, kind, place_id, updated_at) '
        "VALUES ('r1', 't1', 'location', 'home', 1000)",
      )
      ..execute(
        'INSERT INTO settings (id, value, synced, updated_at, deleted) '
        "VALUES ('sync_seq', '412', 0, 1000, 0)",
      );
    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 11);
    final r = await db.select(db.reminders).getSingle();
    expect(
      (r.placeId, r.once, r.rangAt, r.fromMinutes, r.untilMinutes),
      ('home', false, null, null, null),
    );
    final seq = await (db.select(
      db.settings,
    )..where((s) => s.id.equals('sync_seq'))).getSingle();
    expect(seq.value, '0');
    await db.close();
  });
}
