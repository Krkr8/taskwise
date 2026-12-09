import { readFileSync } from 'node:fs';
import { createDecipheriv, hkdfSync } from 'node:crypto';

import { hashRaw } from '@node-rs/argon2';
import { describe, expect, it } from 'vitest';

/**
 * Opens what the app sealed (shared/test/fixtures/sync/encrypted.json) with
 * other libraries than the app's, following docs/encryption.md: the format
 * is standard cryptography, not one package's. The server itself never
 * does this; it has none of the keys.
 */
const fixture = JSON.parse(
  readFileSync(
    new URL('../../shared/test/fixtures/sync/encrypted.json', import.meta.url),
    'utf8',
  ),
) as {
  key: string;
  recoveryCode: string;
  keyId: string;
  wrapped: { salt: string; byKey: string; byCode: string };
  vault: string;
  type: string;
  record: Record<string, unknown>;
  sealed: Record<string, unknown> & { enc: string };
  text: string;
  sealedText: string;
  pushKey: string;
};

function open(key: Buffer, base64: string, aad: string): Buffer {
  const box = Buffer.from(base64, 'base64');
  const cipher = createDecipheriv('aes-256-gcm', key, box.subarray(0, 12));
  cipher.setAAD(Buffer.from(aad));
  cipher.setAuthTag(box.subarray(-16));
  return Buffer.concat([cipher.update(box.subarray(12, -16)), cipher.final()]);
}

const hkdf = (key: Buffer | string, salt: Buffer, info: string) =>
  Buffer.from(hkdfSync('sha256', key, salt, info, 32));

describe('the encryption format', () => {
  const dataKey = Buffer.from(fixture.vault.split('.')[2]!, 'base64');
  const salt = Buffer.from(fixture.wrapped.salt, 'base64');

  it('the encryption key unwraps the data key', async () => {
    const stretched = await hashRaw(fixture.key, {
      memoryCost: 64 * 1024,
      timeCost: 3,
      parallelism: 1,
      outputLen: 32,
      salt,
    });
    expect(
      open(stretched, fixture.wrapped.byKey, `taskwise key 1|${fixture.keyId}|key`),
    ).toEqual(dataKey);
  });

  it('the recovery code unwraps the data key', () => {
    const key = hkdf(
      fixture.recoveryCode.replaceAll('-', ''),
      salt,
      'taskwise recovery code 1',
    );
    expect(
      open(key, fixture.wrapped.byCode, `taskwise key 1|${fixture.keyId}|code`),
    ).toEqual(dataKey);
  });

  it('the data key opens a record', () => {
    const { sealed } = fixture;
    const aad = JSON.stringify([
      1,
      fixture.keyId,
      fixture.type,
      sealed['id'],
      sealed['updatedAt'],
      sealed['deleted'],
      sealed['taskId'] ?? null,
    ]);
    const contents = JSON.parse(
      open(dataKey, sealed.enc.split('.')[2]!, aad).toString(),
    ) as Record<string, unknown>;
    const { enc: _, ...visible } = sealed;
    expect({ ...contents, ...visible }).toEqual(fixture.record);
  });

  it('a key made from it opens a notification', () => {
    const key = hkdf(dataKey, Buffer.alloc(0), 'taskwise push key 1');
    expect(key.toString('base64')).toBe(fixture.pushKey);
    expect(
      open(key, fixture.sealedText.slice('enc1:'.length), 'taskwise push 1').toString(),
    ).toBe(fixture.text);
  });
});
