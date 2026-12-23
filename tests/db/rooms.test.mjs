// v0.37.0 "Room by Room": the rooms of a house (Cellar, Kitchen, Garden, Study, Trophy hall), three levels each.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, GameError, sql } from './helpers.mjs';

useDb();

const CITY = 'rimeholt';
const code = (e) => { assert.ok(e instanceof GameError, String(e)); return JSON.parse(e.details ?? '{}').k; };
const fails = (promise, k) => assert.rejects(promise, (e) => { assert.equal(code(e), k, e.message); return true; });

/** A hero at home: a house of this size in the city, and gold. */
async function owner(name, size = 1, gold = 1000000) {
  const p = await Player.create(name);
  await p.moveTo(CITY);
  await sql(`update public.characters set gold = $2, city_spot = $3 where id = $1`, [p.heroId, gold, `${CITY}_homes`]);
  p.home = Number((await sql(`insert into public.homes (owner_id, city, size, paid) values ($1, $2, $3, 3000) returning id`, [p.heroId, CITY, size]))[0].id);
  return p;
}
const room = (p, kind, level = 1) => sql(`insert into public.home_rooms (home_id, kind, level) values ($1, $2, $3) on conflict (home_id, kind) do update set level = excluded.level, ready_at = null`, [p.home, kind, level]);
async function give(p, mats) {
  for (const [k, v] of Object.entries(mats)) {
    await sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, $2, $3)
               on conflict (character_id, resource_id) do update set qty = excluded.qty`, [p.heroId, k, v]);
  }
}
const bag = async (p) => Object.fromEntries((await sql(`select resource_id k, qty v from public.character_resources where character_id = $1`, [p.heroId])).map((r) => [r.k, r.v]));
const gold = async (p) => Number((await p.hero()).gold);
const state = (p) => p.call('homes_state');
const more = async (p) => (await state(p)).home.more;
const skill = (p, prof, lvl) => sql(`insert into public.character_proficiencies (character_id, prof_id, xp) values ($1, $2, public.prof_xp_for($3)) on conflict (character_id, prof_id) do update set xp = excluded.xp`, [p.heroId, prof, lvl]);
const xpOf = async (p, prof) => Number((await sql(`select coalesce(max(xp), 0) xp from public.character_proficiencies where character_id = $1 and prof_id = $2`, [p.heroId, prof]))[0].xp);
const ripen = (p) => sql(`update public.home_beds set ready_at = now() - interval '1 second' where home_id = $1`, [p.home]);
const levels = async (p) => (await state(p)).rooms;

test('every room has three levels that cost more each time, fit a house and use materials that exist', async () => {
  const p = await owner('Reader');
  const s = await state(p);
  assert.deepEqual(s.rooms.map((r) => r.kind), ['cellar', 'kitchen', 'garden', 'study', 'trophies', 'guests']);
  assert.deepEqual(s.sizes.map((z) => z.rooms), [1, 2, 3, 5, 6]);
  for (const r of s.rooms) {
    assert.equal(r.levels.length, 3);
    assert.ok(r.levels.every((l, i) => i === 0 || (l.gold > r.levels[i - 1].gold && l.secs > r.levels[i - 1].secs && l.size > r.levels[i - 1].size)), r.kind);
    for (const l of r.levels) assert.equal((await sql(`select count(*)::int n from public.resources where id = any($1)`, [Object.keys(l.mats)]))[0].n, Object.keys(l.mats).length);
  }
  assert.deepEqual(s.home.more.rooms, []);
  assert.equal(s.home.more.plants, null);
});

test('a room costs gold, materials and time, one at a time, and only as many as the house has space for', async () => {
  const p = await owner('Mason');
  const [cellar] = await levels(p);
  await fails(p.call('home_room_build', { p_kind: 'ballroom' }), 'e_room_unknown');
  await fails(p.call('home_room_build', { p_kind: 'cellar' }), 'e_need_have');
  await give(p, { ...cellar.levels[0].mats, plank_4: 200, ingot_4: 200, ingot_2: 99, plank_2: 99 });
  const g0 = await gold(p);
  assert.equal(await p.call('home_room_build', { p_kind: 'cellar' }), 1);
  assert.equal(await gold(p), g0 - cellar.levels[0].gold);
  let m = await more(p);
  assert.equal(m.rooms[0].level, 0); assert.ok(m.rooms[0].ready_at);
  assert.deepEqual(m.space, { items: 30, goods: 3000 }, 'nothing yet while the builders are at work');
  await fails(p.call('home_room_build', { p_kind: 'cellar' }), 'e_home_building');
  await fails(p.call('home_upgrade'), 'e_home_building');
  await fails(p.call('home_sell'), 'e_home_building');
  await sql(`update public.home_rooms set ready_at = now() - interval '1 second' where home_id = $1`, [p.home]);
  m = await more(p);
  assert.equal(m.rooms[0].level, 1); assert.equal(m.rooms[0].ready_at, null);
  assert.deepEqual(m.space, { items: 50, goods: 8000 });
  await fails(p.call('home_room_build', { p_kind: 'kitchen' }), 'e_room_full');
  await fails(p.call('home_room_build', { p_kind: 'cellar' }), 'e_room_house');
  await sql(`update public.homes set size = 2 where id = $1`, [p.home]);
  assert.equal(await p.call('home_room_build', { p_kind: 'cellar' }), 2);
  assert.equal((await more(p)).rooms[0].level, 1, 'the old level works on');
  await room(p, 'cellar', 3);
  await fails(p.call('home_room_build', { p_kind: 'cellar' }), 'e_room_best');
  const [h] = await sql(`select paid from public.homes where id = $1`, [p.home]);
  assert.equal(Number(h.paid), 3000 + cellar.levels[0].gold + cellar.levels[1].gold);
});

test('the cellar makes the chest bigger, and stays while the chest needs it', async () => {
  const p = await owner('Digger');
  await give(p, { wood_1: 3500 });
  assert.equal((await p.call('home_store', { p_items: [], p_goods: { wood_1: 3500 } })).goods, 3000);
  await room(p, 'cellar', 1);
  await sql(`update public.home_rooms set paid = 2000 where home_id = $1`, [p.home]);
  await sql(`update public.homes set paid = 5000 where id = $1`, [p.home]);
  assert.equal((await p.call('home_store', { p_items: [], p_goods: { wood_1: 500 } })).goods, 500);
  await fails(p.call('home_room_remove', { p_kind: 'cellar' }), 'e_room_cellar_full');
  await fails(p.call('home_room_remove', { p_kind: 'study' }), 'e_room_none');
  await sql(`delete from public.home_goods where home_id = $1`, [p.home]);
  const g0 = await gold(p);
  assert.equal(Number(await p.call('home_room_remove', { p_kind: 'cellar' })), 1000);
  assert.equal(await gold(p), g0 + 1000);
  assert.deepEqual((await more(p)).rooms, []);
  assert.equal(Number(await p.call('home_sell')), 1500, 'the room is paid back once, not twice');
});

test('at home the own kitchen cooks better, faster and burns less; elsewhere in the city it does nothing', async () => {
  const p = await owner('Cook');
  const at = async () => (await sql(`select public.cook_q_base($1, 1, true)::float q, public.cook_burn_at($1, 6, true)::float b, public.cook_secs($1, 1)::float s`, [p.heroId]))[0];
  const a = await at();
  await room(p, 'kitchen', 2);
  const b = await at();
  assert.ok(Math.abs(b.q - a.q - 0.15) < 1e-9);
  assert.ok(Math.abs(b.b - a.b * 0.45) < 1e-9);
  assert.equal(b.s, Math.round(a.s / 1.3 * 10) / 10);
  await give(p, { ing_barley: 10, ing_well_water: 10 });
  const pot = { p_items: { ing_barley: 2, ing_well_water: 1 }, p_method: 'boil' };
  assert.equal((await p.call('cook_preview', pot)).home, true);
  assert.equal((await p.call('cook', pot)).secs, b.s);
  await sql(`update public.characters set action = null, city_spot = $2 where id = $1`, [p.heroId, `${CITY}_gate`]);
  assert.deepEqual(await at(), a);
  assert.equal((await p.call('cook_preview', pot)).home, false);
});

test('the study: work teaches more after a sleep at home, fights do not', async () => {
  const p = await owner('Scholar');
  await room(p, 'study', 2);
  await p.call('home_sleep');
  const x = async (f) => Number((await sql(`select public.${f}($1, now() + interval '1 minute')::float x`, [p.heroId]))[0].x);
  assert.equal(await x('rested_work_x'), 1.3);
  assert.equal(await x('rested_fight_x'), 1.1);
  const a = await xpOf(p, 'mining');
  await sql(`select public.prof_gain($1, 'mining', 1000)`, [p.heroId]);
  const got = await xpOf(p, 'mining') - a;
  assert.ok(got === 1300 || got === 1301, String(got));
  // a sleep in a house without a study: only the bed
  await sql(`delete from public.home_rooms where home_id = $1`, [p.home]);
  await p.call('home_sleep');
  assert.equal(await x('rested_work_x'), 1.1);
});

test('trophies: only bosses this hero has beaten, a hundredth more XP from fights for each', async () => {
  const p = await owner('Hunter');
  const bosses = await sql(`select id, level from public.monsters where kind = 'boss' order by level desc, name limit 5`);
  const [{ id: rat }] = await sql(`select id from public.monsters where kind = 'normal' limit 1`);
  await fails(p.call('home_hang'), 'e_room_none');
  await room(p, 'trophies', 1);
  await fails(p.call('home_hang'), 'e_trophy_none');
  for (const id of [...bosses.map((b) => b.id), rat]) await sql(`insert into public.monster_records (character_id, monster_id, fights, kills) values ($1, $2, 3, 2)`, [p.heroId, id]);
  assert.deepEqual((await p.call('home_bosses')).map((b) => b.id), bosses.map((b) => b.id));
  await fails(p.call('home_hang', { p_monsters: [rat] }), 'e_trophy_none');
  assert.equal(await p.call('home_hang', { p_monsters: [bosses[4].id] }), 1);
  assert.equal(await p.call('home_hang'), 2, 'the strongest ones on the free hooks');
  assert.deepEqual((await more(p)).trophies.map((t) => [t.id, t.kills]), [bosses[0], bosses[1], bosses[4]].map((b) => [b.id, 2]));
  await fails(p.call('home_hang'), 'e_trophy_full');
  await p.call('home_sleep');
  const h = await p.hero();
  assert.equal(Number(h.rested_fight), 0.03);
  assert.equal(Number((await sql(`select public.rested_fight_x($1, now() + interval '1 minute') x`, [p.heroId]))[0].x), 1.13);
  assert.equal(Number((await sql(`select public.rested_work_x($1, now() + interval '1 minute') x`, [p.heroId]))[0].x), 1.1);
  await p.call('home_unhang', { p_monster: bosses[4].id });
  assert.equal((await more(p)).trophies.length, 2);
});

test('the garden: one in, a basketful out hours later, by Herbalism and by the garden\'s level', async () => {
  const p = await owner('Gardener');
  await fails(p.call('home_plant', { p_plant: 'herb_1', p_beds: 1 }), 'e_room_none');
  await room(p, 'garden', 1);
  const m = await more(p);
  assert.ok(m.plants.length > 30);
  assert.deepEqual(m.plants.find((x) => x.id === 'herb_1'), { id: 'herb_1', secs: 5 * 3600, need: 0 });
  assert.ok(!m.plants.some((x) => ['ing_hen_eggs', 'ing_butter', 'ing_well_water', 'ing_fresh_milk'].includes(x.id)));
  await fails(p.call('home_plant', { p_plant: 'ing_hen_eggs', p_beds: 1 }), 'e_garden_plant');
  await fails(p.call('home_plant', { p_plant: 'herb_4', p_beds: 1 }), 'e_garden_tier');
  await fails(p.call('home_plant', { p_plant: 'herb_3', p_beds: 1 }), 'e_garden_skill');
  await fails(p.call('home_plant', { p_plant: 'herb_1', p_beds: 1 }), 'e_need');
  await fails(p.call('home_harvest'), 'e_garden_unripe');
  await give(p, { herb_1: 1, ing_barley: 5 });
  assert.equal(await p.call('home_plant', { p_plant: 'herb_1', p_beds: 2 }), 1, 'one seedling, one bed');
  assert.equal(await p.call('home_plant', { p_plant: 'ing_barley', p_beds: 5 }), 1, 'one bed was left');
  assert.deepEqual(await bag(p), { ing_barley: 4 });
  await fails(p.call('home_plant', { p_plant: 'ing_barley', p_beds: 1 }), 'e_garden_full');
  await fails(p.call('home_harvest'), 'e_garden_unripe');
  await ripen(p);
  const x0 = await xpOf(p, 'herbalism');
  const r = await p.call('home_harvest', { p_again: true });
  assert.deepEqual(r, { got: { herb_1: 7, ing_barley: 7 }, total: 14, again: 2, left: 0 });
  assert.deepEqual(await bag(p), { herb_1: 7, ing_barley: 11 });
  assert.equal(await xpOf(p, 'herbalism') - x0, 28);
  assert.deepEqual((await more(p)).beds.map((b) => [b.bed, b.id, b.qty]), [[1, 'herb_1', 8], [2, 'ing_barley', 8]]);
  await fails(p.call('home_harvest'), 'e_garden_unripe');
  await ripen(p);
  assert.equal((await p.call('home_harvest')).total, 16);
  assert.deepEqual((await more(p)).beds, []);
});

test('a harvest with a full Resource Bag goes into the chest, and stays on the bed when that is full too', async () => {
  const p = await owner('Packrat');
  await room(p, 'garden', 1);
  await give(p, { herb_1: 2 });
  await p.call('home_plant', { p_plant: 'herb_1', p_beds: 2 });
  await ripen(p);
  const [{ cap }] = await sql(`select public.res_cap($1)::int cap`, [p.heroId]);
  await give(p, { wood_1: cap - 3 });
  await sql(`insert into public.home_goods (home_id, resource_id, qty) values ($1, 'wood_1', 2995)`, [p.home]);
  const r = await p.call('home_harvest', { p_again: true });
  assert.deepEqual([r.total, r.again, r.left], [8, 1, 1]);
  assert.equal((await bag(p)).herb_1, 3);
  assert.equal((await state(p)).home.goods.herb_1, 5);
  await fails(p.call('home_harvest'), 'e_resource_bag_full');
  await give(p, { wood_1: 1 });
  assert.equal((await p.call('home_harvest', { p_again: true })).total, 6, 'seven were left, and one goes back');
});

test('rooms are closed to direct reading and writing, and the helpers cannot be called', async () => {
  const [r] = await sql(`select ${['home_rooms', 'home_beds', 'home_trophies', 'home_room_kinds', 'home_room_levels', 'home_plants'].map((t) => `has_table_privilege('authenticated', 'public.${t}', 'select, insert, update, delete')`).join(' or ')} as open`);
  assert.equal(r.open, false);
  const open = await sql(`select p.oid::regprocedure::text f from pg_proc p where p.pronamespace = 'public'::regnamespace
     and p.proname in ('home_room', 'home_builders', 'home_space', 'home_kitchen', 'rested_work_x', 'rested_fight_x', 'home_grow_secs', 'home_rooms_json')
     and (has_function_privilege('authenticated', p.oid, 'execute') or has_function_privilege('anon', p.oid, 'execute'))`);
  assert.deepEqual(open, []);
});
