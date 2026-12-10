import 'dart:math';

import 'package:drift/drift.dart';

import '../db/app_database.dart';

/// What the photo outbox can do with a photo on the server.
enum PhotoOp { upload, delete }

/// This device's photos ([PhotoCache]) and what it still has to do with
/// them on the server ([PhotoOps]). Neither is synced.
class PhotoRepository {
  PhotoRepository(this.db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AppDatabase db;
  final DateTime Function() _clock;

  /// A failed operation waits 1, 2, 4… minutes, at most this long.
  static const maxRetryWait = Duration(hours: 6);

  int get _now => _clock().millisecondsSinceEpoch;

  // -------------------------------------------------------------- cache

  Future<PhotoCacheRow?> cached(String id) => (db.select(
    db.photoCache,
  )..where((p) => p.id.equals(id))).getSingleOrNull();

  /// Keeps [bytes] (plain) for [id]. [sealedKey] is how the server's copy
  /// is sealed: the key id, '' for plain, null while unknown.
  Future<void> store(String id, Uint8List bytes, {String? sealedKey}) => db
      .into(db.photoCache)
      .insertOnConflictUpdate(
        PhotoCacheCompanion.insert(
          id: id,
          bytes: bytes,
          sealedKey: Value(sealedKey),
          usedAt: _now,
        ),
      );

  Future<void> setSealedKey(String id, String? sealedKey) =>
      (db.update(db.photoCache)..where((p) => p.id.equals(id))).write(
        PhotoCacheCompanion(sealedKey: Value(sealedKey)),
      );

  Future<List<PhotoCacheRow>> allCached() => db.select(db.photoCache).get();

  Future<void> forget(String id) =>
      (db.delete(db.photoCache)..where((p) => p.id.equals(id))).go();

  // ------------------------------------------------------------- outbox

  /// Plans [op] for [id] (replacing what was planned for it), not before
  /// [notBefore] (now when null). [replaces]: the photo [id] replaces on its
  /// item (see [PhotoOps.replaces]).
  Future<void> queue(
    String id,
    PhotoOp op, {
    DateTime? notBefore,
    String? replaces,
  }) => db
      .into(db.photoOps)
      .insertOnConflictUpdate(
        PhotoOpsCompanion.insert(
          photoId: id,
          op: op.name,
          notBefore: notBefore?.millisecondsSinceEpoch ?? _now,
          attempts: const Value(0),
          replaces: Value(replaces),
        ),
      );

  /// Sets what waiting [id] replaces.
  Future<void> setReplaces(String id, String? replaces) =>
      (db.update(db.photoOps)..where((o) => o.photoId.equals(id))).write(
        PhotoOpsCompanion(replaces: Value(replaces)),
      );

  Future<PhotoOpRow?> pending(String id) => (db.select(
    db.photoOps,
  )..where((o) => o.photoId.equals(id))).getSingleOrNull();

  /// Drops a planned delete of [id] and gives it; null when none was
  /// planned.
  Future<PhotoOpRow?> cancelDelete(String id) => db.transaction(() async {
    final op = await pending(id);
    if (op == null || op.op != PhotoOp.delete.name) return null;
    await done(id);
    return op;
  });

  /// What is due now, oldest first.
  Future<List<PhotoOpRow>> due() =>
      (db.select(db.photoOps)
            ..where((o) => o.notBefore.isSmallerOrEqualValue(_now))
            ..orderBy([(o) => OrderingTerm.asc(o.notBefore)]))
          .get();

  /// When the next planned operation is due, or null when none is.
  Future<DateTime?> nextDue() async {
    final first =
        await (db.select(db.photoOps)
              ..orderBy([(o) => OrderingTerm.asc(o.notBefore)])
              ..limit(1))
            .getSingleOrNull();
    return first == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(first.notBefore, isUtc: true);
  }

  Future<void> done(String id) =>
      (db.delete(db.photoOps)..where((o) => o.photoId.equals(id))).go();

  /// Tries [id] again later: 1, 2, 4… minutes after now.
  Future<void> failed(String id) async {
    final op = await pending(id);
    if (op == null) return;
    final wait = Duration(
      minutes: min(1 << min(op.attempts, 20), maxRetryWait.inMinutes),
    );
    await (db.update(db.photoOps)..where((o) => o.photoId.equals(id))).write(
      PhotoOpsCompanion(
        attempts: Value(op.attempts + 1),
        notBefore: Value(_now + wait.inMilliseconds),
      ),
    );
  }
}
