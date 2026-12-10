import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:taskwise/data/db/app_database.dart';
import 'package:taskwise/data/repositories/list_repository.dart';
import 'package:taskwise/data/repositories/photo_repository.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import 'test_db.dart';

void main() {
  late AppDatabase db;
  late FakeClock clock;
  late ListRepository lists;
  late PhotoRepository photos;

  setUp(() {
    db = openTestDatabase();
    clock = FakeClock(DateTime.utc(2026, 12, 9, 20));
    lists = ListRepository(db, deviceId: 'dev', clock: clock.call);
    photos = PhotoRepository(db, clock: clock.call);
  });
  tearDown(() => db.close());

  Future<Map<String, (String, DateTime)>> ops() async => {
    for (final op in await db.select(db.photoOps).get())
      op.photoId: (
        op.op,
        DateTime.fromMillisecondsSinceEpoch(op.notBefore, isUtc: true),
      ),
  };

  Future<ListItem> itemWithPhoto(String photoId, {String? listId}) async {
    final list =
        listId ?? (await lists.createList('Films', ListType.films, 1)).id;
    final item = await lists.addItem(list, 'Dune');
    await lists.setPhoto(item.id, photoId);
    return (await lists.getItem(item.id))!;
  }

  test('a photo on an item is saved with it', () async {
    final item = await itemWithPhoto('p1');
    expect(item.photoId, 'p1');
    expect(await ops(), isEmpty);
  });

  test(
    'changing or removing a photo deletes the old one on the server at once',
    () async {
      final item = await itemWithPhoto('p1');
      await lists.setPhoto(item.id, 'p2');
      expect((await lists.getItem(item.id))!.photoId, 'p2');
      expect(await ops(), {'p1': ('delete', clock.current)});
      await lists.setPhoto(item.id, null);
      expect((await lists.getItem(item.id))!.photoId, isNull);
      expect((await ops())['p2'], ('delete', clock.current));
    },
  );

  test(
    'deleting an item deletes its photo 10 minutes later; Undo keeps it',
    () async {
      final item = await itemWithPhoto('p1');
      final at = await lists.deleteItem(item.id);
      expect(await ops(), {
        'p1': ('delete', at.toUtc().add(const Duration(minutes: 10))),
      });
      await lists.restoreItem(item.id, at);
      expect(await ops(), isEmpty);
      expect((await lists.getItem(item.id))!.photoId, 'p1');
    },
  );

  test(
    'Undo after the photo was deleted uploads this device\'s copy again',
    () async {
      final item = await itemWithPhoto('p1');
      await photos.store('p1', Uint8List.fromList([1, 2, 3]), sealedKey: '');
      final at = await lists.deleteItem(item.id);
      await photos.done('p1'); // The delete ran.
      await lists.restoreItem(item.id, at);
      expect((await ops())['p1']?.$1, 'upload');
    },
  );

  test(
    'Undo after the photo was deleted, without a copy here, leaves it out',
    () async {
      final item = await itemWithPhoto('p1');
      final at = await lists.deleteItem(item.id);
      await photos.done('p1');
      await lists.restoreItem(item.id, at);
      expect(await ops(), isEmpty);
    },
  );

  test(
    'deleting a list deletes its items\' photos later; Undo keeps them',
    () async {
      final list = await lists.createList('Films', ListType.films, 1);
      await itemWithPhoto('p1', listId: list.id);
      await itemWithPhoto('p2', listId: list.id);
      final at = await lists.deleteList(list.id);
      expect((await ops()).keys, unorderedEquals(['p1', 'p2']));
      await lists.restoreList(list.id, at);
      expect(await ops(), isEmpty);
    },
  );

  Future<String?> replacesOf(String id) async => (await (db.select(
    db.photoOps,
  )..where((o) => o.photoId.equals(id))).getSingleOrNull())?.replaces;

  test(
    'a new photo waiting to upload keeps the old one until it\'s up',
    () async {
      final item = await itemWithPhoto('p1');
      await photos.queue('p2', PhotoOp.upload);
      await lists.setPhoto(item.id, 'p2');
      expect(await ops(), {'p2': ('upload', clock.current)});
      expect(await replacesOf('p2'), 'p1');
      // Changed again before it was up: the newest replaces the first one,
      // and the one between goes.
      await photos.queue('p3', PhotoOp.upload);
      await lists.setPhoto(item.id, 'p3');
      expect(await replacesOf('p3'), 'p1');
      expect((await ops())['p2']?.$1, 'delete');
      // Removed before it was up: both go.
      await lists.setPhoto(item.id, null);
      expect((await ops())['p3']?.$1, 'delete');
      expect((await ops())['p1']?.$1, 'delete');
    },
  );

  test('deleting an item whose new photo waits deletes the old one too; '
      'Undo puts both back', () async {
    final item = await itemWithPhoto('p1');
    await photos.store('p2', Uint8List.fromList([1, 2, 3]));
    await photos.queue('p2', PhotoOp.upload);
    await lists.setPhoto(item.id, 'p2');
    final at = await lists.deleteItem(item.id);
    final later = at.toUtc().add(const Duration(minutes: 10));
    expect(await ops(), {'p2': ('delete', later), 'p1': ('delete', later)});
    await lists.restoreItem(item.id, at);
    expect((await ops()).keys, ['p2']);
    expect((await ops())['p2']!.$1, 'upload');
    expect(await replacesOf('p2'), 'p1');
  });

  test(
    'Undo of a delete of a photo that was never uploaded uploads it',
    () async {
      final item = await lists.addItem(
        (await lists.createList('Films', ListType.films, 1)).id,
        'Dune',
      );
      await photos.store('p1', Uint8List.fromList([1, 2, 3]));
      await photos.queue('p1', PhotoOp.upload);
      await lists.setPhoto(item.id, 'p1');
      final at = await lists.deleteItem(item.id);
      await lists.restoreItem(item.id, at);
      expect((await ops())['p1']?.$1, 'upload');
    },
  );

  group('the outbox', () {
    test('gives the due operations, then the next time one is due', () async {
      await photos.queue('a', PhotoOp.upload);
      await photos.queue(
        'b',
        PhotoOp.delete,
        notBefore: clock.current.add(const Duration(minutes: 5)),
      );
      expect((await photos.due()).map((o) => o.photoId), ['a']);
      await photos.done('a');
      expect(await photos.due(), isEmpty);
      expect(
        await photos.nextDue(),
        clock.current.add(const Duration(minutes: 5)),
      );
    });

    test('a failed operation waits longer each time', () async {
      await photos.queue('a', PhotoOp.upload);
      await photos.failed('a');
      expect(
        await photos.nextDue(),
        clock.current.add(const Duration(minutes: 1)),
      );
      await photos.failed('a');
      expect(
        await photos.nextDue(),
        clock.current.add(const Duration(minutes: 2)),
      );
      for (var i = 0; i < 20; i++) {
        await photos.failed('a');
      }
      expect(
        await photos.nextDue(),
        clock.current.add(const Duration(hours: 6)),
      );
    });

    test('a delete replaces a waiting upload of the same photo', () async {
      await photos.queue('a', PhotoOp.upload);
      await photos.queue('a', PhotoOp.delete);
      expect((await photos.due()).single.op, 'delete');
    });
  });

  test(
    'the cache keeps the bytes and how the server\'s copy is sealed',
    () async {
      await photos.store('p1', Uint8List.fromList([9, 8]), sealedKey: 'k1');
      final row = await photos.cached('p1');
      expect(row!.bytes, [9, 8]);
      expect(row.sealedKey, 'k1');
      await photos.setSealedKey('p1', '');
      expect((await photos.cached('p1'))!.sealedKey, '');
      expect(await photos.cached('nope'), isNull);
    },
  );

  test('signing in as someone else removes every synced table and the '
      'photos, not only tasks and lists', () async {
    final rawTables = [
      for (final (table, _, where) in AppDatabase.syncedTables)
        if (where == null) table,
      'photo_cache',
      'photo_ops',
    ];
    for (final table in rawTables) {
      // A row with every column that needs a value.
      final columns = await db.customSelect('PRAGMA table_info($table)').get();
      final names = [for (final c in columns) c.read<String>('name')];
      final values = [
        for (final c in columns)
          c.read<String>('type').toUpperCase().contains('INT')
              ? '0'
              : c.read<String>('type').toUpperCase().contains('BLOB')
              ? "x'01'"
              : "'x'",
      ];
      await db.customStatement(
        'INSERT INTO $table (${names.join(', ')}) VALUES (${values.join(', ')})',
      );
    }
    await db.deleteSyncedData(deviceId: 'dev');
    for (final table in rawTables) {
      final rows = await db.customSelect('SELECT * FROM $table').get();
      expect(rows, isEmpty, reason: table);
    }
  });

  test('a semester alone counts as someone\'s data', () async {
    expect(await db.hasUserData(), isFalse);
    await db.customStatement(
      "INSERT INTO semesters (id, updated_at, deleted, data) VALUES ('s', 0, 0, '{}')",
    );
    expect(await db.hasUserData(), isTrue);
  });

  test('merging into another account uploads the photos this device has '
      'again', () async {
    final item = await itemWithPhoto('p1');
    await itemWithPhoto('p2'); // Not here: nothing to upload.
    await photos.store('p1', Uint8List.fromList([1]), sealedKey: '');
    await photos.store('old', Uint8List.fromList([2]), sealedKey: '');
    await db.queueCachedPhotosForUpload();
    expect(await ops(), {'p1': ('upload', DateTime.utc(1970))});
    expect((await photos.cached('p1'))!.sealedKey, isNull);
    expect(item.photoId, 'p1');
  });
}
