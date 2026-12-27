import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../data/db/app_database.dart';
import '../data/repositories/settings_repository.dart';
import '../encryption/vault.dart';
import '../logging/app_log.dart';
import 'record_codec.dart';
import 'sync_api.dart';

/// What one sync did.
typedef SyncReport = ({int pushed, int pulled});

/// Syncs the local database with the server (SPEC.md section 4,
/// docs/sync-api.md): push the outbox, then pull until up to date, then
/// refresh the device list.
///
/// Errors from [SyncApi] are passed on; the caller decides what they mean
/// for the status (offline, signed out...). Every step is safe to repeat,
/// so a sync cut short just continues next time.
class SyncEngine {
  SyncEngine({
    required this.db,
    required this.api,
    required this.deviceId,
    this.vault,
    this.pushBatch = SyncApi.maxPushChanges,
    this.pullLimit = 500,
    this.maxRequestBytes = 600 * 1024,
  }) : assert(api.keyId == vault?.keyId, 'The server must know the key'),
       _codec = RecordCodec(db),
       _settings = SettingsRepository(db, deviceId: deviceId);

  final AppDatabase db;
  final SyncApi api;
  final String deviceId;

  /// Seals what goes to the server and opens what comes from it; null: the
  /// account isn't encrypted.
  final Vault? vault;

  final RecordCodec _codec;
  final SettingsRepository _settings;

  /// The devices as the server last listed them (with the time zone and
  /// web push flag, which the local table doesn't keep). Null until the
  /// first listing (after a restart, or while offline).
  List<Device>? serverDevices;

  /// Called with each new listing (see [serverDevices]).
  void Function(List<Device> devices)? onDevices;

  /// Called when the server says who is signed in (servers since 1.6.0).
  void Function(SyncAccount account)? onAccount;

  /// What the last page of the running pull said besides the records.
  ({List<Device>? devices, SyncAccount? account})? _lastPage;

  /// How often the person started over, as the last pull said (servers
  /// since 1.8.1).
  int? lastResets;

  /// False once this device has seen the account completely sealed: then a
  /// readable record without its sealed copy can only be made up by the
  /// server, and is left out (docs/encryption.md).
  bool trustReadable = true;

  /// Changes per push request, and per pull page.
  final int pushBatch;
  final int pullLimit;

  /// The server takes 1 MiB per request.
  final int maxRequestBytes;

  /// Rounds of pushing per sync, so a stream of edits can't keep it busy.
  static const _maxPushRounds = 20;

  /// The record types every server takes (before 1.9.0 servers didn't
  /// say which they take, and refused the others).
  static const baseTypes = {
    'task',
    'subtask',
    'category',
    'tag',
    'taskTag',
    'reminder',
    'place',
    'setting',
    'taskTargetDevice',
  };

  Future<SyncReport> sync() async {
    var pushed = await push();
    final before = await _settings.getServerTypes();
    final pulled = await pull();
    // The server now takes types it didn't (it was updated, or this is the
    // first sync): send what waited for it.
    final after = await _settings.getServerTypes();
    if (after != null && !(before ?? baseTypes).containsAll(after)) {
      pushed += await push();
    }
    final page = _lastPage;
    if (page?.account case final account?) onAccount?.call(account);
    // A server older than 1.6.0 doesn't send the devices with the pull.
    await _saveDevices(page?.devices ?? await api.devices());
    return (pushed: pushed, pulled: pulled);
  }

  // ------------------------------------------------------------------ push

  /// Sends queued local changes; returns how many were sent.
  ///
  /// Records of types the server doesn't take (an older self-hosted server)
  /// stay queued until it does.
  Future<int> push() async {
    final types = await _settings.getServerTypes() ?? baseTypes;
    var sent = 0;
    for (var round = 0; round < _maxPushRounds; round++) {
      final entries =
          await (db.select(db.syncOutbox)
                ..where((o) => o.recordType.isIn(types))
                ..orderBy([(o) => OrderingTerm.asc(o.updatedAt)])
                ..limit(pushBatch))
              .get();
      if (entries.isEmpty) break;

      final batch = <(OutboxRow, SyncChange)>[];
      for (final entry in entries) {
        final record = _codec.knows(entry.recordType)
            ? await _codec.read(entry.recordType, entry.recordId)
            : null;
        if (record == null) {
          // The row is gone (or of a type this version doesn't sync).
          await _dequeue(entry);
        } else {
          batch.add((
            entry,
            (
              type: entry.recordType,
              record: await vault?.seal(entry.recordType, record) ?? record,
            ),
          ));
        }
      }
      for (final part in _parts(batch, (b) => b.$2)) {
        try {
          await api.push([for (final (_, change) in part) change]);
        } on SyncHttpException catch (e) {
          // A server that was swapped for an older one refuses the newer
          // types: go back to the ones every server takes until it says,
          // and send those now (the newer ones stay queued).
          if (e.status == 400 &&
              types.difference(baseTypes).isNotEmpty &&
              part.any((b) => !baseTypes.contains(b.$2.type))) {
            await _settings.setServerTypes(null);
            return sent + await push();
          }
          rethrow;
        }
        // Only entries whose row is still the version that was sent: an
        // edit made meanwhile stays queued for the next round.
        await db.transaction(() async {
          for (final (entry, _) in part) {
            await _dequeue(entry);
          }
        });
        sent += part.length;
      }
      if (entries.length < pushBatch) break;
    }
    return sent;
  }

  /// [items] in requests of at most [maxRequestBytes].
  Iterable<List<T>> _parts<T>(
    List<T> items,
    SyncChange Function(T) change,
  ) sync* {
    var part = <T>[];
    var bytes = 0;
    for (final item in items) {
      final size = utf8.encode(jsonEncode(change(item).record)).length + 50;
      if (part.isNotEmpty && bytes + size > maxRequestBytes) {
        yield part;
        part = [];
        bytes = 0;
      }
      part.add(item);
      bytes += size;
    }
    if (part.isNotEmpty) yield part;
  }

  Future<void> _dequeue(OutboxRow entry) =>
      (db.delete(db.syncOutbox)..where(
            (o) =>
                o.recordType.equals(entry.recordType) &
                o.recordId.equals(entry.recordId) &
                o.updatedAt.equals(entry.updatedAt),
          ))
          .go();

  // ------------------------------------------------------------------ pull

  /// Fetches the server's changes since the last pull and applies them;
  /// returns how many were applied. On `410 resync_required` it starts
  /// over from the beginning (see [_fullResync]).
  Future<int> pull() async {
    final since = (await _settings.getSyncSettings()).seq;
    try {
      return await _pullFrom(since);
    } on SyncHttpException catch (e) {
      if (e.code != 'resync_required') rethrow;
      return _fullResync();
    }
  }

  Future<int> _pullFrom(int since, {Set<(String, String)>? seen}) async {
    var applied = 0;
    var cursor = since;
    while (true) {
      final page = await api.pull(since: cursor, limit: pullLimit);
      final opened = await _open(page.changes);
      await db.transaction(() async {
        for (final change in page.changes) {
          seen?.add((change.type, change.record['id']! as String));
        }
        for (final change in opened) {
          if (await _apply(change.type, change.record)) applied++;
        }
        await _settings.setSyncSeq(page.nextSince);
      });
      cursor = page.nextSince;
      if (!page.hasMore) {
        _lastPage = (devices: page.devices, account: page.account);
        lastResets = page.resets ?? lastResets;
        await _settings.setServerTypes(page.types);
        return applied;
      }
    }
  }

  /// What [changes] say. A record that doesn't open is left out, so that it
  /// can't keep the others from syncing.
  Future<List<SyncChange>> _open(
    List<({String type, int seq, Map<String, Object?> record})> changes,
  ) async {
    final opened = <SyncChange>[];
    var unreadable = 0;
    var refused = 0;
    for (final (:type, seq: _, :record) in changes) {
      final sealed = record.containsKey('enc');
      if (vault case final vault?) {
        final open = sealed ? record : Vault.sealedCopyOf(record);
        if (open == null) {
          // Readable: from before encryption was turned on, or made up.
          if (trustReadable) {
            opened.add((type: type, record: record));
          } else {
            refused++;
          }
          continue;
        }
        try {
          opened.add((type: type, record: await vault.open(type, open)));
        } on VaultException {
          unreadable++;
        }
      } else if (sealed) {
        // The server never sends these to a device without the key.
        throw const SyncHttpException(409, 'encryption_key', 'Sealed record');
      } else {
        opened.add((
          type: type,
          record: {...record}..remove(Vault.sealedCopyField),
        ));
      }
    }
    if (unreadable > 0) {
      appLog.warning('sync', '$unreadable records could not be decrypted');
    }
    if (refused > 0) {
      appLog.warning('sync', '$refused readable records refused');
    }
    return opened;
  }

  /// Applies one pulled record if it beats the local row (last write
  /// wins). A local row that is newer is an edit not pushed yet: it stays,
  /// and goes to the server on the next push.
  Future<bool> _apply(String type, Map<String, Object?> record) async {
    // From a newer app version, or a device-only setting.
    if (!_codec.accepts(type, record)) return false;
    final id = record['id']! as String;
    final incoming = (
      updatedAt: JsonFields.parseRequiredDateTime(record['updatedAt']),
      updatedByDevice: record['updatedByDevice'] as String?,
    );
    final stored = await _codec.stamp(type, id);
    if (!winsOver(incoming, stored) &&
        !(incoming == stored && await _codec.addsTo(type, record))) {
      return false;
    }
    await _codec.write(type, record);
    // The write queued it (triggers); the server already has it.
    await (db.delete(
      db.syncOutbox,
    )..where((o) => o.recordType.equals(type) & o.recordId.equals(id))).go();
    return true;
  }

  /// Pulls everything from the start, then removes local records the
  /// server no longer has (purged while this device was away), except
  /// ones still waiting to be pushed.
  Future<int> _fullResync() async {
    final seen = <(String, String)>{};
    final applied = await _pullFrom(0, seen: seen);
    await db.transaction(() async {
      final queued = {
        for (final o in await db.select(db.syncOutbox).get())
          (o.recordType, o.recordId),
      };
      for (final type in _codec.types) {
        for (final id in await _codec.ids(type)) {
          if (!seen.contains((type, id)) && !queued.contains((type, id))) {
            await _codec.delete(type, id);
          }
        }
      }
    });
    return applied;
  }

  // ------------------------------------------------------------ encryption

  /// Seals every record on the server that isn't sealed yet, or opens all of
  /// them again ([plain]). Safe to repeat and to interrupt.
  ///
  /// Made readable, a record keeps its sealed form as proof
  /// ([Vault.sealedCopyField]). One that doesn't open any more is removed
  /// from the server instead; they are returned, for this device to upload
  /// its own copy once encryption is off. Sealing again, a readable record
  /// that [trustReadable] doesn't allow stays as it is.
  Future<List<DroppedRecord>> convert({required bool plain}) async {
    final vault = this.vault!;
    final dropped = <DroppedRecord>[];
    var since = 0;
    while (true) {
      final page = await api.pull(since: since, limit: pullLimit);
      final changes = <SyncChange>[];
      final drop = <DroppedRecord>[];
      for (final (:type, seq: _, :record) in page.changes) {
        if (record.containsKey('enc') != plain) continue;
        try {
          if (plain) {
            changes.add((
              type: type,
              record: Vault.withSealedCopy(
                await vault.open(type, record),
                record,
              ),
            ));
          } else if (Vault.sealedCopyOf(record) case final copy?) {
            final opened = await vault.open(type, copy);
            changes.add((type: type, record: await vault.seal(type, opened)));
          } else if (trustReadable) {
            changes.add((type: type, record: await vault.seal(type, record)));
          }
        } on VaultException {
          if (plain) {
            drop.add((
              type: type,
              id: record['id']! as String,
              updatedAt: record['updatedAt']! as String,
            ));
          }
        }
      }
      if (drop.isNotEmpty) {
        appLog.warning('sync', '${drop.length} records could not be decrypted');
        await api.swapEncryptedRecords(const [], plain: true, drop: drop);
        dropped.addAll(drop);
      }
      for (final part in _parts(changes, (c) => c)) {
        await api.swapEncryptedRecords(part, plain: plain);
      }
      since = page.nextSince;
      if (!page.hasMore) return dropped;
    }
  }

  // --------------------------------------------------------------- devices

  /// Replaces the local device list with the server's (the server owns
  /// devices; revoked ones come back as `deleted`).
  Future<void> refreshDevices() async => _saveDevices(await api.devices());

  Future<void> _saveDevices(List<Device> devices) async {
    serverDevices = devices;
    onDevices?.call(devices);
    await db.transaction(() async {
      for (final d in devices) {
        await db
            .into(db.devices)
            .insertOnConflictUpdate(
              DevicesCompanion.insert(
                id: d.id,
                name: d.name,
                type: d.type,
                lastSeenAt: Value(d.lastSeenAt),
                updatedAt: d.updatedAt,
                deleted: Value(d.deleted),
                updatedByDevice: Value(d.updatedByDevice),
                isMain: Value(d.isMain),
              ),
            );
      }
      final known = {for (final d in devices) d.id, deviceId};
      await (db.delete(db.devices)..where((d) => d.id.isNotIn(known))).go();
    });
  }
}
