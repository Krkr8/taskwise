import { describe, expect, it } from 'vitest';

import { configFromEnv } from '../src/config.js';
import { password, record, testApp } from './helpers.js';

const day = 24 * 60 * 60 * 1000;

async function withFriend() {
  const t = await testApp();
  await t.setup();
  const owner = await t.login('pc');
  const friendId = await t.addAccount('friend');
  const friend = await t.login('phone', 'web', {}, 'friend');
  const people = async () => (await t.request('GET', '/people', { token: owner })).body;
  const person = async () => (await people()).people[1];
  return { ...t, owner, friend, friendId, people, person };
}

describe('GET /people', () => {
  it('lists everyone and the open invites, the owner first', async () => {
    const t = await withFriend();
    const made = await t.request('POST', '/people/invites', {
      token: t.owner,
      body: { label: ' Sam ' },
    });
    expect(made.status).toBe(201);
    const at = new Date(t.clock.now).toISOString();
    expect(await t.people()).toEqual({
      people: [
        {
          id: 1,
          username: 'owner',
          owner: true,
          createdAt: at,
          lastSeenAt: at,
          devices: 1,
          pausedAt: null,
          deleteAt: null,
        },
        {
          id: t.friendId,
          username: 'friend',
          owner: false,
          createdAt: at,
          lastSeenAt: at,
          devices: 1,
          pausedAt: null,
          deleteAt: null,
        },
      ],
      invites: [
        {
          id: made.body.id,
          label: 'Sam',
          expiresAt: new Date(t.clock.now + 7 * day).toISOString(),
        },
      ],
      limit: 20,
    });
  });

  it('shows nothing of what people wrote', async () => {
    const t = await withFriend();
    await t.request('POST', '/sync', {
      token: t.friend,
      body: {
        changes: [
          {
            type: 'task',
            record: record('t1', '2026-10-31T12:00:00.000Z', { title: 'secret plan' }),
          },
        ],
      },
    });
    const text = JSON.stringify(await t.people());
    expect(text).not.toContain('secret plan');
    expect(text).not.toContain('argon2');
    expect(text).not.toContain('Device phone');
  });
});

describe('/people is only for the owner', () => {
  it.each([
    ['GET', '/people'],
    ['POST', '/people/invites'],
    ['DELETE', '/people/invites/1'],
    ['POST', '/people/2/reset-link'],
    ['POST', '/people/1/reset-link'],
    ['PATCH', '/people/2'],
    ['PATCH', '/people/1'],
    ['POST', '/people/2/remove'],
    ['POST', '/people/2/restore'],
    ['POST', '/people/1/remove'],
  ])('%s %s', async (method, path) => {
    const t = await withFriend();
    const body =
      method === 'GET' || method === 'DELETE' ? {} : { body: { password, paused: true } };
    const asFriend = await t.request(method, path, { token: t.friend, ...body });
    expect(asFriend.status).toBe(403);
    expect(asFriend.body.error.code).toBe('owner_only');
    expect((await t.request(method, path, body)).status).toBe(401);
  });
});

describe('managing people', () => {
  it('pause and resume', async () => {
    const t = await withFriend();
    const pause = (paused: unknown) =>
      t.request('PATCH', `/people/${t.friendId}`, { token: t.owner, body: { paused } });
    expect((await pause(true)).status).toBe(200);
    expect((await t.person()).pausedAt).toBe(new Date(t.clock.now).toISOString());
    const blocked = await t.request('GET', '/sync', { token: t.friend });
    expect(blocked.status).toBe(403);
    expect(blocked.body.error.code).toBe('account_paused');
    expect((await t.request('GET', '/sync', { token: t.owner })).status).toBe(200);

    expect((await pause(false)).status).toBe(200);
    expect((await t.person()).pausedAt).toBeNull();
    expect((await t.request('GET', '/sync', { token: t.friend })).status).toBe(200);
    expect((await pause('yes')).status).toBe(400);
  });

  it('remove and bring back, with the owner’s password', async () => {
    const t = await withFriend();
    const path = `/people/${t.friendId}`;
    const wrong = await t.request('POST', `${path}/remove`, {
      token: t.owner,
      body: { password: 'wrong' },
    });
    expect(wrong.status).toBe(403);
    expect(wrong.body.error.code).toBe('wrong_password');
    expect((await t.request('GET', '/sync', { token: t.friend })).status).toBe(200);

    const removed = await t.request('POST', `${path}/remove`, {
      token: t.owner,
      body: { password },
    });
    expect(removed.status).toBe(200);
    expect(await t.person()).toMatchObject({
      devices: 0,
      deleteAt: new Date(t.clock.now + 30 * day).toISOString(),
    });
    expect((await t.request('GET', '/sync', { token: t.friend })).status).toBe(401);
    const reset = await t.request('POST', `${path}/reset-link`, {
      token: t.owner,
      body: { password },
    });
    expect(reset.status).toBe(409);

    expect((await t.request('POST', `${path}/restore`, { token: t.owner })).status).toBe(200);
    expect((await t.person()).deleteAt).toBeNull();
    expect(await t.login('phone', 'web', {}, 'friend')).toBeTruthy();
  });

  it('a reset link needs the owner’s password', async () => {
    const t = await withFriend();
    const make = (pw: string) =>
      t.request('POST', `/people/${t.friendId}/reset-link`, {
        token: t.owner,
        body: { password: pw },
      });
    expect((await make('wrong')).body.error.code).toBe('wrong_password');
    const made = await make(password);
    expect(made.status).toBe(201);
    expect(made.body).toMatchObject({
      expiresAt: new Date(t.clock.now + day).toISOString(),
    });
    for (let i = 0; i < 5; i++) await make('wrong');
    expect((await make(password)).status).toBe(429);
  });

  it('none of it works on the owner, or on nobody', async () => {
    const t = await withFriend();
    for (const [id, status] of [['1', 400], ['99', 404], ['x', 404]] as const) {
      const call = async (method: string, path: string) =>
        (
          await t.request(method, `/people/${id}${path}`, {
            token: t.owner,
            body: { password, paused: true },
          })
        ).status;
      expect(await call('PATCH', '')).toBe(status);
      expect(await call('POST', '/remove')).toBe(status);
      expect(await call('POST', '/restore')).toBe(status);
      expect(await call('POST', '/reset-link')).toBe(status);
    }
    expect((await t.request('GET', '/sync', { token: t.owner })).status).toBe(200);
  });
});

it('MAX_ACCOUNTS is read from the environment; nonsense means the default', () => {
  expect(configFromEnv({ MAX_ACCOUNTS: '5' }).maxAccounts).toBe(5);
  expect(configFromEnv({ MAX_ACCOUNTS: 'many' }).maxAccounts).toBeUndefined();
  expect(configFromEnv({}).maxAccounts).toBeUndefined();
});
