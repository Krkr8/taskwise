import { describe, expect, it } from 'vitest';

import {
  claudeCallback,
  claudeClientId,
  claudeCodeClientId,
  fallbackClientId,
  findClient,
  localAiClientId,
} from '../src/oauth/clients.js';
import { password } from './helpers.js';
import { connectorApp, publicUrl } from './mcp-helpers.js';

const verifier = 'v'.repeat(43);
const callback = 'http://127.0.0.1:8765/callback';
const asLocalAi = { client_id: localAiClientId, redirect_uri: callback };
const arabic = { 'accept-language': 'ar-IQ,ar;q=0.9,en;q=0.5' };

type App = Awaited<ReturnType<typeof connectorApp>>;
interface Tokens {
  access_token: string;
  refresh_token: string;
  scope: string;
}

const open = (t: App, over: Record<string, string | undefined> = {}, headers = {}) =>
  t.on.request(`/oauth/authorize?${new URLSearchParams(t.params(verifier, over))}`, { headers });

const errorOf = async (response: Response) => [
  response.status,
  ((await response.json()) as { error: string }).error,
];

/** The whole sign-in, as a local AI does it. */
async function connectLocalAi(t: App, scope = 'tasks:read tasks:write', username = 'owner') {
  const approved = await t.approve(t.params(verifier, { ...asLocalAi, scope }), { username });
  return (await (await t.exchange(t.codeOf(approved), verifier, asLocalAi)).json()) as Tokens;
}

describe('A local AI as a client', () => {
  const name = (uri: string, id = localAiClientId) => findClient(id, uri, false)?.name;

  it('may listen on any port of 127.0.0.1, and nowhere else', () => {
    expect(name(callback)).toBe('Local AI');
    expect(name('http://127.0.0.1:53211/callback')).toBe('Local AI');
    for (const uri of [
      'http://localhost:8765/callback',
      'http://127.0.0.1/callback',
      'http://127.0.0.1:99999/callback',
      'https://127.0.0.1:8765/callback',
      'http://127.0.0.1:8765/other',
      'http://127.0.0.1:8765/callback/',
      'http://127.0.0.1:8765/callback?x=1',
      'http://127.0.0.1:8765/callback#x',
      'http://user@127.0.0.1:8765/callback',
      'http://127.0.0.1.evil.example:8765/callback',
      'http://127.0.0.1:8765@evil.example/callback',
      'http://0.0.0.0:8765/callback',
      'http://[::1]:8765/callback',
      claudeCallback,
    ]) {
      expect(name(uri), uri).toBeUndefined();
    }
    expect(name(callback, claudeClientId)).toBeUndefined();
  });
});

describe("The local AI's sign-in page", () => {
  it('says where the tasks go, and does not speak of Claude', async () => {
    const t = await connectorApp();
    const response = await open(t, asLocalAi);
    expect(response.status).toBe(200);
    expect(response.headers.get('content-security-policy')).toContain(
      "form-action 'self' http://127.0.0.1:8765",
    );
    const page = await response.text();
    for (const text of [
      '<strong>Local AI</strong>',
      '127.0.0.1:8765',
      'is sent to the local AI program on this computer, where its model runs.',
      'Taskwise cannot check which program is really asking.',
    ]) {
      expect(page).toContain(text);
    }
    expect(page).not.toMatch(/Claude|Anthropic/);
  });

  it('says the same in Arabic', async () => {
    const t = await connectorApp();
    const page = await (await open(t, asLocalAi, arabic)).text();
    expect(page).toContain('dir="rtl"');
    expect(page).toContain('<strong>ذكاء اصطناعي محلي</strong>');
    expect(page).toContain('يُرسل إلى برنامج الذكاء الاصطناعي المحلي على هذا الحاسوب');
    expect(page).toContain('لا يستطيع Taskwise التأكد');
    expect(page).not.toMatch(/Claude|Anthropic/);
  });

  it("leaves Claude's page as it was", async () => {
    const t = await connectorApp();
    for (const over of [
      {},
      { client_id: claudeCodeClientId, redirect_uri: 'http://127.0.0.1:8765/callback' },
    ]) {
      const english = await (await open(t, over)).text();
      expect(english).toContain(
        'What it reads (titles, notes, dates, categories, tags) is sent to Anthropic, which runs Claude.',
      );
      expect(english).toContain('Sign in only if you started this yourself, in Claude.');
      const inArabic = await (await open(t, over, arabic)).text();
      expect(inArabic).toContain(
        'ما يقرؤه (العناوين والملاحظات والتواريخ والفئات والوسوم) يُرسل إلى Anthropic، الشركة المشغّلة لـ Claude.',
      );
      expect(inArabic).toContain('سجّل الدخول فقط إذا بدأت هذا بنفسك من Claude.');
      expect(english + inArabic).not.toMatch(/local AI|المحلي/i);
    }
  });

  it('names the right program when the address is wrong, and redirects nowhere', async () => {
    const t = await connectorApp();
    const wrong = { ...asLocalAi, redirect_uri: 'http://localhost:8765/callback' };
    for (const [over, text] of [
      [wrong, 'Start again in the local AI program.'],
      [{ client_id: 'stranger' }, 'Start again in Claude.'],
    ] as const) {
      for (const response of [await open(t, over), await t.approve(t.params(verifier, over))]) {
        expect(response.status).toBe(400);
        expect(response.headers.get('location')).toBeNull();
        expect(await response.text()).toContain(text);
      }
    }
  });

  it('keeps speaking of the local AI after a missing choice or a refused account', async () => {
    const t = await connectorApp({ accounts: [1] });
    const id = await t.addAccount('Friend');
    const fields = t.params(verifier, asLocalAi);
    const unchosen = await t.approve(fields, { access: '' });
    expect(await unchosen.text()).toContain('Choose what the local AI may do.');
    const refused = await t.approve(fields, { username: 'friend' });
    expect(refused.status).toBe(403);
    expect(await refused.text()).toContain('The local AI is not open to this account yet.');
    expect(await t.rows('oauth_grants', id)).toEqual([]);
    await t.db.execute("UPDATE accounts SET enc_key_id = 'k', enc_wrapped = '{}' WHERE id = 1");
    const encrypted = await (await t.approve(fields)).text();
    expect(encrypted).toContain('Never give it your encryption key.');
  });
});

describe("The local AI's tokens", () => {
  it('signs in, calls a tool without initialize or Origin, and refreshes', async () => {
    const t = await connectorApp();
    const approved = await t.approve(t.params(verifier, asLocalAi));
    expect(approved.status).toBe(303);
    const to = new URL(approved.headers.get('location')!);
    expect(to.origin + to.pathname).toBe(callback);
    expect(to.searchParams.get('state')).toBe('state-1');
    expect(to.searchParams.get('iss')).toBe(publicUrl);
    const response = await t.exchange(t.codeOf(approved), verifier, asLocalAi);
    expect(response.status).toBe(200);
    const tokens = (await response.json()) as Tokens;
    expect(tokens.scope).toBe('tasks:read tasks:write');

    const called = await t.rpc(tokens.access_token, 'tools/call', {
      name: 'list_tasks',
      arguments: { due: 'today', limit: 20 },
    });
    expect(called.status).toBe(200);
    expect(called.headers.get('content-type')).toContain('application/json');
    const body = (await called.json()) as { result: { content: { text: string }[] } };
    expect(JSON.parse(body.result.content[0]!.text)).toMatchObject({ total: 0, tasks: [] });

    const refreshed = await t.refresh(tokens.refresh_token, { client_id: localAiClientId });
    expect(refreshed.status).toBe(200);
  });

  it('asking only to read gives the four tools that change nothing', async () => {
    const t = await connectorApp();
    const tokens = await connectLocalAi(t, 'tasks:read');
    expect(tokens.scope).toBe('tasks:read');
    const listed = await (await t.rpc(tokens.access_token, 'tools/list')).json();
    expect((listed as { result: { tools: unknown[] } }).result.tools).toHaveLength(4);
  });

  it('belong to the local AI and to the port it signed in with', async () => {
    const t = await connectorApp();
    const code = t.codeOf(await t.approve(t.params(verifier, asLocalAi)));
    const exchange = (over: Record<string, string>) =>
      t.exchange(code, verifier, { ...asLocalAi, ...over });
    const otherPort = { redirect_uri: 'http://127.0.0.1:8766/callback' };
    expect(await errorOf(await exchange(otherPort))).toEqual([400, 'invalid_grant']);
    expect(await errorOf(await exchange({ client_id: claudeClientId }))).toEqual([400, 'invalid_grant']);
    const tokens = (await (await exchange({})).json()) as Tokens;
    expect(await errorOf(await t.refresh(tokens.refresh_token))).toEqual([400, 'invalid_grant']);
  });
});

describe('disconnecting one assistant', () => {
  const disconnect = (t: App, fields: Record<string, string>) =>
    t.form('/oauth/disconnect', { username: 'owner', password, ...fields });

  /** Claude, Claude by its fallback id, and the local AI, each with a way to see if it still works. */
  async function connectAll(t: App) {
    const claude = await t.connect();
    const fallback = { client_id: fallbackClientId };
    const approved = await t.approve(t.params(verifier, fallback));
    const byHand = (await (
      await t.exchange(t.codeOf(approved), verifier, fallback)
    ).json()) as Tokens;
    const localAi = await connectLocalAi(t);
    const works = async (tokens: Tokens, clientId: string) => {
      const call = (await t.rpc(tokens.access_token, 'tools/list')).status;
      const refresh = (await t.refresh(tokens.refresh_token, { client_id: clientId })).status;
      expect([[200, 200], [401, 400]]).toContainEqual([call, refresh]);
      return call === 200;
    };
    return async () => ({
      claude: await works(claude, claudeClientId),
      byHand: await works(byHand, fallbackClientId),
      localAi: await works(localAi, localAiClientId),
    });
  }

  it.each([
    ['localAi', { claude: true, byHand: true, localAi: false }, 'The local AI can no longer use your tasks.'],
    ['claude', { claude: false, byHand: false, localAi: true }, 'Claude can no longer use your tasks.'],
    ['all', { claude: false, byHand: false, localAi: false }, 'Claude and the local AI can no longer'],
  ])('%s: only what was chosen, at once', async (app, left, text) => {
    const t = await connectorApp();
    const working = await connectAll(t);
    const done = await disconnect(t, { app });
    expect(done.status).toBe(200);
    expect(await done.text()).toContain(text);
    expect(await working()).toEqual(left);
  });

  it('a page from before there was a choice ends everything', async () => {
    const t = await connectorApp();
    const working = await connectAll(t);
    expect((await disconnect(t, {})).status).toBe(200);
    expect(await working()).toEqual({ claude: false, byHand: false, localAi: false });
  });

  it('an unknown choice or a wrong password ends nothing', async () => {
    const t = await connectorApp();
    const working = await connectAll(t);
    for (const app of ['other', '', 'toString']) {
      const response = await disconnect(t, { app });
      expect(response.status, app).toBe(400);
      expect(await response.text()).toContain('role="alert">Which assistant?');
    }
    expect((await disconnect(t, { app: 'localAi', password: 'wrong' })).status).toBe(403);
    expect(await working()).toEqual({ claude: true, byHand: true, localAi: true });
  });

  it("leaves other people's connections alone", async () => {
    const t = await connectorApp();
    await t.addAccount('Friend');
    const friend = await connectLocalAi(t, 'tasks:read', 'friend');
    await disconnect(t, { app: 'localAi' });
    expect((await t.rpc(friend.access_token, 'tools/list')).status).toBe(200);
  });

  it('also ends a sign-in that was not finished yet', async () => {
    const t = await connectorApp();
    const code = t.codeOf(await t.approve(t.params(verifier, asLocalAi)));
    await disconnect(t, { app: 'localAi' });
    expect(await errorOf(await t.exchange(code, verifier, asLocalAi))).toEqual([400, 'invalid_grant']);
  });

  it('asks which one, choosing nothing by itself', async () => {
    const t = await connectorApp();
    const choices = (page: string) =>
      [...page.matchAll(/name="app" value="(\w+)" required( checked)?/g)].map((m) => [m[1], !!m[2]]);
    const english = await (await t.on.request('/oauth/disconnect')).text();
    expect(choices(english)).toEqual([['claude', false], ['localAi', false], ['all', false]]);
    expect(english).toContain('Which assistant?');
    const inArabic = await (await t.on.request('/oauth/disconnect', { headers: arabic })).text();
    expect(choices(inArabic)).toHaveLength(3);
    expect(inArabic).toContain('أي مساعد؟');
    const again = await (await disconnect(t, { app: 'localAi', password: 'wrong' })).text();
    expect(choices(again)).toEqual([['claude', false], ['localAi', true], ['all', false]]);
  });
});
