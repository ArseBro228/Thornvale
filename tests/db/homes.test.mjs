// v0.36.5 "A Door of Your Own": houses in cities (chest, bed, five sizes) and workshops that a hero builds (no fee for the work).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, GameError, sql } from './helpers.mjs';

useDb();

const CITY = 'rimeholt';
const code = (e) => { assert.ok(e instanceof GameError, String(e)); return JSON.parse(e.details ?? '{}').k; };
const fails = (promise, k) => assert.rejects(promise, (e) => { assert.equal(code(e), k, e.message); return true; });

/** A hero with gold, standing at `spot` ('homes', 'plots' or a spot id) of a city. */
async function hero(name, spot = 'homes', { gold = 1000000, city = CITY } = {}) {
  const p = await Player.create(name);
  await p.moveTo(city);
  await stand(p, spot, city);
  await sql(`update public.characters set gold = $2 where id = $1`, [p.heroId, gold]);
  return p;
}
const stand = (p, spot, city = CITY) => sql(`update public.characters set city_spot = $2 where id = $1`, [p.heroId, `${city}_${spot}`]);
async function give(p, mats) {
  for (const [k, v] of Object.entries(mats)) {
    await sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, $2, $3)
               on conflict (character_id, resource_id) do update set qty = excluded.qty`, [p.heroId, k, v]);
  }
}
const bag = async (p) => Object.fromEntries((await sql(`select resource_id k, qty v from public.character_resources where character_id = $1`, [p.heroId])).map((r) => [r.k, r.v]));
async function item(p, id, equipped = false) {
  const [r] = await sql(`insert into public.inventory (character_id, item_id, equipped) values ($1, $2, $3) returning id`, [p.heroId, id, equipped]);
  return Number(r.id);
}
const anItem = async (slot = 'chest') => (await sql(`select id from public.item_templates where slot = $1 order by min_level, id limit 1`, [slot]))[0].id;
/** A finished workshop, without the building. */
const ownShop = (p, station, grade = 1) => sql(`insert into public.home_shops (owner_id, city, station, grade) values ($1, $2, $3, $4)
  on conflict (owner_id, city, station) do update set grade = excluded.grade, ready_at = null`, [p.heroId, CITY, station, grade]);
const gold = async (p) => Number((await p.hero()).gold);
const state = (p) => p.call('homes_state');
const endJob = async (p) => {
  await sql(`update public.characters set action_started_at = now() - interval '1 day', action_ends_at = now() - interval '1 second' where id = $1`, [p.heroId]);
  await sql(`select set_config('request.jwt.claim.sub', $1, true)`, [p.userId]);
  await sql('select public.craft_finish($1)', [p.heroId]);
  return (await p.hero()).craft_last;
};

test('every city of the world has a Home Street and a Craftsmen\'s Row, the isle and guild cities do not', async () => {
  const rows = await sql(`select z.id, z.settlement, count(*) filter (where s.kind = 'homes')::int h, count(*) filter (where s.kind = 'plots')::int r
                            from public.zones z join public.city_spots s on s.city = z.id where z.city group by 1, 2`);
  assert.ok(rows.length >= 25);
  for (const r of rows) {
    const want = r.id === 'hearthmoor' || r.settlement ? 0 : 1;
    assert.deepEqual([r.h, r.r], [want, want], r.id);
  }
});

test('a hero buys a cottage: gold goes, the next one in another city costs twice as much, a second one here is refused', async () => {
  const p = await hero('Ownera', 'homes', { gold: 20000 });
  let s = await state(p);
  assert.equal(s.sold_here, true);
  assert.equal(s.at, 'homes');
  assert.equal(s.home, null);
  assert.equal(s.price, 3000);
  await p.call('home_buy');
  assert.equal(await gold(p), 17000);
  s = await state(p);
  assert.equal(s.home.size, 1);
  assert.equal(s.price, 6000);
  await fails(p.call('home_buy'), 'e_home_have');
  await p.moveTo('ashcross'); await stand(p, 'homes', 'ashcross');
  await p.call('home_buy');
  assert.equal(await gold(p), 11000);
  s = await state(p);
  assert.deepEqual(s.homes.map((h) => [h.city, h.size]), [[CITY, 1]]);
});

test('a house needs the gold, the right place and a free hero', async () => {
  const p = await hero('Poor', 'homes', { gold: 2999 });
  await fails(p.call('home_buy'), 'e_home_gold');
  await sql(`update public.characters set gold = 5000 where id = $1`, [p.heroId]);
  await stand(p, 'gate');
  await fails(p.call('home_buy'), 'e_walk_first');
  await fails(p.call('home_sleep'), 'e_walk_first');
  await stand(p, 'homes');
  await fails(p.call('home_sleep'), 'e_home_none');
  await fails(p.call('home_store', { p_items: [], p_goods: '{}' }), 'e_home_none');
  await sql(`update public.characters set action = 'gather', action_ends_at = now() + interval '1 hour' where id = $1`, [p.heroId]);
  await fails(p.call('home_buy'), 'e_are_busy');
  const q = await Player.create('Islander');
  await fails(q.call('home_buy'), 'e_home_no_street');
  assert.equal((await state(q)).sold_here, false);
});

test('building: gold and materials (bag first, then chest), the new size counts when the builders are done', async () => {
  const p = await hero('Builder');
  await p.call('home_buy');
  await fails(p.call('home_upgrade'), 'e_need_have');
  await give(p, { plank_2: 70, ingot_2: 40 });
  await p.call('home_store', { p_items: [], p_goods: JSON.stringify({ plank_2: 40, ingot_2: 40 }) });
  const before = await gold(p);
  await p.call('home_upgrade');           // 60 planks: 30 from the bag, 30 from the chest; 30 ingots: all from the chest
  assert.equal(await gold(p), before - 12000);
  let s = await state(p);
  assert.deepEqual(await bag(p), {});
  assert.deepEqual(s.home.goods, { plank_2: 10, ingot_2: 10 });
  assert.equal(s.home.size, 1);
  assert.ok(s.home.ready_at);
  await fails(p.call('home_upgrade'), 'e_home_building');
  await fails(p.call('home_sell'), 'e_home_building');
  await sql(`update public.homes set ready_at = now() - interval '1 second' where owner_id = $1`, [p.heroId]);
  s = await state(p);
  assert.equal(s.home.size, 2);
  assert.equal(s.home.ready_at, null);
  await sql(`update public.homes set size = 5 where owner_id = $1`, [p.heroId]);
  await fails(p.call('home_upgrade'), 'e_home_biggest');
});

test('the chest keeps an item exactly as it was', async () => {
  const p = await hero('Keeper');
  await p.call('home_buy');
  const id = await item(p, await anItem('shield'));
  await sql(`update public.inventory set rarity = 'epic', quality = 'superior', quality_mult = 1.234, bonus = '{"str": 7}', durability = 11, max_durability = 60, upgrade = 4, locked = true,
               maker = 'Someone', ench = '{"a": 1}', curse = '{"id": "x", "name": "X"}' where id = $1`, [id]);
  const [was] = await sql(`select to_jsonb(i) j from public.inventory i where id = $1`, [id]);
  assert.deepEqual(await p.call('home_store', { p_items: [id] }), { items: 1, goods: 0 });
  assert.equal((await sql(`select 1 from public.inventory where id = $1`, [id])).length, 0);
  const s = await state(p);
  assert.equal(s.home.items.length, 1);
  assert.equal(s.home.items[0].id, id);
  assert.equal(s.home.items[0].locked, true);
  assert.equal(s.home.items[0].upgrade, 4);
  // A column that a later update adds is not in what was stored: the item still comes back, with the default.
  await sql(`alter table public.inventory add column zz_later int not null default 5`);
  assert.deepEqual(await p.call('home_take', { p_items: [id] }), { items: 1, goods: 0 });
  const [now] = await sql(`select to_jsonb(i) j from public.inventory i where id = $1`, [id]);
  assert.deepEqual(now.j, { ...was.j, zz_later: 5 });
  assert.equal((await state(p)).home.items.length, 0);
});

test('worn gear, gear with runes and things of others stay out; the chest and the bag have a limit', async () => {
  const p = await hero('Limits');
  await p.call('home_buy');
  const chest = await anItem('chest');
  const worn = await item(p, chest, true);
  await fails(p.call('home_store', { p_items: [worn] }), 'e_home_bad_items');
  const runed = await item(p, chest);
  await sql(`insert into public.character_runes (character_id, kind, socketed_in) select $1, id, $2 from public.rune_kinds limit 1`, [p.heroId, runed]);
  await fails(p.call('home_store', { p_items: [runed] }), 'e_home_bad_items');
  const other = await hero('Neighbour');
  const theirs = await item(other, chest);
  await fails(p.call('home_store', { p_items: [theirs] }), 'e_home_bad_items');
  await sql(`delete from public.inventory where character_id = $1`, [p.heroId]);
  const ids = [];
  for (let i = 0; i < 31; i++) ids.push(await item(p, chest));
  await fails(p.call('home_store', { p_items: ids }), 'e_home_chest_items');
  assert.equal((await p.call('home_store', { p_items: ids.slice(0, 30) })).items, 30);
  await fails(p.call('home_store', { p_items: ids.slice(30) }), 'e_home_chest_items');
  // the bag takes as many as it has room for
  const [{ free }] = await sql(`select public.bag_capacity($1) - public.bag_used($1) free`, [p.heroId]);
  const got = await p.call('home_take', { p_items: ids.slice(0, 30) });
  assert.equal(got.items, Math.min(30, free));
  if (free < 30) await fails(p.call('home_take', { p_items: ids.slice(0, 30) }), 'e_bag_full');
  // someone else cannot take from this chest
  await other.call('home_buy');
  assert.equal((await other.call('home_take', { p_items: ids })).items, 0);
});

test('materials go in and out as far as there is room, cargo does not, and herbs from a chest teach no Alchemy', async () => {
  const p = await hero('Stores');
  await p.call('home_buy');
  const cargo = (await sql(`select id from public.resources where kind = 'cargo' limit 1`))[0].id;
  await give(p, { ore_1: 2000, herb_1: 1500, [cargo]: 3 });
  const [{ xp }] = await sql(`select coalesce(max(xp), 0) xp from public.character_proficiencies where character_id = $1 and prof_id = 'alchemy'`, [p.heroId]);
  const r = await p.call('home_store', { p_goods: JSON.stringify({ ore_1: 99999, herb_1: 1500, [cargo]: 3, nonsense: 5, wood_1: 4 }) });
  assert.equal(r.goods, 3000);
  const s = await state(p);
  assert.equal(Object.values(s.home.goods).reduce((a, b) => a + b, 0), 3000);
  assert.equal(s.home.goods[cargo], undefined);
  assert.equal((await bag(p))[cargo], 3);
  await fails(p.call('home_store', { p_goods: JSON.stringify({ ore_1: 10, herb_1: 10 }) }), 'e_home_chest_goods');
  for (const bad of ['{"ore_1": -5}', '{"ore_1": 0}', '{"ore_1": "7"}', '{"ore_1": 0.5}', '[]']) {
    assert.equal((await p.call('home_take', { p_goods: bad })).goods, 0, bad);
  }
  const herbs = s.home.goods.herb_1;
  assert.equal((await p.call('home_take', { p_goods: JSON.stringify({ herb_1: herbs }) })).goods, herbs);
  const [{ xp: xp2 }] = await sql(`select coalesce(max(xp), 0) xp from public.character_proficiencies where character_id = $1 and prof_id = 'alchemy'`, [p.heroId]);
  assert.equal(xp2, xp);
  // a full Resource Bag
  const [{ cap }] = await sql(`select public.res_cap($1) cap`, [p.heroId]);
  await give(p, { ore_1: 0 }); await sql(`delete from public.character_resources where character_id = $1`, [p.heroId]);
  await give(p, { wood_1: cap - 10 });
  assert.equal((await p.call('home_take', { p_goods: '{"ore_1": 500}' })).goods, 10);
  await fails(p.call('home_take', { p_goods: '{"ore_1": 500}' }), 'e_resource_bag_full');
});

test('selling: only an empty house, and half of the gold comes back', async () => {
  const p = await hero('Seller', 'homes', { gold: 3000 });
  await p.call('home_buy');
  await give(p, { ore_1: 5 });
  await p.call('home_store', { p_goods: '{"ore_1": 5}' });
  await fails(p.call('home_sell'), 'e_home_not_empty');
  await p.call('home_take', { p_goods: '{"ore_1": 5}' });
  assert.equal(Number(await p.call('home_sell')), 1500);
  assert.equal(await gold(p), 1500);
  assert.equal((await state(p)).home, null);
});

test('a sleep at home: full health and mana, and more XP from fights and work for twelve hours', async () => {
  const p = await hero('Sleeper');
  await p.call('home_buy');
  await sql(`update public.characters set hp = 1, mana = 0, hp_updated_at = now(), mana_updated_at = now() where id = $1`, [p.heroId]);
  await p.call('home_sleep');
  const h = await p.hero();
  const [{ max_hp, max_mana }] = await sql(`select max_hp, max_mana from public.char_stats($1)`, [p.heroId]);
  assert.equal(h.hp, max_hp); assert.equal(h.mana, max_mana);
  assert.equal(new Date(h.rested_until) - new Date(h.rested_since), 12 * 3600 * 1000);
  const x = async (at) => Number((await sql(`select public.rested_x($1, now() + $2::interval) x`, [p.heroId, at]))[0].x);
  assert.equal(await x('1 minute'), 1.1);
  assert.equal(await x('13 hours'), 1);
  assert.equal(await x('-1 minute'), 1);
  // work: 1,000 XP become 1,100
  const prof = async () => Number((await sql(`select coalesce(max(xp), 0) xp from public.character_proficiencies where character_id = $1 and prof_id = 'mining'`, [p.heroId]))[0].xp);
  await sql(`select public.prof_gain($1, 'mining', 1000)`, [p.heroId]);
  const got = await prof();
  assert.ok(got === 1100 || got === 1101, String(got));
  // work done in one go while away stops where the rest ends
  const [{ e }] = await sql(`select public.meal_edge($1, now()) = rested_until e from public.characters where id = $1`, [p.heroId]);
  assert.equal(e, true);
  await sql(`update public.characters set rested_until = now() - interval '1 second' where id = $1`, [p.heroId]);
  await sql(`select public.prof_gain($1, 'mining', 1000)`, [p.heroId]);
  assert.equal(await prof(), got + 1000);
});

test('the XP of a won fight is a tenth higher for a rested hero', async () => {
  const xpOf = async (name, rested) => {
    const p = await Player.create(name);
    await p.moveTo('mossy_hollow');
    if (rested) await sql(`update public.characters set rested_since = now() - interval '1 minute', rested_until = now() + interval '1 hour', rested_pct = 0.1 where id = $1`, [p.heroId]);
    await p.call('start_fight', { p_monster: 'thornrat' });
    await sql(`update public.battles set monster_hp = 1 where character_id = $1`, [p.heroId]);
    let b; for (let i = 0; i < 40; i++) { b = await p.call('fight_action', { p_action: 'attack' }); if (b.status !== 'active') break; }
    assert.equal(b.status, 'won');
    return b.xp;
  };
  const a = await xpOf('Tired', false), b = await xpOf('Fresh', true);
  assert.equal(b, Math.round(a * 1.1));
});

test('a workshop is built from boards and materials, in as many trips as it takes, and costs no gold', async () => {
  const p = await hero('Builder', 'plots');
  const g0 = await gold(p);
  const st = await state(p);
  assert.equal(st.at, 'plots');
  assert.deepEqual(st.shops, []);
  assert.deepEqual(Object.keys(st.shop_mats).sort(), ['alchemy', 'arcane', 'general', 'jewelry', 'melee', 'ranged']);
  for (const [k, list] of Object.entries(st.shop_mats)) {
    assert.equal(list.length, st.grades.length, k);
    for (const m of list) {
      assert.ok(Object.keys(m).some((x) => x.startsWith('plank_')), 'boards everywhere');
      assert.equal((await sql(`select count(*)::int n from public.resources where id = any($1)`, [Object.keys(m)]))[0].n, Object.keys(m).length);
    }
  }
  assert.deepEqual(st.shop_mats.melee[0], { plank_2: 40, ingot_2: 20 });
  await fails(p.call('shop_build', { p_station: 'bakery' }), 'e_shop_unknown');
  await fails(p.call('shop_build', { p_station: 'melee' }), 'e_shop_nothing');
  assert.deepEqual((await state(p)).shops, [], 'nothing brought, no building site');
  // the first trip brings a part
  await give(p, { plank_2: 25, ingot_2: 50 });
  assert.deepEqual(await p.call('shop_build', { p_station: 'melee' }), { brought: 45, missing: 15, started: false });
  assert.deepEqual(await bag(p), { ingot_2: 30 });
  let s = (await state(p)).shops[0];
  assert.deepEqual([s.grade, s.ready_at, s.brought], [0, null, { plank_2: 25, ingot_2: 20 }]);
  await fails(p.call('shop_build', { p_station: 'melee' }), 'e_shop_nothing');
  // the second one the rest: the builders start
  await give(p, { plank_2: 100 });
  assert.deepEqual(await p.call('shop_build', { p_station: 'melee' }), { brought: 15, missing: 0, started: true });
  assert.deepEqual(await bag(p), { ingot_2: 30, plank_2: 85 });
  s = (await state(p)).shops[0];
  assert.equal(s.grade, 0); assert.ok(s.ready_at); assert.deepEqual(s.brought, {});
  await fails(p.call('shop_build', { p_station: 'melee' }), 'e_home_building');
  await sql(`update public.home_shops set ready_at = now() - interval '1 second' where owner_id = $1`, [p.heroId]);
  s = (await state(p)).shops[0];
  assert.deepEqual([s.grade, s.ready_at], [1, null]);
  assert.equal(await gold(p), g0);
  // it stands only in this city
  await sql(`update public.characters set location = 'mossy_hollow', city_spot = null where id = $1`, [p.heroId]);
  const away = await state(p);
  assert.deepEqual(away.shops, []);
  assert.deepEqual(away.elsewhere.map((x) => [x.city, x.station, x.grade]), [[CITY, 'melee', 1]]);
});

test('the builders take what is missing from the chest of the house in the same city', async () => {
  const p = await hero('Hoarder', 'homes');
  await p.call('home_buy');
  await give(p, { plank_2: 60, leather_2: 20 });
  await p.call('home_store', { p_items: [], p_goods: { plank_2: 50, leather_2: 20 } });
  await stand(p, 'plots');
  assert.equal((await p.call('shop_build', { p_station: 'ranged' })).started, true);
  assert.deepEqual(await bag(p), {});
  assert.deepEqual((await state(p)).home.goods, { plank_2: 20 });
});

test('materials come back from a site where the builders have not started, as far as there is room', async () => {
  const p = await hero('Doubter', 'plots');
  await fails(p.call('shop_unbuild', { p_station: 'alchemy' }), 'e_shop_site_empty');
  await give(p, { plank_2: 30, herb_2: 10 });
  const alchemy = async () => (await sql(`select coalesce(sum(xp), 0)::int xp from public.character_proficiencies where character_id = $1 and prof_id = 'alchemy'`, [p.heroId]))[0].xp;
  const xp0 = await alchemy();
  await p.call('shop_build', { p_station: 'alchemy' });
  assert.deepEqual(await bag(p), {});
  const [{ cap }] = await sql(`select public.res_cap($1)::int cap`, [p.heroId]);
  await give(p, { wood_1: cap });
  await fails(p.call('shop_unbuild', { p_station: 'alchemy' }), 'e_resource_bag_full');
  await give(p, { wood_1: cap - 15 });
  assert.equal(await p.call('shop_unbuild', { p_station: 'alchemy' }), 15);
  assert.equal((await state(p)).shops.length, 1);
  await give(p, { wood_1: 1 });
  assert.equal(await p.call('shop_unbuild', { p_station: 'alchemy' }), 25);
  assert.deepEqual(await bag(p), { wood_1: 1, plank_2: 30, herb_2: 10 });
  assert.deepEqual((await state(p)).shops, []);
  assert.equal(await alchemy(), xp0, 'herbs that come back teach nothing');
});

test('the work in an own workshop costs no gold, comes out better and faster', async () => {
  const p = await hero('Smithy', 'plots');
  const [r] = await sql(`select * from public.recipes where station = 'melee' and kind = 'weapon' and tier = 1 and gold > 0 order by id limit 1`);
  await sql(`insert into public.character_proficiencies (character_id, prof_id, xp) values ($1, $2, public.prof_xp_for(30)) on conflict (character_id, prof_id) do update set xp = excluded.xp`, [p.heroId, r.prof]);
  await give(p, Object.fromEntries(Object.entries(r.inputs).map(([k, v]) => [k, v * 20])));
  await fails(p.call('craft', { p_recipe: r.id, p_times: 1 }), 'e_shop_none');
  await ownShop(p, 'melee');
  const g0 = await gold(p);
  await p.call('craft', { p_recipe: r.id, p_times: 3 });
  const h = await p.hero();
  const [{ city, own }] = await sql(`select public.craft_secs($1, $2, public.prof_level($3, $4), public.tool_work_n($3, $4, 'speed')) city,
                                            public.craft_secs($1, $2, public.prof_level($3, $4), public.tool_work_n($3, $4, 'speed') + 0.05) own`, [r.kind, r.tier, p.heroId, r.prof]);
  assert.equal(Number(h.craft_job.secs), Number(own));
  assert.ok(Number(own) < Number(city));
  const last = await endJob(p);
  assert.equal(last.error, undefined);
  assert.equal(last.n, 3);
  assert.equal(await gold(p), g0);
  // in the city's own workshop the same piece costs its fee
  await sql(`update public.characters set city_spot = (select id from public.city_spots where city = $2 and station = 'melee') where id = $1`, [p.heroId, CITY]);
  await p.call('craft', { p_recipe: r.id, p_times: 1 });
  await endJob(p);
  assert.ok(await gold(p) < g0);
});

test('a tool gives no fee back where none was paid, and the quality bonus of the grade is added', async () => {
  const p = await hero('Toolman', 'plots');
  const [r] = await sql(`select * from public.recipes where station = 'melee' and kind = 'weapon' and tier = 1 and gold > 0 and prof = 'smithing' order by id limit 1`);
  await sql(`insert into public.character_proficiencies (character_id, prof_id, xp) values ($1, 'smithing', public.prof_xp_for(30)) on conflict (character_id, prof_id) do update set xp = excluded.xp`, [p.heroId]);
  const [tool] = await sql(`select id from public.item_templates where tool_kind = public.prof_tool('smithing') and tool_tier = 5 limit 1`);
  await sql(`insert into public.inventory (character_id, item_id, equipped, equip_slot) values ($1, $2, true, 'tool_' || public.prof_tool('smithing'))`, [p.heroId, tool.id]);
  await give(p, Object.fromEntries(Object.entries(r.inputs).map(([k, v]) => [k, v * 20])));
  await ownShop(p, 'melee');
  const g0 = await gold(p);
  // notes the bonus every piece is rolled with
  await sql(`create table public.zz_bonus (v numeric)`);
  await sql(`create function public.zz_note() returns trigger language plpgsql as $$ begin insert into public.zz_bonus values (current_setting('tv.quality_bonus')::numeric); return new; end $$`);
  await sql(`create trigger zz_note after insert on public.inventory for each row execute function public.zz_note()`);
  await p.call('craft', { p_recipe: r.id, p_times: 5 });
  await sql(`delete from public.zz_bonus`);   // the dry run at the start of a job
  await endJob(p);
  assert.equal(await gold(p), g0);
  const [{ lo, hi, want }] = await sql(`select min(v) lo, max(v) hi, public.craft_quality_bonus($1, $2, $3) + 0.04 want from public.zz_bonus`, [p.heroId, r.prof, r.prof_level]);
  assert.equal(Number(lo), Number(want)); assert.equal(Number(hi), Number(want));
});

test('a temper: free in an own workshop, with a fee in the city\'s, and only for pieces the workshop is good enough for', async () => {
  const p = await hero('Quencher', 'plots');
  await sql(`insert into public.character_proficiencies (character_id, prof_id, xp) values ($1, 'smithing', public.prof_xp_for(60)) on conflict (character_id, prof_id) do update set xp = excluded.xp`, [p.heroId]);
  await give(p, { ingot_1: 60, ingot_2: 60, ingot_4: 60 });
  const piece = async (tier) => {
    const [t] = await sql(`select t.id from public.item_templates t join public.recipes r on r.out_id = t.id where r.station = 'melee' and r.kind = 'weapon' and r.tier = $1 and public.temper_family(t) = 'ingot' order by t.id limit 1`, [tier]);
    return Number((await sql(`insert into public.inventory (character_id, item_id, rarity, quality_mult) values ($1, $2, 'common', 1) returning id`, [p.heroId, t.id]))[0].id);
  };
  const low = await piece(2), high = await piece(4);
  const temper = (inv, res) => p.call('temper_item', { p_inv: inv, p_temper: res, p_station: 'melee' });
  await fails(temper(low, 'ingot_1'), 'e_shop_none');
  await ownShop(p, 'melee');
  const g0 = await gold(p);
  await temper(low, 'ingot_1');
  assert.equal(await gold(p), g0);
  await fails(temper(high, 'ingot_1'), 'e_shop_grade');
  // a new piece gets its temper while it is made: no gold either
  const [r] = await sql(`select * from public.recipes where station = 'melee' and kind = 'weapon' and tier = 1 and gold > 0 and prof = 'smithing' order by id limit 1`);
  await give(p, { ...Object.fromEntries(Object.entries(r.inputs).map(([k, v]) => [k, v * 9])), ingot_1: 60, ingot_2: 60 });
  await p.call('craft_start', { p_recipe: r.id, p_times: 2, p_aim: null, p_temper: 'ingot_2' });
  const last = await endJob(p);
  assert.equal(last.temper, 'ingot_2');
  assert.equal(await gold(p), g0);
  // the city's own workshop asks its fee
  await sql(`update public.characters set city_spot = (select id from public.city_spots where city = $2 and station = 'melee') where id = $1`, [p.heroId, CITY]);
  await temper(high, 'ingot_1');
  assert.ok(await gold(p) < g0);
});

test('grades: patterns above the grade are refused, and the workshop works at its old grade until the builders are done', async () => {
  const p = await hero('Climber', 'plots');
  const [r] = await sql(`select * from public.recipes where station = 'melee' and kind = 'weapon' and tier = 4 order by id limit 1`);
  await sql(`insert into public.character_proficiencies (character_id, prof_id, xp) values ($1, $2, public.prof_xp_for(100)) on conflict (character_id, prof_id) do update set xp = excluded.xp`, [p.heroId, r.prof]);
  await ownShop(p, 'melee');
  const s = await state(p);
  assert.deepEqual(s.grades.map((g) => g.tier), [3, 5, 7, 11, 18]);
  await give(p, s.shop_mats.melee[1]);
  const g0 = await gold(p);
  assert.equal((await p.call('shop_build', { p_station: 'melee' })).started, true);
  await give(p, Object.fromEntries(Object.entries(r.inputs).map(([k, v]) => [k, v * 3])));
  await fails(p.call('craft', { p_recipe: r.id, p_times: 1 }), 'e_shop_grade');
  await sql(`update public.home_shops set ready_at = now() - interval '1 second' where owner_id = $1`, [p.heroId]);
  await p.call('craft', { p_recipe: r.id, p_times: 1 });
  await endJob(p);
  assert.equal(await gold(p), g0);
  await ownShop(p, 'melee', 5);
  await fails(p.call('shop_build', { p_station: 'melee' }), 'e_shop_best');
});

test('what heroes own is closed to direct reading and writing, and the helpers cannot be called', async () => {
  const [r] = await sql(`select ${['homes', 'home_items', 'home_goods', 'home_shops', 'home_sizes', 'home_shop_grades', 'home_shop_mats'].map((t) => `has_table_privilege('authenticated', 'public.${t}', 'select, insert, update, delete')`).join(' or ')} as open`);
  assert.equal(r.open, false);
  const open = await sql(`select p.oid::regprocedure::text f from pg_proc p where p.pronamespace = 'public'::regnamespace
     and p.proname in ('home_pay', 'home_mine', 'home_require', 'home_size', 'home_price', 'rested_x', 'own_shop_grade', 'home_spend', 'shop_grade', 'shop_tier', 'meal_edge', 'station_name')
     and (has_function_privilege('authenticated', p.oid, 'execute') or has_function_privilege('anon', p.oid, 'execute'))`);
  assert.deepEqual(open, []);
  const anon = await sql(`select p.proname f from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname ~ '^(home_|homes_|shop_(build|unbuild))' and has_function_privilege('anon', p.oid, 'execute')`);
  assert.deepEqual(anon, []);
});
