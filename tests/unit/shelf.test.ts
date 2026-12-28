// v0.41.6: the world and the dictionaries as files of the website (src/lib/shelf.ts, worldtables.ts, i18n/words.ts, scripts/lib/shelf.mjs).
import { afterEach, test } from 'node:test';
import assert from 'node:assert/strict';
import { addNews, allPieces, newestWords, noWords, type News, type Words } from '../../src/lib/i18n/words.ts';
import { allRows, revOf, WORLD } from '../../src/lib/worldtables.ts';
import { fillShelf } from '../../scripts/lib/shelf.mjs';
import { pieceOf } from '../../scripts/lib/wordcut.mjs';
import { serverCatalog, uiFiles } from '../../scripts/i18n-catalog.mjs';

// ---- a small game server and a small website ----

type Row = Record<string, unknown>;
type Text = { section: 'ui' | 'content' | 'code'; key: string; text: string; at: string };
/** The Supabase client as far as the build of the site uses it, over rows in memory. `log` keeps what was asked. */
function gameServer(tables: Record<string, Row[]>, words: Record<string, { rev: number; published: boolean; texts: Text[]; gone?: [string, string, string][] }> = {}) {
  const revs: Record<string, number | boolean> = { _w: false, _h: 0, ...Object.fromEntries(Object.keys(tables).map((t) => [t, 1])) };
  const s = {
    log: [] as string[], revs, tables, words, page: 3, fail: null as null | ((what: string) => boolean), clock: '2026-12-26T12:00:00Z',
    from(table: string) {
      const by: string[] = [], where: ((r: Row) => boolean)[] = [];
      let a = 0, b = Infinity, columns = '*';
      const q: any = {
        select(c: string) { columns = c; return q; },
        not(c: string, _op: string, v: string) { where.push((r) => !String(r[c]).includes(v.replaceAll('%', ''))); return q; },
        eq(c: string, v: string) { where.push((r) => r[c] === v); return q; },
        order(c: string) { by.push(c); return q; },
        range(x: number, y: number) { a = x; b = y; return q; },
        then(ok: (r: unknown) => void) {
          s.log.push(`${table} ${a}`);
          if (s.fail?.(table) || !s.tables[table]) return ok({ data: null, error: { message: 'no' } });
          const rows = s.tables[table].filter((r) => where.every((w) => w(r))).sort((x, y) => { for (const c of by) if (x[c] !== y[c]) return (x[c] as string) < (y[c] as string) ? -1 : 1; return 0; });
          ok({ data: rows.slice(a, b + 1).map((r) => (columns === '*' ? r : Object.fromEntries(columns.split(', ').map((c) => [c, r[c]])))), error: null });
        },
      };
      return q;
    },
    /** Set for a server before world_page(): then its tables are read. */
    before: false, patience: 0,
    async rpc(fn: string, args: any = {}): Promise<{ data: any; error: any }> {
      if (fn === 'world_page') {
        if (s.before) return { data: null, error: { code: 'PGRST202', message: 'no such function' } };
        let q = s.from(args.p_table).select(args.p_columns?.join(', ') ?? '*');
        if (args.p_table === 'item_templates') q = q.not('id', 'like', '%~%');
        if (args.p_eq) q = q.eq(args.p_eq[0], args.p_eq[1]);
        for (const o of args.p_order) q = q.order(o);
        return await q.range(args.p_from, args.p_from + 999);
      }
      s.log.push(fn);
      if (fn === 'tr_news' && s.patience-- > 0) return { data: null, error: { message: 'Too many requests. Wait a moment.', details: '{"k": "e_play_rate", "p": []}' } };
      if (s.fail?.(fn)) return { data: null, error: { message: 'no' } };
      if (fn === 'content_revs') return { data: { ...revs }, error: null };
      if (fn === 'tr_languages') return { data: Object.entries(words).map(([code, w]) => ({ code, rev: w.rev, published: w.published })), error: null };
      return { data: news(words[args.p_lang], args.p_rev, args.p_since, args.p_after), error: null };
    },
  };
  function news(w: (typeof words)[string], rev: number | null, since: string | null, after: [string, string] | null): News {
    if (rev === w.rev && !after) return { rev: w.rev, same: true };
    const all = w.texts.filter((t) => (!since || t.at > since) && (!after || [t.section, t.key].join() > after.join())).sort((x, y) => ([x.section, x.key].join() < [y.section, y.key].join() ? -1 : 1));
    const page = all.slice(0, s.page), out: News = { rev: w.rev, at: s.clock, ui: {}, content: {}, code: {} };
    for (const t of page) if (t.section === 'code') out.code![t.key] = [t.text, null]; else out[t.section]![t.key] = t.text;
    if (since && !after) out.gone = (w.gone ?? []).filter((g) => g[2] > since).map((g) => [g[0] as 'ui', g[1]]);
    if (page.length === s.page) out.next = [page.at(-1)!.section, page.at(-1)!.key];
    return out;
  }
  return s;
}
const text = (section: Text['section'], key: string, t: string, at = '2026-12-01T00:00:00Z'): Text => ({ section, key, text: t, at });

const real = globalThis.fetch;
afterEach(() => { globalThis.fetch = real; });
/** The website: its files as fillShelf() made them. A missing file is the start page, as Cloudflare answers. */
function website(files: { fileName: string; source: string }[], index: unknown) {
  const asked: string[] = [], at = new Map([['/shelf.json', JSON.stringify(index)], ...files.map((f) => [`/${f.fileName}`, f.source] as [string, string])]);
  globalThis.fetch = (async (path: string) => {
    const p = String(path).replace('https://game.example', '');
    asked.push(p);
    return at.has(p) ? new Response(at.get(p), { headers: { 'content-type': 'application/json' } }) : new Response('<!doctype html>', { headers: { 'content-type': 'text/html' } });
  }) as typeof fetch;
  return asked;
}

// ---- the dictionary ----

const kept: Words = { rev: 3, at: '2026-12-20T00:00:00Z', ui: { Attack: 'Атака', Old: 'Старе' }, content: { rat: 'Щур' }, code: { e_gold: ['Мало золота', null] } };

test('news are written into the copy: new and changed texts, and what is gone', () => {
  const next = addNews(kept, { rev: 4, ui: { Attack: 'Удар' }, content: { wolf: 'Вовк' }, gone: [['ui', 'Old'], ['code', 'e_gold'], ['content', 'never']] });
  assert.deepEqual([next.ui, next.content, next.code], [{ Attack: 'Удар' }, { rat: 'Щур', wolf: 'Вовк' }, {}]);
  assert.equal(kept.ui.Old, 'Старе', 'the copy given is left alone');
  assert.deepEqual(addNews(kept, { rev: 4, ui: { Old: 'Знову' }, gone: [['ui', 'Old']] }).ui, { Attack: 'Атака', Old: 'Знову' }, 'taken out and put back');
});

test('a kept copy that is current costs one question; an older one gets the news in pages', async () => {
  const none = async () => { throw new Error('the website is not asked when there is a copy'); };
  assert.equal(await newestWords(kept, async () => ({ rev: 3, same: true }), none), 'same');
  const s = gameServer({}, { ua: { rev: 5, published: true, gone: [['ui', 'Old', '2026-12-21T00:00:00Z']], texts: [text('ui', 'Attack', 'Атака'), ...['a', 'b', 'c', 'd'].map((k) => text('content', k, k.toUpperCase(), '2026-12-22T00:00:00Z'))] } });
  const ask = async (p_rev: any, p_since: any, p_after: any) => (await s.rpc('tr_news', { p_lang: 'ua', p_rev, p_since, p_after })).data as News;
  const got = await newestWords(kept, ask, none);
  assert.deepEqual(got, { rev: 5, at: s.clock, ui: { Attack: 'Атака' }, content: { rat: 'Щур', a: 'A', b: 'B', c: 'C', d: 'D' }, code: kept.code });
  assert.equal(s.log.length, 2, 'two pages');
});

test('without a copy: the website\'s one at once, then what is newer; without that, the whole of it in pages', async () => {
  const seen: Words[] = [];
  const got = await newestWords(null, async (rev, since) => { assert.deepEqual([rev, since], [3, kept.at]); return { rev: 4, at: 'later', ui: { New: 'Нове' } }; }, async () => kept, (w) => seen.push(w));
  assert.deepEqual(seen, [kept]);
  assert.deepEqual([(got as Words).rev, (got as Words).at, (got as Words).ui.New, (got as Words).content.rat], [4, 'later', 'Нове', 'Щур']);
  assert.equal(await newestWords(null, async () => ({ rev: 3, same: true }), async () => kept), kept);
  const asked: unknown[] = [];
  const whole = await newestWords(null, async (rev, since, after) => { asked.push([rev, since, after]); return after ? { rev: 9, at: 'second', ui: { b: 'Б' } } : { rev: 8, at: 'first', ui: { a: 'А' }, next: ['ui', 'a'] }; }, async () => null);
  assert.deepEqual(asked, [[null, null, null], [null, null, ['ui', 'a']]]);
  assert.deepEqual(whole, { rev: 8, at: 'first', ui: { a: 'А', b: 'Б' }, content: {}, code: {} }, 'dated by its first page: what came while the rest was read is asked for next time');
  // a copy from before v0.41.6 does not say how old it is
  assert.equal(((await newestWords({ ...kept, at: undefined }, async (rev) => (assert.equal(rev, null), { rev: 1, at: 'x', ui: {} }), async () => null)) as Words).content.rat, undefined);
});

test('a page that does not come: never a part as the whole', async () => {
  const breaks = async (_r: unknown, _s: unknown, after: unknown) => (after ? null : { rev: 4, at: 'x', ui: { a: 'А' }, next: ['ui', 'a'] as [string, string] });
  assert.equal(await newestWords(kept, breaks, async () => null), null, 'the kept copy stays');
  assert.equal(await newestWords(null, breaks, async () => kept), kept, 'the website\'s one is better than nothing');
  assert.equal(await newestWords(null, breaks, async () => null), null);
  assert.deepEqual(noWords(), { rev: 0, ui: {}, content: {}, code: {} });
});

// ---- the tables ----

test('every row of a table, a thousand at a time, and never a part', async () => {
  const s = gameServer({ zones: Array.from({ length: 2001 }, (_, i) => ({ id: String(i).padStart(5, '0'), sort: 0 })), item_templates: [{ id: 'bow', slot: 'weapon' }, { id: 'bow~28', slot: 'weapon' }, { id: 'arrow', slot: 'arrows', min_level: 1 }] });
  assert.equal((await allRows(s, WORLD.zones))!.length, 2001);
  assert.deepEqual(s.log, ['zones 0', 'zones 1000', 'zones 2000']);
  assert.deepEqual((await allRows<Row>(s, WORLD.item_briefs_2))!.map((r) => r.id), ['arrow', 'bow'], 'a reforged piece brings its own data');
  assert.deepEqual((await allRows<Row>(s, WORLD.arrow_types))!.map((r) => r.id), ['arrow']);
  s.fail = () => s.log.at(-1) === 'zones 1000';
  assert.equal(await allRows(s, WORLD.zones), null);
});

test('a revision: the table\'s own count, and what the hero knows where rows are hidden', () => {
  const revs = { zones: 4, perks: 7, _w: true, _h: 2 };
  assert.deepEqual([revOf(revs, 'zones'), revOf(revs, 'perks'), revOf(revs, 'dungeons'), revOf(null, 'zones')], ['4|', '7|true|2', null, null]);
});

// ---- the build lays them out, the game takes them ----

const SERVER = 'https://db.example';
const world = () => Object.fromEntries([...new Set(Object.values(WORLD).map((w) => w.table))].map((t) => [t, [{ id: `${t}_1`, sort: 1 }]])) as Record<string, Row[]>;
const ua = () => ({ ua: { rev: 5, published: true, texts: [text('ui', 'Attack', 'Атака'), text('content', 'rat', 'Щур')] }, ru: { rev: 2, published: false, texts: [text('ui', 'Attack', 'x')] } });

test('the build lays out every table and every published dictionary, and the game finds them by their revision', async () => {
  const s = gameServer(world(), ua());
  const out = (await fillShelf({ db: s, server: SERVER }))!;
  assert.deepEqual(Object.keys(out.index.tables).sort(), Object.keys(WORLD).sort());
  assert.deepEqual([Object.keys(out.index.words), out.index.site, out.taken, out.files.length], [['ua'], 'db.example', 0, Object.keys(WORLD).length + 1]);
  const asked = website(out.files, out.index);
  const { shelfRows, shelfWords } = await import('../../src/lib/shelf.ts?a' as string);
  assert.deepEqual(JSON.parse(await shelfRows(SERVER, 'zones', '1|')), [{ id: 'zones_1', sort: 1 }]);
  assert.equal(await shelfRows(SERVER, 'zones', '2|'), null, 'the server has a newer one');
  assert.equal(await shelfRows(SERVER, 'nothing', '1|'), null);
  assert.deepEqual((await shelfWords(SERVER, 'ua')).ui, { Attack: 'Атака' });
  assert.equal(await shelfWords(SERVER, 'ru'), null);
  assert.equal(asked.filter((p) => p === '/shelf.json').length, 1, 'the index is asked for once');
});

test('v0.42.0: a dictionary lies there in pieces as well, and the pieces are the whole', async () => {
  const s = gameServer(world(), { ua: { rev: 5, published: true, texts: [text('ui', 'Play now', 'Грати'), text('ui', 'Attack', 'Атака'), text('ui', 'Old', 'Старе'), text('content', 'rat', 'Щур'), text('code', 'e_gold', 'Мало золота')] } });
  const pieceOf = (k: string) => ({ 'Play now': 'start', Old: 'books' })[k] ?? 'ui';
  const out = (await fillShelf({ db: s, server: SERVER, pieceOf }))!;
  const asked = website(out.files, out.index), shelf = await import('../../src/lib/shelf.ts?p' as string);
  const cut = await shelf.shelfPieces(SERVER, 'ua'), whole = await shelf.shelfWords(SERVER, 'ua');
  assert.deepEqual([cut.start, cut.bytes.length], [{ 'Play now': 'Грати' }, 3]);
  const seen: string[] = [], bytes = [0, 0, 0];
  assert.deepEqual(await allPieces(cut.start, (n) => cut.read(n, (b: number) => { bytes[n] += b; }), (p) => seen.push(p)), whole);
  assert.deepEqual([seen, bytes], [['start', 'ui', 'names', 'books'], cut.bytes], 'and each says how much of it has come');
  assert.deepEqual(await shelf.shelfPieces(SERVER, 'ru'), null);
  // the site of the last release had no pieces: its copy of the whole is still good
  website(out.files, { ...out.index, pieces: undefined });
  assert.equal((await fillShelf({ db: s, server: SERVER, from: 'https://game.example', pieceOf }))!.index.pieces!.ua.files.length, 3);
  assert.ok(asked.length);
});

test('what belongs to which piece: the start page, the interface, and the long texts behind a window of their own', () => {
  const root = new URL('../../', import.meta.url).pathname, of = pieceOf(root), files = uiFiles(root);
  assert.equal(of('Confirm your email'), 'start');
  assert.equal(of('a text of another version'), 'books');
  const only = (test: RegExp) => [...files].filter(([, at]) => [...at].every((f) => test.test(f))).map(([k]) => k);
  const guide = only(/\/Guide\.svelte$/), skills = only(/\/Skills\.svelte$/), server = serverCatalog(root).map((x: string[]) => x[0]).filter((k: string) => !files.has(k));
  assert.ok(guide.length > 100 && skills.length > 10 && server.length > 100, [guide.length, skills.length, server.length].join());
  assert.ok(skills.every((k) => of(k) === 'ui'));
  assert.ok(server.every((k: string) => of(k) === 'names'), 'sentences of the server');
  assert.ok(guide.filter((k) => of(k) === 'books').length > guide.length * 0.9);
  const start = [...files.keys()].filter((k) => of(k) === 'start').length;
  assert.ok(start > 40 && start < 120, `the start page has ${start} texts, and everybody loads them with the index of the shelf`);
});

test('a file that comes slowly is waited for; one that stops is not', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout'] });
  const settle = async () => { for (let i = 0; i < 20; i++) await new Promise((r) => setImmediate(r)); };
  const { readFile } = await import('../../src/lib/shelf.ts?s' as string);
  let on!: ReadableStreamDefaultController;
  globalThis.fetch = (async () => new Response(new ReadableStream({ start(c) { on = c; } }), { headers: { 'content-type': 'application/json' } })) as unknown as typeof fetch;
  const say = (x: string) => on.enqueue(new TextEncoder().encode(x));
  const slow = readFile('/shelf/a.json');
  for (const part of ['{"a"', ':', '1', '}']) { await settle(); t.mock.timers.tick(12_000); say(part); }
  await settle();
  on.close();
  assert.deepEqual(await slow, { a: 1 });
  const stops = readFile('/shelf/a.json');
  await settle();
  say('{');
  await settle();
  t.mock.timers.tick(15_000);
  assert.equal(await stops, null);
  // a request that is on its way already (index.html) is taken, and has to answer in time as well
  assert.deepEqual(await readFile('/shelf.json', undefined, undefined, Promise.resolve(new Response('{"b":2}', { headers: { 'content-type': 'application/json' } }))), { b: 2 });
  const never = readFile('/shelf.json', undefined, undefined, new Promise(() => {}));
  await settle();
  t.mock.timers.tick(15_000);
  assert.equal(await never, null);
});

test('a server before world_page() gives its tables, with the same rows', async () => {
  const s = gameServer({ ...world(), zones: Array.from({ length: 1001 }, (_, i) => ({ id: String(i).padStart(5, '0'), sort: 0 })), item_templates: [{ id: 'bow', slot: 'weapon', name: 'Bow' }, { id: 'bow~28', slot: 'weapon' }, { id: 'arrow', slot: 'arrows', min_level: 1 }] }, ua());
  const now = (await fillShelf({ db: s, server: SERVER }))!, asked = s.log;
  s.log = []; s.before = true;
  const then = (await fillShelf({ db: s, server: SERVER }))!;
  assert.deepEqual([then.index, then.files], [now.index, now.files]);
  assert.deepEqual(s.log, asked, 'page by page, both ways');
});

test('a server that asks for patience is asked again later', async () => {
  const s = gameServer(world(), ua()), said: string[] = [];
  s.patience = 4;
  const out = (await fillShelf({ db: s, server: SERVER, log: (x: string) => said.push(x), pause: 1 }))!;
  assert.deepEqual([Object.keys(out.index.words), said.length], [['ua'], 4]);
});

test('no shelf, a shelf of another server, a broken file: null, and the server is asked', async () => {
  const s = gameServer(world(), ua()), out = (await fillShelf({ db: s, server: SERVER }))!;
  website([], '');
  globalThis.fetch = (async () => new Response('<!doctype html>', { headers: { 'content-type': 'text/html' } })) as unknown as typeof fetch;
  assert.equal(await (await import('../../src/lib/shelf.ts?b' as string)).shelfRows(SERVER, 'zones', '1|'), null);
  website(out.files, out.index);
  const other = await import('../../src/lib/shelf.ts?c' as string);
  assert.equal(await other.shelfRows('https://test.example', 'zones', '1|'), null);
  website([], out.index);
  const gone = await import('../../src/lib/shelf.ts?d' as string);
  assert.deepEqual([await gone.shelfRows(SERVER, 'zones', '1|'), await gone.shelfWords(SERVER, 'ua')], [null, null]);
  globalThis.fetch = (async () => { throw new TypeError('no connection'); }) as unknown as typeof fetch;
  assert.equal(await (await import('../../src/lib/shelf.ts?e' as string)).shelfWords(SERVER, 'ua'), null);
});

test('the next build takes over from the site what the server has not changed', async () => {
  const s = gameServer(world(), ua()), first = (await fillShelf({ db: s, server: SERVER }))!;
  website(first.files, first.index);
  s.log = [];
  const same = (await fillShelf({ db: s, server: SERVER, from: 'https://game.example' }))!;
  assert.deepEqual([same.index, same.files, same.taken], [first.index, first.files, Object.keys(WORLD).length + 1]);
  assert.deepEqual(s.log, ['content_revs', 'content_revs', 'tr_languages', 'tr_news'], 'four small questions');
  // a table and a word changed
  s.tables.zones = [{ id: 'zones_1', sort: 1 }, { id: 'zones_2', sort: 2 }]; s.revs.zones = 2;
  s.words.ua.rev = 6; s.words.ua.texts.push(text('ui', 'Flee', 'Втеча', '2026-12-26T13:00:00Z'));
  s.log = [];
  const next = (await fillShelf({ db: s, server: SERVER, from: 'https://game.example' }))!;
  assert.deepEqual(s.log.filter((x) => x.includes(' ')), ['zones 0']);
  assert.equal(next.index.tables.zones[1], '2|');
  assert.deepEqual(JSON.parse(next.files.find((f) => f.fileName.includes('words-ua'))!.source).ui, { Attack: 'Атака', Flee: 'Втеча' });
  assert.deepEqual(next.files.map((f) => f.fileName).sort(), [...new Set(next.files.map((f) => f.fileName))].sort());
  // a dictionary is read anew after a week, and never taken from another server's site
  s.log = [];
  s.clock = new Date().toISOString();
  const later = (await fillShelf({ db: s, server: 'https://test.example', from: 'https://game.example' }))!;
  assert.deepEqual([later.taken, later.index.site], [0, 'test.example']);
});

test('what cannot be read, or changes while it is read, is left out; the build goes on', async () => {
  const s = gameServer(world(), ua()), said: string[] = [];
  delete s.tables.oaths;
  s.revs.hides = false as unknown as number;            // no count: no copy could be trusted
  const zones = s.from.bind(s);
  s.from = (t: string) => { if (t === 'dungeons') s.revs.dungeons = 2; return zones(t); };
  const out = (await fillShelf({ db: s, server: SERVER, log: (x: string) => said.push(x), pause: 1 }))!;
  for (const t of ['oaths', 'hides', 'dungeons']) assert.ok(!(t in out.index.tables), t);
  assert.ok(out.index.tables.zones && !out.files.some((f) => f.fileName.includes('dungeons')));
  assert.ok(said.includes('dungeons left out: it changed while it was read') && said.includes('hides left out'), said.join('; '));
  s.fail = () => true;
  assert.equal(await fillShelf({ db: s, server: SERVER, pause: 1 }), null);
  let n = 0;
  s.fail = (what) => what === 'content_revs' && ++n > 1;
  s.log = [];
  assert.equal(await fillShelf({ db: s, server: SERVER, pause: 1 }), null, 'it stopped answering in the middle');
  assert.deepEqual([s.log.filter((x) => x === 'content_revs').length, s.log.includes('zones 0'), s.log.includes('tr_languages')], [4, true, false]);
});
