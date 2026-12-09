import type { Client } from '@libsql/client';

import { encryptionKey } from '../errors.js';
import type { Change, RecordType, SyncRecord } from './records.js';

export type PushStatus = 'applied' | 'stale';

export interface PushResult {
  readonly results: { type: RecordType; id: string; status: PushStatus }[];
  /** The server's latest change sequence number after this push. */
  readonly seq: number;
}

export interface PullResult {
  readonly changes: { type: RecordType; seq: number; record: SyncRecord }[];
  readonly nextSince: number;
  readonly hasMore: boolean;
}

export const defaultPullLimit = 500;
export const maxPullLimit = 1000;

/**
 * Stores an account's pushed changes, last write wins per record (SPEC.md §4).
 *
 * A change replaces the stored record only if its `updatedAt` is newer, or
 * equal with a greater device id (a stable tie-break). Every applied change
 * takes the next sequence number. The whole push is one write transaction,
 * and the winner is decided inside SQL, so concurrent pushes can't lose
 * updates. All accounts share one sequence. Since writes are serialized, sequence numbers commit in order and
 * a pull never skips a change. Stale changes still use up a number; gaps are
 * harmless.
 *
 * [keyId] is the key the records are sealed with (null: none). If the account
 * turned encryption on or off since the request came in, nothing is stored
 * and this throws 409 `encryption_key`.
 */
export async function push(
  db: Client,
  accountId: number,
  deviceId: string,
  keyId: string | null,
  changes: readonly Change[],
): Promise<PushResult> {
  const statements = changes.flatMap((change) => {
    const record = { ...change.record, updatedByDevice: deviceId };
    return [
      'UPDATE meta SET value = value + 1 WHERE key = \'seq\'',
      {
        sql: `INSERT INTO records
                (account_id, type, id, seq, updated_at, deleted, updated_by_device, data)
              SELECT ?, ?, ?, (SELECT value FROM meta WHERE key = 'seq'), ?, ?, ?, ?
              WHERE (SELECT enc_key_id FROM accounts WHERE id = ?) IS ?
              ON CONFLICT (account_id, type, id) DO UPDATE SET
                seq = excluded.seq,
                updated_at = excluded.updated_at,
                deleted = excluded.deleted,
                updated_by_device = excluded.updated_by_device,
                data = excluded.data
              WHERE excluded.updated_at > records.updated_at
                 OR (excluded.updated_at = records.updated_at
                     AND excluded.updated_by_device > COALESCE(records.updated_by_device, ''))`,
        args: [
          accountId,
          change.type,
          record.id,
          change.updatedAtMs,
          record.deleted ? 1 : 0,
          deviceId,
          JSON.stringify(record),
          accountId,
          keyId,
        ],
      },
    ];
  });
  const results = await db.batch(
    [
      ...statements,
      {
        sql: `SELECT value, (SELECT enc_key_id FROM accounts WHERE id = ?) AS key_id
              FROM meta WHERE key = 'seq'`,
        args: [accountId],
      },
    ],
    'write',
  );
  if (results.at(-1)!.rows[0]!['key_id'] !== keyId) throw encryptionKey();
  return {
    results: changes.map((change, index) => ({
      type: change.type,
      id: change.record.id,
      status: results[index * 2 + 1]!.rowsAffected > 0 ? 'applied' : 'stale',
    })),
    seq: Number(results.at(-1)!.rows[0]!['value']),
  };
}

/** The account's changes with a sequence number above [since], oldest first. */
export async function pull(
  db: Client,
  accountId: number,
  since: number,
  limit: number,
): Promise<PullResult> {
  const result = await db.execute({
    sql: `SELECT type, seq, data FROM records
          WHERE account_id = ? AND seq > ? ORDER BY seq LIMIT ?`,
    args: [accountId, since, limit + 1],
  });
  const rows = result.rows.slice(0, limit);
  const changes = rows.map((row) => ({
    type: String(row['type']) as RecordType,
    seq: Number(row['seq']),
    record: JSON.parse(String(row['data'])) as SyncRecord,
  }));
  return {
    changes,
    nextSince: changes.at(-1)?.seq ?? since,
    hasMore: result.rows.length > limit,
  };
}

/**
 * The highest sequence number among the account's purged tombstones. A client whose
 * `since` is below it may have missed deletions and must sync from 0.
 */
export async function purgedSeq(db: Client, accountId: number): Promise<number> {
  const result = await db.execute({
    sql: 'SELECT purged_seq FROM accounts WHERE id = ?',
    args: [accountId],
  });
  return Number(result.rows[0]?.['purged_seq'] ?? 0);
}
