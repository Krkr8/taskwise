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

async function notificationFor(payload: unknown, pushKey?: string) {
  const handlers: Record<string, (event: any) => void> = {};
  const shown: { title: string; options: any }[] = [];
  const self = {
    registration: {
      scope: 'https://example.com/app/',
      showNotification: async (title: string, options: any) => void shown.push({ title, options }),
    },
    navigator: { language: 'en' },
    addEventListener: (name: string, handler: any) => void (handlers[name] = handler),
  };
  const caches = {
    match: async (url: string, options: { cacheName: string }) =>
      pushKey && url === '/push-key' && options.cacheName === 'taskwise-keys'
        ? new Response(Buffer.from(pushKey, 'base64'))
        : undefined,
  };
  vm.runInNewContext(file('app/web/sw.js'), {
    self,
    caches,
    crypto: webcrypto,
    atob,
    TextEncoder,
    TextDecoder,
    Uint8Array,
    URL,
  });
  let done: Promise<unknown> = Promise.resolve();
  handlers['push']!({
    data: { json: () => payload },
    waitUntil: (promise: Promise<unknown>) => void (done = promise),
  });
  await done;
  expect(shown).toHaveLength(1);
  return shown[0]!;
}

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
});
