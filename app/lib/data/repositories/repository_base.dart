import 'package:drift/drift.dart';
import 'package:taskwise_shared/taskwise_shared.dart';
import 'package:uuid/uuid.dart';

import '../db/app_database.dart';

/// Returns the current time. Injected so tests can control it.
typedef Clock = DateTime Function();

/// Shared plumbing for repositories: the database, the clock and this
/// device's id, which is stamped on every write as `updatedByDevice`.
abstract class RepositoryBase {
  RepositoryBase(this.db, {required this.deviceId, Clock? clock})
    : _clock = clock ?? DateTime.now;

  final AppDatabase db;
  final String deviceId;
  final Clock _clock;

  static const Uuid _uuid = Uuid();

  /// Current time in UTC.
  DateTime now() => _clock().toUtc();

  /// [changes] to a stored row as an edit made on this device: with this
  /// device's id, and stamped [at] (default now) or, when the stored version
  /// is from later, just after it.
  ///
  /// Clocks differ, so a version from another device can be ahead of this
  /// clock. Stamped with plain now(), an edit of it would lose
  /// last-write-wins against the very version it changes: the server would
  /// refuse it, and the devices would stay different. The comparison is in
  /// the SQL, so an update of many rows stamps each after its own version.
  Insertable<D> edited<D>(Insertable<D> changes, {DateTime? at}) =>
      RawValuesInsertable({
        ...changes.toColumns(true),
        'updated_at': FunctionCallExpression<int>('MAX', [
          const CustomExpression<int>('updated_at + 1'),
          Variable.withInt((at ?? now()).millisecondsSinceEpoch),
        ]),
        'updated_by_device': Variable.withString(deviceId),
      });

  /// Today's date on this device.
  LocalDate today() => LocalDate.fromDateTime(_clock());

  /// A new time-ordered UUID (v7).
  String newId() => _uuid.v7();

  /// Namespace for [derivedId] (a fixed random UUID; never change it).
  static const _derivedNamespace = 'b6f3c1de-5a0e-4c47-9a36-2f1d8e7c4b90';

  /// The same UUID (v5) for the same [name] on every device, for records
  /// two devices may create independently, such as a repeating task's next
  /// copy: both then write the same record instead of two.
  String derivedId(String name) => _uuid.v5(_derivedNamespace, name);
}
