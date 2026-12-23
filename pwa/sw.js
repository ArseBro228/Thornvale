// Thornvale's service worker (v0.25.9). The build writes it to /sw.js with this release's version and file list
// filled in (see vite.config.ts), so every release has a new worker and the browser notices it.
//
// What it does
//   - Installs the game: on install it downloads every file of the release (code, styles, icons) into the device's
//     cache, so later starts and every screen opened for the first time (Guide, Skill tree, Admin...) load at once.
//   - The game's page itself comes from the network first, so a new release is used as soon as it is out. Only when
//     the network is gone or too slow (over 4 s) does the copy on the device start the game.
//   - Code and style files carry a fingerprint in their name and never change: served from the device, no question.
//   - Files of the previous release are kept one release longer, so a tab still open on the old version can
//     still open its windows. Older ones go.
//   - Nothing from the game server (Supabase) is cached here: hero state is always live. The world's unchanging
//     data and the map pictures are kept in IndexedDB by the game itself (localstore.ts, contentcache.ts).
const VERSION = '__VERSION__';
/** Every fingerprinted file of this release ('/assets/...'). */
const FILES = __FILES__;
/** Small files without a fingerprint: kept fresh from the network, used from the device when it is offline. */
const STATIC = ['/manifest.webmanifest', '/favicon.ico', '/favicon-32.png', '/apple-touch-icon.png', '/icon-192.png', '/icon-512.png', '/icon-maskable-512.png'];

const PAGES = 'thornvale-pages';
const ASSETS = 'thornvale-assets';
/** Where the file list of the release before is noted (a made-up address, never fetched). */
const PREV = '/__sw/prev-files';
const PAGE_WAIT_MS = 4000;

self.addEventListener('install', (e) => {
  e.waitUntil(
    (async () => {
      const assets = await caches.open(ASSETS);
      // Files a former worker already has (same name = same content) are not downloaded again.
      await Promise.allSettled(
        FILES.map(async (f) => {
          if (await assets.match(f)) return;
          const old = await caches.match(f);
          if (old) return assets.put(f, old);
          const res = await real(f, () => fetch(f, { cache: 'no-cache' }), 5);
          if (res.ok && !isHtml(res)) await assets.put(f, res);
        }),
      );
      // The start page that goes with these files, for offline and slow starts.
      const pages = await caches.open(PAGES);
      await Promise.allSettled([
        fetch('/', { cache: 'no-cache' }).then((res) => (res.ok ? pages.put('/', res) : undefined)),
        ...STATIC.map((f) => fetch(f, { cache: 'no-cache' }).then((res) => (res.ok ? pages.put(f, res) : undefined))),
      ]);
      // A new release takes over at once: the page is fetched fresh anyway, and old files stay one release.
      await self.skipWaiting();
    })(),
  );
});

self.addEventListener('activate', (e) => {
  e.waitUntil(
    (async () => {
      // Caches of older workers (thornvale-shell-v1, thornvale-assets-v1...) go.
      for (const k of await caches.keys()) if (k !== PAGES && k !== ASSETS) await caches.delete(k);
      const assets = await caches.open(ASSETS);
      const prevRes = await assets.match(PREV);
      const prev = prevRes ? await prevRes.json().catch(() => []) : [];
      const keep = new Set([...FILES, ...(Array.isArray(prev) ? prev : [])].map((f) => new URL(f, self.location.origin).href));
      for (const req of await assets.keys()) {
        if (new URL(req.url).pathname === PREV) continue;
        if (!keep.has(req.url)) await assets.delete(req);
      }
      await assets.put(PREV, new Response(JSON.stringify(FILES), { headers: { 'content-type': 'application/json' } }));
      await self.clients.claim();
    })(),
  );
});

self.addEventListener('message', (e) => {
  if (e.data === 'version') e.source?.postMessage({ sw: VERSION });
});

const isHtml = (res) => (res.headers.get('content-type') || '').includes('text/html');

/**
 * v0.39.1: a file as it really is. While a release spreads over the servers a file can be missing for some seconds, and
 * the start page comes back under its name, which the browser itself would then keep for a year. So an answer like
 * that is asked for again past the browser's own memory, up to `tries` times with a pause of 3 s between them.
 */
async function real(url, first, tries) {
  let res = await first();
  for (let i = 0; i < tries && isHtml(res); i++) {
    if (i) await new Promise((go) => setTimeout(go, 3000));
    res = await fetch(url, { cache: 'reload' });
  }
  return res;
}

self.addEventListener('fetch', (e) => {
  const req = e.request;
  const url = new URL(req.url);
  if (req.method !== 'GET' || url.origin !== self.location.origin) return;
  // Always straight from the network: how new releases are noticed, and the admin's text list.
  if (url.pathname === '/sw.js' || url.pathname === '/version.json' || url.pathname === '/i18n-catalog.json') return;

  if (url.pathname.startsWith('/assets/')) {
    e.respondWith(
      caches.open(ASSETS).then(async (c) => {
        const hit = await c.match(req, { ignoreSearch: true });
        if (hit) return hit;
        const res = await real(req.url, () => fetch(req), 1);
        // (A missing file can come back as the game's start page: that is never kept as a script.)
        if (res.ok && !isHtml(res)) void c.put(req, res.clone());
        return res;
      }),
    );
    return;
  }

  // v0.30.9: the /watch page is fetched as it is, never kept as the game's page.
  if (req.mode === 'navigate' && !url.pathname.startsWith('/watch')) {
    e.respondWith(page(e));
    return;
  }

  if (STATIC.includes(url.pathname)) {
    // The copy on the device at once, refreshed in the background.
    e.respondWith(
      caches.open(PAGES).then(async (c) => {
        const hit = await c.match(req, { ignoreSearch: true });
        const fresh = fetch(req).then((res) => {
          if (res.ok) void c.put(url.pathname, res.clone());
          return res;
        });
        if (hit) {
          e.waitUntil(fresh.catch(() => {}));
          return hit;
        }
        return fresh;
      }),
    );
  }
});

/** The game's page: from the network, else (offline, or slower than PAGE_WAIT_MS) the copy on the device. */
async function page(e) {
  const pages = await caches.open(PAGES);
  const net = fetch(e.request).then((res) => {
    if (res.ok && isHtml(res)) void pages.put('/', res.clone());
    return res;
  });
  e.waitUntil(net.catch(() => {}));
  const kept = await pages.match('/');
  if (!kept) return net;
  let timer;
  const slow = new Promise((resolve) => (timer = setTimeout(() => resolve(kept), PAGE_WAIT_MS)));
  try {
    return await Promise.race([net.then((res) => (res.ok ? res : kept), () => kept), slow]);
  } finally {
    clearTimeout(timer);
  }
}
