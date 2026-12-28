import {
  CLIENT_CAPABILITIES_META_KEY,
  CLIENT_INFO_META_KEY,
  PROTOCOL_VERSION_META_KEY,
} from '@modelcontextprotocol/server';
import { afterEach, describe, expect, it, vi } from 'vitest';

import { AccountStore } from '../src/accounts.js';
import { hashPassword } from '../src/auth/password.js';
import { password, record } from './helpers.js';
import { connectorApp, publicUrl } from './mcp-helpers.js';

type App = Awaited<ReturnType<typeof connectorApp>>;
const minute = 60 * 1000;

afterEach(() => vi.restoreAllMocks());

/** Pushes records as the owner's phone does; the phone is in Baghdad, where it is 15:00 on Saturday 2026-10-31. */
async function withTasks(t: App) {
  const phone = await t.login('phone', 'android', { timeZone: 'Asia/Baghdad' });
  const at = new Date(t.clock.now).toISOString();
  const task = (id: string, extra: object) => ({
    type: 'task',
    record: record(id, at, {
      title: id,
      notes: '',
      dueDate: null,
      dueTimeMinutes: null,
      priority: 'none',
      categoryId: null,
      done: false,
      skipped: false,
      completedAt: null,
      recurrenceRule: null,
      notifyAllDevices: true,
      createdAt: at,
      ...extra,
    }),
  });
  const pushed = await t.request('POST', '/sync', {
    token: phone,
    body: {
      changes: [
        task('late', { dueDate: '2026-10-30', priority: 'low' }),
        task('today-timed', { dueDate: '2026-10-31', dueTimeMinutes: 570, categoryId: 'home' }),
        task('today-all-day', { dueDate: '2026-10-31', notes: 'Ring the DENTIST first' }),
        task('tomorrow', { dueDate: '2026-11-01', priority: 'high' }),
        task('later', { dueDate: '2026-12-24' }),
        task('someday', { priority: 'medium' }),
        task('finished', { done: true, completedAt: at, dueDate: '2026-10-29' }),
        task('passed-over', { done: true, skipped: true, completedAt: at }),
        { ...task('gone', {}), record: { ...task('gone', {}).record, deleted: true } },
        { type: 'category', record: record('home', at, { name: 'Home', colorValue: 4283215696 }) },
        { type: 'category', record: { ...record('old', at, { name: 'Old', colorValue: 1 }), deleted: true } },
        { type: 'tag', record: record('tag-1', at, { name: 'errands' }) },
        { type: 'tag', record: record('tag-2', at, { name: 'calls' }) },
        { type: 'taskTag', record: record('l1', at, { taskId: 'today-timed', tagId: 'tag-1' }) },
        { type: 'taskTag', record: record('l2', at, { taskId: 'someday', tagId: 'tag-2' }) },
        { type: 'taskTag', record: { ...record('l3', at, { taskId: 'late', tagId: 'tag-1' }), deleted: true } },
        { type: 'subtask', record: record('s2', at, { taskId: 'today-timed', title: 'Second', done: false, sortOrder: 1 }) },
        { type: 'subtask', record: record('s1', at, { taskId: 'today-timed', title: 'First', done: true, sortOrder: 0 }) },
        { type: 'place', record: record('p1', at, { name: 'Office', latitude: 1, longitude: 2 }) },
        { type: 'reminder', record: record('r1', at, { taskId: 'today-timed', kind: 'time', absoluteAt: null, minutesBeforeDue: 15 }) },
        { type: 'reminder', record: record('r2', at, { taskId: 'today-timed', kind: 'time', absoluteAt: '2026-10-31T05:30:00.000Z', minutesBeforeDue: null }) },
        { type: 'reminder', record: record('r3', at, { taskId: 'today-timed', kind: 'location', placeId: 'p1', radiusMeters: 150, trigger: 'arrive' }) },
      ],
    },
  });
  expect(pushed.body.results.every((r: any) => r.status === 'applied')).toBe(true);
  return phone;
}

describe('who gets in', () => {
  it('without a token: 401 that says where to sign in', async () => {
    const t = await connectorApp();
    const response = await t.rpc(undefined, 'tools/list');
    expect(response.status).toBe(401);
    const header = response.headers.get('www-authenticate')!;
    expect(header).toContain(`resource_metadata="${publicUrl}/.well-known/oauth-protected-resource/mcp"`);
    expect(header).toContain('scope="tasks:read tasks:write lists:read lists:write semesters:read semesters:write"');
    expect(header).not.toContain('error=');
  });

  it('device tokens don\'t work here, and connector tokens don\'t work in the app\'s API', async () => {
    const t = await connectorApp();
    const device = await t.login();
    const { access_token, refresh_token } = await t.connect();
    for (const token of [device, refresh_token, 'nonsense']) {
      const response = await t.rpc(token, 'tools/list');
      expect(response.status).toBe(401);
      expect(response.headers.get('www-authenticate')).toContain('error="invalid_token"');
    }
    for (const path of ['/sync', '/devices', '/people', '/encryption']) {
      for (const token of [access_token, refresh_token]) {
        expect((await t.request('GET', path, { token })).status, path).toBe(401);
      }
    }
  });

  it('an access token lasts an hour', async () => {
    const t = await connectorApp();
    const { access_token } = await t.connect();
    t.clock.now += 60 * minute - 1;
    expect((await t.rpc(access_token, 'tools/list')).status).toBe(200);
    t.clock.now += 1;
    expect((await t.rpc(access_token, 'tools/list')).status).toBe(401);
  });

  it('a new password, pausing, removing and disconnecting each end access at once, for that person only', async () => {
    const t = await connectorApp();
    const id = await t.addAccount('Friend');
    const accounts = new AccountStore(t.db, () => t.clock.now);
    for (const end of [
      async () => accounts.setPassword(id, await hashPassword('another password')),
      () => accounts.setPaused(id, true),
      () => t.form('/oauth/disconnect', { username: 'friend', password }),
      () => accounts.remove(id),
    ]) {
      await accounts.setPassword(id, await hashPassword(password));
      await accounts.setPaused(id, false);
      const [friend, owner] = [await t.connect('friend'), await t.connect()];
      expect((await t.rpc(friend.access_token, 'tools/list')).status).toBe(200);
      await end();
      expect((await t.rpc(friend.access_token, 'tools/list')).status).toBe(401);
      expect((await t.rpc(owner.access_token, 'tools/list')).status).toBe(200);
      await accounts.restore(id);
      expect((await t.rpc(friend.access_token, 'tools/list')).status).toBe(401);
    }
  });

  it('leaving MCP_ACCOUNTS, or a new server address, ends access too', async () => {
    const mcp = { publicUrl, accounts: [1] };
    const t = await connectorApp(mcp);
    const { access_token } = await t.connect();
    expect((await t.rpc(access_token, 'tools/list')).status).toBe(200);
    await t.db.execute("UPDATE oauth_grants SET resource = 'https://old.example/mcp'");
    expect((await t.rpc(access_token, 'tools/list')).status).toBe(401);
    await t.db.execute(`UPDATE oauth_grants SET resource = '${publicUrl}/mcp'`);
    mcp.accounts.splice(0);
    expect((await t.rpc(access_token, 'tools/list')).status).toBe(401);
  });

  it('only POST, with no session to open or close', async () => {
    const t = await connectorApp();
    const { access_token } = await t.connect();
    for (const method of ['GET', 'DELETE']) {
      const response = await t.on.request('/mcp', {
        method,
        headers: { authorization: `Bearer ${access_token}` },
      });
      expect(response.status).toBe(405);
      expect(response.headers.get('allow')).toBe('POST');
    }
  });

  it('turns away web pages of other sites', async () => {
    const t = await connectorApp();
    const { access_token } = await t.connect();
    const from = async (origin: string) =>
      (await t.rpc(access_token, 'tools/list', {}, { origin })).status;
    expect(await from('https://evil.example')).toBe(403);
    expect(await from('https://claude.ai')).toBe(200);
  });

  it('300 calls in 10 minutes, counted per account', async () => {
    const t = await connectorApp({ callLimit: 3 });
    await t.addAccount('Friend');
    const { access_token } = await t.connect();
    for (let i = 0; i < 3; i++) expect((await t.rpc(access_token, 'tools/list')).status).toBe(200);
    const blocked = await t.rpc(access_token, 'tools/list');
    expect(blocked.status).toBe(429);
    expect(Number(blocked.headers.get('retry-after'))).toBeGreaterThan(0);
    expect((await t.rpc((await t.connect('friend')).access_token, 'tools/list')).status).toBe(200);
    t.clock.now += 10 * minute;
    expect((await t.rpc(access_token, 'tools/list')).status).toBe(200);
  });

  it('is not a device: it never shows up in the device list', async () => {
    const t = await connectorApp();
    const device = await t.login();
    const { access_token } = await t.connect();
    await t.call(access_token, 'get_overview');
    expect((await t.request('GET', '/devices', { token: device })).body.devices).toHaveLength(1);
  });
});

describe('the tools', () => {
  const list = async (t: App, token: string) =>
    ((await (await t.rpc(token, 'tools/list')).json()) as any).result.tools as any[];

  it('introduces itself', async () => {
    const t = await connectorApp();
    const { access_token } = await t.connect();
    const response = await t.rpc(access_token, 'initialize', {
      protocolVersion: '2025-11-25',
      capabilities: {},
      clientInfo: { name: 'test', version: '1' },
    });
    const { result } = (await response.json()) as any;
    expect(result.serverInfo.name).toBe('taskwise');
    expect(result.capabilities.tools).toBeTruthy();
  });

  it('answers in plain JSON, to clients of 2025 and of 2026', async () => {
    const t = await connectorApp();
    const { access_token } = await t.connect();
    const params = { name: 'get_overview', arguments: {} };
    const answers = [
      await t.rpc(access_token, 'tools/call', params),
      await t.rpc(
        access_token,
        'tools/call',
        {
          ...params,
          _meta: {
            [PROTOCOL_VERSION_META_KEY]: '2026-07-28',
            [CLIENT_INFO_META_KEY]: { name: 'test', version: '1' },
            [CLIENT_CAPABILITIES_META_KEY]: {},
          },
        },
        {
          'mcp-protocol-version': '2026-07-28',
          'mcp-method': 'tools/call',
          'mcp-name': 'get_overview',
        },
      ),
    ];
    for (const response of answers) {
      expect(response.status).toBe(200);
      expect(response.headers.get('content-type')).toMatch(/^application\/json/);
      const { result } = (await response.json()) as any;
      expect(JSON.parse(result.content[0].text).today).toBe('2026-10-31');
    }
  });

  it('opens no stream: one could stay open after Claude is disconnected', async () => {
    const t = await connectorApp();
    const { access_token } = await t.connect();
    const response = await t.rpc(
      access_token,
      'subscriptions/listen',
      {
        notifications: { toolsListChanged: true },
        _meta: {
          [PROTOCOL_VERSION_META_KEY]: '2026-07-28',
          [CLIENT_INFO_META_KEY]: { name: 'test', version: '1' },
          [CLIENT_CAPABILITIES_META_KEY]: {},
        },
      },
      { 'mcp-protocol-version': '2026-07-28', 'mcp-method': 'subscriptions/listen' },
    );
    expect(response.headers.get('content-type')).toMatch(/^application\/json/);
    expect(((await response.json()) as any).error.message).toBe('Subscription limit reached');
  });

  it('every tool has a title, a description and hints', async () => {
    const t = await connectorApp();
    const tools = await list(t, (await t.connect()).access_token);
    expect(tools.length).toBeGreaterThanOrEqual(4);
    for (const tool of tools) {
      expect(tool.title, tool.name).toBeTruthy();
      expect(tool.description, tool.name).toBeTruthy();
      expect(typeof tool.annotations.readOnlyHint, tool.name).toBe('boolean');
      expect(typeof tool.annotations.destructiveHint, tool.name).toBe('boolean');
      expect(tool.inputSchema.type, tool.name).toBe('object');
      // Whose tasks they are is never something to pass in.
      expect(JSON.stringify(Object.keys(tool.inputSchema.properties ?? {}))).not.toMatch(/account|user|device/i);
    }
  });

  it('"Read only" offers only the tools that change nothing', async () => {
    const t = await connectorApp();
    const tools = await list(t, (await t.connect('owner', 'read')).access_token);
    expect(tools.map((tool) => tool.name).sort()).toEqual([
      'get_overview',
      'get_task',
      'list_categories_and_tags',
      'list_tasks',
    ]);
    expect(tools.every((tool) => tool.annotations.readOnlyHint)).toBe(true);
  });

  it('says which tools can change or remove something', async () => {
    const t = await connectorApp();
    const tools = await list(t, (await t.connect()).access_token);
    const named = (hint: string, value: boolean) =>
      tools.filter((tool) => tool.annotations[hint] === value).map((tool) => tool.name).sort();
    expect(named('readOnlyHint', false)).toEqual([
      'add_subtasks',
      'complete_task',
      'create_category',
      'create_task',
      'delete_subtask',
      'delete_task',
      'reopen_task',
      'restore_task',
      'update_subtask',
      'update_task',
    ]);
    expect(named('destructiveHint', true)).toEqual([
      'complete_task',
      'delete_subtask',
      'delete_task',
      'update_subtask',
      'update_task',
    ]);
  });

  it('an encrypted account is told so by every tool, without asking for the key', async () => {
    const t = await connectorApp();
    const { access_token } = await t.connect();
    await t.db.execute("UPDATE accounts SET enc_key_id = 'k', enc_wrapped = '{}' WHERE id = 1");
    for (const tool of await list(t, access_token)) {
      const { error } = await t.call(access_token, tool.name, sampleArguments[tool.name] ?? {});
      expect(error, tool.name).toContain('encrypted');
    }
  });

  it('never logs what a task says', async () => {
    const t = await connectorApp();
    const { access_token } = await t.connect();
    await t.db.execute(`INSERT INTO records (account_id, type, id, seq, updated_at, deleted, data)
      VALUES (1, 'task', 'broken', 1, 1, 0, 'secret title, not JSON')`);
    const lines: string[] = [];
    vi.spyOn(console, 'log').mockImplementation((line: string) => void lines.push(line));
    vi.spyOn(console, 'error').mockImplementation((line: string) => void lines.push(line));
    expect((await t.call(access_token, 'list_tasks')).error).toBeTruthy();
    expect(lines.join('\n')).toContain('connector_tool_failed');
    expect(lines.join('\n')).not.toContain('secret');
    expect(lines.join('\n')).not.toContain(access_token);
  });
});

/** Valid input for the tools that need any. */
const sampleArguments: Record<string, object> = {
  get_task: { task_id: 't1' },
  create_task: { title: 'x' },
  update_task: { task_id: 't1', title: 'x' },
  complete_task: { task_id: 't1' },
  reopen_task: { task_id: 't1' },
  delete_task: { task_id: 't1' },
  restore_task: { task_id: 't1' },
  add_subtasks: { task_id: 't1', titles: ['x'] },
  update_subtask: { subtask_id: 's1', done: true },
  delete_subtask: { subtask_id: 's1' },
  create_category: { name: 'x' },
};

describe('reading', () => {
  it('get_overview: today in the person\'s time zone, counts, categories and tags', async () => {
    const t = await connectorApp();
    await withTasks(t);
    t.clock.now = Date.parse('2026-10-31T21:30:00.000Z'); // already Sunday in Baghdad
    const { access_token } = await t.connect();
    expect(await t.call(access_token, 'get_overview')).toEqual({
      today: '2026-11-01',
      weekday: 'sunday',
      time_zone: 'Asia/Baghdad',
      time_zone_from: 'the device used last',
      week_ends: '2026-11-07',
      open_tasks: { total: 6, overdue: 3, today: 1, this_week: 1, no_date: 1 },
      categories: [{ id: 'home', name: 'Home' }],
      tags: [
        { id: 'tag-2', name: 'calls' },
        { id: 'tag-1', name: 'errands' },
      ],
    });
  });

  it('takes the zone of the device seen last, and UTC if there is none', async () => {
    const t = await connectorApp();
    const { access_token } = await t.connect();
    const zone = async () => (await t.call(access_token, 'get_overview')).time_zone;
    expect(await zone()).toBe('UTC');
    await t.login('a', 'linux', { timeZone: 'Asia/Tokyo' });
    t.clock.now += 1;
    await t.login('b', 'linux', { timeZone: 'Europe/London' });
    t.clock.now += 1;
    await t.login('c', 'linux');
    t.clock.now += 1;
    await t.login('d', 'linux', { timeZone: 'Not/AZone' });
    expect(await zone()).toBe('Europe/London');
    await t.db.execute("UPDATE devices SET revoked_at = 1 WHERE id = 'b'");
    expect(await zone()).toBe('Asia/Tokyo');
  });

  const ids = async (t: App, args: object) => {
    const { access_token } = await t.connect();
    const answer = await t.call(access_token, 'list_tasks', args);
    return answer.error ?? answer.tasks.map((task: any) => task.id);
  };

  it('list_tasks: open tasks in the app\'s order', async () => {
    const t = await connectorApp();
    await withTasks(t);
    expect(await ids(t, {})).toEqual(['late', 'today-all-day', 'today-timed', 'tomorrow', 'later', 'someday']);
    expect(await ids(t, { sort: 'priority' })).toEqual(['tomorrow', 'someday', 'late', 'today-all-day', 'today-timed', 'later']);
    expect((await ids(t, { sort: 'title' }))[0]).toBe('late');
  });

  it('list_tasks: the filters', async () => {
    const t = await connectorApp();
    await withTasks(t);
    expect(await ids(t, { status: 'done' })).toEqual(['finished']);
    expect(await ids(t, { status: 'skipped' })).toEqual(['passed-over']);
    expect(await ids(t, { status: 'all' })).toHaveLength(8);
    expect(await ids(t, { due: 'overdue' })).toEqual(['late']);
    expect(await ids(t, { due: 'today' })).toEqual(['today-all-day', 'today-timed']);
    expect(await ids(t, { due: 'tomorrow' })).toEqual(['tomorrow']);
    // The week starts on Sunday unless the settings say otherwise.
    expect(await ids(t, { due: 'this_week' })).toEqual(['today-all-day', 'today-timed']);
    expect(await ids(t, { due: 'no_date' })).toEqual(['someday']);
    expect(await ids(t, { due_from: '2026-10-31', due_to: '2026-11-01' })).toEqual(['today-all-day', 'today-timed', 'tomorrow']);
    expect(await ids(t, { category_id: 'home' })).toEqual(['today-timed']);
    expect(await ids(t, { tag_ids: ['tag-1', 'tag-2'] })).toEqual(['today-timed', 'someday']);
    expect(await ids(t, { priority: ['high', 'low'] })).toEqual(['late', 'tomorrow']);
    expect(await ids(t, { text: ' dentist ' })).toEqual(['today-all-day']);
    expect(await ids(t, { due_from: '2026-02-30' })).toContain('2026-02-30');
  });

  it('the week starts when the settings say', async () => {
    const t = await connectorApp();
    const phone = await withTasks(t);
    const at = new Date(t.clock.now).toISOString();
    await t.request('POST', '/sync', {
      token: phone,
      body: { changes: [{ type: 'setting', record: record('week_start', at, { value: 'monday' }) }] },
    });
    expect(await ids(t, { due: 'this_week' })).toEqual(['today-all-day', 'today-timed', 'tomorrow']);
    // The answer says which day that is, only where the week was asked for.
    const { access_token } = await t.connect();
    const weekEnds = async (due: string) => (await t.call(access_token, 'list_tasks', { due })).week_ends;
    expect(await weekEnds('this_week')).toBe('2026-11-01');
    expect(await weekEnds('today')).toBeUndefined();
  });

  it('list_tasks: a short line per task', async () => {
    const t = await connectorApp();
    await withTasks(t);
    const { access_token } = await t.connect();
    const answer = await t.call(access_token, 'list_tasks', { category_id: 'home' });
    expect(answer).toEqual({
      today: '2026-10-31',
      time_zone: 'Asia/Baghdad',
      total: 1,
      tasks: [
        {
          id: 'today-timed',
          title: 'today-timed',
          status: 'open',
          due_date: '2026-10-31',
          due_time: '09:30',
          category: { id: 'home', name: 'Home' },
          tags: ['errands'],
          subtasks: { done: 1, total: 2 },
        },
      ],
    });
  });

  it('list_tasks: pages, also when the last one seen is gone', async () => {
    const t = await connectorApp();
    await withTasks(t);
    const { access_token } = await t.connect();
    const page = (cursor?: string) =>
      t.call(access_token, 'list_tasks', { limit: 2, ...(cursor ? { cursor } : {}) });
    const first = await page();
    expect([first.total, first.tasks.map((x: any) => x.id)]).toEqual([6, ['late', 'today-all-day']]);
    const second = await page(first.next_cursor);
    expect(second.tasks.map((x: any) => x.id)).toEqual(['today-timed', 'tomorrow']);
    const third = await page(second.next_cursor);
    expect(third.tasks.map((x: any) => x.id)).toEqual(['later', 'someday']);
    expect(third.next_cursor).toBeUndefined();
    await t.db.execute("UPDATE records SET deleted = 1 WHERE id = 'today-all-day'");
    expect((await page(first.next_cursor)).tasks).toHaveLength(2);
    expect((await page('rubbish')).error).toContain('cursor');
  });

  it.each(['due', 'priority', 'title', 'created'])('list_tasks by %s: changing the tasks of a page skips none of the rest', async (sort) => {
    const t = await connectorApp();
    const phone = await t.login();
    const changes = Array.from({ length: 9 }, (_, i) => {
      const at = new Date(t.clock.now - i * 1000).toISOString();
      return {
        type: 'task',
        record: record(`t${i}`, at, { title: `Task ${i % 4}`, dueDate: `2026-10-0${1 + (i % 3)}`, priority: i % 2 ? 'high' : 'none', createdAt: at }),
      };
    });
    await t.request('POST', '/sync', { token: phone, body: { changes } });
    const { access_token } = await t.connect();
    const seen: string[] = [];
    let cursor: string | undefined;
    do {
      const page = await t.call(access_token, 'list_tasks', { due: 'overdue', sort, limit: 2, ...(cursor ? { cursor } : {}) });
      for (const { id } of page.tasks) {
        seen.push(id);
        await t.call(access_token, 'update_task', { task_id: id, due_date: '2026-11-01' });
      }
      cursor = page.next_cursor;
    } while (cursor);
    expect(seen.sort()).toEqual(changes.map((c) => c.record.id));
  });

  it('list_tasks: a cursor only works with the sorting it came from', async () => {
    const t = await connectorApp();
    await withTasks(t);
    const { access_token } = await t.connect();
    const { next_cursor: cursor } = await t.call(access_token, 'list_tasks', { limit: 2 });
    expect((await t.call(access_token, 'list_tasks', { limit: 2, sort: 'title', cursor })).error).toContain('cursor');
  });

  it('takes one message per request, so that each call is counted', async () => {
    const t = await connectorApp();
    const { access_token } = await t.connect();
    const one = { jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name: 'get_overview', arguments: {} } };
    for (const version of ['2025-03-26', '2025-11-25', '2026-07-28']) {
      const response = await t.on.request('/mcp', {
        method: 'POST',
        headers: {
          'content-type': 'application/json',
          accept: 'application/json, text/event-stream',
          authorization: `Bearer ${access_token}`,
          'mcp-protocol-version': version,
        },
        body: JSON.stringify([one, { ...one, id: 2 }]),
      });
      expect(response.status, version).toBe(400);
      expect(await response.text(), version).not.toContain('open_tasks');
    }
  });

  it('list_tasks: long notes are cut short', async () => {
    const t = await connectorApp();
    const phone = await t.login();
    const at = new Date(t.clock.now).toISOString();
    await t.request('POST', '/sync', {
      token: phone,
      body: { changes: [{ type: 'task', record: record('t1', at, { title: 'x', notes: 'n'.repeat(5000), createdAt: at }) }] },
    });
    const { access_token } = await t.connect();
    const [task] = (await t.call(access_token, 'list_tasks')).tasks;
    expect(task.notes.length).toBeLessThan(250);
    expect((await t.call(access_token, 'get_task', { task_id: 't1' })).notes).toHaveLength(5000);
  });

  it('get_task: everything about one task', async () => {
    const t = await connectorApp();
    await withTasks(t);
    const { access_token } = await t.connect();
    expect(await t.call(access_token, 'get_task', { task_id: 'today-timed' })).toMatchObject({
      id: 'today-timed',
      status: 'open',
      due_date: '2026-10-31',
      due_time: '09:30',
      priority: 'none',
      category: { id: 'home', name: 'Home' },
      tags: [{ id: 'tag-1', name: 'errands' }],
      subtasks: [
        { id: 's1', title: 'First', done: true },
        { id: 's2', title: 'Second', done: false },
      ],
      reminders: [
        { type: 'time', minutes_before: 15 },
        { type: 'time', at: '2026-10-31 08:30' },
        { type: 'location', when: 'arrive' },
      ],
    });
    // Which place isn't said: the page where Claude is allowed in doesn't name places.
    expect(JSON.stringify(await t.call(access_token, 'get_task', { task_id: 'today-timed' }))).not.toContain('Office');
    expect((await t.call(access_token, 'get_task', { task_id: 'finished' })).status).toBe('done');
    expect((await t.call(access_token, 'get_task', { task_id: 'passed-over' })).status).toBe('skipped');
    expect((await t.call(access_token, 'get_task', { task_id: 'gone' })).deleted).toBe(true);
    expect((await t.call(access_token, 'get_task', { task_id: 'nope' })).error).toBe('No such task.');
  });

  it('unknown input is refused, not ignored', async () => {
    const t = await connectorApp();
    const { access_token } = await t.connect();
    expect((await t.call(access_token, 'list_tasks', { account_id: 2 })).error).toContain('account_id');
    expect((await t.call(access_token, 'list_tasks', { limit: 201 })).error).toBeTruthy();
  });
});
