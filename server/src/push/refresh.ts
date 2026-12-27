import type { Client } from '@libsql/client';

import { DeviceStore } from '../devices.js';
import { log } from '../log.js';
import { AccountRecords } from '../mcp/account_records.js';
import { isZone } from '../mcp/dates.js';
import { toTask } from '../mcp/tasks.js';
import { planTask, reminderText, styleOf } from './plan.js';
import { queueDueItems, type PushScheduler } from './schedule.js';
import { plannedBodies, replacePlan } from './store.js';

/**
 * Plans the reminders of tasks the server changed itself, for every browser
 * of the account that gets them. The apps do this for their own changes, and
 * for these too once they have synced; until then only the server knows them.
 *
 * Not for encrypted accounts, whose tasks the server can't read. Never
 * throws: the change is stored already.
 */
export async function refreshTaskReminders(
  db: Client,
  scheduler: PushScheduler,
  now: number,
  accountId: number,
  taskIds: readonly string[],
): Promise<void> {
  if (taskIds.length === 0) return;
  try {
    const devices = (await new DeviceStore(db, () => now, accountId).list()).filter(
      (d) => d.type === 'web' && d.revokedAt === null && d.pushEnabled,
    );
    if (devices.length === 0) return;
    const records = new AccountRecords(db, accountId, '', () => now);
    const [tasks, reminders, targets] = await Promise.all([
      records.getAll('task', taskIds),
      records.ofTasks('reminder', taskIds),
      records.ofTasks('taskTargetDevice', taskIds),
    ]);
    for (const device of devices) {
      const { timeZone: zone, allDayMinutes } = device;
      // Without these the apps don't plan for it either.
      if (zone === null || !isZone(zone) || allDayMinutes === null) continue;
      const bodies = await plannedBodies(db, device);
      const items = tasks
        .filter(
          (task) =>
            task['notifyAllDevices'] !== false ||
            targets.some((t) => t['taskId'] === task.id && t['deviceId'] === device.id),
        )
        .flatMap((record) => {
          const task = toTask(record);
          const style = styleOf(bodies, task.title);
          return planTask(task, reminders, { now, zone, allDayMinutes }).map((planned) => ({
            key: planned.key,
            fireAt: planned.fireAt,
            taskId: task.id,
            title: task.title,
            body: reminderText(style, task, planned, zone),
          }));
        });
      await replacePlan(db, device, null, items, taskIds);
      await queueDueItems(db, scheduler, now, device);
    }
  } catch (error) {
    // Only the kind of error: its message could quote a task.
    log('error', 'push_refresh_failed', {
      account: accountId,
      error: error instanceof Error ? error.name : 'unknown',
    });
  }
}
