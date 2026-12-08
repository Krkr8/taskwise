import type { Client, Row } from '@libsql/client';

import { usernameKey } from './accounts.js';
import { hashToken, newToken } from './auth/tokens.js';

/**
 * Links the owner sends to people: an invite makes one new account, a reset
 * sets one account's password. Each works once, for a limited time. Only the
 * token's hash is stored, so a link can't be read back from the database.
 */
export type LinkKind = 'invite' | 'reset';

export const inviteMaxAgeMs = 7 * 24 * 60 * 60 * 1000;
export const resetMaxAgeMs = 24 * 60 * 60 * 1000;

/** Used and expired links are kept this much longer, then deleted. */
export const deadLinkKeptMs = 7 * 24 * 60 * 60 * 1000;

export const maxLabelLength = 100;

/** A link that still works. */
export interface LinkRow {
  readonly id: number;
  readonly kind: LinkKind;
  /** A reset's account. */
  readonly accountId: number | null;
  /** Whom an invite is for, as the owner wrote it; may be empty. */
  readonly label: string;
  readonly expiresAt: number;
}

/** A link just made: the only time its token is known. */
export interface NewLink {
  readonly id: number;
  readonly token: string;
  readonly expiresAt: number;
}

const columns = 'id, kind, account_id, label, expires_at';

function fromRow(row: Row): LinkRow {
  return {
    id: Number(row['id']),
    kind: row['kind'] === 'reset' ? 'reset' : 'invite',
    accountId: row['account_id'] === null ? null : Number(row['account_id']),
    label: String(row['label']),
    expiresAt: Number(row['expires_at']),
  };
}

export class LinkStore {
  constructor(
    private readonly db: Client,
    private readonly now: () => number,
  ) {}

  createInvite(label: string): Promise<NewLink> {
    return this.#create('invite', null, label, inviteMaxAgeMs);
  }

  /** A reset link for [accountId]; older ones stop working. */
  async createReset(accountId: number): Promise<NewLink> {
    await this.db.execute({
      sql: "DELETE FROM account_links WHERE kind = 'reset' AND account_id = ?",
      args: [accountId],
    });
    return this.#create('reset', accountId, '', resetMaxAgeMs);
  }

  async #create(
    kind: LinkKind,
    accountId: number | null,
    label: string,
    maxAgeMs: number,
  ): Promise<NewLink> {
    const token = newToken();
    const now = this.now();
    const expiresAt = now + maxAgeMs;
    const result = await this.db.execute({
      sql: `INSERT INTO account_links
              (token_hash, kind, account_id, label, created_at, expires_at)
            VALUES (?, ?, ?, ?, ?, ?)`,
      args: [hashToken(token), kind, accountId, label, now, expiresAt],
    });
    return { id: Number(result.lastInsertRowid), token, expiresAt };
  }

  /** The link, if it still works. */
  async find(token: string): Promise<LinkRow | undefined> {
    const result = await this.db.execute({
      sql: `SELECT ${columns} FROM account_links
            WHERE token_hash = ? AND used_at IS NULL AND expires_at > ?`,
      args: [hashToken(token), this.now()],
    });
    const row = result.rows[0];
    return row ? fromRow(row) : undefined;
  }

  /** Invites that nobody has used yet, newest first. */
  async openInvites(): Promise<LinkRow[]> {
    const result = await this.db.execute({
      sql: `SELECT ${columns} FROM account_links
            WHERE kind = 'invite' AND used_at IS NULL AND expires_at > ?
            ORDER BY id DESC`,
      args: [this.now()],
    });
    return result.rows.map(fromRow);
  }

  async cancelInvite(id: number): Promise<boolean> {
    const result = await this.db.execute({
      sql: "DELETE FROM account_links WHERE id = ? AND kind = 'invite' AND used_at IS NULL",
      args: [id],
    });
    return result.rowsAffected > 0;
  }

  /**
   * Makes the account an invite is for. One transaction: the invite is spent
   * only if the name is free and there is room, and the account is made only
   * if the invite was spent, so of two people opening it one gets in.
   */
  async acceptInvite(
    token: string,
    username: string,
    passwordHash: string,
    maxAccounts: number,
  ): Promise<'ok' | 'link_invalid' | 'username_taken' | 'account_limit'> {
    const now = this.now();
    const hash = hashToken(token);
    const key = usernameKey(username);
    const results = await this.db.batch(
      [
        {
          sql: `UPDATE account_links SET used_at = ?
                WHERE token_hash = ? AND kind = 'invite'
                  AND used_at IS NULL AND expires_at > ?
                  AND NOT EXISTS (SELECT 1 FROM accounts WHERE username_key = ?)
                  AND (SELECT COUNT(*) FROM accounts WHERE removed_at IS NULL) < ?`,
          args: [now, hash, now, key, maxAccounts],
        },
        {
          // A spent invite without an account is the one spent just above.
          sql: `INSERT INTO accounts (username, username_key, password_hash, created_at)
                SELECT ?, ?, ?, ? FROM account_links
                WHERE token_hash = ? AND kind = 'invite'
                  AND used_at IS NOT NULL AND account_id IS NULL`,
          args: [username, key, passwordHash, now, hash],
        },
        {
          sql: `UPDATE account_links
                SET account_id = (SELECT id FROM accounts WHERE username_key = ?)
                WHERE token_hash = ? AND kind = 'invite'
                  AND used_at IS NOT NULL AND account_id IS NULL`,
          args: [key, hash],
        },
      ],
      'write',
    );
    if (results[0]!.rowsAffected > 0) return 'ok';
    if ((await this.find(token))?.kind !== 'invite') return 'link_invalid';
    const taken = await this.db.execute({
      sql: 'SELECT 1 FROM accounts WHERE username_key = ?',
      args: [key],
    });
    return taken.rows.length > 0 ? 'username_taken' : 'account_limit';
  }

  /** Sets the password a reset link is for; the account's id, or undefined. */
  async useReset(token: string, passwordHash: string): Promise<number | undefined> {
    const link = await this.find(token);
    if (link?.kind !== 'reset' || link.accountId === null) return undefined;
    const now = this.now();
    const results = await this.db.batch(
      [
        {
          sql: `UPDATE accounts SET password_hash = ?
                WHERE id = ? AND removed_at IS NULL AND EXISTS (
                  SELECT 1 FROM account_links
                  WHERE id = ? AND used_at IS NULL AND expires_at > ?)`,
          args: [passwordHash, link.accountId, link.id, now],
        },
        {
          sql: 'UPDATE account_links SET used_at = ? WHERE id = ? AND used_at IS NULL',
          args: [now, link.id],
        },
      ],
      'write',
    );
    return results[0]!.rowsAffected > 0 ? link.accountId : undefined;
  }

  /** Deletes links that stopped working a while ago (the daily job). */
  async purge(): Promise<void> {
    const cutoff = this.now() - deadLinkKeptMs;
    await this.db.execute({
      sql: 'DELETE FROM account_links WHERE expires_at < ? OR used_at < ?',
      args: [cutoff, cutoff],
    });
  }
}
