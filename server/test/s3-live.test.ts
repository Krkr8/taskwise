/**
 * Security checks against a real S3 service (local SeaweedFS, or R2 once it's
 * set up). Skipped unless these are set:
 *
 *   S3_LIVE_ENDPOINT, S3_LIVE_BUCKET, S3_LIVE_KEY_ID, S3_LIVE_SECRET
 *   S3_LIVE_REGION (default auto), S3_LIVE_ORIGIN (the web app's origin,
 *   allowed by the bucket's CORS rule)
 *
 * Run: `S3_LIVE_ENDPOINT=http://localhost:8333 ... npx vitest run test/s3-live.test.ts`.
 * Every object it makes is under `security-test/` and deleted at the end.
 */
import { afterAll, describe, expect, it } from 'vitest';

import { photoContentType, S3PhotoStorage } from '../src/photos/storage.js';

const env = process.env;
const live = env['S3_LIVE_ENDPOINT'] && env['S3_LIVE_BUCKET'] && env['S3_LIVE_KEY_ID'] && env['S3_LIVE_SECRET'];

describe.skipIf(!live)('S3 links on a real storage', () => {
  const storage = new S3PhotoStorage({
    endpoint: env['S3_LIVE_ENDPOINT'] ?? '',
    bucket: env['S3_LIVE_BUCKET'] ?? '',
    accessKeyId: env['S3_LIVE_KEY_ID'] ?? '',
    secretAccessKey: env['S3_LIVE_SECRET'] ?? '',
    region: env['S3_LIVE_REGION'] ?? 'auto',
  });
  const run = Date.now().toString(36);
  const key = (name: string) => `security-test/${run}/${name}`;
  const made: string[] = [];
  const bytes = (n: number) => new Uint8Array(n).map((_, i) => i % 251);

  async function put(url: string, body: Uint8Array, headers: Record<string, string>) {
    const { 'content-length': _, ...rest } = headers;
    return fetch(url, { method: 'PUT', body, headers: rest });
  }

  afterAll(async () => {
    for (const k of made) await storage.remove(k);
  });

  it('an upload link takes exactly the signed bytes, and the photo comes back', async () => {
    made.push(key('ok'));
    const upload = await storage.uploadUrl(key('ok'), 100, 60);
    expect((await put(upload.url, bytes(100), upload.headers)).status).toBe(200);
    expect(await storage.size(key('ok'))).toBe(100);
    const got = await fetch(await storage.downloadUrl(key('ok'), 60));
    expect(got.status).toBe(200);
    expect(new Uint8Array(await got.arrayBuffer())).toEqual(bytes(100));
  });

  it('refuses more or fewer bytes than were signed', async () => {
    made.push(key('length'));
    const upload = await storage.uploadUrl(key('length'), 100, 60);
    for (const n of [101, 99, 10_000]) {
      const response = await put(upload.url, bytes(n), upload.headers);
      expect(response.status, `${n} bytes`).toBeGreaterThanOrEqual(400);
    }
    expect(await storage.size(key('length'))).toBeNull();
  });

  it('refuses another content type', async () => {
    made.push(key('type'));
    const upload = await storage.uploadUrl(key('type'), 100, 60);
    for (const type of ['text/html', 'image/svg+xml']) {
      const response = await put(upload.url, bytes(100), { ...upload.headers, 'content-type': type });
      expect(response.status, type).toBeGreaterThanOrEqual(400);
    }
    expect(upload.headers['content-type']).toBe(photoContentType);
    expect(await storage.size(key('type'))).toBeNull();
  });

  it('a link changed to another key (another account) is refused', async () => {
    made.push(key('a1/photo'), key('a2/photo'));
    const upload = await storage.uploadUrl(key('a1/photo'), 100, 60);
    const tampered = upload.url.replace('/a1/photo', '/a2/photo');
    expect(tampered).not.toBe(upload.url);
    expect((await put(tampered, bytes(100), upload.headers)).status).toBeGreaterThanOrEqual(400);
    const download = (await storage.downloadUrl(key('a1/photo'), 60)).replace('/a1/photo', '/a2/photo');
    expect((await fetch(download)).status).toBeGreaterThanOrEqual(400);
    expect(await storage.size(key('a2/photo'))).toBeNull();
  });

  it('a link that ran out is refused', async () => {
    made.push(key('late'));
    const upload = await storage.uploadUrl(key('late'), 100, 1);
    await new Promise((resolve) => setTimeout(resolve, 2500));
    expect((await put(upload.url, bytes(100), upload.headers)).status).toBeGreaterThanOrEqual(400);
    expect(await storage.size(key('late'))).toBeNull();
  });

  it('nothing can be read or written without a signature', async () => {
    made.push(key('ok2'));
    const upload = await storage.uploadUrl(key('ok2'), 10, 60);
    await put(upload.url, bytes(10), upload.headers);
    const plain = upload.url.split('?')[0]!;
    expect((await fetch(plain)).status).toBeGreaterThanOrEqual(400);
    expect((await put(plain, bytes(10), { 'content-type': photoContentType })).status).toBeGreaterThanOrEqual(400);
    const signature = new URL(await storage.downloadUrl(key('ok2'), 60));
    signature.searchParams.set('X-Amz-Signature', '0'.repeat(64));
    expect((await fetch(signature)).status).toBeGreaterThanOrEqual(400);
  });

  it.skipIf(!env['S3_LIVE_ORIGIN'])('only the web app\'s own site may use the links from a browser', async () => {
    const upload = await storage.uploadUrl(key('cors'), 10, 60);
    const preflight = (origin: string) =>
      fetch(upload.url, {
        method: 'OPTIONS',
        headers: {
          origin,
          'access-control-request-method': 'PUT',
          'access-control-request-headers': 'content-type',
        },
      });
    const own = await preflight(env['S3_LIVE_ORIGIN']!);
    expect(own.headers.get('access-control-allow-origin')).toBe(env['S3_LIVE_ORIGIN']);
    const other = await preflight('https://evil.example');
    expect([null, '']).toContain(other.headers.get('access-control-allow-origin'));
  });
});
