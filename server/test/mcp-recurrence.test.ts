import { readFileSync } from 'node:fs';

import { describe, expect, it } from 'vitest';

import { shiftDays } from '../src/mcp/dates.js';
import { derivedId } from '../src/mcp/ids.js';
import { formatRule, nextAfter, nextCopyDate, parseRule, withStart } from '../src/mcp/recurrence.js';
import { record } from './helpers.js';
import { connectorApp } from './mcp-helpers.js';

/** Written by the Dart rules; see shared/test/recurrence_fixtures_test.dart. */
const fixtures = JSON.parse(
  readFileSync(new URL('../../shared/test/fixtures/recurrence.json', import.meta.url), 'utf8'),
) as {
  rules: { rule: string; text: string; next: Record<string, string | null>; withStart: { start: string; text: string } }[];
  invalid: string[];
  copies: {
    taskId: string;
    dueDate: string | null;
    rule: string;
    today: string;
    nextDate: string | null;
    nextId: string | null;
    children?: Record<string, string>;
  }[];
  shifts: { zone: string; at: string; days: number; expected: string }[];
};

describe('repeat rules give what the app gives', () => {
  it.each(fixtures.rules)('%j', ({ rule: text, text: formatted, next, withStart: moved }) => {
    const rule = parseRule(text)!;
    expect(formatRule(rule)).toBe(formatted);
    for (const [after, date] of Object.entries(next)) {
      expect(nextAfter(rule, after), `after ${after}`).toBe(date);
    }
    expect(formatRule(withStart(rule, moved.start))).toBe(moved.text);
  });

  it('refuses the rules the app refuses', () => {
    for (const text of fixtures.invalid) expect(parseRule(text), text).toBeUndefined();
    expect(parseRule(null)).toBeUndefined();
  });

  it.each(fixtures.copies)('the next copy: %j', (c) => {
    expect(nextCopyDate(parseRule(c.rule)!, c.dueDate, c.today)).toBe(c.nextDate);
    if (c.nextId === null) return;
    expect(derivedId(`${c.taskId}/${c.nextDate}`)).toBe(c.nextId);
    for (const [part, id] of Object.entries(c.children!)) {
      expect(derivedId(`${c.nextId}/${part}`)).toBe(id);
    }
  });

  it.each(fixtures.shifts)('a fixed reminder keeps its time on the clock: %j', (s) => {
    expect(new Date(shiftDays(Date.parse(s.at), s.days, s.zone)).toISOString()).toBe(s.expected);
  });

  it('a date far away, or a rule that never ends, takes no time', () => {
    const start = performance.now();
    expect(nextAfter(parseRule('DTSTART=19700101;FREQ=DAILY')!, '9998-12-31')).toBe('9999-01-01');
    expect(nextAfter(parseRule('DTSTART=99991231;FREQ=DAILY')!, '9999-12-31')).toBeNull();
    expect(nextAfter(parseRule('DTSTART=20260101;FREQ=YEARLY;INTERVAL=999999999')!, '2026-01-01')).toBeNull();
    expect(performance.now() - start).toBeLessThan(500);
  });
});

const t0 = Date.parse('2026-10-31T11:00:00.000Z');

/** One person with a phone in Baghdad (15:00 on Saturday 2026-10-31) and Claude. */
async function claudeAndPhone() {
  const t = await connectorApp();
  const phone = await t.login('phone', 'android', { timeZone: 'Asia/Baghdad' });
  const { access_token } = await t.connect();
  const claude = (name: string, args: object = {}) => t.call(access_token, name, args);
  const push = (changes: { type: string; record: object }[]) =>
    t.request('POST', '/sync', { token: phone, body: { changes } });
  const pull = async (type: string): Promise<any[]> =>
    (await t.request('GET', '/sync?since=0&limit=1000', { token: phone })).body.changes
      .filter((c: any) => c.type === type)
      .map((c: any) => c.record);
  const stored = async (type: string, id: string) => (await pull(type)).find((r) => r.id === id);
  return { ...t, phone, claude, push, pull, stored };
}

describe('repeat in the tools', () => {
  const ruleOf = async (repeat: object, due_date = '2026-11-02') => {
    const t = await claudeAndPhone();
    const made = await t.claude('create_task', { title: 'x', due_date, repeat });
    return made.error ?? [(await t.stored('task', made.id)).recurrenceRule, made.repeat];
  };

  it('builds the app\'s rule text, and shows it the way it was given', async () => {
    for (const [repeat, rule] of [
      [{ frequency: 'daily' }, 'DTSTART=20261102;FREQ=DAILY'],
      [{ frequency: 'daily', interval: 3, count: 5 }, 'DTSTART=20261102;FREQ=DAILY;INTERVAL=3;COUNT=5'],
      [{ frequency: 'weekly', weekdays: ['monday', 'wednesday'], until: '2027-01-01' }, 'DTSTART=20261102;FREQ=WEEKLY;BYDAY=MO,WE;UNTIL=20270101'],
      [{ frequency: 'monthly', month_day: 31 }, 'DTSTART=20261102;FREQ=MONTHLY;BYMONTHDAY=31'],
      [{ frequency: 'monthly', nth_weekday: { n: -1, weekday: 'friday' } }, 'DTSTART=20261102;FREQ=MONTHLY;BYDAY=-1FR'],
      [{ frequency: 'yearly' }, 'DTSTART=20261102;FREQ=YEARLY'],
    ] as const) {
      expect(await ruleOf(repeat)).toEqual([rule, repeat]);
    }
  });

  it('refuses rules that make no sense', async () => {
    for (const [repeat, reason] of [
      [{ frequency: 'daily', weekdays: ['monday'] }, 'weekdays'],
      [{ frequency: 'weekly', month_day: 3 }, 'month_day'],
      [{ frequency: 'monthly', month_day: 3, nth_weekday: { n: 1, weekday: 'monday' } }, 'not both'],
      [{ frequency: 'daily', count: 3, until: '2027-01-01' }, 'not both'],
      [{ frequency: 'daily', until: '2026-11-01' }, 'until'],
      [{ frequency: 'daily', until: '2026-11-31' }, '2026-11-31'],
      [{ frequency: 'monthly', nth_weekday: { n: 0, weekday: 'monday' } }, 'n must'],
      [{ frequency: 'hourly' }, ''],
    ] as const) {
      const answer = await ruleOf(repeat);
      expect(typeof answer, JSON.stringify(repeat)).toBe('string');
      expect(answer).toContain(reason);
    }
    const t = await claudeAndPhone();
    expect((await t.claude('create_task', { title: 'x', repeat: { frequency: 'daily' } })).error).toContain('due_date');
  });

  it('a new due date moves the start of the rule; no date, no rule', async () => {
    const t = await claudeAndPhone();
    const { id } = await t.claude('create_task', {
      title: 'x',
      due_date: '2026-11-02',
      repeat: { frequency: 'weekly', interval: 2 },
    });
    const rule = async () => (await t.stored('task', id)).recurrenceRule;
    await t.claude('update_task', { task_id: id, due_date: '2026-11-04' });
    expect(await rule()).toBe('DTSTART=20261104;FREQ=WEEKLY;INTERVAL=2');
    await t.claude('update_task', { task_id: id, title: 'y' });
    expect(await rule()).toBe('DTSTART=20261104;FREQ=WEEKLY;INTERVAL=2');
    await t.claude('update_task', { task_id: id, repeat: { frequency: 'daily' }, due_date: '2026-11-05' });
    expect(await rule()).toBe('DTSTART=20261105;FREQ=DAILY');
    await t.claude('update_task', { task_id: id, due_date: null });
    expect(await rule()).toBeNull();
    expect((await t.claude('update_task', { task_id: id, repeat: { frequency: 'daily' } })).error).toContain('due_date');
    await t.claude('update_task', { task_id: id, due_date: '2026-11-05', repeat: { frequency: 'daily' } });
    await t.claude('update_task', { task_id: id, repeat: null });
    expect(await rule()).toBeNull();
    expect((await t.stored('task', id)).dueDate).toBe('2026-11-05');
  });

  it('says when the due date is not one of the repeat\'s days', async () => {
    const t = await claudeAndPhone();
    const repeat = { frequency: 'weekly', weekdays: ['monday', 'thursday'] };
    const made = await t.claude('create_task', { title: 'x', due_date: '2026-11-07', repeat });
    expect(made.note).toContain('2026-11-09');
    const fits = await t.claude('create_task', { title: 'y', due_date: '2026-11-09', repeat });
    expect(fits.note).toBeUndefined();

    const update = (args: object) => t.claude('update_task', { task_id: fits.id, ...args });
    expect((await update({ due_date: '2026-11-10' })).note).toContain('2026-11-12');
    // Nothing about it when the change is another one.
    expect((await update({ title: 'z' })).note).toBeUndefined();
    expect((await update({ due_date: '2026-11-12' })).note).toBeUndefined();

    await update({ repeat: { ...repeat, until: '2026-11-13' } });
    const ended = await update({ due_date: '2026-11-14', reminders_minutes_before: [5] });
    expect(ended.note).toContain('no next copy');
    expect(ended.note).toContain('has synced'); // both notes
  });

  it('leaves a rule it can\'t read as it is', async () => {
    const t = await claudeAndPhone();
    const at = new Date(t.clock.now).toISOString();
    await t.push([{ type: 'task', record: record('t1', at, { title: 'x', dueDate: '2026-11-02', recurrenceRule: 'FREQ=HOURLY', createdAt: at }) }]);
    await t.claude('update_task', { task_id: 't1', due_date: '2026-11-03' });
    expect((await t.stored('task', 't1')).recurrenceRule).toBe('FREQ=HOURLY');
    expect((await t.claude('complete_task', { task_id: 't1' })).next_copy).toBeUndefined();
    expect((await t.stored('task', 't1')).recurrenceRule).toBe('FREQ=HOURLY');
  });
});

describe('completing a repeating task', () => {
  /** A weekly task as the phone made it, with everything a task can have. */
  async function weekly(extra: object = {}) {
    const t = await claudeAndPhone();
    const at = new Date(t.clock.now - 1000).toISOString();
    const child = (type: string, id: string, fields: object) => ({
      type,
      record: record(id, at, { taskId, ...fields }),
    });
    const copy = fixtures.copies[0]!;
    const { taskId } = copy;
    await t.push([
      {
        type: 'task',
        record: record(taskId, at, {
          title: 'Water the plants',
          notes: 'All of them',
          dueDate: copy.dueDate,
          dueTimeMinutes: 540,
          priority: 'high',
          categoryId: 'c1',
          done: false,
          skipped: false,
          completedAt: null,
          recurrenceRule: copy.rule,
          notifyAllDevices: false,
          createdAt: at,
          ...extra,
        }),
      },
      { type: 'tag', record: record('g1', at, { name: 'home' }) },
      child('subtask', 's1', { title: 'Balcony', done: true, sortOrder: 4 }),
      { type: 'subtask', record: { ...record('s2', at, { taskId, title: 'gone', done: false, sortOrder: 5 }), deleted: true } },
      child('taskTag', 'l1', { tagId: 'g1' }),
      child('taskTag', 'l2', { tagId: 'g1' }),
      child('taskTargetDevice', 'd1', { deviceId: 'phone' }),
      child('reminder', 'r1', { kind: 'time', minutesBeforeDue: 15, absoluteAt: null }),
      child('reminder', 'r2', { kind: 'time', minutesBeforeDue: null, absoluteAt: '2026-11-01T15:00:00.000Z' }),
      child('reminder', 'r3', { kind: 'location', placeId: 'p1', radiusMeters: 150, trigger: 'arrive', once: true, rangAt: '2026-10-31T09:00:00.000Z', fromMinutes: 540 }),
    ]);
    return { ...t, taskId, nextId: copy.nextId!, children: copy.children! };
  }

  it('makes the next copy with the ids every device would give it', async () => {
    const t = await weekly();
    const answer = await t.claude('complete_task', { task_id: t.taskId });
    expect(answer).toMatchObject({ status: 'done', repeat: null, next_copy: { id: t.nextId, due_date: '2026-11-09' } });
    expect(await t.stored('task', t.taskId)).toMatchObject({ done: true, recurrenceRule: null, dueDate: '2026-11-02' });
    const now = new Date(t.clock.now).toISOString();
    expect(await t.stored('task', t.nextId)).toMatchObject({
      title: 'Water the plants',
      notes: 'All of them',
      dueDate: '2026-11-09',
      dueTimeMinutes: 540,
      priority: 'high',
      categoryId: 'c1',
      done: false,
      skipped: false,
      completedAt: null,
      recurrenceRule: 'DTSTART=20261102;FREQ=WEEKLY;INTERVAL=1;BYDAY=MO',
      notifyAllDevices: false,
      createdAt: now,
      updatedAt: now,
    });
    const copied = async (type: string) => (await t.pull(type)).filter((r) => r.taskId === t.nextId);
    expect(await copied('subtask')).toMatchObject([
      { id: t.children['s/s1'], title: 'Balcony', done: false, sortOrder: 4 },
    ]);
    expect(await copied('taskTag')).toMatchObject([{ id: t.children['t/g1'], tagId: 'g1' }]);
    expect(await copied('taskTargetDevice')).toMatchObject([{ id: t.children['d/phone'], deviceId: 'phone' }]);
    const reminders = await copied('reminder');
    expect(reminders).toHaveLength(3);
    expect(reminders.find((r) => r.id === t.children['r/r1'])).toMatchObject({ minutesBeforeDue: 15, absoluteAt: null });
    // A week later, like the due date.
    expect(reminders.find((r) => r.kind === 'time' && r.absoluteAt)).toMatchObject({ absoluteAt: '2026-11-08T15:00:00.000Z' });
    expect(reminders.find((r) => r.kind === 'location')).toMatchObject({
      placeId: 'p1', trigger: 'arrive', radiusMeters: 150,
      // The copy rings again, once.
      once: true, rangAt: null, fromMinutes: 540,
    });
  });

  it('says that the repeat went on to the next copy', async () => {
    const t = await weekly();
    const answer = await t.claude('complete_task', { task_id: t.taskId });
    expect(answer.next_copy).toEqual({
      id: t.nextId,
      due_date: '2026-11-09',
      repeat: { frequency: 'weekly', weekdays: ['monday'] },
    });
    expect(answer.note).toContain('next_copy');
  });

  it('shows the next copy as it is when another device changed it', async () => {
    const t = await weekly();
    const at = new Date(t.clock.now - 500).toISOString();
    await t.push([{ type: 'task', record: record(t.nextId, at, { title: 'moved', dueDate: '2026-11-11', createdAt: at }) }]);
    const answer = await t.claude('complete_task', { task_id: t.taskId });
    expect(answer.next_copy).toEqual({ id: t.nextId, due_date: '2026-11-11', repeat: null });
  });

  it('reopening says that the next copy is still there', async () => {
    const t = await weekly();
    await t.claude('complete_task', { task_id: t.taskId });
    const reopened = await t.claude('reopen_task', { task_id: t.taskId });
    expect(reopened).toMatchObject({
      status: 'open',
      repeat: null,
      next_copy: { id: t.nextId, due_date: '2026-11-09' },
    });
    expect(reopened.note).toContain('next_copy');

    await t.claude('complete_task', { task_id: t.taskId });
    await t.claude('delete_task', { task_id: t.nextId });
    const alone = await t.claude('reopen_task', { task_id: t.taskId });
    expect(alone.next_copy).toBeUndefined();
    expect(alone.note).toBeUndefined();
  });

  it('reopening points to the copy that repeats now, or says that none does', async () => {
    const t = await weekly();
    const b = (await t.claude('complete_task', { task_id: t.taskId })).next_copy;
    const c = (await t.claude('complete_task', { task_id: b.id })).next_copy;
    const reopened = await t.claude('reopen_task', { task_id: t.taskId });
    expect(reopened.next_copy).toEqual(c);
    expect(reopened.note).toContain('the repeat is on that one');

    await t.claude('complete_task', { task_id: t.taskId });
    await t.claude('update_task', { task_id: c.id, repeat: null });
    const still = await t.claude('reopen_task', { task_id: t.taskId });
    expect(still.next_copy).toMatchObject({ id: c.id, repeat: null });
    expect(still.note).not.toContain('the repeat is on');

    await t.claude('complete_task', { task_id: t.taskId });
    await t.claude('complete_task', { task_id: c.id });
    const over = await t.claude('reopen_task', { task_id: t.taskId });
    expect(over.next_copy).toBeUndefined();
    expect(over.note).toContain('nothing repeats');
  });

  it('a finished task can\'t be made to repeat', async () => {
    const t = await weekly({ recurrenceRule: null, done: true, completedAt: new Date(t0).toISOString() });
    const refused = await t.claude('update_task', { task_id: t.taskId, repeat: { frequency: 'daily' } });
    expect(refused.error).toContain('reopen_task');
    expect((await t.stored('task', t.taskId)).recurrenceRule).toBeNull();
    expect((await t.claude('update_task', { task_id: t.taskId, repeat: null, title: 'y' })).title).toBe('y');
  });

  it('skipping does the same', async () => {
    const t = await weekly();
    const answer = await t.claude('complete_task', { task_id: t.taskId, skipped: true });
    expect(answer).toMatchObject({ status: 'skipped', next_copy: { id: t.nextId } });
  });

  it('keeps the copy another device made and changed', async () => {
    const t = await weekly();
    const at = new Date(t.clock.now - 500).toISOString();
    await t.push([{ type: 'task', record: record(t.nextId, at, { title: 'changed on the phone', dueDate: '2026-11-09', createdAt: at }) }]);
    const before = await t.stored('task', t.nextId);
    await t.claude('complete_task', { task_id: t.taskId });
    expect(await t.stored('task', t.nextId)).toEqual(before);
  });

  it('brings back a copy that was removed by Undo, even by a clock that runs ahead', async () => {
    const t = await weekly();
    const ahead = new Date(t.clock.now + 60_000).toISOString();
    await t.push([{ type: 'task', record: { ...record(t.nextId, ahead, { title: 'old', createdAt: ahead }), deleted: true } }]);
    await t.claude('complete_task', { task_id: t.taskId });
    expect(await t.stored('task', t.nextId)).toMatchObject({
      deleted: false,
      title: 'Water the plants',
      updatedAt: new Date(t.clock.now + 60_001).toISOString(),
    });
  });

  it('an old one goes to the next date from today on, in the person\'s time zone', async () => {
    const t = await weekly({ dueDate: '2026-10-01', recurrenceRule: 'DTSTART=20261001;FREQ=DAILY' });
    t.clock.now = Date.parse('2026-10-31T21:30:00.000Z'); // already Sunday in Baghdad
    const { access_token } = await t.connect(); // the first one has expired
    const answer = await t.call(access_token, 'complete_task', { task_id: t.taskId });
    expect(answer.next_copy.due_date).toBe('2026-11-01');
  });

  it('the last one of a series has no next copy', async () => {
    const t = await weekly({ recurrenceRule: 'DTSTART=20261102;FREQ=WEEKLY;COUNT=1' });
    const answer = await t.claude('complete_task', { task_id: t.taskId });
    expect(answer).toMatchObject({ status: 'done', next_copy: null });
    expect(answer.note).toContain('last one');
    expect(await t.pull('task')).toHaveLength(1);
  });
});
