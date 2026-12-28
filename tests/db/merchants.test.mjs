// v0.26.8: Merchant Embassies: registration, ranks and spread, pack mounts, the load, contracts.
import { before, test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();
before(async () => {
  await sql(`delete from public.trade_events`);
  await sql(`update public.trade_nation set mult = base`);
});

async function atEmbassy(name, { level = 30, gold = 2000000 } = {}) {
  const p = await Player.create(name);
  const [e] = await sql(`select id, city from public.city_spots where kind = 'embassy' order by id limit 1`);
  await sql(`update public.characters set level = $2, gold = $3, location = $4, action = null where id = $1`,
    [p.heroId, level, gold, e.city]);
  await sql(`update public.characters set city_spot = $2 where id = $1`, [p.heroId, e.id]);
  return p;
}
const gold = async (p) => Number((await sql(`select gold from public.characters where id = $1`, [p.heroId]))[0].gold);
const cargoRes = async () => (await sql(`select id from public.resources where kind = 'cargo' order by tier limit 1`))[0].id;

test('sixteen Embassies: every capital and the nine ports', async () => {
  const rows = await sql(`select city from public.city_spots where kind = 'embassy' order by city`);
  assert.equal(rows.length, 16);
  for (const port of ['varrow_landing', 'dustwater', 'last_wharf']) assert.ok(rows.some((r) => r.city === port), port);
});

test('registering costs 2,000 gold at level 10, once; rank lowers the spread', async () => {
  const low = await atEmbassy('Greenhand', { level: 8 });
  await assert.rejects(low.call('embassy_register'), /level 10/);
  const p = await atEmbassy('Saltmonger');
  const st0 = await p.call('embassy_state');
  assert.equal(st0.merchant, false);
  assert.equal(st0.offers.length, 0);
  const g0 = await gold(p);
  await p.call('embassy_register');
  assert.equal(g0 - (await gold(p)), 2000);
  await assert.rejects(p.call('embassy_register'), /already/);
  const st = await p.call('embassy_state');
  assert.equal(st.rank, 1);
  assert.equal(Number(st.spread), 0.11);
  await sql(`update public.merchants set volume = 800000 where character_id = $1`, [p.heroId]);
  assert.equal((await p.call('embassy_state')).rank, 4);
  assert.equal(Number((await p.call('embassy_state')).spread), 0.08);
});

test('pack mounts: rank-locked, slow on roads, and a huge Resource Bag', async () => {
  const p = await atEmbassy('Drover');
  await assert.rejects(p.call('embassy_buy_mount', { p_id: 'pack_mule' }), /merchant of rank/);
  await p.call('embassy_register');
  await assert.rejects(p.call('embassy_buy_mount', { p_id: 'ox_cart' }), /no such pack beast/);   // off the shelf
  const [{ cap0 }] = await sql(`select public.res_cap($1) cap0`, [p.heroId]);
  const [{ sp0 }] = await sql(`select public.mount_speed($1)::float sp0`, [p.heroId]);
  await p.call('embassy_buy_mount', { p_id: 'pack_mule' });
  const [{ cap1, sp1, road }] = await sql(`select public.res_cap($1) cap1, public.mount_speed($1)::float sp1, public.mount_road_speed($1)::float road`, [p.heroId]);
  assert.equal(cap1 - cap0, 4000);
  assert.ok(sp0 >= 0 && Math.abs(sp1 - -0.15) < 1e-9, `${sp0} -> ${sp1}`);
  assert.ok(Math.abs(road - -0.15) < 1e-9);
  // A non-merchant cannot drive one handed to them.
  const q = await atEmbassy('Stablehand');
  const [{ id }] = await sql(`insert into public.inventory (character_id, item_id, equipped) values ($1, 'pack_mule', false) returning id`, [q.heroId]);
  await assert.rejects(q.call('equip_item', { p_inventory_id: id, p_slot: null }), /merchant of rank/);
});

test('a hauler is slowed: no Auto-Battle, no dungeons, less XP', async () => {
  const p = await atEmbassy('Hauler', { level: 20 });
  const res = await cargoRes();
  await sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, $2, 300)
             on conflict (character_id, resource_id) do update set qty = 300`, [p.heroId, res]);
  const [{ loaded }] = await sql(`select public.trade_loaded($1) loaded`, [p.heroId]);
  assert.equal(loaded, true);
  const [{ m }] = await sql(`select id m from public.monsters where kind = 'normal' order by level limit 1`);
  await assert.rejects(p.call('start_auto', { p_monster: m }), /hauling trade goods/);
  const [{ xp0 }] = await sql(`select xp xp0 from public.characters where id = $1`, [p.heroId]);
  await sql(`select public.give_xp($1, 100)`, [p.heroId]);
  const [{ xp1 }] = await sql(`select xp xp1 from public.characters where id = $1`, [p.heroId]);
  assert.equal(Number(xp1) - Number(xp0), 80);
  // A dungeon's way in.
  const [d] = await sql(`select p.a from_zone, p.b to_zone from public.zone_paths p join public.zones z on z.id = p.b
      where z.dungeon is not null and z.floor = 1 limit 1`);
  await sql(`update public.characters set location = $2, city_spot = null where id = $1`, [p.heroId, d.from_zone]);
  await assert.rejects(p.call('travel', { p_zone: d.to_zone }), /dungeon stair/);
  await sql(`update public.character_resources set qty = 150 where character_id = $1 and resource_id = $2`, [p.heroId, res]);
  const [{ ok }] = await sql(`select not public.trade_loaded($1) ok`, [p.heroId]);
  assert.equal(ok, true);
});

test('contracts: three a day, one at a time, delivered at the named post for more than it would sell for', async () => {
  const p = await atEmbassy('Factor', { level: 25 });
  await p.call('embassy_register');
  const st = await p.call('embassy_state');
  assert.equal(st.offers.length, 3);
  const o = st.offers[0];
  const k = await p.call('contract_take', { p_offer: o.offer });
  assert.equal(k.zone, o.zone);
  await assert.rejects(p.call('contract_take', { p_offer: st.offers[1].offer }), /Finish or give up/);
  // At the wrong post, then short, then right.
  const [{ other }] = await sql(`select zone other from public.trade_posts where zone <> $1 and size = 'village' limit 1`, [o.zone]);
  const dest = await sql(`select city from public.zones where id = $1`, [o.zone]);
  await sql(`update public.characters set location = $2, city_spot = null where id = $1`, [p.heroId, other]);
  await assert.rejects(p.call('contract_deliver'), /wanted at/);
  await sql(`update public.characters set location = $2 where id = $1`, [p.heroId, o.zone]);
  if (dest[0].city) await sql(`update public.characters set city_spot = $2 where id = $1`, [p.heroId, `${o.zone}_trade`]);
  await assert.rejects(p.call('contract_deliver'), /You carry 0/);
  await sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, $2, $3)
             on conflict (character_id, resource_id) do update set qty = $3`, [p.heroId, o.res, o.qty]);
  const sellFor = (await sql(`select bid from public.trade_quote($1, $2, $3, 0.11)`, [o.zone, o.res, o.qty]))[0].bid * o.qty;
  const g0 = await gold(p);
  const paid = Number(await p.call('contract_deliver'));
  assert.equal((await gold(p)) - g0, paid);
  assert.ok(paid > sellFor, `${paid} > ${sellFor}`);
  const [m] = await sql(`select volume, contracts from public.merchants where character_id = $1`, [p.heroId]);
  assert.equal(Number(m.volume), paid);
  assert.equal(m.contracts, 1);
  // Back at the Embassy: the delivered offer is marked taken, another can be taken.
  const [e] = await sql(`select id, city from public.city_spots where kind = 'embassy' order by id limit 1`);
  await sql(`update public.characters set location = $2 where id = $1`, [p.heroId, e.city]);
  await sql(`update public.characters set city_spot = $2 where id = $1`, [p.heroId, e.id]);
  const st2 = await p.call('embassy_state');
  assert.equal(st2.offers.find((x) => x.offer === o.offer).taken, true);
  await assert.rejects(p.call('contract_take', { p_offer: o.offer }), /no longer on offer/);
  await p.call('contract_take', { p_offer: st2.offers[1].offer });
  await p.call('contract_drop');
  assert.equal((await p.call('embassy_state')).contract, null);
});

test('a merchant trades at a narrower spread, and trading builds the rank', async () => {
  const [{ zone }] = await sql(`select tp.zone from public.trade_posts tp join public.zones z on z.id = tp.zone
      where tp.size = 'village' and z.min_level between 10 and 30 order by tp.zone limit 1`);
  const a = await atEmbassy('Plainfolk');
  const b = await atEmbassy('Leaguer');
  await b.call('embassy_register');
  await sql(`update public.merchants set volume = 4000000 where character_id = $1`, [b.heroId]);
  for (const p of [a, b]) await sql(`update public.characters set location = $2, city_spot = null where id = $1`, [p.heroId, zone]);
  const ga = (await a.call('trade_post')).goods.reduce((x, y) => (y.ask > x.ask ? y : x));
  const gb = (await b.call('trade_post')).goods.find((g) => g.id === ga.id);
  assert.ok(gb.ask <= ga.ask && gb.bid >= ga.bid, `${JSON.stringify(ga)} vs ${JSON.stringify(gb)}`);
  assert.ok(gb.ask < ga.ask || gb.bid > ga.bid, `${JSON.stringify(ga)} vs ${JSON.stringify(gb)}`);
  const paid = Number(await b.call('trade_buy', { p_res: gb.id, p_qty: 5 }));
  const [m] = await sql(`select volume from public.merchants where character_id = $1`, [b.heroId]);
  assert.equal(Number(m.volume), 4000000 + paid);
});
