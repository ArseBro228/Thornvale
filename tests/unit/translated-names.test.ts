// v0.40.3: names from the game's data arrive in the player's language. What needs the game's own word (an id, a picture, a rule) goes
// through the English one: in a translated game the steward's quests had no way to go and the cities no picture.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { build, transform, type Plugin } from 'esbuild';
import { compileModule } from 'svelte/compiler';
import { slugOf, wayBack } from '../../src/lib/i18n/english.ts';

const RU: Record<string, string> = { Aurelis: 'Аврелис', Hearthmoor: 'Хартмур', "Steward's hall": 'Зал наместника', 'Hearthmoor Isle': 'Остров Хартмур', 'Ice Axe': 'Ледоруб', 'Pickaxe': 'Ледоруб' };

test('the way back: the English of a shown name', () => {
  const back = wayBack(RU);
  assert.equal(back('Аврелис'), 'Aurelis');
  assert.equal(back('Ледоруб'), 'Ice Axe', 'the first of two');
  assert.equal(back('Aurelis'), 'Aurelis');
  assert.equal(slugOf(back('Остров Хартмур')), 'hearthmoor-isle');
});

// nextstep.svelte.ts itself, with the languages and the kingdoms as they are; everything else it asks is a small stand-in.
const lib = fileURLToPath(new URL('../../src/lib/', import.meta.url));
const REAL = /\/(nextstep|sides|i18n\/index)\.svelte\.ts$|\/i18n\/(english|words)\.ts$|\.json$|\/(shapesdata|brewsdata)\.ts$/;
const world = globalThis as unknown as { __w: Record<string, unknown> };
world.__w = {
  store: { get: (k: string) => (k === 'tv-lang' ? 'ru' : null), json: (_: string, d: unknown) => d, setJson() {}, set() {}, del() {} },
  visit: { get: () => null, set() {}, del() {} },
  supabase: { rpc: async (fn: string) => ({ data: fn === 'tr_news' ? { rev: 1, at: '2026-12-26T00:00:00Z', ui: { x: 'y' }, content: RU, code: {} } : [{ code: 'ru', rev: 1 }], error: null }) },
  shelfWords: async () => null, shelfPieces: async () => null,
  setResponseHook() {}, keptAnywhere: async () => null, keepAnywhere: async () => {}, forget: async () => {},
  game: { me: { character: { side: 'sunreach', location: 'aurelis', city_spot: null } }, zones: [], regions: [], roads: [] },
  city: { spots: [{ id: 'saltgrave_steward', npc: 'steward', city: 'saltgrave' }, { id: 'aurelis_steward', npc: 'steward', city: 'aurelis' }], town: null },
  TOWNSFOLK: [], ISLE_REGIONS: new Set(), STORY: {},
};
const stand: Plugin = { name: 'stand', setup(b) {
  b.onResolve({ filter: /^\./ }, (a) => {
    const from = a.importer ? a.importer.replace(/[^/]+$/, '') : lib;
    const base = new URL(a.path, `file://${from}`).pathname, path = /\.json$/.test(base) ? base : base.endsWith('.ts') ? base : `${base}.ts`;
    return REAL.test(path) ? { path } : { path, namespace: 'stand' };
  });
  b.onLoad({ filter: /.*/, namespace: 'stand' }, () => ({ contents: 'module.exports = globalThis.__w;', loader: 'js' }));
  b.onLoad({ filter: /\.svelte\.ts$/ }, async (a) => {
    const js = await transform(readFileSync(a.path, 'utf8'), { loader: 'ts' });
    return { contents: compileModule(js.code, { filename: a.path, generate: 'server' }).js.code, loader: 'js', resolveDir: fileURLToPath(new URL('../../', import.meta.url)) };
  });
} };

test('in a translated game the steward stands in the capital, not nowhere', async () => {
  const out = await build({
    stdin: { contents: "export { initLang } from './i18n/index.svelte.ts'; export { sides, capitalId } from './sides.svelte.ts'; export { giverTarget } from './nextstep.svelte.ts';", resolveDir: lib, sourcefile: `${lib}entry.ts` },
    bundle: true, write: false, format: 'esm', platform: 'node', plugins: [stand], logLevel: 'silent',
  });
  const m = await import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].text).toString('base64')}`);
  await m.initLang();
  m.sides.list = [{ id: 'sunreach', capital: 'Аврелис' }, { id: 'duskmere', capital: 'Saltgrave' }];
  assert.equal(m.capitalId(m.sides.list[0]), 'aurelis');
  assert.deepEqual(m.giverTarget({ id: 'st_sunreach_1', npc: 'steward' }), { zone: 'aurelis', spot: 'aurelis_steward' });
});

test('a name is never made into an id or compared as one without its English', () => {
  const bad: string[] = [];
  const walk = (d: string) => {
    for (const f of readdirSync(d, { withFileTypes: true })) {
      if (f.isDirectory()) { walk(`${d}/${f.name}`); continue; }
      if (!/\.(svelte|ts)$/.test(f.name) || /^Admin/.test(f.name)) continue;
      readFileSync(`${d}/${f.name}`, 'utf8').split('\n').forEach((l, i) => {
        // `x === side.capital.toLowerCase()` and `/axe/.test(item.name)`
        if (/[!=]==\s*[\w.?!()]*\.(name|title|capital)\??\.toLowerCase\(\)|\.(name|title|capital)\??\.toLowerCase\(\)\s*[!=]==/.test(l) && !l.includes('lab.')
          || /\/[a-z|]{3,}\/i?\.test\((\w+\.)+(name|title)\)/.test(l)) bad.push(`${d}/${f.name}:${i + 1}: ${l.trim().slice(0, 120)}`);
      });
    }
  };
  walk('src');
  assert.deepEqual(bad, []);
});
