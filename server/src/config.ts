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
  return {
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
