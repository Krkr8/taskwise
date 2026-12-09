import { describe, expect, it } from 'vitest';

import type { PushSender } from '../src/push/deliver.js';
import { sendToDevice } from '../src/push/deliver.js';
import { cronSecret, password, record, testApp } from './helpers.js';

const keyId = '0123456789abcdef0123456789abcdef';
const otherKey = 'f'.repeat(32);
const wrapped = { v: 1, salt: 'c2FsdA==', byKey: 'a2V5', byCode: 'Y29kZQ==' };
const at = '2026-10-31T11:00:00.000Z';
const later = '2026-10-31T11:30:00.000Z';

/** A sealed record as the app makes them; the server can't look inside. */
const sealed = (id: string, updatedAt = at, extra: object = {}, key = keyId) =>
  record(id, updatedAt, { enc: `1.${key}.c2VhbGVk`, ...extra });

async function start() {
  const sent: any[] = [];
  const sender: PushSender = {
    send: async (_, payload) => {
      sent.push(JSON.parse(payload));
      return 'ok';
    },
  };
  const t = await testApp(undefined, {
    push: { publicKey: 'key', scheduler: { enqueue: async () => {} }, sender },
  });
  await t.setup();
  const token = await t.login('web', 'web');
  const call = (
    method: string,
    path: string,
    body?: unknown,
    key?: string,
    as = token,
  ) =>
    t.request(method, path, {
      token: as,
      ...(body === undefined ? {} : { body }),
      headers: key ? { 'taskwise-key': key } : {},
    });
  const push = (changes: unknown[], key?: string) =>
    call('POST', '/sync', { changes }, key);
  const task = (r: object) => ({ type: 'task', record: r });
  const turnOn = () => call('POST', '/encryption', { keyId, wrapped, password });
  const rows = async (table: string) =>
    (await t.db.execute(`SELECT * FROM ${table}`)).rows.map((r) => ({ ...r }));
  const records = async () =>
    (await t.db.execute('SELECT id, seq, data FROM records ORDER BY id')).rows.map((r) => ({
      seq: Number(r['seq']),
      ...(JSON.parse(String(r['data'])) as any),
    }));
  return { ...t, token, call, push, task, turnOn, rows, records, sender, sent };
}

const plan = (title: string, body = '') => ({
  items: [{ key: '1', fireAt: Date.parse(later) * 2, taskId: 't', title, body }],
});
const places = (title: string, body = '') => ({
  items: [{ placeId: 'p', trigger: 'arrive', taskId: 't', title, body }],
});

describe('turning encryption on', () => {
  it('is off to start with', async () => {
    const t = await start();
    expect((await t.call('GET', '/encryption')).body).toEqual({
      keyId: null,
      wrapped: null,
      remaining: 0,
    });
    const pulled = await t.call('GET', '/sync?include=account');
    expect(pulled.body.account).toEqual({
      username: 'owner',
      owner: true,
      encryption: null,
      resets: 0,
    });
  });

  it('needs the account password, a key id and the wrapped key', async () => {
    const t = await start();
    const post = (body: object) => t.call('POST', '/encryption', body);
    expect((await post({ keyId, wrapped, password: 'wrong password' })).body.error.code).toBe(
      'wrong_password',
    );
    for (const bad of [
      { wrapped },
      { keyId: 'abc', wrapped },
      { keyId: keyId.toUpperCase(), wrapped },
      { keyId },
      { keyId, wrapped: 'x' },
      { keyId, wrapped: [] },
      { keyId, wrapped: { x: 'y'.repeat(5000) } },
    ]) {
      expect((await post({ password, ...bad })).status, JSON.stringify(bad).slice(0, 80)).toBe(400);
    }
    expect((await t.call('GET', '/encryption')).body.keyId).toBeNull();
  });

  it('stores the wrapped key, and says how many records are left to seal', async () => {
    const t = await start();
    await t.push([t.task(record('a', at)), t.task(record('b', at, { deleted: true }))]);
    const on = await t.turnOn();
    expect(on.status).toBe(200);
    expect(on.body).toEqual({ keyId, wrapped, remaining: 2 });
    expect((await t.call('GET', '/encryption')).body).toEqual({ keyId, wrapped, remaining: 2 });
    expect((await t.call('GET', '/sync?include=account', undefined, keyId)).body.account.encryption).toBe(
      keyId,
    );
    const signIn = await t.request('POST', '/auth/login', {
      body: { username: 'owner', password, device: { id: 'pc', name: 'PC', type: 'linux' } },
    });
    expect(signIn.body.account.encryption).toBe(keyId);
  });

  it('works once: a second device gets a 409 and the first key stays', async () => {
    const t = await start();
    const both = await Promise.all([
      t.turnOn(),
      t.call('POST', '/encryption', { keyId: otherKey, wrapped, password }),
    ]);
    expect(both.map((r) => r.status).sort()).toEqual([200, 409]);
    const winner = both[0]!.status === 200 ? keyId : otherKey;
    expect((await t.call('GET', '/encryption')).body.keyId).toBe(winner);
  });

  it('deletes what still shows the titles: backups and planned reminders', async () => {
    const t = await start();
    await t.push([t.task(record('a', at, { title: 'secret' }))]);
    await t.call('PUT', '/push/plan/web', plan('secret'));
    await t.call('PUT', '/push/places/web', places('secret'));
    await t.request('GET', '/cron/daily', { token: cronSecret });
    expect(await t.rows('backups')).toHaveLength(1);
    expect(await t.rows('push_items')).toHaveLength(1);
    expect(await t.rows('place_items')).toHaveLength(1);
    await t.turnOn();
    expect(await t.rows('backups')).toEqual([]);
    expect(await t.rows('push_items')).toEqual([]);
    expect(await t.rows('place_items')).toEqual([]);
  });
});

describe('the gate', () => {
  it('lets only devices with the key sync and plan reminders', async () => {
    const t = await start();
    await t.turnOn();
    const requests = [
      ['GET', '/sync', undefined],
      ['POST', '/sync', { changes: [t.task(sealed('a'))] }],
      ['PUT', '/push/plan/web', plan('enc1:AAAA')],
      ['PUT', '/push/places/web', places('enc1:AAAA')],
    ] as const;
    for (const [method, path, body] of requests) {
      for (const key of [undefined, otherKey]) {
        const no = await t.call(method, path, body, key);
        expect(no.status, `${method} ${path} ${key}`).toBe(409);
        expect(no.body.error.code).toBe('encryption_key');
      }
      const yes = await t.call(method, path, body, keyId);
      expect(yes.status, `${method} ${path}`).toBeLessThan(300);
    }
  });

  it('refuses a device that still thinks encryption is on', async () => {
    const t = await start();
    for (const [method, path, body] of [
      ['GET', '/sync', undefined],
      ['POST', '/sync', { changes: [] }],
      ['PUT', '/push/plan/web', plan('x')],
      ['PUT', '/push/places/web', places('x')],
    ] as const) {
      expect((await t.call(method, path, body, keyId)).body.error.code).toBe('encryption_key');
    }
  });

  it('takes only sealed records while on, and only plain ones while off', async () => {
    const t = await start();
    expect((await t.push([t.task(sealed('a'))])).status).toBe(400);
    await t.turnOn();
    const bad = [
      record('a', at, { title: 'hello' }),
      sealed('a', at, { title: 'hello' }),
      sealed('a', at, { taskId: { title: 'hello' } }),
      sealed('a', at, { updatedByDevice: { title: 'hello' } }),
      record('a', at, { enc: 'hello' }),
      record('a', at, { enc: `1.${otherKey}.c2VhbGVk` }),
      record('a', at, { enc: `1.${keyId}.hello world` }),
    ];
    for (const r of bad) {
      expect((await t.push([t.task(r)], keyId)).status, JSON.stringify(r)).toBe(400);
    }
    expect(await t.records()).toEqual([]);
    const good = await t.push(
      [
        t.task(sealed('a', at, { updatedByDevice: 'web' })),
        t.task(sealed('b', at, { updatedByDevice: null })),
        { type: 'subtask', record: sealed('c', at, { taskId: 'a' }) },
      ],
      keyId,
    );
    expect(good.body.results.map((r: any) => r.status)).toEqual(['applied', 'applied', 'applied']);
  });

  it('refuses a reminder whose text is readable', async () => {
    const t = await start();
    await t.turnOn();
    for (const body of [plan('hello'), plan('enc1:AAAA', 'hello'), plan('enc1:hello world')]) {
      expect((await t.call('PUT', '/push/plan/web', body, keyId)).status).toBe(400);
    }
    expect((await t.call('PUT', '/push/places/web', places('hello'), keyId)).status).toBe(400);
    expect((await t.call('PUT', '/push/plan/web', plan(`enc1:${'A'.repeat(1900)}`), keyId)).status).toBe(204);
    expect((await t.call('PUT', '/push/plan/web', plan(`enc1:${'A'.repeat(2100)}`), keyId)).status).toBe(400);
  });

  it('a push at the moment encryption turns on is refused, never taken as stale', async () => {
    const t = await start();
    // The push has passed the gate when encryption turns on.
    const original = t.db.batch.bind(t.db);
    let once = true;
    t.db.batch = (async (statements: any, mode: any) => {
      if (once && JSON.stringify(statements).includes('INSERT INTO records')) {
        once = false;
        await t.turnOn();
      }
      return original(statements, mode);
    }) as typeof t.db.batch;
    const pushed = await t.push([t.task(record('a', at, { title: 'hello' }))]);
    expect(pushed.status).toBe(409);
    expect(pushed.body.error.code).toBe('encryption_key');
    expect(await t.records()).toEqual([]);
  });

  it('a reminder plan at that moment is not stored either', async () => {
    for (const [path, body, marker] of [
      ['/push/plan/web', plan('hello'), 'INSERT INTO push_items'],
      ['/push/places/web', places('hello'), 'INTO place_items'],
    ] as const) {
      const t = await start();
      const original = t.db.batch.bind(t.db);
      let once = true;
      t.db.batch = (async (statements: any, mode: any) => {
        if (once && JSON.stringify(statements).includes(marker)) {
          once = false;
          await t.turnOn();
        }
        return original(statements, mode);
      }) as typeof t.db.batch;
      await t.call('PUT', path, body);
      expect(once).toBe(false);
      expect(await t.rows('push_items')).toEqual([]);
      expect(await t.rows('place_items')).toEqual([]);
    }
  });

  it('the browser may send the header', async () => {
    const t = await start();
    const res = await t.app.request('/api/v1/sync', {
      method: 'OPTIONS',
      headers: {
        Origin: 'https://example.com',
        'Access-Control-Request-Method': 'POST',
        'Access-Control-Request-Headers': 'taskwise-key',
      },
    });
    expect(res.headers.get('access-control-allow-headers')).toContain('Taskwise-Key');
  });
});

describe('sealing what is on the server', () => {
  const swap = (t: Awaited<ReturnType<typeof start>>, changes: unknown[], plain = false, key = keyId) =>
    t.call('POST', '/encryption/records', { changes, plain }, key);

  it('swaps the form of records without telling other devices they changed', async () => {
    const t = await start();
    await t.push([
      t.task(record('a', at, { title: 'secret' })),
      { type: 'subtask', record: record('b', at, { taskId: 'a', title: 'secret' }) },
    ]);
    const before = await t.records();
    await t.turnOn();
    const done = await swap(t, [t.task(sealed('a', at, { updatedByDevice: 'web' }))]);
    expect(done.status).toBe(200);
    expect(done.body).toEqual({ remaining: 1 });
    await swap(t, [{ type: 'subtask', record: sealed('b', at, { taskId: 'a', updatedByDevice: 'web' }) }]);
    const after = await t.records();
    expect(after.map((r) => r.seq)).toEqual(before.map((r) => r.seq));
    expect(JSON.stringify(after)).not.toContain('secret');
    expect((await t.call('GET', '/encryption')).body.remaining).toBe(0);
  });

  it('never overwrites an edit made meanwhile, and never adds a record', async () => {
    const t = await start();
    await t.push([t.task(record('a', at)), t.task(record('b', at))]);
    await t.turnOn();
    await t.push([t.task(sealed('a', later)), t.task(sealed('b', later, { deleted: true }))], keyId);
    const before = await t.records();
    const done = await swap(t, [
      t.task(sealed('a', at, { updatedByDevice: 'web' })),
      t.task(sealed('b', later, { updatedByDevice: 'web' })),
      t.task(sealed('a', later, { updatedByDevice: 'phone' })),
      t.task(sealed('c', at)),
    ]);
    expect(done.status).toBe(200);
    expect(await t.records()).toEqual(before);
  });

  it('a backup made half-way goes too', async () => {
    const t = await start();
    await t.push([t.task(record('a', at, { title: 'secret' }))]);
    await t.turnOn();
    await t.request('GET', '/cron/daily', { token: cronSecret });
    await swap(t, [t.task(sealed('a', at, { updatedByDevice: 'web' }))]);
    expect(await t.rows('backups')).toEqual([]);
    await t.request('GET', '/cron/daily', { token: cronSecret });
    expect(JSON.stringify(await t.rows('backups'))).not.toContain('secret');
  });

  it('refuses the wrong form, the wrong key, and an account without encryption', async () => {
    const t = await start();
    await t.push([t.task(record('a', at))]);
    expect((await swap(t, [])).body.error.code).toBe('encryption_key');
    expect((await t.call('POST', '/encryption/records', { changes: [], plain: false })).status).toBe(409);
    await t.turnOn();
    expect((await swap(t, [t.task(record('a', at))])).status).toBe(400);
    expect((await swap(t, [t.task(sealed('a'))], true)).status).toBe(400);
    expect((await swap(t, [], false, otherKey)).body.error.code).toBe('encryption_key');
    expect((await t.call('POST', '/encryption/records', { changes: [], plain: 'no' }, keyId)).status).toBe(400);
  });
});

describe('changing, turning off and starting over', () => {
  it('a new encryption key keeps the key id', async () => {
    const t = await start();
    const put = (body: object, key?: string) => t.call('PUT', '/encryption', body, key);
    const next = { ...wrapped, byKey: 'bmV3' };
    expect((await put({ wrapped: next, password }, keyId)).status).toBe(409);
    await t.turnOn();
    expect((await put({ wrapped: next, password })).status).toBe(409);
    expect((await put({ wrapped: next, password: 'wrong password' }, keyId)).status).toBe(403);
    expect((await put({ wrapped: 'x', password }, keyId)).status).toBe(400);
    expect((await put({ wrapped: next, password }, keyId)).status).toBe(200);
    expect((await t.call('GET', '/encryption')).body).toEqual({ keyId, wrapped: next, remaining: 0 });
  });

  it('turns off once every record is readable again', async () => {
    const t = await start();
    await t.turnOn();
    await t.push([t.task(sealed('a')), t.task(sealed('b'))], keyId);
    await t.call('PUT', '/push/plan/web', plan('enc1:AAAA'), keyId);
    const off = (pass = password, key: string | undefined = keyId) =>
      t.call('POST', '/encryption/off', { password: pass }, key);
    expect((await off('wrong password')).status).toBe(403);
    expect((await t.call('POST', '/encryption/off', { password })).body.error.code).toBe('encryption_key');
    expect((await off()).body.error.code).toBe('conflict');
    const swap = await t.call(
      'POST',
      '/encryption/records',
      {
        changes: ['a', 'b'].map((id) => t.task(record(id, at, { title: id, updatedByDevice: 'web' }))),
        plain: true,
      },
      keyId,
    );
    expect(swap.body).toEqual({ remaining: 0 });
    expect((await t.call('GET', '/encryption')).body.remaining).toBe(2);
    expect((await off()).status).toBe(200);
    expect((await t.call('GET', '/encryption')).body.keyId).toBeNull();
    expect(await t.rows('push_items')).toEqual([]);
    const pulled = await t.call('GET', '/sync');
    expect(pulled.body.changes.map((c: any) => c.record.title)).toEqual(['a', 'b']);
  });

  it('start over deletes what nobody can read, and the device counts as up to date', async () => {
    const t = await start();
    await t.turnOn();
    await t.push([t.task(sealed('a'))], keyId);
    await t.call('PUT', '/push/plan/web', plan('enc1:AAAA'), keyId);
    await t.request('GET', '/cron/daily', { token: cronSecret });
    const reset = (pass: string) => t.call('POST', '/encryption/reset', { password: pass });
    expect((await reset('wrong password')).status).toBe(403);
    expect((await reset(password)).status).toBe(200);
    for (const table of ['records', 'backups', 'push_items', 'place_items']) {
      expect(await t.rows(table), table).toEqual([]);
    }
    expect((await t.call('GET', '/encryption')).body.keyId).toBeNull();
    // No 410: that would make other devices delete the tasks they still have.
    expect((await t.call('GET', '/sync?since=1')).status).toBe(200);
    expect((await reset(password)).body.error.code).toBe('conflict');
  });

  it('start over is counted, for devices that were away', async () => {
    const t = await start();
    const resets = async () =>
      (await t.call('GET', '/sync?include=account')).body.account.resets;
    expect(await resets()).toBe(0);
    await t.turnOn();
    await t.call('POST', '/encryption/reset', { password });
    expect(await resets()).toBe(1);
    await t.call('POST', '/encryption/reset', { password }); // Off already.
    expect(await resets()).toBe(1);
  });

  it('turning off removes a sealed record that no longer opens', async () => {
    const t = await start();
    await t.turnOn();
    await t.push([t.task(sealed('a')), t.task(sealed('b')), t.task(sealed('c'))], keyId);
    const swap = (body: object, key = keyId) => t.call('POST', '/encryption/records', body, key);
    const drop = (id: string, updatedAt = at) => ({ type: 'task', id, updatedAt });
    // Only while making records readable, and only as the device read them.
    expect((await swap({ changes: [], plain: false, drop: [drop('a')] })).status).toBe(400);
    expect((await swap({ changes: [], plain: true, drop: [{ type: 'task', id: 'a' }] })).status).toBe(400);
    expect((await swap({ changes: [], plain: true, drop: [drop('a')] }, otherKey)).status).toBe(409);
    expect((await swap({ changes: [], plain: true, drop: [drop('b', later)] })).body).toEqual({
      remaining: 3,
    });
    expect((await swap({ changes: [], plain: true, drop: [drop('a')] })).body).toEqual({
      remaining: 2,
    });
    // A readable record is never removed this way.
    await t.call(
      'POST',
      '/encryption/records',
      { changes: [t.task(record('b', at, { title: 'b', updatedByDevice: 'web' }))], plain: true },
      keyId,
    );
    expect((await swap({ changes: [], plain: true, drop: [drop('b')] })).body).toEqual({
      remaining: 1,
    });
    expect((await t.records()).map((r) => r.id)).toEqual(['b', 'c']);
  });

  it('turning off removes the sealed copies kept as proof', async () => {
    const t = await start();
    await t.turnOn();
    await t.push([t.task(sealed('a'))], keyId);
    const proof = `1.${keyId}.c2VhbGVk`;
    await t.call(
      'POST',
      '/encryption/records',
      {
        changes: [t.task(record('a', at, { title: 'a', updatedByDevice: 'web', encCopy: proof }))],
        plain: true,
      },
      keyId,
    );
    expect((await t.records())[0].encCopy).toBe(proof);
    expect((await t.call('POST', '/encryption/off', { password }, keyId)).status).toBe(200);
    const [a] = await t.records();
    expect(a.encCopy).toBeUndefined();
    expect(a.title).toBe('a');
  });

  it('a wrong password counts as a failed sign-in', async () => {
    const t = await start();
    for (let i = 0; i < 12; i++) {
      await t.call('POST', '/encryption/reset', { password: 'wrong password' });
    }
    expect((await t.call('POST', '/encryption/reset', { password })).status).toBe(429);
  });
});

it('a sealed reminder is sent whole', async () => {
  const t = await start();
  await t.call('PUT', '/push/subscription', {
    endpoint: 'https://push.example.com/x',
    keys: { p256dh: 'p', auth: 'a' },
  });
  const title = `enc1:${'A'.repeat(1500)}`;
  const send = (text: string) =>
    sendToDevice(t.db, t.sender, { accountId: 1, id: 'web' }, { key: '1', taskId: 't', title: text, body: '' });
  await send(title);
  expect(t.sent.at(-1).title).toBe(title);
  await send('A'.repeat(1500));
  expect(t.sent.at(-1).title).toHaveLength(200);
});
