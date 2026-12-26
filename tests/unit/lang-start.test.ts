// v0.41.6: how a game in another language starts (initLang in src/lib/i18n/index.svelte.ts): what is asked of the server, and what comes
// from the device and from the website.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { build, transform, type Plugin } from 'esbuild';
import { compileModule } from 'svelte/compiler';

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
async function start(over: { server?: Record<string, (a: any) => unknown>; device?: unknown; website?: unknown }) {
  code ??= build({
    stdin: { contents: "export * from './i18n/index.svelte.ts';", resolveDir: lib, sourcefile: `${lib}entry.ts` },
    bundle: true, write: false, format: 'esm', platform: 'node', plugins: [stand], logLevel: 'silent',
  }).then((r) => r.outputFiles[0].text);
  const asked: [string, any][] = [], saved: any[] = [], website: string[] = [];
  world.__s = {
    store: { get: (k: string) => (k === 'tv-lang' ? 'ua' : null), json: (_: string, d: unknown) => d, setJson() {}, set() {}, del() {} },
    url: 'https://db.example', setResponseHook() {}, forget: async () => {},
    keptAnywhere: async () => over.device ?? null, keepAnywhere: async (_a: string, _b: string, d: unknown) => { saved.push(d); },
    shelfWords: async (_server: string, lang: string) => { website.push(lang); return over.website ?? null; },
    supabase: { rpc: async (fn: string, a: any) => {
      asked.push([fn, a]);
      const f = { tr_languages: () => [{ code: 'ua', rev: 5, published: true }], ...over.server }[fn];
      return f ? { data: f(a), error: null } : { data: null, error: { code: 'PGRST202', message: `Could not find the function public.${fn}` } };
    } },
  };
  const m = await import(`data:text/javascript;base64,${Buffer.from(`${await code}\n// ${n++}`).toString('base64')}`);
  const t0 = Date.now();
  await m.initLang();
  return { m, asked, saved, website, ms: Date.now() - t0 };
}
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
