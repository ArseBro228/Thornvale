// v0.43.0: the frame of the game: its messages, the words of its tables, the picture of it that is shown at the next start, a piece shown in the chat, the skill tree near the window.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { transformTs } from '../../scripts/i18n-preprocess.js';
import { moduleOf } from './module.ts';

test('every message goes by itself: 3.5 seconds, an error 6, whoever wrote it', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout'] });
  const m = await moduleOf(`
    import { flushSync } from 'svelte';
    export { door, toast, toastClock } from './login.svelte.ts';
    export { flushSync };
    import { toastClock } from './login.svelte.ts';
    export const start = () => $effect.root(() => { $effect(toastClock); });
  `, /\/login\.svelte\.ts$/, {}, 'client');
  m.start();
  const now = () => { m.flushSync(); return m.door.toast?.text ?? null; };
  m.toast('Saved.');
  assert.equal(now(), 'Saved.');
  t.mock.timers.tick(3400); assert.equal(now(), 'Saved.');
  t.mock.timers.tick(200); assert.equal(now(), null);
  m.door.toast = { text: 'By hand', kind: 'ok' };   // as twenty places do
  now(); t.mock.timers.tick(3600); assert.equal(now(), null);
  m.toast('No way', 'error');
  now(); t.mock.timers.tick(5900); assert.equal(now(), 'No way');
  t.mock.timers.tick(200); assert.equal(now(), null);
  // a new message has its whole time, and the clock of the one before does not take it away
  m.toast('One'); now(); t.mock.timers.tick(3000);
  m.toast('Two'); now(); t.mock.timers.tick(3000); assert.equal(now(), 'Two');
  t.mock.timers.tick(600); assert.equal(now(), null);
});

test('nobody else sets a clock for the messages', () => {
  const bad = ['src/lib', 'src/components'].flatMap((d) => readdirSync(d).filter((f) => /\.(ts|svelte)$/.test(f)).map((f) => `${d}/${f}`))
    .filter((f) => !/login\.svelte\.ts$/.test(f) && /setTimeout\([^)]*\btoast\s*=\s*null/.test(readFileSync(f, 'utf8')));
  assert.deepEqual(bad, []);
});

/** A module as the build makes it, with a dictionary that can change. */
async function live(src: string) {
  const { code } = transformTs(src, 'x.ts');
  const words: Record<string, string> = {};
  const m = await moduleOf(code.replace(/import \{ __t[^\n]*\n/, "import { __t } from './i18n.ts';\n"), /^$/, { __t: (s: string) => words[s] ?? s });
  return { m, words };
}
test('the labels of a table are read when they are shown: they follow words that come later, and a change of the language', async () => {
  const { m, words } = await live(`
    export const CATS: { id: string; name: string; n: number }[] = [{ id: 'medical', name: 'Medical supplies', n: 1 }, { id: 'potion', name: 'Healing potions', n: 2 }];
    export const DEEP = { a: { b: [{ title: 'Something to read', lines: ['One line of it', 'Another line of it'] }] }, 'two words': 'Two words here' } as const;
    export const BY_HAND = { say: __t('Said by hand') };
    export const ODD = [{ label: ('In brackets'), pick: (n: number) => (n ? 'Not this one' : 'But this one') }];
  `);
  const all = () => [m.CATS.map((c: any) => c.name), m.DEEP.a.b[0].title, m.DEEP.a.b[0].lines, m.DEEP['two words'], m.BY_HAND.say, m.ODD[0].label, m.ODD[0].pick(1)];
  const en = [['Medical supplies', 'Healing potions'], 'Something to read', ['One line of it', 'Another line of it'], 'Two words here', 'Said by hand', 'In brackets', 'Not this one'];
  assert.deepEqual(all(), en);
  for (const s of en.flat()) words[s] = s.toUpperCase();
  assert.deepEqual(all(), en.map((s) => (Array.isArray(s) ? s.map((x) => x.toUpperCase()) : s.toUpperCase())));
  assert.deepEqual([m.CATS[0].id, m.CATS[1].n, Object.keys(m.CATS[0])], ['medical', 2, ['id', 'name', 'n']], 'the rest is as it was');
  assert.deepEqual({ ...m.CATS[0] }, { id: 'medical', name: 'MEDICAL SUPPLIES', n: 1 });
});
test('the groups of the pouch are such a table', () => {
  const { code } = transformTs(readFileSync('src/lib/types.ts', 'utf8'), 'src/lib/types.ts');
  assert.match(code.slice(code.indexOf('CONSUMABLE_CATS')), /^[^\n]*\n\s*\{ id: 'medical', get name\(\)/);
});

test('a line of nothing but the piece shows no words beside it', async () => {
  const m = await moduleOf(`export { wordsOf } from './showpiece.svelte.ts';`, /showpiece\.svelte\.ts$/, {});
  const line = (body: string, shown: unknown = { n: 'Copper Sabre', r: 'rare' }) => m.wordsOf({ body, shown });
  assert.deepEqual([line('[Copper Sabre]'), line('[Copper Sabre] for sale'), line('look'), line('[Copper Sabre]', null)], ['', '[Copper Sabre] for sale', 'look', '[Copper Sabre]']);
});
test('what goes to the server names a piece only when there is one, so words alone stay the call they were', () => {
  for (const [f, fn] of [['game', 'send_chat'], ['guild', 'guild_say']]) assert.match(readFileSync(`src/lib/${f}.svelte.ts`, 'utf8'), new RegExp(`rpc\\('${fn}', \\{ p_body: body, \\.\\.\\.\\(item \\? \\{ p_item: item \\} : \\{\\}\\) \\}\\)`), fn);
});

test('the kept frame is shown to a login only, in the same release, language and kind of screen, and goes when the game stands', () => {
  const page = readFileSync('index.html', 'utf8'), script = page.slice(page.indexOf("localStorage.getItem('tv-frame')") - 200);
  assert.match(page, /window\.tvKnown = known;/);
  assert.match(script, /if \(!window\.tvKnown\) return localStorage\.removeItem\('tv-frame'\)/);
  for (const same of ['f.css !== css.join()', "f.lang !== (localStorage.getItem('tv-lang') || 'en')", "f.phone !== matchMedia('(max-width: 860px)').matches"]) assert.ok(script.includes(same), same);
  assert.match(script, /hull\.inert = true/);
  const app = readFileSync('src/App.svelte', 'utf8');
  assert.match(app, /if \(!configured \|\| game\.ready\) dropHull\(\)/);
  assert.match(app, /matchMedia\('\(max-width: 860px\)'\)/, 'the same line between phone and PC as in index.html');
});

test('materials are sold only after a question', () => {
  const bag = readFileSync('src/components/ResourceBag.svelte', 'utf8');
  assert.equal(bag.match(/sellResource\(/g)?.length, 1, 'one place sells');
  assert.match(bag, /if \(await confirm\([^\n]*\{ yes: 'Sell' \}\)\) void sellResource\(r\.id, n\);/);
});
