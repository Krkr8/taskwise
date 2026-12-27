import 'package:drift/drift.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import 'converters.dart';

// Every table carries the sync columns from SPEC.md section 4. There are no
// foreign-key constraints on purpose: sync can deliver records in any order,
// and tombstones (deleted = true) stand in for cascading deletes.

/// Columns shared by every synced table.
mixin SyncColumns on Table {
  TextColumn get id => text()();
  IntColumn get updatedAt => integer().map(const UtcMillisConverter())();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();
  TextColumn get updatedByDevice => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('TaskRow')
@TableIndex(name: 'tasks_deleted_done', columns: {#deleted, #done})
class Tasks extends Table with SyncColumns {
  TextColumn get title => text()();
  TextColumn get notes => text().withDefault(const Constant(''))();
  TextColumn get dueDate => text().map(const LocalDateConverter()).nullable()();
  IntColumn get dueTimeMinutes => integer().nullable()();
  TextColumn get priority =>
      textEnum<Priority>().withDefault(Constant(Priority.none.name))();
  TextColumn get categoryId => text().nullable()();
  BoolColumn get done => boolean().withDefault(const Constant(false))();

  /// Set together with [done] when the task was skipped (schema v5).
  BoolColumn get skipped => boolean().withDefault(const Constant(false))();
  IntColumn get completedAt =>
      integer().map(const UtcMillisConverter()).nullable()();
  TextColumn get recurrenceRule => text().nullable()();
  BoolColumn get notifyAllDevices =>
      boolean().withDefault(const Constant(true))();

  /// Its place in "My order" (schema v10).
  RealColumn get position => real().nullable()();
  IntColumn get createdAt => integer().map(const UtcMillisConverter())();
}

@DataClassName('SubtaskRow')
@TableIndex(name: 'subtasks_task', columns: {#taskId})
class Subtasks extends Table with SyncColumns {
  TextColumn get taskId => text()();
  TextColumn get title => text()();
  BoolColumn get done => boolean().withDefault(const Constant(false))();
  IntColumn get sortOrder => integer()();
}

@DataClassName('CategoryRow')
class Categories extends Table with SyncColumns {
  TextColumn get name => text()();
  IntColumn get colorValue => integer()();
}

@DataClassName('TagRow')
class Tags extends Table with SyncColumns {
  TextColumn get name => text()();
}

@DataClassName('TaskTagRow')
@TableIndex(name: 'task_tags_task', columns: {#taskId})
@TableIndex(name: 'task_tags_tag', columns: {#tagId})
class TaskTags extends Table with SyncColumns {
  TextColumn get taskId => text()();
  TextColumn get tagId => text()();
}

/// Time reminders (M4) and location reminders (M7).
@DataClassName('ReminderRow')
@TableIndex(name: 'reminders_task', columns: {#taskId})
class Reminders extends Table with SyncColumns {
  TextColumn get taskId => text()();
  TextColumn get kind => textEnum<ReminderKind>()();
  IntColumn get absoluteAt =>
      integer().map(const UtcMillisConverter()).nullable()();
  IntColumn get minutesBeforeDue => integer().nullable()();
  TextColumn get placeId => text().nullable()();
  RealColumn get latitude => real().nullable()();
  RealColumn get longitude => real().nullable()();
  IntColumn get radiusMeters => integer().nullable()();
  TextColumn get trigger => textEnum<LocationTrigger>().nullable()();

  /// Name of a spot that isn't a saved place (schema v4).
  TextColumn get label => text().nullable()();

  /// Location reminders that ring once, or only at certain hours (schema v11;
  /// see `Reminder` in shared).
  BoolColumn get once => boolean().withDefault(const Constant(false))();
  IntColumn get rangAt =>
      integer().map(const UtcMillisConverter()).nullable()();
  IntColumn get fromMinutes => integer().nullable()();
  IntColumn get untilMinutes => integer().nullable()();
}

/// Saved places for location reminders (M7).
@DataClassName('PlaceRow')
class Places extends Table with SyncColumns {
  TextColumn get name => text()();
  RealColumn get latitude => real()();
  RealColumn get longitude => real()();
  TextColumn get address => text().nullable()();
  IntColumn get radiusMeters =>
      integer().withDefault(const Constant(Place.defaultRadiusMeters))();
}

@DataClassName('DeviceRow')
class Devices extends Table with SyncColumns {
  TextColumn get name => text()();
  TextColumn get type => textEnum<DeviceType>()();
  IntColumn get lastSeenAt =>
      integer().map(const UtcMillisConverter()).nullable()();

  /// The main device manages the others (schema v3; set by the server).
  BoolColumn get isMain => boolean().withDefault(const Constant(false))();
}

/// Explicit notify-on-device targets, used when a task's notifyAllDevices
/// flag is false (from M6).
@DataClassName('TaskTargetDeviceRow')
@TableIndex(name: 'task_target_devices_task', columns: {#taskId})
class TaskTargetDevices extends Table with SyncColumns {
  TextColumn get taskId => text()();
  TextColumn get deviceId => text()();
}

/// Key/value settings. The `id` column is the setting key. Rows with
/// [synced] = false stay on this device (theme, language...); synced rows
/// are shared across devices (week start...).
@DataClassName('SettingRow')
class Settings extends Table with SyncColumns {
  TextColumn get value => text()();
  BoolColumn get synced => boolean().withDefault(const Constant(false))();
}

/// Local changes waiting to be pushed to the sync server (from schema v2).
///
/// Filled by SQLite triggers on every synced table (see
/// `AppDatabase.syncTriggers`), so no write can forget to queue itself. The
/// sync engine removes an entry once the server has the row's version.
@DataClassName('OutboxRow')
class SyncOutbox extends Table {
  /// Sync API record type, e.g. `task` (docs/sync-api.md).
  TextColumn get recordType => text()();
  TextColumn get recordId => text()();

  /// The row's `updatedAt` when it was queued (UTC ms).
  IntColumn get updatedAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {recordType, recordId};
}

// Lists (1.9.0). Each row keeps the whole record as JSON in `data`, plus the
// columns queries need: new fields need no migration, and fields written by
// a newer app version survive an edit made here.

@DataClassName('TaskListRow')
class TaskLists extends Table with SyncColumns {
  TextColumn get data => text()();
}

@DataClassName('ListItemRow')
@TableIndex(name: 'list_items_list', columns: {#listId})
class ListItems extends Table with SyncColumns {
  TextColumn get listId => text()();
  TextColumn get data => text()();
}

@DataClassName('ListPartRow')
@TableIndex(name: 'list_parts_item', columns: {#itemId})
class ListParts extends Table with SyncColumns {
  TextColumn get itemId => text()();
  TextColumn get data => text()();
}

@DataClassName('WatchLogRow')
@TableIndex(name: 'watch_logs_item', columns: {#itemId})
class WatchLogs extends Table with SyncColumns {
  TextColumn get itemId => text()();
  TextColumn get data => text()();
}

// Lessons (1.10.0) keep their record as JSON too, with the parent's id in a
// column for lookups.

@DataClassName('SemesterRow')
class Semesters extends Table with SyncColumns {
  TextColumn get data => text()();
}

@DataClassName('SubjectRow')
@TableIndex(name: 'subjects_semester', columns: {#semesterId})
class Subjects extends Table with SyncColumns {
  TextColumn get semesterId => text()();
  TextColumn get data => text()();
}

@DataClassName('ClassMarkRow')
@TableIndex(name: 'class_marks_subject', columns: {#subjectId})
class ClassMarks extends Table with SyncColumns {
  TextColumn get subjectId => text()();
  TextColumn get data => text()();
}

@DataClassName('LectureRow')
@TableIndex(name: 'lectures_subject', columns: {#subjectId})
class Lectures extends Table with SyncColumns {
  TextColumn get subjectId => text()();
  TextColumn get data => text()();
}

@DataClassName('GradeItemRow')
@TableIndex(name: 'grade_items_subject', columns: {#subjectId})
class GradeItems extends Table with SyncColumns {
  TextColumn get subjectId => text()();
  TextColumn get data => text()();
}

// Photos (2.0.0): local to each device, never synced. The item record only
// names its photo (`photoId`); the bytes live in S3 storage on the server.

/// The photos this device has, plain (opened). [sealedKey] says how the
/// server's copy is sealed: the key id, '' when plain, null when unknown.
@DataClassName('PhotoCacheRow')
class PhotoCache extends Table {
  TextColumn get id => text()();
  BlobColumn get bytes => blob()();
  TextColumn get sealedKey => text().nullable()();

  /// When this device last showed or stored it (UTC ms).
  IntColumn get usedAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// What this device still has to do on the server for a photo: `upload` it
/// (from [PhotoCache]) or `delete` it, not before [notBefore] (UTC ms; a
/// deleted item's photo waits so that Undo can cancel it).
@DataClassName('PhotoOpRow')
class PhotoOps extends Table {
  TextColumn get photoId => text()();
  TextColumn get op => text()();
  IntColumn get notBefore => integer()();
  IntColumn get attempts => integer().withDefault(const Constant(0))();

  /// The photo this one replaces on its item (schema 9): deleted once this
  /// one is uploaded, put back if the server refuses this one.
  TextColumn get replaces => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {photoId};
}
