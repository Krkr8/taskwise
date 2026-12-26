import type { Client } from '@libsql/client';

/**
 * Schema migrations, applied in order. Never edit a released migration;
 * append a new one instead.
 *
 * `records` is a generic store: the server only keeps and serves synced
 * records (as JSON), it doesn't interpret them (SPEC.md §2).
 */
export const migrations: readonly (readonly string[])[] = [
  [
    `CREATE TABLE account (
       id INTEGER PRIMARY KEY CHECK (id = 1),
       username TEXT NOT NULL,
       password_hash TEXT NOT NULL,
       created_at INTEGER NOT NULL
     )`,
    `CREATE TABLE devices (
       id TEXT PRIMARY KEY,
       name TEXT NOT NULL,
       type TEXT NOT NULL,
       token_hash TEXT NOT NULL UNIQUE,
       created_at INTEGER NOT NULL,
       updated_at INTEGER NOT NULL,
       last_seen_at INTEGER,
       revoked_at INTEGER
     )`,
    `CREATE TABLE records (
       type TEXT NOT NULL,
       id TEXT NOT NULL,
       seq INTEGER NOT NULL,
       updated_at INTEGER NOT NULL,
       deleted INTEGER NOT NULL,
       updated_by_device TEXT,
       data TEXT NOT NULL,
       PRIMARY KEY (type, id)
     )`,
    'CREATE INDEX records_seq ON records (seq)',
    'CREATE INDEX records_tombstones ON records (deleted, updated_at)',
    `CREATE TABLE meta (
       key TEXT PRIMARY KEY,
       value INTEGER NOT NULL
     )`,
    `INSERT INTO meta (key, value) VALUES ('seq', 0), ('purged_seq', 0)`,
    `CREATE TABLE login_attempts (
       key TEXT PRIMARY KEY,
       window_start INTEGER NOT NULL,
       count INTEGER NOT NULL
     )`,
    `CREATE TABLE backups (
       id INTEGER PRIMARY KEY AUTOINCREMENT,
       created_at INTEGER NOT NULL,
       data TEXT NOT NULL
     )`,
  ],
  // 2: the main device (2026-11-02). The first device that signed in, if
  // still active, becomes the main one.
  [
    'ALTER TABLE devices ADD COLUMN is_main INTEGER NOT NULL DEFAULT 0',
    `UPDATE devices SET is_main = 1 WHERE id = (
       SELECT id FROM devices WHERE revoked_at IS NULL
       ORDER BY created_at LIMIT 1)`,
  ],
  // 3: web reminders (2026-11-27). Push data lives in its own tables, not in
  // `records`: subscriptions of web devices and the push plan per device.
  [
    'ALTER TABLE devices ADD COLUMN time_zone TEXT',
    `CREATE TABLE push_subscriptions (
       endpoint TEXT PRIMARY KEY,
       device_id TEXT NOT NULL,
       p256dh TEXT NOT NULL,
       auth TEXT NOT NULL,
       created_at INTEGER NOT NULL
     )`,
    'CREATE INDEX push_subscriptions_device ON push_subscriptions (device_id)',
    `CREATE TABLE push_items (
       device_id TEXT NOT NULL,
       key TEXT NOT NULL,
       fire_at INTEGER NOT NULL,
       task_id TEXT NOT NULL,
       title TEXT NOT NULL,
       body TEXT NOT NULL,
       queued_at INTEGER,
       sent_at INTEGER,
       PRIMARY KEY (device_id, key)
     )`,
    'CREATE INDEX push_items_due ON push_items (sent_at, fire_at)',
  ],
  // 4: a web device's all-day reminder time (2026-11-28), so other devices
  // plan its all-day reminders at the time it shows them.
  ['ALTER TABLE devices ADD COLUMN all_day_minutes INTEGER'],
  // 5: several accounts (2026-12-09). Every row now belongs to an account;
  // what was here before belongs to account 1, the owner. The tables are
  // rebuilt because their keys change (two people's settings have the same
  // record ids, and a browser can be a device of two people). `account_id`
  // has no default on purpose: a statement that forgets it fails.
  [
    `CREATE TABLE accounts (
       id INTEGER PRIMARY KEY AUTOINCREMENT,
       username TEXT NOT NULL,
       username_key TEXT NOT NULL UNIQUE,
       password_hash TEXT NOT NULL,
       created_at INTEGER NOT NULL,
       paused_at INTEGER,
       removed_at INTEGER,
       purged_seq INTEGER NOT NULL DEFAULT 0
     )`,
    `INSERT INTO accounts
       (id, username, username_key, password_hash, created_at, purged_seq)
     SELECT id, username, lower(trim(username)), password_hash, created_at,
       COALESCE((SELECT value FROM meta WHERE key = 'purged_seq'), 0)
     FROM account`,
    'DROP TABLE account',
    `DELETE FROM meta WHERE key = 'purged_seq'`,

    `CREATE TABLE devices_new (
       account_id INTEGER NOT NULL,
       id TEXT NOT NULL,
       name TEXT NOT NULL,
       type TEXT NOT NULL,
       token_hash TEXT NOT NULL UNIQUE,
       created_at INTEGER NOT NULL,
       updated_at INTEGER NOT NULL,
       last_seen_at INTEGER,
       revoked_at INTEGER,
       is_main INTEGER NOT NULL DEFAULT 0,
       time_zone TEXT,
       all_day_minutes INTEGER,
       PRIMARY KEY (account_id, id)
     )`,
    `INSERT INTO devices_new
       (account_id, id, name, type, token_hash, created_at, updated_at,
        last_seen_at, revoked_at, is_main, time_zone, all_day_minutes)
     SELECT 1, id, name, type, token_hash, created_at, updated_at,
       last_seen_at, revoked_at, is_main, time_zone, all_day_minutes
     FROM devices`,
    'DROP TABLE devices',
    'ALTER TABLE devices_new RENAME TO devices',

    `CREATE TABLE records_new (
       account_id INTEGER NOT NULL,
       type TEXT NOT NULL,
       id TEXT NOT NULL,
       seq INTEGER NOT NULL,
       updated_at INTEGER NOT NULL,
       deleted INTEGER NOT NULL,
       updated_by_device TEXT,
       data TEXT NOT NULL,
       PRIMARY KEY (account_id, type, id)
     )`,
    `INSERT INTO records_new
       (account_id, type, id, seq, updated_at, deleted, updated_by_device, data)
     SELECT 1, type, id, seq, updated_at, deleted, updated_by_device, data
     FROM records`,
    'DROP TABLE records',
    'ALTER TABLE records_new RENAME TO records',
    'CREATE INDEX records_account_seq ON records (account_id, seq)',
    'CREATE INDEX records_tombstones ON records (deleted, updated_at)',

    `CREATE TABLE push_subscriptions_new (
       endpoint TEXT PRIMARY KEY,
       account_id INTEGER NOT NULL,
       device_id TEXT NOT NULL,
       p256dh TEXT NOT NULL,
       auth TEXT NOT NULL,
       created_at INTEGER NOT NULL
     )`,
    `INSERT INTO push_subscriptions_new
       (endpoint, account_id, device_id, p256dh, auth, created_at)
     SELECT endpoint, 1, device_id, p256dh, auth, created_at
     FROM push_subscriptions`,
    'DROP TABLE push_subscriptions',
    'ALTER TABLE push_subscriptions_new RENAME TO push_subscriptions',
    'CREATE INDEX push_subscriptions_device ON push_subscriptions (account_id, device_id)',

    `CREATE TABLE push_items_new (
       account_id INTEGER NOT NULL,
       device_id TEXT NOT NULL,
       key TEXT NOT NULL,
       fire_at INTEGER NOT NULL,
       task_id TEXT NOT NULL,
       title TEXT NOT NULL,
       body TEXT NOT NULL,
       queued_at INTEGER,
       sent_at INTEGER,
       PRIMARY KEY (account_id, device_id, key)
     )`,
    `INSERT INTO push_items_new
       (account_id, device_id, key, fire_at, task_id, title, body, queued_at, sent_at)
     SELECT 1, device_id, key, fire_at, task_id, title, body, queued_at, sent_at
     FROM push_items`,
    'DROP TABLE push_items',
    'ALTER TABLE push_items_new RENAME TO push_items',
    'CREATE INDEX push_items_due ON push_items (sent_at, fire_at)',

    `CREATE TABLE backups_new (
       id INTEGER PRIMARY KEY AUTOINCREMENT,
       account_id INTEGER NOT NULL,
       created_at INTEGER NOT NULL,
       data TEXT NOT NULL
     )`,
    `INSERT INTO backups_new (id, account_id, created_at, data)
     SELECT id, 1, created_at, data FROM backups`,
    'DROP TABLE backups',
    'ALTER TABLE backups_new RENAME TO backups',
    'CREATE INDEX backups_account ON backups (account_id, id)',
  ],
  // 6: invite and password reset links (2026-12-09). `account_id` is a
  // reset's account, or the account an invite made.
  [
    `CREATE TABLE account_links (
       id INTEGER PRIMARY KEY AUTOINCREMENT,
       token_hash TEXT NOT NULL UNIQUE,
       kind TEXT NOT NULL,
       account_id INTEGER,
       label TEXT NOT NULL,
       created_at INTEGER NOT NULL,
       expires_at INTEGER NOT NULL,
       used_at INTEGER
     )`,
  ],
  // 7: location reminders on the iPhone's web app (2026-12-09): the links an
  // Apple Shortcut calls when the person arrives or leaves, and the texts of
  // the reminders to send then. `called_at` is the last call, `fired_at` the
  // last one that sent something.
  [
    `CREATE TABLE place_links (
       token_hash TEXT PRIMARY KEY,
       account_id INTEGER NOT NULL,
       device_id TEXT NOT NULL,
       place_id TEXT NOT NULL,
       "trigger" TEXT NOT NULL,
       created_at INTEGER NOT NULL,
       called_at INTEGER,
       fired_at INTEGER,
       UNIQUE (account_id, device_id, place_id, "trigger")
     )`,
    `CREATE TABLE place_items (
       account_id INTEGER NOT NULL,
       device_id TEXT NOT NULL,
       place_id TEXT NOT NULL,
       "trigger" TEXT NOT NULL,
       task_id TEXT NOT NULL,
       title TEXT NOT NULL,
       body TEXT NOT NULL,
       PRIMARY KEY (account_id, device_id, place_id, "trigger", task_id)
     )`,
  ],
  // 8: optional end-to-end encryption (docs/encryption.md). Both NULL while an
  // account doesn't use it. `enc_wrapped` is JSON the server can't open.
  [
    'ALTER TABLE accounts ADD COLUMN enc_key_id TEXT',
    'ALTER TABLE accounts ADD COLUMN enc_wrapped TEXT',
  ],
  // 9: how often the person started over (POST /encryption/reset), so that a
  // device that was away uploads what it has again.
  ['ALTER TABLE accounts ADD COLUMN enc_resets INTEGER NOT NULL DEFAULT 0'],
  // 10: photos (M21). The bytes are in S3 storage (R2); this counts each
  // account's photos for its quota.
  [
    `CREATE TABLE photos (
       account_id INTEGER NOT NULL,
       id TEXT NOT NULL,
       size INTEGER NOT NULL,
       created_at INTEGER NOT NULL,
       PRIMARY KEY (account_id, id)
     )`,
  ],
  // 11: photos whose upload the device hasn't confirmed (uploaded = 0) are
  // forgotten after a day; [size] then holds the stored size of the photo
  // and its thumbnail.
  ['ALTER TABLE photos ADD COLUMN uploaded INTEGER NOT NULL DEFAULT 1'],
  // 12: the Claude connector (docs/claude-connector.md), in tables of its own.
  // A grant is one connection; `password_mark` changes with the password.
  [
    `CREATE TABLE oauth_grants (
       id TEXT PRIMARY KEY,
       account_id INTEGER NOT NULL,
       client_id TEXT NOT NULL,
       scope TEXT NOT NULL,
       resource TEXT NOT NULL,
       password_mark TEXT NOT NULL,
       created_at INTEGER NOT NULL,
       last_used_at INTEGER,
       revoked_at INTEGER
     )`,
    'CREATE INDEX oauth_grants_account ON oauth_grants (account_id)',
    `CREATE TABLE oauth_codes (
       code_hash TEXT PRIMARY KEY,
       account_id INTEGER NOT NULL,
       grant_id TEXT NOT NULL,
       client_id TEXT NOT NULL,
       redirect_uri TEXT NOT NULL,
       code_challenge TEXT NOT NULL,
       scope TEXT NOT NULL,
       resource TEXT NOT NULL,
       expires_at INTEGER NOT NULL,
       used_at INTEGER
     )`,
    'CREATE INDEX oauth_codes_account ON oauth_codes (account_id)',
    'CREATE INDEX oauth_codes_grant ON oauth_codes (grant_id)',
    `CREATE TABLE oauth_tokens (
       token_hash TEXT PRIMARY KEY,
       account_id INTEGER NOT NULL,
       grant_id TEXT NOT NULL,
       kind TEXT NOT NULL,
       created_at INTEGER NOT NULL,
       expires_at INTEGER NOT NULL,
       used_at INTEGER
     )`,
    'CREATE INDEX oauth_tokens_account ON oauth_tokens (account_id)',
    'CREATE INDEX oauth_tokens_grant ON oauth_tokens (grant_id)',
  ],
  // 13: links that add a device once the one that made them agrees
  // (deviceLinks.ts), in a table of their own.
  [
    `CREATE TABLE device_links (
       id INTEGER PRIMARY KEY AUTOINCREMENT,
       account_id INTEGER NOT NULL,
       made_by TEXT NOT NULL,
       token_hash TEXT NOT NULL UNIQUE,
       created_at INTEGER NOT NULL,
       expires_at INTEGER NOT NULL,
       device TEXT,
       device_token_hash TEXT UNIQUE,
       code TEXT,
       approved_at INTEGER
     )`,
    'CREATE INDEX device_links_account ON device_links (account_id, made_by)',
  ],
];

/** Brings the database schema up to date. Safe to run concurrently. */
export async function migrate(client: Client): Promise<void> {
  await client.execute(
    `CREATE TABLE IF NOT EXISTS schema_migrations (
       version INTEGER PRIMARY KEY,
       applied_at INTEGER NOT NULL
     )`,
  );
  const result = await client.execute(
    'SELECT COALESCE(MAX(version), 0) AS version FROM schema_migrations',
  );
  const current = Number(result.rows[0]?.['version'] ?? 0);

  for (let version = current + 1; version <= migrations.length; version++) {
    const statements = migrations[version - 1] ?? [];
    // The version row is inserted in the same transaction, so a second
    // instance migrating at the same time fails on the primary key and
    // rolls back instead of applying the migration twice.
    try {
      await client.batch(
        [
          ...statements,
          {
            sql: 'INSERT INTO schema_migrations (version, applied_at) VALUES (?, ?)',
            args: [version, Date.now()],
          },
        ],
        'write',
      );
    } catch (error) {
      const again = await client.execute(
        'SELECT 1 FROM schema_migrations WHERE version = ?',
        [version],
      );
      if (again.rows.length === 0) throw error;
    }
  }
}
