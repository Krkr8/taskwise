import { readFileSync } from 'node:fs';
import { webcrypto } from 'node:crypto';
import vm from 'node:vm';

import { describe, expect, it } from 'vitest';

/**
 * The web app's service worker (app/web/sw.js) shows the reminders this
 * server pushes; on an encrypted account it opens them first.
 */
const file = (path: string) => readFileSync(new URL(`../../${path}`, import.meta.url), 'utf8');
const fixture = JSON.parse(file('shared/test/fixtures/sync/encrypted.json')) as {
  sealedText: string;
  pushKey: string;
};

/** What the page leaves for the buttons (web_push_web.dart). */
const pushActions = {
  url: 'https://sync.example.com/api/v1/push/act',
  done: 'Done',
  snooze: 'Snooze 5 min',
  minutes: 5,
};

/**
 * The service worker in a browser: what it showed, which tasks it opened and
 * what it asked the server, which answers with [answer] (none: offline).
 */
function browser(
  { pushKey, actions, answer }: { pushKey?: string; actions?: object; answer?: () => Response } = {},
) {
  const handlers: Record<string, (event: any) => void> = {};
  const shown: { title: string; options: any }[] = [];
  const opened: string[] = [];
  const asked: { url: string; method: string; body: unknown }[] = [];
  const self = {
    registration: {
      scope: 'https://example.com/app/',
      showNotification: async (title: string, options: any) => void shown.push({ title, options }),
    },
    navigator: { language: 'en' },
    clients: {
      matchAll: async () => [],
      openWindow: async (url: string) => void opened.push(url),
    },
    addEventListener: (name: string, handler: any) => void (handlers[name] = handler),
  };
  const caches = {
    match: async (url: string, options: { cacheName: string }) => {
      expect(options.cacheName).toBe('taskwise-keys');
      if (pushKey && url === '/push-key') return new Response(Buffer.from(pushKey, 'base64'));
      if (actions && url === '/push-actions') return Response.json(actions);
      return undefined;
    },
  };
  const fetch = async (url: string, { method, body }: { method: string; body: string }) => {
    asked.push({ url, method, body: JSON.parse(body) });
    if (!answer) throw new TypeError('Failed to fetch');
    return answer();
  };
  vm.runInNewContext(file('app/web/sw.js'), {
    self,
    caches,
    fetch,
    AbortSignal,
    crypto: webcrypto,
    atob,
    TextEncoder,
    TextDecoder,
    Uint8Array,
    URL,
  });
  const send = async (name: string, event: object) => {
    let done: Promise<unknown> = Promise.resolve();
    handlers[name]!({
      ...event,
      waitUntil: (promise: Promise<unknown>) => void (done = promise),
    });
    await done;
  };
  /** Shows the notification for a push. */
  const push = async (payload: unknown) => {
    const before = shown.length;
    await send('push', { data: { json: () => payload } });
    expect(shown).toHaveLength(before + 1);
    return shown.at(-1)!;
  };
  /** Taps the last notification, or one of its buttons. */
  const click = async (action = '') => {
    const { title, options } = shown.at(-1)!;
    let closed = false;
    const notification = { title, ...options, close: () => void (closed = true) };
    await send('notificationclick', { action, notification });
    expect(closed).toBe(true);
  };
  return { push, click, shown, opened, asked };
}

const notificationFor = (payload: unknown, pushKey?: string) =>
  browser(pushKey ? { pushKey } : {}).push(payload);

describe('the service worker', () => {
  const sealed = { title: fixture.sealedText, body: '', taskId: 't1', key: 'k' };

  it('opens a sealed reminder', async () => {
    const { title, options } = await notificationFor(sealed, fixture.pushKey);
    expect(title).toBe('Pay rent');
    expect(options.body).toBe('اليوم');
    expect(options.data.taskId).toBe('t1');
    expect(options.tag).toBe('k');
  });

  it('shows a plain reminder when it cannot open one', async () => {
    for (const [payload, key] of [
      [sealed, undefined],
      [sealed, Buffer.alloc(32).toString('base64')],
      [{ ...sealed, title: `${fixture.sealedText.slice(0, -8)}AAAAAAA=` }, fixture.pushKey],
      [{ ...sealed, title: 'enc1:***' }, fixture.pushKey],
      [{ ...sealed, title: 'enc1:' }, fixture.pushKey],
    ] as const) {
      const { title, options } = await notificationFor(payload, key);
      expect(title).toBe('Taskwise reminder');
      expect(options.body).toBe('');
      expect(options.data.taskId).toBe('t1');
    }
  });

  it('shows other reminders as before', async () => {
    const { title, options } = await notificationFor(
      { title: 'Pay rent', body: 'Today', taskId: 't1', key: 'k' },
      fixture.pushKey,
    );
    expect(title).toBe('Pay rent');
    expect(options.body).toBe('Today');
    expect((await notificationFor(null)).title).toBe('Taskwise reminder');
  });

  const reminder = { title: 'Pay rent', body: 'Today', taskId: 't1', key: 'k', act: 'a.b' };
  const task = 'https://example.com/app/#task=t1';
  const says = (result: string) => () => Response.json({ result });

  it('has buttons only with something to answer with', async () => {
    const { options } = await browser({ actions: pushActions }).push(reminder);
    expect(options.actions).toEqual([
      { action: 'done', title: 'Done' },
      { action: 'snooze', title: 'Snooze 5 min' },
    ]);
    // Signed out, and an older server.
    expect((await browser().push(reminder)).options.actions).toBeUndefined();
    const { act: _, ...older } = reminder;
    const plain = await browser({ actions: pushActions }).push(older);
    expect(plain.options.actions).toBeUndefined();
  });

  it('tells the server about a button, without opening anything', async () => {
    for (const [action, result] of [['done', 'done'], ['snooze', 'snoozed']] as const) {
      const b = browser({ actions: pushActions, answer: says(result) });
      await b.push(reminder);
      await b.click(action);
      expect(b.asked).toEqual([
        { url: pushActions.url, method: 'POST', body: { act: 'a.b', action, minutes: 5 } },
      ]);
      expect(b.opened).toEqual([]);
      expect(b.shown).toHaveLength(1);
    }
  });

  it('opens the task when the server cannot do it', async () => {
    for (const answer of [says('open'), () => new Response('', { status: 500 }), undefined]) {
      const b = browser({ actions: pushActions, ...(answer ? { answer } : {}) });
      await b.push(reminder);
      await b.click('done');
      expect(b.opened).toEqual([task]);
    }
    const b = browser({ actions: pushActions, answer: says('open') });
    await b.push(reminder);
    await b.click('snooze');
    expect(b.opened).toEqual([task]);
  });

  it('keeps a reminder that could not be snoozed', async () => {
    const b = browser({ actions: pushActions });
    const first = structuredClone(await b.push(reminder));
    await b.click('snooze');
    expect(b.opened).toEqual([]);
    expect(b.shown).toHaveLength(2);
    expect(structuredClone(b.shown[1])).toEqual(first);
  });

  it('opens the task on a tap', async () => {
    const b = browser({ actions: pushActions });
    await b.push(reminder);
    await b.click();
    expect(b.opened).toEqual([task]);
    expect(b.asked).toEqual([]);
  });
});
