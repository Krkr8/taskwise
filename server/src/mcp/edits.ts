import type { SyncRecord } from '../sync/records.js';
import { ToolError, type AccountRecords, type RecordChange } from './account_records.js';
import { newId } from './ids.js';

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
