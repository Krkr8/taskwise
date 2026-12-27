import { Hono, type Context } from 'hono';
import { bodyLimit } from 'hono/body-limit';
import { cors } from 'hono/cors';

import { AccountStore, type AccountRow } from '../accounts.js';
import { checkRateLimit, loginKeys } from '../auth/confirm.js';
import { verifyDummy, verifyPassword } from '../auth/password.js';
import { LoginRateLimit } from '../auth/rateLimit.js';
import { clientIp, type AppDeps, type AppEnv, type McpDeps } from '../context.js';
import { ApiError } from '../errors.js';
import { log } from '../log.js';
import {
  appOf,
  clientIdsOf,
  findClient,
  isKnownClient,
  type ConnectorApp,
  type OAuthClient,
} from './clients.js';
import {
  disconnectedPage,
  disconnectPage,
  messagePage,
  pageHeaders,
  pageTexts,
  signInPage,
  type Offer,
  type PageMessage,
} from './pages.js';
import { accessLifeMs, extraScopes, OAuthStore, scopes, type Tokens } from './store.js';

const maxFormBytes = 64 * 1024;

/** The connector's address, exactly as it is typed into Claude. */
export const resourceOf = (mcp: McpDeps): string => `${mcp.publicUrl}/mcp`;

export const resourceMetadataPath = '/.well-known/oauth-protected-resource/mcp';

/**
 * Signing in to the connector (OAuth 2.1 with PKCE, docs/claude-connector.md):
 * the server is its own sign-in service, with the same username and password
 * as the app. No cookies: the password and the "yes" are one request.
 */
export function oauthRoutes(deps: AppDeps, mcp: McpDeps) {
  const resource = resourceOf(mcp);
  const local = new URL(mcp.publicUrl).protocol === 'http:';
  const storeOf = (c: Context<AppEnv>) =>
    new OAuthStore(c.get('db'), deps.now, resource, mcp.accounts);

  const protectedResource = {
    resource,
    authorization_servers: [mcp.publicUrl],
    scopes_supported: scopes,
    bearer_methods_supported: ['header'],
    resource_name: 'Taskwise',
  };
  const authorizationServer = {
    issuer: mcp.publicUrl,
    authorization_endpoint: `${mcp.publicUrl}/oauth/authorize`,
    token_endpoint: `${mcp.publicUrl}/oauth/token`,
    scopes_supported: scopes,
    response_types_supported: ['code'],
    response_modes_supported: ['query'],
    grant_types_supported: ['authorization_code', 'refresh_token'],
    code_challenge_methods_supported: ['S256'],
    token_endpoint_auth_methods_supported: ['none'],
    client_id_metadata_document_supported: true,
    authorization_response_iss_parameter_supported: true,
  };

  /** Sends the browser back to the client, with the answer. */
  const back = (c: Context<AppEnv>, to: Authorization, answer: Record<string, string>) => {
    const url = new URL(to.client.redirectUri);
    for (const [name, value] of Object.entries(answer)) url.searchParams.set(name, value);
    if (to.state !== undefined) url.searchParams.set('state', to.state);
    url.searchParams.set('iss', mcp.publicUrl);
    c.header('Cache-Control', 'no-store');
    c.header('Referrer-Policy', 'no-referrer');
    // 303: the browser must not send the password on.
    return c.redirect(url.toString(), 303);
  };

  const showSignIn = (
    c: Context<AppEnv>,
    request: Authorization,
    options: {
      username?: string;
      access?: 'read' | 'write';
      more?: boolean;
      message?: PageMessage;
    } = {},
    status: 200 | 400 | 403 | 429 = 200,
    headers: Record<string, string> = {},
  ) => {
    const app = appOf(request.clientId);
    const t = pageTexts(c.req.header('accept-language'), app);
    return c.html(
      signInPage(t, {
        client: app === 'localAi' ? t.localAi : request.client.name,
        redirectHost: new URL(request.client.redirectUri).host,
        hidden: request.hidden,
        canWrite: request.scope.includes('tasks:write'),
        offers: offersOf(request.scope),
        ...options,
      }),
      status,
      { ...pageHeaders([request.client.redirectOrigin]), ...headers },
    );
  };

  const showMessage = (
    c: Context<AppEnv>,
    message: PageMessage,
    status: 400 | 403,
    app?: ConnectorApp,
  ) =>
    c.html(
      messagePage(pageTexts(c.req.header('accept-language'), app), message),
      status,
      pageHeaders(),
    );

  const publicJson = cors({ origin: '*', allowMethods: ['GET', 'POST', 'OPTIONS'], maxAge: 86400 });
  const limited = bodyLimit({
    maxSize: maxFormBytes,
    onError: (c) => c.json({ error: 'invalid_request', error_description: 'Request too large.' }, 413),
  });

  return new Hono<AppEnv>()
    .use('/.well-known/oauth-protected-resource', publicJson)
    .use(resourceMetadataPath, publicJson)
    .use('/.well-known/oauth-authorization-server', publicJson)
    .use('/oauth/token', publicJson)
    .use('/oauth/authorize', limited)
    .use('/oauth/token', limited)
    .use('/oauth/disconnect', limited)
    .get('/.well-known/oauth-protected-resource', (c) => c.json(protectedResource))
    .get(resourceMetadataPath, (c) => c.json(protectedResource))
    .get('/.well-known/oauth-authorization-server', (c) => c.json(authorizationServer))

    .get('/oauth/authorize', (c) => {
      const params = new URL(c.req.url).searchParams;
      const request = readAuthorization(params, resource, local);
      if (request === undefined) {
        return showMessage(c, 'bad_request', 400, appOf(params.get('client_id')));
      }
      if (request.error !== undefined) return back(c, request, { error: request.error });
      return showSignIn(c, request);
    })

    .post('/oauth/authorize', async (c) => {
      const form = await readForm(c);
      const request = form && readAuthorization(form, resource, local);
      if (!request) return showMessage(c, 'bad_request', 400, appOf(form?.get('client_id')));
      if (request.error !== undefined) return back(c, request, { error: request.error });
      if (form.get('decision') === 'deny') return back(c, request, { error: 'access_denied' });
      const access = form.get('access');
      const more = form.get('more') === 'yes';
      const username = form.get('username') ?? '';
      if (access !== 'read' && access !== 'write') {
        return showSignIn(c, request, { username, more, message: 'choose' }, 400);
      }

      const signedIn = await signIn(c, deps, username, form.get('password') ?? '');
      if ('retryAfter' in signedIn) {
        return showSignIn(c, request, { username, access, more, message: 'rate_limited' }, 429, {
          'Retry-After': signedIn.retryAfter,
        });
      }
      const { account } = signedIn;
      if (!account) {
        return showSignIn(c, request, { username, access, more, message: 'wrong_password' }, 403);
      }
      const store = storeOf(c);
      const refused = account.removedAt !== null
        ? 'removed'
        : account.pausedAt !== null
          ? 'paused'
          : account.encKeyId !== null
            ? 'encrypted'
            : store.mayConnect(account.id)
              ? undefined
              : 'not_allowed';
      if (refused) return showMessage(c, refused, 403, appOf(request.clientId));

      const scope = request.scope.filter(
        (s) => (access === 'write' || s.endsWith(':read')) && (more || !extraScopes.includes(s)),
      );
      if (scope.length === 0) return back(c, request, { error: 'invalid_scope' });
      const code = await store.approve(account, {
        clientId: request.clientId,
        redirectUri: request.client.redirectUri,
        codeChallenge: request.codeChallenge,
        scope: scope.join(' '),
      });
      log('info', 'connector_approved', {
        account: account.id,
        client: request.client.name,
        write: scope.includes('tasks:write'),
        lists: scope.includes('lists:read'),
        semesters: scope.includes('semesters:read'),
      });
      return back(c, request, { code });
    })

    .post('/oauth/token', async (c) => {
      c.header('Cache-Control', 'no-store');
      const fail = (error: string, description: string) =>
        c.json({ error, error_description: description }, 400);
      const form = await readForm(c);
      if (!form) return fail('invalid_request', 'Send one form-encoded value per parameter.');
      const clientId = form.get('client_id') ?? '';
      if (!isKnownClient(clientId)) return fail('invalid_client', 'Unknown client.');
      if (form.has('resource') && form.get('resource') !== resource) {
        return fail('invalid_target', `This server only has ${resource}.`);
      }

      const store = storeOf(c);
      let tokens: Tokens | 'scope' | undefined;
      switch (form.get('grant_type')) {
        case 'authorization_code': {
          const code = form.get('code');
          const verifier = form.get('code_verifier');
          const redirectUri = form.get('redirect_uri');
          if (!code || !verifier || !redirectUri) {
            return fail('invalid_request', 'code, code_verifier and redirect_uri are required.');
          }
          tokens = await store.exchangeCode({ code, clientId, redirectUri, verifier });
          break;
        }
        case 'refresh_token': {
          const refreshToken = form.get('refresh_token');
          if (!refreshToken) return fail('invalid_request', 'refresh_token is required.');
          tokens = await store.refresh({
            refreshToken,
            clientId,
            scope: form.get('scope') ?? undefined,
          });
          break;
        }
        default:
          return fail('unsupported_grant_type', 'Use authorization_code or refresh_token.');
      }
      if (tokens === 'scope') return fail('invalid_scope', 'More than was allowed.');
      if (!tokens) return fail('invalid_grant', 'Not valid any more. Connect again.');
      return c.json({
        access_token: tokens.accessToken,
        token_type: 'Bearer',
        expires_in: accessLifeMs / 1000,
        refresh_token: tokens.refreshToken,
        scope: tokens.scope,
      });
    })

    .get('/oauth/disconnect', (c) =>
      c.html(disconnectPage(pageTexts(c.req.header('accept-language'))), 200, pageHeaders()),
    )
    .post('/oauth/disconnect', async (c) => {
      const t = pageTexts(c.req.header('accept-language'));
      const form = await readForm(c);
      if (!form) return showMessage(c, 'bad_request', 400);
      const username = form.get('username') ?? '';
      // A page opened before there was a choice sends none, and ends everything.
      const app = form.get('app') ?? 'all';
      if (app !== 'claude' && app !== 'localAi' && app !== 'all') {
        return c.html(disconnectPage(t, { username, message: 'which' }), 400, pageHeaders());
      }
      const signedIn = await signIn(c, deps, username, form.get('password') ?? '');
      if ('retryAfter' in signedIn) {
        return c.html(disconnectPage(t, { username, app, message: 'rate_limited' }), 429, {
          ...pageHeaders(),
          'Retry-After': signedIn.retryAfter,
        });
      }
      if (!signedIn.account) {
        return c.html(disconnectPage(t, { username, app, message: 'wrong_password' }), 403, pageHeaders());
      }
      await storeOf(c).disconnect(
        signedIn.account.id,
        app === 'all' ? undefined : clientIdsOf[app],
      );
      log('info', 'connector_disconnected', { account: signedIn.account.id, app });
      return c.html(disconnectedPage(t, app), 200, pageHeaders());
    });
}

/** What the box on the sign-in page adds to the tasks, if the program asks for any of it. */
function offersOf(scope: readonly string[]): Offer | undefined {
  const lists = scope.includes('lists:read');
  const semesters = scope.includes('semesters:read');
  return lists ? (semesters ? 'both' : 'lists') : semesters ? 'semesters' : undefined;
}

/** A checked request for access. With [error], the client made a mistake it should hear about. */
interface Authorization {
  readonly client: OAuthClient;
  readonly clientId: string;
  readonly codeChallenge: string;
  readonly scope: readonly string[];
  readonly state: string | undefined;
  readonly hidden: Readonly<Record<string, string>>;
  readonly error?: string;
}

const authorizationFields = [
  'response_type',
  'client_id',
  'redirect_uri',
  'code_challenge',
  'code_challenge_method',
  'state',
  'scope',
  'resource',
] as const;

/**
 * Reads the parameters of /oauth/authorize, from its address or its form.
 * Undefined when the client or its callback isn't known (or is there twice):
 * then nobody may be redirected anywhere.
 */
function readAuthorization(
  params: URLSearchParams,
  resource: string,
  local: boolean,
): Authorization | undefined {
  if (authorizationFields.some((name) => params.getAll(name).length > 1)) return undefined;
  const clientId = params.get('client_id') ?? '';
  const client = findClient(clientId, params.get('redirect_uri') ?? '', local);
  if (!client) return undefined;

  const codeChallenge = params.get('code_challenge') ?? '';
  const asked = (params.get('scope') ?? '').split(' ').filter(Boolean);
  const all = scopes.filter((s) => asked.length === 0 || asked.includes(s));
  // The rest comes only on top of the tasks.
  const scope = all.includes('tasks:read') ? all : all.filter((s) => !extraScopes.includes(s));
  const error =
    params.get('response_type') !== 'code'
      ? 'unsupported_response_type'
      : params.get('code_challenge_method') !== 'S256' ||
          !/^[A-Za-z0-9_-]{43}$/.test(codeChallenge)
        ? 'invalid_request'
        : params.has('resource') && params.get('resource') !== resource
          ? 'invalid_target'
          : scope.length === 0
            ? 'invalid_scope'
            : undefined;
  return {
    client,
    clientId,
    codeChallenge,
    scope,
    state: params.get('state') ?? undefined,
    hidden: Object.fromEntries(
      authorizationFields.flatMap((name) => {
        const value = params.get(name);
        return value === null ? [] : [[name, value]];
      }),
    ),
    ...(error === undefined ? {} : { error }),
  };
}

/** The form a request carries; undefined if it isn't one, or repeats a field. */
async function readForm(c: Context<AppEnv>): Promise<URLSearchParams | undefined> {
  const type = c.req.header('content-type')?.split(';')[0]?.trim().toLowerCase();
  if (type !== 'application/x-www-form-urlencoded') return undefined;
  const form = new URLSearchParams(await c.req.text());
  const names = [...form.keys()];
  return new Set(names).size === names.length ? form : undefined;
}

/**
 * Checks a username and password like the app's login does, counting wrong
 * ones together with it. Unlike there, a removed account is found too, so the
 * page can say why it won't connect.
 */
async function signIn(
  c: Context<AppEnv>,
  deps: AppDeps,
  username: string,
  password: string,
): Promise<{ account: AccountRow | undefined } | { retryAfter: string }> {
  const db = c.get('db');
  const limit = new LoginRateLimit(db, deps.now);
  const keys = loginKeys(c, username.slice(0, 100));
  try {
    await checkRateLimit(limit, keys);
  } catch (error) {
    if (!(error instanceof ApiError) || error.code !== 'rate_limited') throw error;
    return { retryAfter: error.headers['Retry-After'] ?? '900' };
  }
  const fits = username.length <= 100 && password.length <= 1024;
  const account = fits
    ? await new AccountStore(db, deps.now).findByUsername(username)
    : undefined;
  let ok = false;
  if (account) ok = await verifyPassword(account.passwordHash, password);
  else await verifyDummy(fits ? password : '');
  if (!ok) {
    await limit.recordFailure(keys);
    log('warn', 'connector_login_failed', { ip: clientIp(c) });
    return { account: undefined };
  }
  await limit.reset(keys);
  return { account };
}
