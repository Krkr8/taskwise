import type { Client } from '@libsql/client';

import type { Change } from './records.js';

/**
 * Optional end-to-end encryption, per account (docs/encryption.md). Devices
 * seal what people wrote with a data key the server never sees. It knows only
 * the key's id, and the key itself wrapped with a passphrase and a recovery
 * code (`enc_wrapped`), for the person's next device.
 */

export interface Encryption {
  /** Null: this account isn't encrypted. */
  readonly keyId: string | null;
  readonly wrapped: unknown;
  /** Records not sealed yet (0 without encryption). */
  readonly remaining: number;
}

export async function encryptionOf(db: Client, accountId: number): Promise<Encryption> {
  const result = await db.execute({
    sql: 'SELECT enc_key_id, enc_wrapped FROM accounts WHERE id = ?',
    args: [accountId],
  });
  const row = result.rows[0];
  if (!row || row['enc_key_id'] === null) return { keyId: null, wrapped: null, remaining: 0 };
  return {
    keyId: String(row['enc_key_id']),
    wrapped: JSON.parse(String(row['enc_wrapped'])) as unknown,
    remaining: await countRecords(db, accountId, false),
  };
}

/** How many of the account's records are [sealed], or aren't. */
async function countRecords(db: Client, accountId: number, sealed: boolean): Promise<number> {
  const result = await db.execute({
    sql: `SELECT COUNT(*) AS n FROM records WHERE account_id = ? AND ${isSealed(sealed)}`,
    args: [accountId],
  });
  return Number(result.rows[0]!['n']);
}

const isSealed = (sealed: boolean) =>
  `json_extract(data, '$.enc') IS ${sealed ? 'NOT NULL' : 'NULL'}`;

/** Copies of what people wrote, besides the records. Devices upload the reminders again. */
const copies = ['backups', 'push_items', 'place_items'] as const;

/** Turns encryption on; false if it was on already. */
export async function turnOn(
  db: Client,
  accountId: number,
  keyId: string,
  wrapped: unknown,
): Promise<boolean> {
  const [update] = await db.batch(
    [
      {
        sql: `UPDATE accounts SET enc_key_id = ?, enc_wrapped = ?
              WHERE id = ? AND enc_key_id IS NULL`,
        args: [keyId, JSON.stringify(wrapped), accountId],
      },
      ...copies.map((table) => ({
        sql: `DELETE FROM ${table} WHERE account_id = ?
              AND (SELECT enc_key_id FROM accounts WHERE id = ?) IS ?`,
        args: [accountId, accountId, keyId],
      })),
    ],
    'write',
  );
  return update!.rowsAffected > 0;
}

/** Stores the same data key wrapped anew; false if the account uses another. */
export async function rewrap(
  db: Client,
  accountId: number,
  keyId: string,
  wrapped: unknown,
): Promise<boolean> {
  const result = await db.execute({
    sql: 'UPDATE accounts SET enc_wrapped = ? WHERE id = ? AND enc_key_id = ?',
    args: [JSON.stringify(wrapped), accountId, keyId],
  });
  return result.rowsAffected > 0;
}

/**
 * Stores records in their other form: sealed, or ([plain]) readable again.
 * Only records nobody changed since the device read them, and without a new
 * sequence number: for the other devices nothing changed. Returns how many
 * records are still in the old form, and null if the account uses another key.
 */
export async function swapForm(
  db: Client,
  accountId: number,
  keyId: string,
  changes: readonly Change[],
  plain: boolean,
  drop: readonly Dropped[] = [],
): Promise<number | null> {
  const results = await db.batch(
    [
      // Sealed so that nobody can open it: only while turning off.
      ...drop.map(({ type, id, updatedAtMs }) => ({
        sql: `DELETE FROM records
              WHERE account_id = ? AND type = ? AND id = ? AND updated_at = ?
                AND ${isSealed(true)}
                AND (SELECT enc_key_id FROM accounts WHERE id = ?) IS ?`,
        args: [accountId, type, id, updatedAtMs, accountId, keyId],
      })),
      ...changes.map(({ type, record, updatedAtMs }) => ({
        sql: `UPDATE records SET data = ?
              WHERE account_id = ? AND type = ? AND id = ? AND updated_at = ?
                AND deleted = ? AND updated_by_device IS ?
                AND (SELECT enc_key_id FROM accounts WHERE id = ?) IS ?`,
        args: [
          JSON.stringify(record),
          accountId,
          type,
          record.id,
          updatedAtMs,
          record.deleted ? 1 : 0,
          (record['updatedByDevice'] ?? null) as string | null,
          accountId,
          keyId,
        ],
      })),
      {
        // A backup made in between still shows what was sealed now.
        sql: `DELETE FROM backups WHERE account_id = ? AND ? > 0
              AND (SELECT enc_key_id FROM accounts WHERE id = ?) IS ?`,
        args: [accountId, plain ? 0 : changes.length, accountId, keyId],
      },
      { sql: 'SELECT enc_key_id FROM accounts WHERE id = ?', args: [accountId] },
    ],
    'write',
  );
  if (results.at(-1)!.rows[0]!['enc_key_id'] !== keyId) return null;
  return countRecords(db, accountId, plain);
}

/** A sealed record that doesn't open, to remove while turning off. */
export interface Dropped {
  readonly type: string;
  readonly id: string;
  readonly updatedAtMs: number;
}

/** Turns encryption off; false while any record is sealed. */
export async function turnOff(db: Client, accountId: number, keyId: string): Promise<boolean> {
  const [update] = await db.batch(
    [
      {
        sql: `UPDATE accounts SET enc_key_id = NULL, enc_wrapped = NULL
              WHERE id = ? AND enc_key_id = ?
                AND NOT EXISTS (SELECT 1 FROM records
                                WHERE account_id = ? AND ${isSealed(true)})`,
        args: [accountId, keyId, accountId],
      },
      ...deleteIfOff(copies, accountId),
      {
        // The sealed copies devices kept as proof while turning off.
        sql: `UPDATE records SET data = json_remove(data, '$.${sealedCopy}')
              WHERE account_id = ? AND json_extract(data, '$.${sealedCopy}') IS NOT NULL
                AND (SELECT enc_key_id FROM accounts WHERE id = ?) IS NULL`,
        args: [accountId, accountId],
      },
    ],
    'write',
  );
  return update!.rowsAffected > 0;
}

/** Where a record made readable keeps its sealed form (docs/encryption.md). */
const sealedCopy = 'encCopy';

/**
 * Starts over for someone who can't open their records any more: deletes
 * them and turns encryption off. False if it wasn't on.
 *
 * `purged_seq` stays as it is. Raising it would make the person's other
 * devices sync from 0, and delete the tasks they still have.
 */
export async function reset(db: Client, accountId: number): Promise<boolean> {
  const [update] = await db.batch(
    [
      {
        sql: `UPDATE accounts SET enc_key_id = NULL, enc_wrapped = NULL,
                enc_resets = enc_resets + 1
              WHERE id = ? AND enc_key_id IS NOT NULL`,
        args: [accountId],
      },
      {
        sql: `DELETE FROM records WHERE account_id = ? AND ${isSealed(true)}`,
        args: [accountId],
      },
      ...deleteIfOff(copies, accountId),
    ],
    'write',
  );
  return update!.rowsAffected > 0;
}

const deleteIfOff = (tables: readonly string[], accountId: number) =>
  tables.map((table) => ({
    sql: `DELETE FROM ${table} WHERE account_id = ?
          AND (SELECT enc_key_id FROM accounts WHERE id = ?) IS NULL`,
    args: [accountId, accountId],
  }));
