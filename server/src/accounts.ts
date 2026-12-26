import type { Client, Row } from '@libsql/client';

/**
 * The people with an account on this server (since 1.6.0). Everything else
 * in the database belongs to one account (`account_id`), and which account a
 * request acts for comes only from its device token.
 */

/** The account that ran the setup. It manages the others. */
export const ownerId = 1;

/** A removed account's data is deleted after this long; until then the owner can bring it back. */
export const removedKeptMs = 30 * 24 * 60 * 60 * 1000;

export interface AccountRow {
  readonly id: number;
  readonly username: string;
  readonly passwordHash: string;
  readonly createdAt: number;
  /** Set while the owner has paused the account. */
  readonly pausedAt: number | null;
  /** Set once the owner has removed the account (see [removedKeptMs]). */
  readonly removedAt: number | null;
  /** Names the key this account's records are sealed with; null: not encrypted. */
  readonly encKeyId: string | null;
  readonly encResets: number;
}

/** Usernames are compared like this: "Sam", "sam" and " SAM " are one name. */
export function usernameKey(username: string): string {
  return username.trim().normalize('NFC').toLowerCase();
}

/** What a signed-in device learns about its account. */
export function accountToJson(account: AccountRow) {
  return {
    username: account.username,
    owner: account.id === ownerId,
    encryption: account.encKeyId,
    resets: account.encResets,
  };
}

/** Every table whose rows belong to an account. */
const accountTables = [
  'devices',
  'records',
  'push_subscriptions',
  'push_items',
  'backups',
  'account_links',
  'place_links',
  'place_items',
  'photos',
  'oauth_grants',
  'oauth_codes',
  'oauth_tokens',
  'device_links',
] as const;

function fromRow(row: Row): AccountRow {
  const nullable = (value: unknown): number | null =>
    value === null || value === undefined ? null : Number(value);
  return {
    id: Number(row['id']),
    username: String(row['username']),
    passwordHash: String(row['password_hash']),
    createdAt: Number(row['created_at']),
    pausedAt: nullable(row['paused_at']),
    removedAt: nullable(row['removed_at']),
    encKeyId: row['enc_key_id'] === null ? null : String(row['enc_key_id']),
    encResets: Number(row['enc_resets'] ?? 0),
  };
}

const columns =
  'id, username, password_hash, created_at, paused_at, removed_at, enc_key_id, enc_resets';

export class AccountStore {
  constructor(
    private readonly db: Client,
    private readonly now: () => number,
  ) {}

  async get(id: number): Promise<AccountRow | undefined> {
    const result = await this.db.execute({
      sql: `SELECT ${columns} FROM accounts WHERE id = ?`,
      args: [id],
    });
    const row = result.rows[0];
    return row ? fromRow(row) : undefined;
  }

  /** The account with this name, removed ones too (their name stays taken). */
  async findByUsername(username: string): Promise<AccountRow | undefined> {
    const result = await this.db.execute({
      sql: `SELECT ${columns} FROM accounts WHERE username_key = ?`,
      args: [usernameKey(username)],
    });
    const row = result.rows[0];
    if (row) return fromRow(row);
    // Migration 5 made the owner's key with SQL, which knows only A-Z.
    const owner = await this.get(ownerId);
    return owner && usernameKey(owner.username) === usernameKey(username)
      ? owner
      : undefined;
  }

  /** How many accounts there are, without the removed ones. */
  async countActive(): Promise<number> {
    const result = await this.db.execute(
      'SELECT COUNT(*) AS n FROM accounts WHERE removed_at IS NULL',
    );
    return Number(result.rows[0]!['n']);
  }

  /** Everyone, the owner first: what the owner's People page shows. */
  async overview(): Promise<
    (AccountRow & { devices: number; lastSeenAt: number | null })[]
  > {
    const result = await this.db.execute(
      `SELECT ${columns},
         (SELECT COUNT(*) FROM devices d
          WHERE d.account_id = accounts.id AND d.revoked_at IS NULL) AS devices,
         (SELECT MAX(d.last_seen_at) FROM devices d
          WHERE d.account_id = accounts.id) AS last_seen_at
       FROM accounts ORDER BY id`,
    );
    return result.rows.map((row) => ({
      ...fromRow(row),
      devices: Number(row['devices']),
      lastSeenAt: row['last_seen_at'] === null ? null : Number(row['last_seen_at']),
    }));
  }

  /** Creates the owner's account; false if it exists already. */
  async createOwner(username: string, passwordHash: string): Promise<boolean> {
    // A fixed id, so a second setup fails even if two requests race.
    const result = await this.db.execute({
      sql: `INSERT INTO accounts (id, username, username_key, password_hash, created_at)
            VALUES (?, ?, ?, ?, ?) ON CONFLICT (id) DO NOTHING`,
      args: [ownerId, username, usernameKey(username), passwordHash, this.now()],
    });
    return result.rowsAffected > 0;
  }

  async setPassword(id: number, passwordHash: string): Promise<void> {
    await this.db.execute({
      sql: 'UPDATE accounts SET password_hash = ? WHERE id = ?',
      args: [passwordHash, id],
    });
  }

  /** Paused: can't sync or sign in, and gets no reminders. Nothing is lost. */
  async setPaused(id: number, paused: boolean): Promise<void> {
    await this.db.execute({
      sql: `UPDATE accounts
            SET paused_at = ${paused ? 'COALESCE(paused_at, ?)' : 'NULL'}
            WHERE id = ? AND id <> ${ownerId}`,
      args: paused ? [this.now(), id] : [id],
    });
  }

  /**
   * Removes the account: its devices are signed out now, and its data goes
   * after [removedKeptMs] (see [deleteExpired]).
   */
  async remove(id: number): Promise<void> {
    if (id === ownerId) throw new Error("The owner's account can't be removed.");
    const now = this.now();
    await this.db.batch(
      [
        {
          sql: 'UPDATE accounts SET removed_at = COALESCE(removed_at, ?) WHERE id = ?',
          args: [now, id],
        },
        {
          sql: `UPDATE devices SET revoked_at = COALESCE(revoked_at, ?),
                  updated_at = ?, is_main = 0
                WHERE account_id = ?`,
          args: [now, now, id],
        },
        { sql: 'DELETE FROM push_subscriptions WHERE account_id = ?', args: [id] },
        {
          sql: 'DELETE FROM push_items WHERE account_id = ? AND sent_at IS NULL',
          args: [id],
        },
        {
          sql: "DELETE FROM account_links WHERE kind = 'reset' AND account_id = ?",
          args: [id],
        },
        {
          // So that bringing the account back doesn't bring Claude back too.
          sql: `UPDATE oauth_grants SET revoked_at = COALESCE(revoked_at, ?)
                WHERE account_id = ?`,
          args: [now, id],
        },
      ],
      'write',
    );
  }

  /** Brings a removed account back; its people sign in again. */
  async restore(id: number): Promise<void> {
    await this.db.execute({
      sql: 'UPDATE accounts SET removed_at = NULL WHERE id = ?',
      args: [id],
    });
  }

  /**
   * Deletes the accounts removed more than [removedKeptMs] ago, with all
   * their data; an account whose [beforeDelete] answers false stays.
   */
  async deleteExpired(
    beforeDelete: (accountId: number) => Promise<boolean | void> = async () => {},
  ): Promise<number> {
    const result = await this.db.execute({
      sql: `SELECT id FROM accounts WHERE removed_at <= ? AND id <> ${ownerId}`,
      args: [this.now() - removedKeptMs],
    });
    let deleted = 0;
    for (const row of result.rows) {
      const id = Number(row['id']);
      // False: something (photos in storage) couldn't go yet; tried tomorrow.
      if ((await beforeDelete(id)) === false) continue;
      deleted++;
      await this.db.batch(
        [
          ...accountTables.map((table) => ({
            sql: `DELETE FROM ${table} WHERE account_id = ?`,
            args: [id],
          })),
          { sql: 'DELETE FROM accounts WHERE id = ?', args: [id] },
        ],
        'write',
      );
    }
    return deleted;
  }
}
