import { Hono } from 'hono';

import { readJson, requireKey, stringField, type AppDeps, type AppEnv } from '../context.js';
import { ApiError, badRequest } from '../errors.js';
import { log } from '../log.js';
import {
  callPlaceLink,
  createPlaceLink,
  deletePlaceLink,
  maxPlaceLinks,
  placeLinksOf,
  placeTriggers,
  replacePlaceItems,
  type PlaceItem,
  type PlaceTrigger,
} from '../push/places.js';
import { maxIdLength } from '../sync/records.js';
import { findWebDevice, itemField, requirePush, textFields } from './push.js';

/** Reminders at places per web device. */
export const maxPlaceItems = 200;

/** GET or POST /place/:token, called by an Apple Shortcut: no sign-in. */
export function placeCallRoutes(deps: AppDeps) {
  return new Hono<AppEnv>().on(['GET', 'POST'], '/place/:token', async (c) => {
    c.header('Cache-Control', 'no-store');
    // Hono answers HEAD through the GET handler. Programs that only look at
    // a link (a preview, a checker) must not fire it.
    if (c.req.raw.method === 'HEAD') return c.body(null);
    const result = await callPlaceLink(
      c.get('db'),
      requirePush(deps).sender,
      c.req.param('token'),
      deps.now(),
    );
    if (result === 'unknown') {
      throw new ApiError(404, 'not_found', 'This link no longer works. Make a new one in Taskwise.');
    }
    if (result === 'failed') {
      throw new ApiError(503, 'push_failed', 'The reminders could not be sent.');
    }
    return c.text('OK');
  });
}

/** PUT /push/places/:deviceId; GET, POST and DELETE /push/place-links. */
export function placeRoutes(deps: AppDeps) {
  return new Hono<AppEnv>()
    .put('/push/places/:deviceId', async (c) => {
      requirePush(deps);
      const keyId = requireKey(c);
      const items = parseItems(await readJson(c), keyId);
      const target = await findWebDevice(c, deps, c.req.param('deviceId'));
      await replacePlaceItems(c.get('db'), target, keyId, items);
      log('info', 'place_plan', {
        device: target.id,
        by: c.get('device').id,
        items: items.length,
      });
      return c.body(null, 204);
    })
    .get('/push/place-links', async (c) => {
      requirePush(deps);
      const links = await placeLinksOf(c.get('db'), c.get('device'));
      return c.json({
        links: links.map((link) => ({
          ...link,
          calledAt: link.calledAt === null ? null : new Date(link.calledAt).toISOString(),
        })),
      });
    })
    .post('/push/place-links', async (c) => {
      requirePush(deps);
      const { placeId, trigger } = parseLink(await readJson(c));
      const me = c.get('device');
      if (me.type !== 'web') throw badRequest('Only the web app uses place links.');
      const db = c.get('db');
      const others = (await placeLinksOf(db, me)).filter(
        (link) => link.placeId !== placeId || link.trigger !== trigger,
      );
      if (others.length >= maxPlaceLinks) {
        throw badRequest(`At most ${maxPlaceLinks} place links per device.`);
      }
      const token = await createPlaceLink(db, me, placeId, trigger, deps.now());
      log('info', 'place_link_created', { device: me.id });
      return c.json({ token }, 201);
    })
    .delete('/push/place-links', async (c) => {
      requirePush(deps);
      const { placeId, trigger } = parseLink(await readJson(c));
      await deletePlaceLink(c.get('db'), c.get('device'), placeId, trigger);
      return c.body(null, 204);
    });
}

function parseTrigger(value: string, message: string): PlaceTrigger {
  const trigger = placeTriggers.find((t) => t === value);
  if (!trigger) throw badRequest(message);
  return trigger;
}

function parseLink(body: unknown): { placeId: string; trigger: PlaceTrigger } {
  return {
    placeId: stringField(body, 'placeId', { max: maxIdLength }),
    trigger: parseTrigger(
      stringField(body, 'trigger'),
      '"trigger" must be "arrive" or "leave".',
    ),
  };
}

function parseItems(body: unknown, keyId: string | null): PlaceItem[] {
  const items =
    typeof body === 'object' && body !== null
      ? (body as Record<string, unknown>)['items']
      : undefined;
  if (!Array.isArray(items)) throw badRequest('"items" must be a list.');
  if (items.length > maxPlaceItems) {
    throw badRequest(`At most ${maxPlaceItems} reminders at places per device.`);
  }
  return items.map((value: unknown, i) => {
    const field = itemField(value, i);
    return {
      placeId: field('placeId', maxIdLength),
      trigger: parseTrigger(
        field('trigger', 20),
        `items[${i}]: "trigger" must be "arrive" or "leave".`,
      ),
      taskId: field('taskId', maxIdLength),
      ...textFields(value, i, keyId),
    };
  });
}
