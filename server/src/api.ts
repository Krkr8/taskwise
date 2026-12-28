import { Hono } from 'hono';
import { bodyLimit } from 'hono/body-limit';
import { cors } from 'hono/cors';
import { createMiddleware } from 'hono/factory';

import { requireDevice } from './auth/middleware.js';
import type { AppDeps, AppEnv } from './context.js';
import { ApiError } from './errors.js';
import { log } from './log.js';
import { connectorRoutes } from './mcp/routes.js';
import { assistantRoutes } from './routes/assistants.js';
import { authRoutes } from './routes/auth.js';
import { cronRoutes } from './routes/cron.js';
import { askDeviceLinkRoutes, deviceLinkRoutes } from './routes/deviceLinks.js';
import { deviceRoutes } from './routes/devices.js';
import { encryptionRoutes } from './routes/encryption.js';
import { healthRoutes } from './routes/health.js';
import { inviteRequestRoutes } from './routes/inviteRequests.js';
import { linkRoutes } from './routes/links.js';
import { passwordRoutes, peopleRoutes } from './routes/people.js';
import { photoRoutes } from './routes/photos.js';
import { placeCallRoutes, placeRoutes } from './routes/places.js';
import { pushRoutes } from './routes/push.js';
import { pushActionRoutes } from './routes/pushActions.js';
import { syncRoutes } from './routes/sync.js';
import { apiBasePath } from './version.js';

export type { AppDeps } from './context.js';

/** Largest request body accepted (a full push of 500 changes fits easily). */
export const maxBodyBytes = 1024 * 1024;

/**
 * The Taskwise sync server. It reads no environment variables itself, so
 * the Vercel entry (index.ts), the Node entry (node.ts) and tests can each
 * pass their own [AppDeps]. API reference: docs/sync-api.md.
 */
export function createApp(deps: AppDeps): Hono<AppEnv> {
  const withDb = createMiddleware<AppEnv>(async (c, next) => {
    c.set('db', await deps.db());
    await next();
  });

  const api = new Hono<AppEnv>()
    .use(
      bodyLimit({
        maxSize: maxBodyBytes,
        onError: () => {
          throw new ApiError(
            413,
            'payload_too_large',
            `Request body is larger than ${maxBodyBytes} bytes.`,
          );
        },
      }),
    )
    .route('/', healthRoutes(deps))
    .use(withDb)
    .route('/', authRoutes(deps))
    .route('/', linkRoutes(deps))
    .route('/', inviteRequestRoutes(deps))
    .route('/', askDeviceLinkRoutes(deps))
    .route('/', cronRoutes(deps))
    .route('/', placeCallRoutes(deps))
    .route('/', pushActionRoutes(deps))
    .use(requireDevice(deps))
    .route('/', deviceLinkRoutes(deps))
    .route('/', deviceRoutes(deps))
    .route('/', passwordRoutes(deps))
    .route('/', peopleRoutes(deps))
    .route('/', pushRoutes(deps))
    .route('/', placeRoutes(deps))
    .route('/', encryptionRoutes(deps))
    .route('/', assistantRoutes(deps))
    .route('/', photoRoutes(deps))
    .route('/', syncRoutes(deps));

  const root = new Hono<AppEnv>();
  // Ahead of everything else, at exact addresses and with its own CORS,
  // errors and limits, so the sync API is the same with and without it.
  if (deps.mcp) root.route('/', connectorRoutes(deps, deps.mcp));

  // The web app runs on another origin. Auth is a bearer token in the
  // Authorization header (no cookies), so any origin is fine.
  return root
    .use(
      cors({
        origin: '*',
        allowMethods: ['GET', 'POST', 'PATCH', 'PUT', 'DELETE', 'OPTIONS'],
        allowHeaders: ['Authorization', 'Content-Type', 'Taskwise-Key'],
        // The app reads it on a 429 to say when to try again.
        exposeHeaders: ['Retry-After'],
        maxAge: 86400,
      }),
    )
    .route(apiBasePath, api)
    .notFound((c) =>
      c.json({ error: { code: 'not_found', message: 'No such endpoint.' } }, 404),
    )
    .onError((error, c) => {
      if (error instanceof ApiError) {
        return c.json(
          { error: { code: error.code, message: error.message } },
          error.status,
          error.headers,
        );
      }
      log('error', 'unhandled', {
        method: c.req.method,
        // A place link's address is a secret.
        path: c.req.path.replace(/\/place\/.*/, '/place/…'),
        message: error.message,
      });
      return c.json(
        { error: { code: 'internal', message: 'Internal server error.' } },
        500,
      );
    });
}
