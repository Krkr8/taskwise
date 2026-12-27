import type { Client } from '@libsql/client';

import { countRequest } from '../auth/requestLimit.js';

/** Photo links an account may ask for per window, unless the server says otherwise. */
export const defaultPhotoLinkLimit = 1200;
export const photoLinkWindowMs = 10 * 60 * 1000;

/**
 * Counts one photo link for [accountId]; returns the milliseconds to wait
 * when the account has asked for more than [max] in this window, else 0.
 */
export const countPhotoLink = (
  db: Client,
  accountId: number,
  now: number,
  max: number,
): Promise<number> =>
  countRequest(db, `photos:a${accountId}`, now, max, photoLinkWindowMs);
