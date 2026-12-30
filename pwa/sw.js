// Thornvale's service worker (v0.25.9). The build writes it to /sw.js with this release's version and file list
// filled in (see vite.config.ts), so every release has a new worker and the browser notices it.
//
// What it does
//   - Installs the game: on install it downloads every file of the release (code, styles, icons) into the device's
//     cache, so later starts and every screen opened for the first time (Guide, Skill tree, Admin...) load at once.
//   - The game's page itself comes from the network first, so a new release is used as soon as it is out. Only when
//     the network is gone or too slow (over 4 s) does the copy on the device start the game.
//   - Code and style files carry a fingerprint in their name and never change: served from the device, no question.
//   - Files of the last few releases (KEEP_RELEASES) are kept, so a tab still open on an old version can still open
//     its windows; v0.39.8: it was one release, and on some days several come out. Paintings a player has already
//     loaded stay as long as a kept release uses them. Older files go.
//   - v0.40.1: a file of a new release that differs from a kept one only in the names of the files it loads is not
//     downloaded: it is made from the kept one (remade below). Those are most files of most releases.
//   - Nothing from the game server (Supabase) is cached here: hero state is always live. The world's unchanging
//     data and the map pictures are kept in IndexedDB by the game itself (localstore.ts, contentcache.ts).
const VERSION = '__VERSION__';
/** Every fingerprinted file of this release ('/assets/...'). */
const FILES = __FILES__;
/** The other fingerprinted files (paintings, admin screens): fetched when opened, and kept once they are here. */
const LATER = __LATER__;
/** Small files without a fingerprint: kept fresh from the network, used from the device when it is offline.
 *  (The two icons of 512 pixels are not here: only the browser's installer needs them.) */
const STATIC = ['/manifest.webmanifest', '/favicon.ico', '/favicon-32.png', '/apple-touch-icon.png', '/icon-192.png'];

const PAGES = 'thornvale-pages';
const ASSETS = 'thornvale-assets';
/** Where the file lists of the releases before are noted (a made-up address, never fetched): [{ v, files }], newest first. */
const PREV = '/__sw/prev-files';
/** What the scripts of a kept release are made of (its /parts.json, see scripts/lib/parts.mjs): '/__sw/parts/<version>'. */
const PARTS = '/__sw/parts/';
/** How many releases, this one included, keep their files on the device. */
const KEEP_RELEASES = 5;
const PAGE_WAIT_MS = 4000;

self.addEventListener('install', (e) => {
  e.waitUntil(
    (async () => {
      const assets = await caches.open(ASSETS);
      const parts = await partsOf();
      // Files a former worker already has (same name = same content) are not downloaded again.
      await Promise.allSettled(
        FILES.map(async (f) => {
          if (await assets.match(f)) return;
          const old = await caches.match(f);
          if (old) return assets.put(f, old);
          const made = await remade(f, assets).catch(() => null);
          if (made) return assets.put(f, made);
          const res = await real(f, () => fetch(f, { cache: 'no-cache' }), 5);
          if (res.ok && !isHtml(res)) await assets.put(f, res);
        }),
      );
      if (parts?.v === VERSION) await assets.put(PARTS + VERSION, new Response(JSON.stringify(parts), { headers: { 'content-type': 'application/json' } }));
      kept = asked = null;   // (looked up again when a page wants a file of the next release)
      // The start page that goes with these files, for offline and slow starts.
      const pages = await caches.open(PAGES);
      await Promise.allSettled([
        fetch('/', { cache: 'no-cache' }).then((res) => (res.ok ? pages.put('/', res) : undefined)),
        ...STATIC.map((f) => fetch(f, { cache: 'no-cache' }).then((res) => (res.ok ? pages.put(f, res) : undefined))),
      ]);
      // A new release takes over at once: the page is fetched fresh anyway, and old files stay a few releases.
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
      const noted = prevRes ? await prevRes.json().catch(() => []) : [];
      // Workers before v0.39.8 noted one release, as a plain list of files.
      const before = !Array.isArray(noted) || !noted.length ? [] : typeof noted[0] === 'string' ? [{ v: '', files: noted }] : noted.filter((r) => Array.isArray(r?.files));
      const releases = [{ v: VERSION, files: [...FILES, ...LATER] }, ...before.filter((r) => r.v !== VERSION)].slice(0, KEEP_RELEASES);
      const keep = new Set(releases.flatMap((r) => r.files).map((f) => new URL(f, self.location.origin).href));
      for (const req of await assets.keys()) {
        const path = new URL(req.url).pathname;
        if (path === PREV || (path.startsWith(PARTS) && releases.some((r) => PARTS + r.v === path))) continue;
        if (!keep.has(req.url)) await assets.delete(req);
      }
      await assets.put(PREV, new Response(JSON.stringify(releases), { headers: { 'content-type': 'application/json' } }));
      const pages = await caches.open(PAGES);
      for (const req of await pages.keys()) if (!['/', ...STATIC].includes(new URL(req.url).pathname)) await pages.delete(req);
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

// ---- v0.40.1: files made on the device ----
/** A name with a fingerprint, as it stands in a script. The same line is in scripts/lib/parts.mjs. */
const NAMED = /[\w.-]+-[\w-]{8}\.\w+/g;
/** The newest /parts.json, asked for once, and again when it does not know a file that is wanted. Null: there is none, or it is slow. */
let asked = null, askedAt = 0;
async function partsOf(name) {
  if (!asked || (name && !(await asked)?.names.includes(name) && Date.now() - askedAt > 5000)) {
    askedAt = Date.now();
    asked = Promise.race([
      fetch('/parts.json', { cache: 'no-cache' }).then(async (r) => { const p = r.ok && !isHtml(r) ? await r.json() : null; return Array.isArray(p?.names) && Array.isArray(p.parts) ? p : null; }),
      new Promise((go) => setTimeout(() => go(null), 3000)),
    ]).catch(() => null);
  }
  return asked;
}
/** The scripts of the kept releases by their shape: { name, names of its release }. Read once. */
let kept = null;
async function shapes(assets) {
  const all = new Map();
  for (const req of await assets.keys()) {
    if (!new URL(req.url).pathname.startsWith(PARTS)) continue;
    const p = await (await assets.match(req)).json().catch(() => null);
    const names = new Set(p?.names);
    for (const [i, shape] of p?.parts ?? []) all.set(shape, [...(all.get(shape) ?? []), { name: p.names[i], names }]);
  }
  return all;
}
const sum = async (text) => [...new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text)))].map((b) => b.toString(16).padStart(2, '0')).join('').slice(0, 20);
/**
 * The script `path` of a newer release, made from a kept one that differs only in the names of the files it loads. Null when there is
 * none, or when what came out is not, letter for letter, the file it should be: then it is downloaded.
 */
async function remade(path, assets) {
  if (!path.endsWith('.js')) return null;
  const olds = await (kept ??= shapes(assets));
  if (!olds.size) return null;
  const name = path.slice('/assets/'.length), now = await partsOf(name);
  const part = now?.parts.find((p) => now.names[p[0]] === name);
  if (!part) return null;
  const [, shape, right, refs] = part;
  for (const old of olds.get(shape) ?? []) {
    const was = await assets.match(`/assets/${old.name}`);
    if (!was) continue;
    let i = 0;
    const text = (await was.text()).replace(NAMED, (m) => (old.names.has(m) ? now.names[refs[i++]] : m));
    if (await sum(text) === right) return new Response(text, { headers: { 'content-type': 'text/javascript; charset=utf-8' } });
  }
  return null;
}

self.addEventListener('fetch', (e) => {
  const req = e.request;
  const url = new URL(req.url);
  if (req.method !== 'GET' || url.origin !== self.location.origin) return;
  // Always straight from the network: how new releases are noticed, and the admin's text list.
  if (url.pathname === '/sw.js' || url.pathname === '/version.json' || url.pathname === '/parts.json' || url.pathname === '/i18n-catalog.json') return;

  if (url.pathname.startsWith('/assets/')) {
    e.respondWith(
      caches.open(ASSETS).then(async (c) => {
        // ignoreVary: the copy was fetched by this worker, the page asks with other headers; a file name always means the same file.
        const hit = await c.match(req, { ignoreSearch: true, ignoreVary: true });
        if (hit) return hit;
        const made = await remade(url.pathname, c).catch(() => null);
        if (made) {
          void c.put(req, made.clone());
          return made;
        }
        const res = await real(req.url, () => fetch(req), 1);
        // (A missing file can come back as the game's start page: that is never kept as a script.)
        if (res.ok && !isHtml(res)) void c.put(req, res.clone());
        return res;
      }),
    );
    return;
  }

  // v0.30.9: the /watch page is fetched as it is, never kept as the game's page. v0.40.2: so are the pages about privacy and terms.
  if (req.mode === 'navigate' && !/^\/(watch|privacy|terms|tree)/.test(url.pathname)) {
    e.respondWith(page(e));
    return;
  }

  if (STATIC.includes(url.pathname)) {
    // The copy on the device at once, refreshed in the background.
    e.respondWith(
      caches.open(PAGES).then(async (c) => {
        const hit = await c.match(req, { ignoreSearch: true, ignoreVary: true });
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
