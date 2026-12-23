// v0.21.4: three continents across the Open Sea (levels 41-70), their ports, ships with fares, gear of tiers 8-10.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql, playFight } from './helpers.mjs';

useDb();

test('three continents climb from 41 to 70, each with a free port and every land reachable from it', async () => {
  const rows = await sql(`
    select r.continent c, count(*)::int n, min(r.min_level) lo, max(r.min_level) hi,
           count(*) filter (where z.city)::int ports, bool_and(r.side is null) neutral
      from public.regions r left join public.zones z on z.region = r.id and z.city
     where r.continent is not null and r.continent not like 'isle\\_%' group by 1 order by 3`);
  assert.deepEqual(rows.map((r) => [r.c, r.lo, r.hi, r.ports, r.neutral]),
    [['varrowmere', 41, 50, 1, true], ['kharzul', 50, 60, 1, true], ['cradle', 60, 70, 1, true]]);
  assert.ok(rows.reduce((a, r) => a + r.n, 0) >= 230);
  const [{ lost }] = await sql(`
    with recursive reach(id) as (
      select 'aurelis_land'::text
      union select case when rr.a = reach.id then rr.b else rr.a end
        from public.region_roads rr join reach on reach.id in (rr.a, rr.b))
    select count(*)::int lost from public.regions r where r.continent is not null and r.continent not like 'isle\\_%' and r.id not in (select id from reach)`);
  assert.equal(lost, 0, 'every continent land can be reached from a capital');
  // Roads stay on their continent: only ships cross the sea.
  const [{ n }] = await sql(`select count(*)::int n from public.region_roads rr
      join public.regions a on a.id = rr.a join public.regions b on b.id = rr.b
     where rr.kind = 'road' and a.continent is distinct from b.continent`);
  assert.equal(n, 0);
  const spots = await sql(`select count(*)::int n from public.city_spots where city = 'last_wharf' and kind in ('auction', 'shop', 'trainer', 'master')`);
  assert.ok(spots[0].n > 20, 'the port has a capital\'s services');
});

test('the ship to Varrowmere costs its fare, and without the gold there is no passage', async () => {
  const p = await Player.create('Seafarer_Far');
  await sql(`update public.characters set level = 45, gold = 1000, side = 'sunreach' where id = $1`, [p.heroId]);
  await p.moveTo('aurelis');
  const [{ fare }] = await sql(`select fare from public.region_roads where kind = 'ship' and 'aurelis_land' in (a, b) and 'varrow_landing_land' in (a, b)`);
  assert.ok(fare > 0);
  assert.ok(await p.call('journey', { p_region: 'varrow_landing_land' }));
  assert.equal((await p.hero()).gold, 1000 - fare);
  const q = await Player.create('Seafarer_Poor');
  await sql(`update public.characters set level = 45, gold = 5, side = 'sunreach' where id = $1`, [q.heroId]);
  await q.moveTo('aurelis');
  await assert.rejects(q.call('journey', { p_region: 'varrow_landing_land' }), (e) => e.details?.includes('e_ship_fare'));
  assert.equal((await q.hero()).gold, 5);
});

test('outside the ports anyone may attack anyone', async () => {
  const [{ place }] = await sql(`select r.entry place from public.regions r where r.continent = 'cradle' and r.id like 'cl\\_%' order by r.id limit 1`);
  const [{ a, b }] = await sql(`select public.pvp_area($1) a, public.pvp_area('last_wharf') b`, [place]);
  assert.equal(a, 'open');
  assert.equal(b, 'none');
});

test('gear of the lands beyond level 40 is sold, crafted from the new materials and stronger than tier 7', async () => {
  const items = await sql(`select id, min_level, atk, prof_level from public.item_templates where id in ('shop_slash1_7', 'shop_slash1_8', 'shop_slash1_9', 'shop_slash1_10') order by min_level`);
  assert.deepEqual(items.map((i) => i.min_level), [30, 40, 50, 60]);
  for (let i = 1; i < items.length; i++) assert.ok(items[i].atk > items[i - 1].atk, items[i].id);
  assert.deepEqual(items.map((i) => i.prof_level), (await sql(`select public.prof_need(g) n from unnest(array[7, 9, 11, 13]) g`)).map((r) => r.n));
  const [{ n }] = await sql(`select count(*)::int n from public.item_templates where id ~ '_(8|9|10)$' and slot <> 'tool'`);
  assert.ok(n >= 170, `${n} pieces`);
  const bad = await sql(`select r.id from public.recipes r, jsonb_object_keys(r.inputs) k
     where r.tier >= 8 and not exists (select 1 from public.resources x where x.id = k)`);
  assert.deepEqual(bad, []);
  const [{ k }] = await sql(`select inputs ? 'ingot_10' k from public.recipes where out_id = 'shop_slash1_10'`);
  assert.ok(k);
  const [{ s }] = await sql(`select count(*)::int s from public.shop_stock where item_id = 'shop_heavy_chest_9'`);
  assert.equal(s, 1);
  const [{ cap7, cap18 }] = await sql(`select public.gather_xp_cap(7) cap7, public.gather_xp_cap(18) cap18`);
  assert.deepEqual([cap7, cap18], [70, 100]);
  const tiers = await sql(`select distinct z.gather_tier t from public.zones z join public.regions r on r.id = z.region
     where r.continent is not null and r.continent not like 'isle\\_%' and z.gather is not null order by 1`);
  assert.deepEqual(tiers.map((r) => r.t), [9, 10, 11, 12, 13, 14, 15]);
});

test('a level 70 hero can hunt on the Briar Cradle and the monster drops its own piece', async () => {
  const [m] = await sql(`select m.id, m.zone_id, m.level from public.monsters m join public.zones z on z.id = m.zone_id
     join public.regions r on r.id = z.region where r.continent = 'cradle' and m.kind = 'normal' and z.dungeon is null order by m.level desc, m.id limit 1`);
  assert.ok(m.level >= 68);
  const p = await Player.create('Thornwalker');
  await sql(`update public.characters set level = 70 where id = $1`, [p.heroId]);
  await p.moveTo(m.zone_id);
  await sql(`update public.zone_loot set chance = 0.000001 where zone_id = $1`, [m.zone_id]);
  await sql(`update public.monster_loot set chance = 1 where monster_id = $1 and chance is not null`, [m.id]);
  await sql(`update public.monsters set hp = 5, atk = 1 where id = $1`, [m.id]); // the drop is under test, not the balance
  await p.call('start_fight', { p_monster: m.id });
  const { battle } = await playFight(p);
  assert.equal(battle.status, 'won');
  const got = await sql(`select i.item_id, t.min_level from public.inventory i join public.item_templates t on t.id = i.item_id
     where i.character_id = $1 and i.item_id = $2`, [p.heroId, `sig_${m.id}`]);
  assert.equal(got.length, 1);
  assert.ok(got[0].min_level >= 68);
});
