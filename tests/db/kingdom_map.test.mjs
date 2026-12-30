// v0.20.3: the round world. Kingdom capitals and towns are full cities, every land is reachable, ships sail from Hearthmoor.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

test('every kingdom has a capital, two towns and (all but one) a port with full services', async () => {
  const rows = await sql(`
    select s.id, count(distinct z.id)::int cities,
           bool_and(exists (select 1 from public.city_spots c where c.city = z.id and c.kind = 'auction')) auction,
           bool_and(exists (select 1 from public.city_spots c where c.city = z.id and c.station = 'alchemy')) alchemy,
           bool_and(exists (select 1 from public.city_spots c where c.city = z.id and c.kind = 'quests' and c.npc = 'board')) board,
           bool_and(not exists (select 1 from public.city_spots c where c.city = z.id and c.kind = 'quests' and c.npc is distinct from 'steward' and c.npc is distinct from 'board')) no_errands
      from public.sides s
      join public.regions r on r.side = s.id
      join public.zones z on z.region = r.id and z.city
     group by s.id`);
  assert.equal(rows.length, 7);
  for (const r of rows) {
    assert.ok(r.cities === 3 || r.cities === 4, `${r.id} cities`);
    assert.ok(r.auction && r.alchemy && r.board && r.no_errands, r.id);
  }
});

test('every open land can be reached from Hearthmoor, and the isle only by ship', async () => {
  const [{ lost }] = await sql(`
    with recursive reach(id) as (
      select 'hearthmoor_vale'::text
      union select case when rr.a = reach.id then rr.b else rr.a end
        from public.region_roads rr join reach on reach.id in (rr.a, rr.b))
    select count(*)::int lost from public.regions r where r.open and not r.water and not public.isle_land(r.id) and r.id not in (select id from reach)`);
  assert.equal(lost, 0);
  const isle = ['hearthmoor_vale', 'hollin_farm', 'quarry_road', 'millbrook', 'eastmarch', 'gull_meadows', 'driftwood_shore', 'cloudberry_moor', 'beacon_hill'];
  const [{ n }] = await sql(`select count(*)::int n from public.region_roads where kind = 'road'
     and ((a = any($1) and not b = any($1)) or (b = any($1) and not a = any($1)))`, [isle]);
  assert.equal(n, 0, 'no road leaves the isle');
  const ships = await sql(`select b from public.region_roads where kind = 'ship' and 'hearthmoor_vale' in (a, b) order by b`);
  assert.equal(ships.length, 7);
});

test('a hero sails from Hearthmoor to a capital and can list at its auction house', async () => {
  const p = await Player.create('Seafarer');
  await sql(`update public.characters set level = 10, gold = 10000 where id = $1`, [p.heroId]);
  await p.moveTo('hearthmoor');
  // v0.21.5: the sea lanes are the Harbourmaster's: the ship sails when you choose your banner at the harbour.
  await assert.rejects(p.call('journey', { p_region: 'skarnhold_land' }), /Harbourmaster/);
  await sql(`update public.characters set city_spot = 'hm_harbour' where id = $1`, [p.heroId]);
  await p.call('choose_side', { p_side: 'kaldmark' });
  assert.equal((await p.hero()).location, 'skarnhold');
  await sql(`update public.characters set city_spot = 'skarnhold_market', action = null where id = $1`, [p.heroId]);
  const [{ id }] = await sql(`insert into public.inventory (character_id, item_id) values ($1, 'pale_cleaver') returning id`, [p.heroId]);
  assert.ok(await p.call('auction_list', { p_inventory_id: id, p_price: 500 }));
});
