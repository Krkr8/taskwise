import { Hono } from 'hono';
import { createMiddleware } from 'hono/factory';

import type { AppDeps, AppEnv, McpDeps } from '../context.js';
import { ApiError } from '../errors.js';
import { log } from '../log.js';
import { oauthRoutes } from '../oauth/routes.js';

/** Everything the connector adds to the server; registered only when it is switched on. */
export function connectorRoutes(deps: AppDeps, mcp: McpDeps) {
  const withDb = createMiddleware<AppEnv>(async (c, next) => {
    c.set('db', await deps.db());
    await next();
  });

  return new Hono<AppEnv>()
    .use('/oauth/*', withDb)
    .route('/', oauthRoutes(deps, mcp))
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
