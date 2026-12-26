import type { Client } from '@libsql/client';
import type { Context } from 'hono';

import type { DeviceRow } from './devices.js';
import { badRequest, encryptionKey } from './errors.js';
import type { Mailer } from './mail.js';
import type { PushSender } from './push/deliver.js';
import type { PhotoStorage } from './photos/storage.js';
import type { PushScheduler } from './push/schedule.js';

/** Web Push (reminders on web devices); set when the VAPID keys are. */
export interface PushDeps {
  /** VAPID public key, which browsers subscribe with. */
  publicKey: string;
  scheduler: PushScheduler;
  sender: PushSender;
}

/** Photos (M21); set when the S3 settings are. */
export interface PhotoDeps {
  storage: PhotoStorage;
  /** Bytes each account may use. */
  quotaBytes: number;
  /** Photo links an account may ask for in 10 minutes (default 1200). */
  linkLimit?: number;
}

/** The Claude connector (docs/claude-connector.md); set when MCP_PUBLIC_URL is. */
export interface McpDeps {
  /** The server's own address (an origin); the `Host` header is never trusted. */
  publicUrl: string;
  /** The accounts that may connect; unset: every account. */
  accounts?: readonly number[];
  /** Calls an account may make in 10 minutes (default 300). */
  callLimit?: number;
}

/** Invite requests by email (M27); set when the mail settings are. */
export interface InviteRequestDeps {
  mailer: Mailer;
  /** The owner's address. */
  to: string;
}

/** Everything [createApp] needs; tests pass their own. */
export interface AppDeps {
  /** Returns the migrated database client. */
  readonly db: () => Promise<Client>;
  readonly setupSecret: string | undefined;
  readonly cronSecret: string | undefined;
  /** Accounts allowed, the owner's included (20 without it). */
  readonly maxAccounts?: number;
  /** Current time in UTC milliseconds (tests use a fake clock). */
  readonly now: () => number;
  /** Without it, /push/* answers 404 `push_not_configured`. */
  readonly push?: PushDeps;
  /** Without it, /photos* answers 404 `photos_not_configured`. */
  readonly photos?: PhotoDeps;
  /** Without it, /auth/invite-request answers 404 `invite_requests_off`. */
  readonly inviteRequests?: InviteRequestDeps;
  /** Without it, /mcp and /oauth/* don't exist (404). */
  readonly mcp?: McpDeps;
}

export interface AppEnv {
  Variables: {
    db: Client;
    /** The authenticated device (routes behind requireDevice). */
    device: DeviceRow;
    /** The key id its account is encrypted with, or null (same routes). */
    encKeyId: string | null;
  };
}

/** Parses the JSON request body, turning bad JSON into a 400. */
export async function readJson(c: Context<AppEnv>): Promise<unknown> {
  try {
    return await c.req.json<unknown>();
  } catch {
    throw badRequest('Request body must be valid JSON.');
  }
}

/** Reads a required string field, trimmed, within the given length. */
export function stringField(
  body: unknown,
  name: string,
  { min = 1, max = 200, trim = true } = {},
): string {
  const value =
    typeof body === 'object' && body !== null
      ? (body as Record<string, unknown>)[name]
      : undefined;
  const text = typeof value === 'string' && trim ? value.trim() : value;
  if (typeof text !== 'string' || text.length < min || text.length > max) {
    throw badRequest(`"${name}" must be a string of ${min}–${max} characters.`);
  }
  return text;
}

/** Reads an optional true/false field; false when absent. */
export function booleanField(body: unknown, name: string): boolean {
  const value =
    typeof body === 'object' && body !== null
      ? (body as Record<string, unknown>)[name]
      : undefined;
  if (value === undefined) return false;
  if (typeof value !== 'boolean') throw badRequest(`"${name}" must be true or false.`);
  return value;
}

/**
 * Everything that carries what people wrote goes through here: the device
 * must seal with the key its account uses (the `Taskwise-Key` header), or
 * with none if the account isn't encrypted. Otherwise 409 `encryption_key`.
 * Returns the account's key id.
 */
export function requireKey(c: Context<AppEnv>): string | null {
  const keyId = c.get('encKeyId');
  if ((c.req.header('taskwise-key') || null) !== keyId) throw encryptionKey();
  return keyId;
}

/**
 * The client address. Vercel (and most proxies) put the real client first
 * in X-Forwarded-For. A self-hosted server without a proxy in front can't
 * trust this header; the per-username login limit still applies there.
 */
export function clientIp(c: Context<AppEnv>): string {
  const forwarded = c.req.header('x-forwarded-for')?.split(',')[0]?.trim();
  return forwarded || c.req.header('x-real-ip') || 'unknown';
}
