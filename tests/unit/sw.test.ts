// v0.39.8: the service worker (pwa/sw.js) keeps the files of the last five releases, so an old tab can still open its windows,
// and the paintings a player has loaded as long as one of those releases uses them.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';
import { NAMED, partsOf } from '../../scripts/lib/parts.mjs';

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
    { self, caches: d.caches, fetch, Response, URL, setTimeout, clearTimeout, console, crypto, TextEncoder });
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

// ---- v0.40.1: files made on the device out of kept ones ----

type Script = Record<string, string>;
/** A release whose scripts are `files`; tells what the worker downloaded. `bend` changes /parts.json on its way. */
async function real(d: ReturnType<typeof device>, v: string, files: Script, o: { bend?: (p: ReturnType<typeof partsOf>) => unknown; visit?: string[] } = {}) {
  const on: Record<string, (e: Record<string, unknown>) => void> = {}, got: string[] = [];
  const self = { location: { origin: ORIGIN }, addEventListener: (k: string, f: never) => { on[k] = f; }, skipWaiting: async () => {}, clients: { claim: async () => {} } };
  let now = { v, files, bend: o.bend };
  const fetch = async (r: string | { url: string }) => {
    const u = new URL(typeof r === 'string' ? r : r.url, ORIGIN).pathname;
    if (u === '/parts.json') { const p = partsOf(now.v, now.files); return new Response(JSON.stringify(now.bend ? now.bend(p) : p), { headers: { 'content-type': 'application/json' } }); }
    const text = now.files[u.replace('/assets/', '')];
    if (text !== undefined) got.push(u.replace('/assets/', ''));
    return new Response(text ?? 'page', { headers: { 'content-type': text === undefined ? 'text/html' : 'text/javascript' } });
  };
  const list = JSON.stringify(Object.keys(files).map((f) => `/assets/${f}`));
  vm.runInNewContext(SRC.replace("'__VERSION__'", JSON.stringify(v)).replace('__FILES__', list).replace('__LATER__', '[]'),
    { self, caches: d.caches, fetch, Response, URL, setTimeout: (f: () => void, ms: number) => setTimeout(f, ms).unref(), clearTimeout, console, crypto, TextEncoder });
  for (const k of ['install', 'activate']) {
    let p: Promise<unknown> = Promise.resolve();
    on[k]({ waitUntil: (x: Promise<unknown>) => { p = x; } });
    await p;
  }
  /** The page asks this worker for a file, when `next` is the release that is out. */
  const ask = async (f: string, next: Script, nv: string) => {
    now = { v: nv, files: next, bend: undefined };
    let r: Promise<Response> | undefined;
    on.fetch({ request: { url: `${ORIGIN}/assets/${f}`, method: 'GET' }, respondWith: (x: Promise<Response>) => { r = x; }, waitUntil() {} });
    return (await r!).text();
  };
  return { got, ask };
}
const text = async (d: ReturnType<typeof device>, f: string) => (await (await d.caches.open('thornvale-assets')).match(`/assets/${f}`))?.text();

const A = {
  'core-AAAAAAAA.js': 'export const hp = 1;',
  'Guild-AAAAAAAA.js': 'import{hp}from"./core-AAAAAAAA.js";export const g = hp;',
  'main-AAAAAAAA.js': 'const d=["assets/Guild-AAAAAAAA.js","assets/core-AAAAAAAA.js"];import("./Guild-AAAAAAAA.js")',
};
const B = {
  'core-BBBBBBBB.js': 'export const hp = 2;',
  'Guild-BBBBBBBB.js': 'import{hp}from"./core-BBBBBBBB.js";export const g = hp;',
  'main-BBBBBBBB.js': 'const d=["assets/Guild-BBBBBBBB.js","assets/core-BBBBBBBB.js"];import("./Guild-BBBBBBBB.js")',
};

test('the worker and the build look for names in the same way', () => {
  assert.ok(SRC.includes(`const NAMED = ${NAMED};`));
});

test('only the changed file of a new release is downloaded; the ones that name it are made on the device, letter for letter', async () => {
  const d = device();
  assert.equal((await real(d, '1.1', A)).got.length, 3);
  assert.deepEqual((await real(d, '1.2', B)).got, ['core-BBBBBBBB.js']);
  for (const [f, want] of Object.entries(B)) assert.equal(await text(d, f), want);
  assert.equal(await text(d, 'Guild-AAAAAAAA.js'), A['Guild-AAAAAAAA.js'], 'an old tab still has its own');
});

test('a file that comes out wrong is downloaded', async () => {
  const d = device();
  await real(d, '1.1', A);
  const r = await real(d, '1.2', B, { bend: (p) => ({ ...p, parts: p.parts.map(([i, shape, , refs]) => [i, shape, 'another-checksum', refs]) }) });
  assert.deepEqual(r.got.sort(), Object.keys(B).sort());
  for (const [f, want] of Object.entries(B)) assert.equal(await text(d, f), want);
});

test('without /parts.json, or with nonsense in it, every new file is downloaded', async () => {
  for (const nonsense of [null, {}, { names: 1, parts: 2 }, { names: ['x'], parts: [[7, 's', 's', [9]]] }]) {
    const d = device();
    await real(d, '1.1', A);
    assert.equal((await real(d, '1.2', B, { bend: () => nonsense })).got.length, 3);
  }
});

test('a page of the new release gets its files from the worker of the old one the same way', async () => {
  const d = device();
  const w = await real(d, '1.1', A);
  w.got.length = 0;
  assert.equal(await w.ask('Guild-BBBBBBBB.js', B, '1.2'), B['Guild-BBBBBBBB.js']);
  assert.deepEqual(w.got, []);
  assert.equal(await w.ask('core-BBBBBBBB.js', B, '1.2'), B['core-BBBBBBBB.js']);
  assert.deepEqual(w.got, ['core-BBBBBBBB.js']);
});

test('the notes about a release go with its files', async () => {
  const d = device();
  for (let i = 1; i <= 7; i++) await real(d, `1.${i}`, A);
  assert.deepEqual(d.paths('thornvale-assets').filter((p) => p.includes('parts')), [3, 4, 5, 6, 7].map((i) => `/__sw/parts/1.${i}`));
});

test('a kept file is used without a connection, whatever headers the page asks with', async () => {
  let answer: Promise<Response> | null = null;
  const on: Record<string, (e: object) => void> = {};
  // Like a browser: a copy whose server said "Vary: Origin" fits only a request with the same Origin, unless told otherwise.
  const kept = { match: async (_: unknown, o?: { ignoreVary?: boolean }) => (o?.ignoreVary ? new Response('kept') : undefined), put: async () => {} };
  vm.runInNewContext(SRC.replace("'__VERSION__'", '"1"').replace('__FILES__', '[]').replace('__LATER__', '[]'), {
    self: { location: { origin: ORIGIN }, addEventListener: (k: string, f: never) => { on[k] = f; }, clients: {} },
    caches: { open: async () => kept, keys: async () => [] }, fetch: async () => { throw new TypeError('no connection'); },
    Response, URL, setTimeout, clearTimeout, console, crypto, TextEncoder,
  });
  on.fetch({ request: { method: 'GET', url: `${ORIGIN}/assets/App-1.js`, mode: 'cors' }, respondWith: (p: Promise<Response>) => { answer = p; }, waitUntil: () => {} });
  assert.equal(await (await answer!).text(), 'kept');
});
