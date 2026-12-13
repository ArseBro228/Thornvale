// Minimal service worker: makes the game installable and caches the app shell.
// Network first, so players always get the newest release when online.
const CACHE = 'thornvale-shell-v1';
const ASSETS = 'thornvale-assets-v1';

/** Files of old releases go once there are many: the oldest first. */
const trim = (c) => c.keys().then((keys) => Promise.all(keys.slice(0, Math.max(0, keys.length - 60)).map((k) => c.delete(k))));

self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (e) => {
  e.waitUntil(
    caches.keys().then((keys) => Promise.all(keys.filter((k) => k !== CACHE && k !== ASSETS).map((k) => caches.delete(k)))),
  );
  self.clients.claim();
});

self.addEventListener('fetch', (e) => {
  const url = new URL(e.request.url);
  if (e.request.method !== 'GET' || url.origin !== self.location.origin) return;
  // v0.22.4: the game's code and style files carry a fingerprint in their name and never change, so a copy on
  // the device is always right: use it at once, without asking the network. (A new release has new names.)
  if (url.pathname.startsWith('/assets/')) {
    e.respondWith(
      caches.open(ASSETS).then((c) =>
        c.match(e.request).then(
          (hit) =>
            hit ||
            fetch(e.request).then((res) => {
              // (A missing file can come back as the game's start page: that is never kept as a script.)
              if (res.ok && !(res.headers.get('content-type') || '').includes('text/html')) {
                void c.put(e.request, res.clone()).then(() => trim(c));
              }
              return res;
            }),
        ),
      ),
    );
    return;
  }
  e.respondWith(
    fetch(e.request)
      .then((res) => {
        const copy = res.clone();
        void caches.open(CACHE).then((c) => c.put(e.request, copy));
        return res;
      })
      .catch(() => caches.match(e.request).then((r) => r || caches.match('/'))),
  );
});
