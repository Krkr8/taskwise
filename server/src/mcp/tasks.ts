import type { SyncRecord } from '../sync/records.js';
import { ToolError, type AccountRecords } from './account_records.js';
import { addDays, localTime, timeText, weekdayOf } from './dates.js';
import { describeRule, parseRule } from './recurrence.js';

/**
 * Tasks as the connector sees them. The app's rules live in Dart (`shared/`
 * and `TaskRepository`); what is needed of them here is mirrored, and says so.
 */

/** Lowest to highest, like `Priority` in shared. */
export const priorities = ['none', 'low', 'medium', 'high'] as const;
export type Priority = (typeof priorities)[number];

export interface Task {
  readonly id: string;
  readonly title: string;
  readonly notes: string;
  readonly dueDate: string | null;
  readonly dueTimeMinutes: number | null;
  readonly priority: Priority;
  readonly categoryId: string | null;
  readonly done: boolean;
  readonly skipped: boolean;
  readonly completedAt: string | null;
  readonly recurrenceRule: string | null;
  readonly createdAt: string;
  readonly updatedAt: string;
  readonly deleted: boolean;
}

/** Reads a task record with the same fallbacks as `Task.fromJson` in shared. */
export function toTask(record: SyncRecord): Task {
  const text = (name: string) => {
    const value = record[name];
    return typeof value === 'string' ? value : null;
  };
  const minutes = record['dueTimeMinutes'];
  return {
    id: record.id,
    title: text('title') ?? '',
    notes: text('notes') ?? '',
    dueDate: text('dueDate'),
    dueTimeMinutes: typeof minutes === 'number' ? minutes : null,
    priority: priorities.find((p) => p === record['priority']) ?? 'none',
    categoryId: text('categoryId'),
    done: record['done'] === true,
    skipped: record['skipped'] === true,
    completedAt: text('completedAt'),
    recurrenceRule: text('recurrenceRule'),
    createdAt: text('createdAt') ?? record.updatedAt,
    updatedAt: record.updatedAt,
    deleted: record.deleted,
  };
}

/** Today for the person, and where that comes from. */
export async function todayOf(records: AccountRecords) {
  const zone = await records.timeZone();
  return {
    today: localTime(records.now(), zone.name).date,
    zone: zone.name,
    zoneFrom: zone.known
      ? 'the device used last'
      : 'no device has told its time zone, so dates are in UTC',
  };
}

/** The last day of [date]'s week; weeks start on Sunday unless the settings say otherwise. */
export async function endOfWeek(records: AccountRecords, date: string): Promise<string> {
  const setting = await records.setting('week_start');
  const start = setting === 'monday' ? 1 : setting === 'saturday' ? 6 : 7;
  return addDays(date, 6 - ((weekdayOf(date) - start + 7) % 7));
}

export const sorts = ['due', 'priority', 'title', 'created'] as const;
export type Sort = (typeof sorts)[number];

/** What the order of a list goes by. */
export type Position = Pick<
  Task,
  'dueDate' | 'dueTimeMinutes' | 'priority' | 'title' | 'createdAt' | 'id'
>;

/** Like `compareEntries` in shared/lib/src/logic/task_query.dart. */
export function compareTasks(a: Position, b: Position, sort: Sort): number {
  const compare = <T extends string | number>(x: T, y: T) => (x < y ? -1 : x > y ? 1 : 0);
  const byPriority = () => priorities.indexOf(b.priority) - priorities.indexOf(a.priority);
  const byDue = (): number => {
    if (a.dueDate === null || b.dueDate === null) {
      return a.dueDate === b.dueDate ? 0 : a.dueDate === null ? 1 : -1;
    }
    return compare(a.dueDate, b.dueDate) ||
      // All-day before timed on the same day.
      (a.dueTimeMinutes ?? -1) - (b.dueTimeMinutes ?? -1);
  };
  const created = compare(Date.parse(a.createdAt), Date.parse(b.createdAt));
  const result = {
    due: () => byDue() || byPriority(),
    priority: () => byPriority() || byDue(),
    title: () => compare(a.title.toLowerCase(), b.title.toLowerCase()),
    created: () => -created,
  }[sort]();
  // The id last, so that pages never overlap.
  return result || created || compare(a.id, b.id);
}

export const statusOf = (task: Task): 'open' | 'done' | 'skipped' =>
  !task.done ? 'open' : task.skipped ? 'skipped' : 'done';

/** Categories or tags, alphabetically. */
export async function namesOf(records: AccountRecords, type: 'category' | 'tag') {
  return (await records.list(type))
    .map((r) => ({ id: r.id, name: String(r['name'] ?? '') }))
    .sort((a, b) => a.name.toLowerCase().localeCompare(b.name.toLowerCase(), 'en'));
}

const shortNotes = 200;

/** One line per task, for lists. Leaves out what a task doesn't have. */
export async function taskLines(records: AccountRecords, tasks: readonly Task[]) {
  const ids = tasks.map((task) => task.id);
  const [categories, tags, links, subtasks] = await Promise.all([
    namesOf(records, 'category'),
    namesOf(records, 'tag'),
    records.ofTasks('taskTag', ids),
    records.ofTasks('subtask', ids),
  ]);
  return tasks.map((task) => {
    const category = categories.find((c) => c.id === task.categoryId);
    const linked = new Set(links.filter((l) => l['taskId'] === task.id).map((l) => l['tagId']));
    const tagNames = tags.filter((tag) => linked.has(tag.id)).map((tag) => tag.name);
    const steps = subtasks.filter((s) => s['taskId'] === task.id);
    const notes =
      task.notes.length > shortNotes ? `${task.notes.slice(0, shortNotes)}…` : task.notes;
    return {
      id: task.id,
      title: task.title,
      status: statusOf(task),
      ...(notes ? { notes } : {}),
      ...(task.dueDate ? { due_date: task.dueDate } : {}),
      ...(task.dueTimeMinutes !== null ? { due_time: timeText(task.dueTimeMinutes) } : {}),
      ...(task.priority !== 'none' ? { priority: task.priority } : {}),
      ...(category ? { category } : {}),
      ...(tagNames.length ? { tags: tagNames } : {}),
      ...(task.recurrenceRule ? { repeats: true } : {}),
      ...(steps.length
        ? {
            subtasks: {
              done: steps.filter((s) => s['done'] === true).length,
              total: steps.length,
            },
          }
        : {}),
    };
  });
}

/** A repeat rule for an answer; null if the task doesn't repeat. */
export function repeatOf(task: Task) {
  if (task.recurrenceRule === null) return null;
  const rule = parseRule(task.recurrenceRule);
  return rule ? describeRule(rule) : 'in a way only a newer Taskwise knows';
}

const noSuchTask = () => new ToolError('No such task.');

/** A task's record; a deleted one only with [deleted]. */
export async function taskRecord(
  records: AccountRecords,
  id: string,
  { deleted = false } = {},
): Promise<SyncRecord> {
  const record = await records.get('task', id);
  if (!record) throw noSuchTask();
  if (record.deleted && !deleted) {
    throw new ToolError('This task is deleted. restore_task brings it back.');
  }
  return record;
}

/** The longest notes one answer carries; clients cut answers at about 150,000 characters. */
const longestNotes = 100_000;

/** Everything about one task. */
export async function taskDetails(records: AccountRecords, id: string) {
  const task = toTask(await taskRecord(records, id, { deleted: true }));
  const [zone, categories, tags, links, subtasks, reminders] = await Promise.all([
    records.timeZone(),
    namesOf(records, 'category'),
    namesOf(records, 'tag'),
    records.ofTasks('taskTag', [id]),
    records.ofTasks('subtask', [id]),
    records.ofTasks('reminder', [id]),
  ]);
  const linked = new Set(links.map((l) => l['tagId']));
  const wallClock = (iso: string) => {
    const { date, minutes } = localTime(Date.parse(iso), zone.name);
    return `${date} ${timeText(minutes)}`;
  };
  return {
    id: task.id,
    ...(task.deleted ? { deleted: true } : {}),
    title: task.title,
    status: statusOf(task),
    notes: task.notes.slice(0, longestNotes),
    ...(task.notes.length > longestNotes ? { notes_cut_short: true } : {}),
    due_date: task.dueDate,
    due_time: task.dueTimeMinutes === null ? null : timeText(task.dueTimeMinutes),
    repeat: repeatOf(task),
    priority: task.priority,
    category: categories.find((c) => c.id === task.categoryId) ?? null,
    tags: tags.filter((tag) => linked.has(tag.id)),
    subtasks: subtasks
      .sort((a, b) => Number(a['sortOrder'] ?? 0) - Number(b['sortOrder'] ?? 0))
      .map((s) => ({ id: s.id, title: String(s['title'] ?? ''), done: s['done'] === true })),
    reminders: reminders
      .sort((a, b) => (a.id < b.id ? -1 : 1))
      .map((r) =>
        r['kind'] === 'location'
          ? // Not which place: the sign-in page doesn't say that places are sent.
            { type: 'location', when: r['trigger'] ?? null }
          : typeof r['absoluteAt'] === 'string'
            ? { type: 'time', at: wallClock(r['absoluteAt']) }
            : { type: 'time', minutes_before: r['minutesBeforeDue'] ?? 0 },
      ),
    created_at: wallClock(task.createdAt),
    ...(task.completedAt ? { completed_at: wallClock(task.completedAt) } : {}),
    time_zone: zone.name,
  };
}
