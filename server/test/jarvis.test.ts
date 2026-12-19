import { describe, expect, it } from 'vitest';

import {
  claudeCallback,
  claudeClientId,
  claudeCodeClientId,
  findClient,
  jarvisClientId,
} from '../src/oauth/clients.js';
import { connectorApp, publicUrl } from './mcp-helpers.js';

const verifier = 'v'.repeat(43);
const callback = 'http://127.0.0.1:8750/callback';
const asJarvis = { client_id: jarvisClientId, redirect_uri: callback };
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

/** The whole sign-in, as Jarvis does it. */
async function connectJarvis(t: App, scope = 'tasks:read tasks:write', username = 'owner') {
  const approved = await t.approve(t.params(verifier, { ...asJarvis, scope }), { username });
  return (await (await t.exchange(t.codeOf(approved), verifier, asJarvis)).json()) as Tokens;
}

describe('Jarvis as a client', () => {
  const name = (uri: string, id = jarvisClientId) => findClient(id, uri, false)?.name;

  it('may listen on any port of 127.0.0.1, and nowhere else', () => {
    expect(name(callback)).toBe('Jarvis');
    expect(name('http://127.0.0.1:53211/callback')).toBe('Jarvis');
    for (const uri of [
      'http://localhost:8750/callback',
      'http://127.0.0.1/callback',
      'http://127.0.0.1:99999/callback',
      'https://127.0.0.1:8750/callback',
      'http://127.0.0.1:8750/other',
      'http://127.0.0.1:8750/callback/',
      'http://127.0.0.1:8750/callback?x=1',
      'http://127.0.0.1:8750/callback#x',
      'http://user@127.0.0.1:8750/callback',
      'http://127.0.0.1.evil.example:8750/callback',
      'http://127.0.0.1:8750@evil.example/callback',
      'http://0.0.0.0:8750/callback',
      'http://[::1]:8750/callback',
      claudeCallback,
    ]) {
      expect(name(uri), uri).toBeUndefined();
    }
    expect(name(callback, claudeClientId)).toBeUndefined();
  });
});

describe("Jarvis's sign-in page", () => {
  it('says where the tasks go, and does not speak of Claude', async () => {
    const t = await connectorApp();
    const response = await open(t, asJarvis);
    expect(response.status).toBe(200);
    expect(response.headers.get('content-security-policy')).toContain(
      "form-action 'self' http://127.0.0.1:8750",
    );
    const page = await response.text();
    for (const text of [
      '<strong>Jarvis</strong>',
      '127.0.0.1:8750',
      'is sent to the Jarvis program on this computer, where its AI model runs.',
      'Taskwise cannot check that the program asking is really Jarvis.',
    ]) {
      expect(page).toContain(text);
    }
    expect(page).not.toMatch(/Claude|Anthropic/);
  });

  it('says the same in Arabic', async () => {
    const t = await connectorApp();
    const page = await (await open(t, asJarvis, arabic)).text();
    expect(page).toContain('dir="rtl"');
    expect(page).toContain('يُرسل إلى برنامج Jarvis على هذا الحاسوب');
    expect(page).toContain('لا يستطيع Taskwise التأكد');
    expect(page).not.toMatch(/Claude|Anthropic/);
  });

  it("leaves Claude's page as it was", async () => {
    const t = await connectorApp();
    for (const over of [
      {},
      { client_id: claudeCodeClientId, redirect_uri: 'http://127.0.0.1:8750/callback' },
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
      expect(english + inArabic).not.toContain('Jarvis');
    }
  });

  it('names the right program when the address is wrong, and redirects nowhere', async () => {
    const t = await connectorApp();
    const wrong = { ...asJarvis, redirect_uri: 'http://localhost:8750/callback' };
    for (const [over, text] of [
      [wrong, 'Start again in Jarvis.'],
      [{ client_id: 'stranger' }, 'Start again in Claude.'],
    ] as const) {
      for (const response of [await open(t, over), await t.approve(t.params(verifier, over))]) {
        expect(response.status).toBe(400);
        expect(response.headers.get('location')).toBeNull();
        expect(await response.text()).toContain(text);
      }
    }
  });

  it('keeps speaking of Jarvis after a missing choice or a refused account', async () => {
    const t = await connectorApp({ accounts: [1] });
    const id = await t.addAccount('Friend');
    const fields = t.params(verifier, asJarvis);
    const unchosen = await t.approve(fields, { access: '' });
    expect(await unchosen.text()).toContain('Choose what Jarvis may do.');
    const refused = await t.approve(fields, { username: 'friend' });
    expect(refused.status).toBe(403);
    expect(await refused.text()).toContain('Jarvis is not open to this account yet.');
    expect(await t.rows('oauth_grants', id)).toEqual([]);
    await t.db.execute("UPDATE accounts SET enc_key_id = 'k', enc_wrapped = '{}' WHERE id = 1");
    const encrypted = await (await t.approve(fields)).text();
    expect(encrypted).toContain('Never give your encryption key to Jarvis.');
  });
});

describe("Jarvis's tokens", () => {
  it('signs in, calls a tool without initialize or Origin, and refreshes', async () => {
    const t = await connectorApp();
    const approved = await t.approve(t.params(verifier, asJarvis));
    expect(approved.status).toBe(303);
    const to = new URL(approved.headers.get('location')!);
    expect(to.origin + to.pathname).toBe(callback);
    expect(to.searchParams.get('state')).toBe('state-1');
    expect(to.searchParams.get('iss')).toBe(publicUrl);
    const response = await t.exchange(t.codeOf(approved), verifier, asJarvis);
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

    const refreshed = await t.refresh(tokens.refresh_token, { client_id: jarvisClientId });
    expect(refreshed.status).toBe(200);
  });

  it('asking only to read gives the four tools that change nothing', async () => {
    const t = await connectorApp();
    const tokens = await connectJarvis(t, 'tasks:read');
    expect(tokens.scope).toBe('tasks:read');
    const listed = await (await t.rpc(tokens.access_token, 'tools/list')).json();
    expect((listed as { result: { tools: unknown[] } }).result.tools).toHaveLength(4);
  });

  it('belong to Jarvis and to the port it signed in with', async () => {
    const t = await connectorApp();
    const code = t.codeOf(await t.approve(t.params(verifier, asJarvis)));
    const exchange = (over: Record<string, string>) =>
      t.exchange(code, verifier, { ...asJarvis, ...over });
    const otherPort = { redirect_uri: 'http://127.0.0.1:8751/callback' };
    expect(await errorOf(await exchange(otherPort))).toEqual([400, 'invalid_grant']);
    expect(await errorOf(await exchange({ client_id: claudeClientId }))).toEqual([400, 'invalid_grant']);
    const tokens = (await (await exchange({})).json()) as Tokens;
    expect(await errorOf(await t.refresh(tokens.refresh_token))).toEqual([400, 'invalid_grant']);
  });
});
