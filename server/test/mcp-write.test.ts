import { readFileSync } from 'node:fs';

import { describe, expect, it, vi } from 'vitest';

import { record } from './helpers.js';
import { connectorApp } from './mcp-helpers.js';

const samples = JSON.parse(
  readFileSync(new URL('../../shared/test/fixtures/sync/records.json', import.meta.url), 'utf8'),
).records as Record<string, Record<string, unknown>>;

/** One person with a phone in Baghdad (15:00 on Saturday 2026-10-31) and Claude. */
async function claudeAndPhone() {
  const t = await connectorApp();
  const phone = await t.login('phone', 'android', { timeZone: 'Asia/Baghdad' });
  const { access_token } = await t.connect();
  const claude = (name: string, args: object = {}) => t.call(access_token, name, args);
  const push = (changes: { type: string; record: object }[]) =>
    t.request('POST', '/sync', { token: phone, body: { changes } });
  /** What the phone gets, by type; the newest state of every record. */
  const pull = async (type: string): Promise<any[]> =>
    (await t.request('GET', '/sync?since=0&limit=1000', { token: phone })).body.changes
      .filter((c: any) => c.type === type)
      .map((c: any) => c.record);
  const live = async (type: string) => (await pull(type)).filter((r) => !r.deleted);
  const stored = async (type: string, id: string) => (await pull(type)).find((r) => r.id === id);
  const at = (ms = t.clock.now) => new Date(ms).toISOString();
  const pushTask = (id: string, extra: object = {}, updatedAt = at()) =>
    push([
      {
        type: 'task',
        record: record(id, updatedAt, {
          title: id,
          notes: 'old notes',
          dueDate: '2026-11-02',
          dueTimeMinutes: 540,
          priority: 'low',
          categoryId: null,
          done: false,
          skipped: false,
          completedAt: null,
          recurrenceRule: null,
          notifyAllDevices: true,
          createdAt: updatedAt,
          ...extra,
        }),
      },
    ]);
  return { ...t, phone, claude, push, pull, live, stored, at, pushTask };
}

const uuidV7 = /^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/;

describe('create_task', () => {
  it('writes the records the app itself would write', async () => {
    const t = await claudeAndPhone();
    const category = await t.claude('create_category', { name: ' Work ', color: 'teal' });
    const made = await t.claude('create_task', {
      title: '  Buy milk ',
      notes: 'Two bottles',
      due_date: '2026-11-02',
      due_time: '09:30',
      priority: 'high',
      category_id: category.id,
      tags: ['errands', 'Errands', 'home'],
      subtasks: ['Check the fridge', 'Go'],
      reminders_minutes_before: [60, 0],
    });
    expect(made).toMatchObject({
      title: 'Buy milk',
      due_date: '2026-11-02',
      due_time: '09:30',
      category: { name: 'Work' },
      tags: [{ name: 'errands' }, { name: 'home' }],
      subtasks: [{ title: 'Check the fridge' }, { title: 'Go' }],
    });
    const task = await t.stored('task', made.id);
    expect(task).toMatchObject({
      title: 'Buy milk',
      notes: 'Two bottles',
      dueDate: '2026-11-02',
      dueTimeMinutes: 570,
      priority: 'high',
      categoryId: category.id,
      done: false,
      skipped: false,
      completedAt: null,
      recurrenceRule: null,
      notifyAllDevices: true,
      createdAt: t.at(),
      updatedAt: t.at(),
      deleted: false,
    });
    expect(task.updatedByDevice).toMatch(/^mcp:/);
    expect(await t.live('category')).toMatchObject([{ name: 'Work', colorValue: 0xff00897b }]);
    expect((await t.live('subtask')).map((s) => [s.title, s.sortOrder, s.taskId])).toEqual([
      ['Check the fridge', 0, made.id],
      ['Go', 1, made.id],
    ]);
    expect((await t.live('reminder')).map((r) => [r.kind, r.minutesBeforeDue])).toEqual([
      ['time', 60],
      ['time', 0],
    ]);
    expect(await t.live('taskTag')).toHaveLength(2);
    // Field for field what the shared Dart models read and write.
    for (const type of ['task', 'subtask', 'reminder', 'tag', 'taskTag', 'category']) {
      for (const r of await t.live(type)) {
        expect(Object.keys(r).sort(), type).toEqual(Object.keys(samples[type]!).sort());
        expect(r.id, type).toMatch(uuidV7);
      }
    }
  });

  it('needs little: a title', async () => {
    const t = await claudeAndPhone();
    const made = await t.claude('create_task', { title: 'Call Sam' });
    expect(await t.stored('task', made.id)).toMatchObject({
      notes: '',
      dueDate: null,
      dueTimeMinutes: null,
      priority: 'none',
      categoryId: null,
    });
    expect(await t.live('reminder')).toEqual([]);
  });

  it('uses a tag that exists, whatever its capitals', async () => {
    const t = await claudeAndPhone();
    await t.push([
      { type: 'tag', record: record('g1', t.at(), { name: 'Errands' }) },
      { type: 'tag', record: { ...record('g2', t.at(), { name: 'old' }), deleted: true } },
    ]);
    await t.claude('create_task', { title: 'x', tags: ['ERRANDS', 'old'] });
    expect((await t.live('tag')).map((tag) => tag.name)).toEqual(['Errands', 'old']);
    expect((await t.live('taskTag')).map((l) => l.tagId)).toContain('g1');
  });

  it('a task with a time gets the default reminder of the settings, unless told otherwise', async () => {
    const t = await claudeAndPhone();
    const minutes = async (args: object) => {
      const { id } = await t.claude('create_task', { title: 'x', due_date: '2026-11-02', ...args });
      return (await t.live('reminder')).filter((r) => r.taskId === id).map((r) => r.minutesBeforeDue);
    };
    expect(await minutes({ due_time: '10:00' })).toEqual([]);
    await t.push([{ type: 'setting', record: record('default_reminder', t.at(), { value: 'min15' }) }]);
    expect(await minutes({ due_time: '10:00' })).toEqual([15]);
    expect(await minutes({})).toEqual([]);
    expect(await minutes({ due_time: '10:00', reminders_minutes_before: [] })).toEqual([]);
    expect(await minutes({ due_time: '10:00', reminders_minutes_before: [5, 5] })).toEqual([5]);
  });

  it('refuses what makes no sense, and then writes nothing', async () => {
    const t = await claudeAndPhone();
    for (const [args, reason] of [
      [{ title: '   ' }, 'title'],
      [{ title: 'x', due_date: '2026-02-30' }, '2026-02-30'],
      [{ title: 'x', due_time: '10:00' }, 'due_date'],
      [{ title: 'x', due_date: '2026-11-02', due_time: '24:00' }, 'due_time'],
      [{ title: 'x', reminders_minutes_before: [5] }, 'due_date'],
      [{ title: 'x', category_id: 'nope' }, 'category'],
      [{ title: 'x', tags: [' '] }, 'tag'],
      [{ title: 'x', subtasks: [' '] }, 'title'],
      [{ title: 'x', priority: 'urgent' }, ''],
    ] as const) {
      const { error } = await t.claude('create_task', args);
      expect(error, JSON.stringify(args)).toContain(reason);
    }
    expect(await t.rows('records', 1)).toEqual([]);
  });

  it('says when reminders may be late', async () => {
    const t = await claudeAndPhone();
    const args = { title: 'x', due_date: '2026-11-02', due_time: '10:00' };
    expect((await t.claude('create_task', args)).note).toBeUndefined();
    const made = await t.claude('create_task', { ...args, reminders_minutes_before: [5] });
    expect(made.note).toContain('synced');
  });
});

describe('update_task', () => {
  it('changes only what it is given, and keeps fields it doesn\'t know', async () => {
    const t = await claudeAndPhone();
    await t.pushTask('t1', { somethingNew: { a: 1 } });
    const before = await t.stored('task', 't1');
    t.clock.now += 5000;
    await t.claude('update_task', { task_id: 't1', title: 'New title' });
    const after = await t.stored('task', 't1');
    expect(after).toEqual({
      ...before,
      title: 'New title',
      updatedAt: t.at(),
      updatedByDevice: after.updatedByDevice,
    });
  });

  it('wins over a device whose clock runs ahead', async () => {
    const t = await claudeAndPhone();
    await t.pushTask('t1', {}, t.at(t.clock.now + 60_000));
    const updated = await t.claude('update_task', { task_id: 't1', priority: 'high' });
    expect(updated.priority).toBe('high');
    expect((await t.stored('task', 't1')).updatedAt).toBe(t.at(t.clock.now + 60_001));
  });

  it('null clears a field; without a date there is no time either', async () => {
    const t = await claudeAndPhone();
    await t.push([{ type: 'category', record: record('c1', t.at(), { name: 'Home', colorValue: 1 }) }]);
    await t.pushTask('t1', { categoryId: 'c1' });
    await t.claude('update_task', { task_id: 't1', notes: null, due_time: null, category_id: null, priority: 'none' });
    expect(await t.stored('task', 't1')).toMatchObject({
      notes: '',
      dueDate: '2026-11-02',
      dueTimeMinutes: null,
      categoryId: null,
      priority: 'none',
    });
    await t.claude('update_task', { task_id: 't1', due_time: '08:00' });
    await t.claude('update_task', { task_id: 't1', due_date: null });
    expect(await t.stored('task', 't1')).toMatchObject({ dueDate: null, dueTimeMinutes: null });
    expect((await t.claude('update_task', { task_id: 't1', due_time: '08:00' })).error).toContain('due_date');
  });

  it('tags: exactly the given ones; a link that comes back is the old one', async () => {
    const t = await claudeAndPhone();
    const { id } = await t.claude('create_task', { title: 'x', tags: ['a', 'b'] });
    const first = await t.live('taskTag');
    const tagsNow = async (tags: string[] | null) =>
      (await t.claude('update_task', { task_id: id, tags })).tags.map((tag: any) => tag.name);
    expect(await tagsNow(['b', 'c'])).toEqual(['b', 'c']);
    expect(await tagsNow(null)).toEqual([]);
    expect(await tagsNow(['a', 'b'])).toEqual(['a', 'b']);
    expect((await t.live('taskTag')).map((l) => l.id).sort()).toEqual(first.map((l) => l.id).sort());
  });

  it('reminders: replaces the ones before the due time, and leaves places and fixed times', async () => {
    const t = await claudeAndPhone();
    await t.pushTask('t1');
    await t.push([
      { type: 'reminder', record: record('r1', t.at(), { taskId: 't1', kind: 'time', minutesBeforeDue: 5, absoluteAt: null }) },
      { type: 'reminder', record: record('r2', t.at(), { taskId: 't1', kind: 'time', minutesBeforeDue: null, absoluteAt: t.at() }) },
      { type: 'reminder', record: record('r3', t.at(), { taskId: 't1', kind: 'location', placeId: 'p', trigger: 'leave' }) },
      { type: 'reminder', record: record('r4', t.at(), { taskId: 't1', kind: 'time', minutesBeforeDue: 30, absoluteAt: null }) },
    ]);
    await t.claude('update_task', { task_id: 't1', reminders_minutes_before: [30, 45] });
    const now = await t.live('reminder');
    expect(now.map((r) => r.id)).toContain('r4');
    expect(now.map((r) => r.minutesBeforeDue ?? r.kind).sort()).toEqual([30, 45, 'location', 'time']);
    expect((await t.stored('reminder', 'r1')).deleted).toBe(true);
  });

  it('the first time a task gets a time, it gets the default reminder', async () => {
    const t = await claudeAndPhone();
    await t.push([{ type: 'setting', record: record('default_reminder', t.at(), { value: 'atDueTime' }) }]);
    await t.pushTask('t1', { dueTimeMinutes: null });
    await t.claude('update_task', { task_id: 't1', due_time: '10:00' });
    await t.claude('update_task', { task_id: 't1', due_time: '11:00' });
    expect((await t.live('reminder')).map((r) => r.minutesBeforeDue)).toEqual([0]);
  });

  it('refuses a task that is gone or unknown, and an update without a change', async () => {
    const t = await claudeAndPhone();
    await t.pushTask('t1');
    expect((await t.claude('update_task', { task_id: 't1' })).error).toContain('Nothing to change');
    await t.claude('delete_task', { task_id: 't1' });
    expect((await t.claude('update_task', { task_id: 't1', title: 'x' })).error).toContain('restore_task');
    expect((await t.claude('update_task', { task_id: 'no', title: 'x' })).error).toBe('No such task.');
  });
});

describe('finishing, deleting and bringing back', () => {
  it('done, skipped and open again', async () => {
    const t = await claudeAndPhone();
    await t.pushTask('t1');
    expect((await t.claude('complete_task', { task_id: 't1' })).status).toBe('done');
    expect(await t.stored('task', 't1')).toMatchObject({ done: true, skipped: false, completedAt: t.at() });
    expect((await t.claude('complete_task', { task_id: 't1', skipped: true })).status).toBe('skipped');
    expect(await t.stored('task', 't1')).toMatchObject({ done: true, skipped: true });
    expect((await t.claude('reopen_task', { task_id: 't1' })).status).toBe('open');
    expect(await t.stored('task', 't1')).toMatchObject({ done: false, skipped: false, completedAt: null });
  });

  it('completing twice changes nothing the second time', async () => {
    const t = await claudeAndPhone();
    await t.pushTask('t1');
    await t.claude('complete_task', { task_id: 't1' });
    const before = await t.rows('records', 1);
    t.clock.now += 5000;
    expect((await t.claude('complete_task', { task_id: 't1' })).status).toBe('done');
    expect(await t.rows('records', 1)).toEqual(before);
  });

  it('delete_task keeps a tombstone with everything in it, and restore_task brings it back', async () => {
    const t = await claudeAndPhone();
    const { id } = await t.claude('create_task', { title: 'x', subtasks: ['a'], tags: ['b'] });
    const before = await t.stored('task', id);
    t.clock.now += 1000;
    expect((await t.claude('delete_task', { task_id: id })).deleted).toBe(true);
    expect((await t.stored('task', id)).deleted).toBe(true);
    expect((await t.claude('list_tasks', { status: 'all' })).total).toBe(0);
    const back = await t.claude('restore_task', { task_id: id });
    expect(back.deleted).toBeUndefined();
    expect(back.subtasks).toHaveLength(1);
    expect(back.tags).toHaveLength(1);
    const after = await t.stored('task', id);
    expect({ ...after, updatedAt: 0 }).toEqual({ ...before, updatedAt: 0 });
  });
});

describe('subtasks and categories', () => {
  it('adds subtasks at the end, changes and deletes them', async () => {
    const t = await claudeAndPhone();
    await t.pushTask('t1');
    await t.push([
      { type: 'subtask', record: { ...record('s0', t.at(), { taskId: 't1', title: 'gone', done: false, sortOrder: 7 }), deleted: true } },
      { type: 'subtask', record: record('s1', t.at(), { taskId: 't1', title: 'first', done: false, sortOrder: 3 }) },
    ]);
    const added = await t.claude('add_subtasks', { task_id: 't1', titles: ['second', ' third '] });
    expect(added.subtasks.map((s: any) => s.title)).toEqual(['first', 'second', 'third']);
    expect((await t.live('subtask')).map((s) => s.sortOrder)).toEqual([3, 8, 9]);
    const changed = await t.claude('update_subtask', { subtask_id: 's1', title: 'FIRST', done: true });
    expect(changed.subtasks[0]).toEqual({ id: 's1', title: 'FIRST', done: true });
    expect((await t.claude('delete_subtask', { subtask_id: 's1' })).subtasks).toHaveLength(2);
    expect((await t.stored('subtask', 's1')).deleted).toBe(true);
    for (const id of ['s1', 'nope']) {
      expect((await t.claude('update_subtask', { subtask_id: id, done: true })).error).toBe('No such subtask.');
    }
    expect((await t.claude('update_subtask', { subtask_id: added.subtasks[1].id })).error).toContain('Nothing to change');
  });

  it('leaves the subtasks of a deleted task alone', async () => {
    const t = await claudeAndPhone();
    const { id, subtasks } = await t.claude('create_task', { title: 'x', subtasks: ['a'] });
    await t.claude('delete_task', { task_id: id });
    for (const call of [
      t.claude('update_subtask', { subtask_id: subtasks[0].id, done: true }),
      t.claude('delete_subtask', { subtask_id: subtasks[0].id }),
      t.claude('add_subtasks', { task_id: id, titles: ['b'] }),
    ]) {
      expect((await call).error).toContain('deleted');
    }
  });

  it('doesn\'t make a second category with the same name', async () => {
    const t = await claudeAndPhone();
    const { id } = await t.claude('create_category', { name: 'Home' });
    expect((await t.claude('create_category', { name: 'home' })).error).toContain(id);
    expect(await t.live('category')).toHaveLength(1);
  });
});

describe('writing and everything around it', () => {
  it('a read-only connection can\'t call a writing tool by name', async () => {
    const t = await claudeAndPhone();
    const { access_token } = await t.connect('owner', 'read');
    expect((await t.call(access_token, 'create_task', { title: 'x' })).error).toBeTruthy();
    expect(await t.live('task')).toEqual([]);
  });

  it('an account encrypted in the middle of a call stores nothing readable', async () => {
    const t = await claudeAndPhone();
    const execute = t.db.execute.bind(t.db);
    const batch = t.db.batch.bind(t.db);
    (t.db as any).batch = async (...args: Parameters<typeof batch>) => {
      await execute("UPDATE accounts SET enc_key_id = 'k', enc_wrapped = '{}' WHERE id = 1");
      return batch(...args);
    };
    expect((await t.claude('create_task', { title: 'x' })).error).toContain('encrypted');
    expect(await t.rows('records', 1)).toEqual([]);
  });

  /** Something a device does between a tool's reading and its writing, [times] times. */
  const meanwhile = (t: Awaited<ReturnType<typeof claudeAndPhone>>, times: number, act: (n: number) => Promise<unknown>) => {
    const batch = t.db.batch.bind(t.db);
    let n = 0;
    let acting = false;
    (t.db as any).batch = async (...args: Parameters<typeof batch>) => {
      if (!acting && n < times) {
        acting = true;
        await act(++n);
        acting = false;
      }
      return batch(...args);
    };
  };

  it.each([-10_000, 0, 10_000])('a device changing the task at the same moment (its clock %i ms off): both changes stay', async (off) => {
    const t = await claudeAndPhone();
    await t.pushTask('t1', {}, t.at(t.clock.now - 20_000));
    meanwhile(t, 1, () => t.pushTask('t1', { notes: 'from the phone' }, t.at(t.clock.now + off)));
    expect((await t.claude('update_task', { task_id: 't1', title: 'from Claude' })).title).toBe('from Claude');
    expect(await t.stored('task', 't1')).toMatchObject({ title: 'from Claude', notes: 'from the phone' });
  });

  it('a task that changes again and again: says so instead of overwriting', async () => {
    const t = await claudeAndPhone();
    await t.pushTask('t1');
    meanwhile(t, 100, (n) => t.pushTask('t1', { notes: `${n}` }, t.at(t.clock.now + n)));
    expect((await t.claude('update_task', { task_id: 't1', title: 'from Claude' })).error).toContain('Read it again');
    expect((await t.stored('task', 't1')).title).not.toBe('from Claude');
  });

  it('a connection lost after saving: not taken for a change by a device, so nothing is made twice', async () => {
    const t = await claudeAndPhone();
    const batch = t.db.batch.bind(t.db);
    const lost = vi.spyOn(t.db, 'batch').mockImplementation(async (...args) => {
      await batch(...args);
      throw new Error('connection lost');
    });
    expect((await t.claude('create_task', { title: 'Once' })).error).toContain('Something went wrong');
    lost.mockRestore();
    expect(await t.pull('task')).toHaveLength(1);
  });

  it('calls at the same time don\'t undo each other', async () => {
    const t = await claudeAndPhone();
    await t.pushTask('t1', { dueDate: '2026-11-02', recurrenceRule: 'DTSTART=20261102;FREQ=DAILY' });
    const answers = await Promise.all([
      t.claude('update_task', { task_id: 't1', title: 'B' }),
      t.claude('complete_task', { task_id: 't1' }),
      t.claude('update_task', { task_id: 't1', priority: 'high' }),
    ]);
    expect(answers.map((a) => a.error)).toEqual([undefined, undefined, undefined]);
    expect(await t.stored('task', 't1')).toMatchObject({ title: 'B', priority: 'high', done: true, recurrenceRule: null });
  });

  it('a new tag or category asked for by several calls at once is made once', async () => {
    const t = await claudeAndPhone();
    const made = await Promise.all(
      ['a', 'b', 'c', 'd', 'e'].map((title) => t.claude('create_task', { title, tags: ['Shopping'] })),
    );
    expect(made.map((task) => task.error)).toEqual(Array(5).fill(undefined));
    expect(await t.pull('tag')).toHaveLength(1);
    expect(new Set(made.map((task) => task.tags[0].id)).size).toBe(1);

    const categories = await Promise.all([1, 2].map(() => t.claude('create_category', { name: 'Uni' })));
    expect(categories.filter((c) => c.error)).toHaveLength(1);
    expect(await t.pull('category')).toHaveLength(1);
  });

  it('a device pulls only what Claude changed since', async () => {
    const t = await claudeAndPhone();
    await t.pushTask('t1');
    const { nextSince } = (await t.request('GET', '/sync?since=0', { token: t.phone })).body;
    await t.claude('update_task', { task_id: 't1', title: 'x' });
    const page = (await t.request('GET', `/sync?since=${nextSince}`, { token: t.phone })).body;
    expect(page.changes.map((c: any) => [c.type, c.record.title])).toEqual([['task', 'x']]);
  });
});
