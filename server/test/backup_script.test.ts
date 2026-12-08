import { mkdtemp, readdir, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

import { createClient } from '@libsql/client';
import { describe, expect, it } from 'vitest';

import { copyDatabase, pruneBackups } from '../scripts/backup.js';
import { migrate } from '../src/db/migrations.js';

async function emptyFileDb(dir: string, name: string) {
  return createClient({ url: `file:${join(dir, name)}` });
}

describe('npm run backup', () => {
  it('copies every table, index and id counter', async () => {
    const dir = await mkdtemp(join(tmpdir(), 'taskwise-'));
    const from = await emptyFileDb(dir, 'from.db');
    await migrate(from);
    await from.batch(
      Array.from({ length: 450 }, (_, i) => ({
        sql: 'INSERT INTO backups (account_id, created_at, data) VALUES (1, ?, ?)',
        args: [i, `{"n": "${i}", "text": "تذكير"}`],
      })),
      'write',
    );
    await from.execute('DELETE FROM backups WHERE id > 400');

    const to = await emptyFileDb(dir, 'to.db');
    const counts = await copyDatabase(from, to);
    expect(counts['backups']).toBe(400);

    const names = async (db: typeof from) =>
      (
        await db.execute(
          "SELECT name FROM sqlite_master WHERE name NOT LIKE 'sqlite_%' ORDER BY name",
        )
      ).rows.map((r) => r['name']);
    expect(await names(to)).toEqual(await names(from));
    for (const table of Object.keys(counts)) {
      const all = async (db: typeof from) =>
        (await db.execute(`SELECT * FROM "${table}" ORDER BY 1`)).rows.map((r) => ({ ...r }));
      expect(await all(to), table).toEqual(await all(from));
    }

    // The copy works as a server's database, and goes on counting ids.
    await migrate(to);
    const next = await to.execute("INSERT INTO backups (account_id, created_at, data) VALUES (1, 1, 'x')");
    expect(Number(next.lastInsertRowid)).toBe(451);
  });

  it('keeps the newest files and touches nothing else', async () => {
    const dir = await mkdtemp(join(tmpdir(), 'taskwise-'));
    for (const day of ['01', '02', '03', '04']) {
      await writeFile(join(dir, `taskwise-2026-12-${day}T10-00-00Z.db`), '');
    }
    await writeFile(join(dir, 'my notes.db'), '');
    await pruneBackups(dir, 2);
    expect((await readdir(dir)).sort()).toEqual([
      'my notes.db',
      'taskwise-2026-12-03T10-00-00Z.db',
      'taskwise-2026-12-04T10-00-00Z.db',
    ]);
  });
});
