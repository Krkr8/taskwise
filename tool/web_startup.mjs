// How fast the web app starts (M22, docs/performance.md): serves a web build
// the way the site does (Brotli, an hour of caching), opens it in headless
// Chromium on a phone-sized screen with a slowed-down CPU and network, and
// measures, for a first visit and for a later one (from the browser's
// cache):
// - the time until Flutter draws its first frame (the engine's
//   `flutter-first-frame` event);
// - the bytes downloaded until then, and the files that were the biggest.
//
//   cd app && flutter build web --release --pwa-strategy=none
//   node tool/web_startup.mjs [app/build/web] [--runs 3]
//
// Needs Playwright with its Chromium. It isn't a dependency of the repo:
// `npx playwright install chromium` once, then set PLAYWRIGHT to the
// package's folder if Node doesn't find it (`require.resolve('playwright')`).
// The numbers vary from run to run; compare runs made on the same machine.
import { createServer } from 'node:http';
import { createRequire } from 'node:module';
import { readFile, stat } from 'node:fs/promises';
import { extname, join, normalize, resolve } from 'node:path';
import { brotliCompressSync, constants } from 'node:zlib';

const require = createRequire(import.meta.url);
const { chromium } = require(process.env.PLAYWRIGHT ?? 'playwright');

const args = process.argv.slice(2);
const runsAt = args.indexOf('--runs');
const runs = runsAt >= 0 ? Number(args[runsAt + 1]) : 3;
const root = resolve(
  args.find((a, i) => !a.startsWith('--') && args[i - 1] !== '--runs') ??
    'app/build/web',
);

// A phone on a good 4G network, with a CPU four times slower than this
// machine's (Chrome DevTools' "Fast 4G" and "4x slowdown").
const network = {
  offline: false,
  latency: 150,
  downloadThroughput: (9 * 1024 * 1024) / 8,
  uploadThroughput: (1.5 * 1024 * 1024) / 8,
};
const cpuSlowdown = 4;

const types = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'application/javascript; charset=utf-8',
  '.mjs': 'application/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.wasm': 'application/wasm',
  '.ttf': 'font/ttf',
  '.otf': 'font/otf',
  '.png': 'image/png',
  '.svg': 'image/svg+xml',
  '': 'application/octet-stream',
};
const compressed = new Map();

async function body(path) {
  if (compressed.has(path)) return compressed.get(path);
  const raw = await readFile(path);
  const type = types[extname(path)] ?? types[''];
  const br = type.startsWith('image/png')
    ? null
    : brotliCompressSync(raw, {
        params: { [constants.BROTLI_PARAM_QUALITY]: 9 },
      });
  const entry = { raw, br, type };
  compressed.set(path, entry);
  return entry;
}

const server = createServer(async (req, res) => {
  try {
    const url = new URL(req.url, 'http://x');
    let path = normalize(join(root, decodeURIComponent(url.pathname)));
    if (!path.startsWith(root)) throw new Error('outside');
    if ((await stat(path)).isDirectory()) path = join(path, 'index.html');
    const { raw, br, type } = await body(path);
    const useBr = br && /\bbr\b/.test(req.headers['accept-encoding'] ?? '');
    res.writeHead(200, {
      'content-type': type,
      'cache-control': 'public, max-age=3600',
      ...(useBr ? { 'content-encoding': 'br' } : {}),
    });
    res.end(useBr ? br : raw);
  } catch {
    res.writeHead(404).end();
  }
});
await new Promise((ok) => server.listen(0, '127.0.0.1', ok));
const address = `http://127.0.0.1:${server.address().port}/`;

const browser = await chromium.launch();

async function visit(context) {
  const page = await context.newPage();
  const cdp = await context.newCDPSession(page);
  await cdp.send('Network.enable');
  await cdp.send('Network.emulateNetworkConditions', network);
  await cdp.send('Emulation.setCPUThrottlingRate', { rate: cpuSlowdown });
  const files = new Map();
  let frameAt = null;
  cdp.on('Network.loadingFinished', (e) => {
    if (frameAt !== null) return;
    const f = files.get(e.requestId) ?? {};
    files.set(e.requestId, { ...f, bytes: e.encodedDataLength });
  });
  cdp.on('Network.responseReceived', (e) => {
    const f = files.get(e.requestId) ?? {};
    files.set(e.requestId, { ...f, url: e.response.url });
  });
  await page.addInitScript(() => {
    window.addEventListener('flutter-first-frame', () => {
      window.__firstFrame = performance.now();
    });
  });
  await page.goto(address);
  await page.waitForFunction(() => window.__firstFrame !== undefined, null, {
    timeout: 120000,
    polling: 50,
  });
  const ms = await page.evaluate(() => window.__firstFrame);
  frameAt = ms;
  const list = [...files.values()].filter((f) => f.bytes !== undefined);
  await page.close();
  return {
    ms,
    bytes: list.reduce((sum, f) => sum + f.bytes, 0),
    biggest: list
      .sort((a, b) => b.bytes - a.bytes)
      .slice(0, 6)
      .map((f) => `${(f.url ?? '?').replace(address, '')} ${kb(f.bytes)}`),
  };
}

const kb = (b) => `${Math.round(b / 1024)} KB`;
const median = (xs) => [...xs].sort((a, b) => a - b)[Math.floor(xs.length / 2)];

const first = [];
const later = [];
for (let i = 0; i < runs; i++) {
  const context = await browser.newContext({
    viewport: { width: 390, height: 844 },
    deviceScaleFactor: 2,
    isMobile: true,
    hasTouch: true,
    serviceWorkers: 'block',
  });
  first.push(await visit(context));
  later.push(await visit(context));
  await context.close();
}
await browser.close();
server.close();

const report = (name, xs) => {
  console.log(
    `${name}: first frame ${Math.round(median(xs.map((x) => x.ms)))} ms ` +
      `(runs: ${xs.map((x) => Math.round(x.ms)).join(', ')}), ` +
      `downloaded ${kb(median(xs.map((x) => x.bytes)))} before it`,
  );
  console.log(`  biggest: ${xs[0].biggest.join(', ')}`);
};
console.log(
  `Web start (${root}), ${runs} runs, phone screen, Fast 4G, CPU ${cpuSlowdown}x slower:`,
);
report('First visit', first);
report('Later visit', later);
