// Taskwise's service worker (not Flutter's: the app is built with
// `--pwa-strategy=none`). It keeps the app's own files for an offline start
// and tells the page when a new version is waiting. See app/web_README.md.
//
// It also shows the reminders the sync server sends as Web Push, in dev
// builds too, with Done and Snooze, and opens the task when one is tapped.
//
// The site build replaces the placeholder below with the version, so every
// release has a new cache (and a changed sw.js, which makes browsers install
// it). An unreplaced dev build caches nothing.
const CACHE_VERSION = '{{VERSION}}';
const DEV = CACHE_VERSION.startsWith('{{');
const PREFIX = 'taskwise-app-';
const CACHE = PREFIX + CACHE_VERSION;

// Relative to the scope (the app's folder, e.g. /app/). '' is index.html.
// Everything else, flutter_bootstrap.js too, is cache first from this
// version's cache, so a page never mixes files of two versions.
const NETWORK_FIRST = ['', 'index.html', 'manifest.json'];
// Fetched while installing. The rest (CanvasKit, fonts, assets) the page
// lists once this worker controls it ({type: 'cache'}, index.html).
const PRECACHE = [
  '',
  'flutter_bootstrap.js',
  'manifest.json',
  'main.dart.js',
  'sqlite3.wasm',
  'drift_worker.js',
];

const scope = self.registration.scope;

function keyFor(path) {
  // index.html is kept under the folder's address.
  return path === 'index.html' ? scope : scope + path;
}

function pathOf(url) {
  return new URL(url).pathname.slice(new URL(scope).pathname.length);
}

function cacheable(response) {
  return response.ok && response.type === 'basic' && !response.redirected;
}

// Every file that goes into the cache is revalidated with the server first:
// Flutter doesn't hash CanvasKit's or the assets' names, so the browser's
// HTTP cache could still hold the previous version's copy.
function fetchFresh(urlOrRequest) {
  return fetch(new Request(urlOrRequest, { cache: 'no-cache' }));
}

// Everything this version needs for an offline start, before it replaces
// the running one: the main files, and every file an older version's cache
// holds (CanvasKit, fonts, assets), fetched fresh. Activating deletes the
// older caches, so without them an update that was never reloaded (the new
// worker waits, the user closes the tab) would start offline with no
// CanvasKit: a blank page.
async function precache() {
  const cache = await caches.open(CACHE);
  const urls = new Set(PRECACHE.map(keyFor));
  for (const name of await caches.keys()) {
    if (!name.startsWith(PREFIX) || name === CACHE) continue;
    const old = await caches.open(name);
    for (const request of await old.keys()) {
      if (request.url.startsWith(scope)) urls.add(request.url);
    }
  }
  await Promise.all(
    [...urls].map(async (url) => {
      // Offline or a server error rejects: the install fails as a whole and
      // the running version keeps serving (the browser tries again later).
      const response = await fetchFresh(url);
      if (response.status === 404 && !PRECACHE.map(keyFor).includes(url)) {
        // An older version's file that this one no longer has.
        return;
      }
      if (!cacheable(response)) {
        throw new Error(`sw: ${url} answered ${response.status}`);
      }
      await cache.put(url, response);
    }),
  );
}

self.addEventListener('install', (event) => {
  event.waitUntil(
    (async () => {
      if (!DEV) await precache();
      // An older version is running: this one waits until the page says
      // {type: 'reload'}.
      if (self.registration.active) {
        const clients = await self.clients.matchAll({
          type: 'window',
          includeUncontrolled: true,
        });
        for (const client of clients) client.postMessage({ type: 'new-version' });
      }
    })(),
  );
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    (async () => {
      const names = await caches.keys();
      await Promise.all(
        names
          .filter((name) => name.startsWith(PREFIX) && name !== CACHE)
          .map((name) => caches.delete(name)),
      );
      await self.clients.claim();
    })(),
  );
});

// The files the page loaded before this worker controlled it (the first
// visit): cached now, so one online visit is enough for an offline start.
async function cacheUrls(urls) {
  const cache = await caches.open(CACHE);
  await Promise.all(
    urls.map(async (url) => {
      try {
        if (typeof url !== 'string') return;
        const clean = new URL(url);
        clean.hash = '';
        // Only the app's own files (this also rules out other sites).
        if (!clean.href.startsWith(scope)) return;
        const path = pathOf(clean.href);
        // index.html (with or without ?server=…) is kept under the folder.
        const key = path === '' || path === 'index.html' ? scope : clean.href;
        if (await cache.match(key)) return;
        const response = await fetchFresh(clean.href);
        if (cacheable(response)) await cache.put(key, response);
      } catch (_) {
        // Offline or gone: it's cached when the app asks for it.
      }
    }),
  );
}

self.addEventListener('message', (event) => {
  const data = event.data;
  if (!data) return;
  if (data.type === 'reload') self.skipWaiting();
  if (data.type === 'cache' && Array.isArray(data.urls) && !DEV) {
    event.waitUntil(cacheUrls(data.urls));
  }
});

// How long a page load waits for the network before it uses the cached
// copy (a very slow connection shouldn't keep a blank page). Without a
// cached copy it keeps waiting for the network.
const NETWORK_TIMEOUT_MS = 4000;

function networkFirst(event, key) {
  // Page loads go as they are (a navigation can't be copied freely).
  const request = event.request;
  const network =
    request.mode === 'navigate' ? fetch(request) : fetchFresh(request);
  // Saved even when the cached copy answered first. The copy is taken as
  // soon as the response arrives, before the page reads it.
  const saved = network.then((response) => {
    if (!cacheable(response)) return undefined;
    const copy = response.clone();
    return caches.open(CACHE).then((cache) => cache.put(key, copy));
  });
  event.waitUntil(saved.catch(() => {}));

  return (async () => {
    const cached = () => caches.open(CACHE).then((cache) => cache.match(key));
    let timer;
    const timeout = new Promise((resolve) => {
      timer = setTimeout(resolve, NETWORK_TIMEOUT_MS, null);
    });
    try {
      const response = await Promise.race([network, timeout]);
      if (response) return response;
      // Slow network: the cached copy, else keep waiting.
      return (await cached()) || (await network);
    } catch (error) {
      const copy = await cached();
      if (copy) return copy;
      throw error;
    } finally {
      clearTimeout(timer);
    }
  })();
}

async function cacheFirst(event) {
  const cache = await caches.open(CACHE);
  const cached = await cache.match(event.request);
  if (cached) return cached;
  const response = await fetchFresh(event.request);
  if (cacheable(response)) {
    event.waitUntil(cache.put(event.request, response.clone()));
  }
  return response;
}

self.addEventListener('fetch', (event) => {
  const request = event.request;
  // Only the app's own files: never other sites (the sync server, map
  // tiles), never anything but GET.
  if (DEV || request.method !== 'GET' || !request.url.startsWith(scope)) {
    return;
  }
  const path = pathOf(request.url);
  if (request.mode === 'navigate') {
    event.respondWith(networkFirst(event, scope));
  } else if (NETWORK_FIRST.includes(path)) {
    event.respondWith(networkFirst(event, keyFor(path)));
  } else {
    event.respondWith(cacheFirst(event));
  }
});

// ------------------------------------------------------------- reminders

// The server's push payload (docs/sync-api.md):
// {"title": "Pay rent", "body": "Today at 09:00", "taskId": "…", "key": "…",
// "act": "…"}. Every push shows a notification (iOS stops sending to a site
// that shows none), so anything unreadable still shows a plain one. Tapping
// opens the task. Done and Snooze need `act`, which lets this one reminder be
// answered without signing in; iOS shows no buttons.
//
// On an encrypted account the title is `enc1:<base64>`: {title, body} sealed
// on the person's device (docs/encryption.md). The page leaves the key here
// (lib/platform/web_push_web.dart).
async function openSealed(text) {
  try {
    const stored = await caches.match('/push-key', { cacheName: 'taskwise-keys' });
    if (!stored) return null;
    const key = await crypto.subtle.importKey(
      'raw',
      await stored.arrayBuffer(),
      'AES-GCM',
      false,
      ['decrypt'],
    );
    const box = Uint8Array.from(atob(text), (c) => c.charCodeAt(0));
    const opened = await crypto.subtle.decrypt(
      {
        name: 'AES-GCM',
        iv: box.slice(0, 12),
        additionalData: new TextEncoder().encode('taskwise push 1'),
      },
      key,
      box.slice(12),
    );
    return JSON.parse(new TextDecoder().decode(opened));
  } catch (_) {
    return null;
  }
}

// What the page leaves for the buttons: {url, done, snooze, minutes}, the
// server's address and the texts in the app's language
// (lib/platform/web_push_web.dart). Null when signed out.
async function pushActions() {
  try {
    const stored = await caches.match('/push-actions', { cacheName: 'taskwise-keys' });
    return stored ? await stored.json() : null;
  } catch (_) {
    return null;
  }
}

async function reminderFrom(data) {
  let payload = null;
  try {
    payload = data ? data.json() : null;
  } catch (_) {
    payload = null;
  }
  const text = (value) => (typeof value === 'string' ? value : '');
  if (payload && text(payload.title).startsWith('enc1:')) {
    const opened = await openSealed(payload.title.slice('enc1:'.length));
    payload = { ...payload, title: '', body: '', ...opened };
  }
  const title = payload && text(payload.title).trim();
  const arabic = (self.navigator.language || '').startsWith('ar');
  const options = {
    body: payload ? text(payload.body) : '',
    icon: 'icons/Icon-192.png',
    data: { taskId: payload && text(payload.taskId) ? payload.taskId : null },
  };
  if (payload && text(payload.key)) options.tag = payload.key;
  const actions = payload && text(payload.act) ? await pushActions() : null;
  if (actions) {
    options.data.act = payload.act;
    options.actions = [
      { action: 'done', title: actions.done },
      { action: 'snooze', title: actions.snooze },
    ];
  }
  return {
    title: title || (arabic ? 'تذكير من Taskwise' : 'Taskwise reminder'),
    options,
  };
}

self.addEventListener('push', (event) => {
  event.waitUntil(
    reminderFrom(event.data).then(({ title, options }) =>
      self.registration.showNotification(title, options),
    ),
  );
});

// The app's address for a task (index.html reads `#task=`).
function taskUrl(taskId) {
  return taskId ? `${scope}#task=${encodeURIComponent(taskId)}` : scope;
}

// Focuses an open window of the app and tells it the task, or opens one.
async function openTask(taskId) {
  const windows = await self.clients.matchAll({
    type: 'window',
    includeUncontrolled: true,
  });
  const open = windows.find((client) => client.url.startsWith(scope));
  if (open) {
    try {
      await open.focus();
    } catch (_) {
      // Not allowed here (outside a click): the message still opens it.
    }
    if (taskId) open.postMessage({ type: 'open-task', taskId });
    return;
  }
  await self.clients.openWindow(taskUrl(taskId));
}

// Browsers let a click open a window for about 10 seconds, so a server that
// takes longer counts as not reachable.
const ACT_TIMEOUT_MS = 8000;

// Tells the server which button was pressed. Its answer is 'done', 'snoozed',
// or 'open' when only the app can do it; null: no answer.
async function act(token, action) {
  try {
    const { url, minutes } = await pushActions();
    const response = await fetch(url, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ act: token, action, minutes }),
      signal: AbortSignal.timeout(ACT_TIMEOUT_MS),
    });
    return response.ok ? (await response.json()).result : null;
  } catch (_) {
    return null;
  }
}

async function clicked(action, notification) {
  const data = notification.data || {};
  const taskId = typeof data.taskId === 'string' ? data.taskId : null;
  if (!data.act || (action !== 'done' && action !== 'snooze')) return openTask(taskId);
  const result = await act(data.act, action);
  if (result === 'done' || result === 'snoozed') return undefined;
  if (result === null && action === 'snooze') {
    // Offline: it stays, instead of never ringing again.
    const { title, body, icon, tag, actions } = notification;
    return self.registration.showNotification(title, { body, icon, tag, data, actions });
  }
  return openTask(taskId);
}

self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  event.waitUntil(clicked(event.action, event.notification));
});
