import { describe, expect, it } from 'vitest';

import { AccountStore } from '../src/accounts.js';
import { hashPassword } from '../src/auth/password.js';
import { hashToken } from '../src/auth/tokens.js';
import {
  claudeCallback,
  claudeClientId,
  claudeCodeClientId,
  fallbackClientId,
  findClient,
} from '../src/oauth/clients.js';
import { password } from './helpers.js';
import { connectorApp, publicUrl, resource } from './mcp-helpers.js';

const verifier = 'v'.repeat(43);
const minute = 60 * 1000;
const hour = 60 * minute;
const day = 24 * hour;

describe('known clients', () => {
  const name = (id: string, uri: string, local = false) => findClient(id, uri, local)?.name;

  it('Claude, only with its own callback', () => {
    expect(name(claudeClientId, claudeCallback)).toBe('Claude');
    expect(name(fallbackClientId, claudeCallback)).toBe('Claude');
    for (const uri of [
      'https://claude.ai/api/mcp/auth_callback/',
      'https://claude.ai/api/mcp/auth_callback?x=1',
      'https://claude.ai.evil.example/api/mcp/auth_callback',
      'http://claude.ai/api/mcp/auth_callback',
      'http://localhost:5000/callback',
    ]) {
      expect(name(claudeClientId, uri), uri).toBeUndefined();
    }
  });

  it('Claude Code on this computer, with any port', () => {
    expect(name(claudeCodeClientId, 'http://localhost:53211/callback')).toBe('Claude Code');
    expect(name(claudeCodeClientId, 'http://127.0.0.1:8080/callback')).toBe('Claude Code');
    expect(name(claudeCodeClientId, 'http://localhost/callback')).toBe('Claude Code');
    for (const uri of [
      'https://localhost:53211/callback',
      'http://localhost:53211/other',
      'http://localhost:53211/callback?next=1',
      'http://localhost:53211/callback#x',
      'http://user@localhost:53211/callback',
      'http://localhost.evil.example/callback',
      'http://localhost:1@evil.example/callback',
      'http://localhost:53211\\@evil.example/callback',
      claudeCallback,
    ]) {
      expect(name(claudeCodeClientId, uri), uri).toBeUndefined();
    }
  });

  it('MCP Inspector, only on a local server', () => {
    const uri = 'http://localhost:6274/oauth/callback';
    expect(name(fallbackClientId, uri, true)).toBe('MCP Inspector');
    expect(name(fallbackClientId, uri, false)).toBeUndefined();
  });

  it('nobody else', () => {
    expect(name('https://evil.example/client.json', claudeCallback)).toBeUndefined();
    expect(name('', '')).toBeUndefined();
  });
});

describe('discovery', () => {
  it('names the resource exactly as it is typed into Claude', async () => {
    const t = await connectorApp();
    for (const path of ['/.well-known/oauth-protected-resource', '/.well-known/oauth-protected-resource/mcp']) {
      const response = await t.on.request(path, { headers: { origin: 'https://example.org' } });
      expect(response.status).toBe(200);
      expect(response.headers.get('access-control-allow-origin')).toBe('*');
      expect(await response.json()).toMatchObject({
        resource,
        authorization_servers: [publicUrl],
        scopes_supported: ['tasks:read', 'tasks:write', 'lists:read', 'lists:write', 'semesters:read', 'semesters:write'],
      });
    }
  });

  it('describes the sign-in, whatever Host the request came with', async () => {
    const t = await connectorApp();
    const response = await t.on.request('http://evil.example/.well-known/oauth-authorization-server');
    expect(await response.json()).toMatchObject({
      issuer: publicUrl,
      authorization_endpoint: `${publicUrl}/oauth/authorize`,
      token_endpoint: `${publicUrl}/oauth/token`,
      response_types_supported: ['code'],
      grant_types_supported: ['authorization_code', 'refresh_token'],
      code_challenge_methods_supported: ['S256'],
      token_endpoint_auth_methods_supported: ['none'],
      client_id_metadata_document_supported: true,
      authorization_response_iss_parameter_supported: true,
    });
  });
});

describe('the sign-in page', () => {
  const open = async (t: Awaited<ReturnType<typeof connectorApp>>, over = {}, headers = {}) =>
    t.on.request(`/oauth/authorize?${new URLSearchParams(t.params(verifier, over))}`, { headers });

  it('says who asks, where it leads and what is sent', async () => {
    const t = await connectorApp();
    const response = await open(t);
    expect(response.status).toBe(200);
    const page = await response.text();
    for (const text of ['Claude', 'claude.ai', 'Read and change', 'Read only', 'Anthropic']) {
      expect(page).toContain(text);
    }
  });

  it('can be read in Arabic', async () => {
    const t = await connectorApp();
    const page = await (await open(t, {}, { 'accept-language': 'ar-IQ,ar;q=0.9,en;q=0.5' })).text();
    expect(page).toContain('dir="rtl"');
    expect(page).toContain('lang="ar"');
    expect(page).not.toContain('Read and change');
  });

  it('is never cached, framed or referred from', async () => {
    const t = await connectorApp();
    const { headers } = await open(t);
    expect(headers.get('cache-control')).toBe('no-store');
    expect(headers.get('referrer-policy')).toBe('no-referrer');
    expect(headers.get('x-content-type-options')).toBe('nosniff');
    const csp = headers.get('content-security-policy')!;
    for (const part of ["default-src 'none'", "frame-ancestors 'none'", "base-uri 'none'", "form-action 'self' https://claude.ai"]) {
      expect(csp).toContain(part);
    }
    expect(csp).not.toContain('unsafe-inline');
    expect(headers.get('access-control-allow-origin')).toBeNull();
  });

  it('escapes what the address carries', async () => {
    const t = await connectorApp();
    const page = await (await open(t, { state: '"><script>alert(1)</script>' })).text();
    expect(page).not.toContain('<script>');
    expect(page).toContain('&lt;script&gt;');
  });

  it('an unknown client or callback gets an error page, never a redirect', async () => {
    const t = await connectorApp();
    for (const over of [
      { client_id: 'https://evil.example/client.json' },
      { client_id: undefined },
      { redirect_uri: 'https://evil.example/callback' },
      { redirect_uri: undefined },
    ]) {
      for (const response of [await open(t, over), await t.approve(t.params(verifier, over))]) {
        expect(response.status).toBe(400);
        expect(response.headers.get('location')).toBeNull();
      }
    }
  });

  it('a parameter given twice gets an error page', async () => {
    const t = await connectorApp();
    const query = new URLSearchParams(t.params(verifier));
    query.append('redirect_uri', 'https://evil.example/callback');
    expect((await t.on.request(`/oauth/authorize?${query}`)).status).toBe(400);
  });

  it('other mistakes go back to the client, on GET and again on POST', async () => {
    const t = await connectorApp();
    for (const [over, error] of [
      [{ response_type: 'token' }, 'unsupported_response_type'],
      [{ code_challenge: undefined }, 'invalid_request'],
      [{ code_challenge: 'short' }, 'invalid_request'],
      [{ code_challenge_method: 'plain' }, 'invalid_request'],
      [{ code_challenge_method: undefined }, 'invalid_request'],
      [{ resource: 'https://other.example/mcp' }, 'invalid_target'],
      [{ scope: 'admin' }, 'invalid_scope'],
    ] as const) {
      for (const response of [await open(t, over), await t.approve(t.params(verifier, over))]) {
        expect(response.status).toBe(303);
        const to = new URL(response.headers.get('location')!);
        expect(to.origin + to.pathname).toBe(claudeCallback);
        expect(to.searchParams.get('error')).toBe(error);
        expect(to.searchParams.get('state')).toBe('state-1');
        expect(to.searchParams.get('iss')).toBe(publicUrl);
        expect(to.searchParams.get('code')).toBeNull();
      }
    }
  });

  it('signing in leads back with a code, the state and the issuer', async () => {
    const t = await connectorApp();
    const response = await t.approve(t.params(verifier));
    expect(response.status).toBe(303);
    expect(response.headers.get('cache-control')).toBe('no-store');
    const to = new URL(response.headers.get('location')!);
    expect(to.origin + to.pathname).toBe(claudeCallback);
    expect(to.searchParams.get('state')).toBe('state-1');
    expect(to.searchParams.get('iss')).toBe(publicUrl);
    expect(to.searchParams.get('code')!.length).toBeGreaterThan(40);
  });

  it('Cancel leads back with access_denied, without a password', async () => {
    const t = await connectorApp();
    const response = await t.form('/oauth/authorize', { ...t.params(verifier), decision: 'deny' });
    expect(new URL(response.headers.get('location')!).searchParams.get('error')).toBe('access_denied');
    expect(await t.rows('oauth_grants', 1)).toEqual([]);
  });

  it('needs a choice between reading and changing', async () => {
    const t = await connectorApp();
    const response = await t.approve(t.params(verifier), { access: '' });
    expect(response.status).toBe(400);
    expect(await t.rows('oauth_grants', 1)).toEqual([]);
  });

  it('a wrong password shows the page again, without the password', async () => {
    const t = await connectorApp();
    for (const who of [{ secret: 'wrong-password' }, { username: 'nobody', secret: 'wrong-password' }]) {
      const response = await t.approve(t.params(verifier), who);
      expect(response.status).toBe(403);
      const page = await response.text();
      expect(page).toContain('Wrong username or password');
      expect(page).not.toContain('wrong-password');
      expect(page).toContain('name="code_challenge"');
    }
  });

  it('keeps the chosen access after a wrong password, and chooses nothing by itself', async () => {
    const t = await connectorApp();
    const chosen = async (access: string) => {
      const page = await (await t.approve(t.params(verifier), { secret: 'wrong', access })).text();
      return [...page.matchAll(/name="access" value="(\w+)"( required)?( checked)?/g)]
        .filter((m) => m[3])
        .map((m) => m[1]);
    };
    expect(await chosen('read')).toEqual(['read']);
    expect(await chosen('write')).toEqual(['write']);
    expect(await chosen('everything')).toEqual([]);
  });

  it('shares the limit of five wrong passwords with the app', async () => {
    const t = await connectorApp();
    const appLogin = () =>
      t.request('POST', '/auth/login', {
        body: { username: 'owner', password: 'wrong', device: { id: 'x', name: 'x', type: 'linux' } },
      });
    for (let i = 0; i < 3; i++) await appLogin();
    for (let i = 0; i < 2; i++) await t.approve(t.params(verifier), { secret: 'wrong' });
    expect((await appLogin()).status).toBe(429);
    const blocked = await t.approve(t.params(verifier));
    expect(blocked.status).toBe(429);
    expect(Number(blocked.headers.get('retry-after'))).toBeGreaterThan(0);
    t.clock.now += 15 * minute;
    expect((await t.approve(t.params(verifier))).status).toBe(303);
  });

  it('tells a paused, removed or encrypted account why, but only with the right password', async () => {
    const t = await connectorApp();
    const id = await t.addAccount('Friend');
    const accounts = new AccountStore(t.db, () => t.clock.now);
    const friend = { username: 'friend' };
    const text = async (options: object) => (await t.approve(t.params(verifier), { ...friend, ...options })).text();
    const refused = async (reason: string) => {
      expect(await text({})).toContain(reason);
      expect(await text({ secret: 'wrong' })).not.toContain(reason);
      expect(await t.rows('oauth_grants', id)).toEqual([]);
    };
    await accounts.setPaused(id, true);
    await refused('paused');
    await accounts.setPaused(id, false);
    await t.db.execute({ sql: "UPDATE accounts SET enc_key_id = 'k', enc_wrapped = '{}' WHERE id = ?", args: [id] });
    await refused('encrypted');
    await t.db.execute({ sql: 'UPDATE accounts SET enc_key_id = NULL WHERE id = ?', args: [id] });
    await accounts.remove(id);
    await refused('removed');
  });

  it('MCP_ACCOUNTS keeps everyone else out', async () => {
    const t = await connectorApp({ accounts: [1] });
    const id = await t.addAccount('Friend');
    const response = await t.approve(t.params(verifier), { username: 'friend' });
    expect(response.status).toBe(403);
    expect(await t.rows('oauth_grants', id)).toEqual([]);
    expect((await t.approve(t.params(verifier))).status).toBe(303);
  });
});

describe('tokens', () => {
  it('a code gives an access token for an hour and a refresh token', async () => {
    const t = await connectorApp();
    const code = t.codeOf(await t.approve(t.params(verifier)));
    const response = await t.exchange(code, verifier);
    expect(response.status).toBe(200);
    expect(response.headers.get('cache-control')).toBe('no-store');
    const body = (await response.json()) as any;
    expect(body).toMatchObject({
      token_type: 'Bearer',
      expires_in: 3600,
      scope: 'tasks:read tasks:write',
    });
    // Only hashes are stored.
    const stored = JSON.stringify([
      await t.rows('oauth_codes', 1),
      await t.rows('oauth_tokens', 1),
    ]);
    for (const secret of [code, body.access_token, body.refresh_token]) {
      expect(stored).not.toContain(secret);
      expect(stored).toContain(hashToken(secret));
    }
  });

  it('"Read only" gives only that', async () => {
    const t = await connectorApp();
    expect((await t.connect('owner', 'read')).scope).toBe('tasks:read');
  });

  it('a client that asked only to read never gets more', async () => {
    const t = await connectorApp();
    const params = t.params(verifier, { scope: 'tasks:read' });
    const body = await (await t.exchange(t.codeOf(await t.approve(params)), verifier)).json();
    expect((body as any).scope).toBe('tasks:read');
  });

  const error = async (response: Response) => [
    response.status,
    ((await response.json()) as any).error,
  ];

  it('a code needs its verifier, client, callback and resource', async () => {
    const t = await connectorApp();
    const code = t.codeOf(await t.approve(t.params(verifier)));
    expect(await error(await t.exchange(code, 'w'.repeat(43)))).toEqual([400, 'invalid_grant']);
    expect(await error(await t.exchange(code, verifier, { client_id: fallbackClientId }))).toEqual([400, 'invalid_grant']);
    expect(await error(await t.exchange(code, verifier, { client_id: 'stranger' }))).toEqual([400, 'invalid_client']);
    expect(await error(await t.exchange(code, verifier, { redirect_uri: 'http://localhost/callback' }))).toEqual([400, 'invalid_grant']);
    expect(await error(await t.exchange(code, verifier, { resource: 'https://other.example/mcp' }))).toEqual([400, 'invalid_target']);
    expect(await error(await t.exchange('made-up', verifier))).toEqual([400, 'invalid_grant']);
    expect((await t.exchange(code, verifier)).status).toBe(200);
  });

  it('a code lasts two minutes', async () => {
    const t = await connectorApp();
    const code = t.codeOf(await t.approve(t.params(verifier)));
    t.clock.now += 2 * minute;
    expect(await error(await t.exchange(code, verifier))).toEqual([400, 'invalid_grant']);
  });

  it('using a code twice ends the connection', async () => {
    const t = await connectorApp();
    const code = t.codeOf(await t.approve(t.params(verifier)));
    const first = (await (await t.exchange(code, verifier)).json()) as any;
    expect(await error(await t.exchange(code, verifier))).toEqual([400, 'invalid_grant']);
    expect(await error(await t.refresh(first.refresh_token))).toEqual([400, 'invalid_grant']);
  });

  it('a refresh token is replaced on every use; a retry within a minute still works', async () => {
    const t = await connectorApp();
    const first = await t.connect();
    const second = (await (await t.refresh(first.refresh_token)).json()) as any;
    expect(second.refresh_token).not.toBe(first.refresh_token);
    expect(second.access_token).not.toBe(first.access_token);
    t.clock.now += minute;
    expect((await t.refresh(first.refresh_token)).status).toBe(200);
    expect((await t.refresh(second.refresh_token)).status).toBe(200);
  });

  it('a refresh token used again later ends the connection', async () => {
    const t = await connectorApp();
    const first = await t.connect();
    const second = (await (await t.refresh(first.refresh_token)).json()) as any;
    t.clock.now += minute + 1;
    expect(await error(await t.refresh(first.refresh_token))).toEqual([400, 'invalid_grant']);
    expect(await error(await t.refresh(second.refresh_token))).toEqual([400, 'invalid_grant']);
  });

  it('a refresh token lasts 90 days, and belongs to one client', async () => {
    const t = await connectorApp();
    const tokens = await t.connect();
    expect(await error(await t.refresh(tokens.refresh_token, { client_id: fallbackClientId }))).toEqual([400, 'invalid_grant']);
    expect(await error(await t.refresh(tokens.access_token))).toEqual([400, 'invalid_grant']);
    expect(await error(await t.refresh(tokens.refresh_token, { resource: 'https://other.example/mcp' }))).toEqual([400, 'invalid_target']);
    t.clock.now += 90 * day;
    expect(await error(await t.refresh(tokens.refresh_token))).toEqual([400, 'invalid_grant']);
  });

  it('a refresh cannot widen what was allowed', async () => {
    const t = await connectorApp();
    const tokens = await t.connect('owner', 'read');
    expect(await error(await t.refresh(tokens.refresh_token, { scope: 'tasks:read tasks:write' }))).toEqual([400, 'invalid_scope']);
  });

  it('a refresh that also names what came later goes on with what was allowed', async () => {
    const t = await connectorApp();
    const tokens = await t.connect();
    const all = 'tasks:read tasks:write lists:read lists:write semesters:read semesters:write';
    const response = await t.refresh(tokens.refresh_token, { scope: all });
    expect(response.status).toBe(200);
    expect(await response.json()).toMatchObject({ scope: 'tasks:read tasks:write' });
  });

  it('a new password, pausing, removing and MCP_ACCOUNTS end refreshing', async () => {
    const t = await connectorApp();
    const id = await t.addAccount('Friend');
    const accounts = new AccountStore(t.db, () => t.clock.now);
    for (const end of [
      async () => accounts.setPassword(id, await hashPassword('another password')),
      () => accounts.setPaused(id, true),
      () => accounts.remove(id),
    ]) {
      await accounts.setPassword(id, await hashPassword(password));
      await accounts.setPaused(id, false);
      const tokens = await t.connect('friend');
      const owner = await t.connect();
      await end();
      expect(await error(await t.refresh(tokens.refresh_token))).toEqual([400, 'invalid_grant']);
      expect((await t.refresh(owner.refresh_token)).status).toBe(200);
    }
  });

  it('restoring a removed person does not bring Claude back', async () => {
    const t = await connectorApp();
    const id = await t.addAccount('Friend');
    const tokens = await t.connect('friend');
    const accounts = new AccountStore(t.db, () => t.clock.now);
    await accounts.remove(id);
    await accounts.restore(id);
    expect(await error(await t.refresh(tokens.refresh_token))).toEqual([400, 'invalid_grant']);
  });

  it('expired codes and tokens are cleaned up, for that account only', async () => {
    const t = await connectorApp();
    const id = await t.addAccount('Friend');
    await t.connect('friend');
    await t.connect();
    t.clock.now += 91 * day;
    await t.connect();
    expect(await t.rows('oauth_grants', 1)).toHaveLength(1);
    expect(await t.rows('oauth_codes', 1)).toHaveLength(1);
    expect(await t.rows('oauth_tokens', 1)).toHaveLength(2);
    expect(await t.rows('oauth_tokens', id)).toHaveLength(2);
  });

  it('a deleted account leaves nothing behind', async () => {
    const t = await connectorApp();
    const id = await t.addAccount('Friend');
    await t.connect('friend');
    const accounts = new AccountStore(t.db, () => t.clock.now);
    await accounts.remove(id);
    t.clock.now += 31 * day;
    await accounts.deleteExpired();
    for (const table of ['oauth_grants', 'oauth_codes', 'oauth_tokens']) {
      expect(await t.rows(table, id), table).toEqual([]);
    }
  });

  it('answers other requests with the OAuth errors', async () => {
    const t = await connectorApp();
    expect(await error(await t.form('/oauth/token', { client_id: claudeClientId, grant_type: 'password' }))).toEqual([400, 'unsupported_grant_type']);
    expect(await error(await t.form('/oauth/token', { client_id: claudeClientId, grant_type: 'refresh_token' }))).toEqual([400, 'invalid_request']);
    expect(await error(await t.form('/oauth/token', {}))).toEqual([400, 'invalid_client']);
    const json = await t.on.request('/oauth/token', {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: '{}',
    });
    expect(await error(json)).toEqual([400, 'invalid_request']);
    const huge = await t.form('/oauth/token', { client_id: 'x'.repeat(70_000) });
    expect(huge.status).toBe(413);
  });
});

describe('disconnecting', () => {
  it('ends every connection of that person, and nobody else\'s', async () => {
    const t = await connectorApp();
    await t.addAccount('Friend');
    const [a, b, other] = [await t.connect(), await t.connect(), await t.connect('friend')];
    expect((await t.on.request('/oauth/disconnect')).status).toBe(200);
    const wrong = await t.form('/oauth/disconnect', { username: 'owner', password: 'wrong' });
    expect(wrong.status).toBe(403);
    expect((await t.refresh(a.refresh_token)).status).toBe(200);
    const done = await t.form('/oauth/disconnect', { username: 'owner', password });
    expect(done.status).toBe(200);
    expect(await done.text()).toContain('no longer');
    for (const { refresh_token } of [a, b]) expect((await t.refresh(refresh_token)).status).toBe(400);
    expect((await t.refresh(other.refresh_token)).status).toBe(200);
  });

  it('counts wrong passwords like a sign-in', async () => {
    const t = await connectorApp();
    for (let i = 0; i < 5; i++) await t.form('/oauth/disconnect', { username: 'owner', password: 'wrong' });
    expect((await t.form('/oauth/disconnect', { username: 'owner', password })).status).toBe(429);
  });
});
