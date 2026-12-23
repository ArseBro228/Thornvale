// v0.36.6: the wide sea. Seven groups of islands (levels 20-70) that no ferry reaches, and a port city on the coast of each kingdom.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const PORTS = { kaldhavn: 'kaldmark', bellquay: 'duskmere', lionhaven: 'sunreach', cindermouth: 'varnholt', mosshithe: 'sylvarran', bannerhaven: 'valdremar' };
const ISLE = `r.continent like 'isle\\_%'`;
const n = async (q, params) => (await sql(q, params))[0].n;

test('seven groups of islands, 53 lands, each group in its own ten levels', async () => {
  const rows = await sql(`select r.continent g, count(*)::int lands, min(r.min_level) lo, max(r.min_level) hi, bool_and(r.side is null and r.open and r.contestable) free
                            from public.regions r where ${ISLE} group by 1 order by 3, 1`);
  assert.deepEqual(rows.map((r) => [r.g, r.lo, r.hi]), [['isle_candle', 20, 30], ['isle_cutpurse', 28, 38], ['isle_parrot', 32, 42], ['isle_steps', 42, 52],
    ['isle_salt', 45, 55], ['isle_floes', 55, 65], ['isle_teeth', 60, 70]]);
  assert.equal(rows.reduce((a, r) => a + r.lands, 0), 53);
  assert.ok(rows.every((r) => r.free), 'they belong to nobody, and a guild may take them');
});

test('an island has a hunting place with three monsters, its lord, a garrison, a mine, a wood or herbs and water', async () => {
  const rows = await sql(`
    select r.id,
           (select count(*)::int from public.monsters m where m.zone_id = r.entry and m.kind = 'normal') normal,
           (select count(*)::int from public.monsters m join public.zones z on z.id = m.zone_id where z.region = r.id and m.kind = 'boss') bosses,
           (select array_agg(distinct z.gather order by z.gather) from public.zones z where z.region = r.id and z.gather is not null) gather,
           (select count(*)::int from public.zones z where z.region = r.id and z.id <> r.entry
              and not exists (select 1 from public.zone_paths p where (p.a = r.entry and p.b = z.id) or (p.b = r.entry and p.a = z.id))) cut_off,
           (select count(*)::int from public.zones z where z.region = r.id and not exists (select 1 from public.place_spots s where s.key = z.id)) no_spot,
           r.hearth, r.gloom, (select q.continent from public.zones z join public.regions q on q.id = z.region where z.id = r.hearth) hearth_in, r.continent
      from public.regions r where ${ISLE}`);
  for (const r of rows) {
    assert.ok(r.normal >= 3, `${r.id}: ${r.normal} monsters`);
    assert.ok(r.bosses >= 1, `${r.id}: a lord`);
    assert.equal(r.gather.length, 3, `${r.id}: ${r.gather}`);
    assert.ok(r.gather.includes('mine') && r.gather.includes('water'), r.id);
    assert.equal(r.cut_off, 0, `${r.id}: every place can be walked to`);
    assert.equal(r.no_spot, 0, `${r.id}: every place has its spot on the map`);
    assert.equal(r.hearth_in, r.continent, `${r.id}: its hearth is in its own group`);
    assert.ok(r.gloom >= 1 && r.gloom <= 6, r.id);
  }
  // the monsters are as strong as others of their level, and every one drops something of its own
  const odd = await sql(`
    with typical as (select level, kind, percentile_cont(0.5) within group (order by hp) hp from public.monsters where zone_id not like 'ip\\_%' and zone_id not like 'wp\\_%' group by 1, 2 having count(*) >= 4)
    select m.id, m.hp, t.hp usual from public.monsters m join public.zones z on z.id = m.zone_id join public.regions r on r.id = z.region join typical t on t.level = m.level and t.kind = m.kind
     where ${ISLE} and (m.hp > t.hp * 1.6 or m.hp < t.hp * 0.55)`);
  assert.deepEqual(odd, []);
  assert.equal(await n(`select count(*)::int n from public.monsters m join public.zones z on z.id = m.zone_id join public.regions r on r.id = z.region
                         where ${ISLE} and m.kind = 'normal' and not exists (select 1 from public.monster_loot l where l.monster_id = m.id and l.item_id = 'sig_' || m.id)`), 0);
});

test('no road and no ferry leads to an island, and nothing sends a hero there', async () => {
  assert.equal(await n(`select count(*)::int n from public.region_roads x join public.regions a on a.id = x.a join public.regions b on b.id = x.b
     where (a.continent like 'isle\\_%' or b.continent like 'isle\\_%') and (a.continent is distinct from b.continent or x.kind <> 'road')`), 0);
  const p = await Player.create('Landlubber');
  await sql(`update public.characters set level = 45, gold = 100000, side = 'sunreach' where id = $1`, [p.heroId]);
  await p.moveTo('aurelis');
  const [{ id }] = await sql(`select id from public.regions r where ${ISLE} order by min_level, id limit 1`);
  await assert.rejects(p.call('journey', { p_region: id }));
  // the bounty boards, the trade news and the carts of the merchants know only places that can be reached
  const [{ board }] = await sql(`select id board from public.city_spots where city = 'aurelis' and kind = 'quests' and npc = 'board'`);
  await sql(`update public.characters set city_spot = $2 where id = $1`, [p.heroId, board]);
  await sql(`delete from public.trade_events where true`);
  for (let i = 0; i < 25; i++) await sql(`select public.trade_spawn(1, true)`);
  assert.equal(await n(`select count(*)::int n from public.trade_events e where e::text like '%il\\_%'`), 0);
});

test('six port cities, one in each kingdom, with everything Varrow Landing has', async () => {
  const rows = await sql(`
    select z.id, r.side, r.entry, z.min_level, coalesce((select array_agg(distinct s.kind || coalesce(':' || s.station, '') order by s.kind || coalesce(':' || s.station, '')) from public.city_spots s where s.city = z.id), '{}') spots,
           exists (select 1 from public.zone_paths p where (p.a = r.entry and p.b = z.id) or (p.b = r.entry and p.a = z.id)) path,
           public.pvp_area(z.id) pvp, (select g.site from public.zones g where g.id = 'g_water_' || z.id) wharf
      from public.zones z join public.regions r on r.id = z.region where z.id = any($1)`, [Object.keys(PORTS)]);
  assert.deepEqual(Object.fromEntries(rows.map((r) => [r.id, r.side])), PORTS);
  const [{ spots }] = await sql(`select array_agg(distinct s.kind || coalesce(':' || s.station, '') order by s.kind || coalesce(':' || s.station, '')) spots from public.city_spots s where s.city = 'varrow_landing'`);
  for (const r of rows) {
    assert.deepEqual(r.spots, spots, r.id);
    assert.ok(r.path && r.entry !== r.id, `${r.id}: a walk from the hunting place of its land`);
    assert.equal(r.pvp, 'none', r.id);
    assert.equal(r.wharf, 'safe', r.id);
  }
  // the old cities are where they were
  assert.equal(await n(`select count(*)::int n from public.zones z join public.regions r on r.id = z.region where z.city and z.settlement is null and r.entry = z.id`), 25);
});

test('a hero walks from the land into the port and trades at its Embassy', async () => {
  const p = await Player.create('Quaywalker');
  await sql(`update public.characters set level = 35, gold = 50000, side = 'sunreach' where id = $1`, [p.heroId]);
  await p.moveTo('kp_goldshard');
  await p.call('travel', { p_zone: 'lionhaven' });
  await sql(`update public.characters set action_ends_at = now() - interval '1 second' where id = $1`, [p.heroId]);
  await p.call('sync');
  assert.equal((await p.hero()).location, 'lionhaven');
  await sql(`update public.characters set city_spot = 'lionhaven_embassy' where id = $1`, [p.heroId]);
  await p.call('embassy_register');
  assert.equal((await p.call('embassy_state')).merchant, true);
  // with every city in it, a merchant's contracts still go only where a cart can go
  await sql(`update public.characters set level = 45 where id = $1`, [p.heroId]);
  const st = await p.call('embassy_state');
  assert.ok(st.offers.length > 0);
  assert.ok(!JSON.stringify(st.offers).includes('v_il_'), 'no cart goes to an island');
});
