import { createHash, randomBytes } from 'node:crypto';

import { createApp } from '../src/api.js';
import type { McpDeps, PushDeps } from '../src/context.js';
import { claudeCallback, claudeClientId } from '../src/oauth/clients.js';
import { password, testApp } from './helpers.js';

export const publicUrl = 'https://tasks.example.com';
export const resource = `${publicUrl}/mcp`;

export const challengeOf = (verifier: string) =>
  createHash('sha256').update(verifier).digest('base64url');

/** The usual test app (`t.request` goes to it, connector off) and, on the same database, one with the connector on. */
export async function connectorApp(mcp: Partial<McpDeps> = {}, push?: PushDeps) {
  const t = await testApp(undefined, push ? { push } : {});
  await t.setup();
  const on = createApp({
    db: async () => t.db,
    setupSecret: undefined,
    cronSecret: undefined,
    now: () => t.clock.now,
    mcp: { publicUrl, ...mcp },
    ...(push ? { push } : {}),
  });

  const form = (path: string, fields: Record<string, string>) =>
    on.request(path, {
      method: 'POST',
      headers: { 'content-type': 'application/x-www-form-urlencoded' },
      body: new URLSearchParams(fields).toString(),
    });

  /** What Claude sends to /oauth/authorize; [over] replaces parts, undefined leaves one out. */
  const params = (verifier: string, over: Record<string, string | undefined> = {}) => {
    const all: Record<string, string | undefined> = {
      response_type: 'code',
      client_id: claudeClientId,
      redirect_uri: claudeCallback,
      code_challenge: challengeOf(verifier),
      code_challenge_method: 'S256',
      state: 'state-1',
      scope: 'tasks:read tasks:write lists:read lists:write semesters:read semesters:write',
      resource,
      ...over,
    };
    return Object.fromEntries(
      Object.entries(all).filter((e): e is [string, string] => e[1] !== undefined),
    );
  };

  /** Signs in on the consent page; [more] ticks the box for what isn't tasks. */
  const approve = (
    fields: Record<string, string>,
    { username = 'owner', secret = password, access = 'write', more = false } = {},
  ) =>
    form('/oauth/authorize', {
      ...fields,
      username,
      password: secret,
      access,
      ...(more ? { more: 'yes' } : {}),
    });

  const codeOf = (response: Response) =>
    new URL(response.headers.get('location')!).searchParams.get('code')!;

  const exchange = (code: string, verifier: string, over: Record<string, string> = {}) =>
    form('/oauth/token', {
      grant_type: 'authorization_code',
      code,
      code_verifier: verifier,
      client_id: claudeClientId,
      redirect_uri: claudeCallback,
      resource,
      ...over,
    });

  const refresh = (refreshToken: string, over: Record<string, string> = {}) =>
    form('/oauth/token', {
      grant_type: 'refresh_token',
      refresh_token: refreshToken,
      client_id: claudeClientId,
      resource,
      ...over,
    });

  /** The whole sign-in, as Claude does it. */
  const connect = async (username = 'owner', access = 'write', more = false) => {
    const verifier = randomBytes(32).toString('base64url');
    const approved = await approve(params(verifier), { username, access, more });
    const response = await exchange(codeOf(approved), verifier);
    return (await response.json()) as {
      access_token: string;
      refresh_token: string;
      scope: string;
    };
  };

  /** One JSON-RPC message to /mcp. */
  const rpc = (
    token: string | undefined,
    method: string,
    rpcParams: object = {},
    headers: Record<string, string> = {},
  ) =>
    on.request('/mcp', {
      method: 'POST',
      headers: {
        'content-type': 'application/json',
        accept: 'application/json, text/event-stream',
        'mcp-protocol-version': '2025-11-25',
        ...(token ? { authorization: `Bearer ${token}` } : {}),
        ...headers,
      },
      body: JSON.stringify({ jsonrpc: '2.0', id: 1, method, params: rpcParams }),
    });

  /** Calls a tool; the parsed answer, or what went wrong as `error`. */
  const call = async (token: string, name: string, args: object = {}): Promise<any> => {
    const response = await rpc(token, 'tools/call', { name, arguments: args });
    const body = (await response.json()) as any;
    if (!body.result) return { error: body.error?.message ?? `HTTP ${response.status}` };
    const text = body.result.content[0].text as string;
    return body.result.isError ? { error: text } : JSON.parse(text);
  };

  /** A plain row per record, so tests can compare an account before and after. */
  const rows = async (table: string, accountId: number) =>
    (
      await t.db.execute({
        sql: `SELECT * FROM ${table} WHERE account_id = ? ORDER BY 1, 2, 3`,
        args: [accountId],
      })
    ).rows.map((r) => ({ ...r }));

  return { ...t, on, form, params, approve, codeOf, exchange, refresh, connect, rpc, call, rows };
}
