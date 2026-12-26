import type { Context } from 'hono';

import type { AccountRow } from '../accounts.js';
import { usernameKey } from '../accounts.js';
import { clientIp, type AppDeps, type AppEnv } from '../context.js';
import { ApiError } from '../errors.js';
import { log } from '../log.js';
import { verifyPassword } from './password.js';
import { LoginRateLimit } from './rateLimit.js';
import { secretsEqual } from './tokens.js';

/** The rate limit keys of a login or password check. */
export function loginKeys(c: Context<AppEnv>, username: string): string[] {
  return [`ip:${clientIp(c)}`, `user:${usernameKey(username)}`];
}

/** Throws 429 `rate_limited` after too many failures (see [LoginRateLimit]). */
export async function checkRateLimit(
  limit: LoginRateLimit,
  keys: readonly string[],
): Promise<void> {
  const waitMs = await limit.retryAfterMs(keys);
  if (waitMs <= 0) return;
  const seconds = Math.ceil(waitMs / 1000);
  throw new ApiError(
    429,
    'rate_limited',
    `Too many failed tries. Try again in ${Math.ceil(seconds / 60)} min.`,
    { 'Retry-After': String(seconds) },
  );
}

/**
 * Checks the server's setup secret, which makes the owner's account and
 * resets its password. A wrong one is 403 `forbidden` and counts as a failed
 * login, per address and for the secret itself, so it can't be guessed from
 * many addresses either.
 */
export async function confirmSetupSecret(
  c: Context<AppEnv>,
  deps: AppDeps,
  secret: string,
): Promise<void> {
  if (!deps.setupSecret) throw setupDisabled();
  const limit = new LoginRateLimit(c.get('db'), deps.now);
  const keys = [`ip:${clientIp(c)}`, 'setup-secret'];
  await checkRateLimit(limit, keys);
  if (!secretsEqual(secret, deps.setupSecret)) {
    await limit.recordFailure(keys);
    log('warn', 'setup_wrong_secret', { ip: clientIp(c) });
    throw new ApiError(403, 'forbidden', 'Wrong setup secret.');
  }
  await limit.reset(keys);
}

export const setupDisabled = () =>
  new ApiError(
    503,
    'setup_disabled',
    'Account setup is disabled: SETUP_SECRET is not set on the server.',
  );

/**
 * A signed-in person types their password again for something that matters.
 * A wrong one is 403 `wrong_password` (not 401, so the app doesn't take it as
 * "signed out") and counts as a failed login.
 */
export async function confirmPassword(
  c: Context<AppEnv>,
  deps: AppDeps,
  account: AccountRow,
  password: string,
): Promise<void> {
  const limit = new LoginRateLimit(c.get('db'), deps.now);
  const keys = loginKeys(c, account.username);
  await checkRateLimit(limit, keys);
  if (!(await verifyPassword(account.passwordHash, password))) {
    await limit.recordFailure(keys);
    throw new ApiError(403, 'wrong_password', 'Wrong password.');
  }
  await limit.reset(keys);
}
