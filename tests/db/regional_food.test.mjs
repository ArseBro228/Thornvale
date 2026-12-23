// v0.21.9: food in the regions: real granaries, deliveries, hunger effects and supply contracts.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, GameError, sql, plainCooking } from './helpers.mjs';

useDb();

async function guildLand(region, types) {
  const [{ id: gid }] = await sql(`insert into public.guilds (name, tag) values ($1, $2) returning id`, [`Hold ${region.replace(/_/g, ' ')}`.slice(0, 30), region.slice(0, 4).toUpperCase()]);
  await sql(`update public.regions set owner_kind = 'guild', owner_ref = $2 where id = $1`, [region, gid]);
  let i = 0;
  for (const t of types) {
    i++;
    await sql(`insert into public.settlements (region, guild_id, type, name, x, y) select $1, $2, $3, $4, r.x + $5 * 0.3, r.y from public.regions r where r.id = $1`,
      [region, gid, t, `Test ${t} ${region} ${i}`.replace(/_/g, ' ').slice(0, 32), i]);
  }
  await sql(`select public.economy_tick($1)`, [region]);
  return gid;
}
const eco = async (r) => (await sql(`select * from public.land_economy where region = $1`, [r]))[0];
const granary = (r) => sql(`select g.resource_id, g.qty::float qty, i.source, i.nourish from public.land_granary g join public.ingredients i on i.id = g.resource_id where g.region = $1`, [r]);
async function later(r, hours) {
  await sql(`update public.land_economy set updated_at = now() - make_interval(hours => $2) where region = $1`, [r, hours]);
  await sql(`select public.economy_tick($1)`, [r]);
}

test('farms and fishing huts fill the granary with real ingredients worth the land\'s food', async () => {
  const r = 'sedgemoor';
  await guildLand(r, ['village', 'farm', 'fishery']);
  await later(r, 10);
  const e = await eco(r);
  const g = await granary(r);
  const value = g.reduce((s, x) => s + x.qty * x.nourish, 0);
  assert.ok(Math.abs(value - Number(e.food)) < 2, `${value} vs ${e.food}`);
  assert.ok(g.some((x) => x.source === 'farm'), JSON.stringify(g));
  assert.ok(g.some((x) => x.source === 'fishing'), JSON.stringify(g));
  assert.ok(Number(e.food_make) > 0 && Number(e.cap) > 0);
  const [{ picks }] = await sql(`select public.stl_food_picks('fishery', 'hedgekeep') picks`);
  assert.equal(picks, null, 'no fish in a land without water');
  const [j] = await sql(`select public.land_economy_json($1) j`, [r]);
  assert.ok(['fed', 'well_fed', 'hungry'].includes(j.j.state));
  assert.ok(j.j.granary.length > 0);
});

test('heroes deliver food for gold, hungry lands pay more, full granaries and empty lands refuse', async () => {
  const r = 'rotmire';
  await guildLand(r, ['village', 'farm']);
  const [{ zid }] = await sql(`select id zid from public.zones where region = $1 and not city and id not like 'stl%' order by id limit 1`, [r]);
  const p = await Player.create('Carter');
  await p.moveTo(zid);
  await sql(`select public.res_add($1::uuid, 'ing_bluefin_tunny', 40)`, [p.heroId]);
  // hungry: empty granary
  await sql(`update public.land_economy set food = 0, food_make = 0, eats = 30 where region = $1`, [r]);
  await sql(`delete from public.land_granary where region = $1`, [r]);
  assert.equal((await sql(`select public.land_food_state($1) s`, [r]))[0].s, 'starving');
  const [{ g0 }] = await sql(`select gold g0 from public.characters where id = $1`, [p.heroId]);
  const [{ v }] = await sql(`select value v from public.resources where id = 'ing_bluefin_tunny'`);
  const a = await p.call('food_deliver', { p_res: 'ing_bluefin_tunny', p_qty: 10 });
  assert.equal(a.given, 10);
  assert.equal(a.gold, Math.round(v * 10 * 1.5));
  const [{ g1 }] = await sql(`select gold g1 from public.characters where id = $1`, [p.heroId]);
  assert.equal(g1 - g0, a.gold);
  const e = await eco(r);
  assert.ok(Number(e.food) >= 299, String(e.food));
  assert.ok((await granary(r)).some((x) => x.resource_id === 'ing_bluefin_tunny'));
  // well fed: pays less
  await sql(`update public.land_economy set food = 1000, food_make = 100, eats = 10, updated_at = now() where region = $1`, [r]);
  const b = await p.call('food_deliver', { p_res: 'ing_bluefin_tunny', p_qty: 10 });
  assert.equal(b.gold, Math.round(v * 10 * 0.5));
  // full
  await sql(`update public.land_economy set food = public.land_granary_cap(region), updated_at = now() where region = $1`, [r]);
  await assert.rejects(p.call('food_deliver', { p_res: 'ing_bluefin_tunny', p_qty: 5 }), /granary here is full/);
  // nobody takes food in a land with no settlements
  await p.moveTo('mossy_hollow');
  await assert.rejects(p.call('food_deliver', { p_res: 'ing_bluefin_tunny', p_qty: 5 }), GameError);
  // water feeds nobody
  await sql(`select public.res_add($1::uuid, 'ing_well_water', 3)`, [p.heroId]);
  await assert.rejects(p.call('food_deliver', { p_res: 'ing_well_water', p_qty: 1 }), /does not feed/);
});

test('a starving land is easier to besiege and dearer at the Grocer', async () => {
  const r = 'lisle_fens';
  await guildLand(r, ['farm']);
  await sql(`update public.land_economy set food = 2000, food_make = 100, eats = 10, updated_at = now() where region = $1`, [r]);
  const [{ fed }] = await sql(`select public.siege_garrison($1, true) fed`, [r]);
  await sql(`update public.land_economy set food = 0, food_make = 0, eats = 10, updated_at = now() where region = $1`, [r]);
  const [{ starving }] = await sql(`select public.siege_garrison($1, true) starving`, [r]);
  assert.ok(Number(starving) < Number(fed) * 0.7, `${starving} vs ${fed}`);
  const [{ p }] = await sql(`select public.land_food_price($1) p`, [r]);
  assert.equal(Number(p), 1.3);
});

test('supply contracts are taken at the capital and filled with food in front lands', async () => {
  const [f] = await sql(`select * from public.war_fronts where id = 'drowned_raids'`);
  const [land] = await sql(`select z.id from public.war_front_lands l join public.regions r on r.id = l.region
      join public.zones z on z.region = r.id where l.front = 'drowned_raids' and r.side = $1 and not z.city order by z.id limit 1`, [f.a]);
  const p = await Player.create('Quartermaster');
  await sql(`update public.characters set level = 20, side = $2, gold = 0 where id = $1`, [p.heroId, f.a]);
  await p.moveTo('skarnhold');
  await p.call('war_take', { p_front: 'drowned_raids', p_kind: 'supply' });
  const board = await p.call('war_board');
  assert.equal(board.contract.kind, 'supply');
  assert.equal(board.supply_need, 600);
  await p.moveTo(land.id);
  // a kill does not count
  await sql(`select public.war_kill($1, $2)`, [p.heroId, land.id]);
  assert.equal((await sql(`select done from public.war_contracts where character_id = $1`, [p.heroId]))[0].done, 0);
  await sql(`select public.res_add($1::uuid, 'ing_barley', 30)`, [p.heroId]);
  const [{ m0 }] = await sql(`select pending m0 from public.war_fronts where id = 'drowned_raids'`);
  const a = await p.call('food_deliver', { p_res: 'ing_barley', p_qty: 10 });
  assert.equal(a.given, 10);
  assert.equal(a.contract.done, 250);
  await p.call('food_deliver', { p_res: 'ing_barley', p_qty: 20 });
  assert.equal((await sql(`select count(*)::int n from public.war_contracts where character_id = $1`, [p.heroId]))[0].n, 0);
  const [{ gold }] = await sql(`select gold from public.characters where id = $1`, [p.heroId]);
  assert.equal(gold, 400);
  const [{ m1 }] = await sql(`select pending m1 from public.war_fronts where id = 'drowned_raids'`);
  assert.ok(Number(m1) > Number(m0));
});

test('cooked dishes can be delivered too, and go further than their ingredients', async () => {
  const r = 'saltreach_coast';
  await guildLand(r, ['village', 'farm']);
  const p = await Player.create('Souper');
  await sql(`update public.characters set location = 'hearthmoor', city_spot = 'hearthmoor_kitchen' where id = $1`, [p.heroId]);
  const STEW = { ing_barley: 2, ing_turnips: 1, ing_well_water: 1, ing_rock_salt: 1 };
  for (const [k, q] of Object.entries(STEW)) await sql('select public.res_add($1::uuid, $2::text, $3::int)', [p.heroId, k, q * 4]);
  await plainCooking();
  const c = await p.cook({ p_items: STEW, p_method: 'stew', p_times: 4 });
  const [{ id: zid }] = await sql(`select id from public.zones where region = $1 and not city and id not like 'stl%' order by id limit 1`, [r]);
  await sql(`update public.characters set city_spot = null where id = $1`, [p.heroId]);
  await p.moveTo(zid);
  const [{ qty }] = await sql(`select qty from public.character_dishes where character_id = $1 and dish_id = $2`, [p.heroId, c.dish_id]);
  const [{ f0 }] = await sql(`select food f0 from public.land_economy where region = $1`, [r]);
  const a = await p.call('food_deliver', { p_res: null, p_qty: 1, p_dish: c.dish_id });
  assert.equal(a.given, 1);
  const [{ nourish }] = await sql(`select nourish from public.dishes where id = $1`, [c.dish_id]);
  assert.equal(a.food, Math.round((nourish / 2) * 1.5));
  const [{ f1 }] = await sql(`select food f1 from public.land_economy where region = $1`, [r]);
  assert.ok(Number(f1) - Number(f0) >= a.food - 1);
  const left = await sql(`select qty from public.character_dishes where character_id = $1 and dish_id = $2`, [p.heroId, c.dish_id]);
  assert.equal(left[0]?.qty ?? 0, qty - 1);
});
