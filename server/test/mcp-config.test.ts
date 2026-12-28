import { createClient } from '@libsql/client';
import { describe, expect, it } from 'vitest';

import { configFromEnv } from '../src/config.js';
import { Database } from '../src/db/client.js';
import { migrate, migrations } from '../src/db/migrations.js';
import { NoopScheduler } from '../src/push/due.js';
import { appFromConfig } from '../src/wiring.js';
import { testApp } from './helpers.js';

const mcpOf = (env: Record<string, string>) => configFromEnv(env).mcp;

describe('the connector switch', () => {
  it('is off without MCP_PUBLIC_URL', () => {
    expect(mcpOf({})).toBeUndefined();
    expect(mcpOf({ MCP_PUBLIC_URL: ' ', MCP_ACCOUNTS: '1' })).toBeUndefined();
  });

  it('takes the origin of an https address', () => {
    expect(mcpOf({ MCP_PUBLIC_URL: 'https://tasks.example.com/' })).toEqual({
      publicUrl: 'https://tasks.example.com',
    });
  });

  it('takes plain http only for this computer', () => {
    expect(mcpOf({ MCP_PUBLIC_URL: 'http://localhost:8787' })?.publicUrl).toBe('http://localhost:8787');
    expect(mcpOf({ MCP_PUBLIC_URL: 'http://127.0.0.1:8787' })?.publicUrl).toBe('http://127.0.0.1:8787');
    expect(mcpOf({ MCP_PUBLIC_URL: 'http://tasks.example.com' })).toBeUndefined();
  });

  it('stays off when the address is not just an origin', () => {
    for (const url of ['nonsense', 'https://tasks.example.com/mcp', 'https://a:b@tasks.example.com', 'ftp://x']) {
      expect(mcpOf({ MCP_PUBLIC_URL: url }), url).toBeUndefined();
    }
  });

  it('reads MCP_ACCOUNTS, and lets nobody in when it makes no sense', () => {
    const accounts = (value: string) =>
      mcpOf({ MCP_PUBLIC_URL: 'https://tasks.example.com', MCP_ACCOUNTS: value })?.accounts;
    expect(accounts('1')).toEqual([1]);
    expect(accounts('1, 4')).toEqual([1, 4]);
    expect(accounts('')).toBeUndefined();
    expect(accounts('owner')).toEqual([]);
  });

  it('reaches the app', () => {
    const app = (env: Record<string, string>) =>
      appFromConfig(configFromEnv(env), Database.fromUrl(':memory:'), new NoopScheduler());
    expect(app({}).mcp).toBeUndefined();
    expect(app({ MCP_PUBLIC_URL: 'https://tasks.example.com', MCP_ACCOUNTS: '1' }).mcp).toEqual({
      publicUrl: 'https://tasks.example.com',
      accounts: [1],
    });
  });

  it('off: the new addresses answer exactly as any unknown one', async () => {
    const { app } = await testApp();
    const answer = async (method: string, path: string) => {
      const response = await app.request(path, { method });
      return { status: response.status, headers: [...response.headers], body: await response.text() };
    };
    for (const method of ['GET', 'POST', 'DELETE', 'OPTIONS']) {
      const unknown = await answer(method, '/nope');
      for (const path of [
        '/mcp',
        '/oauth/authorize',
        '/oauth/token',
        '/oauth/disconnect',
        '/.well-known/oauth-authorization-server',
        '/.well-known/oauth-protected-resource',
        '/.well-known/oauth-protected-resource/mcp',
      ]) {
        expect(await answer(method, path), `${method} ${path}`).toEqual(unknown);
      }
    }
  });
});

it('migration 12 only adds tables: every table from before keeps its form and rows', async () => {
  const db = createClient({ url: ':memory:' });
  await db.execute(
    'CREATE TABLE schema_migrations (version INTEGER PRIMARY KEY, applied_at INTEGER NOT NULL)',
  );
  const before = migrations.slice(0, 11);
  await db.batch(
    [
      ...before.flat(),
      ...before.map((_, i) => `INSERT INTO schema_migrations VALUES (${i + 1}, 0)`),
      `INSERT INTO accounts (id, username, username_key, password_hash, created_at)
       VALUES (1, 'Owner', 'owner', 'h', 5)`,
      `INSERT INTO records (account_id, type, id, seq, updated_at, deleted, updated_by_device, data)
       VALUES (1, 'task', 't1', 3, 10, 0, 'pc', '{}')`,
    ],
    'write',
  );
  const snapshot = async () => {
    const schema = await db.execute(
      "SELECT name, sql FROM sqlite_schema WHERE tbl_name NOT LIKE 'oauth_%' AND tbl_name <> 'device_links' ORDER BY name",
    );
    const accounts = await db.execute('SELECT * FROM accounts');
    const records = await db.execute('SELECT * FROM records');
    return [schema, accounts, records].map((r) => r.rows.map((row) => ({ ...row })));
  };
  const old = await snapshot();
  await migrate(db);
  expect(await snapshot()).toEqual(old);
  const added = await db.execute(
    "SELECT name FROM sqlite_schema WHERE type = 'table' AND name LIKE 'oauth_%' ORDER BY name",
  );
  expect(added.rows.map((r) => r['name'])).toEqual(['oauth_codes', 'oauth_grants', 'oauth_tokens']);
});
