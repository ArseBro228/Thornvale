// v0.36.3: words that outgrew localStorage move to IndexedDB, and the only copy is never thrown away.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { store } from '../../src/lib/store.ts';

const KEY = 'tv-dict-ua';
let n = 0;

/** A fresh copy of the module in a stand-in browser: `idb` = IndexedDB works, breaks while writing, or is missing. */
async function browser(idb: 'works' | 'breaks' | 'missing', room = Infinity) {
  const ls = new Map<string, string>(), rows = new Map<string, any>();
  const g = globalThis as any;
  g.localStorage = {
    getItem: (k: string) => ls.get(k) ?? null,
    setItem: (k: string, v: string) => { if (v.length > room) throw new Error('QuotaExceededError'); ls.set(k, v); },
    removeItem: (k: string) => void ls.delete(k),
  };
  const later = (o: any, name: string) => setTimeout(() => o[name]?.());
  const db = {
    transaction(_: string, mode: string) {
      const tx: any = { objectStore: () => ({
        get: (k: string) => ({ result: rows.get(k) }),
        put: (r: any) => { if (idb === 'works') rows.set(r.k, structuredClone(r)); return { result: r.k }; },
      }) };
      later(tx, mode === 'readwrite' && idb === 'breaks' ? 'onabort' : 'oncomplete');
      return tx;
    },
  };
  store.del(KEY);   // a new visit: what store.ts only remembered is gone
  if (idb === 'missing') delete g.indexedDB;
  else g.indexedDB = { open: () => { const rq: any = { result: db }; later(rq, 'onsuccess'); return rq; } };
  const m = await import(`../../src/lib/localstore.ts?browser=${n++}`) as typeof import('../../src/lib/localstore.ts');
  return { ls, rows, ...m };
}

test('the old copy moves over and leaves localStorage', async () => {
  const b = await browser('works');
  b.ls.set(KEY, '{"rev":1}');
  assert.deepEqual(await b.keptAnywhere('data', KEY), { rev: 1 });
  assert.equal(b.ls.has(KEY), false);
  assert.deepEqual(b.rows.get(KEY).v, { rev: 1 });
  assert.deepEqual(await b.keptAnywhere('data', KEY), { rev: 1 });
});

for (const idb of ['breaks', 'missing'] as const)
  test(`the only copy stays when IndexedDB ${idb}`, async () => {
    const b = await browser(idb);
    b.ls.set(KEY, '{"rev":1}');
    for (let start = 0; start < 2; start++) assert.deepEqual(await b.keptAnywhere('data', KEY), { rev: 1 });
    assert.equal(b.ls.get(KEY), '{"rev":1}');
    // Newer words take its place where they fit, and leave it alone where they do not.
    await b.keepAnywhere('data', KEY, { rev: 2 });
    assert.deepEqual(await b.keptAnywhere('data', KEY), { rev: 2 });
  });

test('words too big for localStorage are kept in IndexedDB, or else the older ones stay', async () => {
  const big = { rev: 2, ui: 'x'.repeat(100) };
  for (const [idb, left] of [['works', undefined], ['missing', '{"rev":1}']] as const) {
    const b = await browser(idb, 50);
    b.ls.set(KEY, '{"rev":1}');
    await b.keepAnywhere('data', KEY, big);
    assert.deepEqual(await b.keptAnywhere('data', KEY), big, 'for this visit the new words count');
    assert.equal(b.ls.get(KEY), left);
  }
});

test('nothing kept, nothing found', async () => {
  for (const idb of ['works', 'missing'] as const) assert.equal(await (await browser(idb)).keptAnywhere('data', KEY), null);
});
