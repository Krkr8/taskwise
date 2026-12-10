import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:taskwise/logging/app_log.dart';
import 'package:taskwise/data/db/app_database.dart';
import 'package:taskwise/data/repositories/list_repository.dart';
import 'package:taskwise/data/repositories/photo_repository.dart';
import 'package:taskwise/encryption/vault.dart';
import 'package:taskwise/photos/photo_codec.dart';
import 'package:taskwise/photos/photo_service.dart';
import 'package:taskwise/sync/sync_api.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../data/test_db.dart';
import '../sync/fake_server.dart';

Uint8List _picture() => img.encodePng(
  img.Image(width: 1200, height: 1800)..clear(img.ColorRgb8(10, 120, 200)),
);

/// One device: its database, lists, and photo service on [server].
class _Device {
  _Device(this.server, this.clock, {this.vault, String id = 'dev1'})
    : db = openTestDatabase() {
    lists = ListRepository(db, deviceId: id, clock: clock.call);
    server.devices[id] = {'id': id, 'deleted': false};
    server.tokens['tok_$id'] = id;
    api = SyncApi(
      baseUrl: 'https://sync.test',
      token: 'tok_$id',
      keyId: vault?.keyId,
      client: server.client,
    );
    photos = PhotoService(
      lists: lists,
      context: () => online && !locked ? (api: api, vault: vault) : null,
      locked: () => locked,
      clock: clock.call,
      onProblem: problems.add,
      autoRun: false,
    );
  }

  final FakeSyncServer server;
  final FakeClock clock;
  final AppDatabase db;
  Vault? vault;
  late final ListRepository lists;
  late SyncApi api;
  late final PhotoService photos;
  bool online = true;

  /// The account is encrypted and this device hasn't got the key yet.
  bool locked = false;
  final problems = <PhotoProblem>[];

  PhotoRepository get repo => lists.photos;

  Future<ListItem> item([String title = 'Dune']) async {
    final list = await lists.createList('Films', ListType.films, 1);
    return lists.addItem(list.id, title);
  }

  /// Copies [item] to this device as a sync would.
  Future<void> receive(ListItem item) async {
    final list = TaskList(
      id: item.listId,
      name: 'Films',
      type: ListType.films,
      colorValue: 1,
      sortOrder: 0,
      updatedAt: item.updatedAt,
    );
    await lists.saveList(list);
    await lists.saveItem(item);
  }
}

void main() {
  late FakeSyncServer server;
  late FakeClock clock;
  late _Device phone;
  late Vault vault;

  setUpAll(() async {
    vault = (await createVault('a long encryption key')).vault;
  });

  setUp(() {
    server = FakeSyncServer();
    clock = FakeClock(DateTime.utc(2026, 12, 9, 20));
    phone = _Device(server, clock);
  });
  tearDown(() => phone.db.close());

  test('a picked photo is shrunk, kept here and uploaded plain', () async {
    final item = await phone.item();
    final id = await phone.photos.addPhoto(item.id, _picture());
    await phone.photos.run();
    expect((await phone.lists.getItem(item.id))!.photoId, id);
    final stored = server.photoObjects[id]!;
    expect(stored.take(2), [0xFF, 0xD8]);
    expect(img.decodeJpg(stored)!.width, photoWidth);
    final thumb = server.photoThumbs[id]!;
    expect(img.decodeJpg(thumb)!.width, thumbWidth);
    expect(server.photoSizes[id], stored.length + thumb.length);
    expect(server.photoUploaded, contains(id));
    final cached = await phone.repo.cached(id);
    expect(cached!.bytes, stored);
    expect(cached.sealedKey, '');
    expect(await phone.repo.due(), isEmpty);
  });

  test('with encryption on, only a sealed photo reaches the storage', () async {
    server.keyId = vault.keyId;
    final secret = _Device(server, clock, vault: vault, id: 'dev2');
    addTearDown(secret.db.close);
    final item = await secret.item();
    final id = await secret.photos.addPhoto(item.id, _picture());
    await secret.photos.run();
    final stored = server.photoObjects[id]!;
    expect(sealedPhotoKey(stored), vault.keyId);
    expect(stored.take(2), isNot([0xFF, 0xD8]));
    expect((await secret.repo.cached(id))!.sealedKey, vault.keyId);
    expect(
      await vault.openPhoto(id, stored),
      (await secret.repo.cached(id))!.bytes,
    );
  });

  test('another device shows it, and keeps a copy', () async {
    final item = await phone.item();
    final id = await phone.photos.addPhoto(item.id, _picture());
    await phone.photos.run();
    final laptop = _Device(server, clock, id: 'dev2');
    addTearDown(laptop.db.close);
    await laptop.receive((await phone.lists.getItem(item.id))!);
    final view = await laptop.photos.load(id);
    expect((view as PhotoReady).bytes, server.photoObjects[id]);
    server.photoObjects.clear();
    expect(await laptop.photos.load(id), isA<PhotoReady>());
  });

  test(
    'a sealed photo opens with the key, and shows a lock without it',
    () async {
      server.keyId = vault.keyId;
      final secret = _Device(server, clock, vault: vault, id: 'dev2');
      addTearDown(secret.db.close);
      final item = await secret.item();
      final id = await secret.photos.addPhoto(item.id, _picture());
      await secret.photos.run();
      final other = _Device(server, clock, vault: vault, id: 'dev3');
      addTearDown(other.db.close);
      expect(await other.photos.load(id), isA<PhotoReady>());
      final keyless = _Device(server, clock, id: 'dev4');
      addTearDown(keyless.db.close);
      expect(await keyless.photos.load(id), isA<PhotoLocked>());
      expect(await keyless.repo.cached(id), isNull);
    },
  );

  test(
    'a photo that isn\'t on the server (yet) is missing, not an error',
    () async {
      expect(await phone.photos.load('nope'), isA<PhotoMissing>());
      phone.online = false;
      expect(await phone.photos.load('nope'), isA<PhotoMissing>());
    },
  );

  test('a full photo space takes the photo off the item and says so', () async {
    server.photoQuota = 1000;
    final item = await phone.item();
    final id = await phone.photos.addPhoto(item.id, _picture());
    await phone.photos.run();
    expect(server.photoObjects, isEmpty);
    expect((await phone.lists.getItem(item.id))!.photoId, isNull);
    expect(phone.problems, [PhotoProblem.full]);
    expect((await phone.repo.pending(id))?.op, isNot('upload'));
  });

  test('offline, a photo waits; it uploads once the server answers', () async {
    final item = await phone.item();
    phone.online = false;
    final id = await phone.photos.addPhoto(item.id, _picture());
    await phone.photos.run();
    expect(await phone.repo.pending(id), isNotNull);
    phone.online = true;
    await phone.photos.run();
    expect(server.photoObjects, contains(id));
    server.photoUploadFailures = 1;
    final second = await phone.item('Arrival');
    final id2 = await phone.photos.addPhoto(second.id, _picture());
    await phone.photos.run();
    expect(server.photoObjects, isNot(contains(id2)));
    expect((await phone.repo.pending(id2))!.attempts, 1);
    clock.advance(const Duration(minutes: 2));
    await phone.photos.run();
    expect(server.photoObjects, contains(id2));
  });

  test('a server without photos keeps the work for later', () async {
    server.photoQuota = null;
    final item = await phone.item();
    final id = await phone.photos.addPhoto(item.id, _picture());
    await phone.photos.run();
    expect((await phone.repo.pending(id))!.op, 'upload');
    expect(phone.problems, isEmpty);
  });

  test(
    'a deleted item\'s photo goes from the server 10 minutes later',
    () async {
      final item = await phone.item();
      final id = await phone.photos.addPhoto(item.id, _picture());
      await phone.photos.run();
      await phone.lists.deleteItem(item.id);
      await phone.photos.run();
      expect(server.photoObjects, contains(id));
      clock.advance(const Duration(minutes: 11));
      await phone.photos.run();
      expect(server.photoObjects, isEmpty);
      expect(server.photoSizes, isEmpty);
    },
  );

  test('a server without photos isn\'t asked again every 30 seconds', () async {
    server.photoQuota = null;
    final item = await phone.item();
    final id = await phone.photos.addPhoto(item.id, _picture());
    await phone.photos.run();
    final op = (await phone.repo.pending(id))!;
    expect(op.attempts, 1);
    expect(
      await phone.repo.nextDue(),
      clock.call().toUtc().add(const Duration(minutes: 1)),
    );
  });

  test('changing the photo with the photo space nearly full keeps the new '
      'one', () async {
    final item = await phone.item();
    final first = await phone.photos.addPhoto(item.id, _picture());
    await phone.photos.run();
    server.photoQuota = server.photoSizes[first]! + 100;
    final second = await phone.photos.addPhoto(item.id, _picture());
    await phone.photos.run();
    expect(phone.problems, isEmpty);
    expect((await phone.lists.getItem(item.id))!.photoId, second);
    expect(server.photoObjects.keys, [second]);
  });

  test('turning encryption on with the photo space nearly full keeps the '
      'photo', () async {
    final item = await phone.item();
    final plain = await phone.photos.addPhoto(item.id, _picture());
    await phone.photos.run();
    server.photoQuota = server.photoSizes[plain]! + 1000;
    server.keyId = vault.keyId;
    phone.vault = vault;
    phone.api = SyncApi(
      baseUrl: 'https://sync.test',
      token: 'tok_dev1',
      keyId: vault.keyId,
      client: server.client,
    );
    await phone.photos.run();
    expect(phone.problems, isEmpty);
    final sealedId = (await phone.lists.getItem(item.id))!.photoId!;
    expect(sealedId, isNot(plain));
    expect(server.photoObjects.keys, [sealedId]);
  });

  test('another device gets only the thumbnail for a list row', () async {
    final item = await phone.item();
    final id = await phone.photos.addPhoto(item.id, _picture());
    await phone.photos.run();
    final laptop = _Device(server, clock, id: 'dev2');
    addTearDown(laptop.db.close);
    final view = await laptop.photos.loadThumb(id);
    expect(img.decodeJpg((view as PhotoReady).bytes)!.width, thumbWidth);
    expect(await laptop.repo.cached(id), isNull);
    expect(await laptop.repo.cached(photoThumbId(id)), isNotNull);
  });

  test('a photo stored without a thumbnail gets one made from it', () async {
    final item = await phone.item();
    final id = await phone.photos.addPhoto(item.id, _picture());
    await phone.photos.run();
    server.photoThumbs.clear();
    final laptop = _Device(server, clock, id: 'dev2');
    addTearDown(laptop.db.close);
    final view = await laptop.photos.loadThumb(id);
    expect(img.decodeJpg((view as PhotoReady).bytes)!.width, thumbWidth);
  });

  test('a new photo the full space refuses puts the old one back', () async {
    final item = await phone.item();
    final first = await phone.photos.addPhoto(item.id, _picture());
    await phone.photos.run();
    server.photoQuota = server.photoSizes[first]! + 100;
    // A much more detailed picture: bigger than the old one and the room.
    final noisy = img.Image(width: 600, height: 900);
    final random = Random(3);
    for (final pixel in noisy) {
      pixel.setRgb(
        random.nextInt(256),
        random.nextInt(256),
        random.nextInt(256),
      );
    }
    await phone.photos.addPhoto(item.id, img.encodePng(noisy));
    await phone.photos.run();
    expect(phone.problems, [PhotoProblem.full]);
    expect((await phone.lists.getItem(item.id))!.photoId, first);
    expect(server.photoObjects.keys, [first]);
    expect(await phone.repo.due(), isEmpty);
  });

  test('a server asked too often makes the photos wait', () async {
    server.photoRateLimited = 1;
    final item = await phone.item();
    final id = await phone.photos.addPhoto(item.id, _picture());
    await phone.photos.run();
    expect(server.photoObjects, isEmpty);
    expect((await phone.repo.pending(id))!.attempts, 1);
    clock.advance(const Duration(minutes: 2));
    await phone.photos.run();
    expect(server.photoObjects, contains(id));
  });

  test('a locked device shows a lock, not a missing photo', () async {
    phone.locked = true;
    expect(await phone.photos.load('p1'), isA<PhotoLocked>());
    expect(await phone.photos.loadThumb('p1'), isA<PhotoLocked>());
  });

  test('damaged bytes from the server never crash', () async {
    server.keyId = vault.keyId;
    final secret = _Device(server, clock, vault: vault, id: 'dev2');
    addTearDown(secret.db.close);
    final item = await secret.item();
    final id = await secret.photos.addPhoto(item.id, _picture());
    await secret.photos.run();
    final other = _Device(server, clock, vault: vault, id: 'dev3');
    addTearDown(other.db.close);
    // Sealed with this key, but cut short; a thumbnail that isn't sealed
    // and isn't a picture.
    final sealed = server.photoObjects[id]!;
    server.photoObjects[id] = sealed.sublist(0, sealed.length ~/ 2);
    server.photoThumbs[id] = Uint8List.fromList(List.filled(50, 7));
    expect(await other.photos.load(id), isA<PhotoLocked>());
    expect(await other.repo.cached(id), isNull);
    final thumb = await other.photos.loadThumb(id);
    // Not a picture: the screen shows its placeholder.
    expect(thumb, isA<PhotoReady>());
  });

  test('photo logs hold no ids, links or addresses', () async {
    await appLog.clear();
    final item = await phone.item();
    final id = await phone.photos.addPhoto(item.id, _picture());
    phone.api = SyncApi(
      baseUrl: 'https://sync.test',
      token: 'tok_dev1',
      client: MockClient(
        (_) => throw http.ClientException(
          'Failed host lookup: secret-account.r2.example',
          Uri.parse('https://secret-account.r2.example/b/$id'),
        ),
      ),
    );
    await phone.photos.run();
    expect(await phone.photos.load('nope'), isA<PhotoMissing>());
    phone.api = SyncApi(
      baseUrl: 'https://sync.test',
      token: 'tok_dev1',
      client: server.client,
    );
    server.photoUploadFailures = 1;
    clock.advance(const Duration(minutes: 2));
    await phone.photos.run();
    final log = await appLog.readAll();
    expect(log, contains('[photos]'));
    expect(log, isNot(contains(id)));
    expect(log, isNot(contains('secret-account')));
    expect(log, isNot(contains('storage.test')));
    expect(log, isNot(contains('sig=')));
  });

  test('changing the photo deletes the old one', () async {
    final item = await phone.item();
    final first = await phone.photos.addPhoto(item.id, _picture());
    await phone.photos.run();
    final second = await phone.photos.addPhoto(item.id, _picture());
    await phone.photos.run();
    expect(server.photoObjects.keys, [second]);
    expect(first, isNot(second));
    await phone.photos.removePhoto(item.id);
    await phone.photos.run();
    expect(server.photoObjects, isEmpty);
    expect((await phone.lists.getItem(item.id))!.photoId, isNull);
  });

  test('turning encryption on seals the photos this device has; '
      'turning it off opens them again', () async {
    final item = await phone.item();
    final plain = await phone.photos.addPhoto(item.id, _picture());
    await phone.photos.run();
    // Encryption is turned on: this device has the key now.
    server.keyId = vault.keyId;
    phone.vault = vault;
    phone.api = SyncApi(
      baseUrl: 'https://sync.test',
      token: 'tok_dev1',
      keyId: vault.keyId,
      client: server.client,
    );
    await phone.photos.run();
    final sealedId = (await phone.lists.getItem(item.id))!.photoId!;
    expect(sealedId, isNot(plain));
    expect(server.photoObjects.keys, [sealedId]);
    expect(sealedPhotoKey(server.photoObjects[sealedId]!), vault.keyId);
    // ... and off again.
    server.keyId = null;
    phone.vault = null;
    phone.api = SyncApi(
      baseUrl: 'https://sync.test',
      token: 'tok_dev1',
      client: server.client,
    );
    await phone.photos.run();
    final openId = (await phone.lists.getItem(item.id))!.photoId!;
    expect(server.photoObjects.keys, [openId]);
    expect(sealedPhotoKey(server.photoObjects[openId]!), isNull);
  });

  test('fetchAll downloads every photo this device doesn\'t have', () async {
    final item = await phone.item();
    final id = await phone.photos.addPhoto(item.id, _picture());
    await phone.photos.run();
    final laptop = _Device(server, clock, id: 'dev2');
    addTearDown(laptop.db.close);
    await laptop.receive((await phone.lists.getItem(item.id))!);
    await laptop.photos.fetchAll();
    expect(await laptop.repo.cached(id), isNotNull);
  });
}
