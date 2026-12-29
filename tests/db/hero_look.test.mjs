// v0.39.0: looking at another hero (hero_look), and a drawing for every item there is (gearlook.ts, dollart.ts).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { fileURLToPath } from 'node:url';
import { build } from 'esbuild';
import { Player, sql, useDb } from './helpers.mjs';

useDb();

const give = async (p, item, slot = null, more = '') => (await sql(`insert into public.inventory (character_id, item_id, equipped, equip_slot) values ($1, $2, $3, $4) returning id::int`, [p.heroId, item, !!slot, slot]))[0].id;
const item = async (where) => (await sql(`select id from public.item_templates where ${where} and base_id is null order by min_level, id limit 1`))[0].id;

test('anybody sees who a hero is and what they wear, and nothing else', async () => {
  const a = await Player.create('Gazer');
  const b = await Player.create('Dressed');
  const sword = await item(`slot = 'weapon' and wtype = 'slash1'`), helm = await item(`slot = 'head'`), tool = await item(`slot = 'tool' and tool_kind = 'pick'`);
  await sql('delete from public.inventory where character_id = $1', [b.heroId]);
  const worn = await give(b, sword, 'hand1');
  await sql(`update public.inventory set temper = null, heart = null where id = $1`, [worn]);
  await give(b, helm);                      // stays in the bag
  await give(b, tool, 'tool_pick');      // a tool is their own business
  const h = await a.call('hero_look', { p_name: '  dRESSED ' });
  assert.equal(h.name, 'Dressed');
  assert.deepEqual(Object.keys(h).sort(), ['class', 'gear', 'guild', 'id', 'level', 'name', 'portrait', 'race', 'side', 'subclass', 'title', 'title_step']);   // v0342: the title they wear
  assert.deepEqual(h.gear.map((e) => [e.id, e.equip_slot, e.item.id]), [[worn, 'hand1', sword]]);
  assert.equal(h.gear[0].locked, false, 'a lock is not told');
  assert.equal(h.guild, null);
  const self = await b.call('hero_look', { p_name: 'Dressed' });
  assert.equal(self.gear.length, 1);
});

test('a hero without gear, a wrong name, no hero of your own', async () => {
  const a = await Player.create('Looker');
  await sql('delete from public.inventory where character_id = $1', [a.heroId]);
  assert.deepEqual((await a.call('hero_look', { p_name: 'Looker' })).gear, []);
  await assert.rejects(a.call('hero_look', { p_name: 'Nobody of that name' }), /No such hero/);
  await assert.rejects(a.call('hero_look', { p_name: null }), /No such hero/);
  const [{ anon }] = await sql(`select has_function_privilege('anon', 'public.hero_look(text)', 'execute') anon`);
  assert.equal(anon, false);
});

/** The client's own answer for how a piece looks, bundled for Node. */
async function looks() {
  const root = fileURLToPath(new URL('../../', import.meta.url));
  const words = 'export const __t = (s) => s, trData = (s) => s, trObj = (s) => s, trList = (s) => s, plural = (n, a) => a, fmtDur = (s) => String(s);';
  const r = await build({
    banner: { js: 'const $state = { raw: (x) => x };' },   // the drawings wait in a file of their own (gearart.svelte.ts)
    stdin: { contents: `export * from './src/lib/gearlook.ts'; export * from './src/lib/dollart.ts'; export { drawing, loadArt } from './src/lib/gearart.svelte.ts';`, resolveDir: root, loader: 'ts' }, bundle: true, format: 'esm', write: false, logLevel: 'error', define: { 'import.meta.env': '{}' },
    plugins: [{ name: 'no-i18n', setup(b) { b.onResolve({ filter: /i18n\/index\.svelte$/ }, () => ({ path: 'i18n', namespace: 'plain' })); b.onLoad({ filter: /.*/, namespace: 'plain' }, () => ({ contents: words })); } }],
  });
  const L = await import('data:text/javascript;base64,' + Buffer.from(r.outputFiles[0].text).toString('base64'));
  await L.loadArt();
  return L;
}
const PLACE = { ring: 'ring1', weapon: 'hand1', shield: 'hand2' };

test('every item of the game has a drawing, and the hero can wear every piece', async () => {
  const L = await looks();
  const rows = await sql(`select * from public.item_templates`);
  const seen = new Set();
  for (const t of rows) {
    if (!L.isDrawn(t)) { assert.ok(['mount', 'tome'].includes(t.slot), t.id); continue; }
    const d = L.dressed({ item: t, rarity: t.rarity, heart: null, temper: null });
    assert.ok(L.drawing(d.key)?.shapes.length > 0, `${t.id}: ${d.key}`);
    for (const c of [d.ink.b, d.ink.t, d.ink.w]) assert.match(c, /^#[0-9a-f]{6}$/i, `${t.id}: ${JSON.stringify(d.ink)}`);
    if (seen.has(d.key)) continue;
    seen.add(d.key);
    assert.match(L.gearUrl(d), /^data:image\/svg\+xml,/);
    if (['tool', 'camp', 'arrows', 'holder'].includes(t.slot)) continue;   // a quiver stands in the ammunition slot, not on the figure
    const place = PLACE[t.slot] ?? t.slot, bare = L.figureArt({ race: 'human', look: 'f' }, {}, 'x'), worn = L.figureArt({ race: 'human', look: 'f' }, { [place]: d }, 'x');
    assert.ok(worn.includes(`data-slot="${place}"`) && worn.length > bare.length, `${t.id} is not on the figure`);
    assert.ok(!/NaN|undefined/.test(worn), `${t.id}: ${d.key}`);
  }
  assert.ok(seen.size > 250, `${seen.size} different drawings`);
});

test('a piece looks the same in every language, and its shape decides its form', async () => {
  const L = await looks();
  const rows = await sql(`select * from public.item_templates where base_id is null and slot in ('weapon', 'head', 'chest') and id not like 'craft%' limit 400`);
  for (const t of rows) assert.equal(L.lookKey({ ...t, name: 'Щось інше', name_en: t.name }), L.lookKey(t), t.id);
  assert.equal(L.lookKey({ id: 'craft_sword_5~sabre', slot: 'weapon', wtype: 'slash1', name: 'Starsilver Sabre' }), 'sabre');
});
