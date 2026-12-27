/**
 * `npm run nightly`: the copies the server's daily job made (the `backups`
 * table; src/sync/backup.ts), so that they can be restored.
 *
 * - `npm run nightly` lists them.
 * - `npm run nightly -- 12` saves copy 12 as a file in
 *   ~/.local/share/taskwise-backups. Settings → Backup → Import in the app
 *   reads it. It only reads the database, and prints counts, never data.
 *
 * docs/self-hosting.md has the steps.
 */
import { writeFile } from 'node:fs/promises';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';

import type { Client } from '@libsql/client';

import { backupFormat } from '../src/sync/backup.js';
import { backupFolder, fileTime, serverDatabase } from './backup.js';

export interface NightlyCopy {
  readonly id: number;
  readonly accountId: number;
  readonly createdAt: Date;
  readonly records: number;
}

/** Every copy, the newest first. */
export async function listCopies(db: Client): Promise<NightlyCopy[]> {
  const result = await db.execute(
    `SELECT id, account_id, created_at, json_array_length(data, '$.records') AS records
     FROM backups ORDER BY id DESC`,
  );
  return result.rows.map((row) => ({
    id: Number(row['id']),
    accountId: Number(row['account_id']),
    createdAt: new Date(Number(row['created_at'])),
    records: Number(row['records']),
  }));
}

/**
 * Copy [id] as the text of a file the app imports, or undefined if there is
 * no such copy. Deleted records are left out, as in the app's own export.
 * Copies made before the server wrote the app's format get it here.
 */
export async function copyAsFile(db: Client, id: number): Promise<string | undefined> {
  const result = await db.execute({
    sql: 'SELECT data FROM backups WHERE id = ?',
    args: [id],
  });
  const row = result.rows[0];
  if (!row) return undefined;
  const { createdAt, records } = JSON.parse(String(row['data'])) as {
    createdAt: string;
    records: { type: string; record: { deleted?: boolean } }[];
  };
  return JSON.stringify(
    {
      ...backupFormat,
      createdAt,
      records: records
        .filter(({ record }) => record.deleted !== true)
        .map(({ type, record }) => ({ type, record })),
    },
    null,
    2,
  );
}

async function main(argument: string | undefined): Promise<void> {
  const db = serverDatabase();
  try {
    const copies = await listCopies(db);
    if (argument === undefined) {
      if (copies.length === 0) console.log('The daily job has not made any copies yet.');
      for (const { id, accountId, createdAt, records } of copies) {
        console.log(
          `${id}: account ${accountId}, ${createdAt.toISOString()}, ${records} records`,
        );
      }
      return;
    }
    const copy = copies.find(({ id }) => String(id) === argument);
    const text = copy && (await copyAsFile(db, copy.id));
    if (!text) throw new Error(`There is no copy ${argument}. Run it without a number for the list.`);
    const file = join(
      await backupFolder(),
      `taskwise-account-${copy.accountId}-${fileTime(copy.createdAt)}.json`,
    );
    await writeFile(file, text, { mode: 0o600 });
    console.log(`Saved ${file}`);
  } finally {
    db.close();
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  await main(process.argv[2]);
}
