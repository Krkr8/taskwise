import type { Client } from '@libsql/client';

import { secretsEqual } from '../auth/tokens.js';
import type { PushItemRef } from './store.js';

/**
 * The Done and Snooze buttons of a reminder in the browser. The service
 * worker that shows it has no device token, so each push carries a token for
 * its own reminder only: which one it is, signed by the server.
 */

/** Signs text so that only this server can have written it. */
export type Sign = (text: string) => string;

export function actionToken(sign: Sign, ref: PushItemRef): string {
  const { accountId, deviceId, key, fireAt } = ref;
  const data = Buffer.from(JSON.stringify([accountId, deviceId, key, fireAt])).toString('base64url');
  return `${data}.${sign(data)}`;
}

/** The reminder a token is for; undefined if this server didn't make it. */
export function readActionToken(sign: Sign, token: string): PushItemRef | undefined {
  const [data = '', signature = '', ...rest] = token.split('.');
  if (rest.length > 0 || !secretsEqual(signature, sign(data))) return undefined;
  const [accountId, deviceId, key, fireAt] = JSON.parse(
    Buffer.from(data, 'base64url').toString(),
  ) as [number, string, string, number];
  return { accountId, deviceId, key, fireAt };
}

const snoozePrefix = 'snooze:';

export const isSnoozed = (key: string): boolean => key.startsWith(snoozePrefix);

/** The planned reminder's key, also of one that was snoozed. */
export const plannedKey = (key: string): string =>
  isSnoozed(key) ? key.slice(snoozePrefix.length) : key;

/** A reminder that was shown, and what its buttons need to know. */
export interface ShownItem {
  readonly taskId: string;
  readonly timeZone: string | null;
  readonly encrypted: boolean;
}

/**
 * The reminder [ref] if it was sent and its device still is one: not signed
 * out, and its account not paused or removed.
 */
export async function shownItem(db: Client, ref: PushItemRef): Promise<ShownItem | undefined> {
  const result = await db.execute({
    sql: `SELECT i.task_id, d.time_zone, a.enc_key_id
          FROM push_items i
          JOIN devices d ON d.account_id = i.account_id AND d.id = i.device_id
          JOIN accounts a ON a.id = i.account_id
          WHERE i.account_id = ? AND i.device_id = ? AND i.key = ? AND i.fire_at = ?
            AND i.sent_at IS NOT NULL AND d.revoked_at IS NULL
            AND a.paused_at IS NULL AND a.removed_at IS NULL`,
    args: [ref.accountId, ref.deviceId, ref.key, ref.fireAt],
  });
  const row = result.rows[0];
  if (!row) return undefined;
  return {
    taskId: String(row['task_id']),
    timeZone: row['time_zone'] === null ? null : String(row['time_zone']),
    encrypted: row['enc_key_id'] !== null,
  };
}

/**
 * The same reminder again at [fireAt], with the text it had (sealed on an
 * encrypted account). Its key keeps it apart from the plan the apps upload,
 * which doesn't know about it.
 */
export async function snoozeItem(db: Client, ref: PushItemRef, fireAt: number): Promise<void> {
  await db.execute({
    sql: `INSERT INTO push_items (account_id, device_id, key, fire_at, task_id, title, body)
          SELECT account_id, device_id, ?, ?, task_id, title, body FROM push_items
          WHERE account_id = ? AND device_id = ? AND key = ? AND fire_at = ?
          ON CONFLICT (account_id, device_id, key) DO UPDATE SET
            queued_at = NULL, sent_at = NULL, fire_at = excluded.fire_at,
            task_id = excluded.task_id, title = excluded.title, body = excluded.body`,
    args: [
      snoozePrefix + plannedKey(ref.key),
      fireAt,
      ref.accountId,
      ref.deviceId,
      ref.key,
      ref.fireAt,
    ],
  });
}

/**
 * Whether a snoozed reminder still makes sense: its task may have been done
 * or deleted meanwhile. On an encrypted account only the deletion shows, and
 * a series or a class has no task: those ring.
 */
export async function isStillOpen(db: Client, accountId: number, taskId: string): Promise<boolean> {
  const result = await db.execute({
    sql: `SELECT 1 FROM records WHERE account_id = ? AND type = 'task' AND id = ?
            AND (deleted = 1 OR json_extract(data, '$.done') = 1)`,
    args: [accountId, taskId],
  });
  return result.rows.length === 0;
}
