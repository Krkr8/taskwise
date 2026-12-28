import { createHash, randomBytes, randomUUID } from 'node:crypto';

import type { Client } from '@libsql/client';

import type { AccountRow } from '../accounts.js';
import { hashToken, secretsEqual } from '../auth/tokens.js';
import { appOf, type ConnectorApp } from './clients.js';

/**
 * What connected programs may do (docs/claude-connector.md). A grant is one
 * connection of one account; its codes and tokens are random and stored only
 * as hashes, in tables of their own, so a device token means nothing here and
 * a connector token means nothing to the sync API.
 */

export const codeLifeMs = 2 * 60 * 1000;
export const accessLifeMs = 60 * 60 * 1000;
export const refreshLifeMs = 90 * 24 * 60 * 60 * 1000;
/** A client whose answer got lost may send the same refresh token again for this long. */
export const refreshGraceMs = 60 * 1000;
/** A used code is remembered this long, to notice a second use. */
const codeKeptMs = 24 * 60 * 60 * 1000;
const lastUsedResolutionMs = 60 * 1000;

export const scopes = [
  'tasks:read',
  'tasks:write',
  'lists:read',
  'lists:write',
  'semesters:read',
  'semesters:write',
] as const;
/** What a person allows on top of the tasks, with one box on the sign-in page. */
export const extraScopes: readonly string[] = scopes.filter((s) => !s.startsWith('tasks:'));

export interface Tokens {
  readonly accessToken: string;
  readonly refreshToken: string;
  readonly scope: string;
}

/** What an access token stands for: the only source of a connector request's account. */
export interface Access {
  readonly accountId: number;
  readonly grantId: string;
  readonly canWrite: boolean;
  /** The Lists tab; a connection from before M33 has only the tasks. */
  readonly canReadLists: boolean;
  readonly canWriteLists: boolean;
  /** Semesters, with classes and grades: a connection made between M33's two halves has only the lists. */
  readonly canReadSemesters: boolean;
  readonly canWriteSemesters: boolean;
  /** The key the account is encrypted with, or null. */
  readonly encKeyId: string | null;
}

/** One connection, as its owner sees it in the app. */
export interface Connection {
  readonly id: string;
  readonly app: ConnectorApp;
  readonly canWrite: boolean;
  readonly canReadLists: boolean;
  readonly canReadSemesters: boolean;
  readonly createdAt: number;
  readonly lastUsedAt: number | null;
}

/** Changes with the password, so a new password ends every connection. */
const passwordMark = (passwordHash: string) => hashToken(`mark:${passwordHash}`);

/** What a connection's scope text allows. */
function allowed(scope: unknown) {
  const has = (name: (typeof scopes)[number]) => String(scope).split(' ').includes(name);
  const canReadLists = has('lists:read');
  const canReadSemesters = has('semesters:read');
  return {
    canWrite: has('tasks:write'),
    canReadLists,
    canWriteLists: canReadLists && has('lists:write'),
    canReadSemesters,
    canWriteSemesters: canReadSemesters && has('semesters:write'),
  };
}

const secret = (prefix: string) => `${prefix}_${randomBytes(32).toString('base64url')}`;

/** Whether the connector is open to this account; without a list it is to everyone. */
export const mayConnect = (accounts: readonly number[] | undefined, accountId: number): boolean =>
  accounts === undefined || accounts.includes(accountId);

/** The parts of a grant that must still hold each time it is used. */
const liveGrant = `g.revoked_at IS NULL AND g.resource = ?
  AND a.removed_at IS NULL AND a.paused_at IS NULL`;

export class OAuthStore {
  constructor(
    private readonly db: Client,
    private readonly now: () => number,
    /** The connector's address; tokens made for another one don't work. */
    private readonly resource: string,
    /** The accounts that may connect; undefined: every account. */
    private readonly accounts: readonly number[] | undefined,
  ) {}

  mayConnect(accountId: number): boolean {
    return mayConnect(this.accounts, accountId);
  }

  /** The person said yes: makes the grant, and the code its client trades for tokens. */
  async approve(
    account: AccountRow,
    request: { clientId: string; redirectUri: string; codeChallenge: string; scope: string },
  ): Promise<string> {
    const now = this.now();
    const grantId = randomUUID();
    const code = secret('twc');
    await this.db.batch(
      [
        {
          sql: `INSERT INTO oauth_grants
                  (id, account_id, client_id, scope, resource, password_mark, created_at)
                VALUES (?, ?, ?, ?, ?, ?, ?)`,
          args: [
            grantId,
            account.id,
            request.clientId,
            request.scope,
            this.resource,
            passwordMark(account.passwordHash),
            now,
          ],
        },
        {
          sql: `INSERT INTO oauth_codes
                  (code_hash, account_id, grant_id, client_id, redirect_uri,
                   code_challenge, scope, resource, expires_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`,
          args: [
            hashToken(code),
            account.id,
            grantId,
            request.clientId,
            request.redirectUri,
            request.codeChallenge,
            request.scope,
            this.resource,
            now + codeLifeMs,
          ],
        },
      ],
      'write',
    );
    return code;
  }

  /** The tokens for [code]; undefined if it isn't good (any more). */
  async exchangeCode(request: {
    code: string;
    clientId: string;
    redirectUri: string;
    verifier: string;
  }): Promise<Tokens | undefined> {
    const codeHash = hashToken(request.code);
    const result = await this.db.execute({
      sql: `SELECT c.account_id, c.grant_id, c.client_id, c.redirect_uri, c.code_challenge,
                   c.scope, c.expires_at, c.used_at, g.password_mark, a.password_hash
            FROM oauth_codes c
            JOIN oauth_grants g ON g.id = c.grant_id AND g.account_id = c.account_id
            JOIN accounts a ON a.id = c.account_id
            WHERE c.code_hash = ? AND ${liveGrant}`,
      args: [codeHash, this.resource],
    });
    const row = result.rows[0];
    if (!row) return undefined;
    const accountId = Number(row['account_id']);
    const grantId = String(row['grant_id']);
    if (row['used_at'] !== null) {
      // Someone has a copy of it.
      await this.revoke(accountId, grantId);
      return undefined;
    }
    const challenge = createHash('sha256').update(request.verifier).digest('base64url');
    if (
      String(row['client_id']) !== request.clientId ||
      String(row['redirect_uri']) !== request.redirectUri ||
      !secretsEqual(String(row['code_challenge']), challenge) ||
      Number(row['expires_at']) <= this.now() ||
      !this.stillAllowed(accountId, row['password_mark'], row['password_hash'])
    ) {
      return undefined;
    }
    const claimed = await this.db.execute({
      sql: `UPDATE oauth_codes SET used_at = ?
            WHERE code_hash = ? AND account_id = ? AND used_at IS NULL`,
      args: [this.now(), codeHash, accountId],
    });
    if (claimed.rowsAffected === 0) {
      await this.revoke(accountId, grantId);
      return undefined;
    }
    return this.issue(accountId, grantId, String(row['scope']));
  }

  /**
   * New tokens for a refresh token, which is used up by this. Using it again
   * after [refreshGraceMs] means that someone has a copy: the connection ends.
   * 'scope' if [scope] asks for more than was allowed. The scopes that came
   * later than a connection don't count: a program that has read the new list
   * of them may send it along, and gets what was allowed, no more.
   */
  async refresh(request: {
    refreshToken: string;
    clientId: string;
    scope: string | undefined;
  }): Promise<Tokens | 'scope' | undefined> {
    const tokenHash = hashToken(request.refreshToken);
    const now = this.now();
    const result = await this.db.execute({
      sql: `SELECT t.account_id, t.grant_id, t.used_at, g.client_id, g.scope,
                   g.password_mark, a.password_hash
            FROM oauth_tokens t
            JOIN oauth_grants g ON g.id = t.grant_id AND g.account_id = t.account_id
            JOIN accounts a ON a.id = t.account_id
            WHERE t.token_hash = ? AND t.kind = 'refresh' AND t.expires_at > ? AND ${liveGrant}`,
      args: [tokenHash, now, this.resource],
    });
    const row = result.rows[0];
    if (!row || String(row['client_id']) !== request.clientId) return undefined;
    const accountId = Number(row['account_id']);
    const grantId = String(row['grant_id']);
    const usedAt = row['used_at'] === null ? null : Number(row['used_at']);
    if (usedAt !== null && now - usedAt > refreshGraceMs) {
      await this.revoke(accountId, grantId);
      return undefined;
    }
    if (!this.stillAllowed(accountId, row['password_mark'], row['password_hash'])) return undefined;
    const granted = String(row['scope']);
    const wanted = (request.scope ?? '').split(' ').filter(Boolean);
    if (wanted.some((s) => !granted.split(' ').includes(s) && !extraScopes.includes(s))) {
      return 'scope';
    }
    await this.db.execute({
      sql: `UPDATE oauth_tokens SET used_at = COALESCE(used_at, ?)
            WHERE token_hash = ? AND account_id = ?`,
      args: [now, tokenHash, accountId],
    });
    return this.issue(accountId, grantId, granted);
  }

  /**
   * Who an access token acts for. Everything that can end a connection is
   * checked here, on every request, so it ends at once.
   */
  async findAccess(token: string): Promise<Access | undefined> {
    const now = this.now();
    const result = await this.db.execute({
      sql: `SELECT t.account_id, t.grant_id, g.scope, g.last_used_at,
                   g.password_mark, a.password_hash, a.enc_key_id
            FROM oauth_tokens t
            JOIN oauth_grants g ON g.id = t.grant_id AND g.account_id = t.account_id
            JOIN accounts a ON a.id = t.account_id
            WHERE t.token_hash = ? AND t.kind = 'access' AND t.expires_at > ? AND ${liveGrant}`,
      args: [hashToken(token), now, this.resource],
    });
    const row = result.rows[0];
    if (!row) return undefined;
    const accountId = Number(row['account_id']);
    const grantId = String(row['grant_id']);
    if (!this.stillAllowed(accountId, row['password_mark'], row['password_hash'])) return undefined;
    if (now - Number(row['last_used_at'] ?? 0) >= lastUsedResolutionMs) {
      await this.db.execute({
        sql: 'UPDATE oauth_grants SET last_used_at = ? WHERE id = ? AND account_id = ?',
        args: [now, grantId, accountId],
      });
    }
    return {
      accountId,
      grantId,
      ...allowed(row['scope']),
      encKeyId: row['enc_key_id'] === null ? null : String(row['enc_key_id']),
    };
  }

  /** The account's connections that still work, the newest first. */
  async list(accountId: number): Promise<Connection[]> {
    const result = await this.db.execute({
      sql: `SELECT g.id, g.client_id, g.scope, g.created_at, g.last_used_at,
                   g.password_mark, a.password_hash
            FROM oauth_grants g JOIN accounts a ON a.id = g.account_id
            WHERE g.account_id = ? AND ${liveGrant}
              AND EXISTS (SELECT 1 FROM oauth_tokens t
                          WHERE t.grant_id = g.id AND t.account_id = g.account_id
                            AND t.kind = 'refresh' AND t.expires_at > ?)
            ORDER BY g.created_at DESC, g.id`,
      args: [accountId, this.resource, this.now()],
    });
    return result.rows
      .filter((row) => this.stillAllowed(accountId, row['password_mark'], row['password_hash']))
      .map((row) => ({
        id: String(row['id']),
        app: appOf(String(row['client_id'])),
        canWrite: allowed(row['scope']).canWrite,
        canReadLists: allowed(row['scope']).canReadLists,
        canReadSemesters: allowed(row['scope']).canReadSemesters,
        createdAt: Number(row['created_at']),
        lastUsedAt: row['last_used_at'] === null ? null : Number(row['last_used_at']),
      }));
  }

  /** Ends the account's connections made with one of [clientIds]; without them, every one. */
  async disconnect(accountId: number, clientIds?: readonly string[]): Promise<void> {
    const only = clientIds ? ` AND client_id IN (${clientIds.map(() => '?').join(', ')})` : '';
    await this.db.execute({
      sql: `UPDATE oauth_grants SET revoked_at = ?
            WHERE account_id = ? AND revoked_at IS NULL${only}`,
      args: [this.now(), accountId, ...(clientIds ?? [])],
    });
  }

  /** Ends one connection of the account; nothing happens if it has no such one. */
  async revoke(accountId: number, grantId: string): Promise<void> {
    await this.db.execute({
      sql: `UPDATE oauth_grants SET revoked_at = COALESCE(revoked_at, ?)
            WHERE id = ? AND account_id = ?`,
      args: [this.now(), grantId, accountId],
    });
  }

  private stillAllowed(accountId: number, mark: unknown, passwordHash: unknown): boolean {
    return this.mayConnect(accountId) && String(mark) === passwordMark(String(passwordHash));
  }

  /** Makes a pair of tokens, and clears out what has expired in this account. */
  private async issue(accountId: number, grantId: string, scope: string): Promise<Tokens> {
    const now = this.now();
    const accessToken = secret('twa');
    const refreshToken = secret('twr');
    const insert = (token: string, kind: string, life: number) => ({
      sql: `INSERT INTO oauth_tokens (token_hash, account_id, grant_id, kind, created_at, expires_at)
            VALUES (?, ?, ?, ?, ?, ?)`,
      args: [hashToken(token), accountId, grantId, kind, now, now + life],
    });
    await this.db.batch(
      [
        insert(accessToken, 'access', accessLifeMs),
        insert(refreshToken, 'refresh', refreshLifeMs),
        {
          sql: 'DELETE FROM oauth_tokens WHERE account_id = ? AND expires_at <= ?',
          args: [accountId, now],
        },
        {
          sql: 'DELETE FROM oauth_codes WHERE account_id = ? AND expires_at <= ?',
          args: [accountId, now - codeKeptMs],
        },
        {
          sql: `DELETE FROM oauth_grants WHERE account_id = ?
                AND NOT EXISTS (SELECT 1 FROM oauth_tokens t WHERE t.grant_id = oauth_grants.id)
                AND NOT EXISTS (SELECT 1 FROM oauth_codes c WHERE c.grant_id = oauth_grants.id)`,
          args: [accountId],
        },
      ],
      'write',
    );
    return { accessToken, refreshToken, scope };
  }
}
