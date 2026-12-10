import 'dart:async';
import 'dart:typed_data';

import 'package:uuid/uuid.dart';

import '../data/repositories/list_repository.dart';
import '../data/repositories/photo_repository.dart';
import '../encryption/vault.dart';
import '../logging/app_log.dart';
import '../sync/sync_api.dart';
import 'photo_codec.dart';

/// What the photo service needs from the sync: the signed-in API and the
/// key, when the account is encrypted. Null while signed out or locked.
typedef PhotoContext = ({SyncApi api, Vault? vault});

/// A photo, as a screen can show it.
sealed class PhotoView {
  const PhotoView();
}

final class PhotoReady extends PhotoView {
  const PhotoReady(this.bytes);
  final Uint8List bytes;
}

/// Not on the server (yet), or the server can't be reached now.
final class PhotoMissing extends PhotoView {
  const PhotoMissing();
}

/// Sealed with a key this device doesn't have.
final class PhotoLocked extends PhotoView {
  const PhotoLocked();
}

/// Why a photo was taken off its item.
enum PhotoProblem { full, tooLarge }

/// Adds and removes item photos, uploads and deletes them on the server
/// (the outbox in [PhotoRepository]), shows them, and re-uploads the ones
/// this device has when the account's encryption changed.
class PhotoService {
  PhotoService({
    required this.lists,
    required this.context,
    DateTime Function()? clock,
    this.onProblem,
    this.autoRun = true,
  }) : _clock = clock ?? DateTime.now;

  final ListRepository lists;

  /// The signed-in API and key, asked anew for every run.
  final PhotoContext? Function() context;
  final DateTime Function() _clock;

  /// Called when the server refuses a photo.
  final void Function(PhotoProblem)? onProblem;

  /// Runs the outbox by itself after a change and when work is due.
  final bool autoRun;

  static const _uuid = Uuid();

  PhotoRepository get _repo => lists.photos;

  Future<void>? _running;
  bool _again = false;
  Timer? _timer;
  bool _disposed = false;

  void dispose() {
    _disposed = true;
    _timer?.cancel();
  }

  /// Shrinks [picked] (any picture file), keeps it and makes it [itemId]'s
  /// photo; it's uploaded when the server can be reached. Throws
  /// [PhotoFormatException] for a file that isn't a picture.
  Future<String> addPhoto(String itemId, Uint8List picked) async {
    final bytes = await shrinkPhoto(picked);
    final id = _uuid.v7();
    await lists.db.transaction(() async {
      await _repo.store(id, bytes);
      await _repo.queue(id, PhotoOp.upload);
      await lists.setPhoto(itemId, id);
    });
    _changed();
    return id;
  }

  Future<void> removePhoto(String itemId) async {
    await lists.setPhoto(itemId, null);
    _changed();
  }

  /// [id] from this device's copy, else from the server (and kept).
  Future<PhotoView> load(String id) async {
    final cached = await _repo.cached(id);
    if (cached != null) return PhotoReady(cached.bytes);
    final context = this.context();
    if (context == null) return const PhotoMissing();
    final Uint8List? bytes;
    try {
      bytes = await context.api.getPhotoBytes(
        await context.api.photoDownload(id),
      );
    } on SyncApiException catch (e) {
      appLog.info('photos', 'Could not download a photo: ${e.message}');
      return const PhotoMissing();
    }
    if (bytes == null) return const PhotoMissing();
    final key = sealedPhotoKey(bytes);
    if (key == null) {
      await _repo.store(id, bytes, sealedKey: '');
      return PhotoReady(bytes);
    }
    final vault = context.vault;
    if (vault == null || vault.keyId != key) return const PhotoLocked();
    try {
      final plain = await vault.openPhoto(id, bytes);
      await _repo.store(id, plain, sealedKey: key);
      return PhotoReady(plain);
    } on VaultException {
      return const PhotoLocked();
    }
  }

  /// Downloads every item's photo this device doesn't have (before the
  /// account's encryption changes, so that [run] can re-upload them all).
  Future<void> fetchAll() async {
    for (final item in await lists.itemsWithPhotos()) {
      if (await _repo.cached(item.photoId!) == null) await load(item.photoId!);
    }
  }

  /// Does what's due in the outbox, then re-uploads photos whose server
  /// copy doesn't match the account's encryption.
  Future<void> run() {
    if (_running case final running?) {
      _again = true;
      return running;
    }
    return _running = _loop().whenComplete(() => _running = null);
  }

  Future<void> _loop() async {
    do {
      _again = false;
      await _runOnce();
    } while (_again && !_disposed);
    await _plan();
  }

  Future<void> _runOnce() async {
    final context = this.context();
    if (context == null || _disposed) return;
    if (!await _process(context)) return;
    if (await _matchEncryption(context)) await _process(context);
  }

  /// False when the server can't take photos now (offline, no photos).
  Future<bool> _process(PhotoContext context) async {
    // Deletes first: they make room for a changed or re-sealed photo when
    // the photo space is nearly full.
    final all = await _repo.due();
    final due = [
      ...all.where((op) => op.op != PhotoOp.upload.name),
      ...all.where((op) => op.op == PhotoOp.upload.name),
    ];
    for (final op in due) {
      if (_disposed) return false;
      try {
        if (op.op == PhotoOp.upload.name) {
          await _upload(context, op.photoId);
        } else {
          await context.api.deletePhoto(op.photoId);
          await _repo.done(op.photoId);
        }
      } on SyncNetworkException catch (e) {
        appLog.info('photos', 'Photo ${op.op} waits: ${e.message}');
        await _repo.failed(op.photoId);
        return false;
      } on SyncHttpException catch (e) {
        switch (e.code) {
          case 'photos_not_configured' || 'not_found' when e.status == 404:
            // No photos on this server (now): ask again later, not every
            // 30 seconds.
            for (final waiting in due) {
              await _repo.failed(waiting.photoId);
            }
            return false;
          case 'encryption_key':
            return false; // The next sync learns the new key.
          case 'quota_full':
            await _rejected(op.photoId, PhotoProblem.full);
          case 'photo_too_large':
            await _rejected(op.photoId, PhotoProblem.tooLarge);
          default:
            appLog.warning('photos', 'Photo ${op.op} failed: ${e.code}');
            await _repo.failed(op.photoId);
        }
      }
    }
    return true;
  }

  Future<void> _upload(PhotoContext context, String id) async {
    final row = await _repo.cached(id);
    if (row == null) {
      await _repo.done(id); // Nothing left to upload.
      return;
    }
    final vault = context.vault;
    final bytes = vault == null
        ? row.bytes
        : await vault.sealPhoto(id, row.bytes);
    final upload = await context.api.photoUpload(id, bytes.length);
    await context.api.putPhotoBytes(upload, bytes);
    await lists.db.transaction(() async {
      await _repo.setSealedKey(id, vault?.keyId ?? '');
      await _repo.done(id);
    });
  }

  /// The server refused photo [id]: it comes off its item.
  Future<void> _rejected(String id, PhotoProblem problem) async {
    await lists.db.transaction(() async {
      await _repo.done(id);
      for (final item in await lists.itemsWithPhotos()) {
        if (item.photoId == id) await lists.setPhoto(item.id, null);
      }
      await _repo.forget(id);
    });
    onProblem?.call(problem);
  }

  /// Re-uploads, under a new id, every photo this device has whose server
  /// copy is sealed otherwise than the account is now. True if any.
  Future<bool> _matchEncryption(PhotoContext context) async {
    final want = context.vault?.keyId ?? '';
    var changed = false;
    for (final item in await lists.itemsWithPhotos()) {
      final old = item.photoId!;
      final row = await _repo.cached(old);
      if (row == null || row.sealedKey == null || row.sealedKey == want) {
        continue;
      }
      if (await _repo.pending(old) != null) continue;
      final id = _uuid.v7();
      await lists.db.transaction(() async {
        await _repo.store(id, row.bytes);
        await _repo.queue(id, PhotoOp.upload);
        await lists.setPhoto(item.id, id);
      });
      changed = true;
    }
    return changed;
  }

  void _changed() {
    if (autoRun && !_disposed) unawaited(run());
  }

  /// Wakes up when the next waiting operation is due.
  Future<void> _plan() async {
    _timer?.cancel();
    if (!autoRun || _disposed) return;
    final next = await _repo.nextDue();
    if (next == null) return;
    final wait = next.difference(_clock().toUtc());
    _timer = Timer(
      wait.isNegative ? const Duration(seconds: 30) : wait,
      () => unawaited(run()),
    );
  }
}
