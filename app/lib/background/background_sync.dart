import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:workmanager/workmanager.dart';

import '../assistant/assistant_sync.dart';
import '../bootstrap.dart';
import '../location/location_reminder_sync.dart';
import '../notifications/list_reminders.dart';
import '../notifications/reminder_scheduler.dart';
import '../state/providers.dart';
import '../sync/sync_api.dart';
import '../sync/sync_controller.dart';
import '../sync/sync_engine.dart';
import '../logging/app_log.dart';
import '../platform/app_target.dart';

/// The phones' background sync task. On iOS the same id is listed under
/// `BGTaskSchedulerPermittedIdentifiers` in `ios/Runner/Info.plist` and
/// registered in `AppDelegate.swift`.
const backgroundSyncTask = 'io.github.krkr8.taskwise.sync';

/// Asks the phone to run [backgroundSyncTask] now and then. iOS decides
/// when (often a few times a day, depending on how much Taskwise is used,
/// never while Taskwise is open); Android runs it about every 15 minutes
/// (WorkManager). Does nothing on desktop.
Future<void> registerBackgroundSync() async {
  if (!appTarget.isMobile) return;
  try {
    await Workmanager().initialize(backgroundDispatcher);
    await Workmanager().registerPeriodicTask(
      backgroundSyncTask,
      backgroundSyncTask,
      // On iOS this is the earliest start; later runs are scheduled by
      // AppDelegate.swift's registration.
      initialDelay: const Duration(minutes: 15),
      // Android: about every 15 minutes, the shortest it allows, with a
      // network (it may wait longer in battery saving or Doze). Ignored on
      // iOS.
      frequency: const Duration(minutes: 15),
      constraints: Constraints(networkType: NetworkType.connected),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
    );
  } on Object catch (e) {
    appLog.warning('background', 'Background sync not available: $e');
  }
}

/// Entry point of the background engine the phone starts for the task.
@pragma('vm:entry-point')
void backgroundDispatcher() {
  Workmanager().executeTask((task, _) async {
    try {
      await runBackgroundSync();
      return true;
    } on Object catch (e) {
      appLog.error('background', e, null, 'Background sync failed');
      return false;
    }
  });
}

/// One background run: take in the tasks Siri added, sync with the server
/// (if signed in), then bring the scheduled notifications, the watched
/// places and Siri's list up to date.
Future<void> runBackgroundSync() async {
  WidgetsFlutterBinding.ensureInitialized();
  await prepareBackgroundRun();
  final boot = await AppBootstrap.start();
  final container = ProviderContainer(overrides: boot.overrides);
  try {
    await importAssistantInbox(container);
    await syncOnceInBackground(container);
    await refreshReminders(container);
  } finally {
    container.dispose();
    await boot.db.close();
  }
}

/// What the background run needs that the app on screen sets up itself:
/// the date and time names for the notification texts ("Fri, 8:00 PM"),
/// which the app's MaterialApp loads.
Future<void> prepareBackgroundRun() => initializeDateFormatting();

/// Moves the tasks Siri added while Taskwise was closed into the database,
/// so the sync that follows uploads them.
Future<void> importAssistantInbox(ProviderContainer container) async {
  final subscription = container.listen(assistantSyncProvider, (_, _) {});
  try {
    await container.read(assistantSyncProvider).importInbox();
  } finally {
    subscription.close();
  }
}

/// Pushes and pulls once, if this device is signed in. Errors (offline,
/// signed out) are left for the app to show the next time it opens.
Future<void> syncOnceInBackground(ProviderContainer container) async {
  final settings = container.read(settingsRepositoryProvider);
  final saved = await settings.getSyncSettings();
  final url = saved.serverUrl;
  if (url == null) return;
  final token = await container.read(tokenStoreProvider).read();
  if (token == null) return;
  final encryption = await savedEncryption(
    settings,
    container.read(tokenStoreProvider),
  );
  // It needs the encryption key first; the app asks for it.
  if (encryption.locked) return;
  final sealed = await settings.getEncryptionSealed();
  final engine = SyncEngine(
    db: container.read(databaseProvider),
    api: SyncApi(
      baseUrl: url,
      token: token,
      keyId: encryption.vault?.keyId,
      client: container.read(syncHttpClientProvider),
    ),
    vault: encryption.vault,
    deviceId: container.read(deviceIdProvider),
  )..trustReadable = sealed == null || sealed != encryption.keyId;
  try {
    final report = await engine.sync();
    await settings.setLastSyncedAt(container.read(clockProvider)().toUtc());
    appLog.info('background', 'Synced: $report');
  } on SyncApiException catch (e) {
    appLog.warning('background', 'Sync failed: ${e.runtimeType}: $e');
  }
}

/// Re-plans time notifications and location reminders from the database.
Future<void> refreshReminders(ProviderContainer container) async {
  // Riverpod pauses providers nobody listens to, so keep these alive while
  // the background run uses them.
  final subscriptions = [
    container.listen(reminderSchedulerProvider, (_, _) {}),
    container.listen(listReminderDataProvider, (_, _) {}),
    container.listen(locationReminderSyncProvider, (_, _) {}),
    container.listen(assistantSyncProvider, (_, _) {}),
  ];
  try {
    await _refresh(container);
  } finally {
    for (final s in subscriptions) {
      s.close();
    }
  }
}

Future<void> _refresh(ProviderContainer container) async {
  await Future.wait<Object?>([
    container.read(taskEntriesProvider.future),
    container.read(timeRemindersProvider.future),
    container.read(locationRemindersProvider.future),
    container.read(placesProvider.future),
    container.read(taskTargetsProvider.future),
    container.read(snoozesProvider.future),
    loadListReminderData(container.read),
  ]);
  await container.read(reminderSchedulerProvider).replanNow();
  await container.read(locationReminderSyncProvider).apply();
  await container.read(assistantSyncProvider).applySnapshot();
}
