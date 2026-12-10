import type { Client } from '@libsql/client';

/** The largest photo accepted (the app sends about 50 to 150 KB). */
export const maxPhotoBytes = 1024 * 1024;

/** Photo ids are the app's UUIDs; nothing that could leave the account's folder. */
export const photoIdPattern = /^[A-Za-z0-9-]{1,64}$/;

/** The object's key: each account has its own folder. */
export function photoKey(accountId: number, photoId: string): string {
  return `a${accountId}/${photoId}`;
}

/** Bytes the account's photos take. */
export async function usedBytes(db: Client, accountId: number): Promise<number> {
  const result = await db.execute({
    sql: 'SELECT COALESCE(SUM(size), 0) AS used FROM photos WHERE account_id = ?',
    args: [accountId],
  });
  return Number(result.rows[0]?.['used'] ?? 0);
}

/**
 * Counts [photoId] at [size] bytes, unless the account would then be over
 * [quotaBytes]. Asking again for the same id keeps the larger size counted
 * (an earlier upload may have finished), so a smaller size can't free room.
 * One statement, so two uploads at once can't pass the quota together.
 * False when it's full.
 */
export async function reservePhoto(
  db: Client,
  accountId: number,
  photoId: string,
  size: number,
  now: number,
  quotaBytes: number,
): Promise<boolean> {
  const result = await db.execute({
    sql: `INSERT INTO photos (account_id, id, size, created_at)
          SELECT ?, ?, ?, ?
          WHERE (SELECT COALESCE(SUM(size), 0) FROM photos
                 WHERE account_id = ? AND id <> ?) + ? <= ?
          ON CONFLICT (account_id, id) DO UPDATE SET size = MAX(photos.size, excluded.size)`,
    args: [accountId, photoId, size, now, accountId, photoId, size, quotaBytes],
  });
  return result.rowsAffected > 0;
}

export async function photoExists(db: Client, accountId: number, photoId: string): Promise<boolean> {
  const result = await db.execute({
    sql: 'SELECT 1 FROM photos WHERE account_id = ? AND id = ?',
    args: [accountId, photoId],
  });
  return result.rows.length > 0;
}

export async function forgetPhoto(db: Client, accountId: number, photoId: string): Promise<void> {
  await db.execute({
    sql: 'DELETE FROM photos WHERE account_id = ? AND id = ?',
    args: [accountId, photoId],
  });
}

export async function photoIdsOf(db: Client, accountId: number): Promise<string[]> {
  const result = await db.execute({
    sql: 'SELECT id FROM photos WHERE account_id = ? ORDER BY id',
    args: [accountId],
  });
  return result.rows.map((row) => String(row['id']));
}
