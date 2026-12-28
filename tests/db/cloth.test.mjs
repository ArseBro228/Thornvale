// v0.37.4: what a monster leaves depends on what it is (kin_spoils), and rags are woven into cloth: robes, paper hats, tents and packs are made of it.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { db, useDb, Player, GameError, sql } from './helpers.mjs';

useDb();

const one = async (q, v = []) => Object.values((await sql(q, v))[0] ?? { x: null })[0];
const bag = async (p) => Object.fromEntries((await sql(`select resource_id id, qty from public.character_resources where character_id = $1 and qty > 0`, [p.heroId])).map((r) => [r.id, Number(r.qty)]));
const empty = (p) => sql(`delete from public.character_resources where character_id = $1`, [p.heroId]);
const stock = (p, res, n) => sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, $2, $3) on conflict (character_id, resource_id) do update set qty = excluded.qty`, [p.heroId, res, n]);
const prof = (p, id, lvl) => sql(`insert into public.character_proficiencies (character_id, prof_id, xp) values ($1, $2, public.prof_xp_for($3)) on conflict (character_id, prof_id) do update set xp = excluded.xp`, [p.heroId, id, lvl]);
const xp = async (p, id) => Number((await one(`select xp from public.character_proficiencies where character_id = $1 and prof_id = $2`, [p.heroId, id])) ?? 0);
const kinds = (b) => [...new Set(Object.keys(b).map((x) => x.replace(/_\d+$/, '')))].sort();
/** A monster of this kind around level 32 (tier 7). */
const pick = (kin, kind = 'normal', dmg = null) => one(`select id from public.monsters where kin = $1 and kind = $2 and level between 30 and 34 and case when $3::text is null then coalesce(dmg_type, 'physical') in ('physical', 'poison', 'holy') else dmg_type = $3 end order by level, id limit 1`, [kin, kind, dmg]);
/** Wins n fights against it, one after another. */
async function win(p, mid, n = 40) {
  for (let i = 0; i < n; i++) {
    const id = await one(`select (public.battle_new($1, $2, 'manual', now(), true)).id`, [p.heroId, mid]);
    await sql(`update public.battles set status = 'won' where id = $1`, [id]);
  }
  return bag(p);
}
/** A hero at a bench of Hearthmoor, skilled in every trade. */
async function weaver(name, station = 'arcane', skill = 100) {
  const p = await Player.create(name);
  const spot = await one(`select id from public.city_spots where station = $1 and city = 'hearthmoor' limit 1`, [station]);
  await sql(`update public.characters set level = 60, gold = 1000000, city_spot = $2 where id = $1`, [p.heroId, spot]);
  await sql(`insert into public.character_proficiencies (character_id, prof_id, xp) select $1, id, public.prof_xp_for($2) from public.proficiencies on conflict (character_id, prof_id) do update set xp = excluded.xp`, [p.heroId, skill]);
  return p;
}
const finish = async (p) => {
  await sql(`update public.characters set action_started_at = now() - interval '2 days', action_ends_at = now() - interval '1 second' where id = $1`, [p.heroId]);
  await sql(`select public.craft_finish($1)`, [p.heroId]);
  return p.hero();
};

test('every kind of monster leaves its own things, and nothing else', async () => {
  const want = { beast: ['hide'], folk: ['gem', 'rag'], undead: ['essence', 'rag'], spirit: ['essence'], horror: ['essence', 'gem'], stone: ['gem', 'ore'], plant: ['herb', 'wood'] };
  for (const [kin, res] of Object.entries(want)) {
    const p = await Player.create(`Hunter_${kin}`);
    const got = await win(p, await pick(kin), 60);
    const own = Object.keys(got).filter((k) => /^(hide|rag|gem|essence|ore|herb|wood|cloth|leather)_/.test(k));
    assert.deepEqual([...new Set(own.map((x) => x.replace(/_\d+$/, '')))].sort(), res, `${kin}: ${JSON.stringify(got)}`);
    assert.ok(own.every((x) => x.endsWith('_7')), `${kin}: of its own tier ${own}`);
  }
});

test('a beast or a plant that strikes with an element leaves essence too, now and then', async () => {
  for (const [kin, dmg] of [['beast', 'fire'], ['stone', 'frost']]) {
    const mid = await one(`select id from public.monsters where kin = $1 and dmg_type = $2 and kind = 'normal' order by level, id limit 1`, [kin, dmg]);
    const p = await Player.create(`Element_${kin}`);
    const got = await win(p, mid, 60), k = kinds(got);
    assert.ok(k.includes('essence'), `${mid}: ${JSON.stringify(got)}`);
    const n = Object.entries(got).filter(([x]) => x.startsWith('essence')).reduce((a, [, q]) => a + q, 0), lv = Number(await one(`select public.level_tier(level) from public.monsters where id = $1`, [mid]));
    assert.ok(n >= 4 * (lv >= 6 ? 2 : 1) && n <= 28 * (lv >= 6 ? 2 : 1), `${n} essence of 60`);
  }
  // Undead leave theirs always, so an element adds nothing.
  const p = await Player.create('Gravedigger');
  await sql(`select public.spoils_take($1, $2, 'shadow', 3, 'normal', 50)`, [p.heroId, await pick('undead')]);
  assert.equal((await bag(p)).essence_3, 50);
});

test('the skill and the tool of the trade make it leave something more often; the needle serves for rags', async () => {
  const p = await Player.create('Picker');
  const chance = (base, pr) => one(`select public.spoil_chance($1, $2, $3)::float`, [p.heroId, base, pr]);
  assert.equal(await chance(0.35, 'tailoring'), 0.35);
  await prof(p, 'tailoring', 50);
  assert.ok(Math.abs((await chance(0.35, 'tailoring')) - 0.5) < 1e-9);
  assert.equal(await chance(0.35, 'skinning'), 0.35, 'a tailor is no better at skinning');
  assert.equal(await chance(0.08, null), 0.08, 'nothing helps with gems');
  const needle = await one(`select id from public.item_templates where slot = 'tool' and tool_kind = 'needle' and tool_tier = 5 order by id limit 1`);
  await sql(`insert into public.inventory (character_id, item_id, rarity, quality_mult, equip_slot, equipped, durability, max_durability) values ($1, $2, 'common', 1, 'tool_needle', true, 60, 60)`, [p.heroId, needle]);
  assert.ok(Math.abs((await chance(0.35, 'tailoring')) - 0.6) < 1e-9);
  const sheet = await p.call('profession_sheet');
  assert.deepEqual(Object.keys(sheet.spoils).sort(), ['herbalism', 'mining', 'skinning', 'tailoring']);
  assert.ok(Math.abs(Number(sheet.spoils.tailoring) - 0.6) < 1e-9 && Number(sheet.spoils.skinning) === 0.35);
});

test('what it leaves teaches the trade: rags tailoring, essence enchanting, hides skinning', async () => {
  const p = await Player.create('Learner');
  await win(p, await pick('folk'), 30);
  assert.ok((await xp(p, 'tailoring')) > 0); assert.equal(await xp(p, 'skinning'), 0);
  const e = await xp(p, 'enchanting');
  await win(p, await pick('spirit'), 5);
  assert.equal((await xp(p, 'enchanting')) - e, 5 * Number(await one(`select public.tier_xp(7)`)));
  await sql(`select public.spoils_take($1, $2, 'physical', 7, 'normal', 1000)`, [p.heroId, await pick('beast')]);
  assert.ok((await xp(p, 'skinning')) > 200 * Number(await one(`select public.tier_xp(7)`)));
});

test('fights won while the hero is away leave the same, on average', async () => {
  const p = await Player.create('Sleeper');
  await sql(`update public.characters set level = 40, str = 5000 where id = $1`, [p.heroId]);
  const mid = await pick('folk'), lv = Number(await one(`select level from public.monsters where id = $1`, [mid]));
  let rags = 0, gems = 0; const each = Number(await one(`select public.spoil_amount('rag', 7, 'normal')`));
  for (let i = 0; i < 10; i++) {
    await empty(p); await sql(`delete from public.character_proficiencies where character_id = $1 and prof_id = 'tailoring'`, [p.heroId]);
    await sql(`select public.auto_ff_wins($1, 1::bigint, $2, 40, 1.0)`, [p.heroId, mid]);
    const b = await bag(p); rags += b.rag_7 ?? 0; gems += b.gem_7 ?? 0;
    assert.equal(b.hide_7, undefined);
  }
  assert.ok(Math.abs(rags / 400 / each - 0.36) < 0.09, `${rags} rags of 400 fights at level ${lv}, ${each} each`);
  assert.ok(gems >= 15 && gems <= 52, `${gems} gems of 400 fights`);
});

test('a full Resource Bag takes nothing and teaches nothing', async () => {
  const p = await Player.create('Packed');
  await stock(p, 'ore_1', 100000);
  const b = await win(p, await pick('folk'), 10);
  assert.equal(b.rag_7, undefined);
  assert.equal(await xp(p, 'tailoring'), 0, 'nothing taken, nothing learned');
});

test('three rags make a cloth at the Arcane Workshop, and a needle saves some of them', async () => {
  const p = await weaver('Weaver');
  await stock(p, 'rag_5', 60);
  await p.call('craft_start', { p_recipe: 'r_cloth_5', p_times: 10, p_aim: null });
  const h = await finish(p), b = await bag(p);
  assert.equal(h.craft_last.n, 10);
  assert.ok(b.cloth_5 >= 8, JSON.stringify(b));
  const q = await weaver('WrongBench', 'melee');
  await stock(q, 'rag_5', 60);
  await assert.rejects(q.call('craft_start', { p_recipe: 'r_cloth_5', p_times: 1, p_aim: null }), GameError);
});

test('robes are made of cloth, paper hats of rags; a tent and a pack take some; no leather is left in a robe', async () => {
  const mats = async (like) => (await sql(`select id, inputs from public.recipes where id like $1`, [like])).map((r) => [r.id, [...new Set(Object.keys(r.inputs).map((x) => x.replace(/_\d+$/, '')))].sort()]);
  const all = async (like, want, n) => { const m = await mats(like); assert.equal(m.length, n, like); for (const [id, x] of m) for (const k of want.split(',')) assert.ok(x.includes(k), `${id}: ${x}`); };
  await all('r\\_shop\\_robe\\_chest\\_%', 'cloth,herb', 18);
  await all('r\\_shop\\_paperhat\\_%', 'herb,rag', 18);
  await all('r\\_camp\\_tent\\_%', 'cloth,leather,plank', 18);
  await all('r\\_camp\\_bedroll\\_%', 'leather,rag', 18);
  await all('r\\_craft\\_pack\\_%', 'cloth,leather,plank', 18);
  const odd = await sql(`select r.id from public.recipes r join public.item_templates t on t.id = r.out_id where r.out_kind = 'item' and t.armor_type = 'robe' and r.id not like '%bonecirclet%' and r.inputs::text ~ 'leather|hide|essence'`);
  assert.deepEqual(odd, []);
  // Materials of the tier of the piece, whatever its number.
  const far = await sql(`select r.id, q.key from public.recipes r cross join lateral jsonb_object_keys(r.inputs) q(key) join public.resources x on x.id = q.key where x.kind in ('rag', 'cloth') and x.tier <> r.tier`);
  assert.deepEqual(far, []);
});

test('a robe takes a temper of cloth, and only that', async () => {
  const p = await weaver('Robemaker');
  await stock(p, 'cloth_6', 60); await stock(p, 'cloth_3', 60); await stock(p, 'herb_6', 60); await stock(p, 'leather_3', 60);
  await assert.rejects(p.call('craft_start', { p_recipe: 'r_shop_robe_chest_6', p_times: 1, p_aim: null, p_temper: 'leather_3' }), (e) => /e_temper_other/.test(e.details));
  await p.call('craft_start', { p_recipe: 'r_shop_robe_chest_6', p_times: 1, p_aim: null, p_temper: 'cloth_3' });
  const h = await finish(p);
  assert.equal(h.craft_last.temper, 'cloth_3');
  const made = await sql(`select temper, temper_bonus, public.inv_name(i, t) n from public.inventory i join public.item_templates t on t.id = i.item_id where i.character_id = $1 and i.item_id = 'shop_robe_chest_6' and temper is not null`, [p.heroId]);
  if (h.craft_last.ok) {
    assert.equal(made.length, h.craft_last.ok);
    assert.deepEqual(Object.keys(made[0].temper_bonus), ['hp_pct']); assert.ok(made[0].temper_bonus.hp_pct > 0.02); assert.match(made[0].n, /Snug /);
  }
  // The bench: the cloth of the Arcane Workshop, the skill of the tailor.
  const id = await one(`insert into public.inventory (character_id, item_id, rarity, quality_mult, durability, max_durability) values ($1, 'shop_robe_legs_2', 'common', 1, 60, 60) returning id`, [p.heroId]);
  await prof(p, 'tailoring', 9);
  await assert.rejects(p.call('temper_item', { p_inv: id, p_temper: 'cloth_3', p_station: 'arcane' }), /Tailoring 10/);
  await prof(p, 'tailoring', 10);
  await p.call('temper_item', { p_inv: id, p_temper: 'cloth_3', p_station: 'arcane' });
  assert.equal(await one(`select temper from public.inventory where id = $1`, [id]), 'cloth_3');
});

test('all eighteen cloths have a nature of their own', async () => {
  const rows = await sql(`select t.id, t.tier, t.a_key, public.temper_line(t.id, i) line from public.tempers t cross join public.item_templates i where t.family = 'cloth' and i.id = 'shop_robe_chest_18' order by t.tier`);
  assert.equal(rows.length, 18);
  assert.equal(new Set(rows.map((r) => r.a_key)).size, 18);
  for (const r of rows) {
    const [k, v] = Object.entries(r.line)[0];
    assert.ok(k === r.a_key && (k.endsWith(':taken') ? v < 0 : v > 0), r.id);
  }
});

test('a robe taken apart gives cloth, a pack cloth and leather', async () => {
  const p = await weaver('Undoer');
  for (const [item, want, rarity] of [['shop_robe_chest_7', ['cloth'], 'rare'], ['craft_pack_7', ['cloth', 'leather'], 'rare'], ['shop_robe_hands_2', ['rag'], 'common']]) {
    await empty(p);
    const id = await one(`insert into public.inventory (character_id, item_id, rarity, quality_mult, durability, max_durability) values ($1, $2, $3, 1, 60, 60) returning id`, [p.heroId, item, rarity]);
    await p.call('dismantle_items', { p_ids: [id] });
    const b = await bag(p);
    for (const k of want) assert.ok(Object.keys(b).some((x) => x.startsWith(k)), `${item}: ${JSON.stringify(b)}`);
    if (item.includes('robe')) assert.ok(!Object.keys(b).some((x) => x.startsWith('leather') || x.startsWith('hide')), JSON.stringify(b));
  }
});

test('orders of a town may ask for cloth', async () => {
  const src = await one(`select string_agg(prosrc, ' ') from pg_proc where proname = 'town_order_goods'`);
  assert.match(src, /'cloth'/);
});

test('the client counts with the same table, amounts and names', async () => {
  const src = readFileSync(new URL('../../src/lib/spoils.ts', import.meta.url), 'utf8');
  await Player.create('Reader');
  await db.query('set local role authenticated');
  const rows = (await db.query('select kin, res_kind, base::float, prof, mult::float from public.kin_spoils order by kin, ord')).rows;
  await db.query('savepoint w');
  await assert.rejects(db.query(`delete from public.kin_spoils where kin = 'folk'`).then((r) => { if (!r.rowCount) throw new Error('nothing changed'); }));
  await db.query('rollback to savepoint w');
  await db.query('set local role postgres');
  assert.equal(rows.length, 13);
  const names = Object.keys(Function(`return ${/KIN_NAME[^=]*= trObj\((\{[\s\S]*?\})\)/.exec(src)[1]}`)()).sort();
  assert.deepEqual(names, (await sql(`select distinct kin from public.monsters order by 1`)).map((r) => r.kin).sort());
  const amount = Function('kind', 'tier', 'monster', 'spoilUnits', /spoilAmount\([^)]*\): number \{([\s\S]*?)\n\}/.exec(src)[1]);
  for (const kind of ['rag', 'essence', 'gem']) for (const t of [1, 5, 6, 12]) for (const k of ['normal', 'aggressive', 'boss']) {
    const units = Number(await one(`select public.spoil_units($1, $2)`, [t, k]));
    assert.equal(amount(kind, t, k, () => units), Number(await one(`select public.spoil_amount($1, $2, $3)`, [kind, t, k])), `${kind} ${t} ${k}`);
  }
});
