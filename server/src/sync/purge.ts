import type { Client } from '@libsql/client';

import { loginWindowMs } from '../auth/rateLimit.js';
import { taskChildTypes } from './records.js';

export const tombstoneMaxAgeMs = 90 * 24 * 60 * 60 * 1000;

export interface PurgeResult {
  readonly records: number;
  readonly loginAttempts: number;
}

/**
 * Deletes tombstones older than 90 days, the records of purged tasks
 * (subtasks, reminders, tag links, device targets; tombstoned tasks keep
 * them for undo), and expired login counters, in every account. Records each
 * account's `purged_seq` so clients that missed the tombstones know to sync
 * from scratch. A record only goes with a task of its own account.
 */
export async function purge(db: Client, now: number): Promise<PurgeResult> {
  const cutoff = now - tombstoneMaxAgeMs;
  const childTypes = taskChildTypes.map((type) => `'${type}'`).join(', ');
  const ofPurgedTask = `r.type IN (${childTypes}) AND EXISTS (
      SELECT 1 FROM records t
      WHERE t.account_id = r.account_id AND t.type = 'task'
        AND t.id = json_extract(r.data, '$.taskId')
        AND t.deleted = 1 AND t.updated_at < ?)`;
  const results = await db.batch(
    [
      {
        sql: `UPDATE accounts SET purged_seq = MAX(purged_seq, COALESCE((
                SELECT MAX(r.seq) FROM records r
                WHERE r.account_id = accounts.id
                  AND ((r.deleted = 1 AND r.updated_at < ?) OR (${ofPurgedTask}))
              ), 0))`,
        args: [cutoff, cutoff],
      },
      {
        sql: `DELETE FROM records AS r WHERE ${ofPurgedTask}`,
        args: [cutoff],
      },
      {
        sql: 'DELETE FROM records WHERE deleted = 1 AND updated_at < ?',
        args: [cutoff],
      },
      {
        sql: 'DELETE FROM login_attempts WHERE window_start <= ?',
        args: [now - loginWindowMs],
      },
    ],
    'write',
  );
  return {
    records: results[1]!.rowsAffected + results[2]!.rowsAffected,
    loginAttempts: results[3]!.rowsAffected,
  };
}
