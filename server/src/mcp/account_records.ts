import type { Client, InValue, ResultSet } from '@libsql/client';

import { DeviceStore } from '../devices.js';
import { ApiError } from '../errors.js';
import {
  maxChangesPerPush,
  parsePush,
  type RecordType,
  type SyncRecord,
} from '../sync/records.js';
import { push } from '../sync/store.js';
import { isZone } from './dates.js';

/** Something the person (or Claude) should be told; its text is the tool's answer. */
export class ToolError extends Error {}

/** Something changed between reading and writing; nothing was stored, and the tool can run again. */
export class ChangedMeanwhile extends ToolError {
  constructor() {
    super('This is being changed by a device at the same moment. Read it again, then retry.');
  }
}

export const encryptedAccount = (): ToolError =>
  new ToolError(
    'This account is encrypted: the server cannot read or change what is in it, so you cannot either. ' +
      'Encryption can be turned off in Taskwise under Settings. Do not ask for the encryption key.',
  );

export interface RecordChange {
  readonly type: RecordType;
  /** The whole record; `updatedAt` and `updatedByDevice` are set by [AccountRecords.write]. */
  readonly record: Record<string, unknown> & { id: string; deleted: boolean };
}

/**
 * The records of one account, and the only way the tools reach the database.
 * All of the connector's SQL on `records` is here, and every statement names
 * the account.
 *
 * One object is for one run of one tool: it remembers what the tool has read,
 * and [write] only writes if that is still how things are.
 */
export class AccountRecords {
  /** The sequence number each record had when it was read first, by type and id; 0: it wasn't there. */
  private readonly read = new Map<string, number>();
  /** What [write] changed that has reminders, by id; a task's own reminders and devices count as the task. */
  readonly changed = {
    tasks: new Set<string>(),
    items: new Set<string>(),
    semesters: new Set<string>(),
    subjects: new Set<string>(),
    gradeItems: new Set<string>(),
  };
  /** The highest sequence number in a list of all records of a type. */
  private readonly listed = new Map<RecordType, number>();

  constructor(
    private readonly db: Client,
    private readonly accountId: number,
    /** Stamped on what is written, where devices put their id. */
    private readonly writerId: string,
    readonly now: () => number,
  ) {}

  /** One record, deleted ones too. */
  async get(type: RecordType, id: string): Promise<SyncRecord | undefined> {
    const result = await this.db.execute({
      sql: 'SELECT seq, data FROM records WHERE account_id = ? AND type = ? AND id = ?',
      args: [this.accountId, type, id],
    });
    return this.parsed(type, result)[0];
  }

  /** The records with these ids, deleted ones too. */
  async getAll(type: RecordType, ids: readonly string[]): Promise<SyncRecord[]> {
    if (ids.length === 0) return [];
    const result = await this.db.execute({
      sql: `SELECT seq, data FROM records WHERE account_id = ? AND type = ?
              AND id IN (${ids.map(() => '?').join(', ')})`,
      args: [this.accountId, type, ...ids],
    });
    return this.parsed(type, result);
  }

  /** All records of a type that aren't deleted. */
  async list(type: RecordType): Promise<SyncRecord[]> {
    const result = await this.db.execute({
      sql: 'SELECT seq, data FROM records WHERE account_id = ? AND type = ? AND deleted = 0',
      args: [this.accountId, type],
    });
    if (!this.listed.has(type)) {
      const seqs = result.rows.map((row) => Number(row['seq']));
      this.listed.set(type, seqs.reduce((a, b) => Math.max(a, b), 0));
    }
    return this.parsed(type, result);
  }

  /** The records of a type that belong to one of these tasks; with [deleted], those too. */
  ofTasks(
    type: RecordType,
    taskIds: readonly string[],
    options: { deleted?: boolean } = {},
  ): Promise<SyncRecord[]> {
    return this.childrenOf(type, 'taskId', taskIds, options);
  }

  /** The records of a type whose [parent] is one of [ids]; with [deleted], those too. */
  async childrenOf(
    type: RecordType,
    parent: 'taskId' | 'listId' | 'itemId' | 'semesterId' | 'subjectId',
    ids: readonly string[],
    { deleted = false } = {},
  ): Promise<SyncRecord[]> {
    if (ids.length === 0) return [];
    const result = await this.db.execute({
      sql: `SELECT seq, data FROM records WHERE account_id = ? AND type = ?
              ${deleted ? '' : 'AND deleted = 0'}
              AND json_extract(data, ?) IN (SELECT value FROM json_each(?))`,
      args: [this.accountId, type, `$.${parent}`, JSON.stringify(ids)],
    });
    return this.parsed(type, result);
  }

  private parsed(type: RecordType, result: ResultSet): SyncRecord[] {
    return result.rows.map((row) => {
      const record = JSON.parse(String(row['data'])) as SyncRecord;
      const key = keyOf(type, record.id);
      if (!this.read.has(key)) this.read.set(key, Number(row['seq']));
      return record;
    });
  }

  /** A synced setting's value, if it was ever set. */
  async setting(key: string): Promise<string | undefined> {
    const record = await this.get('setting', key);
    const value = record && !record.deleted ? record['value'] : undefined;
    return typeof value === 'string' ? value : undefined;
  }

  /** The time zone of the device used last (that has told its zone), else UTC. */
  async timeZone(): Promise<{ name: string; known: boolean }> {
    const devices = await new DeviceStore(this.db, this.now, this.accountId).list();
    const last = devices
      .filter((d) => d.revokedAt === null && d.timeZone !== null && isZone(d.timeZone))
      .sort((a, b) => (b.lastSeenAt ?? 0) - (a.lastSeenAt ?? 0))[0];
    return last ? { name: last.timeZone!, known: true } : { name: 'UTC', known: false };
  }

  /**
   * Stores changes the way a device's push does, all or nothing, so the
   * devices pull them like any other change. Each is stamped later than what
   * it replaces: a device whose clock runs ahead can't make it lose.
   *
   * Throws [ChangedMeanwhile], and stores nothing, if one of these records
   * isn't as the tool read it, or if a tag or category is to be made and there
   * are new ones since the tool looked (they could have the same name).
   *
   * With [at], in milliseconds, the changes are stamped with that time if it
   * is later than now: things deleted together have one time, by which they
   * are found again to restore them.
   */
  async write(changes: readonly RecordChange[], { at = 0 } = {}): Promise<void> {
    if (changes.length === 0) return;
    if (changes.length > maxChangesPerPush) {
      throw new ToolError('This is too much to change at once here. It works in Taskwise.');
    }
    const time = Math.max(this.now(), at);
    const stamped = changes.map(({ type, record }) => {
      const before = typeof record['updatedAt'] === 'string' ? Date.parse(record['updatedAt']) : 0;
      return {
        type,
        record: {
          ...record,
          updatedAt: new Date(Math.max(time, (before || 0) + 1)).toISOString(),
          updatedByDevice: this.writerId,
        },
      };
    });
    const guard = this.guard(changes);
    // Runs in the transaction `push` writes in, before its statements.
    const guarded = {
      batch: async (statements, mode) =>
        (await this.db.batch([guard, ...statements], mode)).slice(1),
    } as Pick<Client, 'batch'> as Client;
    let result;
    try {
      // No key: if the account has just been encrypted, `push` stores nothing.
      result = await push(
        guarded,
        this.accountId,
        this.writerId,
        null,
        parsePush({ changes: stamped }, null),
      );
    } catch (error) {
      if (error instanceof ApiError && error.code === 'encryption_key') throw encryptedAccount();
      // The guard's own failure, and nothing else: after a lost connection the
      // changes may be stored, and trying again would make things twice.
      throw String(error).includes('malformed JSON') ? new ChangedMeanwhile() : error;
    }
    // Can't happen: each change is newer than what it replaces, which is what was read.
    if (result.results.some((r) => r.status === 'stale')) throw new Error('stale');
    for (const { type, record } of changes) {
      switch (type) {
        case 'task':
          this.changed.tasks.add(record.id);
          break;
        case 'reminder':
        case 'taskTargetDevice':
          this.changed.tasks.add(String(record['taskId']));
          break;
        case 'listItem':
          this.changed.items.add(record.id);
          break;
        case 'semester':
          this.changed.semesters.add(record.id);
          break;
        case 'subject':
          this.changed.subjects.add(record.id);
          break;
        case 'classMark':
          this.changed.subjects.add(String(record['subjectId']));
          break;
        case 'gradeItem':
          this.changed.gradeItems.add(record.id);
          break;
      }
    }
  }

  /**
   * A statement that fails ("malformed JSON"), and its transaction with it, if
   * something that [changes] rest on is no longer as it was read.
   */
  private guard(changes: readonly RecordChange[]): { sql: string; args: InValue[] } {
    const expected = changes.map(({ type, record }) => [
      type,
      record.id,
      this.read.get(keyOf(type, record.id)) ?? 0,
    ]);
    const named = (['tag', 'category'] as const)
      .filter((type) => expected.some(([t, , seq]) => t === type && seq === 0))
      .map((type) => [type, this.listed.get(type) ?? 0]);
    return {
      sql: `SELECT json(CASE WHEN EXISTS (
                SELECT 1 FROM json_each(?) AS e LEFT JOIN records AS r
                  ON r.account_id = ? AND r.type = json_extract(e.value, '$[0]')
                     AND r.id = json_extract(e.value, '$[1]')
                WHERE COALESCE(r.seq, 0) <> json_extract(e.value, '$[2]')
              ) OR EXISTS (
                SELECT 1 FROM json_each(?) AS n JOIN records AS r
                  ON r.account_id = ? AND r.type = json_extract(n.value, '$[0]')
                     AND r.deleted = 0 AND r.seq > json_extract(n.value, '$[1]')
              ) THEN 'changed' ELSE 'true' END)`,
      args: [JSON.stringify(expected), this.accountId, JSON.stringify(named), this.accountId],
    };
  }
}

/** How often [withRecords] tries. */
const attempts = 5;

/**
 * Runs [work], which writes once and at its end. While devices, or other
 * calls, keep changing what it works on, it starts over from how things are
 * then: nothing was stored.
 */
export async function withRecords<T>(
  records: () => AccountRecords,
  work: (records: AccountRecords) => Promise<T>,
): Promise<T> {
  for (let attempt = 1; ; attempt++) {
    try {
      return await work(records());
    } catch (error) {
      if (!(error instanceof ChangedMeanwhile) || attempt === attempts) throw error;
    }
  }
}

const keyOf = (type: RecordType, id: string) => `${type}/${id}`;
