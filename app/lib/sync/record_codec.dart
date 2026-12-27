import 'package:drift/drift.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../data/db/app_database.dart';
import '../data/db/tables.dart';
import '../data/repositories/category_repository.dart';
import '../data/repositories/lesson_repository.dart';
import '../data/repositories/list_repository.dart';
import '../data/repositories/place_repository.dart';
import '../data/repositories/reminder_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../data/repositories/task_repository.dart';

/// A record as the sync API sends it: `{type, record}` (docs/sync-api.md).
typedef SyncChange = ({String type, Map<String, Object?> record});

/// Who wrote a stored row last, for last-write-wins.
typedef SyncStamp = ({DateTime updatedAt, String? updatedByDevice});

/// True when a change stamped [incoming] beats the stored [current] one:
/// a later `updatedAt` wins, and a tie goes to the greater device id (the
/// same rule as the server, so every device ends up with the same winner).
bool winsOver(SyncStamp incoming, SyncStamp? current) {
  if (current == null) return true;
  final byTime = incoming.updatedAt.compareTo(current.updatedAt);
  if (byTime != 0) return byTime > 0;
  return (incoming.updatedByDevice ?? '').compareTo(
        current.updatedByDevice ?? '',
      ) >
      0;
}

/// Converts local rows to sync records and back, per record type. The JSON
/// shapes are the shared models' `toJson` (checked against the fixtures in
/// shared/test/fixtures/sync).
class RecordCodec {
  RecordCodec(this.db);

  final AppDatabase db;

  late final Map<String, _Adapter<SyncColumns, DataClass>> _adapters = {
    'task': _Adapter<$TasksTable, TaskRow>(
      db.tasks,
      (row) => TaskRepository.toTask(row).toJson(),
      (json) => TaskRepository.toCompanion(Task.fromJson(json)),
    ),
    'subtask': _Adapter<$SubtasksTable, SubtaskRow>(
      db.subtasks,
      (row) => TaskRepository.toSubtask(row).toJson(),
      (json) => TaskRepository.toSubtaskCompanion(Subtask.fromJson(json)),
    ),
    'category': _Adapter<$CategoriesTable, CategoryRow>(
      db.categories,
      (row) => CategoryRepository.toCategory(row).toJson(),
      (json) {
        final c = Category.fromJson(json);
        return CategoriesCompanion.insert(
          id: c.id,
          name: c.name,
          colorValue: c.colorValue,
          updatedAt: c.updatedAt,
          deleted: Value(c.deleted),
          updatedByDevice: Value(c.updatedByDevice),
        );
      },
    ),
    'tag': _Adapter<$TagsTable, TagRow>(
      db.tags,
      (row) => TaskRepository.toTag(row).toJson(),
      (json) {
        final t = Tag.fromJson(json);
        return TagsCompanion.insert(
          id: t.id,
          name: t.name,
          updatedAt: t.updatedAt,
          deleted: Value(t.deleted),
          updatedByDevice: Value(t.updatedByDevice),
        );
      },
    ),
    'taskTag': _Adapter<$TaskTagsTable, TaskTagRow>(
      db.taskTags,
      (row) => TaskTag(
        id: row.id,
        taskId: row.taskId,
        tagId: row.tagId,
        updatedAt: row.updatedAt,
        deleted: row.deleted,
        updatedByDevice: row.updatedByDevice,
      ).toJson(),
      (json) {
        final l = TaskTag.fromJson(json);
        return TaskTagsCompanion.insert(
          id: l.id,
          taskId: l.taskId,
          tagId: l.tagId,
          updatedAt: l.updatedAt,
          deleted: Value(l.deleted),
          updatedByDevice: Value(l.updatedByDevice),
        );
      },
    ),
    'reminder': _Adapter<$RemindersTable, ReminderRow>(
      db.reminders,
      (row) => ReminderRepository.toReminder(row).toJson(),
      (json) => ReminderRepository.toCompanion(Reminder.fromJson(json)),
    ),
    'place': _Adapter<$PlacesTable, PlaceRow>(
      db.places,
      (row) => PlaceRepository.toPlace(row).toJson(),
      (json) => PlaceRepository.toCompanion(Place.fromJson(json)),
    ),
    'taskTargetDevice': _Adapter<$TaskTargetDevicesTable, TaskTargetDeviceRow>(
      db.taskTargetDevices,
      (row) => TaskTargetDevice(
        id: row.id,
        taskId: row.taskId,
        deviceId: row.deviceId,
        updatedAt: row.updatedAt,
        deleted: row.deleted,
        updatedByDevice: row.updatedByDevice,
      ).toJson(),
      (json) {
        final t = TaskTargetDevice.fromJson(json);
        return TaskTargetDevicesCompanion.insert(
          id: t.id,
          taskId: t.taskId,
          deviceId: t.deviceId,
          updatedAt: t.updatedAt,
          deleted: Value(t.deleted),
          updatedByDevice: Value(t.updatedByDevice),
        );
      },
    ),
    // Lists (1.9.0) keep their record as JSON.
    'list': _Adapter<$TaskListsTable, TaskListRow>(
      db.taskLists,
      ListRepository.listJson,
      ListRepository.listCompanion,
    ),
    'listItem': _Adapter<$ListItemsTable, ListItemRow>(
      db.listItems,
      ListRepository.itemJson,
      ListRepository.itemCompanion,
    ),
    'listPart': _Adapter<$ListPartsTable, ListPartRow>(
      db.listParts,
      ListRepository.partJson,
      ListRepository.partCompanion,
    ),
    'watchLog': _Adapter<$WatchLogsTable, WatchLogRow>(
      db.watchLogs,
      ListRepository.logJson,
      ListRepository.logCompanion,
    ),
    // Lessons (1.10.0) too.
    'semester': _Adapter<$SemestersTable, SemesterRow>(
      db.semesters,
      LessonRepository.semesterJson,
      LessonRepository.semesterCompanion,
    ),
    'subject': _Adapter<$SubjectsTable, SubjectRow>(
      db.subjects,
      LessonRepository.subjectJson,
      LessonRepository.subjectCompanion,
    ),
    'classMark': _Adapter<$ClassMarksTable, ClassMarkRow>(
      db.classMarks,
      LessonRepository.markJson,
      LessonRepository.markCompanion,
    ),
    'lecture': _Adapter<$LecturesTable, LectureRow>(
      db.lectures,
      LessonRepository.lectureJson,
      LessonRepository.lectureCompanion,
    ),
    'gradeItem': _Adapter<$GradeItemsTable, GradeItemRow>(
      db.gradeItems,
      LessonRepository.gradeItemJson,
      LessonRepository.gradeItemCompanion,
    ),
    // Settings have no shared model: `{id: key, value, updatedAt, ...}`.
    // Only synced keys are ever pushed, so pulled ones are synced too.
    'setting': _Adapter<$SettingsTable, SettingRow>(
      db.settings,
      (row) => {
        'id': row.id,
        'value': row.value,
        'updatedAt': JsonFields.dateTime(row.updatedAt),
        'deleted': row.deleted,
        'updatedByDevice': row.updatedByDevice,
      },
      (json) => SettingsCompanion.insert(
        id: json['id']! as String,
        value: json['value']! as String,
        synced: const Value(true),
        updatedAt: JsonFields.parseRequiredDateTime(json['updatedAt']),
        deleted: Value(json['deleted'] as bool? ?? false),
        updatedByDevice: Value(json['updatedByDevice'] as String?),
      ),
    ),
  };

  /// Record types this app knows; others are ignored on pull.
  Iterable<String> get types => _adapters.keys;

  bool knows(String type) => _adapters.containsKey(type);

  /// Whether a record from a backup or the server may be stored: a type
  /// this app knows, and for settings only a key that syncs
  /// ([SettingKeys.synced]). Device-only settings such as the server
  /// address must never come from outside, or a crafted file could send
  /// this device's sign-in to another server.
  bool accepts(String type, Map<String, Object?> record) =>
      knows(type) &&
      (type != 'setting' || SettingKeys.synced.contains(record['id']));

  /// The stored row as a sync record, or null if it doesn't exist.
  Future<Map<String, Object?>?> read(String type, String id) async {
    // A device-only setting is never pushed or exported, even if an older
    // version stored it as synced.
    if (type == 'setting' && !SettingKeys.synced.contains(id)) return null;
    final adapter = _adapter(type);
    final row = await (db.select(
      adapter.table,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : adapter.toJson(row);
  }

  /// Who last wrote the stored row, or null if it doesn't exist.
  Future<SyncStamp?> stamp(String type, String id) async {
    final row = await db
        .customSelect(
          'SELECT updated_at, updated_by_device FROM '
          '${_adapter(type).table.actualTableName} WHERE id = ?',
          variables: [Variable.withString(id)],
        )
        .getSingleOrNull();
    if (row == null) return null;
    return (
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        row.read<int>('updated_at'),
        isUtc: true,
      ),
      updatedByDevice: row.readNullable<String>('updated_by_device'),
    );
  }

  /// Whether [record], the same version as the stored row, has a value the
  /// row lacks (empty, or false where the record says true): a field this app
  /// didn't know when it stored it.
  Future<bool> addsTo(String type, Map<String, Object?> record) async {
    final stored = await read(type, record['id']! as String);
    return stored != null &&
        stored.entries.any(
          (e) =>
              (e.value == null && record[e.key] != null) ||
              (e.value == false && record[e.key] == true),
        );
  }

  /// Stores a record, replacing the row with the same id.
  Future<void> write(String type, Map<String, Object?> record) {
    if (!accepts(type, record)) {
      throw ArgumentError.value(record['id'], 'id', 'not a synced $type');
    }
    final adapter = _adapter(type);
    return db
        .into(adapter.table)
        .insertOnConflictUpdate(adapter.fromJson(record));
  }

  /// Stores [record] as an edit made on this device at [at], or just after
  /// the stored version when that is from later (another device's clock may be
  /// ahead). A record that was deleted comes back, on the other devices too.
  Future<void> writeEdit(
    String type,
    Map<String, Object?> record, {
    required DateTime at,
    required String deviceId,
  }) async {
    final stored = (await stamp(type, record['id']! as String))?.updatedAt;
    await write(type, {
      'deleted': false,
      ...record,
      'updatedAt': JsonFields.dateTime(
        stored == null || at.isAfter(stored)
            ? at
            : stored.add(const Duration(milliseconds: 1)),
      ),
      'updatedByDevice': deviceId,
    });
  }

  /// Ids of all stored rows of [type] (for a full resync).
  Future<Set<String>> ids(String type) async {
    final adapter = _adapter(type);
    final filter = type == 'setting' ? ' WHERE synced = 1' : '';
    final rows = await db
        .customSelect('SELECT id FROM ${adapter.table.actualTableName}$filter')
        .get();
    return {for (final row in rows) row.read<String>('id')};
  }

  /// Removes a row for good (a full resync found it gone from the server).
  Future<void> delete(String type, String id) => db.customStatement(
    'DELETE FROM ${_adapter(type).table.actualTableName} WHERE id = ?',
    [id],
  );

  _Adapter<SyncColumns, DataClass> _adapter(String type) =>
      _adapters[type] ?? (throw ArgumentError.value(type, 'type'));
}

final class _Adapter<T extends SyncColumns, R extends DataClass> {
  _Adapter(this.table, this._toJson, this._fromJson);

  final TableInfo<T, R> table;
  final Map<String, Object?> Function(R row) _toJson;
  final Insertable<R> Function(Map<String, Object?> json) _fromJson;

  Map<String, Object?> toJson(DataClass row) => _toJson(row as R);

  Insertable<R> fromJson(Map<String, Object?> json) => _fromJson(json);
}
