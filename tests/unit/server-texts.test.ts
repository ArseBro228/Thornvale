// v0.42.0: sentences and names that the server puts together, in another language: the workmanship of a piece behind its name, a
// companion with a name of their own, a wound that bleeds every turn, a class after "a".
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { build, transform, type Plugin } from 'esbuild';
import { compileModule } from 'svelte/compiler';

const lib = fileURLToPath(new URL('../../src/lib/', import.meta.url));
const REAL = /\/i18n\/(index\.svelte|english|words)\.ts$|\.json$|\/(shapesdata|brewsdata)\.ts$/;
const CONTENT = { 'Oak Log': 'Дубова колода', 'Field Mushrooms': 'Польові гриби', 'Iron Sword': 'Залізний меч', 'Iron Pauldrons': 'Залізні наплічники', 'Wandering Monk': 'Мандрівний монах', 'The Wanderer': 'Мандрівець' };
const UI = {
  Crude: 'Груба', Fine: 'Добротна', Superior: 'Вища', Masterwork: 'Шедевральна', Thornblessed: 'Благословенний тернами',
  'Crude make': 'груба якість', 'Fine make': 'добротна якість', 'Thornblessed make': 'благословення тернів', 'Pure temper': 'Чистий гарт',
  Druid: 'Друїд', Companion: 'Супутник', Fire: 'Вогонь', '{0} the {1}': '{0}, {1}', 'Young Wolf': 'Молодий вовк', 'your {0}': '{0}', ' {0}': ' ({0})',
  'you recover {0} HP': 'ти відновлюєш {0} ОЗ', 'you recover {0} mana': 'ти відновлюєш {0} мани', '{0} HP, {1}': '{0} ОЗ, {1}',
  'Auto-dismantled {0} ({1}): {2}.': 'Розібрано: {0} ({1}). Здобуто: {2}.', '{0}, but {1} dodges.': '{0}, але {1} ухиляється.',
  '{0} takes {1}.': '{0}: {1} шкоди.', 'it takes {0}{1} every turn for {2} turns': 'воно отримує {0}{1} щоходу, ходів: {2}', 
  'You gathered {0}. Attempts: {1}, with a find: {2}.': 'Зібрано: {0}. Спроб: {1}, вдалих: {2}.', 'The dark takes the last of your strength while you work.': 'Темрява забирає останні сили просто за роботою.',
  'The works kept {0} as their share.': 'Частка майстерні: {0}.',
  'You are now {0}. Your stats are set to the {1} base, and your stat points are yours to spend again ({2}). Your skill tree is empty and ready.': 'Тепер ти: {0}. Основа класу: {1}. Очки: {2}.',
};
const world = globalThis as unknown as { __s: Record<string, unknown> };
world.__s = {
  store: { get: (k: string) => (k === 'tv-lang' ? 'ua' : null), json: (_: string, d: unknown) => d, setJson() {}, set() {}, del() {} },
  visit: { get: () => null, set() {}, del() {} },
  supabase: { rpc: async (fn: string) => ({ data: fn === 'tr_news' ? { rev: 1, at: '2026-12-28T00:00:00Z', ui: UI, content: CONTENT, code: {} } : [{ code: 'ua', rev: 1 }], error: null }) },
  shelfWords: async () => null, shelfPieces: async () => null, setResponseHook() {}, keptAnywhere: async () => null, keepAnywhere: async () => {}, forget: async () => {},
};
const stand: Plugin = { name: 'stand', setup(b) {
  b.onResolve({ filter: /^\./ }, (a) => {
    const base = new URL(a.path, `file://${a.importer ? a.importer.replace(/[^/]+$/, '') : lib}`).pathname, path = /\.(json|ts)$/.test(base) ? base : `${base}.ts`;
    return REAL.test(path) ? { path } : { path, namespace: 'stand' };
  });
  b.onLoad({ filter: /.*/, namespace: 'stand' }, () => ({ contents: 'module.exports = globalThis.__s;', loader: 'js' }));
  b.onLoad({ filter: /\.svelte\.ts$/ }, async (a) => {
    const js = await transform(readFileSync(a.path, 'utf8'), { loader: 'ts' });
    return { contents: compileModule(js.code, { filename: a.path, generate: 'server' }).js.code, loader: 'js', resolveDir: fileURLToPath(new URL('../../', import.meta.url)) };
  });
} };
const out = await build({
  stdin: { contents: "export { initLang, trServer, translateData } from './i18n/index.svelte.ts';", resolveDir: lib, sourcefile: `${lib}entry.ts` },
  bundle: true, write: false, format: 'esm', platform: 'node', plugins: [stand], logLevel: 'silent',
});
const m = await import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].text).toString('base64')}`) as {
  initLang: () => Promise<void>; trServer: (s: string) => string; translateData: <T>(d: T) => T };
await m.initLang();

test('the workmanship stands behind the name, where it has to agree with nothing', () => {
  assert.equal(m.trServer('Fine Iron Sword'), 'Залізний меч · добротна якість');
  assert.equal(m.trServer('Crude Iron Pauldrons +3'), 'Залізні наплічники +3 · груба якість');
  assert.equal(m.trServer('Thornblessed Fine Iron Sword +1'), 'Залізний меч +1 · благословення тернів · добротна якість');
  assert.equal(m.trServer('Fine Pure Iron Sword'), 'Залізний меч · добротна якість · чистий гарт');
  assert.equal(m.trServer('Masterwork Iron Sword'), 'Шедевральна Залізний меч', 'a language without a row for the make keeps the word where it was');
});

test('a companion is called by name and by what they are', () => {
  assert.equal(m.trServer('Tobin the Wandering Monk'), 'Tobin, мандрівний монах');
  assert.equal(m.trServer('Tobin the Unknown'), 'Tobin the Unknown');
  assert.equal(m.translateData({ pets: [{ id: 'companion', name: 'Companion', power: 0.2 }] }).pets[0].name, 'Супутник');
  assert.equal(m.translateData({ rows: [{ id: 7, name: 'Companion', level: 3 }] }).rows[0].name, 'Companion', "a hero's own name is left alone");
});

test('a wound of every turn is a sentence of its own, and a class is a word like any name', () => {
  assert.equal(m.trServer('It takes 217 fire every turn for 3 turns.'), 'Воно отримує 217 (вогонь) щоходу, ходів: 3.');
  assert.equal(m.trServer('It takes 40 every turn for 2 turns.'), 'Воно отримує 40 щоходу, ходів: 2.');
  assert.equal(m.trServer('You are now a Druid. Your stats are set to the Druid base, and your stat points are yours to spend again (45). Your skill tree is empty and ready.'), 'Тепер ти: Друїд. Основа класу: Друїд. Очки: 45.');
});

test('pieces of a fight that are glued together: a beast of the interface, the deeds of a skill, what the rules took apart', () => {
  assert.equal(m.trServer('Your Young Wolf'), 'Молодий вовк');
  assert.equal(m.trServer('You recover 329 HP, you recover 36 mana.'), 'Ти відновлюєш 329 ОЗ, ти відновлюєш 36 мани.');
  assert.equal(m.trServer('You recover 329 HP, it takes 40 every turn for 2 turns.'), 'Ти відновлюєш 329 ОЗ, воно отримує 40 щоходу, ходів: 2.');
  assert.equal(m.trServer('Auto-dismantled Fine Iron Sword (My rule): 2 × Leather.'), 'Розібрано: Залізний меч · добротна якість (My rule). Здобуто: 2 × Leather.');
});

test('several sentences are read one by one, and no template takes two of them for one', () => {
  const haul = 'You gathered 480 × Oak Log, 31 × Field Mushrooms. Attempts: 505, with a find: 320.', ua = 'Зібрано: 480 × Дубова колода, 31 × Польові гриби. Спроб: 505, вдалих: 320.';
  assert.equal(m.trServer(haul), ua);
  assert.equal(m.trServer(`The dark takes the last of your strength while you work. ${haul}`), `Темрява забирає останні сили просто за роботою. ${ua}`);
  assert.equal(m.trServer(`The dark takes the last of your strength while you work. ${haul} The works kept 12 as their share.`), `Темрява забирає останні сили просто за роботою. ${ua} Частка майстерні: 12.`);
  assert.equal(m.trServer('Liss takes 40.'), 'Liss: 40 шкоди.');
});

test('a line of the ring stays in English until ringtext.ts takes it apart', () => {
  const line = { r: 1, s: 'a', x: "Liss's Grey Wolf bites, but Orek dodges." };
  assert.deepEqual(m.translateData({ log: [{ ...line }] }).log[0], line);
  assert.equal(m.translateData({ news: [{ id: 1, body: line.x }] }).news[0].body, "Liss's Grey Wolf bites, але Orek ухиляється.");
});
