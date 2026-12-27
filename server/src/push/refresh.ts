import type { Client } from '@libsql/client';

import { DeviceStore } from '../devices.js';
import { log } from '../log.js';
import { AccountRecords } from '../mcp/account_records.js';
import { addDays, isZone, localTime } from '../mcp/dates.js';
import { toItem, type Item } from '../mcp/lists.js';
import { nextAfter, parseRule } from '../mcp/recurrence.js';
import { toTask, type Task } from '../mcp/tasks.js';
import type { SyncRecord } from '../sync/records.js';
import { planTask, reminderText, styleOf, type TextStyle } from './plan.js';
import { queueDueItems, type PushScheduler } from './schedule.js';
import { plannedBodies, replacePlan } from './store.js';

/** What was changed, by id. */
export interface Changed {
  readonly tasks?: readonly string[];
  /** Items of the Lists tab. */
  readonly items?: readonly string[];
}

/** Something to plan for a device: a task, or what stands for one. */
interface Source {
  readonly task: Task;
  readonly reminders: readonly SyncRecord[];
  readonly title: (style: TextStyle) => string;
}

/**
 * Plans the reminders of what the server changed itself, for every browser
 * of the account that gets them. The apps do this for their own changes, and
 * for these too once they have synced; until then only the server knows them.
 *
 * Not for encrypted accounts, whose records the server can't read. Never
 * throws: the change is stored already.
 */
export async function refreshReminders(
  db: Client,
  scheduler: PushScheduler,
  now: number,
  accountId: number,
  { tasks: taskIds = [], items: itemIds = [] }: Changed,
): Promise<void> {
  if (taskIds.length + itemIds.length === 0) return;
  try {
    const devices = (await new DeviceStore(db, () => now, accountId).list()).filter(
      (d) => d.type === 'web' && d.revokedAt === null && d.pushEnabled,
    );
    if (devices.length === 0) return;
    const records = new AccountRecords(db, accountId, '', () => now);
    const [tasks, reminders, targets, series] = await Promise.all([
      records.getAll('task', taskIds),
      records.ofTasks('reminder', taskIds),
      records.ofTasks('taskTargetDevice', taskIds),
      seriesWithReminder(records, itemIds),
    ]);
    const planned = [...taskIds, ...itemIds.map(listTaskId)];
    for (const device of devices) {
      const { timeZone: zone, allDayMinutes } = device;
      // Without these the apps don't plan for it either.
      if (zone === null || !isZone(zone) || allDayMinutes === null) continue;
      const bodies = await plannedBodies(db, device);
      const sources: Source[] = [
        ...tasks
          .filter(
            (task) =>
              task['notifyAllDevices'] !== false ||
              targets.some((t) => t['taskId'] === task.id && t['deviceId'] === device.id),
          )
          .map(toTask)
          .map((task) => ({ task, reminders, title: () => task.title })),
        ...series.flatMap((item) => seriesSource(item, localTime(now, zone).date)),
      ];
      const items = sources.flatMap(({ task, reminders: own, title }) => {
        const style = styleOf(bodies, task.title);
        return planTask(task, own, { now, zone, allDayMinutes }).map((reminder) => ({
          key: reminder.key,
          fireAt: reminder.fireAt,
          taskId: task.id,
          title: title(style),
          body: reminderText(style, task, reminder, zone),
        }));
      });
      await replacePlan(db, device, null, items, planned);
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

/** `listTaskId` in shared: what the reminders of a list item have for a task id. */
const listTaskId = (itemId: string): string => `list:${itemId}`;

/** Those of these items that have a reminder for new episodes, on lists that are there. */
async function seriesWithReminder(records: AccountRecords, ids: readonly string[]): Promise<Item[]> {
  const items = (await records.getAll('listItem', ids))
    .map(toItem)
    .filter((item) => !item.deleted && item.schedule?.remind);
  const lists = await records.getAll('list', [...new Set(items.map((item) => item.listId))]);
  return items.filter((item) => lists.some((list) => list.id === item.listId && !list.deleted));
}

/**
 * A series with new episodes, as the task and reminder that the planner
 * understands: `listReminderSources` in shared.
 */
export function seriesSource(item: Item, today: string): Source[] {
  const { schedule } = item;
  const rule = parseRule(schedule?.rule ?? null);
  const next = rule && nextAfter(rule, addDays(today, -1));
  if (!schedule || !next) return [];
  const id = listTaskId(item.id);
  const at = { updatedAt: item.createdAt, deleted: false };
  return [
    {
      task: toTask({
        id,
        title: item.title,
        dueDate: next,
        dueTimeMinutes: schedule.minutes,
        recurrenceRule: schedule.rule,
        ...at,
      }),
      reminders: [{ id: `${id}:r`, taskId: id, kind: 'time', minutesBeforeDue: 0, ...at }],
      // `listsNewEpisode` in the app.
      title: ({ arabic }) =>
        arabic ? `حلقة جديدة: ${item.title}` : `New episode: ${item.title}`,
    },
  ];
}
