import type { S3Settings } from './photos/storage.js';

/** Server configuration. It comes only from environment variables (SPEC.md §0 rule 8). */
export interface Config {
  /** libSQL URL: `libsql://…turso.io` on Turso, `file:taskwise.db` locally. */
  readonly databaseUrl: string | undefined;
  readonly databaseAuthToken: string | undefined;
  /** Needed once to create the account; setup is disabled without it. */
  readonly setupSecret: string | undefined;
  /** Vercel Cron sends it as `Authorization: Bearer <secret>`. */
  readonly cronSecret: string | undefined;
  /** Most accounts allowed, the owner's included; unset: 20. */
  readonly maxAccounts: number | undefined;
  /** Web Push (VAPID) keys; set only when all three variables are. */
  readonly vapid: VapidConfig | undefined;
  /** Photo storage (S3, e.g. Cloudflare R2); set only when the endpoint, bucket and keys are. */
  readonly photos: PhotoConfig | undefined;
  /** The Claude connector; set only when MCP_PUBLIC_URL is a usable address. */
  readonly mcp: McpConfig | undefined;
  /** Invite requests by email; set only when RESEND_API_KEY and INVITE_REQUESTS_TO are. */
  readonly inviteRequests: InviteRequestConfig | undefined;
}

export interface InviteRequestConfig {
  readonly resendApiKey: string;
  /** The owner's email address, which gets the requests. */
  readonly to: string;
  /** INVITE_REQUESTS_FROM: the sender, for a domain of one's own. */
  readonly from: string | undefined;
}

export interface McpConfig {
  /** The server's address as an origin, such as `https://tasks.example.com`. */
  readonly publicUrl: string;
  /** MCP_ACCOUNTS: the account ids that may connect; unset: every account. */
  readonly accounts?: readonly number[];
}

export interface PhotoConfig extends S3Settings {
  /** Bytes each account may use (PHOTO_QUOTA_MB, 250 MB by default). */
  readonly quotaBytes: number;
}

export interface VapidConfig {
  readonly publicKey: string;
  readonly privateKey: string;
  /** `mailto:` an email address, or the site's https URL. */
  readonly subject: string;
}

/** Reads [Config] from [env], treating empty values as unset. */
export function configFromEnv(
  env: Record<string, string | undefined> = process.env,
): Config {
  const value = (name: string): string | undefined => {
    const raw = env[name]?.trim();
    return raw ? raw : undefined;
  };
  const publicKey = value('VAPID_PUBLIC_KEY');
  const privateKey = value('VAPID_PRIVATE_KEY');
  const subject = value('VAPID_SUBJECT');
  const maxAccounts = value('MAX_ACCOUNTS');
  const endpoint = value('PHOTOS_S3_ENDPOINT');
  const bucket = value('PHOTOS_S3_BUCKET');
  const accessKeyId = value('PHOTOS_S3_ACCESS_KEY_ID');
  const secretAccessKey = value('PHOTOS_S3_SECRET_ACCESS_KEY');
  const quotaMb = value('PHOTO_QUOTA_MB');
  const mcpUrl = mcpOrigin(value('MCP_PUBLIC_URL'));
  const mcpAccounts = value('MCP_ACCOUNTS');
  const resendApiKey = value('RESEND_API_KEY');
  const requestsTo = value('INVITE_REQUESTS_TO');
  return {
    inviteRequests:
      resendApiKey && requestsTo
        ? { resendApiKey, to: requestsTo, from: value('INVITE_REQUESTS_FROM') }
        : undefined,
    mcp: mcpUrl
      ? {
          publicUrl: mcpUrl,
          // Anything that isn't an id lets nobody in, rather than everybody.
          ...(mcpAccounts
            ? {
                accounts: mcpAccounts
                  .split(',')
                  .map((id) => id.trim())
                  .filter((id) => /^[1-9]\d{0,8}$/.test(id))
                  .map(Number),
              }
            : {}),
        }
      : undefined,
    photos:
      endpoint && bucket && accessKeyId && secretAccessKey
        ? {
            endpoint: endpoint.replace(/\/+$/, ''),
            bucket,
            accessKeyId,
            secretAccessKey,
            region: value('PHOTOS_S3_REGION') ?? 'auto',
            quotaBytes:
              (quotaMb && /^[1-9]\d{0,6}$/.test(quotaMb) ? Number(quotaMb) : 250) * 1024 * 1024,
          }
        : undefined,
    vapid:
      publicKey && privateKey && subject
        ? { publicKey, privateKey, subject }
        : undefined,
    databaseUrl: value('DATABASE_URL'),
    databaseAuthToken: value('DATABASE_AUTH_TOKEN'),
    setupSecret: value('SETUP_SECRET'),
    cronSecret: value('CRON_SECRET'),
    maxAccounts:
      maxAccounts && /^[1-9]\d{0,5}$/.test(maxAccounts) ? Number(maxAccounts) : undefined,
  };
}

/**
 * The origin in [url]; undefined (the connector stays off) unless it is just
 * an origin, with https, or http on this computer.
 */
function mcpOrigin(url: string | undefined): string | undefined {
  if (url === undefined || !URL.canParse(url)) return undefined;
  const { protocol, hostname, origin, href } = new URL(url);
  const local = protocol === 'http:' && ['localhost', '127.0.0.1'].includes(hostname);
  return href === `${origin}/` && (protocol === 'https:' || local) ? origin : undefined;
}
