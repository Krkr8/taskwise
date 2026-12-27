import { describe, expect, it } from 'vitest';

import { password } from './helpers.js';
import { connectorApp, resource } from './mcp-helpers.js';

const apiBase = '/api/v1';

/** A signed-in device asking the server that has the connector on. */
async function app(mcp: { accounts?: readonly number[] } = {}) {
  const t = await connectorApp(mcp);
  const token = await t.login('phone', 'web');
  const ask = async (method: string, path: string, as = token, body?: unknown) => {
    const response = await t.on.request(`${apiBase}${path}`, {
      method,
      headers: { authorization: `Bearer ${as}`, 'content-type': 'application/json' },
      ...(body === undefined ? {} : { body: JSON.stringify(body) }),
    });
    return { status: response.status, body: (await response.json()) as any };
  };
  const list = async (as = token) => (await ask('GET', '/assistants', as)).body.assistants;
  return { ...t, token, ask, list };
}

describe('the connected assistants', () => {
  it('are listed with what they may do and when they were last used', async () => {
    const t = await app();
    expect((await t.ask('GET', '/assistants')).body).toEqual({ url: resource, assistants: [] });
    const connected = new Date(t.clock.now).toISOString();
    await t.connect('owner', 'read');
    t.clock.now += 60 * 60 * 1000;
    const { access_token: writer } = await t.connect('owner', 'write', true);
    t.clock.now += 5 * 60 * 1000;
    await t.call(writer, 'get_overview');
    expect(await t.list()).toEqual([
      {
        id: expect.any(String),
        app: 'claude',
        canWrite: true,
        canReadLists: true,
        canReadSemesters: true,
        createdAt: new Date(t.clock.now - 5 * 60 * 1000).toISOString(),
        lastUsedAt: new Date(t.clock.now).toISOString(),
      },
      {
        id: expect.any(String),
        app: 'claude',
        canWrite: false,
        canReadLists: false,
        canReadSemesters: false,
        createdAt: connected,
        lastUsedAt: null,
      },
    ]);
  });

  it('one of them can be disconnected, at once and for good', async () => {
    const t = await app();
    const first = await t.connect();
    t.clock.now += 1000;
    const second = await t.connect();
    const [newest] = await t.list();
    expect(await t.ask('DELETE', `/assistants/${newest.id}`)).toEqual({ status: 200, body: {} });
    expect(await t.list()).toHaveLength(1);
    expect((await t.rpc(second.access_token, 'tools/list')).status).toBe(401);
    expect((await t.refresh(second.refresh_token)).status).toBe(400);
    expect((await t.rpc(first.access_token, 'tools/list')).status).toBe(200);
    // Again, or one that never was: still not connected.
    expect((await t.ask('DELETE', `/assistants/${newest.id}`)).status).toBe(200);
    expect((await t.ask('DELETE', '/assistants/unknown')).status).toBe(200);
  });

  it('those that no longer work are not listed', async () => {
    const t = await app();
    await t.connect();
    // Signed in, but the assistant never fetched its tokens.
    await t.approve(t.params('v'.repeat(43)));
    expect(await t.list()).toHaveLength(1);
    const newPassword = 'another long password';
    await t.ask('POST', '/auth/password', t.token, { currentPassword: password, newPassword });
    expect(await t.list()).toEqual([]);
    const response = await t.approve(t.params('v'.repeat(43)), { secret: newPassword });
    await t.exchange(t.codeOf(response), 'v'.repeat(43));
    expect(await t.list()).toHaveLength(1);
    t.clock.now += 91 * 24 * 60 * 60 * 1000;
    expect(await t.list()).toEqual([]);
  });

  it('are each account’s own', async () => {
    const t = await app();
    await t.addAccount('Friend');
    const friend = await t.login('phone', 'web', {}, 'friend');
    await t.connect();
    const [mine] = await t.list();
    const before = await t.rows('oauth_grants', 1);
    expect(await t.list(friend)).toEqual([]);
    await t.ask('DELETE', `/assistants/${mine.id}`, friend);
    expect(await t.rows('oauth_grants', 1)).toEqual(before);
    expect(await t.list()).toEqual([mine]);
  });

  it('are off where the connector is, and for accounts it is not open to', async () => {
    const t = await app({ accounts: [1] });
    await t.addAccount('Friend');
    const friend = await t.login('laptop', 'linux', {}, 'friend');
    const account = async (as: string) =>
      (await t.ask('GET', '/sync?since=0&include=account', as)).body.account;
    expect((await account(t.token)).assistants).toBe(true);
    expect(await account(friend)).not.toHaveProperty('assistants');
    for (const method of ['GET', 'DELETE']) {
      const path = method === 'GET' ? '/assistants' : '/assistants/x';
      const answer = await t.ask(method, path, friend);
      expect(answer).toMatchObject({ status: 404, body: { error: { code: 'assistants_off' } } });
      // t.request goes to a server without the connector.
      const off = await t.request(method, path, { token: t.token });
      expect(off).toMatchObject({ status: 404, body: { error: { code: 'assistants_off' } } });
    }
    const off = await t.request('GET', '/sync?since=0&include=account', { token: t.token });
    expect(off.body.account).not.toHaveProperty('assistants');
  });

  it('need a signed-in device; a connector token is none', async () => {
    const t = await app();
    const { access_token: claude } = await t.connect();
    expect((await t.ask('GET', '/assistants', 'nonsense')).status).toBe(401);
    expect((await t.ask('GET', '/assistants', claude)).status).toBe(401);
  });
});
