import 'dart:convert';

import 'package:drift/drift.dart';

import 'repository_base.dart';

/// Writes for tables that keep their record as JSON (`data`) beside the
/// sync columns and, for a child, its parent's id: Lists (1.9.0) and
/// Lessons (1.10.0).
mixin JsonRecords on RepositoryBase {
  /// Stores [json] in [table], keeping fields the stored row has and this
  /// version doesn't know (from a newer app). [parentColumn] is filled from
  /// the record's [parentField]. A stored row's new version is always
  /// stamped after the old one (see [edited]).
  Future<void> putJson(
    TableInfo<Table, Object?> table,
    Map<String, Object?> json, {
    String? parentColumn,
    String? parentField,
  }) async {
    final name = table.actualTableName;
    final id = json['id']! as String;
    final stored = await db
        .customSelect(
          'SELECT data FROM $name WHERE id = ?',
          variables: [Variable.withString(id)],
        )
        .getSingleOrNull();
    final merged = {
      if (stored != null)
        ...(jsonDecode(stored.read<String>('data')) as Map)
            .cast<String, Object?>(),
      ...json,
    };
    const envelope = {'id', 'updatedAt', 'deleted', 'updatedByDevice'};
    final columns = [
      'id',
      ?parentColumn,
      'data',
      'updated_at',
      'deleted',
      'updated_by_device',
    ];
    await db.customInsert(
      'INSERT INTO $name (${columns.join(', ')}) '
      'VALUES (${List.filled(columns.length, '?').join(', ')}) '
      'ON CONFLICT(id) DO UPDATE SET '
      '${columns.skip(1).map((c) => c == 'updated_at' ? '$c = MAX(excluded.$c, $name.$c + 1)' : '$c = excluded.$c').join(', ')}',
      variables: [
        Variable.withString(id),
        if (parentColumn != null)
          Variable.withString(merged[parentField] as String? ?? ''),
        Variable.withString(
          jsonEncode({
            for (final MapEntry(:key, :value) in merged.entries)
              if (!envelope.contains(key)) key: value,
          }),
        ),
        Variable.withInt(
          DateTime.parse(merged['updatedAt']! as String).millisecondsSinceEpoch,
        ),
        Variable.withBool(merged['deleted'] as bool? ?? false),
        Variable.withString(merged['updatedByDevice'] as String? ?? deviceId),
      ],
      updates: {table},
    );
  }

  /// Tombstones the live rows of [table] that [where] (SQL, with
  /// [variables]) picks, at [at] (from [deleteTime] when there's an Undo) or
  /// just after a row's own change time if that is later.
  Future<void> tombstoneWhere(
    TableInfo<Table, Object?> table,
    String where,
    List<Variable> variables,
    DateTime at,
  ) => db.customUpdate(
    'UPDATE ${table.actualTableName} SET deleted = 1, '
    'updated_at = MAX(?, updated_at + 1), updated_by_device = ? '
    'WHERE deleted = 0 AND ($where)',
    variables: [
      Variable.withInt(at.millisecondsSinceEpoch),
      Variable.withString(deviceId),
      ...variables,
    ],
    updates: {table},
  );

  /// Undoes [tombstoneWhere] made at [at] (and only that one) on the rows
  /// [where] picks.
  ///
  /// The revived rows are stamped after [at] even when [at] is ahead of this
  /// clock (another device's newer edit), so Undo wins over the delete in
  /// sync.
  Future<void> reviveWhere(
    TableInfo<Table, Object?> table,
    String where,
    List<Variable> variables,
    DateTime at,
  ) => db.customUpdate(
    'UPDATE ${table.actualTableName} SET deleted = 0, updated_at = ?, '
    'updated_by_device = ? WHERE deleted = 1 AND updated_at = ? AND ($where)',
    variables: [
      Variable.withInt(reviveTime(at).millisecondsSinceEpoch),
      Variable.withString(deviceId),
      Variable.withInt(at.millisecondsSinceEpoch),
      ...variables,
    ],
    updates: {table},
  );

  /// The stamp for undoing a delete made at [at]: now, or just after [at].
  DateTime reviveTime(DateTime at) {
    final t = now();
    return t.isAfter(at) ? t : at.add(const Duration(milliseconds: 1));
  }

  /// The time for a delete: now, or just after the newest change [rowsSql]
  /// finds (one `t` column), if that is now or later. Undo then brings back
  /// only this delete's tombstones, never one made earlier in the same
  /// millisecond, and the delete wins over those changes in sync.
  Future<DateTime> deleteTime(String rowsSql, List<Variable> variables) async {
    final row = await db
        .customSelect(
          'SELECT MAX(t) AS newest FROM ($rowsSql)',
          variables: variables,
        )
        .getSingle();
    final at = now();
    final newest = row.read<int?>('newest');
    return newest != null && newest >= at.millisecondsSinceEpoch
        ? DateTime.fromMillisecondsSinceEpoch(newest + 1, isUtc: true)
        : at;
  }
}
