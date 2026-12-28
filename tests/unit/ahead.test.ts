// v0.42.0: the world comes onto the device while somebody reads the start page (fetchWorldAhead in src/lib/contentcache.ts).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { moduleOf } from './module.ts';
import { WORLD } from '../../src/lib/worldtables.ts';

const REAL = /\/(contentcache|contentcopy|worldtables|i18n\/words)\.ts$/;
/** A device with its storage, the website's shelf (`shelf`: the tables on it) and a server that counts what it is asked. */
async function visit(shelf: string[], device = new Map<string, unknown>()) {
  const v = { device, server: [] as string[], website: [] as string[], doors: new Map<string, () => void>(), hold: '', dict: { Wolf: 'Вовк' } as Record<string, string>, i18n: { lang: 'ua', rev: 0 } };
  const m = await moduleOf("export { keptRows, fetchWorldAhead } from './contentcache'; export { expectWords, wordsCame } from './i18n/words';", REAL, {
    url: 'https://db.example', hashOf: () => 'site', ENGLISH: 'x', i18n: v.i18n,
    supabase: { rpc: async (fn: string) => { v.server.push(fn); return { data: { _w: false, _h: 0, ...Object.fromEntries(Object.values(WORLD).map((w) => [w.table, 1])) }, error: null }; } },
    kept: async (_: string, k: string) => device.get(k) ?? null, keep: async (_: string, k: string, x: unknown) => { device.set(k, x); },
    translateData: (rows: { name: string }[]) => { for (const r of rows) r.name = v.dict[r.name] ?? r.name; return rows; },
    shelfRows: async (_: string, name: string) => {
      v.website.push(name);
      if (v.hold === name) await new Promise<void>((go) => v.doors.set(name, go));
      return shelf.includes(name) ? JSON.stringify([{ id: name, name: 'Wolf' }]) : null;
    },
  });
  return Object.assign(v, m) as typeof v & { keptRows: (n: string, t: string, load: () => Promise<unknown>) => Promise<{ name: string }[]>; fetchWorldAhead: () => Promise<void>; expectWords: (...p: string[]) => void; wordsCame: (...p: string[]) => void };
}
const settle = () => new Promise((r) => setTimeout(r, 30));
const never = async () => { throw new Error('the server is asked for a table that is here'); };

test('the start page brings the world onto the device from the website alone, once its words are here', async () => {
  const v = await visit(Object.keys(WORLD).filter((n) => n !== 'oaths'));
  v.expectWords('names');
  void v.fetchWorldAhead();
  await settle();
  assert.deepEqual(v.website, [], 'the words come first');
  v.i18n.rev = 5;
  v.wordsCame('names');
  await settle();
  assert.deepEqual([v.website.length, v.server], [Object.keys(WORLD).length, ['content_revs']], 'the server says the revisions, and is not asked for the table that is missing');
  assert.equal((await v.keptRows('zones', 'zones', never))[0].name, 'Вовк');
  assert.equal(v.website.filter((n) => n === 'zones').length, 1, 'the game finds it on the device');
  assert.deepEqual(await v.keptRows('oaths', 'oaths', async () => [{ id: 'o', name: 'Wolf' }]), [{ id: 'o', name: 'Вовк' }], 'the game gets the missing one from the server');
});

test('a table that is just coming is not fetched twice, and one that does not come is asked for by the game', async () => {
  const v = await visit(['zones']);
  v.i18n.rev = 5;
  v.hold = 'zones';
  void v.fetchWorldAhead();
  await settle();
  const zones = v.keptRows('zones', 'zones', never);
  v.hold = '';
  v.doors.get('zones')!();
  assert.equal((await zones)[0].name, 'Вовк');
  assert.equal(v.website.filter((n) => n === 'zones').length, 1);
  assert.equal((await v.keptRows('monsters', 'monsters', async () => [{ id: 'm', name: 'Wolf' }]))[0].name, 'Вовк');
});

test('a browser that saves data fetches nothing ahead', async () => {
  const at = Object.getOwnPropertyDescriptor(globalThis, 'navigator')!, v = await visit(['zones']);
  Object.defineProperty(globalThis, 'navigator', { value: { connection: { saveData: true } }, configurable: true });
  try { await v.fetchWorldAhead(); await settle(); } finally { Object.defineProperty(globalThis, 'navigator', at); }
  assert.deepEqual([v.website, v.server], [[], []]);
});
