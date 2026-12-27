import { createClient, type Client } from '@libsql/client';

import { usernameKey } from '../src/accounts.js';
import { createApp } from '../src/api.js';
import { hashPassword } from '../src/auth/password.js';
import type { InviteRequestDeps, PhotoDeps, PushDeps } from '../src/context.js';
import { migrate } from '../src/db/migrations.js';

export const setupSecret = 'test-setup-secret-0123456789';
export const cronSecret = 'test-cron-secret-0123456789';
export const password = 'a long password';

/** A fresh app on an in-memory database with a controllable clock. */
export async function testApp(
  start = Date.parse('2026-10-31T12:00:00.000Z'),
  {
    push,
    maxAccounts,
    photos,
    inviteRequests,
  }: {
    push?: PushDeps;
    maxAccounts?: number;
    photos?: PhotoDeps;
    inviteRequests?: InviteRequestDeps;
  } = {},
) {
  const db: Client = createClient({ url: ':memory:' });
  await migrate(db);
  const clock = { now: start };
  const app = createApp({
    db: async () => db,
    setupSecret,
    cronSecret,
    now: () => clock.now,
    ...(push ? { push } : {}),
    ...(photos ? { photos } : {}),
    ...(inviteRequests ? { inviteRequests } : {}),
    ...(maxAccounts === undefined ? {} : { maxAccounts }),
  });

  const request = async (
    method: string,
    path: string,
    { body, token, headers = {} }: {
      body?: unknown;
      token?: string;
      headers?: Record<string, string>;
    } = {},
  ) => {
    const response = await app.request(`/api/v1${path}`, {
      method,
      headers: {
        ...(body === undefined ? {} : { 'content-type': 'application/json' }),
        ...(token ? { authorization: `Bearer ${token}` } : {}),
        ...headers,
      },
      ...(body === undefined
        ? {}
        : { body: typeof body === 'string' ? body : JSON.stringify(body) }),
    });
    const text = await response.text();
    return {
      status: response.status,
      headers: response.headers,
      body: text ? (JSON.parse(text) as any) : undefined,
    };
  };

  const setup = () =>
    request('POST', '/auth/setup', {
      body: { setupSecret, username: 'owner', password },
    });

  const login = async (
    deviceId = 'device-1',
    type = 'linux',
    extra: Record<string, unknown> = {},
    username = 'owner',
  ) => {
    const response = await request('POST', '/auth/login', {
      body: {
        username,
        password,
        device: { id: deviceId, name: `Device ${deviceId}`, type, ...extra },
      },
    });
    return response.body.token as string;
  };

  /** Another person's account, with the same [password]; returns its id. */
  const addAccount = async (username: string) => {
    const result = await db.execute({
      sql: `INSERT INTO accounts (username, username_key, password_hash, created_at)
            VALUES (?, ?, ?, ?)`,
      args: [username, usernameKey(username), await hashPassword(password), clock.now],
    });
    return Number(result.lastInsertRowid);
  };

  return { app, db, clock, request, setup, login, addAccount };
}

/** A minimal valid record. */
export function record(id: string, updatedAt: string, extra: object = {}) {
  return { id, updatedAt, deleted: false, ...extra };
}
