// v0.39.8: a browser that refuses its storage must not stop the game, and nobody goes past src/lib/store.ts.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { store } from '../../src/lib/store.ts';

const put = (get: () => unknown) => Object.defineProperty(globalThis, 'localStorage', { configurable: true, get });
const real = () => {
  const m = new Map<string, string>();
  return { getItem: (k: string) => m.get(k) ?? null, setItem: (k: string, v: string) => void m.set(k, v), removeItem: (k: string) => void m.delete(k), m };
};

test('with a storage it is used', () => {
  const s = real();
  put(() => s);
  store.set('a', '1');
  assert.equal(s.m.get('a'), '1');
  store.setJson('j', { x: 2 });
  assert.deepEqual(store.json('j', {}), { x: 2 });
  store.del('a');
  assert.equal(store.get('a'), null);
});

test('half a text or none gives the fallback', () => {
  const s = real();
  put(() => s);
  s.m.set('j', '{"x":');
  assert.deepEqual(store.json('j', { x: 0 }), { x: 0 });
  assert.deepEqual(store.json('none', [1]), [1]);
  s.m.set('n', 'null');
  assert.deepEqual(store.json('n', {}), {});
});

test('a browser that throws at the very name: values last for the visit', () => {
  put(() => { throw new Error('SecurityError'); });
  assert.equal(store.get('b'), null);
  store.set('b', 'x');
  assert.equal(store.get('b'), 'x');
  store.del('b');
  assert.equal(store.get('b'), null);
  assert.deepEqual(store.json('b', 7), 7);
});

test('a full storage keeps the new value for the visit, not the older one', () => {
  const s = real();
  s.m.set('c', 'old');
  put(() => ({ ...s, setItem: () => { throw new Error('QuotaExceededError'); } }));
  store.set('c', 'new');
  assert.equal(store.get('c'), 'new');
});

test('nothing else in the client touches localStorage', () => {
  const root = new URL('../../src/', import.meta.url);
  const bad: string[] = [];
  for (const f of readdirSync(root, { recursive: true, withFileTypes: true })) {
    if (!f.isFile() || !/\.(ts|svelte)$/.test(f.name)) continue;
    const path = `${f.parentPath}/${f.name}`.replaceAll('//', '/');
    // The /watch page is a tiny page of its own.
    if (/lib\/store\.ts$|\/watch\//.test(path)) continue;
    readFileSync(path, 'utf8').split('\n').forEach((l, i) => {
      if (/localStorage\b/.test(l.replace(/\/\/.*$/, '').replace(/^\s*(\*|\/\*).*/, ''))) bad.push(`${path}:${i + 1}`);
    });
  }
  assert.deepEqual(bad, [], 'use store from src/lib/store.ts');
});
