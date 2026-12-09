import { badRequest } from '../errors.js';

/**
 * Record types clients may sync. Devices are not in the list: they are
 * managed through /devices only.
 */
export const recordTypes = [
  'task',
  'subtask',
  'category',
  'tag',
  'taskTag',
  'reminder',
  'place',
  'setting',
  'taskTargetDevice',
  // Lists (1.9.0).
  'list',
  'listItem',
  'listPart',
  'watchLog',
  // Lessons (1.10.0).
  'semester',
  'subject',
  'classMark',
  'lecture',
  'gradeItem',
] as const;
export type RecordType = (typeof recordTypes)[number];

/** Types whose records belong to a task (`taskId`); purged with it. */
export const taskChildTypes: readonly RecordType[] = [
  'subtask',
  'reminder',
  'taskTag',
  'taskTargetDevice',
];

export const maxChangesPerPush = 500;
export const maxIdLength = 128;

export type SyncRecord = Record<string, unknown> & {
  id: string;
  updatedAt: string;
  deleted: boolean;
};

/** A validated change from a push. */
export interface Change {
  readonly type: RecordType;
  readonly record: SyncRecord;
  /** `record.updatedAt` in UTC milliseconds. */
  readonly updatedAtMs: number;
}

// UTC ISO 8601 as written by Dart's toIso8601String() and JS toISOString().
export const isoUtc = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{1,6})?Z$/;

export const isObject = (value: unknown): value is Record<string, unknown> =>
  typeof value === 'object' && value !== null && !Array.isArray(value);

/** All a sealed record may have: the rest of it is inside `enc`. */
const sealedFields = ['id', 'updatedAt', 'deleted', 'updatedByDevice', 'taskId', 'enc'];

/** What is wrong with [record]'s form, for an account sealing with [keyId] (null: not encrypted). */
function wrongForm(
  record: Record<string, unknown>,
  keyId: string | null,
): string | undefined {
  if (keyId === null) {
    return 'enc' in record ? 'record.enc: this account is not encrypted.' : undefined;
  }
  const { enc, taskId, updatedByDevice } = record;
  const extra = Object.keys(record).find((name) => !sealedFields.includes(name));
  if (extra !== undefined) return 'this account is encrypted: the record must be sealed.';
  if (typeof enc !== 'string' || !sealedPattern(keyId).test(enc)) {
    return "record.enc must be sealed with this account's key.";
  }
  const isId = (value: unknown) =>
    value === undefined ||
    value === null ||
    (typeof value === 'string' && value.length <= maxIdLength);
  return isId(taskId) && isId(updatedByDevice)
    ? undefined
    : 'record.taskId and record.updatedByDevice must be ids.';
}

const sealedPattern = (keyId: string) => new RegExp(`^1\\.${keyId}\\.[A-Za-z0-9+/]+={0,2}$`);

/**
 * Validates a push body: sealed records if the account is encrypted (with
 * [keyId]), plain ones if not (null). Throws a 400 [ApiError] naming the bad
 * change.
 */
export function parsePush(body: unknown, keyId: string | null): Change[] {
  if (!isObject(body) || !Array.isArray(body['changes'])) {
    throw badRequest('Body must be {"changes": [...]}.');
  }
  const changes: unknown[] = body['changes'];
  if (changes.length > maxChangesPerPush) {
    throw badRequest(
      `At most ${maxChangesPerPush} changes per push; send the rest in another request.`,
    );
  }
  return changes.map((change, index) => {
    const fail = (reason: string) => badRequest(`changes[${index}]: ${reason}`);
    if (!isObject(change)) throw fail('must be an object.');
    const { type, record } = change;
    if (
      typeof type !== 'string' ||
      !(recordTypes as readonly string[]).includes(type)
    ) {
      throw fail(`unknown type ${JSON.stringify(type)}.`);
    }
    if (!isObject(record)) throw fail('record must be an object.');
    const { id, updatedAt, deleted } = record;
    if (typeof id !== 'string' || id.length === 0 || id.length > maxIdLength) {
      throw fail(`record.id must be a string of 1–${maxIdLength} characters.`);
    }
    if (typeof updatedAt !== 'string' || !isoUtc.test(updatedAt)) {
      throw fail('record.updatedAt must be a UTC ISO 8601 date ending in Z.');
    }
    const updatedAtMs = Date.parse(updatedAt);
    if (Number.isNaN(updatedAtMs)) throw fail('record.updatedAt is invalid.');
    if (typeof deleted !== 'boolean') {
      throw fail('record.deleted must be true or false.');
    }
    const form = wrongForm(record, keyId);
    if (form !== undefined) throw fail(form);
    return {
      type: type as RecordType,
      record: record as SyncRecord,
      updatedAtMs,
    };
  });
}
