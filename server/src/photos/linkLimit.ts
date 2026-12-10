import type { Client } from '@libsql/client';

/** Photo links an account may ask for per window, unless the server says otherwise. */
export const defaultPhotoLinkLimit = 1200;
export const photoLinkWindowMs = 10 * 60 * 1000;

/**
 * Counts one photo link for [accountId]; returns the milliseconds to wait
 * when the account has asked for more than [max] in this window, else 0.
 * Counters share the login counters' table (the daily job purges both);
 * keys are `photos:a<account id>`.
 */
export async function countPhotoLink(
  db: Client,
  accountId: number,
  now: number,
  max: number,
): Promise<number> {
  const key = `photos:a${accountId}`;
  const result = await db.execute({
    sql: `INSERT INTO login_attempts (key, window_start, count) VALUES (?, ?, 1)
          ON CONFLICT (key) DO UPDATE SET
            count = CASE WHEN window_start <= ? THEN 1 ELSE count + 1 END,
            window_start = CASE WHEN window_start <= ? THEN excluded.window_start
                                ELSE window_start END
          RETURNING window_start, count`,
    args: [key, now, now - photoLinkWindowMs, now - photoLinkWindowMs],
  });
  const row = result.rows[0];
  if (!row || Number(row['count']) <= max) return 0;
  return Math.max(1, Number(row['window_start']) + photoLinkWindowMs - now);
}
