import type { SyncRecord } from '../sync/records.js';
import { ToolError, type AccountRecords, type RecordChange } from './account_records.js';
import { daysBetween, shiftDays } from './dates.js';
import { derivedId, newId } from './ids.js';
import { nextCopyDate, parseRule, type Rule } from './recurrence.js';
import { toTask, todayOf, type Task } from './tasks.js';

/**
 * The records to write for a change, as the app's repositories would write
 * them (app/lib/data/repositories/): one record per subtask, tag link and
 * reminder, and tombstones instead of deletions.
 */

/** A title or name without the space around it; empty ones are refused. */
export function cleanName(text: string, what = 'title'): string {
  const trimmed = text.trim();
  if (!trimmed) throw new ToolError(`The ${what} is empty.`);
  return trimmed;
}

export const tombstone = (type: RecordChange['type'], record: SyncRecord): RecordChange => ({
  type,
  record: { ...record, deleted: true },
});

export function newSubtasks(
  records: AccountRecords,
  taskId: string,
  titles: readonly string[],
  firstOrder = 0,
): RecordChange[] {
  return titles.map((title, index) => ({
    type: 'subtask',
    record: {
      id: newId(records.now()),
      taskId,
      title: cleanName(title, 'title of a subtask'),
      done: false,
      sortOrder: firstOrder + index,
      deleted: false,
    },
  }));
}

const newReminder = (records: AccountRecords, taskId: string, minutes: number): RecordChange => ({
  type: 'reminder',
  record: {
    id: newId(records.now()),
    taskId,
    kind: 'time',
    absoluteAt: null,
    minutesBeforeDue: minutes,
    placeId: null,
    latitude: null,
    longitude: null,
    radiusMeters: null,
    trigger: null,
    label: null,
    once: false,
    rangAt: null,
    fromMinutes: null,
    untilMinutes: null,
    deleted: false,
  },
});

/** Makes [minutes] the reminders before the due time; fixed times and places stay. */
export function reminderChanges(
  records: AccountRecords,
  taskId: string,
  existing: readonly SyncRecord[],
  minutes: readonly number[],
): RecordChange[] {
  const kept = new Set<number>();
  const removed = existing
    .filter((r) => r['kind'] === 'time' && typeof r['minutesBeforeDue'] === 'number')
    .filter((r) => {
      const before = r['minutesBeforeDue'] as number;
      if (!minutes.includes(before) || kept.has(before)) return true;
      kept.add(before);
      return false;
    });
  return [
    ...removed.map((r) => tombstone('reminder', r)),
    ...[...new Set(minutes)]
      .filter((before) => !kept.has(before))
      .map((before) => newReminder(records, taskId, before)),
  ];
}

/** Minutes before the due time of the reminder a task with a time gets by itself (`DefaultReminder` in the app). */
export async function defaultReminders(records: AccountRecords): Promise<number[]> {
  switch (await records.setting('default_reminder')) {
    case 'atDueTime':
      return [0];
    case 'min15':
      return [15];
    default:
      return [];
  }
}

/** Finds the tags with these names, whatever their capitals, and makes the missing ones. */
export async function findOrCreateTags(
  records: AccountRecords,
  names: readonly string[],
): Promise<{ ids: string[]; changes: RecordChange[] }> {
  if (names.length === 0) return { ids: [], changes: [] };
  const known = new Map(
    (await records.list('tag')).map((tag) => [String(tag['name'] ?? '').toLowerCase(), tag.id]),
  );
  const changes: RecordChange[] = [];
  const ids = names.map((raw) => {
    const name = cleanName(raw, 'name of a tag');
    const found = known.get(name.toLowerCase());
    if (found !== undefined) return found;
    const id = newId(records.now());
    known.set(name.toLowerCase(), id);
    changes.push({ type: 'tag', record: { id, name, deleted: false } });
    return id;
  });
  return { ids: [...new Set(ids)], changes };
}

/**
 * Makes [tagIds] exactly the task's tags. [links] are all of its links, the
 * deleted ones too: a link that comes back is the old one (`setTaskTags`).
 */
export function tagLinkChanges(
  records: AccountRecords,
  taskId: string,
  links: readonly SyncRecord[],
  tagIds: readonly string[],
): RecordChange[] {
  const linked = new Set<string>();
  const changes: RecordChange[] = [];
  // Live ones first, so that one of those is kept if a tag is linked twice.
  for (const link of [...links].sort((a, b) => Number(a.deleted) - Number(b.deleted))) {
    const tagId = String(link['tagId']);
    const keep = tagIds.includes(tagId) && !linked.has(tagId);
    if (keep) linked.add(tagId);
    if (link.deleted === keep) changes.push({ type: 'taskTag', record: { ...link, deleted: !keep } });
  }
  for (const tagId of tagIds.filter((id) => !linked.has(id))) {
    changes.push({
      type: 'taskTag',
      record: { id: newId(records.now()), taskId, tagId, deleted: false },
    });
  }
  return changes;
}

/**
 * What completing a task writes: the finished task, and the next copy if it
 * repeats. A rule that can't be read stays, without a next copy, as in the app.
 */
export async function completion(
  records: AccountRecords,
  record: SyncRecord,
  { skipped = false } = {},
): Promise<{ changes: RecordChange[]; repeats: boolean; next: Task | undefined }> {
  const rule = parseRule(toTask(record).recurrenceRule);
  const next = rule && (await nextCopy(records, record, rule));
  const done: RecordChange = {
    type: 'task',
    record: {
      ...record,
      done: true,
      skipped,
      completedAt: new Date(records.now()).toISOString(),
      ...(rule ? { recurrenceRule: null } : {}),
    },
  };
  return {
    changes: [done, ...(next?.changes ?? [])],
    repeats: rule !== undefined,
    next: next?.copy,
  };
}

/**
 * The next copy of a repeating task that is being completed, or undefined if
 * the series has ended: what `TaskRepository._spawnNext` in the app makes.
 *
 * The ids come from the task and the date, so a device that makes the same
 * copy before it syncs makes the same records. One that is there already is
 * left as it is (it may have been changed since), and one that was removed,
 * by Undo, comes back. [copy] is the task as it will be.
 */
export async function nextCopy(
  records: AccountRecords,
  record: SyncRecord,
  rule: Rule,
): Promise<{ copy: Task; changes: RecordChange[] } | undefined> {
  const { dueDate: due } = toTask(record);
  const { today, zone } = await todayOf(records);
  const dueDate = nextCopyDate(rule, due, today);
  if (dueDate === null) return undefined;
  const id = derivedId(`${record.id}/${dueDate}`);
  const shift = due === null ? 0 : daysBetween(due, dueDate);

  const childrenOf = async (
    type: 'subtask' | 'taskTag' | 'taskTargetDevice' | 'reminder',
    copyId: (child: SyncRecord) => string,
    fields: (child: SyncRecord) => object = () => ({}),
  ): Promise<RecordChange[]> =>
    (await records.ofTasks(type, [record.id])).map((child) => ({
      type,
      record: { ...child, ...fields(child), id: derivedId(`${id}/${copyId(child)}`), taskId: id },
    }));

  const copies: RecordChange[] = [
    {
      type: 'task',
      record: {
        ...record,
        id,
        dueDate,
        done: false,
        skipped: false,
        completedAt: null,
        // Its place in "My order" (`orderOf` in shared).
        position: record['position'] ?? Date.parse(toTask(record).createdAt),
        createdAt: new Date(records.now()).toISOString(),
        deleted: false,
      },
    },
    ...(await childrenOf('subtask', (s) => `s/${s.id}`, () => ({ done: false }))),
    ...(await childrenOf('taskTag', (link) => `t/${link['tagId']}`)),
    ...(await childrenOf('taskTargetDevice', (target) => `d/${target['deviceId']}`)),
    ...(await childrenOf('reminder', (r) => `r/${r.id}`, ({ absoluteAt: at }) => ({
      // One that rings once does so for every copy.
      rangAt: null,
      ...(typeof at === 'string'
        ? { absoluteAt: new Date(shiftDays(Date.parse(at), shift, zone)).toISOString() }
        : {}),
    }))),
  ];

  const changes: RecordChange[] = [];
  let copy = toTask({ ...copies[0]!.record, updatedAt: '' });
  for (const type of new Set(copies.map((copy) => copy.type))) {
    // By id: a tag that is linked twice is copied once.
    const wanted = new Map(copies.filter((c) => c.type === type).map((c) => [c.record.id, c.record]));
    const existing = new Map((await records.getAll(type, [...wanted.keys()])).map((r) => [r.id, r]));
    for (const [key, made] of wanted) {
      const old = existing.get(key);
      if (old && !old.deleted) {
        if (type === 'task') copy = toTask(old);
        continue;
      }
      changes.push({ type, record: { ...made, updatedAt: old?.updatedAt } });
    }
  }
  return { copy, changes };
}

/**
 * The copy that completing a task made, or if that one is done too, the copy
 * it made in turn, and so on: the one that repeats now, if any does. A copy's
 * id tells where it comes from, as long as its date is the one it was made for.
 */
export async function latestCopy(records: AccountRecords, id: string): Promise<Task | undefined> {
  const tasks = (await records.list('task')).map(toTask);
  const byId = new Map(tasks.map((task) => [task.id, task]));
  const dates = new Set(tasks.flatMap((task) => task.dueDate ?? []));
  const copyOf = (from: string) => {
    for (const date of dates) {
      const copy = byId.get(derivedId(`${from}/${date}`));
      if (copy?.dueDate === date) return copy;
    }
    return undefined;
  };
  let copy = copyOf(id);
  for (let next = copy; next?.done; copy = next ?? copy) next = copyOf(next.id);
  return copy;
}
