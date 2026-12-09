import { createMiddleware } from 'hono/factory';

import type { AppDeps, AppEnv } from '../context.js';
import { DeviceStore, findDeviceByToken } from '../devices.js';
import { accountPaused, ApiError } from '../errors.js';
import { bearerToken, hashToken } from './tokens.js';

/**
 * Requires a valid, unrevoked device token; sets `device` on the context. The
 * device's `accountId` is the account the request acts for.
 */
export function requireDevice(deps: AppDeps) {
  return createMiddleware<AppEnv>(async (c, next) => {
    const token = bearerToken(c.req.header('authorization'));
    const db = c.get('db');
    const found = token ? await findDeviceByToken(db, hashToken(token)) : undefined;
    if (!found) {
      throw new ApiError(
        401,
        'unauthorized',
        'Missing, invalid or revoked device token. Log in again.',
        { 'WWW-Authenticate': 'Bearer' },
      );
    }
    if (found.paused) throw accountPaused();
    const { device, encKeyId } = found;
    await new DeviceStore(db, deps.now, device.accountId).touch(device);
    c.set('device', device);
    c.set('encKeyId', encKeyId);
    await next();
  });
}
