import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter/widgets.dart'
    show AppLifecycleListener, AppLifecycleState, WidgetsBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:taskwise_shared/taskwise_shared.dart';

import '../data/db/app_database.dart';
import '../data/repositories/settings_repository.dart';
import '../state/providers.dart';
import 'sync_api.dart';
import 'sync_engine.dart';
import 'token_store.dart';
import '../desktop/window_hidden.dart';
import '../logging/app_log.dart';
import '../notifications/device_time_zone.dart';
import '../platform/app_target.dart';
import '../platform/page_reload.dart';
import '../platform/web_push.dart';

/// Where the device token is kept. Tests override it with a
/// [MemoryTokenStore].
final tokenStoreProvider = Provider<TokenStore>((ref) => SecureTokenStore());

/// The HTTP client for the sync server. Tests override it.
final syncHttpClientProvider = Provider<http.Client>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return client;
});

/// This device's type, sent when signing in. Overridden in `main()`.
final deviceTypeProvider = Provider<DeviceType>((ref) => DeviceType.other);

enum SyncPhase {
  /// Connected and up to date (or about to sync).
  idle,
  syncing,

  /// The server can't be reached; retried every minute.
  offline,

  /// The server refused this device's token (revoked, or the account was
  /// reset). Sync stops until the user signs in again.
  signedOut,

  /// The server's owner paused this account; tried again like [offline].
  paused,

  /// Something else went wrong; retried every minute.
  error,
}

/// What to do with the tasks of another account that are still on this
/// device when someone signs in.
enum LocalDataChoice {
  /// Delete them from this device.
  remove,

  /// Upload them to the account signing in.
  merge,

  /// Don't sign in.
  cancel,
}

/// What the UI shows about sync.
final class SyncState {
  const SyncState({
    this.loaded = false,
    this.serverUrl,
    this.username,
    this.phase = SyncPhase.idle,
    this.lastSyncedAt,
    this.message,
    this.bannerDismissed = false,
    this.serverDevices,
    this.account,
  });

  /// False until the saved account has been read at start-up.
  final bool loaded;

  /// The server this device is signed in to; null when not connected.
  final String? serverUrl;
  final String? username;
  final SyncPhase phase;
  final DateTime? lastSyncedAt;

  /// Technical detail of the last error, if any.
  final String? message;

  /// The "connect your devices" banner was dismissed.
  final bool bannerDismissed;

  /// The devices as the server last listed them, with the time zone and the
  /// web push flag (which the local device table doesn't keep). Null until
  /// the first listing since the app started, and when not signed in.
  final List<Device>? serverDevices;

  /// Who is signed in, as the server says. Null until the first sync since
  /// the app started, with a server older than 1.6.0, and when not signed in.
  final SyncAccount? account;

  bool get connected => serverUrl != null;

  SyncState copyWith({
    bool? loaded,
    String? Function()? serverUrl,
    String? Function()? username,
    SyncPhase? phase,
    DateTime? Function()? lastSyncedAt,
    String? Function()? message,
    bool? bannerDismissed,
    List<Device>? Function()? serverDevices,
    SyncAccount? Function()? account,
  }) => SyncState(
    loaded: loaded ?? this.loaded,
    serverUrl: serverUrl != null ? serverUrl() : this.serverUrl,
    username: username != null ? username() : this.username,
    phase: phase ?? this.phase,
    lastSyncedAt: lastSyncedAt != null ? lastSyncedAt() : this.lastSyncedAt,
    message: message != null ? message() : this.message,
    bannerDismissed: bannerDismissed ?? this.bannerDismissed,
    serverDevices: serverDevices != null ? serverDevices() : this.serverDevices,
    account: account != null ? account() : this.account,
  );
}

/// Runs sync for the app: signs in and out, and syncs at start, when the
/// app comes back to the foreground, a moment after each local change,
/// every minute (see [syncIntervalFor]), and on "Sync now" (SPEC.md section 4). Watch it once (the
/// app root does) to start it.
final syncControllerProvider = NotifierProvider<SyncController, SyncState>(
  SyncController.new,
);

/// How often to sync: less often while nobody can see Taskwise, to spare the
/// server's free plan. Changes made here are sent at once either way.
Duration syncIntervalFor(
  AppLifecycleState? state, {
  bool windowHidden = false,
}) => switch (state) {
  _ when windowHidden => const Duration(minutes: 5),
  null ||
  AppLifecycleState.resumed ||
  AppLifecycleState.inactive => const Duration(minutes: 1),
  AppLifecycleState.hidden ||
  AppLifecycleState.paused ||
  AppLifecycleState.detached => const Duration(minutes: 5),
};

class SyncController extends Notifier<SyncState> {
  static const _debounce = Duration(seconds: 2);

  SyncEngine? _engine;
  Timer? _periodic;
  Duration? _interval;
  Timer? _pending;
  StreamSubscription<void>? _outbox;
  AppLifecycleListener? _lifecycle;
  Future<void>? _running;
  bool _again = false;
  bool _disposed = false;
  String? _timeZoneSent;
  int? _allDaySent;
  ProviderSubscription<int>? _allDayChanges;

  /// A web device reports its all-day reminder time (other devices plan its
  /// reminders with it).
  bool get _reportsAllDay => ref.read(deviceTypeProvider) == DeviceType.web;

  @override
  SyncState build() {
    ref.onDispose(_stop);
    ref.onDispose(() => _disposed = true);
    unawaited(_load());
    return const SyncState();
  }

  Future<void> _load() async {
    final saved = await ref.read(settingsRepositoryProvider).getSyncSettings();
    final token = saved.serverUrl == null
        ? null
        : await ref.read(tokenStoreProvider).read();
    if (saved.serverUrl case final url?) {
      // Signed in since before 1.6.0: the tasks here are this account's.
      final settings = ref.read(settingsRepositoryProvider);
      if (await settings.getSyncDataOwner() == null) {
        await settings.setSyncDataOwner(
          SettingsRepository.syncDataOwnerOf(url, saved.username ?? ''),
        );
      }
    }
    if (_disposed) return;
    state = state.copyWith(
      loaded: true,
      serverUrl: () => saved.serverUrl,
      username: () => saved.username,
      lastSyncedAt: () => saved.lastSyncedAt,
      bannerDismissed: saved.bannerDismissed,
      phase: saved.serverUrl != null && token == null
          ? SyncPhase.signedOut
          : SyncPhase.idle,
    );
    if (saved.serverUrl case final url? when token != null) _start(url, token);
  }

  // ------------------------------------------------------------- account

  /// Checks the server, optionally creates the account (with the server's
  /// setup secret), signs this device in and starts syncing. Throws
  /// [SyncApiException] or [FormatException] (bad address) for the sign-in
  /// screen to explain.
  ///
  /// If this device still holds another account's tasks, [onOtherAccountData]
  /// says what to do with them; nothing is uploaded before that. Returns
  /// false if it said cancel.
  Future<bool> signIn({
    required String serverUrl,
    required String username,
    required String password,
    required String deviceName,
    required Future<LocalDataChoice> Function() onOtherAccountData,
    String? setupSecret,
  }) async {
    final api = SyncApi(
      baseUrl: serverUrl,
      client: ref.read(syncHttpClientProvider),
    );
    await api.health();
    if (setupSecret != null) {
      await api.setup(
        setupSecret: setupSecret,
        username: username,
        password: password,
      );
    }
    final deviceId = ref.read(deviceIdProvider);
    final timeZone = await ref.read(deviceTimeZoneProvider.future);
    final allDay = _reportsAllDay
        ? ref.read(appSettingsProvider).allDayReminderMinutes
        : null;
    final login = await api.login(
      username: username,
      password: password,
      deviceId: deviceId,
      deviceName: deviceName,
      deviceType: ref.read(deviceTypeProvider),
      timeZone: timeZone,
      allDayMinutes: allDay,
    );
    final url = api.baseUri.toString();
    final name = login.account?.username ?? username.trim();
    final db = ref.read(databaseProvider);
    final settings = ref.read(settingsRepositoryProvider);
    final owner = SettingsRepository.syncDataOwnerOf(url, name);
    final before = await settings.getSyncDataOwner();
    var remove = false;
    if (before != null && before != owner) {
      // Nothing left but traces (deleted tasks, settings): no need to ask.
      final choice = await db.hasUserData()
          ? await onOtherAccountData()
          : LocalDataChoice.remove;
      if (choice == LocalDataChoice.cancel) {
        try {
          await api.withToken(login.token).revokeDevice(deviceId);
        } on SyncApiException {
          // It stays listed until removed; it has no token.
        }
        return false;
      }
      remove = choice == LocalDataChoice.remove;
    }
    _stop();
    // A sync still running would write the old account's records after this.
    await _running;
    _timeZoneSent = timeZone;
    _allDaySent = allDay;
    // The old account's token goes first and the new one comes last, so if
    // the app is closed in between, no tasks go to the wrong account.
    final tokens = ref.read(tokenStoreProvider);
    await tokens.delete();
    await db.transaction(() async {
      if (remove) await db.deleteSyncedData(deviceId: deviceId);
      await settings.setSyncAccount(serverUrl: url, username: name);
      await settings.setSyncDataOwner(owner);
      // Plans uploaded to another account or server don't count here.
      await settings.setPushPlanHashes(const {});
      await (db.update(db.devices)..where((d) => d.id.equals(deviceId))).write(
        DevicesCompanion(name: Value(login.device.name)),
      );
      // The server may not have this device's data yet (first connect, or a
      // different server): offer all of it; what it has comes back stale.
      await db.queueAllForSync();
    });
    await tokens.write(login.token);
    state = state.copyWith(
      serverUrl: () => url,
      username: () => name,
      phase: SyncPhase.idle,
      message: () => null,
      lastSyncedAt: () => null,
      serverDevices: () => null,
      account: () => login.account,
    );
    _start(url, login.token);
    return true;
  }

  /// Revokes this device on the server (if it can be reached) and stops
  /// syncing. Local data stays.
  /// Signs this device out. On the web, [removeLocalData] also deletes
  /// everything this browser keeps (the database and the stored log) and
  /// reloads the page, for a shared computer. Native apps always keep it.
  Future<void> signOut({bool removeLocalData = false}) async {
    final engine = _engine;
    _stop();
    if (appTarget.isWeb) {
      // The server may not be reachable to revoke this device, and it would
      // keep the subscription: drop it in the browser, so no old-account
      // reminders arrive here. Best effort, never blocks signing out.
      // Signing in again doesn't turn them back on by itself.
      await ref.read(settingsRepositoryProvider).setWebPushWanted(false);
      try {
        await ref
            .read(webPushClientProvider)
            .unsubscribe()
            .timeout(const Duration(seconds: 3));
      } on Object catch (e) {
        appLog.warning('push', 'Could not drop the subscription: $e');
      }
    }
    if (engine != null) {
      try {
        await engine.api.revokeDevice(ref.read(deviceIdProvider));
      } on SyncApiException {
        // Offline or already revoked: forgetting the token is enough.
      }
    }
    await ref.read(tokenStoreProvider).delete();
    await ref.read(settingsRepositoryProvider).setSyncAccount();
    await ref.read(settingsRepositoryProvider).setPushPlanHashes(const {});
    state = state.copyWith(
      serverUrl: () => null,
      username: () => null,
      phase: SyncPhase.idle,
      message: () => null,
      lastSyncedAt: () => null,
      serverDevices: () => null,
      account: () => null,
    );
    if (removeLocalData && appTarget.isWeb) {
      await ref.read(databaseProvider).deleteAllLocalData();
      appLog.forgetStored();
      reloadPage();
    }
  }

  Future<void> dismissBanner() async {
    state = state.copyWith(bannerDismissed: true);
    await ref.read(settingsRepositoryProvider).setSyncBannerDismissed();
  }

  // ------------------------------------------------------------- devices

  Future<void> renameDevice(String id, String name) async {
    final engine = _requireEngine();
    await engine.api.renameDevice(id, name);
    await engine.refreshDevices();
  }

  /// Revokes another device; it has to sign in again to sync.
  Future<void> removeDevice(String id) async {
    final engine = _requireEngine();
    await engine.api.revokeDevice(id);
    await engine.refreshDevices();
  }

  /// Hands the main role to another device (from the main device).
  Future<void> makeMain(String id) async {
    final engine = _requireEngine();
    await engine.api.makeMain(id);
    await engine.refreshDevices();
  }

  /// Makes this device the main one; [password] is the account password.
  /// Throws [SyncHttpException] with code `wrong_password` if it's wrong.
  Future<void> claimMain(String password) async {
    final engine = _requireEngine();
    await engine.api.claimMain(password);
    await engine.refreshDevices();
  }

  /// What the push plan uploader needs: the signed-in API and the devices
  /// as the server last listed them (null until the first listing). Null
  /// when not signed in.
  ({SyncApi api, List<Device>? devices})? get pushContext {
    final engine = _engine;
    return engine == null
        ? null
        : (api: engine.api, devices: engine.serverDevices);
  }

  /// Tells the server this device's time zone when it differs from what the
  /// server has (the zone changes when the user travels). Tried once per
  /// zone and run, so an older server that refuses it isn't asked again.
  Future<void> _syncTimeZone(SyncEngine engine) async {
    final zone = await ref.read(deviceTimeZoneProvider.future);
    if (zone == null || zone == _timeZoneSent) return;
    final own = (engine.serverDevices ?? const <Device>[])
        .where((d) => d.id == engine.deviceId)
        .firstOrNull;
    if (own == null || own.timeZone == zone) return;
    _timeZoneSent = zone;
    try {
      await engine.api.updateDeviceTimeZone(engine.deviceId, zone);
    } on SyncApiException catch (e) {
      appLog.warning('sync', 'Could not send the time zone: ${e.message}');
    }
  }

  /// Tells the server this web device's all-day reminder time when it
  /// differs from what the server has (after each sync, and when the
  /// setting changes). Tried once per value, like [_syncTimeZone].
  Future<void> _syncAllDayMinutes(SyncEngine engine) async {
    if (!_reportsAllDay) return;
    final minutes = ref.read(appSettingsProvider).allDayReminderMinutes;
    if (minutes == _allDaySent) return;
    final own = (engine.serverDevices ?? const <Device>[])
        .where((d) => d.id == engine.deviceId)
        .firstOrNull;
    if (own == null || own.allDayMinutes == minutes) return;
    _allDaySent = minutes;
    try {
      await engine.api.updateDeviceAllDayMinutes(engine.deviceId, minutes);
    } on SyncApiException catch (e) {
      appLog.warning('sync', 'Could not send the all-day time: ${e.message}');
    }
  }

  /// The signed-in API (for the People page). Throws when signed out.
  SyncApi get signedInApi => _requireEngine().api;

  /// Changes this account's password; `wrong_password` if [current] isn't
  /// it.
  Future<void> changePassword({
    required String current,
    required String next,
    required bool signOutOthers,
  }) async {
    final engine = _requireEngine();
    await engine.api.changePassword(
      currentPassword: current,
      newPassword: next,
      signOutOthers: signOutOthers,
    );
    if (signOutOthers) await engine.refreshDevices();
  }

  SyncEngine _requireEngine() =>
      _engine ??
      (throw const SyncHttpException(401, 'unauthorized', 'Not signed in'));

  // ---------------------------------------------------------------- sync

  /// Syncs now (or right after the sync already running).
  Future<void> syncNow() {
    if (_engine == null) return Future.value();
    if (_running case final running?) {
      _again = true;
      return running;
    }
    return _running = _runLoop().whenComplete(() => _running = null);
  }

  Future<void> _runLoop() async {
    do {
      _again = false;
      await _syncOnce();
    } while (_again && _engine != null && !_disposed);
  }

  Future<void> _syncOnce() async {
    final engine = _engine;
    if (engine == null || _disposed) return;
    // Another tab of this browser may have signed out, or in as someone else.
    // This one has the same database, so it must not go on with the old token.
    if (appTarget.isWeb &&
        await ref.read(tokenStoreProvider).read() != engine.api.token) {
      if (_disposed || _engine != engine) return;
      _stop();
      state = state.copyWith(serverDevices: () => null, account: () => null);
      await _load();
      return;
    }
    if (_disposed || _engine != engine) return;
    state = state.copyWith(phase: SyncPhase.syncing);
    try {
      final report = await engine.sync();
      appLog.info('sync', 'Synced: $report');
      if (_disposed || _engine != engine) return;
      await _syncTimeZone(engine);
      await _syncAllDayMinutes(engine);
      final now = ref.read(clockProvider)().toUtc();
      await ref.read(settingsRepositoryProvider).setLastSyncedAt(now);
      state = state.copyWith(
        phase: SyncPhase.idle,
        lastSyncedAt: () => now,
        message: () => null,
      );
    } on SyncNetworkException catch (e) {
      _fail(engine, SyncPhase.offline, e.message);
    } on SyncHttpException catch (e) {
      if (e.status == 401) {
        // Signed out or in again meanwhile: the new token isn't refused.
        if (_disposed || _engine != engine) return;
        _stop();
        await ref.read(tokenStoreProvider).delete();
        _fail(engine, SyncPhase.signedOut, e.message, stopped: true);
      } else if (e.code == 'account_paused') {
        _fail(engine, SyncPhase.paused, e.message);
      } else if (e.status == 429 || e.status >= 500) {
        _fail(engine, SyncPhase.offline, e.message);
      } else {
        _fail(engine, SyncPhase.error, '${e.code}: ${e.message}');
      }
    } on Object catch (e, stack) {
      // A bug or an unexpected reply: show it, retry on the next tick.
      appLog.error('sync', e, stack);
      // The details are in the log; the user sees a plain message.
      _fail(engine, SyncPhase.error, '');
    }
  }

  void _fail(
    SyncEngine engine,
    SyncPhase phase,
    String message, {
    bool stopped = false,
  }) {
    if (_disposed || (!stopped && _engine != engine)) return;
    // Unexpected errors (empty message) were logged with their stack.
    if (message.isNotEmpty) appLog.warning('sync', '${phase.name}: $message');
    state = state.copyWith(phase: phase, message: () => message);
  }

  void _start(String serverUrl, String token) {
    final db = ref.read(databaseProvider);
    _engine = SyncEngine(
      db: db,
      api: SyncApi(
        baseUrl: serverUrl,
        token: token,
        client: ref.read(syncHttpClientProvider),
      ),
      deviceId: ref.read(deviceIdProvider),
    );
    final engine = _engine!;
    if (_reportsAllDay) {
      _allDayChanges = ref.listen(
        appSettingsProvider.select((s) => s.allDayReminderMinutes),
        (_, _) => unawaited(_syncAllDayMinutes(engine)),
      );
    }
    engine.onDevices = (devices) {
      if (_disposed || _engine != engine) return;
      state = state.copyWith(serverDevices: () => devices);
    };
    engine.onAccount = (account) {
      if (_disposed || _engine != engine) return;
      state = state.copyWith(account: () => account);
    };
    _updateInterval();
    windowHidden.addListener(_updateInterval);
    _lifecycle = AppLifecycleListener(
      onStateChange: _updateInterval,
      onResume: () {
        // The user may have travelled: read the time zone again.
        ref.invalidate(deviceTimeZoneProvider);
        unawaited(syncNow());
      },
    );
    // A moment after local changes are queued (pulls leave the queue
    // empty, so they don't trigger this).
    final count = db.syncOutbox.recordId.count();
    final newest = db.syncOutbox.updatedAt.max();
    _outbox = (db.selectOnly(db.syncOutbox)..addColumns([count, newest]))
        .map((row) => (queued: row.read(count) ?? 0, newest: row.read(newest)))
        .watchSingle()
        // The query runs again for any write in a synced table. Only a change
        // of the queue counts, so one that can't be sent isn't tried forever.
        .distinct()
        .listen((outbox) {
          if (outbox.queued == 0) return;
          _pending?.cancel();
          _pending = Timer(_debounce, () => unawaited(syncNow()));
        });
    unawaited(syncNow());
  }

  void _updateInterval([AppLifecycleState? now]) {
    final interval = syncIntervalFor(
      now ?? WidgetsBinding.instance.lifecycleState,
      windowHidden: windowHidden.value,
    );
    if (interval == _interval) return;
    _interval = interval;
    _periodic?.cancel();
    _periodic = Timer.periodic(interval, (_) => unawaited(syncNow()));
  }

  void _stop() {
    _engine = null;
    _periodic?.cancel();
    _interval = null;
    _pending?.cancel();
    unawaited(_outbox?.cancel());
    _outbox = null;
    _lifecycle?.dispose();
    _lifecycle = null;
    windowHidden.removeListener(_updateInterval);
    _allDayChanges?.close();
    _allDayChanges = null;
  }
}
