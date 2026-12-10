import type { Client } from '@libsql/client';

/** The largest photo accepted (the app sends about 50 to 80 KB). */
export const maxPhotoBytes = 1024 * 1024;

/** The largest thumbnail accepted (the app sends about 3 to 5 KB). */
export const maxThumbBytes = 64 * 1024;

/** A photo whose upload isn't confirmed within this time is forgotten. */
export const unconfirmedKeptMs = 24 * 60 * 60 * 1000;

/** Photo ids are the app's UUIDs; nothing that could leave the account's folder. */
export const photoIdPattern = /^[A-Za-z0-9-]{1,64}$/;

/**
 * The object's key: each account has its own folder. A photo's thumbnail
 * is next to it, with `.t` (ids can't contain a dot).
 */
export function photoKey(accountId: number, photoId: string, thumb = false): string {
  return `a${accountId}/${photoId}${thumb ? '.t' : ''}`;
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
 * Counts [photoId] at [size] bytes (photo and thumbnail), not yet
 * uploaded, unless the account would then be over [quotaBytes]. The photo
 * it [replaces] (deleted once this one is up) doesn't count. Asking again
 * for the same id keeps the larger size counted (an earlier upload may have
 * finished), so a smaller size can't free room. One statement, so two
 * uploads at once can't pass the quota together. False when it's full.
 */
export async function reservePhoto(
  db: Client,
  accountId: number,
  photoId: string,
  size: number,
  now: number,
  quotaBytes: number,
  replaces: string | null = null,
): Promise<boolean> {
  const result = await db.execute({
    sql: `INSERT INTO photos (account_id, id, size, created_at, uploaded)
          SELECT ?, ?, ?, ?, 0
          WHERE (SELECT COALESCE(SUM(size), 0) FROM photos
                 WHERE account_id = ? AND id <> ? AND id <> COALESCE(?, '')) + ? <= ?
          ON CONFLICT (account_id, id) DO UPDATE SET
            size = MAX(photos.size, excluded.size),
            created_at = excluded.created_at,
            uploaded = 0`,
    args: [accountId, photoId, size, now, accountId, photoId, replaces, size, quotaBytes],
  });
  return result.rowsAffected > 0;
}

/** Marks [photoId] uploaded, counted at its stored [size]; false if it isn't counted. */
export async function confirmPhoto(
  db: Client,
  accountId: number,
  photoId: string,
  size: number,
): Promise<boolean> {
  const result = await db.execute({
    sql: 'UPDATE photos SET uploaded = 1, size = ? WHERE account_id = ? AND id = ?',
    args: [size, accountId, photoId],
  });
  return result.rowsAffected > 0;
}

/** Whether [photoId] is counted for the account (uploaded or not). */
export async function photoCounted(db: Client, accountId: number, photoId: string): Promise<boolean> {
  const result = await db.execute({
    sql: 'SELECT 1 FROM photos WHERE account_id = ? AND id = ?',
    args: [accountId, photoId],
  });
  return result.rows.length > 0;
}

/** Whether [photoId] is uploaded (devices can download it). */
export async function photoExists(db: Client, accountId: number, photoId: string): Promise<boolean> {
  const result = await db.execute({
    sql: 'SELECT 1 FROM photos WHERE account_id = ? AND id = ? AND uploaded = 1',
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

/** Photos of every account whose upload wasn't confirmed before [before]. */
export async function unconfirmedPhotos(
  db: Client,
  before: number,
): Promise<{ accountId: number; id: string }[]> {
  const result = await db.execute({
    sql: 'SELECT account_id, id FROM photos WHERE uploaded = 0 AND created_at < ? ORDER BY account_id, id',
    args: [before],
  });
  return result.rows.map((row) => ({ accountId: Number(row['account_id']), id: String(row['id']) }));
}
