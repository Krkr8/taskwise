import type { RecordType, SyncRecord } from '../sync/records.js';
import type { AccountRecords, RecordChange } from './account_records.js';

/** What is in what on the Lists tab, with the field that says so. */
const contents = {
  list: [['listItem', 'listId']],
  listItem: [
    ['listPart', 'itemId'],
    ['watchLog', 'itemId'],
  ],
  semester: [['subject', 'semesterId']],
  subject: [
    ['classMark', 'subjectId'],
    ['lecture', 'subjectId'],
    ['gradeItem', 'subjectId'],
  ],
} as const satisfies Partial<Record<RecordType, readonly (readonly [RecordType, string])[]>>;

/**
 * Deletes something of the Lists tab with everything in it, all stamped with
 * one time, as the app's repositories do (`deleteList`, `deleteSemester` …):
 * by that time [restoreEntry], and Undo in the app, find what went with it.
 */
export async function deleteEntry(
  records: AccountRecords,
  type: RecordType,
  record: SyncRecord,
): Promise<void> {
  await writeTogether(records, await withContents(records, type, record, false), true);
}

/** Brings back something deleted, with what was deleted together with it. */
export async function restoreEntry(
  records: AccountRecords,
  type: RecordType,
  record: SyncRecord,
): Promise<void> {
  const at = Date.parse(record.updatedAt);
  const all = (await withContents(records, type, record, true)).filter(
    (change) => change.record.deleted && Date.parse(String(change.record['updatedAt'])) === at,
  );
  await writeTogether(records, all, false);
}

async function withContents(
  records: AccountRecords,
  type: RecordType,
  record: SyncRecord,
  deleted: boolean,
): Promise<RecordChange[]> {
  const all: RecordChange[] = [{ type, record }];
  let level: { type: RecordType; ids: string[] }[] = [{ type, ids: [record.id] }];
  while (level.length > 0) {
    const next: typeof level = [];
    for (const { type: parent, ids } of level) {
      const inside = parent in contents ? contents[parent as keyof typeof contents] : [];
      for (const [child, field] of inside) {
        const found = await records.childrenOf(child, field, ids, { deleted });
        if (found.length === 0) continue;
        all.push(...found.map((r) => ({ type: child, record: r })));
        next.push({ type: child, ids: found.map((r) => r.id) });
      }
    }
    level = next;
  }
  return all;
}

async function writeTogether(
  records: AccountRecords,
  all: readonly RecordChange[],
  deleted: boolean,
): Promise<void> {
  const newest = Math.max(...all.map((c) => Date.parse(String(c.record['updatedAt']))));
  await records.write(
    all.map((change) => ({ ...change, record: { ...change.record, deleted } })),
    { at: newest + 1 },
  );
}
