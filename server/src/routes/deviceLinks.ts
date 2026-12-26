import { Hono, type Context } from 'hono';

import { AccountStore, accountToJson } from '../accounts.js';
import { bearerToken } from '../auth/tokens.js';
import { readJson, stringField, type AppDeps, type AppEnv } from '../context.js';
import { askWithLink, DeviceLinkStore, findAsked, withdraw } from '../deviceLinks.js';
import { DeviceStore, deviceToJson } from '../devices.js';
import { accountPaused, ApiError } from '../errors.js';
import { log } from '../log.js';
import { parseDevice } from './auth.js';

const linkInvalid = () =>
  new ApiError(
    404,
    'link_invalid',
    "This link doesn't work: it was used already, refused, or it is too old.",
  );

const iso = (time: number) => new Date(time).toISOString();

/**
 * What a device without a sign-in does with a link from another device:
 * POST /auth/device-link asks to be let in, GET /auth/device-link says
 * whether it was, and DELETE /auth/device-link takes the question back.
 */
export function askDeviceLinkRoutes(deps: AppDeps) {
  return new Hono<AppEnv>()
    .post('/auth/device-link', async (c) => {
      const body = await readJson(c);
      const token = stringField(body, 'token');
      const device = parseDevice((body as Record<string, unknown>)['device']);
      const asked = await askWithLink(c.get('db'), deps.now(), token, device);
      if (!asked) throw linkInvalid();
      if (asked === 'same_device') {
        throw new ApiError(409, 'conflict', 'This device made the link.');
      }
      return c.json({ ...asked, expiresAt: iso(asked.expiresAt) });
    })
    .get('/auth/device-link', async (c) => {
      const token = bearerToken(c.req.header('authorization'));
      const db = c.get('db');
      const link = token ? await findAsked(db, deps.now(), token) : undefined;
      if (!link?.asking) throw linkInvalid();
      if (!link.approved) return c.json({ state: 'waiting' });
      const account = await new AccountStore(db, deps.now).get(link.accountId);
      const device = await new DeviceStore(db, deps.now, link.accountId).find(
        link.asking.device.id,
      );
      if (!account || account.removedAt !== null || !device || device.revokedAt !== null) {
        throw linkInvalid();
      }
      if (account.pausedAt !== null) throw accountPaused();
      return c.json({
        state: 'approved',
        device: deviceToJson(device),
        account: accountToJson(account),
      });
    })
    .delete('/auth/device-link', async (c) => {
      const token = bearerToken(c.req.header('authorization'));
      if (token) await withdraw(c.get('db'), deps.now, token);
      return c.json({});
    });
}

/**
 * What the signed-in device does: POST /devices/links makes a link,
 * GET /devices/links/:id says who asks, POST /devices/links/:id/approve lets
 * them in, and DELETE /devices/links/:id refuses them or takes it back.
 */
export function deviceLinkRoutes(deps: AppDeps) {
  const store = (c: Context<AppEnv>) => {
    const me = c.get('device');
    return new DeviceLinkStore(c.get('db'), deps.now, me.accountId, me.id);
  };
  const idOf = (c: Context<AppEnv>): number => {
    const id = Number(c.req.param('id'));
    if (!Number.isSafeInteger(id)) throw linkInvalid();
    return id;
  };
  return new Hono<AppEnv>()
    .post('/devices/links', async (c) => {
      const link = await store(c).create();
      return c.json({ ...link, expiresAt: iso(link.expiresAt) }, 201);
    })
    .get('/devices/links/:id', async (c) => {
      const link = await store(c).find(idOf(c));
      if (!link) throw linkInvalid();
      const expiresAt = iso(link.expiresAt);
      if (!link.asking) return c.json({ state: 'open', expiresAt });
      const { device, code } = link.asking;
      return c.json({
        state: link.approved ? 'approved' : 'asking',
        expiresAt,
        code,
        deviceName: device.name,
        deviceType: device.type,
      });
    })
    .post('/devices/links/:id/approve', async (c) => {
      const device = await store(c).approve(idOf(c));
      if (!device) throw linkInvalid();
      const me = c.get('device');
      log('info', 'device_let_in', {
        account: me.accountId,
        device: device.id,
        type: device.type,
        by: me.id,
      });
      return c.json(deviceToJson(device));
    })
    .delete('/devices/links/:id', async (c) => {
      await store(c).cancel(idOf(c));
      return c.json({});
    });
}
