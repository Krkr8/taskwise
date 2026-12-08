import { describe, expect, it } from 'vitest';

import { loginWindowMs } from '../src/auth/rateLimit.js';
import { inviteMaxAgeMs, resetMaxAgeMs } from '../src/links.js';
import { cronSecret, password, setupSecret, testApp } from './helpers.js';

const newPassword = 'another long password';

async function withOwner(options: { maxAccounts?: number } = {}) {
  const t = await testApp(undefined, options);
  await t.setup();
  const owner = await t.login('pc');
  const invite = async (label?: string): Promise<string> =>
    (
      await t.request('POST', '/people/invites', {
        token: owner,
        body: label === undefined ? {} : { label },
      })
    ).body.token;
  const accept = (token: string, username: string, pw = password) =>
    t.request('POST', '/auth/invite', { body: { token, username, password: pw } });
  const resetLink = async (id: number): Promise<string> =>
    (
      await t.request('POST', `/people/${id}/reset-link`, {
        token: owner,
        body: { password },
      })
    ).body.token;
  const check = (token: string) =>
    t.request('POST', '/auth/link', { body: { token } });
  const signIn = (username: string, pw: string) =>
    t.request('POST', '/auth/login', {
      body: { username, password: pw, device: { id: 'phone', name: 'P', type: 'web' } },
    });
  return { ...t, owner, invite, accept, resetLink, check, signIn };
}

describe('invite links', () => {
  it('make one account, which can sign in and sync', async () => {
    const t = await withOwner();
    const token = await t.invite('Sam');

    const info = await t.check(token);
    expect(info.status).toBe(200);
    expect(info.body).toEqual({
      kind: 'invite',
      expiresAt: new Date(t.clock.now + inviteMaxAgeMs).toISOString(),
    });

    const made = await t.accept(token, ' Sam ');
    expect(made.status).toBe(201);
    expect(made.body).toEqual({ username: 'Sam' });
    const friend = await t.login('phone', 'web', {}, 'sam');
    expect((await t.request('GET', '/sync', { token: friend })).body.changes).toEqual([]);

    // It worked once.
    expect((await t.check(token)).body.error.code).toBe('link_invalid');
    const again = await t.accept(token, 'other');
    expect(again.status).toBe(404);
    expect(again.body.error.code).toBe('link_invalid');
  });

  it('let exactly one of two people in who open it at once', async () => {
    const t = await withOwner();
    const token = await t.invite();
    const results = await Promise.all([t.accept(token, 'one'), t.accept(token, 'two')]);
    expect(results.map((r) => r.status).sort()).toEqual([201, 404]);
    const count = await t.db.execute('SELECT COUNT(*) AS n FROM accounts');
    expect(Number(count.rows[0]!['n'])).toBe(2);
  });

  it('stay usable when the username is taken', async () => {
    const t = await withOwner();
    const token = await t.invite();
    const taken = await t.accept(token, 'OWNER');
    expect(taken.status).toBe(409);
    expect(taken.body.error.code).toBe('username_taken');
    expect((await t.accept(token, 'free')).status).toBe(201);
  });

  it('stop working after 7 days, when cancelled, and for nonsense', async () => {
    const t = await withOwner();
    const token = await t.invite();
    t.clock.now += inviteMaxAgeMs - 1;
    expect((await t.check(token)).status).toBe(200);
    t.clock.now += 1;
    expect((await t.check(token)).status).toBe(404);
    expect((await t.accept(token, 'late')).body.error.code).toBe('link_invalid');

    const cancelled = await t.invite();
    const { invites } = (await t.request('GET', '/people', { token: t.owner })).body;
    expect(invites).toHaveLength(1);
    await t.request('DELETE', `/people/invites/${invites[0].id}`, { token: t.owner });
    expect((await t.accept(cancelled, 'late')).status).toBe(404);

    expect((await t.check('tw_nonsense')).status).toBe(404);
    expect((await t.check('')).status).toBe(400);
  });

  it('need a password of 10 characters', async () => {
    const t = await withOwner();
    const token = await t.invite();
    expect((await t.accept(token, 'sam', 'short')).status).toBe(400);
    expect((await t.accept(token, 'sam')).status).toBe(201);
  });

  it('a reset link makes no account, and an invite resets no password', async () => {
    const t = await withOwner();
    const id = await t.addAccount('friend');
    expect((await t.accept(await t.resetLink(id), 'new')).status).toBe(404);
    const reset = await t.request('POST', '/auth/reset', {
      body: { token: await t.invite(), password: newPassword },
    });
    expect(reset.status).toBe(404);
  });

  it('are limited: 20 accounts by default, the owner included', async () => {
    const t = await withOwner();
    const last = await t.invite();
    const tooMany = await t.invite();
    for (let i = 2; i < 20; i++) {
      await t.db.execute({
        sql: `INSERT INTO accounts (username, username_key, password_hash, created_at)
              VALUES (?, ?, '', 0)`,
        args: [`p${i}`, `p${i}`],
      });
    }
    expect((await t.accept(last, 'twentieth')).status).toBe(201);
    const refused = await t.accept(tooMany, 'p21');
    expect(refused.status).toBe(403);
    expect(refused.body.error.code).toBe('account_limit');
    const inviting = await t.request('POST', '/people/invites', {
      token: t.owner,
      body: {},
    });
    expect(inviting.body.error.code).toBe('account_limit');
    // Removing someone makes room, and the refused invite still works.
    await t.db.execute("UPDATE accounts SET removed_at = 1 WHERE username = 'p5'");
    expect((await t.accept(tooMany, 'p21')).status).toBe(201);
  });

  it('the limit can be set', async () => {
    const t = await withOwner({ maxAccounts: 1 });
    const inviting = await t.request('POST', '/people/invites', {
      token: t.owner,
      body: {},
    });
    expect(inviting.status).toBe(403);
  });
});

describe('reset links', () => {
  it('set a new password once, and keep the devices signed in', async () => {
    const t = await withOwner();
    const id = await t.addAccount('friend');
    const phone = await t.login('phone', 'web', {}, 'friend');
    const token = await t.resetLink(id);
    expect((await t.check(token)).body).toEqual({
      kind: 'reset',
      username: 'friend',
      expiresAt: new Date(t.clock.now + resetMaxAgeMs).toISOString(),
    });

    const reset = () =>
      t.request('POST', '/auth/reset', { body: { token, password: newPassword } });
    const done = await reset();
    expect(done.status).toBe(200);
    expect(done.body).toEqual({ username: 'friend' });
    expect((await reset()).status).toBe(404);

    expect((await t.request('GET', '/devices', { token: phone })).status).toBe(200);
    expect((await t.signIn('friend', password)).status).toBe(401);
    expect((await t.signIn('friend', newPassword)).status).toBe(200);
    // Nobody else's password changed.
    expect((await t.signIn('owner', password)).status).toBe(200);
  });

  it('can sign out that person’s devices, and nobody else’s', async () => {
    const t = await withOwner();
    const id = await t.addAccount('friend');
    const phone = await t.login('pc', 'web', {}, 'friend');
    await t.request('POST', '/auth/reset', {
      body: { token: await t.resetLink(id), password: newPassword, signOutDevices: true },
    });
    expect((await t.request('GET', '/devices', { token: phone })).status).toBe(401);
    expect((await t.request('GET', '/devices', { token: t.owner })).status).toBe(200);
  });

  it('let someone in who is locked out after too many tries', async () => {
    const t = await withOwner();
    const id = await t.addAccount('friend');
    const token = await t.resetLink(id);
    for (let i = 0; i < 5; i++) await t.signIn('friend', 'wrong');
    expect((await t.signIn('friend', password)).status).toBe(429);
    await t.request('POST', '/auth/reset', { body: { token, password: newPassword } });
    expect((await t.signIn('friend', newPassword)).status).toBe(200);
  });

  it('stop working after 24 hours, after a newer one, and once removed', async () => {
    const t = await withOwner();
    const id = await t.addAccount('friend');
    const reset = async (token: string) =>
      (await t.request('POST', '/auth/reset', { body: { token, password: newPassword } }))
        .status;
    const old = await t.resetLink(id);
    const newer = await t.resetLink(id);
    expect(await reset(old)).toBe(404);
    t.clock.now += resetMaxAgeMs;
    expect(await reset(newer)).toBe(404);

    const last = await t.resetLink(id);
    await t.request('POST', `/people/${id}/remove`, { token: t.owner, body: { password } });
    expect(await reset(last)).toBe(404);
  });
});

describe('POST /auth/owner-reset', () => {
  const reset = (t: Awaited<ReturnType<typeof withOwner>>, secret: string) =>
    t.request('POST', '/auth/owner-reset', {
      body: { setupSecret: secret, password: newPassword },
    });

  it('sets the owner’s password with the setup secret', async () => {
    const t = await withOwner();
    await t.addAccount('friend');
    const done = await reset(t, setupSecret);
    expect(done.status).toBe(200);
    expect(done.body).toEqual({ username: 'owner' });
    expect((await t.signIn('owner', newPassword)).status).toBe(200);
    expect((await t.signIn('friend', password)).status).toBe(200);
  });

  it('refuses a wrong secret, and too many of them', async () => {
    const t = await withOwner();
    for (let i = 0; i < 5; i++) expect((await reset(t, 'wrong')).status).toBe(403);
    expect((await reset(t, setupSecret)).status).toBe(429);
    t.clock.now += loginWindowMs;
    expect((await t.signIn('owner', newPassword)).status).toBe(401);
  });

  it('is 404 before there is an account', async () => {
    const t = await testApp();
    const done = await t.request('POST', '/auth/owner-reset', {
      body: { setupSecret, password: newPassword },
    });
    expect(done.status).toBe(404);
  });
});

describe('POST /auth/password', () => {
  it('changes the own password, with the current one', async () => {
    const t = await withOwner();
    await t.addAccount('friend');
    const phone = await t.login('phone', 'web', {}, 'friend');
    const laptop = await t.login('laptop', 'linux', {}, 'friend');
    const change = (currentPassword: string, extra: object = {}) =>
      t.request('POST', '/auth/password', {
        token: phone,
        body: { currentPassword, newPassword, ...extra },
      });

    const wrong = await change('not it');
    expect(wrong.status).toBe(403);
    expect(wrong.body.error.code).toBe('wrong_password');

    expect((await change(password, { signOutOthers: true })).status).toBe(200);
    expect((await t.request('GET', '/devices', { token: phone })).status).toBe(200);
    expect((await t.request('GET', '/devices', { token: laptop })).status).toBe(401);
    expect((await t.signIn('friend', newPassword)).status).toBe(200);
    expect((await t.signIn('owner', password)).status).toBe(200);
    expect((await t.request('GET', '/devices', { token: t.owner })).status).toBe(200);
  });

  it('keeps the other devices signed in unless asked', async () => {
    const t = await withOwner();
    const laptop = await t.login('laptop');
    await t.request('POST', '/auth/password', {
      token: t.owner,
      body: { currentPassword: password, newPassword },
    });
    expect((await t.request('GET', '/devices', { token: laptop })).status).toBe(200);
  });

  it('needs to be signed in, and limits wrong tries', async () => {
    const t = await withOwner();
    const change = (token?: string) =>
      t.request('POST', '/auth/password', {
        ...(token ? { token } : {}),
        body: { currentPassword: 'wrong', newPassword },
      });
    expect((await change()).status).toBe(401);
    for (let i = 0; i < 5; i++) await change(t.owner);
    expect((await change(t.owner)).status).toBe(429);
  });
});

it('the daily job deletes links that stopped working over a week ago', async () => {
  const t = await withOwner();
  await t.invite();
  const count = async () => {
    await t.request('GET', '/cron/daily', {
      headers: { authorization: `Bearer ${cronSecret}` },
    });
    return Number(
      (await t.db.execute('SELECT COUNT(*) AS n FROM account_links')).rows[0]!['n'],
    );
  };
  t.clock.now += 14 * 24 * 60 * 60 * 1000;
  expect(await count()).toBe(1);
  t.clock.now += 1;
  expect(await count()).toBe(0);
});

it('no link is stored readable', async () => {
  const t = await withOwner();
  const token = await t.invite();
  const rows = await t.db.execute('SELECT * FROM account_links');
  expect(JSON.stringify(rows.rows)).not.toContain(token);
});
