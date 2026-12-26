import { createClient } from '@libsql/client';
import { describe, expect, it } from 'vitest';

import { configFromEnv } from '../src/config.js';
import { createApp } from '../src/api.js';
import { hashPassword } from '../src/auth/password.js';
import { hashToken } from '../src/auth/tokens.js';
import { migrate, migrations } from '../src/db/migrations.js';

describe('migrations', () => {
  it('apply once, and running them again changes nothing', async () => {
    const db = createClient({ url: ':memory:' });
    await migrate(db);
    await migrate(db);
    const versions = await db.execute('SELECT version FROM schema_migrations');
    expect(versions.rows.map((r) => Number(r['version']))).toEqual(
      migrations.map((_, i) => i + 1),
    );
  });

  it('survive two instances migrating at once', async () => {
    const dir = await import('node:fs/promises').then((fs) =>
      fs.mkdtemp(`${(process.env['TMPDIR'] ?? '/tmp')}/taskwise-`),
    );
    const url = `file:${dir}/race.db`;
    await Promise.all([
      migrate(createClient({ url })),
      migrate(createClient({ url })),
    ]);
    const db = createClient({ url });
    const versions = await db.execute('SELECT COUNT(*) AS n FROM schema_migrations');
    expect(Number(versions.rows[0]?.['n'])).toBe(migrations.length);
  });

  it('upgrade a version 2 database: devices gain a time zone, push tables appear', async () => {
    const db = createClient({ url: ':memory:' });
    await db.execute(
      'CREATE TABLE schema_migrations (version INTEGER PRIMARY KEY, applied_at INTEGER NOT NULL)',
    );
    await db.batch(
      [...migrations[0]!, ...migrations[1]!, 'INSERT INTO schema_migrations VALUES (1, 0), (2, 0)'],
      'write',
    );
    await db.execute(`INSERT INTO devices (id, name, type, token_hash, created_at, updated_at, is_main)
      VALUES ('phone', 'iPhone', 'ios', 'h1', 1, 1, 1)`);
    await migrate(db);
    const device = await db.execute('SELECT id, time_zone, is_main FROM devices');
    expect(device.rows.map((r) => ({ ...r }))).toEqual([
      { id: 'phone', time_zone: null, is_main: 1 },
    ]);
    await db.execute(`INSERT INTO push_subscriptions (endpoint, account_id, device_id, p256dh, auth, created_at)
      VALUES ('https://push.example.com/x', 1, 'phone', 'k', 'a', 1)`);
    await db.execute(`INSERT INTO push_items (account_id, device_id, key, fire_at, task_id, title, body)
      VALUES (1, 'phone', '1', 2, 't', 'x', 'y')`);
    const item = await db.execute('SELECT queued_at, sent_at FROM push_items');
    expect(item.rows.map((r) => ({ ...r }))).toEqual([{ queued_at: null, sent_at: null }]);
  });

  it('upgrade a version 7 database: encryption is off, and every row stays', async () => {
    const db = createClient({ url: ':memory:' });
    await db.execute(
      'CREATE TABLE schema_migrations (version INTEGER PRIMARY KEY, applied_at INTEGER NOT NULL)',
    );
    await db.batch(
      [
        ...migrations.slice(0, 7).flat(),
        `INSERT INTO schema_migrations VALUES ${[1, 2, 3, 4, 5, 6, 7].map((v) => `(${v}, 0)`).join(', ')}`,
        `INSERT INTO accounts (id, username, username_key, password_hash, created_at, purged_seq)
         VALUES (1, 'Owner', 'owner', 'h', 5, 2), (4, 'Sam', 'sam', 'h2', 6, 0)`,
        `INSERT INTO records (account_id, type, id, seq, updated_at, deleted, updated_by_device, data)
         VALUES (4, 'task', 't1', 3, 10, 0, 'pc', '{}')`,
      ],
      'write',
    );
    const before = (await db.execute('SELECT * FROM accounts ORDER BY id')).rows.map((r) => ({ ...r }));
    await migrate(db);
    const after = (await db.execute('SELECT * FROM accounts ORDER BY id')).rows.map((r) => ({ ...r }));
    expect(after).toEqual(
      before.map((r) => ({ ...r, enc_key_id: null, enc_wrapped: null, enc_resets: 0 })),
    );
    expect((await db.execute('SELECT * FROM records')).rows).toHaveLength(1);
  });

  it('upgrade a version 8 database: nobody has started over yet, and every row stays', async () => {
    const db = createClient({ url: ':memory:' });
    await db.execute(
      'CREATE TABLE schema_migrations (version INTEGER PRIMARY KEY, applied_at INTEGER NOT NULL)',
    );
    await db.batch(
      [
        ...migrations.slice(0, 8).flat(),
        `INSERT INTO schema_migrations VALUES ${[1, 2, 3, 4, 5, 6, 7, 8].map((v) => `(${v}, 0)`).join(', ')}`,
        `INSERT INTO accounts (id, username, username_key, password_hash, created_at, purged_seq, enc_key_id, enc_wrapped)
         VALUES (1, 'Owner', 'owner', 'h', 5, 2, NULL, NULL), (4, 'Sam', 'sam', 'h2', 6, 0, 'k', '{}')`,
        `INSERT INTO records (account_id, type, id, seq, updated_at, deleted, updated_by_device, data)
         VALUES (4, 'task', 't1', 3, 10, 0, 'pc', '{"enc":"1.k.AA=="}')`,
      ],
      'write',
    );
    const before = (await db.execute('SELECT * FROM accounts ORDER BY id')).rows.map((r) => ({ ...r }));
    await migrate(db);
    const after = (await db.execute('SELECT * FROM accounts ORDER BY id')).rows.map((r) => ({ ...r }));
    expect(after).toEqual(before.map((r) => ({ ...r, enc_resets: 0 })));
    expect((await db.execute('SELECT * FROM records')).rows).toHaveLength(1);
  });

  it('upgrade a version 12 database: links for devices get a table, and nothing else changes', async () => {
    const db = createClient({ url: ':memory:' });
    await db.execute(
      'CREATE TABLE schema_migrations (version INTEGER PRIMARY KEY, applied_at INTEGER NOT NULL)',
    );
    await db.batch(
      [
        ...migrations.slice(0, 12).flat(),
        `INSERT INTO schema_migrations VALUES ${Array.from({ length: 12 }, (_, i) => `(${i + 1}, 0)`).join(', ')}`,
        `INSERT INTO accounts (id, username, username_key, password_hash, created_at, purged_seq)
         VALUES (1, 'Owner', 'owner', 'h', 5, 2), (4, 'Sam', 'sam', 'h2', 6, 0)`,
        `INSERT INTO devices (account_id, id, name, type, token_hash, created_at, updated_at, is_main)
         VALUES (1, 'pc', 'PC', 'linux', 'h1', 1, 1, 1)`,
        `INSERT INTO records (account_id, type, id, seq, updated_at, deleted, updated_by_device, data)
         VALUES (4, 'task', 't1', 3, 10, 0, 'pc', '{}')`,
      ],
      'write',
    );
    const content = async () => {
      const tables = (await db.execute(
        `SELECT name, sql FROM sqlite_master
         WHERE type = 'table' AND name NOT IN ('schema_migrations', 'sqlite_sequence') ORDER BY name`,
      )).rows;
      const out: Record<string, unknown> = {};
      for (const { name, sql } of tables) {
        const { rows } = await db.execute(`SELECT * FROM ${String(name)}`);
        out[String(name)] = { sql, rows: rows.map((r) => ({ ...r })) };
      }
      return out;
    };
    const before = await content();
    await migrate(db);
    const { device_links: links, ...after } = await content();
    expect(after).toEqual(before);
    expect(links).toMatchObject({ rows: [] });
  });

  it('upgrade a version 4 database: everything becomes the owner\'s, and keeps working', async () => {
    const db = createClient({ url: ':memory:' });
    await db.execute(
      'CREATE TABLE schema_migrations (version INTEGER PRIMARY KEY, applied_at INTEGER NOT NULL)',
    );
    await db.batch(
      [
        ...migrations.slice(0, 4).flat(),
        'INSERT INTO schema_migrations VALUES (1, 0), (2, 0), (3, 0), (4, 0)',
      ],
      'write',
    );
    await db.execute({
      sql: "INSERT INTO account (id, username, password_hash, created_at) VALUES (1, 'Owner', ?, 5)",
      args: [await hashPassword('a long password')],
    });
    await db.execute({
      sql: `INSERT INTO devices (id, name, type, token_hash, created_at, updated_at, last_seen_at,
              revoked_at, is_main, time_zone, all_day_minutes)
            VALUES ('pc', 'PC', 'linux', ?, 1, 2, 3, NULL, 1, 'Asia/Baghdad', NULL),
                   ('web', 'Browser', 'web', 'h2', 1, 2, 3, NULL, 0, NULL, 480)`,
      args: [hashToken('tw_old')],
    });
    await db.batch(
      [
        `INSERT INTO records (type, id, seq, updated_at, deleted, updated_by_device, data)
         VALUES ('task', 't1', 3, 10, 0, 'pc', '{"id":"t1","updatedAt":"2026-01-01T00:00:00.000Z","deleted":false}'),
                ('setting', 'week_start', 7, 11, 0, 'pc', '{"id":"week_start"}')`,
        "UPDATE meta SET value = 7 WHERE key = 'seq'",
        "UPDATE meta SET value = 2 WHERE key = 'purged_seq'",
        `INSERT INTO push_subscriptions (endpoint, device_id, p256dh, auth, created_at)
         VALUES ('https://push.example.com/x', 'web', 'k', 'a', 1)`,
        `INSERT INTO push_items (device_id, key, fire_at, task_id, title, body, queued_at, sent_at)
         VALUES ('web', '1', 2, 't1', 'x', 'y', 5, NULL)`,
        "INSERT INTO backups (id, created_at, data) VALUES (41, 1, '{}')",
      ],
      'write',
    );

    await migrate(db);
    const rows = async (sql: string) => (await db.execute(sql)).rows.map((r) => ({ ...r }));
    expect(await rows('SELECT id, username, username_key, created_at, paused_at, removed_at, purged_seq FROM accounts')).toEqual([
      { id: 1, username: 'Owner', username_key: 'owner', created_at: 5, paused_at: null, removed_at: null, purged_seq: 2 },
    ]);
    expect(await rows('SELECT * FROM devices ORDER BY id')).toEqual([
      { account_id: 1, id: 'pc', name: 'PC', type: 'linux', token_hash: hashToken('tw_old'), created_at: 1, updated_at: 2, last_seen_at: 3, revoked_at: null, is_main: 1, time_zone: 'Asia/Baghdad', all_day_minutes: null },
      { account_id: 1, id: 'web', name: 'Browser', type: 'web', token_hash: 'h2', created_at: 1, updated_at: 2, last_seen_at: 3, revoked_at: null, is_main: 0, time_zone: null, all_day_minutes: 480 },
    ]);
    expect(await rows('SELECT account_id, type, id, seq, updated_at, deleted, updated_by_device FROM records ORDER BY seq')).toEqual([
      { account_id: 1, type: 'task', id: 't1', seq: 3, updated_at: 10, deleted: 0, updated_by_device: 'pc' },
      { account_id: 1, type: 'setting', id: 'week_start', seq: 7, updated_at: 11, deleted: 0, updated_by_device: 'pc' },
    ]);
    expect(await rows('SELECT account_id, device_id FROM push_subscriptions')).toEqual([
      { account_id: 1, device_id: 'web' },
    ]);
    expect(await rows('SELECT account_id, device_id, key, queued_at FROM push_items')).toEqual([
      { account_id: 1, device_id: 'web', key: '1', queued_at: 5 },
    ]);
    expect(await rows('SELECT id, account_id FROM backups')).toEqual([{ id: 41, account_id: 1 }]);

    // The old token still syncs, and the old password still signs in.
    const app = createApp({
      db: async () => db,
      setupSecret: undefined,
      cronSecret: undefined,
      now: () => 1000,
    });
    const pulled = await app.request('/api/v1/sync?since=2', {
      headers: { authorization: 'Bearer tw_old' },
    });
    expect(pulled.status).toBe(200);
    expect(((await pulled.json()) as any).changes.map((c: any) => c.record.id)).toEqual(['t1', 'week_start']);
    const login = await app.request('/api/v1/auth/login', {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({
        username: 'Owner',
        password: 'a long password',
        device: { id: 'new', name: 'New', type: 'linux' },
      }),
    });
    expect(login.status).toBe(200);
  });
});

describe('config', () => {
  it('reads the environment, treating blank values as unset', () => {
    expect(
      configFromEnv({
        DATABASE_URL: 'libsql://db.turso.io',
        DATABASE_AUTH_TOKEN: ' ',
        SETUP_SECRET: 'abc',
      }),
    ).toEqual({
      databaseUrl: 'libsql://db.turso.io',
      databaseAuthToken: undefined,
      setupSecret: 'abc',
      cronSecret: undefined,
    });
  });
});
