// v0.41.6: how a game in another language starts (initLang in src/lib/i18n/index.svelte.ts): what is asked of the server, and what comes
// from the device and from the website.
import { mock, test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { build, transform, type Plugin } from 'esbuild';
import { compileModule } from 'svelte/compiler';
import { cutWords, type Piece, type Words } from '../../src/lib/i18n/words.ts';

const lib = fileURLToPath(new URL('../../src/lib/', import.meta.url));
const REAL = /\/i18n\/index\.svelte\.ts$|\/i18n\/(english|words)\.ts$|\.json$|\/(shapesdata|brewsdata)\.ts$/;
const world = globalThis as unknown as { __s: any };
/** The module as it is; the store, the server and the website are stand-ins (globalThis.__s, read when they are called). */
const stand: Plugin = { name: 'stand', setup(b) {
  b.onResolve({ filter: /^\./ }, (a) => {
    const from = a.importer ? a.importer.replace(/[^/]+$/, '') : lib;
    const base = new URL(a.path, `file://${from}`).pathname, path = /\.json$/.test(base) ? base : base.endsWith('.ts') ? base : `${base}.ts`;
    return REAL.test(path) ? { path } : { path, namespace: 'stand' };
  });
  b.onLoad({ filter: /.*/, namespace: 'stand' }, () => ({ contents: 'module.exports = globalThis.__s;', loader: 'js' }));
  b.onLoad({ filter: /\.svelte\.ts$/ }, async (a) => {
    const js = await transform(readFileSync(a.path, 'utf8'), { loader: 'ts' });
    return { contents: compileModule(js.code, { filename: a.path, generate: 'server' }).js.code, loader: 'js', resolveDir: fileURLToPath(new URL('../../', import.meta.url)) };
  });
} };
let code: Promise<string> | null = null, n = 0;
type Over = { server?: Record<string, (a: any) => unknown>; device?: unknown; website?: unknown; pieces?: unknown; store?: Record<string, string>; gate?: boolean; wait?: boolean };
async function start(over: Over) {
  code ??= build({
    stdin: { contents: "export * from './i18n/index.svelte.ts';", resolveDir: lib, sourcefile: `${lib}entry.ts` },
    bundle: true, write: false, format: 'esm', platform: 'node', plugins: [stand], logLevel: 'silent',
  }).then((r) => r.outputFiles[0].text);
  const asked: [string, any][] = [], saved: any[] = [], website: string[] = [], kept: Record<string, string> = over.store ?? { 'tv-lang': 'ua' };
  let hook: (data: unknown, text: string) => unknown = (x) => x;
  world.__s = {
    store: { get: (k: string) => kept[k] ?? null, json: (_: string, d: unknown) => d, setJson() {}, set(k: string, v: string) { kept[k] = v; }, del() {} },
    url: 'https://db.example', setResponseHook(h: typeof hook) { hook = h; }, forget: async () => {},
    shelf: async () => (over.pieces ? { pieces: { ua: {} } } : null), shelfPieces: async () => over.pieces ?? null,
    keptAnywhere: async () => over.device ?? null, keepAnywhere: async (_a: string, _b: string, d: unknown) => { saved.push(d); },
    shelfWords: async (_server: string, lang: string) => { website.push(lang); return over.website ?? null; },
    supabase: { rpc: async (fn: string, a: any) => {
      asked.push([fn, a]);
      const f = { tr_languages: () => [{ code: 'ua', rev: 5, published: true }], ...over.server }[fn];
      return f ? { data: f(a), error: null } : { data: null, error: { code: 'PGRST202', message: `Could not find the function public.${fn}` } };
    } },
  };
  const m = await import(`data:text/javascript;base64,${Buffer.from(`${await code}\n// ${n++}`).toString('base64')}`);
  const t0 = Date.now(), going = m.initLang(over.gate);
  if (!over.wait) await going;
  return { m, asked, saved, website, kept, going, ms: Date.now() - t0, answer: async (x: unknown) => hook(structuredClone(x), JSON.stringify(x)) };
}
const tick = (ms = 5) => new Promise((r) => setTimeout(r, ms));
/** Everything that can go on without the clock has gone on. */
const settle = async () => { for (let i = 0; i < 20; i++) await new Promise((r) => setImmediate(r)); };
const copy = { rev: 5, at: '2026-12-20T00:00:00Z', ui: { Attack: 'Атака' }, content: { Hearthmoor: 'Гартмур' }, code: {} };

test('nothing new: the kept dictionary, and only the list of languages is asked for', async () => {
  const r = await start({ device: copy });
  assert.deepEqual(r.asked.map((x) => x[0]), ['tr_languages']);
  assert.deepEqual([r.m.__t('Attack'), r.m.trData('Hearthmoor'), r.saved, r.website], ['Атака', 'Гартмур', [], []]);
});

test('after a release: only the news, and they are kept', async () => {
  const r = await start({ device: { ...copy, rev: 4 }, server: { tr_news: () => ({ rev: 5, at: 'now', ui: { Flee: 'Втеча' }, gone: [['content', 'Hearthmoor']] }) } });
  assert.deepEqual(r.asked, [['tr_languages', undefined], ['tr_news', { p_lang: 'ua', p_rev: 4, p_since: copy.at, p_after: null }]]);
  assert.deepEqual([r.m.__t('Attack'), r.m.__t('Flee'), r.m.trData('Hearthmoor')], ['Атака', 'Втеча', 'Hearthmoor']);
  assert.deepEqual(r.saved, [{ rev: 5, at: 'now', ui: { Attack: 'Атака', Flee: 'Втеча' }, content: {}, code: {} }]);
});

test('the first visit: the website\'s copy, topped up by the server', async () => {
  const r = await start({ website: { ...copy, rev: 4 }, server: { tr_news: () => ({ rev: 5, at: 'now', ui: { Flee: 'Втеча' } }) } });
  await tick();   // v0.42.0: the game does not wait for the news
  assert.deepEqual([r.website, r.asked[1][1].p_since, r.m.__t('Attack'), r.m.__t('Flee'), r.saved.length], [['ua'], copy.at, 'Атака', 'Втеча', 1]);
});

test('a slow server: the game begins with the website\'s copy', async () => {
  const r = await start({ website: { ...copy, rev: 4 }, server: { tr_news: () => new Promise(() => {}) } });
  assert.equal(r.m.__t('Attack'), 'Атака');
  assert.ok(r.ms < 3000, `${r.ms} ms`);
});

test('a server before v0.41.6: the whole dictionary, as before', async () => {
  const r = await start({ device: { ...copy, at: undefined, rev: 4 }, server: { tr_dict: (a) => (assert.equal(a.p_rev, 4), { ...copy, at: undefined, rev: 5, ui: { Attack: 'Удар' } }) } });
  assert.deepEqual(r.asked.map((x) => x[0]), ['tr_languages', 'tr_news', 'tr_dict']);
  assert.deepEqual([r.m.__t('Attack'), r.saved.length], ['Удар', 1]);
});

test('no answer at all: the words that are here', async () => {
  const r = await start({ device: { ...copy, rev: 3 }, server: { tr_languages: () => null, tr_news: () => null } });
  assert.deepEqual([r.m.__t('Attack'), r.saved], ['Атака', []]);
});

// ---- v0.42.0: the first visit, the words in pieces ----

const whole: Words = {
  rev: 5, at: '2026-12-20T00:00:00Z', ui: { 'Play now': 'Грати', Attack: 'Атака', 'A long chapter.': 'Довгий розділ.', 'the {0}': '{0}', ' (critical!)': '(крит!)' },
  content: { 'Grey Wolf': 'Сірий вовк', Hearthmoor: 'Гартмур' }, code: { e_gold: ['Мало золота', null] },
};
const at: Record<string, Piece> = { 'Play now': 'start', 'A long chapter.': 'books' };
/** The pieces on the website; each comes when the test says so (`come(n)`, null: it is not there). */
function pieces(w = whole) {
  const cut = cutWords(w, (k) => at[k] ?? 'ui'), come: ((ok?: boolean) => void)[] = [], heard: ((b: number) => void)[] = [], wanted: number[] = [];
  const doors = [cut.ui, cut.names, cut.books].map((x, n) => new Promise<Words | null>((r) => { come[n] = (ok = true) => r(ok ? x : null); }));
  return { come, heard, wanted, shelf: { start: cut.start.ui, bytes: [10, 20, 30], read: (n: number, h: (b: number) => void) => { wanted.push(n); heard[n] = h; return doors[n]; } } };
}
const news = { tr_news: () => ({ rev: 5, same: true }) };

test('the first visit: the start page with its few words, the game with those of the interface, and a name waits until the names are here', async (t) => {
  const p = pieces(), r = await start({ pieces: p.shelf, server: news, gate: true });
  assert.deepEqual([r.m.__t('Play now'), r.m.__t('Attack'), p.wanted], ['Грати', 'Attack', [0]], 'the start page does not wait for the rest');
  const wolf = r.answer({ foe: 'Grey Wolf', at: '2026-12-20T00:00:00Z' });
  let known: unknown = null;
  void wolf.then((x) => { known = x; });
  p.come[0]();
  await tick();
  assert.deepEqual([r.m.__t('Attack'), r.m.trServer('the Grey Wolf'), known, p.wanted], ['Атака', 'the Grey Wolf', null, [0, 1]]);
  assert.deepEqual(await r.answer({ at: '2026-12-20T00:00:00Z', kind: 'rat' }), { at: '2026-12-20T00:00:00Z', kind: 'rat' }, 'an answer without words does not wait');
  t.mock.timers.enable({ apis: ['setTimeout'] });
  p.come[1]();
  assert.deepEqual(await wolf, { foe: 'Сірий вовк', at: '2026-12-20T00:00:00Z' });
  await settle();
  assert.deepEqual([r.m.trServer('the Grey Wolf'), r.saved.length, p.wanted], ['Сірий вовк', 0, [0, 1]], 'a part is not kept as the whole; the books leave the line to the first screen');
  t.mock.timers.tick(6000);
  await settle();
  assert.deepEqual(p.wanted, [0, 1, 2]);
  p.come[2]();
  await settle();
  assert.deepEqual([r.m.__t('A long chapter.'), r.saved, r.website], ['Довгий розділ.', [whole], []]);
  assert.deepEqual(r.asked.map((x) => x[0]), ['tr_languages', 'tr_news']);
});

test('in pieces or whole: the same words', async (t) => {
  const p = pieces();
  for (const go of p.come) go();
  t.mock.timers.enable({ apis: ['setTimeout'] });
  const cut = await start({ pieces: p.shelf, server: news }), one = await start({ website: whole, server: news });
  await settle();
  t.mock.timers.tick(6000);
  await settle();
  const say = (m: any) => [m.__t('Play now'), m.__t('A long chapter.'), m.__t(' (critical!)'), m.trServer('The Grey Wolf'), m.trData('Hearthmoor'), m.i18n.rev, Object.keys(whole.ui).map((k) => m.__t(k))];
  assert.deepEqual(say(cut.m), say(one.m));
  assert.deepEqual(cut.saved, one.saved);
});

test('a piece that is not there: the whole dictionary instead; words newer than the website\'s come on top', async () => {
  const p = pieces(), going = start({ pieces: p.shelf, website: whole, server: { tr_news: (a) => (assert.equal(a.p_since, whole.at), { rev: 6, at: 'now', ui: { Attack: 'Удар' } }) } });
  p.come[0]();
  p.come[1](false);
  const r = await going;
  await tick();
  assert.deepEqual([r.website, r.m.trData('Hearthmoor'), r.m.__t('Attack'), r.m.i18n.rev, r.saved.length], [['ua'], 'Гартмур', 'Удар', 6, 1]);
});

test('nothing more comes: after ten seconds of silence the game begins with the words it has, and a slow line is not silence', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout'] });
  const settle = async () => { for (let i = 0; i < 20; i++) await new Promise((r) => setImmediate(r)); };
  const p = pieces(), r = await start({ pieces: p.shelf, server: news, wait: true });
  let begun = false;
  void r.going.then(() => { begun = true; });
  await settle();
  for (let i = 0; i < 5; i++) { t.mock.timers.tick(9000); p.heard[0](1); await settle(); }
  assert.equal(begun, false, 'something came every nine seconds');
  t.mock.timers.tick(10_000);
  await settle();
  assert.deepEqual([begun, r.m.__t('Attack'), await r.answer('Grey Wolf')], [true, 'Attack', 'Grey Wolf']);
  mock.timers.reset();
});

test('a new player gets the language of the browser if the website has its words, and only a new player', async () => {
  const at = Object.getOwnPropertyDescriptor(globalThis, 'navigator')!, doc = (globalThis as any).document;
  const as = async (languages: string[], over: Over) => {
    Object.defineProperty(globalThis, 'navigator', { value: { languages }, configurable: true });
    (globalThis as any).document = { documentElement: {}, getElementById: () => null };
    try { return await start({ gate: true, store: {}, server: news, ...over }); } finally { Object.defineProperty(globalThis, 'navigator', at); (globalThis as any).document = doc; }
  };
  const uk = ['uk-UA', 'uk', 'en-US'], there = () => pieces().shelf;
  const r = await as(uk, { pieces: there() });
  assert.deepEqual([r.m.i18n.lang, r.kept['tv-lang'], r.m.__t('Play now')], ['ua', 'ua', 'Грати']);
  assert.equal((await as(['ru-UA', 'uk'], { pieces: there() })).m.i18n.lang, 'ua', 'the first one that is there');
  for (const [why, got] of Object.entries({
    'English comes first': await as(['en-GB', 'uk'], { pieces: there() }), 'no such words': await as(uk, {}), 'another language': await as(['pl'], { pieces: there() }),
    'has played here': await as(uk, { pieces: there(), store: { 'tv-known': '1' } }), 'has a login': await as(uk, { pieces: there(), gate: false }), 'has chosen': await as(uk, { pieces: there(), store: { 'tv-lang': 'en' } }),
  })) assert.deepEqual([got.m.i18n.lang, got.m.__t('Play now')], ['en', 'Play now'], why);
});

test('dates and numbers: an English game writes them in English, in a browser set to any language', async () => {
  const was = Object.getOwnPropertyDescriptor(globalThis, 'navigator')!;
  const browser = (language: string) => Object.defineProperty(globalThis, 'navigator', { value: { language, languages: [language] }, configurable: true });
  const saturday = new Date(Date.UTC(2024, 0, 6, 12));
  try {
    const r = await start({ store: { 'tv-lang': 'en' } });
    const day = () => saturday.toLocaleDateString(r.m.dateLocale(), { weekday: 'long', timeZone: 'UTC' });
    browser('ru-RU');
    assert.deepEqual([r.m.dateLocale(), day(), (1234.5).toLocaleString()], ['en-GB', 'Saturday', '1,234.5']);
    browser('en-US');
    assert.deepEqual([r.m.dateLocale(), day()], ['en-US', 'Saturday']);
    const u = await start({ device: copy });
    assert.equal(u.m.dateLocale(), 'uk');
  } finally {
    Object.defineProperty(globalThis, 'navigator', was);
  }
});
