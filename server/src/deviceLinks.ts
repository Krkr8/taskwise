import { randomInt } from 'node:crypto';

import type { Client, Row } from '@libsql/client';

import { hashToken, newToken } from './auth/tokens.js';
import {
  DeviceStore,
  findDeviceByToken,
  type DeviceRow,
  type NewDevice,
} from './devices.js';

/**
 * Links that add a device to the account of the device that made them, once
 * that device agrees (M28):
 *
 * 1. A signed-in device makes a link ([DeviceLinkStore.create]).
 * 2. The new device opens it and asks to be let in ([askWithLink]). It gets
 *    a token that is good for nothing yet, and a number both devices show.
 * 3. The first device says yes ([DeviceLinkStore.approve]): only now is the
 *    new device registered, with the token it already has.
 *
 * Only hashes of the link and of the token are stored. A link takes one
 * asking device, and stops working after [deviceLinkMaxAgeMs].
 */
export const deviceLinkMaxAgeMs = 10 * 60 * 1000;

/** The first device has at least this long to answer. */
export const answerMinMs = 2 * 60 * 1000;

export interface DeviceLinkRow {
  readonly id: number;
  readonly accountId: number;
  /** The device that made it, which is the one that answers. */
  readonly madeBy: string;
  readonly expiresAt: number;
  /** Who asks, with the hash of the token it waits with. */
  readonly asking: { device: NewDevice; tokenHash: string; code: string } | undefined;
  readonly approved: boolean;
}

const columns =
  'id, account_id, made_by, expires_at, device, device_token_hash, code, approved_at';

function fromRow(row: Row): DeviceLinkRow {
  return {
    id: Number(row['id']),
    accountId: Number(row['account_id']),
    madeBy: String(row['made_by']),
    expiresAt: Number(row['expires_at']),
    asking:
      row['device_token_hash'] === null
        ? undefined
        : {
            device: JSON.parse(String(row['device'])) as NewDevice,
            tokenHash: String(row['device_token_hash']),
            code: String(row['code']),
          },
    approved: row['approved_at'] !== null,
  };
}

/** The links one signed-in device made: nobody else sees or answers them. */
export class DeviceLinkStore {
  constructor(
    private readonly db: Client,
    private readonly now: () => number,
    private readonly accountId: number,
    private readonly deviceId: string,
  ) {}

  /** A new link; this device's earlier one stops working. */
  async create(): Promise<{ id: number; token: string; expiresAt: number }> {
    const token = newToken();
    const now = this.now();
    const expiresAt = now + deviceLinkMaxAgeMs;
    const results = await this.db.batch(
      [
        {
          sql: 'DELETE FROM device_links WHERE account_id = ? AND made_by = ?',
          args: [this.accountId, this.deviceId],
        },
        {
          sql: `INSERT INTO device_links
                  (account_id, made_by, token_hash, created_at, expires_at)
                VALUES (?, ?, ?, ?, ?)`,
          args: [this.accountId, this.deviceId, hashToken(token), now, expiresAt],
        },
      ],
      'write',
    );
    return { id: Number(results[1]!.lastInsertRowid), token, expiresAt };
  }

  /** The link, unless it is too old. */
  async find(id: number): Promise<DeviceLinkRow | undefined> {
    const result = await this.db.execute({
      sql: `SELECT ${columns} FROM device_links
            WHERE account_id = ? AND made_by = ? AND id = ? AND expires_at > ?`,
      args: [this.accountId, this.deviceId, id, this.now()],
    });
    const row = result.rows[0];
    return row ? fromRow(row) : undefined;
  }

  /**
   * Lets the asking device in, and returns it. Undefined if there is none
   * or the link doesn't work any more. Saying yes twice changes nothing.
   */
  async approve(id: number): Promise<DeviceRow | undefined> {
    const link = await this.find(id);
    if (!link?.asking) return undefined;
    const devices = new DeviceStore(this.db, this.now, this.accountId);
    const { device, tokenHash } = link.asking;
    if (link.approved) return devices.find(device.id);
    // In this order: stopped halfway, the first device can say yes again.
    const row = await devices.register(device, tokenHash);
    await this.db.execute({
      sql: 'UPDATE device_links SET approved_at = ? WHERE account_id = ? AND id = ?',
      args: [this.now(), this.accountId, id],
    });
    return row;
  }

  /** Says no, or takes the link back. A device already let in stays in. */
  async cancel(id: number): Promise<void> {
    await this.db.execute({
      sql: `DELETE FROM device_links
            WHERE account_id = ? AND made_by = ? AND id = ? AND approved_at IS NULL`,
      args: [this.accountId, this.deviceId, id],
    });
  }
}

/**
 * [device] asks to be let in with the link [linkToken]. Returns the token it
 * waits with; undefined if the link doesn't work or somebody asked before.
 */
export async function askWithLink(
  db: Client,
  now: number,
  linkToken: string,
  device: NewDevice,
): Promise<
  { token: string; code: string; expiresAt: number } | 'same_device' | undefined
> {
  const hash = hashToken(linkToken);
  const found = await db.execute({
    sql: `SELECT ${columns} FROM device_links WHERE token_hash = ? AND expires_at > ?`,
    args: [hash, now],
  });
  const row = found.rows[0];
  if (!row) return undefined;
  const link = fromRow(row);
  // It would sign the first device out, and nobody could answer.
  if (link.madeBy === device.id) return 'same_device';
  const token = newToken();
  const code = String(randomInt(10_000)).padStart(4, '0');
  const expiresAt = Math.max(link.expiresAt, now + answerMinMs);
  const result = await db.execute({
    sql: `UPDATE device_links
          SET device = ?, device_token_hash = ?, code = ?, expires_at = ?
          WHERE account_id = ? AND id = ? AND device_token_hash IS NULL`,
    args: [
      JSON.stringify(device),
      hashToken(token),
      code,
      expiresAt,
      link.accountId,
      link.id,
    ],
  });
  return result.rowsAffected > 0 ? { token, code, expiresAt } : undefined;
}

/** The link a device asked with, by the token it waits with. */
export async function findAsked(
  db: Client,
  now: number,
  token: string,
): Promise<DeviceLinkRow | undefined> {
  const result = await db.execute({
    sql: `SELECT ${columns} FROM device_links
          WHERE device_token_hash = ? AND expires_at > ?`,
    args: [hashToken(token), now],
  });
  const row = result.rows[0];
  return row ? fromRow(row) : undefined;
}

/**
 * The asking device changed its mind. If it was let in just before, it is
 * signed out again: it doesn't know, and would stay in the list.
 */
export async function withdraw(db: Client, now: () => number, token: string): Promise<void> {
  const link = await findAsked(db, now(), token);
  if (!link) return;
  await db.execute({
    sql: 'DELETE FROM device_links WHERE account_id = ? AND id = ?',
    args: [link.accountId, link.id],
  });
  const added = await findDeviceByToken(db, hashToken(token));
  if (added) {
    await new DeviceStore(db, now, added.device.accountId).revoke(added.device.id);
  }
}

/** Deletes the links of every account that are too old (the daily job). */
export async function purgeDeviceLinks(db: Client, now: number): Promise<void> {
  await db.execute({
    sql: 'DELETE FROM device_links WHERE expires_at <= ?',
    args: [now],
  });
}
