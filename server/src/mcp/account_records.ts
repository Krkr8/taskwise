import type { Client } from '@libsql/client';

import { DeviceStore } from '../devices.js';
import { ApiError } from '../errors.js';
import {
  parsePush,
  type RecordType,
  type SyncRecord,
} from '../sync/records.js';
import { push } from '../sync/store.js';
import { isZone } from './dates.js';

/** Something the person (or Claude) should be told; its text is the tool's answer. */
export class ToolError extends Error {}

export const encryptedAccount = (): ToolError =>
  new ToolError(
    'This account is encrypted: the server cannot read or change its tasks, so Claude cannot either. ' +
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
 */
export class AccountRecords {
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
      sql: 'SELECT data FROM records WHERE account_id = ? AND type = ? AND id = ?',
      args: [this.accountId, type, id],
    });
    const row = result.rows[0];
    return row ? parse(row['data']) : undefined;
  }

  /** The records with these ids, deleted ones too. */
  async getAll(type: RecordType, ids: readonly string[]): Promise<SyncRecord[]> {
    if (ids.length === 0) return [];
    const result = await this.db.execute({
      sql: `SELECT data FROM records WHERE account_id = ? AND type = ?
              AND id IN (${ids.map(() => '?').join(', ')})`,
      args: [this.accountId, type, ...ids],
    });
    return result.rows.map((row) => parse(row['data']));
  }

  /** All records of a type that aren't deleted. */
  async list(type: RecordType): Promise<SyncRecord[]> {
    const result = await this.db.execute({
      sql: 'SELECT data FROM records WHERE account_id = ? AND type = ? AND deleted = 0',
      args: [this.accountId, type],
    });
    return result.rows.map((row) => parse(row['data']));
  }

  /** The records of a type that belong to one of these tasks; with [deleted], those too. */
  async ofTasks(
    type: RecordType,
    taskIds: readonly string[],
    { deleted = false } = {},
  ): Promise<SyncRecord[]> {
    if (taskIds.length === 0) return [];
    const result = await this.db.execute({
      sql: `SELECT data FROM records WHERE account_id = ? AND type = ?
              ${deleted ? '' : 'AND deleted = 0'}
              AND json_extract(data, '$.taskId') IN (${taskIds.map(() => '?').join(', ')})`,
      args: [this.accountId, type, ...taskIds],
    });
    return result.rows.map((row) => parse(row['data']));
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
   */
  async write(changes: readonly RecordChange[]): Promise<void> {
    if (changes.length === 0) return;
    const stamped = changes.map(({ type, record }) => {
      const before = typeof record['updatedAt'] === 'string' ? Date.parse(record['updatedAt']) : 0;
      return {
        type,
        record: {
          ...record,
          updatedAt: new Date(Math.max(this.now(), (before || 0) + 1)).toISOString(),
          updatedByDevice: this.writerId,
        },
      };
    });
    let result;
    try {
      // No key: if the account has just been encrypted, `push` stores nothing.
      result = await push(
        this.db,
        this.accountId,
        this.writerId,
        null,
        parsePush({ changes: stamped }, null),
      );
    } catch (error) {
      if (error instanceof ApiError && error.code === 'encryption_key') throw encryptedAccount();
      throw error;
    }
    if (result.results.some((r) => r.status === 'stale')) {
      throw new ToolError(
        'A device changed this at the same moment, so not everything was saved. Read it again, then retry what is missing.',
      );
    }
  }
}

const parse = (data: unknown) => JSON.parse(String(data)) as SyncRecord;
