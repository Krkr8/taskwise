import { Hono, type Context } from 'hono';

import { AccountStore } from '../accounts.js';
import { confirmPassword } from '../auth/confirm.js';
import {
  booleanField,
  readJson,
  requireKey,
  stringField,
  type AppDeps,
  type AppEnv,
} from '../context.js';
import { ApiError, badRequest, encryptionKey } from '../errors.js';
import { log } from '../log.js';
import {
  encryptionOf,
  reset,
  rewrap,
  swapForm,
  turnOff,
  turnOn,
  type Dropped,
} from '../sync/encryption.js';
import {
  isObject,
  isoUtc,
  maxChangesPerPush,
  maxIdLength,
  parsePush,
  recordTypes,
} from '../sync/records.js';

const maxWrappedLength = 4000;

/**
 * /encryption: a person turns end-to-end encryption on or off for their own
 * account (docs/encryption.md). Whatever can lock them out or undo it needs
 * their password again.
 */
export function encryptionRoutes(deps: AppDeps) {
  const confirm = async (c: Context<AppEnv>, body: unknown) => {
    const password = stringField(body, 'password', { max: 1024, trim: false });
    const account = await new AccountStore(c.get('db'), deps.now).get(c.get('device').accountId);
    await confirmPassword(c, deps, account!, password);
  };
  /** The account's key, which this device must have. */
  const currentKey = (c: Context<AppEnv>): string => {
    const keyId = requireKey(c);
    if (keyId === null) throw encryptionKey();
    return keyId;
  };
  const conflict = (message: string) => new ApiError(409, 'conflict', message);

  return new Hono<AppEnv>()
    .get('/encryption', async (c) =>
      c.json(await encryptionOf(c.get('db'), c.get('device').accountId)),
    )
    .post('/encryption', async (c) => {
      const body = await readJson(c);
      const keyId = stringField(body, 'keyId');
      if (!/^[0-9a-f]{32}$/.test(keyId)) throw badRequest('"keyId" must be 32 hex digits.');
      const wrapped = wrappedField(body);
      await confirm(c, body);
      const { accountId } = c.get('device');
      if (!(await turnOn(c.get('db'), accountId, keyId, wrapped))) {
        throw conflict('This account is encrypted already.');
      }
      log('info', 'encryption_on', { account: accountId });
      return c.json(await encryptionOf(c.get('db'), accountId));
    })
    .put('/encryption', async (c) => {
      const keyId = currentKey(c);
      const body = await readJson(c);
      const wrapped = wrappedField(body);
      await confirm(c, body);
      const { accountId } = c.get('device');
      if (!(await rewrap(c.get('db'), accountId, keyId, wrapped))) throw encryptionKey();
      log('info', 'encryption_rewrapped', { account: accountId });
      return c.json({});
    })
    .post('/encryption/records', async (c) => {
      const keyId = currentKey(c);
      const body = await readJson(c);
      const plain = booleanField(body, 'plain');
      const changes = parsePush(body, plain ? null : keyId);
      const drop = dropField(body, plain);
      const { accountId } = c.get('device');
      const remaining = await swapForm(c.get('db'), accountId, keyId, changes, plain, drop);
      if (remaining === null) throw encryptionKey();
      log('info', 'encryption_records', {
        account: accountId,
        records: changes.length,
        dropped: drop.length,
        remaining,
      });
      return c.json({ remaining });
    })
    .post('/encryption/off', async (c) => {
      const keyId = currentKey(c);
      await confirm(c, await readJson(c));
      const { accountId } = c.get('device');
      if (!(await turnOff(c.get('db'), accountId, keyId))) {
        throw conflict('Some records are still encrypted.');
      }
      log('info', 'encryption_off', { account: accountId });
      return c.json({});
    })
    .post('/encryption/reset', async (c) => {
      await confirm(c, await readJson(c));
      const { accountId } = c.get('device');
      if (!(await reset(c.get('db'), accountId))) {
        throw conflict('This account is not encrypted.');
      }
      log('info', 'encryption_reset', { account: accountId });
      return c.json({});
    });
}

/**
 * Sealed records that don't open any more, to remove while turning off
 * (`plain`): `[{type, id, updatedAt}]`, as the device read them.
 */
function dropField(body: unknown, plain: boolean): Dropped[] {
  const drop = isObject(body) ? body['drop'] : undefined;
  if (drop === undefined) return [];
  if (!plain) throw badRequest('"drop" only goes with "plain": true.');
  if (!Array.isArray(drop) || drop.length > maxChangesPerPush) {
    throw badRequest(`"drop" must be a list of at most ${maxChangesPerPush} records.`);
  }
  return drop.map((item: unknown, index) => {
    const fail = () =>
      badRequest(`drop[${index}] must be {"type", "id", "updatedAt"} of a record.`);
    if (!isObject(item)) throw fail();
    const { type, id, updatedAt } = item;
    if (
      typeof type !== 'string' ||
      !(recordTypes as readonly string[]).includes(type) ||
      typeof id !== 'string' ||
      id.length === 0 ||
      id.length > maxIdLength ||
      typeof updatedAt !== 'string' ||
      !isoUtc.test(updatedAt) ||
      Number.isNaN(Date.parse(updatedAt))
    ) {
      throw fail();
    }
    return { type, id, updatedAtMs: Date.parse(updatedAt) };
  });
}

/** The wrapped data key: JSON the server only keeps for the person's devices. */
function wrappedField(body: unknown): Record<string, unknown> {
  const wrapped =
    typeof body === 'object' && body !== null
      ? (body as Record<string, unknown>)['wrapped']
      : undefined;
  if (
    typeof wrapped !== 'object' ||
    wrapped === null ||
    Array.isArray(wrapped) ||
    JSON.stringify(wrapped).length > maxWrappedLength
  ) {
    throw badRequest(`"wrapped" must be an object of at most ${maxWrappedLength} characters.`);
  }
  return wrapped as Record<string, unknown>;
}
