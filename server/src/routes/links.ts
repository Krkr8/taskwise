import { Hono } from 'hono';

import { AccountStore, ownerId } from '../accounts.js';
import { checkRateLimit, loginKeys } from '../auth/confirm.js';
import { hashPassword, passwordField } from '../auth/password.js';
import { LoginRateLimit } from '../auth/rateLimit.js';
import { secretsEqual } from '../auth/tokens.js';
import {
  booleanField,
  clientIp,
  readJson,
  stringField,
  type AppDeps,
  type AppEnv,
} from '../context.js';
import { DeviceStore } from '../devices.js';
import { ApiError } from '../errors.js';
import { LinkStore, type LinkRow } from '../links.js';
import { log } from '../log.js';

const linkInvalid = () =>
  new ApiError(
    404,
    'link_invalid',
    "This link doesn't work: it was used already, or it is too old.",
  );

const usernameTaken = () =>
  new ApiError(409, 'username_taken', 'That username is taken.');

/**
 * What people without a device token do: open an invite or a reset link
 * (POST /auth/link, /auth/invite and /auth/reset), and the owner who forgot
 * the password (POST /auth/owner-reset, with the server's setup secret).
 */
export function linkRoutes(deps: AppDeps) {
  const links = (db: ConstructorParameters<typeof LinkStore>[0]) =>
    new LinkStore(db, deps.now);

  /** The working link in the body, before any slow password hashing. */
  const require = async (
    store: LinkStore,
    body: unknown,
    kind?: LinkRow['kind'],
  ): Promise<{ token: string; link: LinkRow }> => {
    const token = stringField(body, 'token');
    const link = await store.find(token);
    if (!link || (kind && link.kind !== kind)) throw linkInvalid();
    return { token, link };
  };

  return new Hono<AppEnv>()
    .post('/auth/link', async (c) => {
      const db = c.get('db');
      const { link } = await require(links(db), await readJson(c));
      const account =
        link.accountId === null
          ? undefined
          : await new AccountStore(db, deps.now).get(link.accountId);
      return c.json({
        kind: link.kind,
        ...(account ? { username: account.username } : {}),
        expiresAt: new Date(link.expiresAt).toISOString(),
      });
    })
    .post('/auth/invite', async (c) => {
      const body = await readJson(c);
      const username = stringField(body, 'username', { max: 100 });
      const password = stringField(body, 'password', passwordField);
      const db = c.get('db');
      const store = links(db);
      const { token } = await require(store, body, 'invite');
      if (await new AccountStore(db, deps.now).findByUsername(username)) {
        throw usernameTaken();
      }
      const result = await store.acceptInvite(
        token,
        username,
        await hashPassword(password),
        deps.maxAccounts ?? defaultMaxAccounts,
      );
      switch (result) {
        case 'link_invalid':
          throw linkInvalid();
        case 'username_taken':
          throw usernameTaken();
        case 'account_limit':
          throw accountLimit();
      }
      log('info', 'invite_accepted');
      return c.json({ username }, 201);
    })
    .post('/auth/reset', async (c) => {
      const body = await readJson(c);
      const password = stringField(body, 'password', passwordField);
      const signOut = booleanField(body, 'signOutDevices');
      const db = c.get('db');
      const store = links(db);
      const { token } = await require(store, body, 'reset');
      const id = await store.useReset(token, await hashPassword(password));
      if (id === undefined) throw linkInvalid();
      if (signOut) await new DeviceStore(db, deps.now, id).revokeAll();
      const account = (await new AccountStore(db, deps.now).get(id))!;
      await new LoginRateLimit(db, deps.now).reset(loginKeys(c, account.username));
      log('info', 'password_reset', { account: id });
      return c.json({ username: account.username });
    })
    .post('/auth/owner-reset', async (c) => {
      if (!deps.setupSecret) {
        throw new ApiError(
          503,
          'setup_disabled',
          'SETUP_SECRET is not set on the server.',
        );
      }
      const body = await readJson(c);
      const secret = stringField(body, 'setupSecret', { max: 1024 });
      const password = stringField(body, 'password', passwordField);
      const db = c.get('db');
      const limit = new LoginRateLimit(db, deps.now);
      const keys = [`ip:${clientIp(c)}`, 'setup-secret'];
      await checkRateLimit(limit, keys);
      if (!secretsEqual(secret, deps.setupSecret)) {
        await limit.recordFailure(keys);
        log('warn', 'setup_wrong_secret', { ip: clientIp(c) });
        throw new ApiError(403, 'forbidden', 'Wrong setup secret.');
      }
      const accounts = new AccountStore(db, deps.now);
      const owner = await accounts.get(ownerId);
      if (!owner) throw new ApiError(404, 'not_found', 'There is no account yet.');
      await accounts.setPassword(ownerId, await hashPassword(password));
      await limit.reset([...keys, ...loginKeys(c, owner.username)]);
      log('info', 'owner_password_reset');
      return c.json({ username: owner.username });
    });
}

/** Accounts per server, the owner's included (the MAX_ACCOUNTS variable). */
export const defaultMaxAccounts = 20;

export const accountLimit = () =>
  new ApiError(403, 'account_limit', 'This server has no room for more accounts.');
