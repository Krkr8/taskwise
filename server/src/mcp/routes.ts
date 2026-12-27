import { Hono } from 'hono';
import { bodyLimit } from 'hono/body-limit';
import { cors } from 'hono/cors';
import { createMiddleware } from 'hono/factory';
import type { Client } from '@libsql/client';

import { countRequest } from '../auth/requestLimit.js';
import { bearerToken } from '../auth/tokens.js';
import type { AppDeps, AppEnv, McpDeps } from '../context.js';
import { ApiError } from '../errors.js';
import { log } from '../log.js';
import { oauthRoutes, resourceMetadataPath, resourceOf } from '../oauth/routes.js';
import { OAuthStore, scopes } from '../oauth/store.js';

const maxBodyBytes = 256 * 1024;
const defaultCallLimit = 300;
const callWindowMs = 10 * 60 * 1000;

/** Everything the connector adds to the server; registered only when it is switched on. */
export function connectorRoutes(deps: AppDeps, mcp: McpDeps) {
  const withDb = createMiddleware<AppEnv>(async (c, next) => {
    c.set('db', await deps.db());
    await next();
  });

  // Web pages that may call /mcp. Claude calls it from its servers, without
  // an Origin; MCP Inspector from a page on this computer.
  const local = mcp.publicUrl.startsWith('http:');
  const allowedOrigin = (origin: string) =>
    [mcp.publicUrl, 'https://claude.ai', 'https://claude.com'].includes(origin) ||
    (local && /^http:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/.test(origin));

  /** 401 with the address of the sign-in (RFC 9728), which is how Claude finds it. */
  const challenge = (error?: string) =>
    [
      `Bearer resource_metadata="${mcp.publicUrl}${resourceMetadataPath}"`,
      `scope="${scopes.join(' ')}"`,
      ...(error ? [`error="${error}"`] : []),
    ].join(', ');

  return new Hono<AppEnv>()
    .use(
      '/mcp',
      cors({
        origin: (origin) => (allowedOrigin(origin) ? origin : null),
        allowMethods: ['POST', 'OPTIONS'],
        exposeHeaders: ['WWW-Authenticate', 'Retry-After'],
        maxAge: 86400,
      }),
    )
    .use(
      '/mcp',
      bodyLimit({
        maxSize: maxBodyBytes,
        onError: () => {
          throw new ApiError(413, 'payload_too_large', 'Request too large.');
        },
      }),
    )
    .use('/mcp', withDb)
    .use('/oauth/*', withDb)
    .route('/', oauthRoutes(deps, mcp))
    .post('/mcp', async (c) => {
      c.header('Cache-Control', 'no-store');
      const origin = c.req.header('origin');
      if (origin !== undefined && !allowedOrigin(origin)) {
        throw new ApiError(403, 'forbidden', 'This site may not use the connector.');
      }
      const db = c.get('db');
      const token = bearerToken(c.req.header('authorization'));
      const access = token
        ? await new OAuthStore(db, deps.now, resourceOf(mcp), mcp.accounts).findAccess(token)
        : undefined;
      if (!access) {
        throw new ApiError(401, 'unauthorized', 'Sign in to use this connector.', {
          'WWW-Authenticate': challenge(token ? 'invalid_token' : undefined),
        });
      }
      const waitMs = await countCall(
        db,
        access.accountId,
        deps.now(),
        mcp.callLimit ?? defaultCallLimit,
      );
      if (waitMs > 0) {
        throw new ApiError(429, 'rate_limited', 'Too many calls. Try again in a few minutes.', {
          'Retry-After': String(Math.ceil(waitMs / 1000)),
        });
      }
      // Loaded only here, so that syncing doesn't wait for it on a cold start.
      const { handleMcp } = await import('./server.js');
      return handleMcp(c.req.raw, db, access, deps.now, deps.push?.scheduler);
    })
    .on(['GET', 'DELETE'], '/mcp', (c) =>
      c.json({ error: 'method_not_allowed' }, 405, { Allow: 'POST' }),
    )
    .onError((error, c) => {
      if (error instanceof ApiError) {
        return c.json(
          { error: error.code, error_description: error.message },
          error.status,
          error.headers,
        );
      }
      // Only the kind of error: its message could quote a task.
      log('error', 'connector_unhandled', { path: c.req.path, error: error.name });
      return c.json({ error: 'server_error', error_description: 'Internal server error.' }, 500);
    });
}

/**
 * Counts one call for [accountId]; returns the milliseconds to wait once it
 * has made more than [max] in this window, else 0.
 */
const countCall = (db: Client, accountId: number, now: number, max: number): Promise<number> =>
  countRequest(db, `mcp:a${accountId}`, now, max, callWindowMs);
