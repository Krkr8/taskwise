import { createClient, type Client } from '@libsql/client';

import { ApiError } from '../errors.js';
import { migrate } from './migrations.js';

/**
 * Lazily opens the database and runs migrations once per server instance
 * (a Vercel function instance, or the Node process).
 */
export class Database {
  #ready: Promise<Client> | undefined;

  constructor(
    private readonly open: () => Client,
    /** A file on this computer (self-hosting), not Turso. */
    private readonly local = false,
  ) {}

  /** Opens a libSQL database from a URL (`libsql://…`, `file:…`, `:memory:`). */
  static fromUrl(url: string | undefined, authToken?: string): Database {
    return new Database(() => {
      if (!url) {
        throw new ApiError(
          500,
          'not_configured',
          'DATABASE_URL is not set on the server.',
        );
      }
      return createClient(authToken ? { url, authToken } : { url });
    }, url?.startsWith('file:') ?? false);
  }

  /** The migrated client. A failed open is retried on the next call. */
  client(): Promise<Client> {
    this.#ready ??= (async () => {
      const client = this.open();
      // What is overwritten or deleted is zeroed in the file, so a task made
      // unreadable by encryption doesn't linger there (docs/encryption.md).
      // The client keeps one connection, so this holds for all of them.
      if (this.local) await client.execute('PRAGMA secure_delete = ON');
      await migrate(client);
      return client;
    })().catch((error: unknown) => {
      this.#ready = undefined;
      throw error;
    });
    return this.#ready;
  }
}
