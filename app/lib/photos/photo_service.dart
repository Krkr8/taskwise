import 'dart:async';
import 'dart:typed_data';

import 'package:uuid/uuid.dart';

import '../data/db/app_database.dart';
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

/// Why a photo was taken off its item (or the one before put back).
enum PhotoProblem { full, tooLarge }

/// Adds and removes item photos, uploads and deletes them on the server
/// (the outbox in [PhotoRepository]), shows them, and re-uploads the ones
/// this device has when the account's encryption changed.
class PhotoService {
  PhotoService({
    required this.lists,
    required this.context,
    bool Function()? locked,
    DateTime Function()? clock,
    this.onProblem,
    this.autoRun = true,
  }) : _clock = clock ?? DateTime.now,
       _locked = locked ?? _never;

  static bool _never() => false;

  final ListRepository lists;

  /// The signed-in API and key, asked anew for every run.
  final PhotoContext? Function() context;

  /// Whether the account is encrypted and this device doesn't have the key
  /// yet (then [context] is null, and photos show as locked).
  final bool Function() _locked;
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
  /// [PhotoFormatException] for a file that isn't a picture, and
  /// [PhotoTooBigException] for one with too many pixels.
  Future<String> addPhoto(String itemId, Uint8List picked) async {
    final shrunk = await shrinkPhoto(picked);
    final id = _uuid.v7();
    await lists.db.transaction(() async {
      await _repo.store(id, shrunk.photo);
      await _repo.store(photoThumbId(id), shrunk.thumb);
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
    if (context == null) return _offline();
    return await _fetch(context, id) ?? const PhotoMissing();
  }

  /// [id]'s thumbnail (list rows): this device's copy, made from the photo
  /// here, or from the server; for a photo stored without one, made from
  /// the photo.
  Future<PhotoView> loadThumb(String id) async {
    final thumbId = photoThumbId(id);
    final cached = await _repo.cached(thumbId);
    if (cached != null) return PhotoReady(cached.bytes);
    final photo = await _repo.cached(id);
    if (photo != null) return _keepThumb(id, photo.bytes, photo.sealedKey);
    final context = this.context();
    if (context == null) return _offline();
    final thumb = await _fetch(context, id, thumb: true);
    if (thumb != null) return thumb;
    return switch (await load(id)) {
      PhotoReady(:final bytes) => _keepThumb(id, bytes, ''),
      final view => view,
    };
  }

  PhotoView _offline() =>
      _locked() ? const PhotoLocked() : const PhotoMissing();

  Future<PhotoView> _keepThumb(
    String id,
    Uint8List photo,
    String? sealedKey,
  ) async {
    try {
      final thumb = await photoThumb(photo);
      await _repo.store(photoThumbId(id), thumb, sealedKey: sealedKey);
      return PhotoReady(thumb);
    } on PhotoFormatException {
      return const PhotoMissing();
    }
  }

  /// Downloads [id] (or its [thumb]nail), opens it and keeps it; null when
  /// the storage doesn't have it.
  Future<PhotoView?> _fetch(
    PhotoContext context,
    String id, {
    bool thumb = false,
  }) async {
    final name = thumb ? photoThumbId(id) : id;
    final Uint8List? bytes;
    try {
      bytes = await context.api.getPhotoBytes(
        await context.api.photoDownload(id, thumb: thumb),
      );
    } on SyncApiException catch (e) {
      appLog.info('photos', 'Could not download a photo: ${_why(e)}');
      // The account's key changed and this device doesn't have it (yet).
      if (e is SyncHttpException && e.code == 'encryption_key') {
        return const PhotoLocked();
      }
      return const PhotoMissing();
    }
    if (bytes == null) return null;
    final key = sealedPhotoKey(bytes);
    if (key == null) {
      await _repo.store(name, bytes, sealedKey: '');
      return PhotoReady(bytes);
    }
    final vault = context.vault;
    if (vault == null || vault.keyId != key) return const PhotoLocked();
    try {
      final plain = await vault.openPhoto(name, bytes);
      await _repo.store(name, plain, sealedKey: key);
      return PhotoReady(plain);
    } on VaultException {
      return const PhotoLocked();
    }
  }

  /// What went wrong, for the log: a code, never a message (a network
  /// error's message can hold the storage's address).
  static String _why(SyncApiException e) =>
      e is SyncHttpException ? e.code : 'offline';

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
    if (!await _processAll(context)) return;
    if (await _matchEncryption(context)) await _processAll(context);
  }

  /// [_process] again while what it did made more work due (an upload
  /// makes the photo it replaced go), a few rounds at most.
  Future<bool> _processAll(PhotoContext context) async {
    for (var round = 0; round < 4; round++) {
      if (!await _process(context)) return false;
      if ((await _repo.due()).isEmpty) break;
    }
    return true;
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
          await _upload(context, op);
        } else {
          await context.api.deletePhoto(op.photoId);
          await _repo.done(op.photoId);
        }
      } on SyncNetworkException {
        appLog.info('photos', 'Photo ${op.op} waits: offline');
        await _repo.failed(op.photoId);
        return false;
      } on SyncHttpException catch (e) {
        switch (e.code) {
          case 'photos_not_configured' || 'not_found' when e.status == 404:
          case 'rate_limited':
            // No photos on this server (now), or too many asked for: ask
            // again later, not every 30 seconds.
            appLog.info('photos', 'Photos wait: ${e.code}');
            for (final waiting in due) {
              await _repo.failed(waiting.photoId);
            }
            return false;
          case 'encryption_key':
            return false; // The next sync learns the new key.
          case 'quota_full':
            await _rejected(op, PhotoProblem.full);
          case 'photo_too_large':
            await _rejected(op, PhotoProblem.tooLarge);
          default:
            appLog.warning('photos', 'Photo ${op.op} failed: ${e.code}');
            await _repo.failed(op.photoId);
        }
      }
    }
    return true;
  }

  Future<void> _upload(PhotoContext context, PhotoOpRow op) async {
    final id = op.photoId;
    final thumbId = photoThumbId(id);
    final row = await _repo.cached(id);
    if (row == null) {
      await _repo.done(id); // Nothing left to upload.
      return;
    }
    var thumb = (await _repo.cached(thumbId))?.bytes;
    if (thumb == null) {
      try {
        thumb = await photoThumb(row.bytes);
        await _repo.store(thumbId, thumb);
      } on PhotoFormatException {
        thumb = null;
      }
    }
    final vault = context.vault;
    final bytes = vault == null
        ? row.bytes
        : await vault.sealPhoto(id, row.bytes);
    final thumbBytes = thumb == null || vault == null
        ? thumb
        : await vault.sealPhoto(thumbId, thumb);
    final links = await context.api.photoUpload(
      id,
      bytes.length,
      thumbSize: thumbBytes?.length,
      replaces: op.replaces,
    );
    await context.api.putPhotoBytes(links.photo, bytes);
    if ((links.thumb, thumbBytes) case (final link?, final thumbBytes?)) {
      await context.api.putPhotoBytes(link, thumbBytes);
    }
    await context.api.photoDone(id);
    await lists.db.transaction(() async {
      await _repo.setSealedKey(id, vault?.keyId ?? '');
      await _repo.setSealedKey(thumbId, vault?.keyId ?? '');
      await _repo.done(id);
      // The photo it replaced goes now that this one is up.
      if (op.replaces case final replaced?) {
        await _repo.queue(replaced, PhotoOp.delete);
      }
    });
  }

  /// The server refused [op]'s photo: it comes off its item, and the photo
  /// it replaced (still on the server) goes back.
  Future<void> _rejected(PhotoOpRow op, PhotoProblem problem) async {
    final id = op.photoId;
    await lists.db.transaction(() async {
      await _repo.done(id);
      for (final item in await lists.itemsWithPhotos()) {
        if (item.photoId == id) await lists.setPhoto(item.id, op.replaces);
      }
      await _repo.forget(id);
      await _repo.forget(photoThumbId(id));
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
      final thumb = await _repo.cached(photoThumbId(old));
      await lists.db.transaction(() async {
        await _repo.store(id, row.bytes);
        if (thumb != null) await _repo.store(photoThumbId(id), thumb.bytes);
        // The old one stays until this one is up (setPhoto links them).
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
