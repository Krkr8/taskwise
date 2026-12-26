import type { Client } from '@libsql/client';

export const backupsKept = 7;

/** The app's backup file format (app/lib/data/backup.dart), so it can import a copy. */
export const backupFormat = { format: 'taskwise-backup', version: 1 };

/**
 * Saves a JSON copy of each account's synced records in the `backups` table
 * and keeps the newest [backupsKept] per account. Account and device rows
 * (password and token hashes) are not included. `npm run nightly`
 * (scripts/nightly.ts) saves a copy as a file that the app imports.
 */
export async function backup(
  db: Client,
  now: number,
): Promise<{ records: number }> {
  const accounts = await db.execute('SELECT id FROM accounts ORDER BY id');
  let records = 0;
  for (const row of accounts.rows) {
    records += await backupAccount(db, Number(row['id']), now);
  }
  return { records };
}

async function backupAccount(
  db: Client,
  accountId: number,
  now: number,
): Promise<number> {
  const result = await db.execute({
    sql: 'SELECT type, seq, data FROM records WHERE account_id = ? ORDER BY seq',
    args: [accountId],
  });
  const seq = await db.execute("SELECT value FROM meta WHERE key = 'seq'");
  const data = JSON.stringify({
    ...backupFormat,
    createdAt: new Date(now).toISOString(),
    seq: Number(seq.rows[0]?.['value'] ?? 0),
    records: result.rows.map((row) => ({
      type: String(row['type']),
      seq: Number(row['seq']),
      record: JSON.parse(String(row['data'])) as unknown,
    })),
  });
  await db.batch(
    [
      {
        sql: 'INSERT INTO backups (account_id, created_at, data) VALUES (?, ?, ?)',
        args: [accountId, now, data],
      },
      {
        sql: `DELETE FROM backups WHERE account_id = ? AND id NOT IN
                (SELECT id FROM backups WHERE account_id = ? ORDER BY id DESC LIMIT ?)`,
        args: [accountId, accountId, backupsKept],
      },
    ],
    'write',
  );
  return result.rows.length;
}
