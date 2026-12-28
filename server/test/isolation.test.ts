import { describe, expect, it } from 'vitest';

import { AccountStore, removedKeptMs } from '../src/accounts.js';
import { deliverPushItem, type PushSender } from '../src/push/deliver.js';
import { queueDueItems, type PushMessage } from '../src/push/schedule.js';
import { tombstoneMaxAgeMs } from '../src/sync/purge.js';
import { cronSecret, password, record, testApp } from './helpers.js';

const day = 24 * 60 * 60 * 1000;
const hour = 60 * 60 * 1000;

/**
 * Two people on one server, as alike as they can be: the same device id and
 * type, the same task id and the same setting key. Nothing one of them does
 * may show up at the other's.
 */
async function twoPeople() {
  const queued: PushMessage[] = [];
  const sent: { endpoint: string; payload: any }[] = [];
  const sender: PushSender = {
    send: async (sub, payload) => {
      sent.push({ endpoint: sub.endpoint, payload: JSON.parse(payload) });
      return 'ok';
    },
  };
  const t = await testApp(undefined, {
    push: {
      publicKey: 'key',
      scheduler: { enqueue: async (msg) => void queued.push(msg) },
      sender,
    },
  });
  await t.setup();
  const friendId = await t.addAccount('Friend');
  const owner = await t.login('web', 'web');
  const friend = await t.login('web', 'web', {}, 'Friend');

  /** Every row of an account, to check it didn't change. */
  const rowsOf = async (accountId: number) => {
    const out: Record<string, unknown> = {};
    for (const table of ['devices', 'records', 'push_subscriptions', 'push_items', 'place_links', 'place_items', 'backups', 'photos', 'device_links']) {
      out[table] = (
        await t.db.execute({
          sql: `SELECT * FROM ${table} WHERE account_id = ? ORDER BY 1, 2, 3`,
          args: [accountId],
        })
      ).rows.map((r) => ({ ...r }));
    }
    out['purged_seq'] = (
      await t.db.execute({ sql: 'SELECT purged_seq FROM accounts WHERE id = ?', args: [accountId] })
    ).rows[0]?.['purged_seq'];
    return out;
  };
  const push = (token: string, changes: unknown[]) =>
    t.request('POST', '/sync', { token, body: { changes } });
  const pull = async (token: string, since = 0) =>
    (await t.request('GET', `/sync?since=${since}`, { token })).body.changes.map(
      (c: any) => c.record,
    );
  const subscribe = (token: string, who: string) =>
    t.request('PUT', '/push/subscription', {
      token,
      body: { endpoint: `https://push.example.com/${who}`, keys: { p256dh: 'p', auth: 'a' } },
    });
  const plan = (token: string, title: string, device = 'web') =>
    t.request('PUT', `/push/plan/${device}`, {
      token,
      body: {
        items: [{ key: '1', fireAt: t.clock.now + hour, taskId: 't1', title, body: '' }],
      },
    });

  const at = new Date(t.clock.now).toISOString();
  await push(owner, [
    { type: 'task', record: record('t1', at, { title: 'owner task' }) },
    { type: 'subtask', record: record('s1', at, { taskId: 't1' }) },
    { type: 'setting', record: record('week_start', at, { value: 'sunday' }) },
  ]);
  await subscribe(owner, 'owner');
  await plan(owner, 'owner reminder');
  return { ...t, queued, sent, sender, owner, friend, friendId, rowsOf, push, pull, subscribe, plan };
}

describe('accounts are separate', () => {
  it('a new account starts empty, and pulls only its own records', async () => {
    const t = await twoPeople();
    expect(await t.pull(t.friend)).toEqual([]);
    const before = await t.rowsOf(1);
    const later = new Date(t.clock.now + day).toISOString();
    const pushed = await t.push(t.friend, [
      { type: 'task', record: record('t1', later, { title: 'friend task' }) },
      { type: 'setting', record: record('week_start', later, { value: 'monday' }) },
    ]);
    expect(pushed.body.results.map((r: any) => r.status)).toEqual(['applied', 'applied']);
    expect(await t.rowsOf(1)).toEqual(before);
    expect((await t.pull(t.friend)).map((r: any) => r.title ?? r.value)).toEqual([
      'friend task',
      'monday',
    ]);
    expect((await t.pull(t.owner)).map((r: any) => r.title ?? r.value)).toEqual([
      'owner task',
      undefined,
      'sunday',
    ]);
  });

  it('device changes stay in the account, even with the same device id', async () => {
    const t = await twoPeople();
    const before = await t.rowsOf(1);
    const { friend: token, request } = t;
    expect((await request('GET', '/devices', { token })).body.devices).toHaveLength(1);
    await t.login('laptop', 'linux', {}, 'friend');
    await request('PATCH', '/devices/web', { token, body: { name: 'Mine', timeZone: 'Asia/Tokyo' } });
    await request('PATCH', '/devices/laptop', { token, body: { main: true } });
    await request('POST', '/devices/claim-main', { token, body: { password } });
    await request('DELETE', '/devices/web', { token });
    expect(await t.rowsOf(1)).toEqual(before);
    expect((await request('GET', '/devices', { token: t.owner })).body.devices).toMatchObject([
      { id: 'web', name: 'Device web', main: true, deleted: false, pushEnabled: true },
    ]);
  });

  it('a device of another account is unknown', async () => {
    const t = await twoPeople();
    const phone = await t.login('owner-phone', 'web');
    const before = await t.rowsOf(1);
    const { friend: token, request } = t;
    expect((await request('PATCH', '/devices/owner-phone', { token, body: { name: 'x' } })).status).toBe(404);
    expect((await request('DELETE', '/devices/owner-phone', { token })).status).toBe(404);
    expect((await t.plan(token, 'hello', 'owner-phone')).status).toBe(404);
    expect(await t.rowsOf(1)).toEqual(before);
    expect((await request('GET', '/devices', { token: phone })).status).toBe(200);
  });

  it('a link for a new device adds it to the account that made it, and no other', async () => {
    const t = await twoPeople();
    const { friend: token, request } = t;
    const mine = (await request('POST', '/devices/links', { token: t.owner })).body;
    const theirs = (await request('POST', '/devices/links', { token })).body;
    const ask = async (link: string) =>
      (await request('POST', '/auth/device-link', {
        body: { token: link, device: { id: 'phone', name: 'Phone', type: 'web' } },
      })).body.token;
    await ask(mine.token);
    const phone = await ask(theirs.token);
    const before = await t.rowsOf(1);
    // Both made theirs on a device called "web".
    expect((await request('GET', `/devices/links/${mine.id}`, { token })).status).toBe(404);
    expect((await request('POST', `/devices/links/${mine.id}/approve`, { token })).status).toBe(404);
    await request('DELETE', `/devices/links/${mine.id}`, { token });
    expect((await request('POST', `/devices/links/${theirs.id}/approve`, { token })).status).toBe(200);
    await request('DELETE', '/devices/web', { token });
    expect(await t.rowsOf(1)).toEqual(before);
    expect(await t.pull(phone)).toEqual([]);
    expect((await request('GET', '/devices', { token: phone })).body.devices).toHaveLength(2);
  });

  it('encryption stays in the account', async () => {
    const t = await twoPeople();
    const before = await t.rowsOf(1);
    const keyId = 'a'.repeat(32);
    const headers = { 'taskwise-key': keyId };
    const body = { keyId, wrapped: { v: 1 }, password };
    const at = new Date(t.clock.now).toISOString();
    await t.push(t.friend, [{ type: 'task', record: record('t1', at, { title: 'mine' }) }]);
    const call = (method: string, path: string, data: unknown) =>
      t.request(method, path, { token: t.friend, headers, body: data });
    expect((await call('POST', '/encryption', body)).body.remaining).toBe(1);
    const enc = record('t1', at, { enc: `1.${keyId}.AAAA`, updatedByDevice: 'web' });
    const changes = [{ type: 'task', record: enc }];
    expect((await call('POST', '/encryption/records', { changes, plain: false })).body.remaining).toBe(0);
    expect((await call('PUT', '/encryption', body)).status).toBe(200);
    // The owner's account doesn't notice, and the friend's key means nothing there.
    expect((await t.request('GET', '/encryption', { token: t.owner })).body.keyId).toBeNull();
    expect((await t.pull(t.owner)).length).toBe(3);
    expect((await t.request('GET', '/sync', { token: t.owner, headers })).status).toBe(409);
    expect(await t.rowsOf(1)).toEqual(before);
    expect((await call('POST', '/encryption/reset', { password })).status).toBe(200);
    expect(await t.rowsOf(1)).toEqual(before);
  });

  it('push plans and subscriptions stay in the account', async () => {
    const t = await twoPeople();
    const before = await t.rowsOf(1);
    await t.subscribe(t.friend, 'friend');
    await t.plan(t.friend, 'friend reminder');
    // Someone else's endpoint can't be removed.
    await t.request('DELETE', '/push/subscription', {
      token: t.friend,
      body: { endpoint: 'https://push.example.com/owner' },
    });
    expect(await t.rowsOf(1)).toEqual(before);

    const at = t.clock.now + hour;
    expect(t.queued).toHaveLength(2);
    for (const msg of t.queued) await deliverPushItem(t.db, t.sender, msg, at);
    expect(t.sent.map((s) => [s.endpoint, s.payload.title])).toEqual([
      ['https://push.example.com/owner', 'owner reminder'],
      ['https://push.example.com/friend', 'friend reminder'],
    ]);
  });

  it('queueing one device leaves the same id in another account alone', async () => {
    const t = await twoPeople();
    await t.subscribe(t.friend, 'friend');
    await t.plan(t.friend, 'friend reminder');
    await t.db.execute('UPDATE push_items SET queued_at = NULL');
    t.queued.length = 0;
    const scheduler = { enqueue: async (msg: PushMessage) => void t.queued.push(msg) };
    await queueDueItems(t.db, scheduler, t.clock.now, { accountId: t.friendId, id: 'web' });
    expect(t.queued.map((m) => m.accountId)).toEqual([t.friendId]);
  });

  it('a browser that changes hands gets only the new person\'s reminders', async () => {
    const t = await twoPeople();
    await t.subscribe(t.friend, 'owner'); // the same browser, so the same endpoint
    expect(await deliverPushItem(t.db, t.sender, t.queued[0]!, t.clock.now + hour)).toBe('skipped');
    expect(t.sent).toEqual([]);
  });

  it('the daily job: a purged task takes only its own account\'s children', async () => {
    const t = await twoPeople();
    const before = await t.rowsOf(1);
    const old = new Date(t.clock.now - tombstoneMaxAgeMs - day).toISOString();
    await t.push(t.friend, [
      { type: 'task', record: { ...record('t1', old), deleted: true } },
      { type: 'subtask', record: record('s9', old, { taskId: 't1' }) },
    ]);
    const cron = await t.request('GET', '/cron/daily', { token: cronSecret });
    expect(cron.body.purgedRecords).toBe(2);
    const after = await t.rowsOf(1);
    expect(after['records']).toEqual(before['records']);
    expect(after['purged_seq']).toBe(0);
    // The friend's devices start over; the owner's don't.
    expect((await t.request('GET', '/sync?since=1', { token: t.friend })).status).toBe(410);
    expect((await t.request('GET', '/sync?since=1', { token: t.owner })).status).toBe(200);
    // One backup each, with only its own records.
    const backups = (await t.db.execute('SELECT account_id, data FROM backups ORDER BY id')).rows;
    expect(backups.map((b) => [b['account_id'], JSON.parse(String(b['data'])).records.length])).toEqual([
      [1, 3],
      [t.friendId, 0],
    ]);
  });

  it('usernames don\'t care about capitals or spaces around them', async () => {
    const t = await twoPeople();
    expect(await t.login('d2', 'linux', {}, ' fRIEND ')).toBeTruthy();
  });
});

describe('paused and removed accounts', () => {
  it('a paused account can\'t sync, sign in or get reminders, and loses nothing', async () => {
    const t = await twoPeople();
    await t.subscribe(t.friend, 'friend');
    await t.plan(t.friend, 'friend reminder');
    const accounts = new AccountStore(t.db, () => t.clock.now);
    await accounts.setPaused(t.friendId, true);

    const sync = await t.request('GET', '/sync', { token: t.friend });
    expect([sync.status, sync.body.error.code]).toEqual([403, 'account_paused']);
    const login = await t.request('POST', '/auth/login', {
      body: { username: 'friend', password, device: { id: 'x', name: 'x', type: 'linux' } },
    });
    expect([login.status, login.body.error.code]).toEqual([403, 'account_paused']);
    // Only the right password learns that it's paused.
    const wrong = await t.request('POST', '/auth/login', {
      body: { username: 'friend', password: 'nope', device: { id: 'x', name: 'x', type: 'linux' } },
    });
    expect(wrong.status).toBe(401);
    expect(await deliverPushItem(t.db, t.sender, t.queued.at(-1)!, t.clock.now + hour)).toBe('skipped');
    expect((await t.request('GET', '/sync', { token: t.owner })).status).toBe(200);

    await accounts.setPaused(t.friendId, false);
    expect((await t.request('GET', '/sync', { token: t.friend })).status).toBe(200);
  });

  it('a removed account is signed out at once, and can come back for 30 days', async () => {
    const t = await twoPeople();
    await t.push(t.friend, [
      { type: 'task', record: record('mine', new Date(t.clock.now).toISOString()) },
    ]);
    const accounts = new AccountStore(t.db, () => t.clock.now);
    await accounts.remove(t.friendId);
    expect((await t.request('GET', '/sync', { token: t.friend })).status).toBe(401);
    expect(await t.login('x', 'linux', {}, 'friend')).toBeUndefined();

    t.clock.now += removedKeptMs - 1;
    const cron = () => t.request('GET', '/cron/daily', { token: cronSecret });
    expect((await cron()).body.deletedAccounts).toBe(0);
    await accounts.restore(t.friendId);
    // The old token stays dead: they sign in again, and find their tasks.
    expect((await t.request('GET', '/sync', { token: t.friend })).status).toBe(401);
    const again = await t.login('web', 'web', {}, 'friend');
    expect((await t.pull(again)).map((r: any) => r.id)).toEqual(['mine']);
  });

  it('after 30 days everything of a removed account is deleted, and nothing else', async () => {
    const t = await twoPeople();
    await t.push(t.friend, [
      { type: 'task', record: record('mine', new Date(t.clock.now).toISOString()) },
    ]);
    const cron = () => t.request('GET', '/cron/daily', { token: cronSecret });
    await cron(); // a backup of both
    await t.request('POST', '/devices/links', { token: t.friend });
    const before = await t.rowsOf(1);
    await new AccountStore(t.db, () => t.clock.now).remove(t.friendId);
    t.clock.now += removedKeptMs;
    expect(await new AccountStore(t.db, () => t.clock.now).deleteExpired()).toBe(1);
    expect(await t.rowsOf(1)).toEqual(before);
    const left = await t.rowsOf(t.friendId);
    for (const [table, rows] of Object.entries(left)) {
      expect(rows ?? [], table).toEqual([]);
    }
    // The id isn't given to the next person.
    expect(await t.addAccount('Next')).toBe(t.friendId + 1);
  });

  it('the owner can\'t be paused or removed', async () => {
    const t = await twoPeople();
    const accounts = new AccountStore(t.db, () => t.clock.now);
    await accounts.setPaused(1, true);
    await expect(accounts.remove(1)).rejects.toThrow();
    expect((await t.request('GET', '/sync', { token: t.owner })).status).toBe(200);
  });
});

it('an owner whose name has other letters than A-Z still signs in after migration 5', async () => {
  const t = await testApp();
  await t.setup();
  // As written before 1.6.0: decomposed, upper case; the key as SQL made it.
  const name = 'E\u0301MILE';
  await t.db.execute({
    sql: 'UPDATE accounts SET username = ?, username_key = lower(trim(?)) WHERE id = 1',
    args: [name, name],
  });
  for (const typed of [name, name.normalize('NFC'), '\u00e9mile']) {
    expect(await t.login('pc', 'linux', {}, typed)).toBeTruthy();
  }
  // Nor can anyone else take it.
  const token = await t.login('pc', 'linux', {}, name);
  const invite = await t.request('POST', '/people/invites', { token, body: {} });
  const taken = await t.request('POST', '/auth/invite', {
    body: { token: invite.body.token, username: '\u00c9mile', password },
  });
  expect(taken.status).toBe(409);
});
