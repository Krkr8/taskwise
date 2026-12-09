import { afterEach, describe, expect, it, vi } from 'vitest';

import { createApp } from '../src/api.js';
import type { PushSender } from '../src/push/deliver.js';
import { testApp } from './helpers.js';

const minute = 60 * 1000;

type Answer = 'ok' | 'gone' | 'throw';

async function ready() {
  const sent: { endpoint: string; payload: any }[] = [];
  const answers: Record<string, Answer> = {};
  const sender: PushSender = {
    send: async (sub, payload) => {
      const answer = answers[sub.endpoint] ?? 'ok';
      if (answer === 'throw') throw new Error('push service down');
      if (answer === 'ok') sent.push({ endpoint: sub.endpoint, payload: JSON.parse(payload) });
      return answer;
    },
  };
  const t = await testApp(undefined, {
    push: { publicKey: 'key', scheduler: { enqueue: async () => {} }, sender },
  });
  await t.setup();
  const laptop = await t.login('laptop', 'linux');
  const phone = await t.login('phone', 'web');
  const endpoint = 'https://push.example.com/phone';
  const subscribe = (token = phone, at = endpoint) =>
    t.request('PUT', '/push/subscription', {
      token,
      body: { endpoint: at, keys: { p256dh: 'p', auth: 'a' } },
    });
  await subscribe();
  const item = (taskId: string, placeId = 'home', trigger = 'arrive') => ({
    placeId,
    trigger,
    taskId,
    title: `Title ${taskId}`,
    body: `Body ${taskId}`,
  });
  const upload = (items: unknown, token = laptop, deviceId = 'phone') =>
    t.request('PUT', `/push/places/${deviceId}`, { token, body: { items } });
  const makeLink = async (placeId = 'home', trigger = 'arrive', token = phone) =>
    (await t.request('POST', '/push/place-links', { token, body: { placeId, trigger } })).body
      ?.token as string;
  const links = async (token = phone) =>
    (await t.request('GET', '/push/place-links', { token })).body.links;
  const call = async (link: string, method = 'GET') => {
    const response = await t.app.request(`/api/v1/place/${link}`, { method });
    return { status: response.status, text: await response.text(), headers: response.headers };
  };
  const titles = () => sent.map((s) => s.payload.title);
  return { ...t, sent, answers, laptop, phone, endpoint, subscribe, item, upload, makeLink, links, call, titles };
}

describe('place links', () => {
  afterEach(() => vi.restoreAllMocks());

  it('arriving sends the reminders of that place and trigger only', async () => {
    const { upload, item, makeLink, call, sent, titles } = await ready();
    expect(
      (
        await upload([
          item('a'),
          item('b'),
          item('c', 'home', 'leave'),
          item('d', 'work', 'arrive'),
        ])
      ).status,
    ).toBe(204);
    const response = await call(await makeLink());
    expect(response).toMatchObject({ status: 200, text: 'OK' });
    expect(response.headers.get('cache-control')).toBe('no-store');
    expect(titles()).toEqual(['Title a', 'Title b']);
    expect(sent[0]!.payload).toEqual({
      title: 'Title a',
      body: 'Body a',
      taskId: 'a',
      key: 'place:a',
    });
  });

  it('works with POST too', async () => {
    const { upload, item, makeLink, call, titles } = await ready();
    await upload([item('a')]);
    expect((await call(await makeLink(), 'POST')).status).toBe(200);
    expect(titles()).toEqual(['Title a']);
  });

  it('HEAD does nothing', async () => {
    const { upload, item, makeLink, call, titles, links } = await ready();
    await upload([item('a')]);
    const link = await makeLink();
    expect((await call(link, 'HEAD')).status).toBe(200);
    expect(titles()).toEqual([]);
    expect((await links())[0].calledAt).toBeNull();
  });

  it('an unknown link is a 404', async () => {
    const { call } = await ready();
    expect((await call('tw_nothing')).status).toBe(404);
  });

  it('sends one round per 30 minutes, and notes every call', async () => {
    const { upload, item, makeLink, call, titles, links, clock } = await ready();
    await upload([item('a')]);
    const link = await makeLink();
    await call(link);
    clock.now += 29 * minute;
    expect((await call(link)).status).toBe(200);
    expect(titles()).toHaveLength(1);
    expect(await links()).toEqual([
      { placeId: 'home', trigger: 'arrive', calledAt: new Date(clock.now).toISOString() },
    ]);
    clock.now += minute;
    await call(link);
    expect(titles()).toHaveLength(2);
  });

  it('two calls at once send one round', async () => {
    const { upload, item, makeLink, call, titles } = await ready();
    await upload([item('a')]);
    const link = await makeLink();
    await Promise.all([call(link), call(link)]);
    expect(titles()).toEqual(['Title a']);
  });

  it('a call with nothing to send (a test run) does not use up the round', async () => {
    const { upload, item, makeLink, call, titles, clock } = await ready();
    const link = await makeLink();
    expect((await call(link)).status).toBe(200);
    clock.now += minute;
    await upload([item('a')]);
    await call(link);
    expect(titles()).toEqual(['Title a']);
  });

  it('sends at most 10 notifications', async () => {
    const { upload, item, makeLink, call, titles } = await ready();
    await upload(Array.from({ length: 12 }, (_, i) => item(`t${i}`)));
    await call(await makeLink());
    expect(titles()).toHaveLength(10);
  });

  it('if every push fails, the next call tries again', async () => {
    const { upload, item, makeLink, call, titles, answers, endpoint } = await ready();
    vi.spyOn(console, 'log').mockImplementation(() => {});
    vi.spyOn(console, 'error').mockImplementation(() => {});
    await upload([item('a')]);
    const link = await makeLink();
    answers[endpoint] = 'throw';
    expect((await call(link)).status).toBe(503);
    answers[endpoint] = 'ok';
    expect((await call(link)).status).toBe(200);
    expect(titles()).toEqual(['Title a']);
  });

  it('forgets a subscription the push service dropped', async () => {
    const { upload, item, makeLink, call, answers, endpoint, db } = await ready();
    await upload([item('a')]);
    answers[endpoint] = 'gone';
    expect((await call(await makeLink())).status).toBe(200);
    expect((await db.execute('SELECT 1 FROM push_subscriptions')).rows).toEqual([]);
  });

  it('a new link replaces the old one; deleting it ends it', async () => {
    const { request, phone, makeLink, call, links } = await ready();
    const old = await makeLink();
    const link = await makeLink();
    expect((await call(old)).status).toBe(404);
    expect((await call(link)).status).toBe(200);
    const body = { placeId: 'home', trigger: 'arrive' };
    expect((await request('DELETE', '/push/place-links', { token: phone, body })).status).toBe(204);
    expect((await call(link)).status).toBe(404);
    expect(await links()).toEqual([]);
  });

  it('the token is stored as a hash only', async () => {
    const { makeLink, db } = await ready();
    const link = await makeLink();
    const row = (await db.execute('SELECT * FROM place_links')).rows[0]!;
    expect(JSON.stringify({ ...row })).not.toContain(link);
  });

  it('a removed device loses its links and texts', async () => {
    const { upload, item, makeLink, call, request, laptop, titles, db } = await ready();
    await upload([item('a')]);
    const link = await makeLink();
    await request('DELETE', '/devices/phone', { token: laptop });
    expect((await call(link)).status).toBe(404);
    expect(titles()).toEqual([]);
    expect((await db.execute('SELECT 1 FROM place_items')).rows).toEqual([]);
  });

  it('a paused account gets nothing', async () => {
    const { upload, item, makeLink, call, titles, db, clock } = await ready();
    await upload([item('a')]);
    const link = await makeLink();
    await db.execute({ sql: 'UPDATE accounts SET paused_at = ? WHERE id = 1', args: [clock.now] });
    expect((await call(link)).status).toBe(200);
    expect(titles()).toEqual([]);
  });

  it('never reach into another account with the same ids', async () => {
    const { addAccount, login, upload, item, makeLink, call, sent, subscribe, links, phone } =
      await ready();
    await addAccount('Friend');
    const friend = await login('phone', 'web', {}, 'Friend');
    await subscribe(friend, 'https://push.example.com/friend');
    await upload([item('mine')]);
    const mine = await makeLink();
    const theirs = await makeLink('home', 'arrive', friend);
    await upload([item('theirs')], friend);
    await call(theirs);
    expect(sent).toEqual([
      expect.objectContaining({
        endpoint: 'https://push.example.com/friend',
        payload: expect.objectContaining({ taskId: 'theirs' }),
      }),
    ]);
    expect((await links(phone))[0].calledAt).toBeNull();
    await call(mine);
    expect(sent[1]).toMatchObject({ payload: { taskId: 'mine' } });
    // A device that only the other account has.
    await login('friends-tablet', 'web', {}, 'Friend');
    expect((await upload([item('x')], phone, 'friends-tablet')).status).toBe(404);
  });

  it('only web devices have links and texts', async () => {
    const { request, laptop, upload, item } = await ready();
    const body = { placeId: 'home', trigger: 'arrive' };
    expect((await request('POST', '/push/place-links', { token: laptop, body })).status).toBe(400);
    expect((await upload([item('a')], laptop, 'laptop')).status).toBe(404);
    expect((await request('GET', '/push/place-links')).status).toBe(401);
  });

  it('checks what it is sent', async () => {
    const { upload, item, request, phone, makeLink } = await ready();
    expect((await upload('no')).status).toBe(400);
    expect((await upload([item('a', 'home', 'stay')])).status).toBe(400);
    expect((await upload([{ ...item('a'), title: 5 }])).status).toBe(400);
    expect((await upload(Array.from({ length: 201 }, (_, i) => item(`t${i}`)))).status).toBe(400);
    // The same task twice at a place is one reminder.
    expect((await upload([item('a'), item('a')])).status).toBe(204);
    for (const body of [{ placeId: '', trigger: 'arrive' }, { placeId: 'x', trigger: 'no' }, {}]) {
      expect((await request('POST', '/push/place-links', { token: phone, body })).status).toBe(400);
    }
    for (let i = 0; i < 100; i++) await makeLink(`place-${i}`);
    const body = { placeId: 'one more', trigger: 'arrive' };
    expect((await request('POST', '/push/place-links', { token: phone, body })).status).toBe(400);
    // Replacing one of them still works.
    expect(await makeLink('place-1')).toMatch(/^tw_/);
  });

  it('a new upload replaces the texts', async () => {
    const { upload, item, makeLink, call, titles } = await ready();
    await upload([item('a'), item('b')]);
    await upload([{ ...item('b'), title: 'New title' }]);
    await call(await makeLink());
    expect(titles()).toEqual(['New title']);
  });

  it('answer 404 without Web Push', async () => {
    const t = await testApp();
    await t.setup();
    const token = await t.login('phone', 'web');
    const response = await t.request('GET', '/push/place-links', { token });
    expect(response).toMatchObject({ status: 404, body: { error: { code: 'push_not_configured' } } });
  });

  it('a crash never logs the link', async () => {
    const logged: string[] = [];
    for (const method of ['log', 'warn', 'error'] as const) {
      vi.spyOn(console, method).mockImplementation((...args) => void logged.push(args.join(' ')));
    }
    const broken = createApp({
      db: async () => {
        throw new Error('database down');
      },
      setupSecret: undefined,
      cronSecret: undefined,
      now: () => 0,
    });
    expect((await broken.request('/api/v1/place/tw_private')).status).toBe(500);
    expect(logged.join('\n')).toContain('database down');
    expect(logged.join('\n')).not.toContain('tw_private');
  });
});
