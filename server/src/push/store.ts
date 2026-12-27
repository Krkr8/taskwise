import type { Client, Row } from '@libsql/client';

/**
 * Push data: the Web Push subscriptions of devices and each web device's
 * push plan. It lives in its own tables, outside the synced `records`.
 */

/** A device of an account ([DeviceRow] is one). */
export interface DeviceRef {
  readonly accountId: number;
  readonly id: string;
}

/** A browser's Web Push subscription, owned by one device. */
export interface PushSubscriptionRow {
  readonly endpoint: string;
  readonly accountId: number;
  readonly deviceId: string;
  readonly p256dh: string;
  readonly auth: string;
  readonly createdAt: number;
}

/** One planned push (`PushPlanItem` in shared); `fireAt` is UTC ms. */
export interface PushPlanItem {
  readonly key: string;
  readonly fireAt: number;
  readonly taskId: string;
  readonly title: string;
  readonly body: string;
}

/** Identifies one occurrence of an item: a message is for exactly this. */
export interface PushItemRef {
  readonly accountId: number;
  readonly deviceId: string;
  readonly key: string;
  readonly fireAt: number;
}

/** What a delivery needs from a claimed item. */
export interface ClaimedPushItem {
  readonly taskId: string;
  readonly title: string;
  readonly body: string;
}

/** Items whose time is this long past are removed by the daily cron. */
export const pushItemMaxAgeMs = 2 * 24 * 60 * 60 * 1000;

function subscriptionFromRow(row: Row): PushSubscriptionRow {
  return {
    endpoint: String(row['endpoint']),
    accountId: Number(row['account_id']),
    deviceId: String(row['device_id']),
    p256dh: String(row['p256dh']),
    auth: String(row['auth']),
    createdAt: Number(row['created_at']),
  };
}

/**
 * Saves a subscription for [device]. The same endpoint again (a renewed
 * subscription, or the browser now signed in as another device) replaces it.
 */
export async function putSubscription(
  db: Client,
  device: DeviceRef,
  sub: { endpoint: string; p256dh: string; auth: string },
  now: number,
): Promise<void> {
  await db.execute({
    sql: `INSERT INTO push_subscriptions
            (endpoint, account_id, device_id, p256dh, auth, created_at)
          VALUES (?, ?, ?, ?, ?, ?)
          ON CONFLICT (endpoint) DO UPDATE SET
            account_id = excluded.account_id, device_id = excluded.device_id, p256dh = excluded.p256dh,
            auth = excluded.auth`,
    args: [sub.endpoint, device.accountId, device.id, sub.p256dh, sub.auth, now],
  });
}

/** Removes [endpoint] if [device] owns it. */
export async function deleteSubscription(
  db: Client,
  device: DeviceRef,
  endpoint: string,
): Promise<void> {
  await db.execute({
    sql: `DELETE FROM push_subscriptions
          WHERE endpoint = ? AND account_id = ? AND device_id = ?`,
    args: [endpoint, device.accountId, device.id],
  });
}

/** Removes a subscription the push service reported gone. */
export async function deleteGoneSubscription(
  db: Client,
  endpoint: string,
): Promise<void> {
  await db.execute({
    sql: 'DELETE FROM push_subscriptions WHERE endpoint = ?',
    args: [endpoint],
  });
}

/** Where to push to [device]: nowhere while its account is paused or removed. */
export async function subscriptionsOf(
  db: Client,
  device: DeviceRef,
): Promise<PushSubscriptionRow[]> {
  const result = await db.execute({
    sql: `SELECT endpoint, account_id, device_id, p256dh, auth, created_at
          FROM push_subscriptions
          WHERE account_id = ? AND device_id = ?
            AND EXISTS (SELECT 1 FROM accounts a WHERE a.id = account_id
                        AND a.paused_at IS NULL AND a.removed_at IS NULL)
          ORDER BY created_at, endpoint`,
    args: [device.accountId, device.id],
  });
  return result.rows.map(subscriptionFromRow);
}

/**
 * Replaces [device]'s plan with [items] in one write transaction, so two
 * uploads at once leave one of the two lists, never a mix.
 *
 * - Unsent items not in the list are deleted, so their queued messages
 *   find nothing to send.
 * - A new key, or a changed fire time, has `queued_at` (and `sent_at`) reset,
 *   so it gets one new message. A changed title or body only updates the
 *   text: the message already queued for that fire time sends the new text.
 * - Sent items stay until the cron removes them, so uploading them again
 *   doesn't send them twice.
 *
 * - Snoozed reminders (push/actions.ts) aren't in a plan, and stay.
 *
 * Adds nothing unless [device] is an active web device and its account still
 * seals with [keyId] (null: not encrypted). With [taskIds], [items] is only
 * the plan of those tasks, and the others keep theirs.
 */
export async function replacePlan(
  db: Client,
  device: DeviceRef,
  keyId: string | null,
  items: readonly PushPlanItem[],
  taskIds?: readonly string[],
): Promise<void> {
  const json = JSON.stringify(items);
  const isActiveWeb = `EXISTS (SELECT 1 FROM devices
      WHERE account_id = ? AND id = ? AND type = 'web' AND revoked_at IS NULL)
      AND (SELECT enc_key_id FROM accounts WHERE id = ?) IS ?`;
  await db.batch(
    [
      {
        sql: `DELETE FROM push_items
              WHERE account_id = ? AND device_id = ? AND sent_at IS NULL
                AND key NOT LIKE 'snooze:%'
                AND key NOT IN (SELECT json_extract(value, '$.key') FROM json_each(?))
                ${taskIds ? 'AND task_id IN (SELECT value FROM json_each(?))' : ''}`,
        args: [
          device.accountId,
          device.id,
          json,
          ...(taskIds ? [JSON.stringify(taskIds)] : []),
        ],
      },
      {
        // `WHERE` before `ON CONFLICT` is required by SQLite's parser here.
        sql: `INSERT INTO push_items
                (account_id, device_id, key, fire_at, task_id, title, body)
              SELECT ?, ?, json_extract(value, '$.key'), json_extract(value, '$.fireAt'),
                     json_extract(value, '$.taskId'), json_extract(value, '$.title'),
                     json_extract(value, '$.body')
              FROM json_each(?) WHERE ${isActiveWeb}
              ON CONFLICT (account_id, device_id, key) DO UPDATE SET
                queued_at = CASE WHEN push_items.fire_at = excluded.fire_at
                                 THEN push_items.queued_at END,
                sent_at = CASE WHEN push_items.fire_at = excluded.fire_at
                               THEN push_items.sent_at END,
                fire_at = excluded.fire_at, task_id = excluded.task_id,
                title = excluded.title, body = excluded.body`,
        args: [
          device.accountId,
          device.id,
          json,
          device.accountId,
          device.id,
          device.accountId,
          keyId,
        ],
      },
    ],
    'write',
  );
}

/** The task ids planned for [device] that begin with one of [prefixes]. */
export async function plannedTaskIds(
  db: Client,
  device: DeviceRef,
  prefixes: readonly string[],
): Promise<string[]> {
  if (prefixes.length === 0) return [];
  const result = await db.execute({
    sql: `SELECT DISTINCT task_id FROM push_items WHERE account_id = ? AND device_id = ?
            AND EXISTS (SELECT 1 FROM json_each(?)
                        WHERE substr(push_items.task_id, 1, length(value)) = value)`,
    args: [device.accountId, device.id, JSON.stringify(prefixes)],
  });
  return result.rows.map((row) => String(row['task_id']));
}

/** The texts of the reminders planned for [device], the latest first. */
export async function plannedBodies(db: Client, device: DeviceRef): Promise<string[]> {
  const result = await db.execute({
    sql: `SELECT body FROM push_items WHERE account_id = ? AND device_id = ? AND body <> ''
          ORDER BY fire_at DESC LIMIT 50`,
    args: [device.accountId, device.id],
  });
  return result.rows.map((row) => String(row['body']));
}

/**
 * Marks the item sent if it is still unsent with exactly this fire time,
 * and returns it; undefined if it was changed, deleted or already sent.
 * One statement, so of two deliveries of one message only one gets it.
 */
export async function claimItem(
  db: Client,
  ref: PushItemRef,
  now: number,
): Promise<ClaimedPushItem | undefined> {
  // No RETURNING: local libSQL reports rowsAffected 0 for it.
  const claim = await db.execute({
    sql: `UPDATE push_items SET sent_at = ?
          WHERE account_id = ? AND device_id = ? AND key = ? AND fire_at = ?
            AND sent_at IS NULL`,
    args: [now, ref.accountId, ref.deviceId, ref.key, ref.fireAt],
  });
  if (claim.rowsAffected !== 1) return undefined;
  const result = await db.execute({
    sql: `SELECT task_id, title, body FROM push_items
          WHERE account_id = ? AND device_id = ? AND key = ? AND fire_at = ?`,
    args: [ref.accountId, ref.deviceId, ref.key, ref.fireAt],
  });
  const row = result.rows[0];
  if (!row) return undefined;
  return {
    taskId: String(row['task_id']),
    title: String(row['title']),
    body: String(row['body']),
  };
}

/** Undoes [claimItem] (made at [claimedAt]) after a failed send. */
export async function releaseItem(
  db: Client,
  ref: PushItemRef,
  claimedAt: number,
): Promise<void> {
  await db.execute({
    sql: `UPDATE push_items SET sent_at = NULL
          WHERE account_id = ? AND device_id = ? AND key = ? AND fire_at = ?
            AND sent_at = ?`,
    args: [ref.accountId, ref.deviceId, ref.key, ref.fireAt, claimedAt],
  });
}

/** Removes items whose time is more than [pushItemMaxAgeMs] past. */
export async function purgePushItems(db: Client, now: number): Promise<number> {
  const result = await db.execute({
    sql: 'DELETE FROM push_items WHERE fire_at < ?',
    args: [now - pushItemMaxAgeMs],
  });
  return result.rowsAffected;
}
