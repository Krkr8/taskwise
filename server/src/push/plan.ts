import { addDays, atLocalTime, localTime } from '../mcp/dates.js';
import { nextAfter, parseRule } from '../mcp/recurrence.js';
import type { Task } from '../mcp/tasks.js';
import type { SyncRecord } from '../sync/records.js';

/**
 * When a task's reminders ring, as `planNotifications` and `buildPushPlan` in
 * shared/lib/src/logic/ work it out for the apps. The server needs it for the
 * tasks it changes itself (Claude's, and Done on a browser reminder).
 *
 * Both sides are checked against shared/test/fixtures/push_plan.json. Change
 * one only together with the other: with other keys a reminder rings twice.
 */

const horizonDays = 60;
/** How long a due reminder stays in a plan (`pushPlanKeepDue`). */
const keepDueMs = 60 * 60 * 1000;

export interface PlannedReminder {
  readonly key: string;
  readonly fireAt: number;
  /** The date of the task it belongs to. */
  readonly occurrence: string;
}

/** FNV-1a over UTF-16 code units, 31 bits (`_stableId` in shared). */
function stableId(text: string): string {
  let hash = 0x811c9dc5;
  for (let i = 0; i < text.length; i++) {
    hash = Math.imul(hash ^ text.charCodeAt(i), 0x01000193);
  }
  return String(hash & 0x7fffffff);
}

/** The key of a reminder's push for one date of its task; null: one at a fixed time. */
export const reminderKey = (reminderId: string, occurrence: string | null): string =>
  stableId(`${reminderId}@${occurrence ?? 'abs'}`);

export function planTask(
  task: Task,
  reminders: readonly SyncRecord[],
  { now, zone, allDayMinutes }: { now: number; zone: string; allDayMinutes: number },
): PlannedReminder[] {
  if (task.deleted || task.done) return [];
  const until = now + horizonDays * 24 * 60 * 60 * 1000;
  const today = localTime(now, zone).date;
  const plan: PlannedReminder[] = [];
  for (const reminder of reminders) {
    if (reminder.deleted || reminder['kind'] !== 'time' || reminder['taskId'] !== task.id) continue;
    const { absoluteAt, minutesBeforeDue: before } = reminder;
    if (typeof absoluteAt === 'string') {
      const fireAt = Date.parse(absoluteAt);
      const occurrence = localTime(fireAt, zone).date;
      plan.push({ key: reminderKey(reminder.id, null), fireAt, occurrence });
      continue;
    }
    if (typeof before !== 'number' || task.dueDate === null) continue;
    const dueMinutes = task.dueTimeMinutes ?? allDayMinutes;
    for (const occurrence of occurrences(task, before)) {
      plan.push({
        key: reminderKey(reminder.id, occurrence),
        fireAt: atLocalTime(occurrence, dueMinutes - before, zone),
        occurrence,
      });
    }
  }
  return plan
    .filter(({ fireAt }) => fireAt > now - keepDueMs && fireAt <= until)
    .sort((a, b) => a.fireAt - b.fireAt || Number(a.key) - Number(b.key));

  /** The due date, and for a repeating task the ones after it that can ring by [until]. */
  function* occurrences({ dueDate, recurrenceRule }: Task, before: number): Generator<string> {
    const due = dueDate!;
    yield due;
    const rule = parseRule(recurrenceRule);
    if (!rule) return;
    const last = addDays(localTime(until, zone).date, Math.trunc(before / (24 * 60)) + 1);
    let date = nextAfter(rule, due < today ? addDays(today, -1) : due);
    while (date !== null && date <= last) {
      yield date;
      date = nextAfter(rule, date);
    }
  }
}

/** How a device's reminders are written: the apps' settings aren't on the server. */
export interface TextStyle {
  readonly arabic: boolean;
  readonly hours24: boolean;
}

const arabicLetters = /[\u0600-\u06ff]/;

/**
 * The style of the reminders an app planned for the same device ([bodies]).
 * Without any, the language is the task's own.
 */
export function styleOf(bodies: readonly string[], title: string): TextStyle {
  const timed = bodies.find((body) => /\d:\d\d/.test(body));
  return {
    arabic: arabicLetters.test(bodies[0] ?? title),
    hours24: timed !== undefined && !/\d:\d\d\s*(AM|PM|ص|م)/.test(timed),
  };
}

/** "Due: Today, 5:00 PM", like `notificationBody` in the app. */
export function reminderText(
  { arabic, hours24 }: TextStyle,
  task: Task,
  { occurrence, fireAt }: PlannedReminder,
  zone: string,
): string {
  if (task.dueDate === null) return arabic ? 'تذكير' : 'Reminder';
  const fireDate = localTime(fireAt, zone).date;
  const format = (options: Intl.DateTimeFormatOptions, ms: number) =>
    new Intl.DateTimeFormat(arabic ? 'ar' : 'en-US', {
      ...options,
      timeZone: 'UTC',
      calendar: 'gregory',
      numberingSystem: 'latn',
    }).format(ms);
  const day =
    occurrence === fireDate
      ? arabic ? 'اليوم' : 'Today'
      : occurrence === addDays(fireDate, 1)
        ? arabic ? 'غدًا' : 'Tomorrow'
        : occurrence === addDays(fireDate, -1)
          ? arabic ? 'أمس' : 'Yesterday'
          : format(
              {
                weekday: 'short',
                month: 'short',
                day: 'numeric',
                ...(occurrence.slice(0, 4) === fireDate.slice(0, 4) ? {} : { year: 'numeric' }),
              },
              Date.parse(occurrence),
            );
  const minutes = task.dueTimeMinutes;
  const time =
    minutes === null
      ? ''
      : `, ${format(
          { hour: hours24 ? '2-digit' : 'numeric', minute: '2-digit', hourCycle: hours24 ? 'h23' : 'h12' },
          minutes * 60_000,
        )}`;
  return arabic ? `الموعد: ${day}${time}` : `Due: ${day}${time}`;
}
