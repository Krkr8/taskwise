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
  /** A series, a Watch later list and a semester; with [more], also some under ids that only the owner has. */
  const lists = (who: string, more: boolean) =>
    ['', ...(more ? ['owner-'] : [])].flatMap((prefix) => [
      { type: 'list', record: record(`${prefix}shows`, at, { name: `${who} shelf`, type: 'series' }) },
      { type: 'list', record: record(`${prefix}later`, at, { name: `${who} later`, type: 'watchLater' }) },
      {
        type: 'listItem',
        record: record(`${prefix}show`, at, { listId: `${prefix}shows`, title: `${who} show`, notes: `${who} notes`, createdAt: at }),
      },
      { type: 'semester', record: record(`${prefix}semester`, at, { name: `${who} semester`, start: '2026-10-01', end: '2027-01-31' }) },
      {
        type: 'subject',
        record: record(`${prefix}subject`, at, {
          semesterId: `${prefix}semester`,
          name: `${who} subject`,
          notes: `${who} notes`,
          classTimes: [{ id: 'slot', weekday: 1, start: 600, end: 690, room: `${who} room` }],
        }),
      },
      { type: 'classMark', record: record(`${prefix}mark`, at, { subjectId: `${prefix}subject`, date: '2026-11-02', slotId: 'slot', state: 'absent' }) },
      { type: 'gradeItem', record: record(`${prefix}grade`, at, { subjectId: `${prefix}subject`, name: `${who} grade`, fullMark: 10, date: '2026-11-03' }) },
      { type: 'listItem', record: record(`${prefix}entry`, at, { listId: `${prefix}later`, title: `${who} entry`, createdAt: at }) },
      {
        type: 'listPart',
        record: record(`${prefix}part`, at, { itemId: `${prefix}show`, kind: 'season', season: 1, episodeCount: 5, notes: `${who} notes` }),
      },
    ]);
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
          ...lists(who, ids.length > 1),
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
  const friend = (await t.connect('friend', 'write', true)).access_token;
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
  create_task: [
    { args: { title: 'mine', category_id: 'owner-category' }, refused: true },
    { args: { title: 'mine', category_id: 'c1', tags: ['owner tag', 'friend tag'] }, refused: false },
  ],
  update_task: [
    { args: { task_id: 'owner-task', title: 'taken' }, refused: true },
    { args: { task_id: 't1', category_id: 'owner-category' }, refused: true },
    {
      args: { task_id: 't1', title: 'mine', repeat: { frequency: 'weekly' }, due_date: '2026-11-05', tags: [], reminders_minutes_before: [1] },
      refused: false,
    },
  ],
  add_subtasks: [
    { args: { task_id: 'owner-task', titles: ['x'] }, refused: true },
    { args: { task_id: 't1', titles: ['x'] }, refused: false },
  ],
  update_subtask: [
    { args: { subtask_id: 'owner-task-s', done: true }, refused: true },
    { args: { subtask_id: 't1-s', done: true }, refused: false },
  ],
  delete_subtask: [
    { args: { subtask_id: 'owner-task-s' }, refused: true },
    { args: { subtask_id: 't1-s' }, refused: false },
  ],
  complete_task: [
    { args: { task_id: 'owner-task' }, refused: true },
    { args: { task_id: 't1' }, refused: false },
  ],
  reopen_task: [
    { args: { task_id: 'owner-task' }, refused: true },
    { args: { task_id: 't1' }, refused: false },
  ],
  delete_task: [
    { args: { task_id: 'owner-task' }, refused: true },
    { args: { task_id: 't1' }, refused: false },
  ],
  restore_task: [
    { args: { task_id: 'owner-task' }, refused: true },
    { args: { task_id: 't1' }, refused: false },
  ],
  create_category: [{ args: { name: 'owner secret category' }, refused: false }],
  get_lists: [{ args: {}, refused: false }],
  list_items: [
    { args: {}, refused: false },
    { args: { text: 'owner' }, refused: false },
    { args: { list_id: 'owner-later' }, refused: false },
  ],
  get_list_item: [
    { args: { item_id: 'owner-show' }, refused: true },
    { args: { item_id: 'show' }, refused: false },
  ],
  create_list_item: [
    { args: { type: 'watch_later', title: 'mine', list_id: 'owner-later' }, refused: true },
    { args: { type: 'series', title: 'mine', seasons: [3] }, refused: false },
    { args: { type: 'watch_later', title: 'mine' }, refused: false },
  ],
  update_list_item: [
    { args: { item_id: 'owner-show', title: 'taken' }, refused: true },
    { args: { item_id: 'show', title: 'mine' }, refused: false },
    { args: { item_id: 'entry', start_watching_as: 'film' }, refused: false },
  ],
  update_episodes: [
    { args: { item_id: 'owner-show', watched_up_to: { season: 1, episode: 1 } }, refused: true },
    { args: { item_id: 'show', season_count: 2, watched_up_to: { season: 1, episode: 1 } }, refused: false },
  ],
  create_watch_later_list: [{ args: { name: 'owner secret later' }, refused: false }],
  delete_list_entry: [
    { args: { kind: 'item', id: 'owner-show' }, refused: true },
    { args: { kind: 'watch_later_list', id: 'owner-later' }, refused: true },
    { args: { kind: 'item', id: 'show' }, refused: false },
    { args: { kind: 'watch_later_list', id: 'later' }, refused: false },
  ],
  list_semesters: [{ args: {}, refused: false }],
  get_subject: [
    { args: { subject_id: 'owner-subject' }, refused: true },
    { args: { subject_id: 'subject' }, refused: false },
  ],
  list_classes: [
    { args: {}, refused: false },
    { args: { subject_id: 'owner-subject' }, refused: true },
    { args: { semester_id: 'owner-semester' }, refused: true },
  ],
  create_semester: [{ args: { name: 'mine', start: '2026-10-01', end: '2027-01-31' }, refused: false }],
  update_semester: [
    { args: { semester_id: 'owner-semester', name: 'taken' }, refused: true },
    { args: { semester_id: 'semester', name: 'mine' }, refused: false },
  ],
  create_subject: [
    { args: { semester_id: 'owner-semester', name: 'mine' }, refused: true },
    { args: { semester_id: 'semester', name: 'mine' }, refused: false },
  ],
  update_subject: [
    { args: { subject_id: 'owner-subject', name: 'taken' }, refused: true },
    { args: { subject_id: 'subject', name: 'mine' }, refused: false },
  ],
  mark_class: [
    { args: { subject_id: 'owner-subject', date: '2026-11-02', mark: 'attended' }, refused: true },
    { args: { subject_id: 'subject', date: '2026-11-02', mark: 'attended' }, refused: false },
  ],
  create_grade_item: [
    { args: { subject_id: 'owner-subject', name: 'mine', full_mark: 5 }, refused: true },
    { args: { subject_id: 'subject', name: 'mine', full_mark: 5 }, refused: false },
  ],
  update_grade_item: [
    { args: { grade_item_id: 'owner-grade', score: 1 }, refused: true },
    { args: { grade_item_id: 'grade', score: 1 }, refused: false },
  ],
  delete_semester_entry: [
    { args: { kind: 'semester', id: 'owner-semester' }, refused: true },
    { args: { kind: 'subject', id: 'owner-subject' }, refused: true },
    { args: { kind: 'grade_item', id: 'owner-grade' }, refused: true },
    { args: { kind: 'semester', id: 'semester' }, refused: false },
  ],
  restore_semester_entry: [
    { args: { kind: 'semester', id: 'owner-semester' }, refused: true },
    { args: { kind: 'subject', id: 'owner-subject' }, refused: true },
    { args: { kind: 'grade_item', id: 'owner-grade' }, refused: true },
    { args: { kind: 'semester', id: 'semester' }, refused: false },
  ],
  restore_list_entry: [
    { args: { kind: 'item', id: 'owner-show' }, refused: true },
    { args: { kind: 'watch_later_list', id: 'owner-later' }, refused: true },
    { args: { kind: 'item', id: 'show' }, refused: false },
    { args: { kind: 'watch_later_list', id: 'later' }, refused: false },
  ],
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
        // What the call itself says may come back; nothing else of the owner's.
        const shown = JSON.stringify(answer).replaceAll(/"name":"owner (tag|secret category|secret later)"/g, (name) =>
          JSON.stringify(args).includes(name.slice(8)) ? '' : name,
        );
        expect(shown, label).not.toMatch(/owner (task|notes|step|tag|category|secret|show|shelf|later|entry|semester|subject|room|grade)/);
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
    for (const [tool, calls] of Object.entries(attempts)) {
      for (const { args } of calls.filter((call) => call.refused)) {
        const unknown = JSON.parse(JSON.stringify(args).replaceAll(/owner-[a-z-]+/g, 'no-such-id'));
        expect(await t.call(t.friend, tool, args), tool).toEqual(await t.call(t.friend, tool, unknown));
      }
    }
  });
});
