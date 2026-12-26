import { afterEach, describe, expect, it, vi } from 'vitest';

import { AccountStore } from '../src/accounts.js';
import { answerMinMs, deviceLinkMaxAgeMs } from '../src/deviceLinks.js';
import { cronSecret, testApp } from './helpers.js';

const minute = 60 * 1000;

async function withPc() {
  const t = await testApp();
  await t.setup();
  const pc = await t.login('pc');
  const make = (token = pc) => t.request('POST', '/devices/links', { token });
  const ask = (token: string, device: object = {}) =>
    t.request('POST', '/auth/device-link', {
      body: { token, device: { id: 'phone', name: 'Pixel', type: 'android', ...device } },
    });
  const status = (token: string) => t.request('GET', '/auth/device-link', { token });
  const link = (id: number, token = pc) =>
    t.request('GET', `/devices/links/${id}`, { token });
  const approve = (id: number, token = pc) =>
    t.request('POST', `/devices/links/${id}/approve`, { token });
  const refuse = (id: number, token = pc) =>
    t.request('DELETE', `/devices/links/${id}`, { token });
  const syncs = async (token: string) =>
    (await t.request('GET', '/sync', { token })).status === 200;
  return { ...t, pc, make, ask, status, link, approve, refuse, syncs };
}

afterEach(() => {
  vi.restoreAllMocks();
});

describe('adding a device with a link', () => {
  it('lets it in once the first device says yes', async () => {
    const t = await withPc();
    const made = (await t.make()).body;
    expect(Date.parse(made.expiresAt)).toBe(t.clock.now + deviceLinkMaxAgeMs);
    expect((await t.link(made.id)).body).toEqual({ state: 'open', expiresAt: made.expiresAt });

    const asked = await t.ask(made.token, { timeZone: 'Asia/Baghdad' });
    expect(asked.status).toBe(200);
    expect(asked.body.code).toMatch(/^\d{4}$/);
    // The first device sees who asks and the same number.
    expect((await t.link(made.id)).body).toEqual({
      state: 'asking',
      expiresAt: made.expiresAt,
      code: asked.body.code,
      deviceName: 'Pixel',
      deviceType: 'android',
    });
    // Before the yes the token opens nothing, and there is no new device.
    expect((await t.status(asked.body.token)).body).toEqual({ state: 'waiting' });
    expect(await t.syncs(asked.body.token)).toBe(false);
    expect((await t.request('GET', '/devices', { token: t.pc })).body.devices).toHaveLength(1);

    expect((await t.approve(made.id)).body).toMatchObject({ id: 'phone', name: 'Pixel', main: false });
    expect((await t.status(asked.body.token)).body).toMatchObject({
      state: 'approved',
      device: { id: 'phone', timeZone: 'Asia/Baghdad' },
      account: { username: 'owner', owner: true, encryption: null },
    });
    expect(await t.syncs(asked.body.token)).toBe(true);
    expect(await t.syncs(t.pc)).toBe(true);
    expect((await t.link(made.id)).body.state).toBe('approved');
  });

  it('a no, or taking the link back, ends it', async () => {
    const t = await withPc();
    const made = (await t.make()).body;
    const asked = (await t.ask(made.token)).body;
    expect((await t.refuse(made.id)).status).toBe(200);
    expect((await t.status(asked.token)).body.error.code).toBe('link_invalid');
    expect((await t.approve(made.id)).status).toBe(404);
    expect((await t.ask(made.token)).status).toBe(404);
    expect(await t.syncs(asked.token)).toBe(false);
  });

  it('takes one asking device', async () => {
    const t = await withPc();
    const made = (await t.make()).body;
    const first = (await t.ask(made.token)).body;
    const second = await t.ask(made.token, { id: 'other', name: 'Other' });
    expect(second.status).toBe(404);
    expect(second.body.error.code).toBe('link_invalid');
    expect((await t.link(made.id)).body.deviceName).toBe('Pixel');
    await t.approve(made.id);
    expect(await t.syncs(first.token)).toBe(true);
  });

  it('is too old after 10 minutes, but leaves time to answer', async () => {
    const t = await withPc();
    const made = (await t.make()).body;
    t.clock.now += deviceLinkMaxAgeMs - minute;
    const asked = (await t.ask(made.token)).body;
    expect(Date.parse(asked.expiresAt)).toBe(t.clock.now + answerMinMs);
    t.clock.now += answerMinMs - 1;
    expect((await t.status(asked.token)).body.state).toBe('waiting');
    t.clock.now += 1;
    expect((await t.status(asked.token)).status).toBe(404);
    expect((await t.approve(made.id)).status).toBe(404);

    const late = (await t.make()).body;
    t.clock.now += deviceLinkMaxAgeMs;
    expect((await t.ask(late.token)).status).toBe(404);
    expect((await t.link(late.id)).status).toBe(404);
  });

  it('a new link replaces the one before', async () => {
    const t = await withPc();
    const first = (await t.make()).body;
    const second = (await t.make()).body;
    expect((await t.ask(first.token)).status).toBe(404);
    expect((await t.ask(second.token)).status).toBe(200);
  });

  it('the asking device can take it back, also just after the yes', async () => {
    const t = await withPc();
    const back = (token: string) => t.request('DELETE', '/auth/device-link', { token });
    const first = (await t.make()).body;
    const asked = (await t.ask(first.token)).body;
    expect((await back(asked.token)).status).toBe(200);
    expect((await t.link(first.id)).status).toBe(404);
    expect((await t.approve(first.id)).status).toBe(404);

    const second = (await t.make()).body;
    const { token } = (await t.ask(second.token)).body;
    await t.approve(second.id);
    await back(token);
    expect(await t.syncs(token)).toBe(false);
    const { devices } = (await t.request('GET', '/devices', { token: t.pc })).body;
    expect(devices.find((d: any) => d.id === 'phone').deleted).toBe(true);

    // Nobody else's sign-in ends this way.
    await back(t.pc);
    expect(await t.syncs(t.pc)).toBe(true);
  });

  it('saying yes twice is fine, and not after the device was removed', async () => {
    const t = await withPc();
    const made = (await t.make()).body;
    const { token } = (await t.ask(made.token)).body;
    await t.approve(made.id);
    expect((await t.approve(made.id)).status).toBe(200);
    await t.request('DELETE', '/devices/phone', { token: t.pc });
    await t.approve(made.id);
    expect(await t.syncs(token)).toBe(false);
    expect((await t.status(token)).status).toBe(404);
  });

  it('gives a device that was here before a new sign-in', async () => {
    const t = await withPc();
    const old = await t.login('phone', 'android');
    const made = (await t.make()).body;
    const { token } = (await t.ask(made.token)).body;
    expect(await t.syncs(old)).toBe(true);
    await t.approve(made.id);
    expect(await t.syncs(old)).toBe(false);
    expect(await t.syncs(token)).toBe(true);
    expect((await t.request('GET', '/devices', { token: t.pc })).body.devices).toHaveLength(2);
  });

  it('refuses the device that made the link, which keeps its sign-in', async () => {
    const t = await withPc();
    const made = (await t.make()).body;
    const asked = await t.ask(made.token, { id: 'pc' });
    expect(asked.status).toBe(409);
    expect(asked.body.error.code).toBe('conflict');
    expect(await t.syncs(t.pc)).toBe(true);
    // The link still works for another one.
    expect((await t.ask(made.token)).status).toBe(200);
  });

  it('only the device that made it sees and answers it', async () => {
    const t = await withPc();
    const tablet = await t.login('tablet', 'android');
    const made = (await t.make()).body;
    const { token } = (await t.ask(made.token)).body;
    expect((await t.link(made.id, tablet)).status).toBe(404);
    expect((await t.approve(made.id, tablet)).status).toBe(404);
    await t.refuse(made.id, tablet);
    // Least of all the device that asks.
    expect((await t.approve(made.id, token)).status).toBe(401);
    expect((await t.link(made.id)).body.state).toBe('asking');
    expect((await t.make('nobody')).status).toBe(401);
  });

  it('ends when the device that made it is removed', async () => {
    const t = await withPc();
    const tablet = await t.login('tablet', 'android');
    const made = (await t.make(tablet)).body;
    await t.request('DELETE', '/devices/tablet', { token: t.pc });
    expect((await t.ask(made.token)).status).toBe(404);
  });

  it('a paused account: nobody new gets in', async () => {
    const t = await withPc();
    await t.addAccount('Sam');
    const sam = await t.login('sam-pc', 'linux', {}, 'Sam');
    const made = (await t.make(sam)).body;
    const { token } = (await t.ask(made.token)).body;
    const accounts = new AccountStore(t.db, () => t.clock.now);
    await accounts.setPaused(2, true);
    expect((await t.approve(made.id, sam)).body.error.code).toBe('account_paused');
    expect((await t.status(token)).body.state).toBe('waiting');
    await accounts.setPaused(2, false);
    expect((await t.approve(made.id, sam)).status).toBe(200);
  });

  it('checks what the asking device sends', async () => {
    const t = await withPc();
    const made = (await t.make()).body;
    expect((await t.ask(made.token, { type: 'fridge' })).status).toBe(400);
    expect((await t.ask(made.token, { name: '' })).status).toBe(400);
    expect((await t.ask('')).status).toBe(400);
    expect((await t.status('tw_wrong')).status).toBe(404);
    expect((await t.request('GET', '/auth/device-link')).status).toBe(404);
    expect((await t.link(Number.NaN)).status).toBe(404);
    expect((await t.ask(made.token)).status).toBe(200);
  });

  it('stores no link or token, and logs no name', async () => {
    const lines: string[] = [];
    vi.spyOn(console, 'log').mockImplementation((line: string) => void lines.push(line));
    const t = await withPc();
    const made = (await t.make()).body;
    const asked = (await t.ask(made.token)).body;
    await t.approve(made.id);
    const rows = JSON.stringify((await t.db.execute('SELECT * FROM device_links')).rows);
    expect(lines.join()).toContain('device_let_in');
    for (const secret of [made.token, asked.token]) {
      expect(rows).not.toContain(secret);
      expect(lines.join()).not.toContain(secret);
    }
    expect(lines.join()).not.toContain('Pixel');
  });

  it('the daily job deletes old ones', async () => {
    const t = await withPc();
    await t.make();
    const count = async () => {
      await t.request('GET', '/cron/daily', { token: cronSecret });
      return (await t.db.execute('SELECT * FROM device_links')).rows.length;
    };
    expect(await count()).toBe(1);
    t.clock.now += deviceLinkMaxAgeMs;
    expect(await count()).toBe(0);
  });
});
