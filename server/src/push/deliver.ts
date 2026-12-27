import type { Client } from '@libsql/client';

import { log } from '../log.js';
import { actionToken, isSnoozed, isStillOpen, type Sign } from './actions.js';
import type { PushMessage } from './schedule.js';
import {
  claimItem,
  deleteGoneSubscription,
  releaseItem,
  subscriptionsOf,
  type ClaimedPushItem,
  type DeviceRef,
  type PushSubscriptionRow,
} from './store.js';

/** Sends one Web Push. `'gone'`: the push service dropped the subscription. */
export interface PushSender {
  send(sub: PushSubscriptionRow, payload: string): Promise<'ok' | 'gone'>;
  /** Signs what a reminder's buttons may do; without it reminders have none. */
  readonly sign?: Sign;
}

/** A message this late sends nothing: a stale reminder is worse than none. */
export const staleAfterMs = 60 * 60 * 1000;

// Web Push payloads are limited to about 4 KB; these keep one well inside.
const maxPayloadTitle = 200;
const maxPayloadBody = 400;

function shorten(text: string, max: number): string {
  // Sealed on an encrypted account: half of it couldn't be opened.
  if (text.startsWith('enc1:')) return text;
  const chars = Array.from(text);
  return chars.length <= max ? text : `${chars.slice(0, max - 1).join('')}…`;
}

/**
 * Pushes one notification to every subscription of [device], and forgets
 * those the push service dropped. [act] lets its buttons do something
 * (push/actions.ts).
 */
export async function sendToDevice(
  db: Client,
  sender: PushSender,
  device: DeviceRef,
  item: ClaimedPushItem & { readonly key: string; readonly act?: string },
): Promise<{ ok: number; gone: number; failed: number }> {
  const subs = await subscriptionsOf(db, device);
  const payload = JSON.stringify({
    title: shorten(item.title, maxPayloadTitle),
    body: shorten(item.body, maxPayloadBody),
    taskId: item.taskId,
    key: item.key,
    act: item.act,
  });
  const results = await Promise.allSettled(
    subs.map((sub) => sender.send(sub, payload)),
  );
  const count = { ok: 0, gone: 0, failed: 0 };
  for (const [i, result] of results.entries()) {
    if (result.status === 'rejected') {
      count.failed++;
    } else if (result.value === 'gone') {
      count.gone++;
      await deleteGoneSubscription(db, subs[i]!.endpoint);
    } else {
      count.ok++;
    }
  }
  return count;
}

/**
 * Handles one queued message. The item is claimed first (marked sent only if
 * it is still unsent with this fire time), so an edited, deleted or already
 * sent item sends nothing (`'skipped'`), and a message delivered twice sends
 * once. If every subscription fails, the claim is undone and this throws, so
 * the queue tries again.
 *
 * Claim before send, on purpose: if the function dies between the claim and
 * the push (a crash or a timeout), that reminder is lost, never sent twice.
 * The queue's retry finds it claimed and skips it.
 */
export async function deliverPushItem(
  db: Client,
  sender: PushSender,
  msg: PushMessage,
  now: number,
): Promise<'sent' | 'stale' | 'skipped'> {
  const item = await claimItem(db, msg, now);
  if (!item) return 'skipped';

  const lateMs = now - msg.fireAt;
  if (lateMs > staleAfterMs) {
    log('warn', 'push_stale', {
      device: msg.deviceId,
      lateMinutes: Math.round(lateMs / 60000),
    });
    return 'stale';
  }

  if (isSnoozed(msg.key) && !(await isStillOpen(db, msg.accountId, item.taskId))) {
    return 'skipped';
  }

  const { ok, gone, failed } = await sendToDevice(
    db,
    sender,
    { accountId: msg.accountId, id: msg.deviceId },
    { ...item, key: msg.key, ...(sender.sign && { act: actionToken(sender.sign, msg) }) },
  );
  if (ok + gone + failed === 0) {
    log('info', 'push_no_subscription', { device: msg.deviceId });
    return 'skipped';
  }
  if (ok === 0 && failed > 0) {
    await releaseItem(db, msg, now);
    log('error', 'push_failed', { device: msg.deviceId, gone, failed });
    throw new Error('Web Push failed for every subscription.');
  }
  log('info', 'push_sent', { device: msg.deviceId, ok, gone, failed });
  return ok > 0 ? 'sent' : 'skipped';
}
