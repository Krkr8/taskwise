import { createHmac } from 'node:crypto';

import { describe, expect, it } from 'vitest';

import type { PushDeps } from '../src/context.js';
import { deliverPushItem, type PushSender } from '../src/push/deliver.js';
import type { PushMessage, PushScheduler } from '../src/push/schedule.js';
import { reminderKey } from '../src/push/plan.js';
import { record } from './helpers.js';
import { connectorApp } from './mcp-helpers.js';

const minute = 60_000;
const hour = 60 * minute;

const signer = (key: string) => (text: string) =>
  createHmac('sha256', key).update(text).digest('base64url');

/**
 * Two people with a phone and a browser each, on ids that are the same. It is
 * 2026-10-31, 15:00 in Baghdad.
 */
async function browsers() {
  const queued: PushMessage[] = [];
  const sent: any[] = [];
  const sender: PushSender = {
    send: async (sub, payload) => {
      sent.push({ to: sub.endpoint, ...JSON.parse(payload) });
      return 'ok';
    },
    sign: signer('server key'),
  };
  const scheduler: PushScheduler = { enqueue: async (msg) => void queued.push(msg) };
  const push: PushDeps = { publicKey: 'key', scheduler, sender };
  const t = await connectorApp({}, push);
  const friendId = await t.addAccount('Friend');

  const person = async (username: string, accountId: number) => {
    const phone = await t.login('phone', 'android', { timeZone: 'Asia/Baghdad' }, username);
    const web = await t.login(
      'web',
      'web',
      { timeZone: 'Asia/Baghdad', allDayMinutes: 540 },
      username,
    );
    await t.request('PUT', '/push/subscription', {
      token: web,
      body: {
        endpoint: `https://push.example.com/${username}`,
        keys: { p256dh: 'p', auth: 'a' },
      },
    });
    const store = async (type: string, id: string, extra: object) => {
      const { status } = await t.request('POST', '/sync', {
        token: phone,
        body: { changes: [{ type, record: record(id, new Date(t.clock.now).toISOString(), extra) }] },
      });
      expect(status).toBe(200);
    };
    /** A task due today at 16:00 with a reminder at that time, planned by the phone. */
    const task = async (id: string, extra: object = {}) => {
      await store('task', id, {
        title: id,
        notes: '',
        dueDate: '2026-10-31',
        dueTimeMinutes: 960,
        priority: 'none',
        done: false,
        skipped: false,
        createdAt: new Date(t.clock.now).toISOString(),
        ...extra,
      });
      await store('reminder', `r-${id}`, { taskId: id, kind: 'time', minutesBeforeDue: 0 });
      return {
        key: reminderKey(`r-${id}`, '2026-10-31'),
        fireAt: t.clock.now + hour,
        taskId: id,
        title: id,
        body: 'Due: Today, 4:00 PM',
      };
    };
    const plan = async (...items: object[]) =>
      expect(
        (await t.request('PUT', '/push/plan/web', { token: phone, body: { items } })).status,
      ).toBe(204);
    const planned = async () =>
      (
        await t.db.execute({
          sql: `SELECT key, fire_at, task_id, title, body, sent_at FROM push_items
                WHERE account_id = ? ORDER BY fire_at, key`,
          args: [accountId],
        })
      ).rows.map((r) => ({
        key: String(r['key']),
        fireAt: Number(r['fire_at']),
        taskId: String(r['task_id']),
        title: String(r['title']),
        body: String(r['body']),
        sent: r['sent_at'] !== null,
      }));
    const stored = async (type: string) =>
      (await t.request('GET', '/sync?since=0', { token: phone })).body.changes
        .filter((c: any) => c.type === type)
        .map((c: any) => c.record);
    /** Rings the reminder and returns what the browser got. */
    const ring = async (item: { key: string; fireAt: number }) => {
      t.clock.now = Math.max(t.clock.now, item.fireAt);
      const msg = { accountId, deviceId: 'web', key: item.key, fireAt: item.fireAt };
      expect(await deliverPushItem(t.db, sender, msg, t.clock.now)).toBe('sent');
      return sent.at(-1);
    };
    return { accountId, phone, web, store, task, plan, planned, stored, ring };
  };

  const act = (body: object) => t.request('POST', '/push/act', { body });
  return {
    ...t,
    queued,
    sent,
    sender,
    scheduler,
    act,
    owner: await person('owner', 1),
    friend: await person('Friend', friendId),
  };
}

describe('Done on a reminder in the browser', () => {
  it('completes the task, and its other reminders go', async () => {
    const { owner, act } = await browsers();
    const item = await owner.task('rent');
    const other = await owner.task('milk');
    await owner.store('reminder', 'r-late', { taskId: 'rent', kind: 'time', minutesBeforeDue: -60 });
    const late = {
      ...item,
      key: reminderKey('r-late', '2026-10-31'),
      fireAt: item.fireAt + hour,
    };
    await owner.plan(item, late, other);
    const { act: token } = await owner.ring(item);

    expect(await act({ act: token, action: 'done' })).toMatchObject({
      status: 200,
      body: { result: 'done' },
    });
    const [done, still] = (await owner.stored('task')).sort((a: any, b: any) =>
      b.id.localeCompare(a.id),
    );
    expect(done).toMatchObject({ id: 'rent', done: true, skipped: false, updatedByDevice: 'web' });
    expect(done.completedAt).toBe(done.updatedAt);
    expect(still).toMatchObject({ id: 'milk', done: false });
    expect((await owner.planned()).filter((i) => !i.sent).map((i) => i.taskId)).toEqual(['milk']);

    // A second tap changes nothing more.
    expect((await act({ act: token, action: 'done' })).body).toEqual({ result: 'done' });
    expect((await owner.stored('task')).find((r: any) => r.id === 'rent')).toEqual(done);
  });

  it('goes on to the next date of a repeating task, which rings too', async () => {
    const { owner, act } = await browsers();
    const item = await owner.task('pills', { recurrenceRule: 'DTSTART=20261031;FREQ=WEEKLY' });
    await owner.plan(item);
    const { act: token } = await owner.ring(item);
    expect((await act({ act: token, action: 'done' })).body).toEqual({ result: 'done' });

    const [next, ...more] = (await owner.stored('task')).filter((r: any) => !r.done);
    expect(more).toEqual([]);
    expect(next.dueDate).toBe('2026-11-07');
    const rings = (await owner.planned()).filter((i) => !i.sent);
    expect(rings[0]).toMatchObject({
      taskId: next.id,
      title: 'pills',
      body: 'Due: Today, 4:00 PM',
      fireAt: Date.parse('2026-11-07T13:00:00Z'),
    });
    expect(new Set(rings.map((i) => i.taskId))).toEqual(new Set([next.id]));
  });

  it('leaves a later date of a repeating task to the app', async () => {
    const { owner, act } = await browsers();
    const item = await owner.task('pills', { recurrenceRule: 'DTSTART=20261031;FREQ=WEEKLY' });
    const later = {
      ...item,
      key: reminderKey('r-pills', '2026-11-07'),
      fireAt: item.fireAt + 7 * 24 * hour,
    };
    await owner.plan(later);
    const { act: token } = await owner.ring(later);
    expect((await act({ act: token, action: 'done' })).body).toEqual({ result: 'open' });
    expect(await owner.stored('task')).toMatchObject([{ done: false, dueDate: '2026-10-31' }]);
  });

  it('opens the app for a deleted task, a class or an encrypted account', async () => {
    const { owner, act, db } = await browsers();
    const gone = await owner.task('gone', { deleted: true });
    const lesson = { ...(await owner.task('x')), key: '7', taskId: 'list:class:a:b' };
    const rent = await owner.task('rent');
    await owner.plan(gone, lesson, rent);
    for (const item of [gone, lesson]) {
      const { act: token } = await owner.ring(item);
      expect((await act({ act: token, action: 'done' })).body).toEqual({ result: 'open' });
    }
    const { act: token } = await owner.ring(rent);
    await db.execute("UPDATE accounts SET enc_key_id = 'k' WHERE id = 1");
    expect((await act({ act: token, action: 'done' })).body).toEqual({ result: 'open' });
    // Snoozing needs no reading.
    expect((await act({ act: token, action: 'snooze', minutes: 5 })).body).toEqual({
      result: 'snoozed',
    });
  });
});

describe('Snooze on a reminder in the browser', () => {
  it('rings again later, whatever the apps upload meanwhile', async () => {
    const { owner, act, queued, clock } = await browsers();
    const item = await owner.task('rent');
    await owner.plan(item);
    const { act: token } = await owner.ring(item);
    expect((await act({ act: token, action: 'snooze', minutes: 10 })).body).toEqual({
      result: 'snoozed',
    });
    const again = { key: `snooze:${item.key}`, fireAt: clock.now + 10 * minute };
    expect(queued.at(-1)).toMatchObject(again);
    await owner.plan();
    const second = await owner.ring(again);
    expect(second).toMatchObject({ title: 'rent', body: item.body, taskId: 'rent', key: again.key });

    // Again from the snoozed one: still one item, not a longer key.
    await act({ act: second.act, action: 'snooze', minutes: 60 });
    expect((await owner.planned()).filter((i) => !i.sent)).toMatchObject([
      { key: again.key, fireAt: clock.now + hour },
    ]);
    const third = await owner.ring({ key: again.key, fireAt: clock.now + hour });
    expect((await act({ act: third.act, action: 'done' })).body).toEqual({ result: 'done' });
  });

  it('stays quiet once the task is done or deleted', async () => {
    const { owner, act, db, sender, clock, sent } = await browsers();
    for (const extra of [{ done: true }, { deleted: true }]) {
      const item = await owner.task('rent');
      await owner.plan(item);
      const { act: token } = await owner.ring(item);
      await act({ act: token, action: 'snooze', minutes: 5 });
      const fireAt = clock.now + 5 * minute;
      clock.now = fireAt;
      await owner.task('rent', extra);
      const count = sent.length;
      const msg = { accountId: 1, deviceId: 'web', key: `snooze:${item.key}`, fireAt };
      expect(await deliverPushItem(db, sender, msg, clock.now)).toBe('skipped');
      expect(sent).toHaveLength(count);
      await owner.plan();
      await db.execute('DELETE FROM push_items');
      clock.now = Date.parse('2026-10-31T12:00:00Z') + 2 * hour;
    }
  });

  it('refuses a strange number of minutes', async () => {
    const { owner, act } = await browsers();
    const item = await owner.task('rent');
    await owner.plan(item);
    const { act: token } = await owner.ring(item);
    for (const minutes of [undefined, 0, -5, 1.5, 1441, '10', null]) {
      expect((await act({ act: token, action: 'snooze', minutes })).status, `${minutes}`).toBe(400);
    }
    expect(await owner.planned()).toHaveLength(1);
  });
});

describe('who may use the buttons', () => {
  it('only the browser that got the reminder, and only for that one', async () => {
    const { owner, friend, act } = await browsers();
    const item = await owner.task('rent');
    await owner.plan(item);
    const friends = await friend.task('rent');
    await friend.plan(friends);
    const { act: token } = await owner.ring(item);
    const before = [await friend.stored('task'), await friend.planned()];

    const [data, signature] = token.split('.') as [string, string];
    const forFriend = Buffer.from(
      JSON.stringify([friend.accountId, 'web', friends.key, friends.fireAt]),
    ).toString('base64url');
    for (const bad of [
      `${forFriend}.${signature}`,
      `${forFriend}.${signer('another key')(forFriend)}`,
      `${data}.`,
      data,
      `${token}.x`,
      'x',
    ]) {
      const { status, body } = await act({ act: bad, action: 'done' });
      expect([status, body.error.code], bad).toEqual([403, 'forbidden']);
    }
    for (const body of [{}, { act: token }, { act: token, action: 'delete' }, { act: 5, action: 'done' }]) {
      expect((await act(body)).status).toBe(400);
    }

    await act({ act: token, action: 'snooze', minutes: 5 });
    await act({ act: token, action: 'done' });
    expect([await friend.stored('task'), await friend.planned()]).toEqual(before);
  });

  it('nobody after signing out, or while the account is paused', async () => {
    const { owner, friend, act, db, request } = await browsers();
    const item = await friend.task('rent');
    await friend.plan(item);
    const { act: token } = await friend.ring(item);
    await db.execute({
      sql: 'UPDATE accounts SET paused_at = 1 WHERE id = ?',
      args: [friend.accountId],
    });
    expect((await act({ act: token, action: 'done' })).body).toEqual({ result: 'open' });
    await db.execute('UPDATE accounts SET paused_at = NULL');

    await request('DELETE', '/devices/web', { token: friend.phone });
    for (const action of ['done', 'snooze']) {
      expect((await act({ act: token, action, minutes: 5 })).body).toEqual({ result: 'open' });
    }
    expect((await friend.stored('task'))[0].done).toBe(false);
    expect(await owner.stored('task')).toEqual([]);
  });

  it('nobody without a signing key: the reminder has no buttons', async () => {
    const { owner, act, sender } = await browsers();
    const item = await owner.task('rent');
    await owner.plan(item);
    delete (sender as { sign?: unknown }).sign;
    const got = await owner.ring(item);
    expect(got).not.toHaveProperty('act');
    expect((await act({ act: 'x.y', action: 'done' })).status).toBe(403);
  });
});

describe('what Claude changes rings in the browser', () => {
  it('without a device syncing first', async () => {
    const { owner, friend, connect, call, queued } = await browsers();
    const kept = await owner.task('rent');
    await owner.plan(kept);
    await friend.plan(await friend.task('rent'));
    const friendsPlan = await friend.planned();
    const { access_token: token } = await connect();
    const plan = async () =>
      (await owner.planned()).filter((i) => i.taskId !== 'rent').map((i) => [i.title, i.body, i.fireAt]);

    const { id } = await call(token, 'create_task', {
      title: 'Dentist',
      due_date: '2026-11-03',
      due_time: '15:00',
      reminders_minutes_before: [60, 0],
    });
    const due = Date.parse('2026-11-03T12:00:00Z');
    expect(await plan()).toEqual([
      ['Dentist', 'Due: Today, 3:00 PM', due - hour],
      ['Dentist', 'Due: Today, 3:00 PM', due],
    ]);
    expect(queued.filter((m) => m.accountId === 1).map((m) => m.fireAt)).toEqual([
      kept.fireAt,
      due - hour,
      due,
    ]);

    await call(token, 'update_task', { task_id: id, due_time: '10:30', reminders_minutes_before: [0] });
    expect(await plan()).toEqual([
      ['Dentist', 'Due: Today, 10:30 AM', Date.parse('2026-11-03T07:30:00Z')],
    ]);
    await call(token, 'complete_task', { task_id: id });
    expect(await plan()).toEqual([]);
    await call(token, 'reopen_task', { task_id: id });
    expect(await plan()).toHaveLength(1);
    await call(token, 'delete_task', { task_id: id });
    expect(await plan()).toEqual([]);

    expect((await owner.planned()).map((i) => i.key)).toEqual([kept.key]);
    expect(await friend.planned()).toEqual(friendsPlan);
  });

  it('new episodes of a series too, as the app would plan them', async () => {
    const { owner, friend, connect, call } = await browsers();
    const kept = await owner.task('rent');
    await owner.plan(kept);
    await friend.plan(await friend.task('rent'));
    const friendsPlan = await friend.planned();
    const { access_token: token } = await connect('owner', 'write', true);
    const plan = async () => (await owner.planned()).filter((i) => i.taskId !== 'rent');

    const { id } = await call(token, 'create_list_item', { type: 'anime', title: 'Frieren' });
    expect(await plan()).toEqual([]);
    const weekly = {
      first_date: '2026-11-06',
      time: '20:00',
      repeat: { frequency: 'weekly' },
      remind: true,
    };
    await call(token, 'update_list_item', { item_id: id, new_episodes: weekly });
    const planned = await plan();
    expect(planned[0]).toMatchObject({
      taskId: `list:${id}`,
      title: 'New episode: Frieren',
      body: 'Due: Today, 8:00 PM',
      fireAt: Date.parse('2026-11-06T17:00:00Z'),
    });
    // Every Friday for 60 days.
    expect(planned).toHaveLength(8);

    await call(token, 'delete_list_entry', { kind: 'item', id });
    expect(await plan()).toEqual([]);
    await call(token, 'restore_list_entry', { kind: 'item', id });
    expect(await plan()).toHaveLength(8);
    await call(token, 'update_list_item', { item_id: id, new_episodes: { ...weekly, remind: false } });
    expect(await plan()).toEqual([]);

    expect((await owner.planned()).map((i) => i.key)).toEqual([kept.key]);
    expect(await friend.planned()).toEqual(friendsPlan);
  });

  it('classes and exams too, as the app would plan them', async () => {
    const { owner, friend, connect, call } = await browsers();
    const kept = await owner.task('rent');
    await owner.plan(kept);
    await friend.plan(await friend.task('rent'));
    const friendsPlan = await friend.planned();
    const { access_token: token } = await connect('owner', 'write', true);
    const plan = async () =>
      (await owner.planned())
        .filter((i) => i.taskId !== 'rent')
        .map((i) => [i.title, new Date(i.fireAt).toISOString().slice(0, 16)]);

    const semester = await call(token, 'create_semester', {
      name: 'Autumn',
      start: '2026-10-01',
      end: '2026-11-15',
    });
    const monday = { weekday: 'monday', start: '10:00', end: '11:30', room: '12' };
    const maths = await call(token, 'create_subject', {
      semester_id: semester.id,
      name: 'Maths',
      class_times: [monday],
      remind_minutes_before_class: 15,
    });
    expect(maths.note).toContain('rings');
    const classes = [
      ['Maths · 12', '2026-11-02T06:45'],
      ['Maths · 12', '2026-11-09T06:45'],
    ];
    expect(await plan()).toEqual(classes);

    // A cancelled class doesn't ring; the mark taken away, it does again.
    const mark = (state: string | null) =>
      call(token, 'mark_class', { subject_id: maths.id, date: '2026-11-02', mark: state });
    await mark('cancelled');
    expect(await plan()).toEqual(classes.slice(1));
    await mark(null);
    expect(await plan()).toEqual(classes);

    const exam = await call(token, 'create_grade_item', {
      subject_id: maths.id,
      name: 'Midterm',
      full_mark: 30,
      date: '2026-11-05',
      time: '09:00',
      remind_minutes_before: 60,
    });
    expect(await plan()).toContainEqual(['Midterm: Maths', '2026-11-05T05:00']);
    // Another name, another day, a new class time: the old ones go.
    await call(token, 'update_subject', {
      subject_id: maths.id,
      name: 'Algebra',
      class_times: [{ ...monday, weekday: 'tuesday' }],
    });
    const moved = [
      ['Algebra · 12', '2026-11-03T06:45'],
      ['Midterm: Algebra', '2026-11-05T05:00'],
      ['Algebra · 12', '2026-11-10T06:45'],
    ];
    expect(await plan()).toEqual(moved);
    await call(token, 'update_semester', { semester_id: semester.id, end: '2026-11-08' });
    expect(await plan()).toEqual(moved.slice(0, 2));
    await call(token, 'delete_semester_entry', { kind: 'grade_item', id: exam.id });
    expect(await plan()).toEqual(moved.slice(0, 1));
    await call(token, 'delete_semester_entry', { kind: 'semester', id: semester.id });
    expect(await plan()).toEqual([]);
    await call(token, 'restore_semester_entry', { kind: 'semester', id: semester.id });
    expect(await plan()).toEqual(moved.slice(0, 1));

    expect((await owner.planned()).map((i) => i.key)).toContain(kept.key);
    expect(await friend.planned()).toEqual(friendsPlan);
  });

  it('only on the devices the task notifies', async () => {
    const { owner, connect, call } = await browsers();
    await owner.task('quiet', { notifyAllDevices: false });
    await owner.task('here', { notifyAllDevices: false });
    await owner.store('taskTargetDevice', 'd1', { taskId: 'here', deviceId: 'web' });
    await owner.store('taskTargetDevice', 'd2', { taskId: 'quiet', deviceId: 'phone' });
    const { access_token: token } = await connect();
    for (const id of ['quiet', 'here']) {
      expect(await call(token, 'update_task', { task_id: id, title: `New ${id}` })).not.toHaveProperty('error');
    }
    expect((await owner.planned()).map((i) => i.title)).toEqual(['New here']);
  });

  it('a queue that is down does not undo or hide the change', async () => {
    const { owner, connect, call, scheduler } = await browsers();
    const { access_token: token } = await connect();
    scheduler.enqueue = async () => {
      throw new Error('down');
    };
    const made = await call(token, 'create_task', {
      title: 'Dentist',
      due_date: '2026-11-03',
      reminders_minutes_before: [0],
    });
    expect(made).toMatchObject({ title: 'Dentist' });
    // The daily job queues it.
    expect(await owner.planned()).toMatchObject([{ title: 'Dentist', body: 'Due: Today' }]);
  });
});
