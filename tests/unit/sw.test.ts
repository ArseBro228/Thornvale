// v0.39.8: the service worker (pwa/sw.js) keeps the files of the last five releases, so an old tab can still open its windows,
// and the paintings a player has loaded as long as one of those releases uses them.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';

const SRC = readFileSync(new URL('../../pwa/sw.js', import.meta.url), 'utf8');
const ORIGIN = 'https://game.test';

/** The device's caches, shared by one worker after another. */
function device() {
  const stores = new Map<string, Map<string, Response>>();
  const abs = (r: string | { url: string }) => new URL(typeof r === 'string' ? r : r.url, ORIGIN).href;
  const open = async (n: string) => {
    if (!stores.has(n)) stores.set(n, new Map());
    const m = stores.get(n)!;
    return {
      match: async (r: string | { url: string }) => m.get(abs(r))?.clone(),
      put: async (r: string | { url: string }, x: Response) => void m.set(abs(r), x),
      delete: async (r: string | { url: string }) => m.delete(abs(r)),
      keys: async () => [...m.keys()].map((url) => ({ url })),
    };
  };
  return { stores, caches: { open, keys: async () => [...stores.keys()], delete: async (n: string) => stores.delete(n), match: async () => undefined }, paths: (n: string) => [...(stores.get(n)?.keys() ?? [])].map((u) => new URL(u).pathname).sort() };
}

async function release(d: ReturnType<typeof device>, v: string, files: string[], later: string[]) {
  const on: Record<string, (e: { waitUntil: (p: Promise<unknown>) => void }) => void> = {};
  const self = { location: { origin: ORIGIN }, addEventListener: (k: string, f: never) => { on[k] = f; }, skipWaiting: async () => {}, clients: { claim: async () => {} } };
  const fetch = async (u: string) => new Response(`${v} ${u}`, { headers: { 'content-type': u === '/' ? 'text/html' : 'text/javascript' } });
  vm.runInNewContext(SRC.replace("'__VERSION__'", JSON.stringify(v)).replace('__FILES__', JSON.stringify(files)).replace('__LATER__', JSON.stringify(later)),
    { self, caches: d.caches, fetch, Response, URL, setTimeout, clearTimeout, console });
  for (const k of ['install', 'activate']) {
    let p: Promise<unknown> = Promise.resolve();
    on[k]({ waitUntil: (x) => { p = x; } });
    await p;
  }
}

test('five releases stay on the device, the sixth goes', async () => {
  const d = device();
  for (let i = 1; i <= 6; i++) await release(d, `1.${i}`, ['/assets/svelte.js', `/assets/Guide-${i}.js`], []);
  assert.deepEqual(d.paths('thornvale-assets').filter((f) => f.startsWith('/assets/')), ['/assets/Guide-2.js', '/assets/Guide-3.js', '/assets/Guide-4.js', '/assets/Guide-5.js', '/assets/Guide-6.js', '/assets/svelte.js']);
});

test('the same release again does not push an older one out', async () => {
  const d = device();
  await release(d, '1.1', ['/assets/Guide-1.js'], []);
  for (let i = 0; i < 6; i++) await release(d, '1.2', ['/assets/Guide-2.js'], []);
  assert.ok(d.paths('thornvale-assets').includes('/assets/Guide-1.js'));
});

test('a painting that was loaded stays while a kept release uses it; one nobody loaded is not fetched', async () => {
  const d = device();
  await release(d, '1.1', ['/assets/App-1.js'], ['/assets/boar.webp', '/assets/bat.webp']);
  await (await d.caches.open('thornvale-assets')).put('/assets/boar.webp', new Response('boar'));
  await release(d, '1.2', ['/assets/App-2.js'], ['/assets/boar.webp']);
  assert.ok(d.paths('thornvale-assets').includes('/assets/boar.webp'));
  assert.ok(!d.paths('thornvale-assets').includes('/assets/bat.webp'));
  for (let i = 3; i <= 7; i++) await release(d, `1.${i}`, [`/assets/App-${i}.js`], []);
  assert.ok(!d.paths('thornvale-assets').includes('/assets/boar.webp'), 'no kept release uses it any more');
});

test("the note of a worker before v0.39.8 (a plain list) is understood", async () => {
  const d = device();
  const c = await d.caches.open('thornvale-assets');
  await c.put('/assets/Guide-0.js', new Response('old'));
  await c.put('/__sw/prev-files', new Response(JSON.stringify(['/assets/Guide-0.js'])));
  await release(d, '1.1', ['/assets/Guide-1.js'], []);
  assert.ok(d.paths('thornvale-assets').includes('/assets/Guide-0.js'));
});

test('the icons only the installer needs are not kept', async () => {
  const d = device();
  await (await d.caches.open('thornvale-pages')).put('/icon-512.png', new Response('big'));
  await release(d, '1.1', [], []);
  assert.ok(!d.paths('thornvale-pages').includes('/icon-512.png'));
  assert.ok(d.paths('thornvale-pages').includes('/icon-192.png'));
  assert.ok(d.paths('thornvale-pages').includes('/'));
});
