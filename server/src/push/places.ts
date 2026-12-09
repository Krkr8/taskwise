import type { Client } from '@libsql/client';

import { hashToken, newToken } from '../auth/tokens.js';
import { log } from '../log.js';
import { sendToDevice, type PushSender } from './deliver.js';
import { subscriptionsOf, type DeviceRef } from './store.js';

/**
 * Location reminders on web devices. A web page can't watch the location, so
 * an Apple Shortcut calls a private link when the person arrives at a place
 * or leaves it, and the server pushes that place's reminders. Their texts
 * come from the apps, like the push plans; the server knows no coordinates.
 */

/** Matches `LocationTrigger` in shared. */
export const placeTriggers = ['arrive', 'leave'] as const;
export type PlaceTrigger = (typeof placeTriggers)[number];

/** One reminder at a saved place (`PlacePlanItem` in shared). */
export interface PlaceItem {
  readonly placeId: string;
  readonly trigger: PlaceTrigger;
  readonly taskId: string;
  readonly title: string;
  readonly body: string;
}

/** A link of a device, without its token (only a hash of it is kept). */
export interface PlaceLink {
  readonly placeId: string;
  readonly trigger: PlaceTrigger;
  readonly calledAt: number | null;
}

/** A link sends again only this long after it last sent something. */
export const placeQuietMs = 30 * 60 * 1000;

/** Notifications per call. */
export const maxPlaceNotifications = 10;

/** Links per device. */
export const maxPlaceLinks = 100;

/**
 * Replaces the reminders at places of [device]. Adds nothing if its account
 * no longer seals with [keyId] (null: not encrypted).
 */
export async function replacePlaceItems(
  db: Client,
  device: DeviceRef,
  keyId: string | null,
  items: readonly PlaceItem[],
): Promise<void> {
  await db.batch(
    [
      {
        sql: 'DELETE FROM place_items WHERE account_id = ? AND device_id = ?',
        args: [device.accountId, device.id],
      },
      {
        sql: `INSERT OR REPLACE INTO place_items
                (account_id, device_id, place_id, "trigger", task_id, title, body)
              SELECT ?, ?, json_extract(value, '$.placeId'), json_extract(value, '$.trigger'),
                     json_extract(value, '$.taskId'), json_extract(value, '$.title'),
                     json_extract(value, '$.body')
              FROM json_each(?)
              WHERE EXISTS (SELECT 1 FROM devices
                            WHERE account_id = ? AND id = ? AND revoked_at IS NULL)
                AND (SELECT enc_key_id FROM accounts WHERE id = ?) IS ?`,
        args: [
          device.accountId,
          device.id,
          JSON.stringify(items),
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

export async function placeLinksOf(db: Client, device: DeviceRef): Promise<PlaceLink[]> {
  const result = await db.execute({
    sql: `SELECT place_id, "trigger", called_at FROM place_links
          WHERE account_id = ? AND device_id = ? ORDER BY created_at`,
    args: [device.accountId, device.id],
  });
  return result.rows.map((row) => ({
    placeId: String(row['place_id']),
    trigger: String(row['trigger']) as PlaceTrigger,
    calledAt: row['called_at'] === null ? null : Number(row['called_at']),
  }));
}

/** Makes [device]'s link for a place, replacing its old one. */
export async function createPlaceLink(
  db: Client,
  device: DeviceRef,
  placeId: string,
  trigger: PlaceTrigger,
  now: number,
): Promise<string> {
  const token = newToken();
  // Deleted and added, so nothing of the old link (its last call) stays.
  await db.batch(
    [
      deleteSql(device, placeId, trigger),
      {
        sql: `INSERT INTO place_links
                (token_hash, account_id, device_id, place_id, "trigger", created_at)
              VALUES (?, ?, ?, ?, ?, ?)`,
        args: [hashToken(token), device.accountId, device.id, placeId, trigger, now],
      },
    ],
    'write',
  );
  return token;
}

export async function deletePlaceLink(
  db: Client,
  device: DeviceRef,
  placeId: string,
  trigger: PlaceTrigger,
): Promise<void> {
  await db.execute(deleteSql(device, placeId, trigger));
}

function deleteSql(device: DeviceRef, placeId: string, trigger: PlaceTrigger) {
  return {
    sql: `DELETE FROM place_links
          WHERE account_id = ? AND device_id = ? AND place_id = ? AND "trigger" = ?`,
    args: [device.accountId, device.id, placeId, trigger],
  };
}

/**
 * Someone arrived or left: notes the call and sends the place's reminders,
 * at most one round per [placeQuietMs]. A call with nothing to send (a test,
 * or a paused account) doesn't use up the round.
 */
export async function callPlaceLink(
  db: Client,
  sender: PushSender,
  token: string,
  now: number,
): Promise<'unknown' | 'called' | 'sent' | 'failed'> {
  const hash = hashToken(token);
  const called = await db.execute({
    sql: 'UPDATE place_links SET called_at = ? WHERE token_hash = ?',
    args: [now, hash],
  });
  if (called.rowsAffected !== 1) return 'unknown';
  const result = await db.execute({
    sql: `SELECT l.account_id, l.device_id, i.task_id, i.title, i.body
          FROM place_links l
          JOIN place_items i ON i.account_id = l.account_id AND i.device_id = l.device_id
            AND i.place_id = l.place_id AND i."trigger" = l."trigger"
          WHERE l.token_hash = ?
          ORDER BY i.rowid LIMIT ?`,
    args: [hash, maxPlaceNotifications],
  });
  const first = result.rows[0];
  if (!first) return 'called';
  const device = { accountId: Number(first['account_id']), id: String(first['device_id']) };
  if ((await subscriptionsOf(db, device)).length === 0) return 'called';

  // One statement, so of two calls at once only one sends.
  const claim = await db.execute({
    sql: `UPDATE place_links SET fired_at = ?
          WHERE token_hash = ? AND (fired_at IS NULL OR fired_at <= ?)`,
    args: [now, hash, now - placeQuietMs],
  });
  if (claim.rowsAffected !== 1) return 'called';

  const total = { ok: 0, gone: 0, failed: 0 };
  for (const row of result.rows) {
    const taskId = String(row['task_id']);
    const count = await sendToDevice(db, sender, device, {
      taskId,
      title: String(row['title']),
      body: String(row['body']),
      key: `place:${taskId}`,
    });
    total.ok += count.ok;
    total.gone += count.gone;
    total.failed += count.failed;
  }
  if (total.ok === 0 && total.failed > 0) {
    await db.execute({
      sql: 'UPDATE place_links SET fired_at = NULL WHERE token_hash = ? AND fired_at = ?',
      args: [hash, now],
    });
    log('error', 'place_push_failed', { device: device.id, ...total });
    return 'failed';
  }
  log('info', 'place_push_sent', { device: device.id, ...total });
  return 'sent';
}
