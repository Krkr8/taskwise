import 'dart:convert';
import 'dart:ui' show FlutterView;

import 'package:drift/drift.dart';
import 'package:flutter/widgets.dart' show FlutterError, WidgetsBinding;
import 'package:taskwise_shared/taskwise_shared.dart';

import '../app_settings.dart';
import '../db/app_database.dart';
import 'repository_base.dart';

/// Setting keys. The `synced` flag decides whether a key is shared across
/// devices (see [AppSettings]).
abstract final class SettingKeys {
  static const theme = 'theme';
  static const design = 'design';
  static const language = 'language';
  static const timeFormat = 'time_format';
  static const weekStart = 'week_start';
  static const defaultReminder = 'default_reminder';
  static const defaultLocationRadius = 'default_location_radius';
  static const snoozeMinutes = 'snooze_minutes';
  static const allDayReminderMinutes = 'all_day_reminder_minutes';
  static const keepRunningInBackground = 'keep_running_in_background';
  static const startOnLogin = 'start_on_login';
  static const taskTapAction = 'task_tap';
  static const openNewTaskDetails = 'open_new_task_details';
  static const showListsTab = 'show_lists_tab';

  /// What new semesters and subjects start with (synced, JSON).
  static const lessonDefaults = 'lesson_defaults';
  static const showLessonsInTasks = 'show_lessons_in_tasks';
  static const calendarFilter = 'calendar_filter';
  static const taskSort = 'task_sort';
  static const collapsedGroups = 'collapsed_groups';

  /// Active snoozes (JSON list of [Snooze]); device-only.
  static const snoozes = 'snoozes';

  /// When this device last checked for due reminders (ISO UTC). Desktop
  /// uses it to show reminders missed while the app wasn't running.
  static const remindersCheckedAt = 'reminders_checked_at';

  /// Hash of the last push plan uploaded per web device (JSON map);
  /// device-only.
  static const pushPlanHashes = 'push_plan_hashes';

  /// Whether notifications were turned on in this browser (`true`/`false`;
  /// absent before 1.4.0's renewal); device-only.
  static const webPushWanted = 'web_push_wanted';

  /// The iPhone's location reminder guide was offered once; device-only.
  static const shortcutGuideOffered = 'shortcut_guide_offered';
  static const thisDeviceId = 'this_device_id';

  // Sync (all device-only).
  static const serverUrl = 'sync_server_url';
  static const syncUsername = 'sync_username';

  /// Change sequence number of the last pulled change (docs/sync-api.md).
  static const syncSeq = 'sync_seq';
  static const lastSyncedAt = 'sync_last_synced_at';
  static const syncBannerDismissed = 'sync_banner_dismissed';

  /// Whose tasks this device holds (see [SettingsRepository.getSyncDataOwner]).
  static const syncDataOwner = 'sync_data_owner';

  /// See [SettingsRepository.getEncryptionKeyId].
  static const encryptionKeyId = 'sync_encryption_key_id';

  /// See [SettingsRepository.getEncryptionSealed].
  static const encryptionSealed = 'sync_encryption_sealed';

  /// See [SettingsRepository.getEncryptionResets].
  static const encryptionResets = 'sync_encryption_resets';
  static const serverTypes = 'sync_server_types';

  // Updates (device only, M12).
  static const updateAutoCheck = 'update_auto_check';
  static const updateCheckedAt = 'update_checked_at';

  /// The only keys shared across devices. Everything else (the server
  /// address, this device's id, the sync position, ...) belongs to this
  /// device alone, so a backup or a pulled record can never change it.
  static const synced = {
    weekStart,
    lessonDefaults,
    defaultReminder,
    defaultLocationRadius,
  };
}

/// The device-only sync bookkeeping kept in settings.
typedef SyncSettings = ({
  String? serverUrl,
  String? username,
  int seq,
  DateTime? lastSyncedAt,
  bool bannerDismissed,
});

/// Reads and writes key/value settings.
class SettingsRepository extends RepositoryBase {
  SettingsRepository(super.db, {required super.deviceId, super.clock});

  Stream<AppSettings> watchSettings() =>
      _liveRows().watch().map(_parse).distinct();

  Future<AppSettings> loadSettings() async => _parse(await _liveRows().get());

  Future<void> setTheme(ThemePreference value) =>
      _put(SettingKeys.theme, value.name, synced: false);

  Future<void> setDesign(AppDesign value) =>
      _put(SettingKeys.design, value.name, synced: false);

  Future<void> setLanguage(AppLanguage value) =>
      _put(SettingKeys.language, value.name, synced: false);

  Future<void> setTimeFormat(TimeFormat value) =>
      _put(SettingKeys.timeFormat, value.name, synced: false);

  Future<void> setWeekStart(WeekStart value) =>
      _put(SettingKeys.weekStart, value.name, synced: true);

  Future<void> setTaskTapAction(TaskTapAction value) =>
      _put(SettingKeys.taskTapAction, value.name, synced: false);

  Future<void> setOpenNewTaskDetails(bool value) =>
      _put(SettingKeys.openNewTaskDetails, '$value', synced: false);

  Future<void> setShowListsTab(bool value) =>
      _put(SettingKeys.showListsTab, '$value', synced: false);

  Future<void> setLessonDefaults(LessonDefaults value) =>
      _put(SettingKeys.lessonDefaults, value.encode(), synced: true);

  Future<void> setShowLessonsInTasks(bool value) =>
      _put(SettingKeys.showLessonsInTasks, '$value', synced: false);

  Future<void> setCalendarFilter(String value) =>
      _put(SettingKeys.calendarFilter, value, synced: false);

  Future<void> setTaskSort(TaskSort value) =>
      _put(SettingKeys.taskSort, value.name, synced: false);

  Future<void> setCollapsedGroups(Set<TaskGroup> groups) => _put(
    SettingKeys.collapsedGroups,
    groups.map((group) => group.name).join(','),
    synced: false,
  );

  Future<void> setDefaultReminder(DefaultReminder value) =>
      _put(SettingKeys.defaultReminder, value.name, synced: true);

  Future<void> setDefaultLocationRadius(int meters) => _put(
    SettingKeys.defaultLocationRadius,
    '${meters.clamp(minLocationRadius, maxLocationRadius)}',
    synced: true,
  );

  /// Stores 1 to 3 snooze lengths (sorted, duplicates dropped).
  Future<void> setSnoozeMinutes(List<int> minutes) {
    final values = (minutes.toSet().toList()..sort()).take(3).toList();
    if (values.isEmpty) throw ArgumentError('At least one snooze length');
    return _put(SettingKeys.snoozeMinutes, values.join(','), synced: false);
  }

  Future<void> setAllDayReminderMinutes(int minutes) => _put(
    SettingKeys.allDayReminderMinutes,
    '${minutes.clamp(0, 24 * 60 - 1)}',
    synced: false,
  );

  Future<void> setKeepRunningInBackground(bool value) =>
      _put(SettingKeys.keepRunningInBackground, '$value', synced: false);

  Future<void> setStartOnLogin(bool value) =>
      _put(SettingKeys.startOnLogin, '$value', synced: false);

  // --------------------------------------------- reminder bookkeeping

  /// Active snoozes on this device.
  Stream<List<Snooze>> watchSnoozes() =>
      (db.select(db.settings)..where((s) => s.id.equals(SettingKeys.snoozes)))
          .watchSingleOrNull()
          .map((row) => Snooze.decodeList(row?.value));

  Future<List<Snooze>> getSnoozes() async => Snooze.decodeList(
    (await (db.select(
          db.settings,
        )..where((s) => s.id.equals(SettingKeys.snoozes))).getSingleOrNull())
        ?.value,
  );

  /// Adds a snooze, dropping ones that are already over.
  Future<void> addSnooze(Snooze snooze) async {
    final at = now();
    final kept = [
      for (final s in await getSnoozes())
        if (s.until.isAfter(at)) s,
      snooze,
    ];
    await _put(SettingKeys.snoozes, Snooze.encodeList(kept), synced: false);
  }

  Future<DateTime?> getRemindersCheckedAt() async {
    final row =
        await (db.select(db.settings)
              ..where((s) => s.id.equals(SettingKeys.remindersCheckedAt)))
            .getSingleOrNull();
    return row == null ? null : DateTime.tryParse(row.value);
  }

  Future<void> setRemindersCheckedAt(DateTime at) => _put(
    SettingKeys.remindersCheckedAt,
    at.toUtc().toIso8601String(),
    synced: false,
  );

  Future<Map<String, String>> getPushPlanHashes() async {
    final row = await (db.select(
      db.settings,
    )..where((s) => s.id.equals(SettingKeys.pushPlanHashes))).getSingleOrNull();
    if (row == null) return {};
    try {
      return (jsonDecode(row.value) as Map).cast<String, String>();
    } on Object {
      return {};
    }
  }

  Future<void> setPushPlanHashes(Map<String, String> hashes) =>
      _put(SettingKeys.pushPlanHashes, jsonEncode(hashes), synced: false);

  /// Whether the user turned notifications on in this browser (and not off
  /// since); null when never set.
  Future<bool?> getWebPushWanted() async {
    final row = await (db.select(
      db.settings,
    )..where((s) => s.id.equals(SettingKeys.webPushWanted))).getSingleOrNull();
    return switch (row?.value) {
      'true' => true,
      'false' => false,
      _ => null,
    };
  }

  Future<void> setWebPushWanted(bool wanted) =>
      _put(SettingKeys.webPushWanted, '$wanted', synced: false);

  /// Whether the guide to location reminders on the iPhone was offered.
  Future<bool> getShortcutGuideOffered() async =>
      await (db.select(db.settings)
            ..where((s) => s.id.equals(SettingKeys.shortcutGuideOffered)))
          .getSingleOrNull() !=
      null;

  Future<void> setShortcutGuideOffered() =>
      _put(SettingKeys.shortcutGuideOffered, 'true', synced: false);

  // --------------------------------------------------------------- updates

  /// Whether Taskwise checks for updates by itself (default on), and when it
  /// last checked.
  Future<({bool autoCheck, DateTime? checkedAt})> getUpdateSettings() async {
    final rows =
        await (db.select(db.settings)..where(
              (s) => s.id.isIn([
                SettingKeys.updateAutoCheck,
                SettingKeys.updateCheckedAt,
              ]),
            ))
            .get();
    final values = {for (final row in rows) row.id: row.value};
    return (
      autoCheck: values[SettingKeys.updateAutoCheck] != 'false',
      checkedAt: DateTime.tryParse(values[SettingKeys.updateCheckedAt] ?? ''),
    );
  }

  Future<void> setUpdateAutoCheck(bool value) =>
      _put(SettingKeys.updateAutoCheck, '$value', synced: false);

  Future<void> setUpdateCheckedAt(DateTime at) => _put(
    SettingKeys.updateCheckedAt,
    at.toUtc().toIso8601String(),
    synced: false,
  );

  // ------------------------------------------------------------------ sync

  Future<SyncSettings> getSyncSettings() async {
    final rows =
        await (db.select(db.settings)..where(
              (s) => s.id.isIn([
                SettingKeys.serverUrl,
                SettingKeys.syncUsername,
                SettingKeys.syncSeq,
                SettingKeys.lastSyncedAt,
                SettingKeys.syncBannerDismissed,
              ]),
            ))
            .get();
    final values = {for (final row in rows) row.id: row.value};
    return (
      serverUrl: values[SettingKeys.serverUrl],
      username: values[SettingKeys.syncUsername],
      seq: int.tryParse(values[SettingKeys.syncSeq] ?? '') ?? 0,
      lastSyncedAt: DateTime.tryParse(values[SettingKeys.lastSyncedAt] ?? ''),
      bannerDismissed: values[SettingKeys.syncBannerDismissed] == 'true',
    );
  }

  /// Remembers the server this device signs in to, starting from the first
  /// change; or forgets it (signed out) when [serverUrl] is null.
  Future<void> setSyncAccount({String? serverUrl, String? username}) =>
      db.transaction(() async {
        if (serverUrl == null) {
          await (db.delete(db.settings)..where(
                (s) => s.id.isIn([
                  SettingKeys.serverUrl,
                  SettingKeys.syncUsername,
                  SettingKeys.lastSyncedAt,
                ]),
              ))
              .go();
        } else {
          await _put(SettingKeys.serverUrl, serverUrl, synced: false);
          await _put(SettingKeys.syncUsername, username ?? '', synced: false);
        }
        await setSyncSeq(0);
      });

  Future<void> setSyncSeq(int seq) =>
      _put(SettingKeys.syncSeq, '$seq', synced: false);

  Future<void> setLastSyncedAt(DateTime at) => _put(
    SettingKeys.lastSyncedAt,
    at.toUtc().toIso8601String(),
    synced: false,
  );

  /// The account this device last signed in to, also after signing out: the
  /// tasks here are its. Null if it never signed in.
  Future<String?> getSyncDataOwner() async =>
      (await (db.select(db.settings)
                ..where((s) => s.id.equals(SettingKeys.syncDataOwner)))
              .getSingleOrNull())
          ?.value;

  Future<void> setSyncDataOwner(String owner) =>
      _put(SettingKeys.syncDataOwner, owner, synced: false);

  /// Names the key the account on this device is encrypted with; null: it
  /// isn't. The key itself is in the keychain (TokenStore). It outlives
  /// signing out, so that only the person here can decide to sync without
  /// encryption again, never the server.
  Future<String?> getEncryptionKeyId() async =>
      (await (db.select(db.settings)
                ..where((s) => s.id.equals(SettingKeys.encryptionKeyId)))
              .getSingleOrNull())
          ?.value;

  Future<void> setEncryptionKeyId(String? keyId) => keyId == null
      ? (db.delete(
          db.settings,
        )..where((s) => s.id.equals(SettingKeys.encryptionKeyId))).go()
      : _put(SettingKeys.encryptionKeyId, keyId, synced: false);

  /// The key id of an account this device has seen completely sealed. From
  /// then on, a readable record from the server is made up, unless it
  /// carries its sealed copy (docs/encryption.md).
  Future<String?> getEncryptionSealed() =>
      _deviceValue(SettingKeys.encryptionSealed);

  Future<void> setEncryptionSealed(String? keyId) =>
      _setDeviceValue(SettingKeys.encryptionSealed, keyId);

  /// How often the person had started over (Settings → Sync → Encryption)
  /// when this device last looked; null: unknown. More now means this device
  /// missed it, and the server may have lost what it holds.
  Future<int?> getEncryptionResets() async =>
      int.tryParse(await _deviceValue(SettingKeys.encryptionResets) ?? '');

  Future<void> setEncryptionResets(int? resets) =>
      _setDeviceValue(SettingKeys.encryptionResets, resets?.toString());

  /// The record types the server said it takes (servers since 1.9.0);
  /// null: not known, so only the types every server takes are sent.
  Future<Set<String>?> getServerTypes() async {
    final value = await _deviceValue(SettingKeys.serverTypes);
    return value == null
        ? null
        : {...(jsonDecode(value) as List<Object?>).cast<String>()};
  }

  Future<void> setServerTypes(Iterable<String>? types) => _setDeviceValue(
    SettingKeys.serverTypes,
    types == null ? null : jsonEncode(types.toList()),
  );

  Future<String?> _deviceValue(String key) async => (await (db.select(
    db.settings,
  )..where((s) => s.id.equals(key))).getSingleOrNull())?.value;

  Future<void> _setDeviceValue(String key, String? value) => value == null
      ? (db.delete(db.settings)..where((s) => s.id.equals(key))).go()
      : _put(key, value, synced: false);

  /// What [getSyncDataOwner] holds for an account.
  static String syncDataOwnerOf(String serverUrl, String username) =>
      '$serverUrl|${username.trim().toLowerCase()}';

  Future<void> setSyncBannerDismissed() =>
      _put(SettingKeys.syncBannerDismissed, 'true', synced: false);

  SimpleSelectStatement<$SettingsTable, SettingRow> _liveRows() =>
      db.select(db.settings)..where((s) => s.deleted.not());

  Future<void> _put(String key, String value, {required bool synced}) {
    assert(
      synced == SettingKeys.synced.contains(key),
      '$key: add it to SettingKeys.synced, or mark it device only',
    );
    return db
        .into(db.settings)
        .insertOnConflictUpdate(
          SettingsCompanion.insert(
            id: key,
            value: value,
            synced: Value(synced),
            updatedAt: now(),
            deleted: const Value(false),
            updatedByDevice: Value(deviceId),
          ),
        );
  }

  static AppSettings _parse(List<SettingRow> rows) {
    final values = {for (final row in rows) row.id: row.value};
    return AppSettings(
      theme:
          ThemePreference.values.asNameMap()[values[SettingKeys.theme]] ??
          ThemePreference.system,
      design:
          AppDesign.values.asNameMap()[values[SettingKeys.design]] ??
          AppDesign.fallback,
      language: AppLanguage.values.asNameMap()[values[SettingKeys.language]],
      timeFormat:
          TimeFormat.values.asNameMap()[values[SettingKeys.timeFormat]] ??
          TimeFormat.h12,
      weekStart: WeekStart.fromName(values[SettingKeys.weekStart]),
      defaultReminder:
          DefaultReminder.values
              .asNameMap()[values[SettingKeys.defaultReminder]] ??
          DefaultReminder.none,
      defaultLocationRadius:
          (int.tryParse(values[SettingKeys.defaultLocationRadius] ?? '') ??
                  Place.defaultRadiusMeters)
              .clamp(minLocationRadius, maxLocationRadius),
      snoozeMinutes: _parseSnoozes(values[SettingKeys.snoozeMinutes]),
      allDayReminderMinutes:
          int.tryParse(values[SettingKeys.allDayReminderMinutes] ?? '') ??
          9 * 60,
      keepRunningInBackground:
          values[SettingKeys.keepRunningInBackground] != 'false',
      startOnLogin: values[SettingKeys.startOnLogin] == 'true',
      taskTapAction:
          TaskTapAction.values.asNameMap()[values[SettingKeys.taskTapAction]] ??
          defaultTaskTapAction(),
      openNewTaskDetails: values[SettingKeys.openNewTaskDetails] != 'false',
      showListsTab: values[SettingKeys.showListsTab] != 'false',
      lessonDefaults: LessonDefaults.parse(values[SettingKeys.lessonDefaults]),
      showLessonsInTasks: values[SettingKeys.showLessonsInTasks] == 'true',
      calendarFilter: values[SettingKeys.calendarFilter] ?? 'all',
      taskSort: TaskSort.fromName(values[SettingKeys.taskSort]),
      collapsedGroups: switch (values[SettingKeys.collapsedGroups]) {
        null => AppSettings.defaultCollapsedGroups,
        final names => {
          for (final name in names.split(','))
            ?TaskGroup.values.asNameMap()[name],
        },
      },
    );
  }

  static List<int> _parseSnoozes(String? text) {
    final values = [
      for (final part in (text ?? '').split(','))
        if (int.tryParse(part) case final m? when m > 0) m,
    ];
    return values.isEmpty ? AppSettings.defaultSnoozeMinutes : values;
  }
}

/// Returns this install's device id, registering the device on first launch.
///
/// The id is stored as a device-only setting; the device record itself is a
/// normal synced row (device registration with the server comes in M6).
Future<String> ensureThisDevice(
  AppDatabase db, {
  required DeviceType type,
  required String name,
  Clock? clock,
}) => db.transaction(() async {
  final existing = await (db.select(
    db.settings,
  )..where((s) => s.id.equals(SettingKeys.thisDeviceId))).getSingleOrNull();
  if (existing != null) return existing.value;

  final base = _DeviceBootstrap(db, clock: clock);
  final id = base.newId();
  final at = base.now();
  await db
      .into(db.devices)
      .insert(
        DevicesCompanion.insert(
          id: id,
          name: name,
          type: type,
          lastSeenAt: Value(at),
          updatedAt: at,
          updatedByDevice: Value(id),
        ),
      );
  await db
      .into(db.settings)
      .insert(
        SettingsCompanion.insert(
          id: SettingKeys.thisDeviceId,
          value: id,
          updatedAt: at,
          updatedByDevice: Value(id),
        ),
      );
  return id;
});

/// Borrows [RepositoryBase]'s clock and id helpers before a device id exists.
class _DeviceBootstrap extends RepositoryBase {
  _DeviceBootstrap(super.db, {super.clock}) : super(deviceId: '');
}

/// What tapping a task with subtasks does until the person picks (2.0.0):
/// only the subtasks on a phone (the screen's short side under 600), where
/// the details would cover the list; the details and the subtasks elsewhere.
TaskTapAction defaultTaskTapAction() {
  final Iterable<FlutterView> views;
  try {
    views = WidgetsBinding.instance.platformDispatcher.views;
  } on FlutterError {
    // No Flutter binding (a plain unit test): the computer default.
    return TaskTapAction.detailsAndSubtasks;
  }
  if (views.isEmpty) return TaskTapAction.detailsAndSubtasks;
  final view = views.first;
  final size = view.physicalSize / view.devicePixelRatio;
  return size.shortestSide > 0 && size.shortestSide < 600
      ? TaskTapAction.subtasksOnly
      : TaskTapAction.detailsAndSubtasks;
}
