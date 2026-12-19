/**
 * The programs that may ask for access (docs/claude-connector.md). They are
 * listed here instead of registering themselves: the server then has no
 * public address that writes to the database, and never fetches a URL a
 * stranger gave it.
 */

/** Claude on the web, the desktop and the phone: the address of its public description. */
export const claudeClientId = 'https://claude.ai/oauth/mcp-oauth-client-metadata';
export const claudeCallback = 'https://claude.ai/api/mcp/auth_callback';

/** Claude Code in a terminal, which listens on this computer for the answer. */
export const claudeCodeClientId = 'https://claude.ai/oauth/claude-code-client-metadata';

/** To type into Claude by hand ("Your own OAuth client"), should the address above ever change. */
export const fallbackClientId = 'taskwise-claude';

/**
 * An AI bot that runs on the person's own computer. The id is
 * public and proves nothing (no local program can keep a secret): what counts
 * is the password and the choice on the sign-in page.
 */
export const localAiClientId = 'taskwise-local-ai';

/** The assistants people know, each with the ids it signs in with. */
export type ConnectorApp = 'claude' | 'localAi';
export const clientIdsOf: Readonly<Record<ConnectorApp, readonly string[]>> = {
  claude: [claudeClientId, claudeCodeClientId, fallbackClientId],
  localAi: [localAiClientId],
};

/** Whose words a page uses; an unknown id gets Claude's. */
export const appOf = (clientId: string | null | undefined): ConnectorApp =>
  clientId === localAiClientId ? 'localAi' : 'claude';

export interface OAuthClient {
  /** The name on the sign-in page. */
  readonly name: string;
  readonly redirectUri: string;
  /** Where the answer goes, for the sign-in page and its form-action. */
  readonly redirectOrigin: string;
}

const inspectorCallbacks = [
  'http://localhost:6274/oauth/callback',
  'http://localhost:6274/oauth/callback/debug',
];

/** Plain http on this computer, any port (RFC 8252), and nothing but /callback. */
const loopbackCallback = /^http:\/\/(localhost|127\.0\.0\.1)(:\d{1,5})?\/callback$/;

/**
 * Any port, as RFC 8252 asks for (the usual one may be taken), but not
 * `localhost`, which it advises against.
 */
const localAiCallback = /^http:\/\/127\.0\.0\.1:\d{1,5}\/callback$/;

/**
 * The client with this id, if [redirectUri] is one of its own. [local]: the
 * server itself runs on this computer, so MCP Inspector may connect too.
 */
export function findClient(
  clientId: string,
  redirectUri: string,
  local: boolean,
): OAuthClient | undefined {
  const name = clientName(clientId, redirectUri, local);
  if (name === undefined || !URL.canParse(redirectUri)) return undefined;
  return { name, redirectUri, redirectOrigin: new URL(redirectUri).origin };
}

function clientName(clientId: string, uri: string, local: boolean): string | undefined {
  switch (clientId) {
    case claudeClientId:
      return uri === claudeCallback ? 'Claude' : undefined;
    case fallbackClientId:
      if (uri === claudeCallback) return 'Claude';
      return local && inspectorCallbacks.includes(uri) ? 'MCP Inspector' : undefined;
    case claudeCodeClientId:
      return loopbackCallback.test(uri) ? 'Claude Code' : undefined;
    case localAiClientId:
      return localAiCallback.test(uri) ? 'Local AI' : undefined;
    default:
      return undefined;
  }
}

/** Whether a client with this id exists at all (the token endpoint asks before anything else). */
export const isKnownClient = (clientId: string): boolean =>
  Object.values(clientIdsOf).some((ids) => ids.includes(clientId));
