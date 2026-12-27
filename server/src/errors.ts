import type { ContentfulStatusCode } from 'hono/utils/http-status';

/** Machine-readable error codes; documented in docs/sync-api.md. */
export type ErrorCode =
  | 'bad_request'
  | 'unauthorized'
  | 'forbidden'
  | 'wrong_password'
  | 'account_paused'
  | 'account_limit'
  | 'username_taken'
  | 'link_invalid'
  | 'invite_requests_off'
  | 'email_failed'
  | 'owner_only'
  | 'not_found'
  | 'conflict'
  | 'encryption_key'
  | 'payload_too_large'
  | 'rate_limited'
  | 'resync_required'
  | 'setup_disabled'
  | 'not_configured'
  | 'push_not_configured'
  | 'push_failed'
  | 'photos_not_configured'
  | 'assistants_off'
  | 'photo_too_large'
  | 'quota_full'
  | 'not_uploaded'
  | 'storage_failed'
  | 'internal';

/** An error that becomes a JSON response `{error: {code, message}}`. */
export class ApiError extends Error {
  constructor(
    readonly status: ContentfulStatusCode,
    readonly code: ErrorCode,
    message: string,
    readonly headers: Record<string, string> = {},
  ) {
    super(message);
  }
}

/** Not 401: the app would take that as "signed out" and forget its token. */
export const accountPaused = (): ApiError =>
  new ApiError(
    403,
    'account_paused',
    "This account is paused. Ask the person who runs the server.",
  );

/** What the device seals with isn't what the account uses (sync/encryption.ts). */
export const encryptionKey = (): ApiError =>
  new ApiError(
    409,
    'encryption_key',
    'This account is encrypted, or no longer is. Update Taskwise on this device, or enter your encryption key.',
  );

export const badRequest = (message: string): ApiError =>
  new ApiError(400, 'bad_request', message);
