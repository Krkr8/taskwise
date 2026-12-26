/**
 * `npm run backup`: copies the server's whole database (DATABASE_URL and
 * DATABASE_AUTH_TOKEN) into a SQLite file on this computer, in
 * ~/.local/share/taskwise-backups, and keeps the newest 14. The file holds
 * everything (tasks, password and token hashes), so only its owner can read
 * it. Prints table names and row counts, never data. docs/self-hosting.md.
 */
import { chmod, mkdir, readdir, rm } from 'node:fs/promises';
import { homedir } from 'node:os';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';

import { createClient, type Client, type InValue } from '@libsql/client';

export const backupFilesKept = 14;

const quoted = (name: string) => `"${name.replaceAll('"', '""')}"`;

/** Rows sent per batch to the copy. */
const batchRows = 200;

/**
 * Copies the schema and every row of [from] into the empty database [to], as
 * of one moment. Returns the rows per table.
 */
export async function copyDatabase(
  from: Client,
  to: Client,
): Promise<Record<string, number>> {
  const counts: Record<string, number> = {};
  const source = await from.transaction('read');
  try {
    const schema = (
      await source.execute(
        `SELECT type, name, sql FROM sqlite_master
         WHERE sql IS NOT NULL AND name NOT LIKE 'sqlite\\_%' ESCAPE '\\'
           AND name NOT LIKE 'libsql\\_%' ESCAPE '\\'`,
      )
    ).rows.map((r) => ({
      type: String(r['type']),
      name: String(r['name']),
      sql: String(r['sql']),
    }));
    const tables = schema.filter((s) => s.type === 'table');
    await to.batch(tables.map((t) => t.sql), 'write');

    for (const { name } of tables) {
      counts[name] = await copyRows(source, to, name);
    }
    // AUTOINCREMENT counters, so the copy never reuses an id. (The table
    // only exists once there is an AUTOINCREMENT table.)
    const sequence = await source.execute(
      "SELECT 1 FROM sqlite_master WHERE name = 'sqlite_sequence'",
    );
    if (sequence.rows.length > 0) {
      await to.execute('DELETE FROM sqlite_sequence');
      await copyRows(source, to, 'sqlite_sequence');
    }
    // Indexes last: filling an indexed table is slower.
    const rest = schema.filter((s) => s.type !== 'table');
    if (rest.length > 0) await to.batch(rest.map((s) => s.sql), 'write');
  } finally {
    source.close();
  }
  return counts;
}

async function copyRows(
  from: Pick<Client, 'execute'>,
  to: Client,
  table: string,
): Promise<number> {
  const result = await from.execute(`SELECT * FROM ${quoted(table)}`);
  const sql = `INSERT INTO ${quoted(table)} (${result.columns.map(quoted).join(', ')})
               VALUES (${result.columns.map(() => '?').join(', ')})`;
  for (let i = 0; i < result.rows.length; i += batchRows) {
    await to.batch(
      result.rows.slice(i, i + batchRows).map((row) => ({
        sql,
        args: result.columns.map((_, c) => row[c] as InValue),
      })),
      'write',
    );
  }
  return result.rows.length;
}

/** Deletes all but the newest [keep] backups in [dir]; the names sort by time. */
export async function pruneBackups(dir: string, keep: number): Promise<void> {
  const files = (await readdir(dir))
    .filter((f) => /^taskwise-[\dTZ-]+\.db$/.test(f))
    .sort();
  for (const file of files.slice(0, Math.max(0, files.length - keep))) {
    await rm(join(dir, file));
  }
}

/** The server's database: DATABASE_URL and DATABASE_AUTH_TOKEN. */
export function serverDatabase(): Client {
  const url = process.env['DATABASE_URL'];
  const authToken = process.env['DATABASE_AUTH_TOKEN'];
  if (!url) throw new Error('DATABASE_URL is not set.');
  return createClient(authToken ? { url, authToken } : { url });
}

/** The folder for backups on this computer (BACKUP_DIR), for its owner only. */
export async function backupFolder(): Promise<string> {
  // Files this process creates are for their owner only.
  process.umask(0o077);
  const dir =
    process.env['BACKUP_DIR'] ?? join(homedir(), '.local/share/taskwise-backups');
  await mkdir(dir, { recursive: true, mode: 0o700 });
  await chmod(dir, 0o700);
  return dir;
}

/** [time] for a file name: `2026-12-26T03-00-00Z`. */
export const fileTime = (time: Date): string =>
  time.toISOString().replace(/\.\d+Z$/, 'Z').replaceAll(':', '-');

async function main(): Promise<void> {
  const from = serverDatabase();
  const dir = await backupFolder();
  const file = join(dir, `taskwise-${fileTime(new Date())}.db`);
  const to = createClient({ url: pathToFileURL(file).href });
  try {
    const counts = await copyDatabase(from, to);
    for (const [table, rows] of Object.entries(counts)) console.log(`${table}: ${rows}`);
  } catch (error) {
    await rm(file, { force: true });
    throw error;
  } finally {
    from.close();
    to.close();
  }
  await pruneBackups(dir, backupFilesKept);
  console.log(`Saved ${file}`);
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  await main();
}
