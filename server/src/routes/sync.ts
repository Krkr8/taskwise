import { Hono } from 'hono';

import { AccountStore, accountToJson } from '../accounts.js';
import { readJson, requireKey, type AppDeps, type AppEnv } from '../context.js';
import { DeviceStore, deviceToJson } from '../devices.js';
import { ApiError, badRequest } from '../errors.js';
import { mayConnect } from '../oauth/store.js';
import { log } from '../log.js';
import { parsePush, recordTypes } from '../sync/records.js';
import {
  defaultPullLimit,
  maxPullLimit,
  pull,
  purgedSeq,
  push,
} from '../sync/store.js';

/** GET /sync (pull) and POST /sync (push). */
export function syncRoutes(deps: AppDeps) {
  return new Hono<AppEnv>()
    .get('/sync', async (c) => {
      requireKey(c);
      const since = intParam(c.req.query('since'), 'since', 0, 0);
      const limit = intParam(
        c.req.query('limit'),
        'limit',
        defaultPullLimit,
        1,
        maxPullLimit,
      );
      const db = c.get('db');
      const { accountId } = c.get('device');
      if (since > 0 && since < (await purgedSeq(db, accountId))) {
        throw new ApiError(
          410,
          'resync_required',
          'Deleted records this device has not seen were purged. Sync again from since=0.',
        );
      }
      const page = await pull(db, accountId, since, limit);
      // The last page of a sync also says what the app shows besides the
      // records, so a sync is one request.
      if (c.req.query('include') !== 'account' || page.hasMore) return c.json(page);
      const devices = await new DeviceStore(db, deps.now, accountId).list();
      const account = (await new AccountStore(db, deps.now).get(accountId))!;
      return c.json({
        ...page,
        devices: devices.map(deviceToJson),
        account: {
          ...accountToJson(account),
          // Whether Claude can be connected, for the row in Settings (M30).
          ...(deps.mcp && mayConnect(deps.mcp.accounts, accountId) && { assistants: true }),
        },
        // Since 1.9.0: an app keeps records of other types until the
        // server takes them (a self-hosted server may be older).
        types: recordTypes,
      });
    })
    .post('/sync', async (c) => {
      const keyId = requireKey(c);
      const changes = parsePush(await readJson(c), keyId);
      const device = c.get('device');
      const result = await push(c.get('db'), device.accountId, device.id, keyId, changes);
      const applied = result.results.filter((r) => r.status === 'applied');
      log('info', 'push', {
        device: device.id,
        changes: changes.length,
        applied: applied.length,
        seq: result.seq,
      });
      return c.json(result);
    });
}

function intParam(
  raw: string | undefined,
  name: string,
  fallback: number,
  min: number,
  max = Number.MAX_SAFE_INTEGER,
): number {
  if (raw === undefined || raw === '') return fallback;
  if (!/^\d+$/.test(raw)) throw badRequest(`"${name}" must be a whole number.`);
  const value = Number(raw);
  if (value < min || value > max) {
    throw badRequest(`"${name}" must be between ${min} and ${max}.`);
  }
  return value;
}
