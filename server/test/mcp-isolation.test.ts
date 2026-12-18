import { describe, expect, it } from 'vitest';

import { record } from './helpers.js';
import { connectorApp } from './mcp-helpers.js';

const tables = [
  'devices',
  'records',
  'push_subscriptions',
  'push_items',
  'place_links',
  'place_items',
  'backups',
  'photos',
  'oauth_grants',
  'oauth_codes',
  'oauth_tokens',
];

/**
 * Two people as alike as they can be, like in isolation.test.ts: the same
 * device id, and the same ids for everything but `owner-…`, which only the
 * owner has. The friend is the one using Claude.
 */
async function twoPeople() {
  const t = await connectorApp();
  const friendId = await t.addAccount('Friend');
  const at = new Date(t.clock.now).toISOString();
  const seed = (token: string, who: string, ids: string[]) =>
    t.request('POST', '/sync', {
      token,
      body: {
        changes: ids.flatMap((id) => [
          {
            type: 'task',
            record: record(id, at, {
              title: `${who} task`,
              notes: `${who} notes`,
              dueDate: '2026-10-31',
              dueTimeMinutes: 600,
              priority: 'none',
              categoryId: 'c1',
              done: false,
              skipped: false,
              completedAt: null,
              recurrenceRule: 'DTSTART=20261031;FREQ=DAILY',
              notifyAllDevices: true,
              createdAt: at,
            }),
          },
          { type: 'subtask', record: record(`${id}-s`, at, { taskId: id, title: `${who} step`, done: false, sortOrder: 0 }) },
          { type: 'reminder', record: record(`${id}-r`, at, { taskId: id, kind: 'time', minutesBeforeDue: 5, absoluteAt: null }) },
          { type: 'taskTag', record: record(`${id}-l`, at, { taskId: id, tagId: 'g1' }) },
        ]).concat([
          { type: 'category', record: record('c1', at, { name: `${who} category`, colorValue: 1 }) },
          { type: 'tag', record: record('g1', at, { name: `${who} tag` }) },
        ] as any),
      },
    });
  const ownerDevice = await t.login('web', 'web', { timeZone: 'Asia/Tokyo' });
  await seed(ownerDevice, 'owner', ['t1', 'owner-task']);
  await t.request('POST', '/sync', {
    token: ownerDevice,
    body: {
      changes: [
        { type: 'category', record: record('owner-category', at, { name: 'owner secret category', colorValue: 1 }) },
        { type: 'setting', record: record('default_reminder', at, { value: 'min15' }) },
        { type: 'setting', record: record('week_start', at, { value: 'monday' }) },
      ],
    },
  });
  await seed(await t.login('web', 'web', {}, 'friend'), 'friend', ['t1']);
  await t.connect();
  const friend = (await t.connect('friend')).access_token;
  const everything = async (accountId: number) =>
    Object.fromEntries(
      await Promise.all(tables.map(async (table) => [table, await t.rows(table, accountId)])),
    );
  return { ...t, friend, friendId, everything };
}

/** For every tool: calls that name something only the owner has, and whether they must fail. */
const attempts: Record<string, { args: object; refused: boolean }[]> = {
  get_overview: [{ args: {}, refused: false }],
  list_categories_and_tags: [{ args: {}, refused: false }],
  list_tasks: [
    { args: { status: 'all' }, refused: false },
    { args: { status: 'all', text: 'owner' }, refused: false },
    { args: { category_id: 'owner-category' }, refused: false },
  ],
  get_task: [{ args: { task_id: 'owner-task' }, refused: true }],
};

describe('a connector only ever touches the account that signed in', () => {
  it('every tool, given the owner\'s ids by a friend, changes and shows nothing of the owner\'s', async () => {
    const t = await twoPeople();
    const before = await t.everything(1);
    const { result } = (await (await t.rpc(t.friend, 'tools/list')).json()) as any;
    // A new tool needs a case here.
    expect(result.tools.map((tool: any) => tool.name).sort()).toEqual(Object.keys(attempts).sort());
    for (const [tool, calls] of Object.entries(attempts)) {
      for (const { args, refused } of calls) {
        const answer = await t.call(t.friend, tool, args);
        const label = `${tool} ${JSON.stringify(args)}`;
        expect(answer.error !== undefined, `${label}: ${answer.error}`).toBe(refused);
        expect(JSON.stringify(answer), label).not.toMatch(/owner (task|notes|step|tag|category|secret)/);
        expect(await t.everything(1), label).toEqual(before);
      }
    }
  });

  it('reads only its own, where both have the same ids', async () => {
    const t = await twoPeople();
    const overview = await t.call(t.friend, 'get_overview');
    expect(overview).toMatchObject({
      time_zone: 'UTC',
      open_tasks: { total: 1 },
      categories: [{ id: 'c1', name: 'friend category' }],
      tags: [{ id: 'g1', name: 'friend tag' }],
    });
    expect((await t.call(t.friend, 'list_tasks')).tasks.map((x: any) => x.title)).toEqual(['friend task']);
    expect(await t.call(t.friend, 'get_task', { task_id: 't1' })).toMatchObject({
      title: 'friend task',
      tags: [{ name: 'friend tag' }],
      subtasks: [{ title: 'friend step' }],
    });
  });

  it('someone else\'s id and an id that doesn\'t exist get the same answer', async () => {
    const t = await twoPeople();
    const answer = (task_id: string) => t.call(t.friend, 'get_task', { task_id });
    expect(await answer('owner-task')).toEqual(await answer('no-such-id'));
  });
});
