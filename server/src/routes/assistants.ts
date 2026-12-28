import { Hono } from 'hono';

import type { AppDeps, AppEnv } from '../context.js';
import { ApiError } from '../errors.js';
import { log } from '../log.js';
import { resourceOf } from '../oauth/routes.js';
import { OAuthStore } from '../oauth/store.js';

/**
 * /assistants: what the signed-in person has connected (Claude, a local AI
 * bot), for Settings in the app. Connecting stays in the assistant; here a
 * connection can only be ended.
 */
export function assistantRoutes(deps: AppDeps) {
  const store = (db: AppEnv['Variables']['db'], accountId: number) => {
    const connections =
      deps.mcp && new OAuthStore(db, deps.now, resourceOf(deps.mcp), deps.mcp.accounts);
    if (!connections?.mayConnect(accountId)) {
      throw new ApiError(404, 'assistants_off', 'This server connects no assistants.');
    }
    return connections;
  };

  return new Hono<AppEnv>()
    .get('/assistants', async (c) => {
      const { accountId } = c.get('device');
      const connections = await store(c.get('db'), accountId).list(accountId);
      return c.json({
        // What to type into the assistant to connect it.
        url: resourceOf(deps.mcp!),
        assistants: connections.map((connection) => ({
          id: connection.id,
          app: connection.app,
          canWrite: connection.canWrite,
          canReadLists: connection.canReadLists,
          canReadSemesters: connection.canReadSemesters,
          createdAt: new Date(connection.createdAt).toISOString(),
          lastUsedAt:
            connection.lastUsedAt === null
              ? null
              : new Date(connection.lastUsedAt).toISOString(),
        })),
      });
    })
    .delete('/assistants/:id', async (c) => {
      const { accountId } = c.get('device');
      // Unknown or already ended: it's not connected, which is what was asked.
      await store(c.get('db'), accountId).revoke(accountId, c.req.param('id'));
      log('info', 'assistant_disconnected', { account: accountId });
      return c.json({});
    });
}
