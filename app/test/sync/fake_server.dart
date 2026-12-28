import 'dart:math';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// An in-memory sync server with the same rules as `server/`
/// (docs/sync-api.md): last write wins per record, a change sequence,
/// devices with tokens. Tests use it as the engine's HTTP client.
class FakeSyncServer {
  FakeSyncServer({this.username = 'owner', this.password = 'a long password'});

  String username;

  /// Who it says signed in, if that isn't true.
  String? claimedName;
  String password;

  String setupSecret = 'the setup secret';

  /// The link that adds a device (M28), if there is one: its `id`, `token`
  /// and `madeBy`; once someone asks also `asked` (their token) and
  /// `device`; then `approved`.
  Map<String, Object?>? deviceLink;
  int _deviceLinkCount = 0;

  /// True: a server from before M28.
  bool deviceLinksMissing = false;

  /// Invite and reset links that still work: token -> kind.
  final links = <String, String>{};

  /// Names an invite can't take.
  final takenNames = <String>{};

  /// What `GET /people` lists besides the signed-in owner.
  final people = <Map<String, Object?>>[];
  final invites = <Map<String, Object?>>[];
  int _linkCount = 0;

  /// What `GET /assistants` lists; null: a server without the connector.
  List<Map<String, Object?>>? assistants;

  /// (type, id) -> (seq, record)
  final records = <(String, String), (int, Map<String, Object?>)>{};
  int seq = 0;

  /// Devices by id, with their token and revoked flag.
  final devices = <String, Map<String, Object?>>{};
  final tokens = <String, String>{}; // token -> device id
  int _tokenCount = 0;

  /// Whether the signed-in person runs the server.
  bool owner = true;

  /// True: a server from before accounts (1.5.0). It knows nothing of
  /// `include=account`, invites or people.
  bool beforeAccounts = false;

  /// Whether the server emails invite requests to its owner; null is a
  /// server from before M27.
  bool? takesInviteRequests = true;

  /// What a request fails with (status and code), and the ones that arrived.
  (int, String)? inviteRequestError;
  final List<Map<String, Object?>> inviteRequests = [];

  /// True: the owner paused this account.
  bool paused = false;

  /// The account's encryption: the key id (null: off) and the wrapped key.
  String? keyId;
  Map<String, Object?>? wrapped;

  /// How often someone started over (since 1.8.1).
  int resets = 0;

  /// Stores [record] as the server would after a push (a new seq): what a
  /// server that makes things up could do.
  void put(String type, Map<String, Object?> record) =>
      records[(type, record['id']! as String)] = (++seq, record);

  /// Runs before `POST /encryption/records` answers (to cut it short).
  void Function()? onSwap;

  /// The next `POST /encryption` is done, but its answer gets lost.
  bool loseTurnOnAnswer = false;

  /// The next login answers 500.
  bool failNextLogin = false;

  /// Set to make every request fail like a network error.
  bool offline = false;

  /// Set to make the next pull with since > 0 answer 410.
  bool requireResync = false;

  /// Runs while a push is being handled, before the reply (to simulate
  /// edits made on the device during a push).
  Future<void> Function()? onPush;

  /// False: the push endpoints answer 404 `push_not_configured`.
  bool pushConfigured = true;

  /// True: a server from before web reminders (404 `not_found` for every
  /// push endpoint).
  bool pushMissing = false;

  /// Plan uploads for these device ids answer 404 `not_found`.
  final pushPlanNotFound = <String>{};

  /// Uploaded push plans by web device id, and how many uploads were made.
  final pushPlans = <String, List<Map<String, Object?>>>{};
  int pushPlanUploads = 0;

  /// True: a server before 1.7.0 (no place links).
  bool placesMissing = false;

  /// Web devices whose place uploads get a 404, and failing uploads to come.
  final placePlanNotFound = <String>{};
  int placePlanFailures = 0;

  /// Uploaded reminders at places by web device id, and how many uploads
  /// were made.
  final placePlans = <String, List<Map<String, Object?>>>{};
  int placePlanUploads = 0;

  /// Place links made, as `device|place|trigger`, with their last call.
  final placeLinks = <String, DateTime?>{};
  int placeLinksMade = 0;

  /// Push subscription endpoints by device id.
  final subscriptions = <String, Set<String>>{};

  /// The next this many plan uploads answer 500.
  int pushPlanFailures = 0;

  /// Every record type, as a 1.10.0 server takes them (a 1.9.0 server
  /// takes the first 13).
  static const allTypes = [
    'task',
    'subtask',
    'category',
    'tag',
    'taskTag',
    'reminder',
    'place',
    'setting',
    'taskTargetDevice',
    'list',
    'listItem',
    'listPart',
    'watchLog',
    'semester',
    'subject',
    'classMark',
    'lecture',
    'gradeItem',
  ];

  /// The record types the server takes; null: a server before 1.9.0, which
  /// doesn't say and refuses the list types.
  List<String>? types = allTypes;

  /// Photo storage (M21): the quota in bytes, or null for a server without
  /// photos (404 `photos_not_configured`).
  int? photoQuota = 250 * 1024 * 1024;

  /// Photos counted on the server (id → size of the photo and its
  /// thumbnail), the ones whose upload was confirmed, and the bytes in
  /// storage (photos and thumbnails apart).
  final photoSizes = <String, int>{};
  final photoUploaded = <String>{};
  final photoObjects = <String, Uint8List>{};
  final photoThumbs = <String, Uint8List>{};
  final _photoLengths = <String, int>{};

  /// The next this many uploads to the storage fail.
  int photoUploadFailures = 0;

  /// The next this many photo link requests answer 429 `rate_limited`.
  int photoRateLimited = 0;

  /// Requests seen, as "METHOD /path".
  final requests = <String>[];

  late final http.Client client = MockClient(_handle);

  Future<http.Response> _handle(http.Request request) async {
    if (offline) throw http.ClientException('offline');
    if (request.url.host == 'storage.test') return _storage(request);
    final path = request.url.path.replaceFirst('/api/v1', '');
    requests.add('${request.method} $path');
    final body = request.bodyBytes.isEmpty
        ? null
        : jsonDecode(request.body) as Map<String, Object?>;

    if (path == '/health') return _json({'status': 'ok', 'apiVersion': 1});
    if (path == '/auth/login') {
      if (failNextLogin) {
        failNextLogin = false;
        return _error(500, 'internal');
      }
      if ((body!['username']! as String).trim().toLowerCase() !=
              username.toLowerCase() ||
          body['password'] != password) {
        return _error(401, 'unauthorized');
      }
      final device = (body['device']! as Map).cast<String, Object?>();
      final token = 'tw_${_tokenCount++}';
      _register(device, token);
      return _json({
        'token': token,
        'device': devices[device['id']],
        if (!beforeAccounts) 'account': _account,
      });
    }

    if (!beforeAccounts) {
      if (_accountLink(path, body) case final response?) return response;
    }

    final auth = request.headers['authorization']?.replaceFirst('Bearer ', '');
    if (path == '/auth/device-link' && !deviceLinksMissing) {
      return _askDeviceLink(request.method, body, auth);
    }
    final deviceId = tokens[auth];
    if (deviceId == null || devices[deviceId]?['deleted'] == true) {
      return _error(401, 'unauthorized');
    }
    if (paused) return _error(403, 'account_paused');

    final key = request.headers['taskwise-key'];
    final gated =
        path == '/sync' ||
        path.startsWith('/push/plan/') ||
        path.startsWith('/push/places/');
    if (gated && key != keyId) return _error(409, 'encryption_key');
    if (path.startsWith('/encryption')) {
      return _encryption(request.method, path, body, key);
    }

    if (path == '/sync' && request.method == 'POST') {
      await onPush?.call();
      if (key != keyId) return _error(409, 'encryption_key');
      for (final change in body!['changes']! as List) {
        final type = (change as Map)['type'];
        if (!(types ?? allTypes.take(9)).contains(type)) {
          return _error(400, 'bad_request');
        }
      }
      for (final change in body['changes']! as List) {
        _checkForm((change as Map)['record'] as Map, sealed: keyId != null);
      }
      final results = <Map<String, Object?>>[];
      for (final change
          in (body['changes']! as List).cast<Map<String, Object?>>()) {
        final type = change['type']! as String;
        final record = {
          ...(change['record']! as Map).cast<String, Object?>(),
          'updatedByDevice': deviceId,
        };
        final key = (type, record['id']! as String);
        final current = records[key]?.$2;
        seq++;
        final wins = current == null || _compare(record, current) > 0;
        if (wins) records[key] = (seq, record);
        results.add({
          'type': type,
          'id': key.$2,
          'status': wins ? 'applied' : 'stale',
        });
      }
      return _json({'results': results, 'seq': seq});
    }
    if (path == '/sync' && request.method == 'GET') {
      final since = int.parse(request.url.queryParameters['since'] ?? '0');
      final limit = int.parse(request.url.queryParameters['limit'] ?? '500');
      if (requireResync && since > 0) {
        requireResync = false;
        return _error(410, 'resync_required');
      }
      final changes = [
        for (final MapEntry(key: (type, _), value: (s, record))
            in records.entries)
          if (s > since) {'type': type, 'seq': s, 'record': record},
      ]..sort((a, b) => (a['seq']! as int).compareTo(b['seq']! as int));
      final page = changes.take(limit).toList();
      return _json({
        'changes': page,
        'nextSince': page.isEmpty ? since : page.last['seq'],
        'hasMore': changes.length > limit,
        if (!beforeAccounts &&
            request.url.queryParameters['include'] == 'account' &&
            changes.length <= limit) ...{
          'devices': devices.values.toList(),
          'account': _account,
          'types': ?types,
        },
      });
    }
    if (path.startsWith('/push/')) {
      if (pushMissing) return _error(404, 'not_found');
      if (!pushConfigured) return _error(404, 'push_not_configured');
      if (path.startsWith('/push/plan/') && request.method == 'PUT') {
        if (pushPlanFailures > 0) {
          pushPlanFailures--;
          return _error(500, 'internal');
        }
        final id = Uri.decodeComponent(path.substring('/push/plan/'.length));
        final target = devices[id];
        if (pushPlanNotFound.contains(id) ||
            target == null ||
            target['type'] != 'web' ||
            target['deleted'] == true) {
          return _error(404, 'not_found');
        }
        pushPlans[id] = (body!['items']! as List).cast<Map<String, Object?>>();
        pushPlanUploads++;
        return http.Response('', 204);
      }
      if (path == '/push/key') return _json({'publicKey': 'test-key'});
      if (path.startsWith('/push/places/') && !placesMissing) {
        if (placePlanFailures > 0) {
          placePlanFailures--;
          return _error(500, 'internal');
        }
        final id = Uri.decodeComponent(path.substring('/push/places/'.length));
        if (placePlanNotFound.contains(id)) return _error(404, 'not_found');
        placePlans[id] = (body!['items']! as List).cast<Map<String, Object?>>();
        placePlanUploads++;
        return http.Response('', 204);
      }
      if (path == '/push/place-links' && !placesMissing) {
        if (request.method == 'POST') {
          placeLinks['$deviceId|${body!['placeId']}|${body['trigger']}'] = null;
          return _json({'token': 'tw_place${++placeLinksMade}'}, 201);
        }
        return _json({
          'links': [
            for (final MapEntry(:key, :value) in placeLinks.entries)
              if (key.split('|') case [final id, final place, final trigger]
                  when id == deviceId)
                {
                  'placeId': place,
                  'trigger': trigger,
                  'calledAt': value?.toUtc().toIso8601String(),
                },
          ],
        });
      }
      if (path == '/push/subscription') {
        final endpoint = body!['endpoint']! as String;
        final mine = subscriptions.putIfAbsent(deviceId, () => {});
        request.method == 'PUT' ? mine.add(endpoint) : mine.remove(endpoint);
        devices[deviceId]!['pushEnabled'] = mine.isNotEmpty;
        return http.Response('', 204);
      }
      return _error(404, 'not_found');
    }
    if (path == '/auth/password' && !beforeAccounts) {
      if (body!['currentPassword'] != password) {
        return _error(403, 'wrong_password');
      }
      password = body['newPassword']! as String;
      if (body['signOutOthers'] == true) {
        for (final d in devices.values) {
          if (d['id'] != deviceId) d['deleted'] = true;
        }
      }
      return _json({});
    }
    if (path.startsWith('/people') && !beforeAccounts) {
      if (!owner) return _error(403, 'owner_only');
      return _people(request.method, path, body);
    }
    if (path.startsWith('/assistants')) {
      final connected = assistants;
      if (connected == null) return _error(404, 'assistants_off');
      if (request.method == 'DELETE') {
        final id = path.substring('/assistants/'.length);
        connected.removeWhere((a) => a['id'] == id);
        return _json({});
      }
      return _json({'url': 'https://my.example/mcp', 'assistants': connected});
    }
    if (path == '/photos' || path.startsWith('/photos/')) {
      return _photos(
        request.method,
        path,
        body,
        request.headers['taskwise-key'],
        thumb: request.url.queryParameters['thumb'] == '1',
      );
    }
    if (path == '/devices') return _json({'devices': devices.values.toList()});
    final me = devices[deviceId]!;
    if (path.startsWith('/devices/links')) {
      if (deviceLinksMissing) return _error(404, 'not_found');
      return _deviceLinks(request.method, path, deviceId);
    }
    if (path == '/devices/claim-main') {
      if (body!['password'] != password) return _error(403, 'wrong_password');
      for (final d in devices.values) {
        d['main'] = false;
      }
      me['main'] = true;
      return _json(me);
    }
    if (path.startsWith('/devices/')) {
      final id = Uri.decodeComponent(path.substring('/devices/'.length));
      final device = devices[id];
      if (device == null) return _error(404, 'not_found');
      final isMain = me['main'] == true;
      if (id != deviceId && !isMain) return _error(403, 'forbidden');
      if (request.method == 'PATCH') {
        if (body!['name'] case final String name) device['name'] = name;
        if (body['timeZone'] case final String zone) device['timeZone'] = zone;
        if (body['allDayMinutes'] case final int minutes) {
          device['allDayMinutes'] = minutes;
        }
        if (body['main'] == true) {
          if (!isMain) return _error(403, 'forbidden');
          for (final d in devices.values) {
            d['main'] = false;
          }
          device['main'] = true;
        }
      }
      if (request.method == 'DELETE') {
        device['deleted'] = true;
        device['main'] = false;
      }
      return _json(device);
    }
    return _error(404, 'not_found');
  }

  http.Response _photos(
    String method,
    String path,
    Map<String, Object?>? body,
    String? key, {
    bool thumb = false,
  }) {
    final quota = photoQuota;
    if (quota == null) return _error(404, 'photos_not_configured');
    int used() => photoSizes.values.fold(0, (a, b) => a + b);
    if (path == '/photos' && method == 'GET') {
      return _json({
        'quotaBytes': quota,
        'usedBytes': used(),
        'maxBytes': 1024 * 1024,
      });
    }
    if (method != 'DELETE' && photoRateLimited > 0) {
      photoRateLimited--;
      return _error(429, 'rate_limited');
    }
    if (path == '/photos' && method == 'POST') {
      if (key != keyId) return _error(409, 'encryption_key');
      final id = body!['id']! as String;
      final size = body['size']! as int;
      final thumbSize = body['thumbSize'] as int?;
      final replaces = body['replaces'] as String?;
      if (size > 1024 * 1024) return _error(413, 'photo_too_large');
      final counted = size + (thumbSize ?? 0);
      final others =
          used() -
          (photoSizes[id] ?? 0) -
          (replaces == null || replaces == id ? 0 : photoSizes[replaces] ?? 0);
      if (others + counted > quota) return _error(409, 'quota_full');
      photoSizes[id] = max(photoSizes[id] ?? 0, counted);
      photoUploaded.remove(id);
      _photoLengths[id] = size;
      if (thumbSize != null) _photoLengths['$id.t'] = thumbSize;
      Map<String, Object?> link(String name, int length) => {
        'url': 'https://storage.test/b/$name?sig=put',
        'headers': {
          'content-length': '$length',
          'content-type': 'application/octet-stream',
        },
      };
      return _json({
        ...link(id, size),
        if (thumbSize != null) 'thumb': link('$id.t', thumbSize),
        'expiresAt': '2099-01-01T00:00:00.000Z',
      }, 201);
    }
    if (path.endsWith('/done') && method == 'POST') {
      final id = path.substring('/photos/'.length, path.length - 5);
      if (!photoSizes.containsKey(id)) return _error(404, 'not_found');
      final photo = photoObjects[id];
      if (photo == null) return _error(409, 'not_uploaded');
      photoSizes[id] = photo.length + (photoThumbs[id]?.length ?? 0);
      photoUploaded.add(id);
      return _json({'size': photoSizes[id]});
    }
    final id = path.substring('/photos/'.length);
    if (method == 'GET') {
      if (key != keyId) return _error(409, 'encryption_key');
      if (!photoUploaded.contains(id)) return _error(404, 'not_found');
      return _json({
        'url': 'https://storage.test/b/$id${thumb ? '.t' : ''}?sig=get',
        'expiresAt': '2099-01-01T00:00:00.000Z',
      });
    }
    photoSizes.remove(id);
    photoUploaded.remove(id);
    photoObjects.remove(id);
    photoThumbs.remove(id);
    return http.Response('', 204);
  }

  http.Response _storage(http.Request request) {
    final name = request.url.pathSegments.last;
    final isThumb = name.endsWith('.t');
    final id = isThumb ? name.substring(0, name.length - 2) : name;
    final objects = isThumb ? photoThumbs : photoObjects;
    if (request.headers.containsKey('authorization')) {
      return http.Response('<Error>two auths</Error>', 400);
    }
    if (request.method == 'PUT') {
      if (photoUploadFailures > 0) {
        photoUploadFailures--;
        return http.Response('<Error>down</Error>', 500);
      }
      // The length and type are signed.
      if (request.bodyBytes.length != _photoLengths[name] ||
          request.headers['content-type'] != 'application/octet-stream') {
        return http.Response('<Error>signature</Error>', 403);
      }
      objects[id] = Uint8List.fromList(request.bodyBytes);
      return http.Response('', 200);
    }
    final bytes = objects[id];
    return bytes == null
        ? http.Response('<Error>NoSuchKey</Error>', 404)
        : http.Response.bytes(bytes, 200);
  }

  void _register(Map<String, Object?> device, String token) {
    tokens.removeWhere((_, id) => id == device['id']);
    tokens[token] = device['id']! as String;
    final hasMain = devices.values.any(
      (d) => d['main'] == true && d['deleted'] != true,
    );
    final existing = devices[device['id']];
    devices[device['id']! as String] = {
      ...device,
      'main': (existing?['main'] ?? false) == true || !hasMain,
      'lastSeenAt': '2026-11-02T10:00:00.000Z',
      'updatedAt': '2026-11-02T10:00:00.000Z',
      'deleted': false,
      'updatedByDevice': null,
    };
  }

  static const _soon = '2026-11-02T10:10:00.000Z';

  /// Another device opens the link made here; the number it shows is 0427.
  void askWithDeviceLink({String name = 'Pixel', String type = 'android'}) {
    deviceLink!.addAll({
      'asked': 'tw_waiting_0123456789',
      'device': <String, Object?>{'id': 'new-one', 'name': name, 'type': type},
    });
  }

  /// The device that made the link says yes.
  void approveDeviceLink() {
    final link = deviceLink!;
    _register(
      (link['device']! as Map).cast<String, Object?>(),
      link['asked']! as String,
    );
    link['approved'] = true;
  }

  /// `/auth/device-link`: the new device's side.
  http.Response _askDeviceLink(
    String method,
    Map<String, Object?>? body,
    String? auth,
  ) {
    final link = deviceLink;
    if (method == 'POST') {
      final device = (body!['device']! as Map).cast<String, Object?>();
      if (link == null ||
          link['token'] != body['token'] ||
          link['asked'] != null) {
        return _error(404, 'link_invalid');
      }
      if (link['madeBy'] == device['id']) return _error(409, 'conflict');
      link.addAll({'asked': 'tw_waiting_0123456789', 'device': device});
      return _json({
        'token': link['asked'],
        'code': '0427',
        'expiresAt': _soon,
      });
    }
    if (method == 'DELETE') {
      if (link?['asked'] == auth) deviceLink = null;
      return _json({});
    }
    if (link == null || link['asked'] != auth) {
      return _error(404, 'link_invalid');
    }
    if (link['approved'] != true) return _json({'state': 'waiting'});
    return _json({
      'state': 'approved',
      'device': devices[(link['device']! as Map)['id']],
      'account': _account,
    });
  }

  /// `/devices/links`: the side of the device that is signed in.
  http.Response _deviceLinks(String method, String path, String deviceId) {
    if (path == '/devices/links') {
      final made = deviceLink = {
        'id': ++_deviceLinkCount,
        'token': 'tw_device_link_0123456789_$_deviceLinkCount',
        'madeBy': deviceId,
      };
      return _json({...made, 'expiresAt': _soon}, 201);
    }
    final parts = path.split('/');
    final link = deviceLink;
    if (link == null ||
        '${link['id']}' != parts[3] ||
        link['madeBy'] != deviceId) {
      return method == 'DELETE' ? _json({}) : _error(404, 'link_invalid');
    }
    if (method == 'DELETE') {
      if (link['approved'] != true) deviceLink = null;
      return _json({});
    }
    final device = link['device'] as Map<String, Object?>?;
    if (method == 'POST') {
      if (device == null) return _error(404, 'link_invalid');
      approveDeviceLink();
      return _json(devices[device['id']]!);
    }
    return _json({
      'state': switch (device) {
        null => 'open',
        _ => link['approved'] == true ? 'approved' : 'asking',
      },
      'expiresAt': _soon,
      if (device != null) ...{
        'code': '0427',
        'deviceName': device['name'],
        'deviceType': device['type'],
      },
    });
  }

  /// The endpoints of people who aren't signed in.
  http.Response? _accountLink(String path, Map<String, Object?>? body) {
    final token = body?['token'] as String?;
    switch (path) {
      case '/auth/link':
        final kind = links[token];
        if (kind == null) return _error(404, 'link_invalid');
        return _json({
          'kind': kind,
          if (kind == 'reset') 'username': username,
          'expiresAt': '2026-11-09T10:00:00.000Z',
        });
      case '/auth/invite':
        if (links[token] != 'invite') return _error(404, 'link_invalid');
        final name = body!['username']! as String;
        if (takenNames.contains(name)) return _error(409, 'username_taken');
        links.remove(token);
        username = name;
        password = body['password']! as String;
        return _json({'username': name}, 201);
      case '/auth/reset':
        if (links[token] != 'reset') return _error(404, 'link_invalid');
        links.remove(token);
        password = body!['password']! as String;
        if (body['signOutDevices'] == true) {
          for (final d in devices.values) {
            d['deleted'] = true;
          }
        }
        return _json({'username': username});
      case '/auth/invite-request' when takesInviteRequests != null:
        if (!takesInviteRequests!) return _error(404, 'invite_requests_off');
        if (inviteRequestError case (final status, final code)?) {
          return _error(status, code);
        }
        inviteRequests.add(body!);
        return _json({}, 202);
      case '/auth/owner-reset':
        if (body!['setupSecret'] != setupSecret) {
          return _error(403, 'forbidden');
        }
        password = body['password']! as String;
        return _json({'username': username});
      default:
        return null;
    }
  }

  http.Response _people(
    String method,
    String path,
    Map<String, Object?>? body,
  ) {
    http.Response newLink(String kind, [int? id]) {
      final token = '${kind}_token_0123456789_${_linkCount++}';
      links[token] = kind;
      return _json({
        'id': id ?? _linkCount,
        'token': token,
        'expiresAt': '2026-11-09T10:00:00.000Z',
      }, 201);
    }

    if (path == '/people') {
      return _json({
        'people': [
          {
            'id': 1,
            'username': username,
            'owner': true,
            'createdAt': '2026-10-01T10:00:00.000Z',
            'lastSeenAt': '2026-11-02T08:59:30.000Z',
            'devices': 1,
            'pausedAt': null,
            'deleteAt': null,
          },
          ...people,
        ],
        'invites': invites,
        'limit': 20,
      });
    }
    if (path == '/people/invites') {
      final response = newLink('invite');
      invites.add({
        'id': _linkCount,
        'label': body!['label'],
        'expiresAt': '2026-11-09T10:00:00.000Z',
      });
      return response;
    }
    final parts = path.split('/').skip(2).toList();
    if (parts.first == 'invites') {
      invites.removeWhere((i) => '${i['id']}' == parts[1]);
      return _json({});
    }
    final person = people.where((p) => '${p['id']}' == parts.first).firstOrNull;
    if (person == null) return _error(404, 'not_found');
    switch (parts.elementAtOrNull(1)) {
      case null:
        person['pausedAt'] = body!['paused'] == true
            ? '2026-11-02T09:00:00.000Z'
            : null;
      case 'restore':
        person['deleteAt'] = null;
      case 'remove' || 'reset-link' when body!['password'] != password:
        return _error(403, 'wrong_password');
      case 'remove':
        person
          ..['deleteAt'] = '2026-12-02T09:00:00.000Z'
          ..['devices'] = 0;
      case 'reset-link':
        return newLink('reset');
    }
    return _json({});
  }

  Map<String, Object?> get _account => {
    'username': claimedName ?? username,
    'owner': owner,
    'encryption': keyId,
    'resets': resets,
    if (assistants != null) 'assistants': true,
  };

  static void _checkForm(Map<Object?, Object?> record, {required bool sealed}) {
    const fields = [
      'id',
      'updatedAt',
      'deleted',
      'updatedByDevice',
      'taskId',
      'enc',
    ];
    if (sealed
        ? !record.containsKey('enc') || !record.keys.every(fields.contains)
        : record.containsKey('enc')) {
      throw StateError('A record in the wrong form: $record');
    }
  }

  int _remaining({required bool sealed}) => [
    for (final (_, record) in records.values)
      if (record.containsKey('enc') == sealed) record,
  ].length;

  http.Response _encryption(
    String method,
    String path,
    Map<String, Object?>? body,
    String? key,
  ) {
    http.Response info() => _json({
      'keyId': keyId,
      'wrapped': wrapped,
      'remaining': keyId == null ? 0 : _remaining(sealed: false),
    });
    if (path == '/encryption' && method == 'GET') return info();
    if (path == '/encryption/records') {
      if (keyId == null || key != keyId) return _error(409, 'encryption_key');
      onSwap?.call();
      final plain = body!['plain']! as bool;
      for (final change
          in (body['changes']! as List).cast<Map<String, Object?>>()) {
        final record = (change['record']! as Map).cast<String, Object?>();
        _checkForm(record, sealed: !plain);
        final at = (change['type']! as String, record['id']! as String);
        final (seq, current) = records[at] ?? (0, const <String, Object?>{});
        if ([
          'updatedAt',
          'deleted',
          'updatedByDevice',
        ].every((f) => current[f] == record[f])) {
          records[at] = (seq, record);
        }
      }
      for (final drop
          in (body['drop'] as List? ?? const []).cast<Map<String, Object?>>()) {
        if (!plain) return _error(400, 'bad_request');
        final at = (drop['type']! as String, drop['id']! as String);
        final current = records[at]?.$2;
        if (current != null &&
            current.containsKey('enc') &&
            current['updatedAt'] == drop['updatedAt']) {
          records.remove(at);
        }
      }
      return _json({'remaining': _remaining(sealed: plain)});
    }
    if (body!['password'] != password) return _error(403, 'wrong_password');
    switch ((method, path)) {
      case ('POST', '/encryption'):
        if (keyId != null) return _error(409, 'conflict');
        keyId = body['keyId']! as String;
        wrapped = (body['wrapped']! as Map).cast();
        pushPlans.clear();
        placePlans.clear();
        if (loseTurnOnAnswer) {
          loseTurnOnAnswer = false;
          throw http.ClientException('connection lost');
        }
        return info();
      case ('PUT', '/encryption'):
        if (keyId == null || key != keyId) return _error(409, 'encryption_key');
        wrapped = (body['wrapped']! as Map).cast();
        return _json({});
      case ('POST', '/encryption/off'):
        if (keyId == null || key != keyId) return _error(409, 'encryption_key');
        if (_remaining(sealed: true) > 0) return _error(409, 'conflict');
        keyId = null;
        wrapped = null;
        for (final at in [...records.keys]) {
          final (seq, record) = records[at]!;
          records[at] = (seq, {...record}..remove('encCopy'));
        }
        return _json({});
      case ('POST', '/encryption/reset'):
        if (keyId == null) return _error(409, 'conflict');
        records.removeWhere((_, r) => r.$2.containsKey('enc'));
        resets++;
        keyId = null;
        wrapped = null;
        return _json({});
    }
    return _error(404, 'not_found');
  }

  static int _compare(Map<String, Object?> a, Map<String, Object?> b) {
    final byTime = DateTime.parse(a['updatedAt']! as String)
        .compareTo(DateTime.parse(b['updatedAt']! as String));
    if (byTime != 0) return byTime;
    return (a['updatedByDevice'] as String? ?? '').compareTo(
      b['updatedByDevice'] as String? ?? '',
    );
  }

  /// The stored record of [type] with [id].
  Map<String, Object?>? record(String type, String id) =>
      records[(type, id)]?.$2;

  static http.Response _json(Object body, [int status = 200]) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json'},
  );

  static http.Response _error(int status, String code) => _json({
    'error': {'code': code, 'message': code},
  }, status);
}
