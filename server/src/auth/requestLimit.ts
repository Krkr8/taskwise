import type { Client } from '@libsql/client';

/**
 * Counts one request for [key]; returns the milliseconds to wait once there
 * were more than [max] in this window, else 0. The counters are in the login
 * counters' table (see [LoginRateLimit]), under keys of their own. The daily
 * job clears that table, so a window never lasts longer than a day.
 */
export async function countRequest(
  db: Client,
  key: string,
  now: number,
  max: number,
  windowMs: number,
): Promise<number> {
  const result = await db.execute({
    sql: `INSERT INTO login_attempts (key, window_start, count) VALUES (?, ?, 1)
          ON CONFLICT (key) DO UPDATE SET
            count = CASE WHEN window_start <= ? THEN 1 ELSE count + 1 END,
            window_start = CASE WHEN window_start <= ? THEN excluded.window_start
                                ELSE window_start END
          RETURNING window_start, count`,
    args: [key, now, now - windowMs, now - windowMs],
  });
  const row = result.rows[0];
  if (!row || Number(row['count']) <= max) return 0;
  return Math.max(1, Number(row['window_start']) + windowMs - now);
}
