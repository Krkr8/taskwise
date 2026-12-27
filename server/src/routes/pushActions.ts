import { Hono } from 'hono';
import type { Client } from '@libsql/client';

import { readJson, stringField, type AppDeps, type AppEnv } from '../context.js';
import { ApiError, badRequest } from '../errors.js';
import { log } from '../log.js';
import { AccountRecords, ToolError, withRecords } from '../mcp/account_records.js';
import { localTime } from '../mcp/dates.js';
import { completion } from '../mcp/edits.js';
import { toTask, type Task } from '../mcp/tasks.js';
import {
  plannedKey,
  readActionToken,
  shownItem,
  snoozeItem,
  type ShownItem,
} from '../push/actions.js';
import { reminderKey } from '../push/plan.js';
import { refreshReminders } from '../push/refresh.js';
import { queueDueItems } from '../push/schedule.js';
import type { PushItemRef } from '../push/store.js';
import type { SyncRecord } from '../sync/records.js';
import { requirePush } from './push.js';

const maxSnoozeMinutes = 24 * 60;

/**
 * POST /push/act: a button on a reminder in the browser. The service worker
 * has no device token; the reminder's own `act` says what it's for, so this
 * works while no page of the app is open.
 *
 * The answer's `result` is `done`, `snoozed`, or `open` when the person has to
 * look at the task in the app instead.
 */
export function pushActionRoutes(deps: AppDeps) {
  return new Hono<AppEnv>().post('/push/act', async (c) => {
    const { sender, scheduler } = requirePush(deps);
    const body = await readJson(c);
    const act = stringField(body, 'act', { max: 2000 });
    const { action, minutes } = body as Record<string, unknown>;
    if (action !== 'done' && action !== 'snooze') {
      throw badRequest('"action" must be "done" or "snooze".');
    }
    const ref = sender.sign && readActionToken(sender.sign, act);
    if (!ref) throw new ApiError(403, 'forbidden', 'This server did not send that reminder.');

    const db = c.get('db');
    const item = await shownItem(db, ref);
    if (!item) return c.json({ result: 'open' });
    if (action === 'done') {
      const changed = item.encrypted ? undefined : await complete(db, deps.now, ref, item);
      if (!changed) return c.json({ result: 'open' });
      await refreshReminders(db, scheduler, deps.now(), ref.accountId, { tasks: changed });
      log('info', 'push_done', { device: ref.deviceId });
      return c.json({ result: 'done' });
    }
    if (
      typeof minutes !== 'number' ||
      !Number.isInteger(minutes) ||
      minutes < 1 ||
      minutes > maxSnoozeMinutes
    ) {
      throw badRequest(`"minutes" must be 1 to ${maxSnoozeMinutes}.`);
    }
    const now = deps.now();
    await snoozeItem(db, ref, now + minutes * 60_000);
    await queueDueItems(db, scheduler, now, { accountId: ref.accountId, id: ref.deviceId });
    log('info', 'push_snoozed', { device: ref.deviceId, minutes });
    return c.json({ result: 'snoozed' });
  });
}

/**
 * Ticks the reminder's task off, as Done does in the apps, and returns the
 * tasks that changed. Undefined if it can't be: the task is gone, or the
 * reminder is for a later date of a repeating one.
 */
async function complete(
  db: Client,
  now: () => number,
  ref: PushItemRef,
  item: ShownItem,
): Promise<string[] | undefined> {
  try {
    return await withRecords(
      () => new AccountRecords(db, ref.accountId, ref.deviceId, now),
      async (records) => {
        const record = await records.get('task', item.taskId);
        if (!record || record.deleted) return undefined;
        const task = toTask(record);
        // A second tap, or done on another device meanwhile.
        if (task.done) return [];
        const isDue = async () =>
          isCurrent(ref, task, await records.ofTasks('reminder', [task.id]), item.timeZone);
        if (task.recurrenceRule !== null && !(await isDue())) return undefined;
        await records.write((await completion(records, record)).changes);
        return [...records.changed.tasks];
      },
    );
  } catch (error) {
    // Encrypted just now, or changing all the time.
    if (error instanceof ToolError) return undefined;
    throw error;
  }
}

/** Whether the reminder was for the date the repeating [task] is due now. */
const isCurrent = (
  ref: PushItemRef,
  { dueDate }: Task,
  reminders: readonly SyncRecord[],
  zone: string | null,
): boolean =>
  reminders.some(
    (reminder) =>
      typeof reminder['absoluteAt'] === 'string'
        ? reminderKey(reminder.id, null) === plannedKey(ref.key) &&
          localTime(Date.parse(reminder['absoluteAt']), zone ?? 'UTC').date === dueDate
        : reminderKey(reminder.id, dueDate) === plannedKey(ref.key),
  );
