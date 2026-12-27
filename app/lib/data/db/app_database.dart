import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../../logging/app_log.dart';
import 'app_database.steps.dart';
import 'converters.dart';
import 'tables.dart';

part 'app_database.g.dart';

/// The app's local SQLite database (local-first: the app works fully offline).
///
/// Schema changes: edit `tables.dart`, bump [schemaVersion], run
/// `dart run drift_dev make-migrations` from `app/`, then add a `fromXToY`
/// step in [migration] and fill in the generated migration test.
@DriftDatabase(
  tables: [
    Tasks,
    Subtasks,
    Categories,
    Tags,
    TaskTags,
    Reminders,
    Places,
    Devices,
    TaskTargetDevices,
    Settings,
    SyncOutbox,
    TaskLists,
    ListItems,
    ListParts,
    WatchLogs,
    Semesters,
    Subjects,
    ClassMarks,
    Lectures,
    GradeItems,
    PhotoCache,
    PhotoOps,
  ],
)
class AppDatabase extends _$AppDatabase {
  /// Opens the database file, or uses [executor] (e.g. in-memory for tests,
  /// or [openConnection] with its web callback).
  AppDatabase([QueryExecutor? executor]) : super(executor ?? openConnection());

  @override
  int get schemaVersion => 11;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await _createSyncTriggers();
    },
    onUpgrade: stepByStep(
      from1To2: (m, schema) async {
        await m.createTable(schema.syncOutbox);
        await _createSyncTriggers();
        // Queue everything made before sync existed, so it's uploaded (and
        // merged with the other devices) on the first connect.
        await queueAllForSync();
      },
      from2To3: (m, schema) async {
        await m.addColumn(schema.devices, schema.devices.isMain);
      },
      from3To4: (m, schema) async {
        await m.addColumn(schema.reminders, schema.reminders.label);
      },
      from4To5: (m, schema) async {
        await m.addColumn(schema.tasks, schema.tasks.skipped);
      },
      from5To6: (m, schema) async {
        await m.createTable(schema.taskLists);
        await m.createTable(schema.listItems);
        await m.createTable(schema.listParts);
        await m.createTable(schema.watchLogs);
        await m.createIndex(schema.listItemsList);
        await m.createIndex(schema.listPartsItem);
        await m.createIndex(schema.watchLogsItem);
        await _createSyncTriggers();
      },
      from6To7: (m, schema) async {
        await m.createTable(schema.semesters);
        await m.createTable(schema.subjects);
        await m.createTable(schema.classMarks);
        await m.createTable(schema.lectures);
        await m.createTable(schema.gradeItems);
        await m.createIndex(schema.subjectsSemester);
        await m.createIndex(schema.classMarksSubject);
        await m.createIndex(schema.lecturesSubject);
        await m.createIndex(schema.gradeItemsSubject);
        await _createSyncTriggers();
        // Pull everything again: a 1.9.0 (or older) app skipped the record
        // types it didn't know, and its cursor went past them, so lessons
        // made on another device before this update (and lists, for an app
        // older than 1.9.0) would never arrive. Re-applied rows are cheap:
        // same-stamp versions are dropped.
        await customStatement(
          "UPDATE settings SET value = '0' WHERE id = 'sync_seq'",
        );
      },
      from7To8: (m, schema) async {
        await m.createTable(schema.photoCache);
        await m.createTable(schema.photoOps);
      },
      from8To9: (m, schema) async {
        await m.addColumn(schema.photoOps, schema.photoOps.replaces);
      },
      from9To10: (m, schema) async {
        await m.addColumn(schema.tasks, schema.tasks.position);
        // Pull everything again: another device may have put tasks in order
        // already, and this one dropped the field it didn't know.
        await customStatement(
          "UPDATE settings SET value = '0' WHERE id = 'sync_seq'",
        );
      },
      from10To11: (m, schema) async {
        await m.addColumn(schema.reminders, schema.reminders.once);
        await m.addColumn(schema.reminders, schema.reminders.rangAt);
        await m.addColumn(schema.reminders, schema.reminders.fromMinutes);
        await m.addColumn(schema.reminders, schema.reminders.untilMinutes);
        // As above, for the reminders' new fields.
        await customStatement(
          "UPDATE settings SET value = '0' WHERE id = 'sync_seq'",
        );
      },
    ),
  );

  /// Synced tables: (SQL table, sync record type, row filter).
  static const syncedTables = <(String, String, String?)>[
    ('tasks', 'task', null),
    ('subtasks', 'subtask', null),
    ('categories', 'category', null),
    ('tags', 'tag', null),
    ('task_tags', 'taskTag', null),
    ('reminders', 'reminder', null),
    ('places', 'place', null),
    ('task_target_devices', 'taskTargetDevice', null),
    ('task_lists', 'list', null),
    ('list_items', 'listItem', null),
    ('list_parts', 'listPart', null),
    ('watch_logs', 'watchLog', null),
    ('semesters', 'semester', null),
    ('subjects', 'subject', null),
    ('class_marks', 'classMark', null),
    ('lectures', 'lecture', null),
    ('grade_items', 'gradeItem', null),
    // Device-only settings (theme, language...) stay on this device.
    ('settings', 'setting', ' WHERE synced = 1'),
  ];

  /// Triggers that queue every insert and update of a synced row in
  /// [SyncOutbox]. Devices aren't synced as records (the server owns them).
  static Iterable<String> get syncTriggers sync* {
    for (final (table, type, where) in syncedTables) {
      yield* _triggersFor(table, type, where);
    }
  }

  static Iterable<String> _triggersFor(
    String table,
    String type,
    String? where,
  ) sync* {
    final when = where == null ? '' : ' WHEN NEW.synced = 1';
    for (final event in ['INSERT', 'UPDATE']) {
      // An upsert, not INSERT OR REPLACE: inside a trigger SQLite lets the
      // outer statement's conflict clause override OR REPLACE, so a second
      // write of a row would fail.
      yield 'CREATE TRIGGER IF NOT EXISTS ${table}_outbox_${event.toLowerCase()} '
          'AFTER $event ON $table$when BEGIN '
          'INSERT INTO sync_outbox (record_type, record_id, updated_at) '
          "VALUES ('$type', NEW.id, NEW.updated_at) "
          'ON CONFLICT (record_type, record_id) '
          'DO UPDATE SET updated_at = excluded.updated_at; END';
    }
  }

  /// Drift doesn't see what triggers write: this tells it that a change in a
  /// synced table changes [SyncOutbox], so queries watching it run again.
  @override
  StreamQueryUpdateRules get streamUpdateRules => StreamQueryUpdateRules([
    for (final (table, _, _) in syncedTables)
      WritePropagation(
        on: TableUpdateQuery.onTableName(table),
        result: [TableUpdate.onTable(syncOutbox)],
      ),
  ]);

  /// Queues every synced row for upload, e.g. when signing in to a server
  /// that may not have them yet. Rows it already has come back `stale`.
  Future<void> queueAllForSync() async {
    final existing = await _tableNames();
    for (final (table, type, where) in syncedTables) {
      if (!existing.contains(table)) continue;
      await customStatement(
        'INSERT OR REPLACE INTO sync_outbox '
        '(record_type, record_id, updated_at) '
        "SELECT '$type', id, updated_at FROM $table${where ?? ''}",
      );
    }
  }

  /// Queues these records for the next push, if this device has them.
  Future<void> queueForSync(Iterable<(String type, String id)> records) async {
    for (final (type, id) in records) {
      for (final (table, synced, where) in syncedTables) {
        if (synced != type) continue;
        await customStatement(
          'INSERT OR REPLACE INTO sync_outbox '
          '(record_type, record_id, updated_at) '
          "SELECT '$type', id, updated_at FROM $table "
          '${where == null ? 'WHERE' : '$where AND'} id = ?',
          [id],
        );
      }
    }
  }

  /// Deletes every row of every table: the web app's sign-out with "Also
  /// remove my tasks from this browser". The next start begins empty, as a
  /// new device.
  Future<void> deleteAllLocalData() => transaction(() async {
    for (final table in allTables) {
      await delete(table).go();
    }
  });

  /// Whether there is anything a person made here: what signing in as
  /// someone else asks about.
  Future<bool> hasUserData() async {
    for (final table in [
      'tasks',
      'categories',
      'tags',
      'places',
      'task_lists',
      'list_items',
      'semesters',
    ]) {
      final found = await customSelect(
        'SELECT 1 FROM $table WHERE deleted = 0 LIMIT 1',
      ).get();
      if (found.isNotEmpty) return true;
    }
    return false;
  }

  /// Queues an upload of every photo this device has that an item shows,
  /// for an account that gets this device's data (signing in, merging).
  Future<void> queueCachedPhotosForUpload() => transaction(() async {
    await customStatement(
      'INSERT OR REPLACE INTO photo_ops (photo_id, op, not_before, attempts) '
      "SELECT c.id, 'upload', 0, 0 FROM photo_cache c WHERE EXISTS ("
      'SELECT 1 FROM list_items i WHERE i.deleted = 0 '
      "AND json_extract(i.data, '\$.photoId') = c.id)",
    );
    await customStatement(
      'UPDATE photo_cache SET sealed_key = NULL WHERE id IN '
      "(SELECT photo_id FROM photo_ops WHERE op = 'upload')",
    );
  });

  /// Deletes everything that belongs to the signed-in account, for signing in
  /// as someone else. This device's own settings and its id stay.
  Future<void> deleteSyncedData({required String deviceId}) =>
      transaction(() async {
        for (final table in <TableInfo<Table, Object?>>[
          tasks,
          subtasks,
          categories,
          tags,
          taskTags,
          reminders,
          places,
          taskTargetDevices,
          taskLists,
          listItems,
          listParts,
          watchLogs,
          semesters,
          subjects,
          classMarks,
          lectures,
          gradeItems,
          photoCache,
          photoOps,
          syncOutbox,
        ]) {
          await delete(table).go();
        }
        await (delete(settings)..where((s) => s.synced)).go();
        await (delete(devices)..where((d) => d.id.equals(deviceId).not())).go();
      });

  /// Creates the triggers for the synced tables that exist: an early
  /// migration step runs before later tables are made.
  Future<void> _createSyncTriggers() async {
    final existing = await _tableNames();
    for (final (table, type, where) in syncedTables) {
      if (!existing.contains(table)) continue;
      for (final statement in _triggersFor(table, type, where)) {
        await customStatement(statement);
      }
    }
  }

  Future<Set<String>> _tableNames() async => {
    for (final row in await customSelect(
      "SELECT name FROM sqlite_master WHERE type = 'table'",
    ).get())
      row.read<String>('name'),
  };

  /// This device's database: a file in the app-support folder, or in the
  /// browser the best storage it offers (drift's WebAssembly build of
  /// SQLite, `web/sqlite3.wasm` and `web/drift_worker.js`). The browser's
  /// choice is logged and passed to [onWebStorage] when the database is
  /// first used, before any query runs.
  static QueryExecutor openConnection({
    void Function(WasmStorageImplementation storage)? onWebStorage,
  }) => driftDatabase(
    name: 'taskwise',
    native: const DriftNativeOptions(
      // App-support dir (e.g. ~/.local/share/<app id> on Linux) rather than
      // the default Documents folder.
      databaseDirectory: getApplicationSupportDirectory,
      // The iPhone's background sync runs in a second Flutter engine of the
      // same process: it then shares the app's database isolate instead of
      // opening the file a second time.
      shareAcrossIsolates: true,
    ),
    web: DriftWebOptions(
      sqlite3Wasm: Uri.parse('sqlite3.wasm'),
      driftWorker: Uri.parse('drift_worker.js'),
      onResult: (result) {
        final missing = result.missingFeatures.map((f) => f.name).join(', ');
        appLog.info(
          'database',
          'Browser storage: ${result.chosenImplementation.name}'
              '${missing.isEmpty ? '' : ' (missing: $missing)'}',
        );
        onWebStorage?.call(result.chosenImplementation);
      },
    ),
  );
}
