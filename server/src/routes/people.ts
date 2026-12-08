import { Hono, type Context } from 'hono';
import { createMiddleware } from 'hono/factory';

import { AccountStore, ownerId, removedKeptMs, type AccountRow } from '../accounts.js';
import { confirmPassword } from '../auth/confirm.js';
import { hashPassword, passwordField } from '../auth/password.js';
import {
  booleanField,
  readJson,
  stringField,
  type AppDeps,
  type AppEnv,
} from '../context.js';
import { DeviceStore } from '../devices.js';
import { ApiError, badRequest } from '../errors.js';
import { LinkStore, maxLabelLength, type NewLink } from '../links.js';
import { log } from '../log.js';
import { accountLimit, defaultMaxAccounts } from './links.js';

const currentPassword = { max: 1024, trim: false };

/** POST /auth/password: a signed-in person changes their own password. */
export function passwordRoutes(deps: AppDeps) {
  return new Hono<AppEnv>().post('/auth/password', async (c) => {
    const body = await readJson(c);
    const current = stringField(body, 'currentPassword', currentPassword);
    const next = stringField(body, 'newPassword', passwordField);
    const signOutOthers = booleanField(body, 'signOutOthers');
    const me = c.get('device');
    const accounts = new AccountStore(c.get('db'), deps.now);
    await confirmPassword(c, deps, (await accounts.get(me.accountId))!, current);
    await accounts.setPassword(me.accountId, await hashPassword(next));
    if (signOutOthers) {
      await new DeviceStore(c.get('db'), deps.now, me.accountId).revokeAll(me.id);
    }
    log('info', 'password_changed', { account: me.accountId });
    return c.json({});
  });
}

/**
 * /people: the owner (account 1) invites people and manages their accounts.
 * It shows who has an account and when they last synced, never their data.
 * Making a reset link and removing someone need the owner's password again.
 */
export function peopleRoutes(deps: AppDeps) {
  const ownerOnly = createMiddleware<AppEnv>(async (c, next) => {
    if (c.get('device').accountId !== ownerId) {
      throw new ApiError(
        403,
        'owner_only',
        'Only the person who runs this server can do that.',
      );
    }
    await next();
  });
  const maxAccounts = deps.maxAccounts ?? defaultMaxAccounts;
  const accountsIn = (c: Context<AppEnv>) => new AccountStore(c.get('db'), deps.now);
  const linksIn = (c: Context<AppEnv>) => new LinkStore(c.get('db'), deps.now);
  const confirmOwner = async (c: Context<AppEnv>, body: unknown) =>
    confirmPassword(
      c,
      deps,
      (await accountsIn(c).get(ownerId))!,
      stringField(body, 'password', currentPassword),
    );
  const isFull = async (c: Context<AppEnv>) =>
    (await accountsIn(c).countActive()) >= maxAccounts;

  /** The account in the path: another person's, never the owner's own. */
  const target = async (c: Context<AppEnv>): Promise<AccountRow> => {
    const id = idParam(c);
    if (id === ownerId) throw badRequest("This doesn't work on your own account.");
    const account = await accountsIn(c).get(id);
    if (!account) throw new ApiError(404, 'not_found', 'No such account.');
    return account;
  };

  return new Hono<AppEnv>()
    .use('/people', ownerOnly)
    .use('/people/*', ownerOnly)
    .get('/people', async (c) => {
      const people = await accountsIn(c).overview();
      const invites = await linksIn(c).openInvites();
      return c.json({
        people: people.map((p) => ({
          id: p.id,
          username: p.username,
          owner: p.id === ownerId,
          createdAt: iso(p.createdAt),
          lastSeenAt: iso(p.lastSeenAt),
          devices: p.devices,
          pausedAt: iso(p.pausedAt),
          deleteAt: iso(p.removedAt === null ? null : p.removedAt + removedKeptMs),
        })),
        invites: invites.map((i) => ({
          id: i.id,
          label: i.label,
          expiresAt: iso(i.expiresAt),
        })),
        limit: maxAccounts,
      });
    })
    .post('/people/invites', async (c) => {
      const body = await readJson(c);
      const label = stringField({ label: '', ...(body as object) }, 'label', {
        min: 0,
        max: maxLabelLength,
      });
      if (await isFull(c)) throw accountLimit();
      const link = await linksIn(c).createInvite(label);
      log('info', 'invite_created');
      return c.json(linkJson(link), 201);
    })
    .delete('/people/invites/:id', async (c) => {
      if (!(await linksIn(c).cancelInvite(idParam(c)))) {
        throw new ApiError(404, 'not_found', 'No such invite.');
      }
      return c.json({});
    })
    .post('/people/:id/reset-link', async (c) => {
      const body = await readJson(c);
      const account = await target(c);
      await confirmOwner(c, body);
      if (account.removedAt !== null) {
        throw new ApiError(409, 'conflict', 'That account was removed.');
      }
      const link = await linksIn(c).createReset(account.id);
      log('info', 'reset_link_created', { account: account.id });
      return c.json(linkJson(link), 201);
    })
    .patch('/people/:id', async (c) => {
      const body = (await readJson(c)) as Record<string, unknown> | null;
      const paused = body?.['paused'];
      if (typeof paused !== 'boolean') {
        throw badRequest('"paused" must be true or false.');
      }
      const account = await target(c);
      await accountsIn(c).setPaused(account.id, paused);
      log('info', paused ? 'account_paused' : 'account_resumed', { account: account.id });
      return c.json({});
    })
    .post('/people/:id/remove', async (c) => {
      const body = await readJson(c);
      const account = await target(c);
      await confirmOwner(c, body);
      await accountsIn(c).remove(account.id);
      log('info', 'account_removed', { account: account.id });
      return c.json({});
    })
    .post('/people/:id/restore', async (c) => {
      const account = await target(c);
      if (account.removedAt !== null && (await isFull(c))) throw accountLimit();
      await accountsIn(c).restore(account.id);
      log('info', 'account_restored', { account: account.id });
      return c.json({});
    });
}

function iso(ms: number): string;
function iso(ms: number | null): string | null;
function iso(ms: number | null): string | null {
  return ms === null ? null : new Date(ms).toISOString();
}

const linkJson = (link: NewLink) => ({
  id: link.id,
  token: link.token,
  expiresAt: iso(link.expiresAt),
});

function idParam(c: Context<AppEnv>): number {
  const raw = c.req.param('id') ?? '';
  if (!/^\d{1,15}$/.test(raw)) throw new ApiError(404, 'not_found', 'No such id.');
  return Number(raw);
}
