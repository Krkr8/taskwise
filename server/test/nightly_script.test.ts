import { createClient, type Client } from '@libsql/client';
import { beforeEach, describe, expect, it } from 'vitest';

import { copyAsFile, listCopies } from '../scripts/nightly.js';
import { migrate } from '../src/db/migrations.js';
import { backup } from '../src/sync/backup.js';

const night = Date.UTC(2026, 11, 26, 3);

describe('npm run nightly', () => {
  let db: Client;

  const account = (id: number) =>
    db.execute({
      sql: `INSERT INTO accounts (id, username, username_key, password_hash, created_at)
            VALUES (?, ?, ?, 'hash', 0)`,
      args: [id, `user${id}`, `user${id}`],
    });

  const record = (accountId: number, seq: number, id: string, fields: object) =>
    db.execute({
      sql: `INSERT INTO records (account_id, type, id, seq, updated_at, deleted, data)
            VALUES (?, 'task', ?, ?, 1, ?, ?)`,
      args: [
        accountId,
        id,
        seq,
        'deleted' in fields ? 1 : 0,
        JSON.stringify({ id, updatedAt: '2026-12-25T10:00:00.000Z', ...fields }),
      ],
    });

  beforeEach(async () => {
    db = createClient({ url: ':memory:' });
    await migrate(db);
    await account(1);
    await account(2);
    await record(1, 1, 'a', { title: 'Mine' });
    await record(1, 2, 'b', { title: 'Gone', deleted: true });
    await record(2, 3, 'c', { title: 'Theirs' });
  });

  it('lists the copies of every account, the newest first', async () => {
    await backup(db, night);
    await backup(db, night + 1000);
    expect(await listCopies(db)).toEqual([
      { id: 4, accountId: 2, createdAt: new Date(night + 1000), records: 1 },
      { id: 3, accountId: 1, createdAt: new Date(night + 1000), records: 2 },
      { id: 2, accountId: 2, createdAt: new Date(night), records: 1 },
      { id: 1, accountId: 1, createdAt: new Date(night), records: 2 },
    ]);
  });

  it("saves one account's copy in the format the app imports", async () => {
    await backup(db, night);
    expect(JSON.parse((await copyAsFile(db, 1))!)).toEqual({
      format: 'taskwise-backup',
      version: 1,
      createdAt: '2026-12-26T03:00:00.000Z',
      records: [
        {
          type: 'task',
          record: { id: 'a', updatedAt: '2026-12-25T10:00:00.000Z', title: 'Mine' },
        },
      ],
    });
    expect(await copyAsFile(db, 99)).toBeUndefined();
  });

  it('gives a copy made before it had a format the same form', async () => {
    await db.execute({
      sql: 'INSERT INTO backups (account_id, created_at, data) VALUES (1, ?, ?)',
      args: [
        night,
        JSON.stringify({
          createdAt: '2026-12-26T03:00:00.000Z',
          seq: 2,
          records: [{ type: 'task', seq: 1, record: { id: 'a', title: 'Mine' } }],
        }),
      ],
    });
    expect(JSON.parse((await copyAsFile(db, 1))!)).toEqual({
      format: 'taskwise-backup',
      version: 1,
      createdAt: '2026-12-26T03:00:00.000Z',
      records: [{ type: 'task', record: { id: 'a', title: 'Mine' } }],
    });
  });
});
