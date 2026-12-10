import { Hono } from 'hono';

import {
  readJson,
  requireKey,
  stringField,
  type AppDeps,
  type AppEnv,
  type PhotoDeps,
} from '../context.js';
import { ApiError, badRequest } from '../errors.js';
import { log } from '../log.js';
import { countPhotoLink, defaultPhotoLinkLimit } from '../photos/linkLimit.js';
import {
  confirmPhoto,
  forgetPhoto,
  maxPhotoBytes,
  maxThumbBytes,
  photoCounted,
  photoExists,
  photoIdPattern,
  photoKey,
  reservePhoto,
  unconfirmedPhotos,
  unconfirmedKeptMs,
  usedBytes,
} from '../photos/store.js';
import type { Context } from 'hono';

/** How long an upload or download link works. */
export const photoLinkSeconds = 15 * 60;

function requirePhotos(deps: AppDeps): PhotoDeps {
  if (!deps.photos) {
    throw new ApiError(404, 'photos_not_configured', 'This server has no photo storage.');
  }
  return deps.photos;
}

function photoId(value: string): string {
  if (!photoIdPattern.test(value)) throw badRequest('Not a photo id.');
  return value;
}

function byteCount(body: unknown, field: string, max: number, required: boolean): number | null {
  const value = (body as Record<string, unknown>)[field];
  if (value === undefined && !required) return null;
  if (typeof value !== 'number' || !Number.isInteger(value) || value < 1) {
    throw badRequest(`"${field}" must be a whole number of bytes.`);
  }
  if (value > max) {
    throw new ApiError(413, 'photo_too_large', `"${field}" can be at most ${max} bytes.`);
  }
  return value;
}

/** Counts a link for the device's account; 429 when it asked for too many. */
async function limitLinks(c: Context<AppEnv>, deps: AppDeps, photos: PhotoDeps): Promise<void> {
  const wait = await countPhotoLink(
    c.get('db'),
    c.get('device').accountId,
    deps.now(),
    photos.linkLimit ?? defaultPhotoLinkLimit,
  );
  if (wait > 0) {
    const seconds = Math.ceil(wait / 1000);
    throw new ApiError(429, 'rate_limited', `Too many photo requests. Try again in ${seconds} s.`, {
      'Retry-After': String(seconds),
    });
  }
}

/** GET and POST /photos; GET and DELETE /photos/:id; POST /photos/:id/done (docs/sync-api.md). */
export function photoRoutes(deps: AppDeps) {
  return new Hono<AppEnv>()
    .get('/photos', async (c) => {
      const photos = requirePhotos(deps);
      return c.json({
        quotaBytes: photos.quotaBytes,
        usedBytes: await usedBytes(c.get('db'), c.get('device').accountId),
        maxBytes: maxPhotoBytes,
      });
    })
    .post('/photos', async (c) => {
      const photos = requirePhotos(deps);
      // A device that doesn't know the account encrypts mustn't upload plain photos.
      requireKey(c);
      const body = await readJson(c);
      const id = photoId(stringField(body, 'id', { max: 64 }));
      const size = byteCount(body, 'size', maxPhotoBytes, true)!;
      const thumbSize = byteCount(body, 'thumbSize', maxThumbBytes, false);
      const replacesValue = (body as Record<string, unknown>)['replaces'];
      if (replacesValue !== undefined && replacesValue !== null && typeof replacesValue !== 'string') {
        throw badRequest('"replaces" must be a photo id.');
      }
      const replaces = typeof replacesValue === 'string' ? photoId(replacesValue) : null;
      await limitLinks(c, deps, photos);
      const accountId = c.get('device').accountId;
      const now = deps.now();
      const counted = size + (thumbSize ?? 0);
      if (!(await reservePhoto(c.get('db'), accountId, id, counted, now, photos.quotaBytes, replaces))) {
        throw new ApiError(409, 'quota_full', 'There is no room for more photos.');
      }
      const upload = await photos.storage.uploadUrl(photoKey(accountId, id), size, photoLinkSeconds);
      const thumb = thumbSize
        ? await photos.storage.uploadUrl(photoKey(accountId, id, true), thumbSize, photoLinkSeconds)
        : undefined;
      log('info', 'photo_upload', { account: accountId, size: counted });
      return c.json(
        {
          ...upload,
          ...(thumb ? { thumb } : {}),
          expiresAt: new Date(now + photoLinkSeconds * 1000).toISOString(),
        },
        201,
      );
    })
    .post('/photos/:id/done', async (c) => {
      const photos = requirePhotos(deps);
      const id = photoId(c.req.param('id'));
      await limitLinks(c, deps, photos);
      const db = c.get('db');
      const accountId = c.get('device').accountId;
      if (!(await photoCounted(db, accountId, id))) {
        throw new ApiError(404, 'not_found', 'No such photo.');
      }
      let size: number | null;
      let thumbSize: number | null;
      try {
        size = await photos.storage.size(photoKey(accountId, id));
        thumbSize = await photos.storage.size(photoKey(accountId, id, true));
      } catch (error) {
        log('warn', 'photo_check_failed', { account: accountId, message: String(error) });
        throw new ApiError(502, 'storage_failed', 'The photo storage could not be reached. Try again later.');
      }
      if (size === null) {
        throw new ApiError(409, 'not_uploaded', 'The photo has not been uploaded yet.');
      }
      const stored = size + (thumbSize ?? 0);
      await confirmPhoto(db, accountId, id, stored);
      return c.json({ size: stored });
    })
    .get('/photos/:id', async (c) => {
      const photos = requirePhotos(deps);
      // Sealed bytes only go to devices that have the account's key.
      requireKey(c);
      const id = photoId(c.req.param('id'));
      await limitLinks(c, deps, photos);
      const accountId = c.get('device').accountId;
      if (!(await photoExists(c.get('db'), accountId, id))) {
        throw new ApiError(404, 'not_found', 'No such photo.');
      }
      const thumb = c.req.query('thumb') === '1';
      return c.json({
        url: await photos.storage.downloadUrl(photoKey(accountId, id, thumb), photoLinkSeconds),
        expiresAt: new Date(deps.now() + photoLinkSeconds * 1000).toISOString(),
      });
    })
    .delete('/photos/:id', async (c) => {
      requirePhotos(deps);
      const id = photoId(c.req.param('id'));
      const accountId = c.get('device').accountId;
      if (!(await removeObjects(deps, accountId, id))) {
        throw new ApiError(502, 'storage_failed', 'The photo storage could not delete it. Try again later.');
      }
      await forgetPhoto(c.get('db'), accountId, id);
      return c.body(null, 204);
    });
}

/** Deletes a photo and its thumbnail from storage; false when storage failed. */
async function removeObjects(deps: AppDeps, accountId: number, id: string): Promise<boolean> {
  if (!deps.photos) return true;
  try {
    await deps.photos.storage.remove(photoKey(accountId, id));
    await deps.photos.storage.remove(photoKey(accountId, id, true));
    return true;
  } catch (error) {
    log('warn', 'photo_delete_failed', { account: accountId, message: String(error) });
    return false;
  }
}

/**
 * Deletes every photo of [accountId] from storage (before the account
 * goes) and forgets the ones deleted. False when some are still there, so
 * the account waits for the next day's run.
 */
export async function removeAccountPhotos(
  deps: AppDeps,
  db: Parameters<typeof forgetPhoto>[0],
  accountId: number,
  ids: readonly string[],
): Promise<boolean> {
  let all = true;
  for (const id of ids) {
    if (await removeObjects(deps, accountId, id)) {
      await forgetPhoto(db, accountId, id);
    } else {
      all = false;
    }
  }
  return all;
}

/** Forgets photos whose upload wasn't confirmed within a day (and their bytes). */
export async function removeUnconfirmedPhotos(
  deps: AppDeps,
  db: Parameters<typeof forgetPhoto>[0],
  now: number,
): Promise<number> {
  let removed = 0;
  for (const { accountId, id } of await unconfirmedPhotos(db, now - unconfirmedKeptMs)) {
    if (await removeObjects(deps, accountId, id)) {
      await forgetPhoto(db, accountId, id);
      removed++;
    }
  }
  return removed;
}
