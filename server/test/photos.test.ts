import { describe, expect, it, vi } from 'vitest';

import { removedKeptMs } from '../src/accounts.js';
import { configFromEnv } from '../src/config.js';
import { maxPhotoBytes } from '../src/photos/store.js';
import { S3PhotoStorage, type PhotoStorage } from '../src/photos/storage.js';
import { cronSecret, testApp } from './helpers.js';

const mb = 1024 * 1024;
const id1 = '0199a3c0-0000-7000-8000-000000000401';
const id2 = '0199a3c0-0000-7000-8000-000000000402';

/**
 * Storage that remembers what it was asked; [failRemove] makes deletes fail.
 * [objects] holds the sizes of what devices uploaded.
 */
function fakeStorage() {
  const calls: string[] = [];
  const state = { failRemove: false };
  const objects = new Map<string, number>();
  const storage: PhotoStorage = {
    uploadUrl: async (key, size, seconds) => {
      calls.push(`put ${key} ${size} ${seconds}`);
      return { url: `https://s3.test/bucket/${key}?signed`, headers: { 'content-length': String(size) } };
    },
    downloadUrl: async (key, seconds) => {
      calls.push(`get ${key} ${seconds}`);
      return `https://s3.test/bucket/${key}?signed`;
    },
    remove: async (key) => {
      if (state.failRemove) throw new Error('storage down');
      calls.push(`delete ${key}`);
      objects.delete(key);
    },
    size: async (key) => objects.get(key) ?? null,
  };
  return { storage, calls, state, objects };
}

async function photosApp(quotaBytes = 2 * mb, linkLimit?: number) {
  const fake = fakeStorage();
  const t = await testApp(undefined, {
    photos: { storage: fake.storage, quotaBytes, ...(linkLimit ? { linkLimit } : {}) },
  });
  await t.setup();
  const token = await t.login('device-1');
  return { ...t, ...fake, token };
}

type PhotosApp = Awaited<ReturnType<typeof photosApp>>;

/** Asks for links, "uploads" the bytes and says it's done, as the app does. */
async function upload(t: PhotosApp, token: string, id: string, size: number, thumbSize?: number) {
  const asked = await t.request('POST', '/photos', { token, body: { id, size, thumbSize } });
  expect(asked.status).toBe(201);
  const account = new URL(asked.body.url).pathname.split('/')[2];
  t.objects.set(`${account}/${id}`, size);
  if (thumbSize) t.objects.set(`${account}/${id}.t`, thumbSize);
  const done = await t.request('POST', `/photos/${id}/done`, { token });
  expect(done.status).toBe(200);
}

describe('photos', () => {
  it('a server without photo storage says photos are off', async () => {
    const t = await testApp();
    await t.setup();
    const token = await t.login();
    for (const [method, path, body] of [
      ['GET', '/photos', undefined],
      ['POST', '/photos', { id: id1, size: 100 }],
      ['GET', `/photos/${id1}`, undefined],
      ['DELETE', `/photos/${id1}`, undefined],
    ] as const) {
      const response = await t.request(method, path, { token, body });
      expect(response.status).toBe(404);
      expect(response.body.error.code).toBe('photos_not_configured');
    }
  });

  it('needs a signed-in device', async () => {
    const t = await photosApp();
    expect((await t.request('GET', '/photos')).status).toBe(401);
  });

  it('gives an upload link and counts the photo against the quota', async () => {
    const t = await photosApp();
    const upload = await t.request('POST', '/photos', { token: t.token, body: { id: id1, size: 80_000 } });
    expect(upload.status).toBe(201);
    expect(upload.body.url).toBe(`https://s3.test/bucket/a1/${id1}?signed`);
    expect(upload.body.headers).toEqual({ 'content-length': '80000' });
    expect(Date.parse(upload.body.expiresAt)).toBe(t.clock.now + 15 * 60 * 1000);
    expect(t.calls).toEqual([`put a1/${id1} 80000 900`]);
    const usage = await t.request('GET', '/photos', { token: t.token });
    expect(usage.body).toEqual({ quotaBytes: 2 * mb, usedBytes: 80_000, maxBytes: maxPhotoBytes });
  });

  it('asking again for the same photo replaces its size instead of adding it', async () => {
    const t = await photosApp();
    await t.request('POST', '/photos', { token: t.token, body: { id: id1, size: 80_000 } });
    await t.request('POST', '/photos', { token: t.token, body: { id: id1, size: 90_000 } });
    expect((await t.request('GET', '/photos', { token: t.token })).body.usedBytes).toBe(90_000);
  });

  it('asking again for the same photo with a smaller size keeps the larger one counted', async () => {
    // The first upload may have finished: storage can still hold 900 KB.
    const t = await photosApp();
    await t.request('POST', '/photos', { token: t.token, body: { id: id1, size: 900_000 } });
    await t.request('POST', '/photos', { token: t.token, body: { id: id1, size: 1 } });
    expect((await t.request('GET', '/photos', { token: t.token })).body.usedBytes).toBe(900_000);
  });

  it('refuses a photo over the quota or over the size limit', async () => {
    const t = await photosApp(mb);
    expect((await t.request('POST', '/photos', { token: t.token, body: { id: id1, size: 700_000 } })).status).toBe(201);
    const full = await t.request('POST', '/photos', { token: t.token, body: { id: id2, size: 400_000 } });
    expect(full.status).toBe(409);
    expect(full.body.error.code).toBe('quota_full');
    const big = await t.request('POST', '/photos', { token: t.token, body: { id: id2, size: maxPhotoBytes + 1 } });
    expect(big.status).toBe(413);
    expect(big.body.error.code).toBe('photo_too_large');
    expect((await t.request('GET', '/photos', { token: t.token })).body.usedBytes).toBe(700_000);
  });

  it('two uploads at once can\'t pass the quota together', async () => {
    const t = await photosApp(mb);
    const results = await Promise.all(
      [id1, id2].map((id) => t.request('POST', '/photos', { token: t.token, body: { id, size: 600_000 } })),
    );
    expect(results.map((r) => r.status).sort()).toEqual([201, 409]);
  });

  it('rejects bad ids and sizes', async () => {
    const t = await photosApp();
    for (const body of [{ id: '../x', size: 10 }, { id: '', size: 10 }, { id: 'a'.repeat(65), size: 10 }, { id: id1, size: 0 }, { id: id1, size: 1.5 }, { id: id1 }]) {
      expect((await t.request('POST', '/photos', { token: t.token, body })).status).toBe(400);
    }
    expect((await t.request('GET', '/photos/..%2Fx', { token: t.token })).status).toBe(400);
  });

  it('gives a download link only for a photo of this account', async () => {
    const t = await photosApp();
    await upload(t, t.token, id1, 10);
    const got = await t.request('GET', `/photos/${id1}`, { token: t.token });
    expect(got.status).toBe(200);
    expect(got.body.url).toBe(`https://s3.test/bucket/a1/${id1}?signed`);
    expect(t.calls.at(-1)).toBe(`get a1/${id1} 900`);
    expect((await t.request('GET', `/photos/${id2}`, { token: t.token })).status).toBe(404);
  });

  it('deleting a photo removes it and its thumbnail from storage and frees its space', async () => {
    const t = await photosApp();
    await upload(t, t.token, id1, 500, 20);
    expect((await t.request('DELETE', `/photos/${id1}`, { token: t.token })).status).toBe(204);
    expect(t.calls.slice(-2)).toEqual([`delete a1/${id1}`, `delete a1/${id1}.t`]);
    expect((await t.request('GET', '/photos', { token: t.token })).body.usedBytes).toBe(0);
    // Deleting again is fine (the app may retry).
    expect((await t.request('DELETE', `/photos/${id1}`, { token: t.token })).status).toBe(204);
  });

  it('keeps a photo counted when the storage couldn\'t delete it', async () => {
    const t = await photosApp();
    await t.request('POST', '/photos', { token: t.token, body: { id: id1, size: 500 } });
    t.state.failRemove = true;
    const failed = await t.request('DELETE', `/photos/${id1}`, { token: t.token });
    expect(failed.status).toBe(502);
    expect(failed.body.error.code).toBe('storage_failed');
    expect((await t.request('GET', '/photos', { token: t.token })).body.usedBytes).toBe(500);
  });

  it('another account\'s photo with the same id is a different photo', async () => {
    const t = await photosApp();
    const friendId = await t.addAccount('Friend');
    const friend = await t.login('device-1', 'linux', {}, 'Friend');
    await upload(t, t.token, id1, 500);
    expect((await t.request('GET', `/photos/${id1}`, { token: friend })).status).toBe(404);
    expect((await t.request('POST', `/photos/${id1}/done`, { token: friend })).status).toBe(404);
    const theirs = await t.request('POST', '/photos', { token: friend, body: { id: id1, size: 700 } });
    expect(theirs.body.url).toBe(`https://s3.test/bucket/a${friendId}/${id1}?signed`);
    await t.request('DELETE', `/photos/${id1}`, { token: friend });
    expect(t.calls.at(-2)).toBe(`delete a${friendId}/${id1}`);
    expect((await t.request('GET', '/photos', { token: t.token })).body.usedBytes).toBe(500);
    expect((await t.request('GET', `/photos/${id1}`, { token: t.token })).status).toBe(200);
  });

  it('an encrypting account\'s device must send the key it uses to upload', async () => {
    const t = await photosApp();
    await t.db.execute("UPDATE accounts SET enc_key_id = 'k1', enc_wrapped = '{}' WHERE id = 1");
    const without = await t.request('POST', '/photos', { token: t.token, body: { id: id1, size: 10 } });
    expect(without.status).toBe(409);
    const withKey = await t.request('POST', '/photos', {
      token: t.token,
      body: { id: id1, size: 10 },
      headers: { 'taskwise-key': 'k1' },
    });
    expect(withKey.status).toBe(201);
  });

  it('gives a thumbnail link too, and counts both', async () => {
    const t = await photosApp();
    const asked = await t.request('POST', '/photos', {
      token: t.token,
      body: { id: id1, size: 80_000, thumbSize: 3_000 },
    });
    expect(asked.status).toBe(201);
    expect(asked.body.thumb.url).toBe(`https://s3.test/bucket/a1/${id1}.t?signed`);
    expect(t.calls).toContain(`put a1/${id1}.t 3000 900`);
    expect((await t.request('GET', '/photos', { token: t.token })).body.usedBytes).toBe(83_000);
    const big = await t.request('POST', '/photos', {
      token: t.token,
      body: { id: id2, size: 10, thumbSize: 64 * 1024 + 1 },
    });
    expect(big.status).toBe(413);
  });

  it('a photo is shown only once its upload is done, and counts at its real size', async () => {
    const t = await photosApp();
    await t.request('POST', '/photos', { token: t.token, body: { id: id1, size: 80_000, thumbSize: 3_000 } });
    expect((await t.request('GET', `/photos/${id1}`, { token: t.token })).status).toBe(404);
    const early = await t.request('POST', `/photos/${id1}/done`, { token: t.token });
    expect(early.status).toBe(409);
    expect(early.body.error.code).toBe('not_uploaded');
    t.objects.set(`a1/${id1}`, 70_000);
    t.objects.set(`a1/${id1}.t`, 2_000);
    const done = await t.request('POST', `/photos/${id1}/done`, { token: t.token });
    expect(done.status).toBe(200);
    expect((await t.request('GET', '/photos', { token: t.token })).body.usedBytes).toBe(72_000);
    const thumb = await t.request('GET', `/photos/${id1}?thumb=1`, { token: t.token });
    expect(thumb.body.url).toBe(`https://s3.test/bucket/a1/${id1}.t?signed`);
  });

  it('the daily job forgets a photo whose upload was never done after a day', async () => {
    const t = await photosApp();
    await t.request('POST', '/photos', { token: t.token, body: { id: id1, size: 500, thumbSize: 20 } });
    await upload(t, t.token, id2, 400);
    t.clock.now += 24 * 60 * 60 * 1000 + 1;
    const cron = await t.request('GET', '/cron/daily', { headers: { authorization: `Bearer ${cronSecret}` } });
    expect(cron.status).toBe(200);
    expect(t.calls).toContain(`delete a1/${id1}`);
    expect(t.calls).toContain(`delete a1/${id1}.t`);
    expect(t.calls).not.toContain(`delete a1/${id2}`);
    expect((await t.request('GET', '/photos', { token: t.token })).body.usedBytes).toBe(400);
  });

  it('a photo that replaces another may use the other\'s space, once', async () => {
    const t = await photosApp(mb);
    await upload(t, t.token, id1, 700_000);
    const without = await t.request('POST', '/photos', { token: t.token, body: { id: id2, size: 600_000 } });
    expect(without.status).toBe(409);
    const replacing = await t.request('POST', '/photos', {
      token: t.token,
      body: { id: id2, size: 600_000, replaces: id1 },
    });
    expect(replacing.status).toBe(201);
    const id3 = '0199a3c0-0000-7000-8000-000000000403';
    const again = await t.request('POST', '/photos', {
      token: t.token,
      body: { id: id3, size: 600_000, replaces: id1 },
    });
    expect(again.status).toBe(409);
    const bad = await t.request('POST', '/photos', {
      token: t.token,
      body: { id: id3, size: 10, replaces: '../x' },
    });
    expect(bad.status).toBe(400);
  });

  it('an encrypting account\'s device must send the key to get a download link', async () => {
    const t = await photosApp();
    await upload(t, t.token, id1, 10);
    await t.db.execute("UPDATE accounts SET enc_key_id = 'k1', enc_wrapped = '{}' WHERE id = 1");
    const without = await t.request('GET', `/photos/${id1}`, { token: t.token });
    expect(without.status).toBe(409);
    expect(without.body.error.code).toBe('encryption_key');
    const withKey = await t.request('GET', `/photos/${id1}`, { token: t.token, headers: { 'taskwise-key': 'k1' } });
    expect(withKey.status).toBe(200);
  });

  it('a device asking for too many photo links waits', async () => {
    const t = await photosApp(2 * mb, 3);
    for (let i = 0; i < 3; i++) {
      expect((await t.request('POST', '/photos', { token: t.token, body: { id: id1, size: 10 } })).status).toBe(201);
    }
    const limited = await t.request('GET', `/photos/${id1}`, { token: t.token });
    expect(limited.status).toBe(429);
    expect(limited.body.error.code).toBe('rate_limited');
    expect(Number(limited.headers.get('retry-after'))).toBeGreaterThan(0);
    // GET /photos (the space) isn't limited.
    expect((await t.request('GET', '/photos', { token: t.token })).status).toBe(200);
    t.clock.now += 10 * 60 * 1000 + 1;
    expect((await t.request('POST', '/photos', { token: t.token, body: { id: id1, size: 10 } })).status).toBe(201);
  });

  it('photo routes log no links, keys or photo ids', async () => {
    const lines: string[] = [];
    const spy = vi.spyOn(console, 'log').mockImplementation((line: string) => void lines.push(line));
    const spyError = vi.spyOn(console, 'error').mockImplementation((line: string) => void lines.push(line));
    try {
      const t = await photosApp();
      await upload(t, t.token, id1, 500, 20);
      await t.request('GET', `/photos/${id1}`, { token: t.token });
      t.state.failRemove = true;
      await t.request('DELETE', `/photos/${id1}`, { token: t.token });
    } finally {
      spy.mockRestore();
      spyError.mockRestore();
    }
    const text = lines.join('\n');
    expect(text).toContain('photo_upload');
    expect(text).not.toContain(id1);
    expect(text).not.toContain('https://');
    expect(text).not.toContain('signed');
  });

  it('the daily job keeps a removed account until storage has deleted its photos', async () => {
    const t = await photosApp();
    const friendId = await t.addAccount('Friend');
    const friend = await t.login('device-1', 'linux', {}, 'Friend');
    await upload(t, friend, id1, 10, 5);
    await t.db.execute({ sql: 'UPDATE accounts SET removed_at = ? WHERE id = ?', args: [t.clock.now, friendId] });
    t.clock.now += removedKeptMs + 1;
    t.state.failRemove = true;
    await t.request('GET', '/cron/daily', { headers: { authorization: `Bearer ${cronSecret}` } });
    const kept = await t.db.execute({ sql: 'SELECT id FROM accounts WHERE id = ?', args: [friendId] });
    expect(kept.rows.length).toBe(1);
    expect((await t.db.execute('SELECT id FROM photos')).rows.length).toBe(1);
    t.state.failRemove = false;
    t.clock.now += 24 * 60 * 60 * 1000;
    await t.request('GET', '/cron/daily', { headers: { authorization: `Bearer ${cronSecret}` } });
    expect(t.calls).toContain(`delete a${friendId}/${id1}.t`);
    const gone = await t.db.execute({ sql: 'SELECT id FROM accounts WHERE id = ?', args: [friendId] });
    expect(gone.rows.length).toBe(0);
    expect((await t.db.execute('SELECT id FROM photos')).rows.length).toBe(0);
  });

  it('the daily job deletes the photos of an account removed 30 days ago', async () => {
    const t = await photosApp();
    const friendId = await t.addAccount('Friend');
    const friend = await t.login('device-1', 'linux', {}, 'Friend');
    await upload(t, friend, id1, 10);
    await upload(t, t.token, id2, 10);
    await t.db.execute({ sql: 'UPDATE accounts SET removed_at = ? WHERE id = ?', args: [t.clock.now, friendId] });
    t.clock.now += removedKeptMs + 1;
    const cron = await t.request('GET', '/cron/daily', { headers: { authorization: `Bearer ${cronSecret}` } });
    expect(cron.status).toBe(200);
    expect(t.calls).toContain(`delete a${friendId}/${id1}`);
    expect(t.calls).not.toContain(`delete a1/${id2}`);
    const rows = await t.db.execute('SELECT account_id, id FROM photos');
    expect(rows.rows.map((r) => [r['account_id'], r['id']])).toEqual([[1, id2]]);
  });
});

describe('photo settings', () => {
  const full = {
    PHOTOS_S3_ENDPOINT: 'https://acct.r2.cloudflarestorage.com/',
    PHOTOS_S3_BUCKET: 'taskwise-photos',
    PHOTOS_S3_ACCESS_KEY_ID: 'AKID',
    PHOTOS_S3_SECRET_ACCESS_KEY: 'SECRET',
  };

  it('are on only when the endpoint, bucket and both keys are set', () => {
    expect(configFromEnv(full).photos).toEqual({
      endpoint: 'https://acct.r2.cloudflarestorage.com',
      bucket: 'taskwise-photos',
      accessKeyId: 'AKID',
      secretAccessKey: 'SECRET',
      region: 'auto',
      quotaBytes: 250 * mb,
    });
    expect(configFromEnv({ ...full, PHOTOS_S3_BUCKET: ' ' }).photos).toBeUndefined();
    expect(configFromEnv({}).photos).toBeUndefined();
  });

  it('take a region and a quota in MB', () => {
    const config = configFromEnv({ ...full, PHOTOS_S3_REGION: 'us-east-1', PHOTO_QUOTA_MB: '500' });
    expect(config.photos?.region).toBe('us-east-1');
    expect(config.photos?.quotaBytes).toBe(500 * mb);
    expect(configFromEnv({ ...full, PHOTO_QUOTA_MB: 'lots' }).photos?.quotaBytes).toBe(250 * mb);
  });
});

describe('S3 links', () => {
  const storage = new S3PhotoStorage({
    endpoint: 'https://acct.r2.cloudflarestorage.com',
    bucket: 'taskwise-photos',
    accessKeyId: 'AKID',
    secretAccessKey: 'SECRET',
    region: 'auto',
  });

  it('an upload link is path-style, signs the length and runs out after the given time', async () => {
    const { url, headers } = await storage.uploadUrl(`a1/${id1}`, 1234, 900);
    const parsed = new URL(url);
    expect(parsed.origin + parsed.pathname).toBe(
      `https://acct.r2.cloudflarestorage.com/taskwise-photos/a1/${id1}`,
    );
    expect(parsed.searchParams.get('X-Amz-Expires')).toBe('900');
    expect(parsed.searchParams.get('X-Amz-SignedHeaders')).toBe('content-length;content-type;host');
    expect(parsed.searchParams.get('X-Amz-Credential')).toMatch(/^AKID\/\d{8}\/auto\/s3\/aws4_request$/);
    expect(parsed.searchParams.get('X-Amz-Signature')).toMatch(/^[0-9a-f]{64}$/);
    expect(headers).toEqual({ 'content-length': '1234', 'content-type': 'application/octet-stream' });
    expect(url).not.toContain('SECRET');
  });

  it('a download link signs only the host', async () => {
    const parsed = new URL(await storage.downloadUrl(`a1/${id1}`, 900));
    expect(parsed.searchParams.get('X-Amz-SignedHeaders')).toBe('host');
    expect(parsed.searchParams.get('X-Amz-Expires')).toBe('900');
  });
});
