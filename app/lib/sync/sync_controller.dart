import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter/widgets.dart'
    show AppLifecycleListener, AppLifecycleState, WidgetsBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:taskwise_shared/taskwise_shared.dart';

import '../data/db/app_database.dart';
import '../data/repositories/settings_repository.dart';
import '../encryption/vault.dart';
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

/// See [SyncController.pushContext].
typedef PushContext = ({SyncApi api, List<Device>? devices, Vault? vault});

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

  /// The account is encrypted, and this device doesn't have the key yet
  /// ([SyncController.unlock]). Nothing syncs; edits made here wait.
  locked,

  /// The server says the account isn't encrypted any more, but this device
  /// knows it as encrypted. Nothing syncs until the person here agrees
  /// ([SyncController.acceptEncryptionOff]): the server's word alone must
  /// never make a device upload readable tasks.
  encryptionOff,

  /// Something else went wrong; retried every minute.
  error,
}

/// What [SyncController.unlock] found.
enum UnlockResult {
  ok,

  /// Neither the encryption key nor the recovery code.
  wrong,

  /// The account isn't encrypted any more.
  off,
}

/// What this device knows about its account's encryption: the key's id (null:
/// not encrypted), and the key if it was unlocked here.
typedef SavedEncryption = ({String? keyId, Vault? vault});

extension SavedEncryptionLocked on SavedEncryption {
  bool get locked => keyId != null && vault == null;
}

Future<SavedEncryption> savedEncryption(
  SettingsRepository settings,
  TokenStore tokens,
) async {
  final keyId = await settings.getEncryptionKeyId();
  if (keyId == null) return (keyId: null, vault: null);
  final vault = Vault.decode(await tokens.readVault() ?? '');
  return (keyId: keyId, vault: vault?.keyId == keyId ? vault : null);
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

/// This device asked another one to let it in ([SyncController.askToJoin])
/// and waits for the answer.
class JoinRequest {
  JoinRequest._(this._api, this._username, this.code, this._sent);

  /// Signed in with the token that starts working once the answer is yes.
  final SyncApi _api;

  /// Whose account it is, as the link says.
  final String _username;

  /// The number the other device shows too.
  final String code;
  final _ThisDevice _sent;

  bool _withdrawn = false;

  /// The answer was yes, and this device is signing in with it.
  bool _signingIn = false;

  /// Stops asking, unless the answer is there already. Best effort: the link
  /// soon ends by itself.
  Future<void> withdraw() async {
    if (_signingIn) return;
    _withdrawn = true;
    try {
      await _api.withdrawJoin();
    } on SyncApiException {
      // Offline.
    }
  }
}

/// What this device tells the server about itself when it signs in.
typedef _ThisDevice = ({String? timeZone, int? allDay});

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
    this.encrypted = false,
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

  /// The account is encrypted (as far as this device knows).
  final bool encrypted;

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
    bool? encrypted,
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
    encrypted: encrypted ?? this.encrypted,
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

  /// The key [_engine]'s account is encrypted with ([SavedEncryption.keyId]).
  String? _keyId;

  /// Counts [_stop]s, so a [_start] that was waiting doesn't go on after one.
  int _stops = 0;

  /// The engine that has made sure every record on the server is sealed.
  SyncEngine? _sealed;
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
    if (saved.serverUrl case final url? when token != null) {
      await _start(url, token);
    }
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
    final sent = await _thisDevice();
    final login = await api.login(
      username: username,
      password: password,
      deviceId: ref.read(deviceIdProvider),
      deviceName: deviceName,
      deviceType: ref.read(deviceTypeProvider),
      timeZone: sent.timeZone,
      allDayMinutes: sent.allDay,
    );
    return _signedIn(api, login, username, sent, onOtherAccountData);
  }

  /// Asks the device that made [link] to let this one in (docs/sync-api.md,
  /// "Adding a device"). Call [finishJoin] until it has answered.
  Future<JoinRequest> askToJoin(
    AccountLink link, {
    required String deviceName,
  }) async {
    final api = SyncApi(
      baseUrl: link.server,
      client: ref.read(syncHttpClientProvider),
    );
    final sent = await _thisDevice();
    final asked = await api.askToJoin(
      linkToken: link.token,
      deviceId: ref.read(deviceIdProvider),
      deviceName: deviceName,
      deviceType: ref.read(deviceTypeProvider),
      timeZone: sent.timeZone,
      allDayMinutes: sent.allDay,
    );
    return JoinRequest._(
      api.withToken(asked.token),
      link.username!,
      asked.code,
      sent,
    );
  }

  /// Signs in if the other device said yes. Null while it hasn't answered;
  /// otherwise like [signIn]. Throws `link_invalid` if it said no.
  Future<bool?> finishJoin(
    JoinRequest request, {
    required Future<LocalDataChoice> Function() onOtherAccountData,
  }) async {
    final login = await request._api.joinResult();
    if (request._withdrawn) return false;
    if (login == null) return null;
    request._signingIn = true;
    try {
      return await _signedIn(
        request._api,
        login,
        request._username,
        request._sent,
        onOtherAccountData,
      );
    } finally {
      request._signingIn = false;
    }
  }

  Future<_ThisDevice> _thisDevice() async => (
    timeZone: await ref.read(deviceTimeZoneProvider.future),
    allDay: _reportsAllDay
        ? ref.read(appSettingsProvider).allDayReminderMinutes
        : null,
  );

  /// The rest of signing in, once the server has let this device in as
  /// [username].
  Future<bool> _signedIn(
    SyncApi api,
    LoginResult login,
    String username,
    _ThisDevice sent,
    Future<LocalDataChoice> Function() onOtherAccountData,
  ) async {
    final deviceId = ref.read(deviceIdProvider);
    final url = api.baseUri.toString();
    final name = login.account?.username ?? username.trim();
    final db = ref.read(databaseProvider);
    final settings = ref.read(settingsRepositoryProvider);
    // By the name the person typed, or their other device put in the link:
    // if the server could say they're someone else, it could have their
    // tasks uploaded without encryption.
    final owner = SettingsRepository.syncDataOwnerOf(url, username);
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
    _timeZoneSent = sent.timeZone;
    _allDaySent = sent.allDay;
    // The old account's token goes first and the new one comes last, so if
    // the app is closed in between, no tasks go to the wrong account.
    final tokens = ref.read(tokenStoreProvider);
    await tokens.delete();
    await db.transaction(() async {
      if (remove) await db.deleteSyncedData(deviceId: deviceId);
      await settings.setSyncAccount(serverUrl: url, username: name);
      await settings.setSyncDataOwner(owner);
      // The other account's encryption says nothing about this one's.
      if (before != owner) {
        await settings.setEncryptionKeyId(null);
        await settings.setEncryptionSealed(null);
      }
      // Everything goes up below: the count of fresh starts is just noted.
      await settings.setEncryptionResets(null);
      // Another server may take fewer record types: its first pull says.
      await settings.setServerTypes(null);
      // Plans uploaded to another account or server don't count here.
      await settings.setPushPlanHashes(const {});
      await (db.update(db.devices)..where((d) => d.id.equals(deviceId))).write(
        DevicesCompanion(name: Value(login.device.name)),
      );
      // The server may not have this device's data yet (first connect, or a
      // different server): offer all of it; what it has comes back stale.
      await db.queueAllForSync();
      // The photos are in the old account's storage: upload this device's.
      if (!remove) await db.queueCachedPhotosForUpload();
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
    await _start(url, login.token);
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
    await _sharePushKey(null);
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
      encrypted: false,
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

  /// Makes a link for a new device (see [askToJoin] for the other side).
  Future<NewDeviceLink> createDeviceLink() =>
      _requireEngine().api.createDeviceLink();

  Future<DeviceLinkStatus> deviceLinkStatus(int id) =>
      _requireEngine().api.deviceLinkStatus(id);

  /// Lets in the device that asks with the link.
  Future<Device> approveDeviceLink(int id) async {
    final engine = _requireEngine();
    final device = await engine.api.approveDeviceLink(id);
    try {
      await engine.refreshDevices();
    } on SyncApiException {
      // It's in; the next sync lists it.
    }
    return device;
  }

  /// Refuses the device that asks, or takes the link back. Best effort: the
  /// link ends by itself, and nobody gets in without a yes.
  Future<void> cancelDeviceLink(int id) async {
    try {
      await _engine?.api.cancelDeviceLink(id);
    } on SyncApiException {
      // Offline.
    }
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
  ///
  /// Null too while the account is locked: without the key this device can't
  /// seal the reminders' texts.
  PushContext? get pushContext {
    final engine = _engine;
    return engine == null || _locked
        ? null
        : (api: engine.api, devices: engine.serverDevices, vault: engine.vault);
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

  // ---------------------------------------------------------- encryption

  bool get _locked => _keyId != null && _engine?.vault == null;

  /// Encrypts this account with [vault] (from `createVault`). Throws
  /// [SyncHttpException] `wrong_password` if [password] isn't the account's,
  /// `conflict` or `encryption_key` if another device turned it on.
  Future<void> turnOnEncryption({
    required Vault vault,
    required WrappedKeys wrapped,
    required String password,
  }) async {
    await _alone((engine) async {
      await engine.sync();
      // Before the server is told: if its answer gets lost, this device must
      // still have the key.
      final tokens = ref.read(tokenStoreProvider);
      await tokens.writeVault(vault.encode());
      try {
        await engine.api.turnOnEncryption(
          keyId: vault.keyId,
          wrapped: wrapped.toJson(),
          password: password,
        );
      } on SyncApiException catch (e) {
        final refused = e is SyncHttpException && e.status < 500;
        // Offline here too: the next sync finds out (see [_resolveKey]).
        if (refused || (await engine.api.encryption()).keyId != vault.keyId) {
          await tokens.deleteVault();
          rethrow;
        }
      }
      await _rememberKey(vault.keyId);
    });
    await syncNow(); // Seals what's on the server.
    // The photos too: those this device lacks first, then each is sealed.
    unawaited(_photosFollow());
  }

  /// Enters the encryption key or the recovery code on this device.
  Future<UnlockResult> unlock(String keyOrCode) async {
    final info = await _requireEngine().api.encryption();
    final keyId = info.keyId;
    if (keyId == null) {
      await syncNow();
      return UnlockResult.off;
    }
    final vault = await unlockVault(
      WrappedKeys.fromJson(keyId, info.wrapped!),
      keyOrCode,
    );
    if (vault == null) return UnlockResult.wrong;
    await _alone((_) async {
      await ref.read(tokenStoreProvider).writeVault(vault.encode());
      await _rememberKey(keyId);
    });
    return UnlockResult.ok;
  }

  /// A new encryption key and recovery code, to be saved with
  /// [changeEncryptionKey].
  Future<({WrappedKeys wrapped, String recoveryCode})> newEncryptionKey(
    String key,
  ) => rewrapVault(_requireEngine().vault!, key);

  Future<void> changeEncryptionKey({
    required WrappedKeys wrapped,
    required String password,
  }) => _requireEngine().api.rewrapEncryption(
    wrapped: wrapped.toJson(),
    password: password,
  );

  /// Makes everything on the server readable again. If it's cut short, the
  /// next sync seals it all again.
  Future<void> turnOffEncryption(String password) => _alone((engine) async {
    await engine.sync();
    // While this device still has the key: every photo, to upload it plain.
    await _fetchPhotos();
    var dropped = const <DroppedRecord>[];
    try {
      // First, to find out whether the password is right.
      await engine.api.turnOffEncryption(password);
    } on SyncHttpException catch (e) {
      if (e.code != 'conflict') rethrow;
      dropped = await engine.convert(plain: true);
      await engine.api.turnOffEncryption(password);
    }
    await _forgetKey(upload: false);
    unawaited(matchPhotos?.call());
    // Removed because they didn't open: this device's copies go back.
    await ref.read(databaseProvider).queueForSync([
      for (final d in dropped) (d.type, d.id),
    ]);
  });

  /// Set by the photo service: downloads every photo this device lacks.
  Future<void> Function()? fetchPhotos;

  /// Set by the photo service: re-uploads photos to match the encryption.
  Future<void> Function()? matchPhotos;

  Future<void> _fetchPhotos() async {
    try {
      await fetchPhotos?.call();
    } on Object catch (e) {
      appLog.warning('photos', 'Could not fetch the photos: $e');
    }
  }

  Future<void> _photosFollow() async {
    await _fetchPhotos();
    await matchPhotos?.call();
  }

  /// Gives up on what's sealed on the server: it's deleted, encryption is
  /// off, and the tasks on this device are uploaded.
  Future<void> startOver(String password) => _alone((engine) async {
    try {
      await engine.api.resetEncryption(password);
    } on SyncHttpException catch (e) {
      if (e.code != 'conflict') rethrow; // It is off already.
    }
    await _forgetKey(upload: true);
  });

  /// In [SyncPhase.encryptionOff]: sync without encryption from now on.
  Future<void> acceptEncryptionOff() => _alone((_) => _forgetKey(upload: true));

  /// Runs [work] while nothing syncs, then starts syncing again with what
  /// this device knows by then.
  Future<T> _alone<T>(Future<T> Function(SyncEngine engine) work) async {
    final engine = _requireEngine();
    _stop();
    await _running;
    try {
      return await work(engine);
    } finally {
      if (!_disposed && _engine == null && state.connected) {
        await _start(state.serverUrl!, engine.api.token!);
      }
    }
  }

  /// The account is encrypted with [keyId].
  Future<void> _rememberKey(String keyId) async {
    final db = ref.read(databaseProvider);
    final settings = ref.read(settingsRepositoryProvider);
    await db.transaction(() async {
      final before = await settings.getEncryptionKeyId();
      if (before == keyId) return;
      await settings.setEncryptionKeyId(keyId);
      // Plans uploaded before don't count: their texts weren't sealed.
      await settings.setPushPlanHashes(const {});
      // Someone started over on another device and turned it on again.
      if (before != null) await _uploadEverything();
    });
  }

  Future<void> _forgetKey({required bool upload}) async {
    final settings = ref.read(settingsRepositoryProvider);
    await ref.read(tokenStoreProvider).deleteVault();
    await ref.read(databaseProvider).transaction(() async {
      await settings.setEncryptionKeyId(null);
      await settings.setPushPlanHashes(const {});
      if (upload) await _uploadEverything();
    });
  }

  /// The server may have lost what this device has (someone started over).
  Future<void> _uploadEverything() async {
    final settings = ref.read(settingsRepositoryProvider);
    await settings.setSyncSeq(0);
    // Everything goes up anyway: the next count is just noted.
    await settings.setEncryptionResets(null);
    await ref.read(databaseProvider).queueAllForSync();
  }

  /// Someone started over while this device wasn't looking: the server
  /// may have lost what this device holds.
  Future<void> _checkResets(SyncEngine engine) async {
    final resets = engine.lastResets;
    if (resets == null || _disposed || _engine != engine) return;
    final settings = ref.read(settingsRepositoryProvider);
    final before = await settings.getEncryptionResets();
    if (before == resets || _disposed || _engine != engine) return;
    if (before != null && resets > before) {
      appLog.info('sync', 'Someone started over: uploading everything');
      await ref.read(databaseProvider).transaction(_uploadEverything);
      _again = true;
    }
    await settings.setEncryptionResets(resets);
  }

  /// The account isn't encrypted the way this device thinks: finds out why.
  Future<void> _resolveKey(SyncEngine engine) async {
    final saved = await _savedEncryption();
    if (_disposed || _engine != engine) return;
    if (saved.keyId != _keyId || saved.vault?.keyId != engine.vault?.keyId) {
      // Another tab of this browser has been told.
      return _restart(engine);
    }
    final keyId = (await engine.api.encryption()).keyId;
    if (_disposed || _engine != engine) return;
    if (keyId == null) {
      state = state.copyWith(
        phase: _keyId == null ? SyncPhase.idle : SyncPhase.encryptionOff,
        message: () => null,
      );
    } else if (keyId != _keyId) {
      // Turned on elsewhere, or here without hearing back from the server:
      // then the vault is here already.
      await _rememberKey(keyId);
      if (_disposed || _engine != engine) return;
      await _restart(engine);
    } else {
      state = state.copyWith(
        phase: _locked ? SyncPhase.locked : SyncPhase.idle,
        message: () => null,
      );
    }
  }

  Future<void> _restart(SyncEngine engine) async {
    _stop();
    await _start(state.serverUrl!, engine.api.token!);
  }

  /// The browser's service worker opens the reminders with it.
  Future<void> _sharePushKey(Vault? vault) async {
    if (!appTarget.isWeb) return;
    try {
      final key = await vault?.pushKey();
      await ref.read(webPushClientProvider).setPushKey(key);
    } on Object catch (e) {
      // Reminders then say "Taskwise reminder".
      appLog.warning('push', 'Could not store the push key: ${e.runtimeType}');
    }
  }

  Future<SavedEncryption> _savedEncryption() => savedEncryption(
    ref.read(settingsRepositoryProvider),
    ref.read(tokenStoreProvider),
  );

  /// Seals what turning encryption on left readable on the server (the app
  /// was closed half-way, say). Looks once per start.
  Future<void> _sealRest(SyncEngine engine) async {
    final vault = engine.vault;
    if (vault == null || identical(_sealed, engine)) return;
    try {
      var remaining = (await engine.api.encryption()).remaining;
      if (remaining > 0) {
        await engine.convert(plain: false);
        remaining = (await engine.api.encryption()).remaining;
      }
      if (_disposed || _engine != engine) return;
      if (remaining == 0 && engine.trustReadable) {
        await ref
            .read(settingsRepositoryProvider)
            .setEncryptionSealed(vault.keyId);
        engine.trustReadable = false;
      }
    } on SyncHttpException catch (e) {
      if (e.status != 404) rethrow; // A server from before 1.8.0.
    }
    _sealed = engine;
  }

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
    // While it waits for the person, a look at the server isn't "syncing".
    if (state.phase != SyncPhase.locked &&
        state.phase != SyncPhase.encryptionOff) {
      state = state.copyWith(phase: SyncPhase.syncing);
    }
    try {
      if (_locked) return await _resolveKey(engine);
      final SyncReport report;
      try {
        report = await engine.sync();
      } on SyncHttpException catch (e) {
        if (e.code != 'encryption_key') rethrow;
        return await _resolveKey(engine);
      }
      appLog.info('sync', 'Synced: $report');
      await _checkResets(engine);
      await _sealRest(engine);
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
        await _sharePushKey(null);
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

  Future<void> _start(String serverUrl, String token) async {
    final stops = _stops;
    final encryption = await _savedEncryption();
    final sealed = await ref
        .read(settingsRepositoryProvider)
        .getEncryptionSealed();
    if (_disposed || _engine != null || _stops != stops) return;
    final db = ref.read(databaseProvider);
    _engine = SyncEngine(
      db: db,
      api: SyncApi(
        baseUrl: serverUrl,
        token: token,
        keyId: encryption.vault?.keyId,
        client: ref.read(syncHttpClientProvider),
      ),
      vault: encryption.vault,
      deviceId: ref.read(deviceIdProvider),
    )..trustReadable = sealed == null || sealed != encryption.keyId;
    final engine = _engine!;
    _keyId = encryption.keyId;
    unawaited(_sharePushKey(encryption.vault));
    state = state.copyWith(
      encrypted: _keyId != null,
      phase:
          state.phase == SyncPhase.locked && !_locked ||
              state.phase == SyncPhase.encryptionOff && _keyId == null
          ? SyncPhase.idle
          : null,
    );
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
    _stops++;
    _engine = null;
    _keyId = null;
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
