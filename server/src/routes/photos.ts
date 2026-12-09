import { Hono } from 'hono';

import { readJson, requireKey, stringField, type AppDeps, type AppEnv, type PhotoDeps } from '../context.js';
import { ApiError, badRequest } from '../errors.js';
import { log } from '../log.js';
import {
  forgetPhoto,
  maxPhotoBytes,
  photoExists,
  photoIdPattern,
  photoKey,
  reservePhoto,
  usedBytes,
} from '../photos/store.js';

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

/** GET and POST /photos; GET and DELETE /photos/:id (docs/sync-api.md). */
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
      const size = (body as Record<string, unknown>)['size'];
      if (typeof size !== 'number' || !Number.isInteger(size) || size < 1) {
        throw badRequest('"size" must be a whole number of bytes.');
      }
      if (size > maxPhotoBytes) {
        throw new ApiError(413, 'photo_too_large', `A photo can be at most ${maxPhotoBytes} bytes.`);
      }
      const accountId = c.get('device').accountId;
      const now = deps.now();
      if (!(await reservePhoto(c.get('db'), accountId, id, size, now, photos.quotaBytes))) {
        throw new ApiError(409, 'quota_full', 'There is no room for more photos.');
      }
      const upload = await photos.storage.uploadUrl(photoKey(accountId, id), size, photoLinkSeconds);
      log('info', 'photo_upload', { account: accountId, size });
      return c.json(
        { ...upload, expiresAt: new Date(now + photoLinkSeconds * 1000).toISOString() },
        201,
      );
    })
    .get('/photos/:id', async (c) => {
      const photos = requirePhotos(deps);
      const id = photoId(c.req.param('id'));
      const accountId = c.get('device').accountId;
      if (!(await photoExists(c.get('db'), accountId, id))) {
        throw new ApiError(404, 'not_found', 'No such photo.');
      }
      return c.json({
        url: await photos.storage.downloadUrl(photoKey(accountId, id), photoLinkSeconds),
        expiresAt: new Date(deps.now() + photoLinkSeconds * 1000).toISOString(),
      });
    })
    .delete('/photos/:id', async (c) => {
      const photos = requirePhotos(deps);
      const id = photoId(c.req.param('id'));
      const accountId = c.get('device').accountId;
      try {
        await photos.storage.remove(photoKey(accountId, id));
      } catch (error) {
        log('warn', 'photo_delete_failed', { account: accountId, message: String(error) });
        throw new ApiError(502, 'storage_failed', 'The photo storage could not delete it. Try again later.');
      }
      await forgetPhoto(c.get('db'), accountId, id);
      return c.body(null, 204);
    });
}

/** Deletes every photo of [accountId] from storage (before the account goes). */
export async function removeAccountPhotos(
  deps: AppDeps,
  accountId: number,
  ids: readonly string[],
): Promise<void> {
  if (!deps.photos) return;
  for (const id of ids) {
    try {
      await deps.photos.storage.remove(photoKey(accountId, id));
    } catch (error) {
      log('warn', 'photo_delete_failed', { account: accountId, message: String(error) });
    }
  }
}
