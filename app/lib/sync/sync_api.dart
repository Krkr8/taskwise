import 'dart:async';
import 'dart:convert';
import 'dart:io' show SocketException, HandshakeException;
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:taskwise_shared/taskwise_shared.dart';

import '../platform/app_target.dart';
import 'record_codec.dart';

/// Why a request to the sync server failed.
sealed class SyncApiException implements Exception {
  const SyncApiException(this.message);
  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

/// The server couldn't be reached (offline, wrong address, timeout...).
final class SyncNetworkException extends SyncApiException {
  const SyncNetworkException(
    super.message, {
    this.kind = SyncNetworkKind.unreachable,
  });

  final SyncNetworkKind kind;
}

/// In the browser a failed request can't say why (blocked by the server's
/// CORS rules, wrong address, offline all look the same).
enum SyncNetworkKind { unreachable, blockedOrUnreachable }

/// The server answered with an error (`{error: {code, message}}`).
final class SyncHttpException extends SyncApiException {
  const SyncHttpException(
    this.status,
    this.code,
    super.message, {
    this.retryAfter,
  });

  final int status;

  /// Error code from docs/sync-api.md, e.g. `unauthorized`.
  final String code;

  /// From the `Retry-After` header (rate limiting).
  final Duration? retryAfter;
}

/// Who is signed in, as the server says (since 1.6.0): the name as it was
/// first written, and whether this person runs the server.
/// [assistants]: Claude can be connected to it (servers since M30).
typedef SyncAccount = ({String username, bool owner, bool assistants});

/// The reply to a login: the device token and the device as registered.
/// [account] is null from a server older than 1.6.0.
typedef LoginResult = ({String token, Device device, SyncAccount? account});

/// What an invite or reset link is for. A reset's [username] is whose
/// password it sets.
typedef AccountLinkInfo = ({bool invite, String? username, DateTime expiresAt});

/// A link the owner just made: the only time its [token] is known.
typedef NewAccountLink = ({String token, DateTime expiresAt});

/// A link for a new device, just made on this one.
typedef NewDeviceLink = ({int id, String token, DateTime expiresAt});

/// The device that opened a link made here, and the number it shows.
typedef AskingDevice = ({String name, DeviceType type, String code});

/// What became of a link made here; [asking] is null until someone opens it.
typedef DeviceLinkStatus = ({bool approved, AskingDevice? asking});

/// Someone with an account on the server, as its owner sees them.
typedef Person = ({
  int id,
  String username,
  bool owner,
  DateTime? lastSeenAt,
  int devices,
  bool paused,

  /// Removed: when the account is deleted for good.
  DateTime? deleteAt,
});

/// An invite nobody has used yet.
typedef Invite = ({int id, String label, DateTime expiresAt});

typedef People = ({List<Person> people, List<Invite> invites, int limit});

/// One connection of Claude, or of a local AI bot, with this account.
typedef Assistant = ({
  String id,
  bool localAi,

  /// False: it only reads.
  bool canWrite,

  /// Whether it may use the lists and the semesters too; null: an older
  /// server, which gives only the tasks and doesn't say.
  bool? canReadLists,
  bool? canReadSemesters,
  DateTime? lastUsedAt,
});

/// The connections, and the address to type into an assistant to add one.
typedef Assistants = ({String url, List<Assistant> connected});

/// A link the iPhone's Shortcut opens on arriving at a place or leaving it,
/// and when it last did.
typedef PlaceLink = ({
  String placeId,
  LocationTrigger trigger,
  DateTime? calledAt,
});

/// How the server keeps this account's records (docs/encryption.md): the
/// key's id (null: not encrypted), the key wrapped for the person's devices,
/// and how many records aren't sealed yet.
typedef EncryptionInfo = ({
  String? keyId,
  Map<String, Object?>? wrapped,
  int remaining,
});

/// One page of a pull.
typedef PullPage = ({
  List<({String type, int seq, Map<String, Object?> record})> changes,
  int nextSince,
  bool hasMore,

  /// On the last page, from servers since 1.6.0.
  List<Device>? devices,
  SyncAccount? account,

  /// How often the person started over (servers since 1.8.1).
  int? resets,

  /// The record types the server takes (servers since 1.9.0).
  List<String>? types,
});

/// A record to remove from the server: sealed in a way nobody can open.
typedef DroppedRecord = ({String type, String id, String updatedAt});

/// The account's photo space (M21): all in bytes.
typedef PhotoQuota = ({int quotaBytes, int usedBytes, int maxBytes});

/// Where to PUT a photo's bytes, with exactly these headers.
typedef PhotoUpload = ({Uri url, Map<String, String> headers});

/// The upload links of a photo and its thumbnail (null when none was asked).
typedef PhotoUploads = ({PhotoUpload photo, PhotoUpload? thumb});

/// HTTP client for the sync API (docs/sync-api.md).
class SyncApi {
  SyncApi({
    required String baseUrl,
    this.token,
    this.keyId,
    http.Client? client,
  }) : baseUri = normalizeServerUrl(baseUrl),
       _client = client ?? http.Client();

  /// The server root, e.g. `https://taskwise.vercel.app`.
  final Uri baseUri;
  final String? token;

  /// The vault this device seals records with; null: they go as they are.
  /// The server refuses what doesn't match the account (`encryption_key`).
  final String? keyId;
  final http.Client _client;

  static const timeout = Duration(seconds: 20);

  /// Max changes per push (server limit).
  static const maxPushChanges = 500;

  /// Turns what the user typed into a server root: adds `https://` when no
  /// scheme is given and drops a trailing slash or `/api/v1`.
  static Uri normalizeServerUrl(String input) {
    var text = input.trim();
    if (!text.contains('://')) text = 'https://$text';
    var uri = Uri.parse(text);
    var path = uri.path;
    if (path.endsWith('/')) path = path.substring(0, path.length - 1);
    if (path.endsWith(AppInfo.apiBasePath)) {
      path = path.substring(0, path.length - AppInfo.apiBasePath.length);
    }
    uri = uri.replace(path: path, query: null, fragment: null);
    if (!uri.hasAuthority || uri.host.isEmpty) {
      throw const FormatException('Not a server address');
    }
    return uri;
  }

  SyncApi withToken(String token) =>
      SyncApi(baseUrl: baseUri.toString(), token: token, client: _client);

  /// Checks the server and its database answer. Throws if not.
  Future<void> health() async {
    final body = await _send('GET', '/health');
    if (body['status'] != 'ok') {
      throw const SyncHttpException(503, 'not_ok', 'Server is not healthy');
    }
  }

  /// Creates the one account (needs the server's setup secret).
  Future<void> setup({
    required String setupSecret,
    required String username,
    required String password,
  }) => _send(
    'POST',
    '/auth/setup',
    body: {
      'setupSecret': setupSecret,
      'username': username,
      'password': password,
    },
  );

  Future<LoginResult> login({
    required String username,
    required String password,
    required String deviceId,
    required String deviceName,
    required DeviceType deviceType,
    String? timeZone,
    int? allDayMinutes,
  }) async {
    final body = await _send(
      'POST',
      '/auth/login',
      body: {
        'username': username,
        'password': password,
        'device': _device(
          deviceId,
          deviceName,
          deviceType,
          timeZone,
          allDayMinutes,
        ),
      },
    );
    return (
      token: body['token']! as String,
      device: Device.fromJson((body['device']! as Map).cast()),
      account: _account(body),
    );
  }

  // --------------------------------------------------- links and passwords

  /// What an invite or reset link is for. Like the next two it throws
  /// [SyncHttpException] with code `link_invalid` when the link was used,
  /// cancelled or is too old.
  Future<AccountLinkInfo> linkInfo(String linkToken) async {
    final body = await _send('POST', '/auth/link', body: {'token': linkToken});
    return (
      invite: body['kind'] == 'invite',
      username: body['username'] as String?,
      expiresAt: JsonFields.parseRequiredDateTime(body['expiresAt']),
    );
  }

  /// Makes the account an invite is for; `username_taken` if the name is.
  Future<void> acceptInvite({
    required String linkToken,
    required String username,
    required String password,
  }) => _send(
    'POST',
    '/auth/invite',
    body: {'token': linkToken, 'username': username, 'password': password},
  );

  /// Sets the password a reset link is for; returns whose it was.
  Future<String> resetPassword({
    required String linkToken,
    required String password,
    required bool signOutDevices,
  }) async =>
      (await _send(
            'POST',
            '/auth/reset',
            body: {
              'token': linkToken,
              'password': password,
              'signOutDevices': signOutDevices,
            },
          ))['username']!
          as String;

  // ------------------------------------------------------ adding a device

  /// Makes a link for a new device. `not_found`: a server from before M28.
  Future<NewDeviceLink> createDeviceLink() async {
    final body = await _send('POST', '/devices/links');
    return (
      id: body['id']! as int,
      token: body['token']! as String,
      expiresAt: JsonFields.parseRequiredDateTime(body['expiresAt']),
    );
  }

  /// Who asks with the link made here; `link_invalid` once it's too old.
  Future<DeviceLinkStatus> deviceLinkStatus(int id) async {
    final body = await _send('GET', '/devices/links/$id');
    return (
      approved: body['state'] == 'approved',
      asking: body['state'] == 'open'
          ? null
          : (
              name: body['deviceName']! as String,
              type: DeviceType.fromName(body['deviceType'] as String?),
              code: body['code']! as String,
            ),
    );
  }

  /// Lets the asking device in, and returns it.
  Future<Device> approveDeviceLink(int id) async =>
      Device.fromJson(await _send('POST', '/devices/links/$id/approve'));

  /// Refuses the asking device, or takes the link back.
  Future<void> cancelDeviceLink(int id) =>
      _send('DELETE', '/devices/links/$id');

  /// Asks the device that made the link to let this one in. The [token] is
  /// this device's sign-in from the moment it says yes.
  Future<({String token, String code})> askToJoin({
    required String linkToken,
    required String deviceId,
    required String deviceName,
    required DeviceType deviceType,
    String? timeZone,
    int? allDayMinutes,
  }) async {
    final body = await _send(
      'POST',
      '/auth/device-link',
      body: {
        'token': linkToken,
        'device': _device(
          deviceId,
          deviceName,
          deviceType,
          timeZone,
          allDayMinutes,
        ),
      },
    );
    return (token: body['token']! as String, code: body['code']! as String);
  }

  /// Whether the other device has let this one in, asked with the [token]
  /// from [askToJoin]: the sign-in, or null while it hasn't answered.
  /// `link_invalid` if it said no or the link is too old.
  Future<LoginResult?> joinResult() async {
    final body = await _send('GET', '/auth/device-link');
    if (body['state'] != 'approved') return null;
    return (
      token: token!,
      device: Device.fromJson((body['device']! as Map).cast()),
      account: _account(body),
    );
  }

  /// This device doesn't want in any more.
  Future<void> withdrawJoin() => _send('DELETE', '/auth/device-link');

  static Map<String, Object?> _device(
    String id,
    String name,
    DeviceType type,
    String? timeZone,
    int? allDayMinutes,
  ) => {
    'id': id,
    'name': name,
    'type': type.name,
    'timeZone': ?timeZone,
    'allDayMinutes': ?allDayMinutes,
  };

  /// Asks the person who runs the server for an invite; the server emails
  /// them. `invite_requests_off` when it isn't set up for that (servers
  /// from before M27 answer `unauthorized`), `email_failed` when the email
  /// couldn't be sent.
  Future<void> requestInvite({required String name, required String email}) =>
      _send(
        'POST',
        '/auth/invite-request',
        body: {'name': name, 'email': email},
      );

  /// Sets the owner's password with the server's setup secret; returns the
  /// owner's username.
  Future<String> ownerReset({
    required String setupSecret,
    required String password,
  }) async =>
      (await _send(
            'POST',
            '/auth/owner-reset',
            body: {'setupSecret': setupSecret, 'password': password},
          ))['username']!
          as String;

  /// Changes the signed-in person's password; `wrong_password` if
  /// [currentPassword] isn't it.
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
    required bool signOutOthers,
  }) => _send(
    'POST',
    '/auth/password',
    body: {
      'currentPassword': currentPassword,
      'newPassword': newPassword,
      'signOutOthers': signOutOthers,
    },
  );

  // ------------------------------------------------ people (the owner only)

  Future<People> people() async {
    final body = await _send('GET', '/people');
    DateTime? time(Object? value) =>
        value == null ? null : JsonFields.parseRequiredDateTime(value);
    return (
      people: [
        for (final p in (body['people']! as List).cast<Map<String, Object?>>())
          (
            id: p['id']! as int,
            username: p['username']! as String,
            owner: p['owner']! as bool,
            lastSeenAt: time(p['lastSeenAt']),
            devices: p['devices']! as int,
            paused: p['pausedAt'] != null,
            deleteAt: time(p['deleteAt']),
          ),
      ],
      invites: [
        for (final i in (body['invites']! as List).cast<Map<String, Object?>>())
          (
            id: i['id']! as int,
            label: i['label']! as String,
            expiresAt: JsonFields.parseRequiredDateTime(i['expiresAt']),
          ),
      ],
      limit: body['limit']! as int,
    );
  }

  static NewAccountLink _newLink(Map<String, Object?> body) => (
    token: body['token']! as String,
    expiresAt: JsonFields.parseRequiredDateTime(body['expiresAt']),
  );

  Future<NewAccountLink> createInvite(String label) async =>
      _newLink(await _send('POST', '/people/invites', body: {'label': label}));

  Future<void> cancelInvite(int id) => _send('DELETE', '/people/invites/$id');

  /// [password] is the owner's, here and in [removePerson].
  Future<NewAccountLink> createResetLink(int id, String password) async =>
      _newLink(
        await _send(
          'POST',
          '/people/$id/reset-link',
          body: {'password': password},
        ),
      );

  Future<void> setPersonPaused(int id, bool paused) =>
      _send('PATCH', '/people/$id', body: {'paused': paused});

  Future<void> removePerson(int id, String password) =>
      _send('POST', '/people/$id/remove', body: {'password': password});

  Future<void> restorePerson(int id) => _send('POST', '/people/$id/restore');

  // ------------------------------------------------- connected assistants

  Future<Assistants> assistants() async {
    final body = await _send('GET', '/assistants');
    return (
      url: body['url']! as String,
      connected: [
        for (final a
            in (body['assistants']! as List).cast<Map<String, Object?>>())
          (
            id: a['id']! as String,
            localAi: a['app'] == 'localAi',
            canWrite: a['canWrite']! as bool,
            canReadLists: a['canReadLists'] as bool?,
            canReadSemesters: a['canReadSemesters'] as bool?,
            lastUsedAt: JsonFields.parseDateTime(a['lastUsedAt']),
          ),
      ],
    );
  }

  /// Ends one connection at once.
  Future<void> disconnectAssistant(String id) =>
      _send('DELETE', '/assistants/${Uri.encodeComponent(id)}');

  // ---------------------------------------------------------------- sync

  /// Pushes up to [maxPushChanges] changes; returns `applied`/`stale` per
  /// change, in order.
  Future<List<String>> push(List<SyncChange> changes) async {
    final body = await _send(
      'POST',
      '/sync',
      body: {
        'changes': [
          for (final c in changes) {'type': c.type, 'record': c.record},
        ],
      },
    );
    return [
      for (final r in (body['results']! as List).cast<Map<String, Object?>>())
        r['status']! as String,
    ];
  }

  Future<PullPage> pull({required int since, int limit = 500}) async {
    final body = await _send(
      'GET',
      '/sync?since=$since&limit=$limit&include=account',
    );
    return (
      changes: [
        for (final c in (body['changes']! as List).cast<Map<String, Object?>>())
          (
            type: c['type']! as String,
            seq: c['seq']! as int,
            record: (c['record']! as Map).cast<String, Object?>(),
          ),
      ],
      nextSince: body['nextSince']! as int,
      hasMore: body['hasMore']! as bool,
      devices: body['devices'] == null ? null : _devices(body),
      account: _account(body),
      resets: switch (body['account']) {
        {'resets': final int resets} => resets,
        _ => null,
      },
      types: (body['types'] as List<Object?>?)?.cast<String>(),
    );
  }

  // ------------------------------------------- encryption (since 1.8.0)

  Future<EncryptionInfo> encryption() async {
    final body = await _send('GET', '/encryption');
    return (
      keyId: body['keyId'] as String?,
      wrapped: (body['wrapped'] as Map?)?.cast<String, Object?>(),
      remaining: body['remaining']! as int,
    );
  }

  /// [password] is the account's, here and below. Throws `wrong_password`,
  /// or `conflict` if encryption is on already.
  Future<void> turnOnEncryption({
    required String keyId,
    required Map<String, Object?> wrapped,
    required String password,
  }) => _send(
    'POST',
    '/encryption',
    body: {'keyId': keyId, 'wrapped': wrapped, 'password': password},
  );

  /// Stores the same key wrapped with a new encryption key and recovery code.
  Future<void> rewrapEncryption({
    required Map<String, Object?> wrapped,
    required String password,
  }) => _send(
    'PUT',
    '/encryption',
    body: {'wrapped': wrapped, 'password': password},
  );

  /// Stores records in their other form: sealed, or readable again
  /// ([plain]). Records changed since they were pulled stay as they are.
  /// With [plain], [drop] removes sealed records that don't open (servers
  /// since 1.8.1).
  Future<void> swapEncryptedRecords(
    List<SyncChange> changes, {
    required bool plain,
    List<DroppedRecord> drop = const [],
  }) => _send(
    'POST',
    '/encryption/records',
    body: {
      'changes': [
        for (final c in changes) {'type': c.type, 'record': c.record},
      ],
      'plain': plain,
      if (drop.isNotEmpty)
        'drop': [
          for (final d in drop)
            {'type': d.type, 'id': d.id, 'updatedAt': d.updatedAt},
        ],
    },
  );

  /// Throws `conflict` while any record is sealed.
  Future<void> turnOffEncryption(String password) =>
      _send('POST', '/encryption/off', body: {'password': password});

  /// Deletes the sealed records and turns encryption off.
  Future<void> resetEncryption(String password) =>
      _send('POST', '/encryption/reset', body: {'password': password});

  Future<List<Device>> devices() async =>
      _devices(await _send('GET', '/devices'));

  static List<Device> _devices(Map<String, Object?> body) => [
    for (final d in (body['devices']! as List).cast<Map<String, Object?>>())
      Device.fromJson(d),
  ];

  static SyncAccount? _account(Map<String, Object?> body) =>
      switch (body['account']) {
        {'username': final String username, 'owner': final bool owner} => (
          username: username,
          owner: owner,
          assistants: (body['account']! as Map)['assistants'] == true,
        ),
        _ => null,
      };

  Future<Device> renameDevice(String id, String name) async => Device.fromJson(
    await _send(
      'PATCH',
      '/devices/${Uri.encodeComponent(id)}',
      body: {'name': name},
    ),
  );

  /// Tells the server this device's IANA time zone (web push plans).
  Future<void> updateDeviceTimeZone(String id, String timeZone) => _send(
    'PATCH',
    '/devices/${Uri.encodeComponent(id)}',
    body: {'timeZone': timeZone},
  );

  /// Tells the server when this (web) device reminds of all-day tasks, so
  /// the devices that plan its reminders use the same time.
  Future<void> updateDeviceAllDayMinutes(String id, int minutes) => _send(
    'PATCH',
    '/devices/${Uri.encodeComponent(id)}',
    body: {'allDayMinutes': minutes},
  );

  // ------------------------------------------------------------- web push

  /// The server's VAPID public key. Throws [SyncHttpException] with code
  /// `push_not_configured` (404) when the server has no web push.
  Future<String> pushKey() async =>
      (await _send('GET', '/push/key'))['publicKey']! as String;

  Future<void> putPushSubscription({
    required String endpoint,
    required String p256dh,
    required String auth,
  }) => _send(
    'PUT',
    '/push/subscription',
    body: {
      'endpoint': endpoint,
      'keys': {'p256dh': p256dh, 'auth': auth},
    },
  );

  Future<void> deletePushSubscription(String endpoint) =>
      _send('DELETE', '/push/subscription', body: {'endpoint': endpoint});

  /// Replaces the reminders the server will push to a web device.
  Future<void> putPushPlan(String deviceId, List<PushPlanItem> items) => _send(
    'PUT',
    '/push/plan/${Uri.encodeComponent(deviceId)}',
    body: {
      'items': [for (final i in items) i.toJson()],
    },
  );

  // ----------------------------------------- place links (since 1.7.0)

  /// Replaces the reminders at places of a web device.
  Future<void> putPlacePlan(String deviceId, List<PlacePlanItem> items) =>
      _send(
        'PUT',
        '/push/places/${Uri.encodeComponent(deviceId)}',
        body: {
          'items': [for (final i in items) i.toJson()],
        },
      );

  /// This device's links for the iPhone's Shortcuts app.
  Future<List<PlaceLink>> placeLinks() async {
    final links = (await _send('GET', '/push/place-links'))['links']! as List;
    return [
      for (final link in links.cast<Map<String, Object?>>())
        (
          placeId: link['placeId']! as String,
          trigger: LocationTrigger.values.byName(link['trigger']! as String),
          calledAt: JsonFields.parseDateTime(link['calledAt']),
        ),
    ];
  }

  /// Makes this device's link for a place (its old one stops working) and
  /// returns its address, which the Shortcut opens.
  Future<String> createPlaceLink(
    String placeId,
    LocationTrigger trigger,
  ) async {
    final token =
        (await _send(
              'POST',
              '/push/place-links',
              body: {'placeId': placeId, 'trigger': trigger.name},
            ))['token']!
            as String;
    return '$baseUri${AppInfo.apiBasePath}/place/$token';
  }

  /// Makes another device the main one (only the main device may).
  Future<Device> makeMain(String id) async => Device.fromJson(
    await _send(
      'PATCH',
      '/devices/${Uri.encodeComponent(id)}',
      body: {'main': true},
    ),
  );

  /// Makes this device the main one, confirmed with the account password.
  Future<Device> claimMain(String password) async => Device.fromJson(
    await _send('POST', '/devices/claim-main', body: {'password': password}),
  );

  /// Revokes a device's token (this device too: that's signing out).
  Future<void> revokeDevice(String id) =>
      _send('DELETE', '/devices/${Uri.encodeComponent(id)}');

  // ---------------------------------------------------------------- photos

  /// The account's photo space. Throws [SyncHttpException] 404 (code
  /// `photos_not_configured`, or `not_found` before 2.0.0) when the server
  /// has no photos.
  Future<PhotoQuota> photoQuota() async {
    final json = await _send('GET', '/photos');
    return (
      quotaBytes: json['quotaBytes']! as int,
      usedBytes: json['usedBytes']! as int,
      maxBytes: json['maxBytes']! as int,
    );
  }

  /// Counts photo [id] of [size] bytes and its thumbnail of [thumbSize],
  /// and gets their upload links. The photo it [replaces] (deleted once
  /// this one is up) doesn't count against the space.
  Future<PhotoUploads> photoUpload(
    String id,
    int size, {
    int? thumbSize,
    String? replaces,
  }) async {
    final json = await _send(
      'POST',
      '/photos',
      body: {
        'id': id,
        'size': size,
        'thumbSize': ?thumbSize,
        'replaces': ?replaces,
      },
    );
    PhotoUpload link(Map<String, Object?> json) => (
      url: Uri.parse(json['url']! as String),
      headers: (json['headers']! as Map).cast<String, String>(),
    );
    return (
      photo: link(json),
      thumb: switch (json['thumb']) {
        final Map<String, Object?> thumb => link(thumb),
        _ => null,
      },
    );
  }

  /// Tells the server photo [id] (and its thumbnail) is uploaded; it then
  /// counts what's stored. Throws 409 `not_uploaded` when it isn't there.
  Future<void> photoDone(String id) =>
      _send('POST', '/photos/${Uri.encodeComponent(id)}/done');

  /// The download link of photo [id], or of its [thumb]nail.
  Future<Uri> photoDownload(String id, {bool thumb = false}) async => Uri.parse(
    (await _send(
          'GET',
          '/photos/${Uri.encodeComponent(id)}${thumb ? '?thumb=1' : ''}',
        ))['url']!
        as String,
  );

  Future<void> deletePhoto(String id) =>
      _send('DELETE', '/photos/${Uri.encodeComponent(id)}');

  /// PUTs [bytes] to the storage (no token: the link is signed).
  Future<void> putPhotoBytes(PhotoUpload upload, List<int> bytes) async {
    final request = http.Request('PUT', upload.url)
      ..bodyBytes = bytes
      ..headers.addAll({
        // The length is set from the body (a browser refuses to set it).
        for (final MapEntry(:key, :value) in upload.headers.entries)
          if (key.toLowerCase() != 'content-length') key: value,
      });
    final response = await _storageCall(() => _client.send(request));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw SyncHttpException(
        response.statusCode,
        'storage_${response.statusCode}',
        'The photo storage answered ${response.statusCode}',
      );
    }
  }

  /// GETs a photo's bytes from the storage; null when it isn't there.
  Future<Uint8List?> getPhotoBytes(Uri url) async {
    final response = await _storageCall(
      () => _client.send(http.Request('GET', url)),
    );
    if (response.statusCode == 404) return null;
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw SyncHttpException(
        response.statusCode,
        'storage_${response.statusCode}',
        'The photo storage answered ${response.statusCode}',
      );
    }
    return response.bodyBytes;
  }

  Future<http.Response> _storageCall(
    Future<http.StreamedResponse> Function() send,
  ) async {
    try {
      return await http.Response.fromStream(
        await send().timeout(const Duration(seconds: 60)),
      ).timeout(const Duration(seconds: 60));
    } on TimeoutException {
      throw const SyncNetworkException('The photo storage took too long');
    } on SocketException catch (e) {
      throw SyncNetworkException(e.message);
    } on HandshakeException catch (e) {
      throw SyncNetworkException(e.message);
    } on http.ClientException catch (e) {
      throw SyncNetworkException(e.message);
    }
  }

  void close() => _client.close();

  Future<Map<String, Object?>> _send(
    String method,
    String path, {
    Object? body,
  }) async {
    final uri = Uri.parse('$baseUri${AppInfo.apiBasePath}$path');
    final request = http.Request(method, uri);
    request.headers['accept'] = 'application/json';
    if (token case final token?) {
      request.headers['authorization'] = 'Bearer $token';
    }
    if (keyId case final keyId?) request.headers['taskwise-key'] = keyId;
    if (body != null) {
      request.headers['content-type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    final http.Response response;
    try {
      response = await http.Response.fromStream(
        await _client.send(request).timeout(timeout),
      ).timeout(timeout);
    } on TimeoutException {
      throw const SyncNetworkException('The server took too long to answer');
    } on SocketException catch (e) {
      throw SyncNetworkException(e.message);
    } on HandshakeException catch (e) {
      throw SyncNetworkException(e.message);
    } on http.ClientException catch (e) {
      throw SyncNetworkException(
        e.message,
        kind: appTarget.isWeb
            ? SyncNetworkKind.blockedOrUnreachable
            : SyncNetworkKind.unreachable,
      );
    }

    Object? json;
    try {
      json = response.body.isEmpty ? null : jsonDecode(response.body);
    } on FormatException {
      json = null;
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (json is Map<String, Object?>) return json;
      // The push endpoints answer without a body.
      if (response.statusCode == 204) return const {};
      throw SyncHttpException(
        response.statusCode,
        'bad_response',
        'Not a Taskwise server (unexpected reply)',
      );
    }
    final error = json is Map && json['error'] is Map
        ? (json['error'] as Map).cast<String, Object?>()
        : const <String, Object?>{};
    final retry = int.tryParse(response.headers['retry-after'] ?? '');
    throw SyncHttpException(
      response.statusCode,
      error['code'] as String? ??
          (response.statusCode == 404
              ? 'not_found'
              : 'http_${response.statusCode}'),
      error['message'] as String? ?? 'HTTP ${response.statusCode}',
      retryAfter: retry == null ? null : Duration(seconds: retry),
    );
  }
}
