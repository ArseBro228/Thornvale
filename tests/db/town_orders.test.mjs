// v0.37.1 "Orders of the Town": the craftsmen of a city ask for a few pieces the hero can make and pay well for them.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, GameError, sql } from './helpers.mjs';

useDb();

const CITY = 'ashcross';
const code = (e) => { assert.ok(e instanceof GameError, String(e)); return JSON.parse(e.details ?? '{}').k; };
const fails = (promise, k) => assert.rejects(promise, (e) => { assert.equal(code(e), k, e.message); return true; });
const spotOf = async (station, city = CITY) => (await sql(`select id from public.city_spots where city = $1 and station = $2 and kind = 'craft'`, [city, station]))[0].id;
const stand = async (p, station, city = CITY) => sql(`update public.characters set city_spot = $2 where id = $1`, [p.heroId, await spotOf(station, city)]);
/** A hero with a skill level in every craft, standing in a workshop. */
async function smith(name, station = 'melee', skill = 30) {
  const p = await Player.create(name);
  await p.moveTo(CITY);
  await stand(p, station);
  await sql(`insert into public.character_proficiencies (character_id, prof_id, xp) select $1, id, public.prof_xp_for($2) from public.proficiencies
             on conflict (character_id, prof_id) do update set xp = excluded.xp`, [p.heroId, skill]);
  return p;
}
const state = (p) => p.call('town_orders_state');
const fill = (p, id) => p.call('town_order_fill', { p_id: id });
const gold = async (p) => Number((await p.hero()).gold);
const fame = (p, n) => sql(`insert into public.town_fame (character_id, filled) values ($1, $2) on conflict (character_id) do update set filled = excluded.filled`, [p.heroId, n]);
/** Writes an order by hand, so a test knows what is asked. */
async function order(p, recipe, qty, { temper = null, rarity = null, quality = null, station = 'melee', slot = 2, pay = 500, xp = 40, day = 0 } = {}) {
  await sql(`delete from public.town_orders where character_id = $1 and city = $2 and station = $3 and slot = $4`, [p.heroId, CITY, station, slot]);
  const [o] = await sql(`insert into public.town_orders (character_id, city, station, slot, recipe, kind, what, qty, temper, rarity, quality, prof, tier, gold, xp, day)
    select $1, $2, $3, $4, r.id, r.out_kind, r.out_id, $6, $7, $8, $9, r.prof, r.tier, $10, $11, public.court_day() - $12::int from public.recipes r where r.id = $5 returning id`,
  [p.heroId, CITY, station, slot, recipe, qty, temper, rarity, quality, pay, xp, day]);
  return Number(o.id);
}
/** Puts a piece into the bag, made by the hero unless told otherwise. */
async function piece(p, item, { maker = p.heroId, set = {} } = {}) {
  const [r] = await sql(`insert into public.inventory (character_id, item_id, maker_id, maker) values ($1, $2, $3, $4) returning id`, [p.heroId, item, maker, maker ? 'Somebody' : null]);
  for (const [k, v] of Object.entries(set)) await sql(`update public.inventory set ${k} = $2 where id = $1`, [r.id, v]);
  return Number(r.id);
}
const owns = async (id) => (await sql(`select 1 from public.inventory where id = $1`, [id])).length === 1;

test('every world city has a craftsman for each of the six crafts', async () => {
  const rows = await sql(`select z.id, count(distinct s.station)::int n from public.zones z join public.city_spots s on s.city = z.id and s.kind = 'craft' where z.city and z.settlement is null group by 1`);
  assert.ok(rows.length >= 30);
  for (const r of rows) assert.ok(r.n >= 5, `${r.id}: ${r.n}`);
});

test('a hero who comes into a workshop finds two orders for things they can make, and they stay the same', async () => {
  for (const station of ['melee', 'ranged', 'arcane', 'jewelry', 'general', 'alchemy']) {
    const p = await smith(`Order${station}`, station, 30);
    const s = await state(p);
    assert.equal(s.station, station);
    assert.equal(s.city, CITY);
    assert.deepEqual([s.rank, s.filled, s.today, s.limit], [0, 0, 0, 6]);
    assert.deepEqual(s.orders.map((o) => o.slot), [1, 2], station);
    for (const o of s.orders) {
      const [r] = await sql(`select r.*, coalesce(t.made_value, 0) worth from public.recipes r left join public.item_templates t on t.id = r.out_id where r.id = $1`, [o.recipe]);
      assert.equal(r.station, station);
      assert.ok(r.prof_level <= 30, `${o.recipe} asks for ${r.prof_level}`);
      assert.ok(o.qty >= 1 && o.gold > o.qty * r.worth, `${o.recipe} pays ${o.gold}`);
      assert.ok(o.xp > 0 && o.have === 0 && o.take.length === 0);
      assert.deepEqual([o.temper, o.rarity, o.quality], [null, null, null]);
    }
    assert.deepEqual((await state(p)).orders.map((o) => o.id), s.orders.map((o) => o.id));
  }
});

test('a hero with no skill at all is asked for first-tier work, and nobody is asked for tiers that only the deepest guardians feed', async () => {
  const a = await smith('Novice', 'general', 0);
  for (const o of (await state(a)).orders) assert.equal(o.tier, 1);
  const b = await smith('Master', 'melee', 100);
  await fame(b, 200);
  for (let i = 0; i < 8; i++) {
    await sql(`delete from public.town_orders where character_id = $1`, [b.heroId]);
    const { orders } = await state(b);
    assert.equal(orders.length, 3);
    for (const o of orders) assert.ok(o.tier >= 13 && o.tier <= 15, `tier ${o.tier}`);
    assert.equal(orders.filter((o) => o.temper || o.rarity || o.quality).length, 1);
  }
});

test('filling an order takes the goods, pays the gold and teaches the craft', async () => {
  const p = await smith('Filler');
  const [item] = await sql(`select out_id from public.recipes where id = 'r_shop_slash1_3'`);
  const id = await order(p, 'r_shop_slash1_3', 2, { pay: 700, xp: 40 });
  await fails(fill(p, id), 'e_town_order_short');
  const one = await piece(p, item.out_id), two = await piece(p, item.out_id), three = await piece(p, item.out_id);
  let o = (await state(p)).orders.find((x) => x.id === id);
  assert.equal(o.have, 2);
  assert.deepEqual(o.take, [one, two]);
  const before = await gold(p);
  const [{ xp }] = await sql(`select xp from public.character_proficiencies where character_id = $1 and prof_id = 'smithing'`, [p.heroId]);
  const s = await fill(p, id);
  assert.equal(await gold(p), before + 700);
  assert.deepEqual([s.paid, s.taught, s.up, s.today, s.filled], [700, 40, false, 1, 1]);
  assert.deepEqual([await owns(one), await owns(two), await owns(three)], [false, false, true]);
  const [{ xp: after }] = await sql(`select xp from public.character_proficiencies where character_id = $1 and prof_id = 'smithing'`, [p.heroId]);
  assert.ok(after >= xp + 40, `${xp} -> ${after}`);
  o = s.orders.find((x) => x.id === id);
  assert.equal(o.done, true);
  await fails(fill(p, id), 'e_order_gone');
});

test('found, worn, locked, upgraded, enchanted and spoiled pieces are never taken, and the plainest one goes first', async () => {
  const p = await smith('Picker');
  const [t] = await sql(`select t.id, t.rarity from public.item_templates t join public.recipes r on r.out_id = t.id where r.id = 'r_shop_slash1_3'`);
  const id = await order(p, 'r_shop_slash1_3', 1);
  await piece(p, t.id, { maker: null });
  await piece(p, t.id, { set: { equipped: true } });
  await piece(p, t.id, { set: { locked: true } });
  await piece(p, t.id, { set: { upgrade: 1 } });
  await piece(p, t.id, { set: { enchanted: true } });
  await piece(p, t.id, { set: { rarity: 'trash', quality: 'crude', quality_mult: 0.6 } });
  assert.equal((await state(p)).orders.find((x) => x.id === id).have, 0);
  await piece(p, t.id, { set: { rarity: 'epic' } });
  await piece(p, t.id, { set: { quality: 'fine', quality_mult: 1.1 } });
  const plain = await piece(p, t.id);
  assert.deepEqual((await state(p)).orders.find((x) => x.id === id).take, [plain]);
});

test('special work: the temper, the rarity or the quality must be what they asked for', async () => {
  const p = await smith('Special');
  const [t] = await sql(`select t.id, t.rarity, public.rarity_next(t.rarity) better from public.item_templates t join public.recipes r on r.out_id = t.id where r.id = 'r_shop_slash1_3'`);
  const have = async (id) => (await state(p)).orders.find((x) => x.id === id);
  const plain = await piece(p, t.id);
  let id = await order(p, 'r_shop_slash1_3', 1, { slot: 3, temper: 'ingot_2' });
  assert.equal((await have(id)).have, 0);
  const temperedOther = await piece(p, t.id, { set: { temper: 'ingot_3' } }), tempered = await piece(p, t.id, { set: { temper: 'ingot_2' } });
  assert.deepEqual((await have(id)).take, [tempered]);
  id = await order(p, 'r_shop_slash1_3', 1, { slot: 3, rarity: t.better });
  assert.equal((await have(id)).have, 0);
  const rare = await piece(p, t.id, { set: { rarity: t.better } });
  assert.deepEqual((await have(id)).take, [rare]);
  id = await order(p, 'r_shop_slash1_3', 1, { slot: 3, quality: 'fine' });
  assert.equal((await have(id)).have, 0);
  const best = await piece(p, t.id, { set: { quality: 'masterwork' } });
  assert.deepEqual((await have(id)).take, [best]);
  assert.ok(await owns(plain) && await owns(temperedOther));
});

test('somebody else\'s work brings the gold but teaches nothing', async () => {
  const p = await smith('Trader'), other = await Player.create('Maker');
  const [item] = await sql(`select out_id from public.recipes where id = 'r_shop_slash1_3'`);
  const id = await order(p, 'r_shop_slash1_3', 1, { pay: 300 });
  await piece(p, item.out_id, { maker: other.heroId });
  const before = await gold(p);
  const s = await fill(p, id);
  assert.deepEqual([await gold(p) - before, s.taught], [300, 0]);
});

test('materials and medicine are taken from the bag', async () => {
  const p = await smith('Porter', 'general');
  const ingots = await order(p, (await sql(`select id from public.recipes where out_id = 'ingot_2' limit 1`))[0].id, 8, { station: 'general', slot: 1 });
  await sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, 'ingot_2', 10) on conflict (character_id, resource_id) do update set qty = 10`, [p.heroId]);
  await fill(p, ingots);
  assert.equal((await sql(`select qty from public.character_resources where character_id = $1 and resource_id = 'ingot_2'`, [p.heroId]))[0].qty, 2);
  await stand(p, 'alchemy');
  const draughts = await order(p, 'r_healing_draught', 6, { station: 'alchemy', slot: 1 });
  await sql(`insert into public.character_consumables (character_id, consumable_id, qty) values ($1, 'healing_draught', 5) on conflict (character_id, consumable_id) do update set qty = 5`, [p.heroId]);
  await fails(fill(p, draughts), 'e_town_order_short');
  await sql(`update public.character_consumables set qty = 7 where character_id = $1 and consumable_id = 'healing_draught'`, [p.heroId]);
  await fill(p, draughts);
  assert.equal((await sql(`select qty from public.character_consumables where character_id = $1 and consumable_id = 'healing_draught'`, [p.heroId]))[0].qty, 1);
});

test('goods are handed in at the workshop that asked, by the hero who was asked', async () => {
  const p = await smith('Walker'), q = await smith('Thief');
  const id = await order(p, 'r_shop_slash1_3', 1);
  await stand(p, 'ranged');
  await fails(fill(p, id), 'e_town_order_place');
  await stand(p, 'melee', 'rimeholt');
  await fails(fill(p, id), 'e_town_order_place');
  await fails(fill(q, id), 'e_order_gone');
});

test('six orders a day, one more with every rank; special work begins with the first rank', async () => {
  const p = await smith('Busy');
  assert.equal((await state(p)).orders.length, 2);
  await fame(p, 4);
  const item = (await sql(`select out_id from public.recipes where id = 'r_shop_slash1_3'`))[0].out_id;
  let id = await order(p, 'r_shop_slash1_3', 1);
  await piece(p, item);
  const s = await fill(p, id);
  assert.deepEqual([s.up, s.rank, s.limit], [true, 1, 7]);
  assert.deepEqual(s.orders.map((o) => o.slot), [1, 2, 3]);
  await sql(`insert into public.town_orders (character_id, city, station, slot, recipe, kind, what, qty, prof, tier, gold, xp, day, done_at)
             select character_id, city, x.st, x.sl, recipe, kind, what, qty, prof, tier, gold, xp, day, now() from public.town_orders o,
               (values ('ranged', 1), ('ranged', 2), ('arcane', 1), ('arcane', 2), ('general', 1), ('general', 2)) x(st, sl) where o.id = $1`, [id]);
  id = await order(p, 'r_shop_slash1_3', 1, { slot: 1 });
  await piece(p, item);
  await fails(fill(p, id), 'e_town_order_day');
});

test('an order waits until the end of the next day, a filled one is replaced the day after', async () => {
  const p = await smith('Late');
  const old = await order(p, 'r_shop_slash1_3', 1, { day: 1, slot: 1 });
  const gone = await order(p, 'r_shop_slash1_3', 1, { day: 2, slot: 2 });
  await fails(fill(p, gone), 'e_order_gone');
  let ids = (await state(p)).orders.map((o) => o.id);
  assert.ok(ids.includes(old) && !ids.includes(gone) && ids.length === 2);
  await sql(`update public.town_orders set done_at = now() where id = $1`, [old]);
  assert.ok((await state(p)).orders.some((o) => o.id === old && o.done));
  await sql(`update public.town_orders set done_at = now() - interval '1 day' where id = $1`, [old]);
  ids = (await state(p)).orders.map((o) => o.id);
  assert.ok(!ids.includes(old) && ids.length === 2);
});

test('away from the workshops the list still shows the open orders and makes no new ones', async () => {
  const p = await smith('Rover');
  const ids = (await state(p)).orders.map((o) => o.id);
  await sql(`update public.characters set city_spot = null where id = $1`, [p.heroId]);
  const s = await state(p);
  assert.equal(s.station, null);
  assert.deepEqual(s.orders.map((o) => o.id), ids);
  assert.ok(s.orders[0].spot);
});

test('players cannot read or write the tables, nor call the inner functions', async () => {
  const [r] = await sql(`select has_table_privilege('authenticated', 'public.town_orders', 'select') a, has_table_privilege('authenticated', 'public.town_fame', 'update') b,
    has_function_privilege('authenticated', 'public.town_order_roll(public.characters, text, text, int, int)', 'execute') c, has_function_privilege('anon', 'public.town_order_fill(bigint)', 'execute') d`);
  assert.deepEqual(Object.values(r), [false, false, false, false]);
});
