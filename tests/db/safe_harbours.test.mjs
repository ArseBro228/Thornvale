// v0.40.5 "Safe Harbours": nobody is left at sea, in a far port, or on a road that cannot go on.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, GameError, sql } from './helpers.mjs';

useDb();

const code = (e) => { assert.ok(e instanceof GameError, String(e)); return JSON.parse(e.details ?? '{}').k; };
const fails = (promise, k) => assert.rejects(promise, (e) => { assert.equal(code(e), k, e.message); return true; });
const one = async (q, p) => (await sql(q, p))[0];
const PARTS = (n) => ({ plank: `plank_${n}`, ingot: 'ingot_1', leather: 'leather_1', cutgem: 'cutgem_1', herb: 'herb_1' });
const FAR = ['ribharbour', 'wickhaven', 'brink'];
const lastLog = async (p) => (await one(`select body from public.adventure_log where character_id = $1 order by id desc limit 1`, [p.heroId])).body;
const still = () => sql(`create or replace function public.sea_sight(p_water int, t timestamptz, p_wreck numeric default 0) returns text language sql stable as $$ select null::text $$`);

const open = async (kind = 1) => (await one(`select id from public.sea_waters where kind = $1 and cardinality(shore) = 0 order by id limit 1`, [kind])).id;

async function hero(name, { gold = 100000, level = 30, at = 'mosshithe' } = {}) {
  const p = await Player.create(name);
  await p.moveTo('mosshithe');
  await sql(`update public.characters set gold = $2, level = $3, location = $4, city_spot = null, seen_at = now() where id = $1`, [p.heroId, gold, level, at]);
  return p;
}
async function captain(name, { hull = 'skiff', n = 1, water = null, city = 'mosshithe', hp = 1, level = 30, gold } = {}) {
  const p = await hero(name, { level, gold });
  p.ship = Number((await one(`insert into public.ships (owner_id, name, hull, build, parts, state, city, water, hp, sailors, rations, open_to)
    select $1, $2, $3, 'even', $4::jsonb, $5, $6, $7, (sp ->> 'hp')::numeric * $8::numeric, (sp ->> 'sailors')::int, 100, 'all' from public.ship_spec($3, 'even', $4::jsonb) sp returning id`,
  [p.heroId, `The ${name}`, hull, JSON.stringify(PARTS(n)), water ? 'anchored' : 'docked', water ? null : city, water, hp])).id);
  if (water) await aboard(p, p, water); else await harbour(p, city);
  return p;
}
async function aboard(p, cap, water) {
  await sql(`update public.characters set location = 'sea_' || $2::int, city_spot = null, action = null where id = $1`, [p.heroId, water]);
  await sql(`insert into public.ship_aboard (character_id, ship_id) values ($1, $2) on conflict (character_id) do update set ship_id = excluded.ship_id`, [p.heroId, cap.ship]);
}
async function harbour(p, city) {
  await sql(`update public.characters set location = $2, action = null, action_zone = null, action_started_at = null, action_ends_at = null where id = $1`, [p.heroId, city]);
  await sql(`update public.characters set city_spot = $2 where id = $1`, [p.heroId, `${city}_harbour`]);
}
const state = (p) => p.call('ship_state');
const ship = (p) => one(`select * from public.ships where id = $1`, [p.ship]);
const goods = async (p) => (await one(`select coalesce(sum(qty), 0)::int n from public.ship_goods where ship_id = $1`, [p.ship])).n;
/** The road is behind the hero. */
const arrive = async (p) => {
  await sql(`update public.characters set action_started_at = now() - interval '9 hours', action_ends_at = now() - interval '1 minute', road_ambush_at = null, road_ambush_monster = null where id = $1`, [p.heroId]);
  await p.call('sync');
};
const noAmbush = () => sql(`create or replace function public.ambush_pick_at(cid uuid, z text, hp_frac numeric, t timestamptz) returns text language sql as $$ select null::text $$`);
/** A land one road before Varrow Landing whose hero needs no writ for the way there. */
const before = async () => (await one(`select case when a = 'varrow_landing_land' then b else a end r from public.region_roads where 'varrow_landing_land' in (a, b) and kind = 'road' order by 1 limit 1`)).r;
const entry = async (r) => (await one(`select entry from public.regions where id = $1`, [r])).entry;

// ---- the planned road ----
test('a planned road counts the ship passages before it begins', async () => {
  const p = await hero('Reckona', { gold: 500, at: await entry(await before()) });
  await fails(p.call('plan_route', { p_regions: ['varrow_landing_land', 'dustwater_land'] }), 'e_route_cost');
  assert.equal((await p.hero()).action, null);
  await sql(`update public.characters set gold = 1200 where id = $1`, [p.heroId]);
  await p.call('plan_route', { p_regions: ['varrow_landing_land', 'dustwater_land'] });
  assert.deepEqual([(await p.hero()).action, (await p.hero()).route], ['travel', ['dustwater_land']]);
});

test('gold spent on the way: the hero arrives, stays there and reads why; with enough gold the way goes on', async () => {
  await noAmbush();
  const at = await entry(await before()), p = await hero('Spendara', { gold: 1500, at });
  await p.call('plan_route', { p_regions: ['varrow_landing_land', 'dustwater_land'] });
  await sql(`update public.characters set gold = 300 where id = $1`, [p.heroId]);
  await arrive(p);
  let h = await p.hero();
  assert.deepEqual([h.location, h.action, h.route, Number(h.gold)], ['varrow_landing', null, [], 300]);
  assert.match(await lastLog(p), /^Your route ends at Varrow Landing: the way on to Dustwater costs 1200 gold/);
  await p.call('sync');
  await sql(`update public.characters set location = $2, city_spot = null, gold = 1500 where id = $1`, [p.heroId, at]);
  await p.call('plan_route', { p_regions: ['varrow_landing_land', 'dustwater_land'] });
  await arrive(p);
  h = await p.hero();
  assert.deepEqual([h.location, h.action, h.action_zone, Number(h.gold)], ['varrow_landing', 'travel', 'dustwater', 300]);
});

test('passage and border writ together have to be in the purse', async () => {
  const cap = 'aurelis_land', p = await hero('Writara', { gold: 0, level: 10, at: 'varrow_landing' });
  const cost = Number((await one(`select public.leg_cost($1, $2) n`, [p.heroId, cap])).n);
  assert.equal(cost, 400 + 1000);
  for (const [gold, ok] of [[400, false], [1000, false], [1399, false], [1400, true]]) {
    await sql(`update public.characters set gold = $2 where id = $1`, [p.heroId, gold]);
    assert.equal((await one(`select public.leg_ok($1, $2) ok`, [p.heroId, cap])).ok, ok, `${gold} gold`);
  }
});

test('whatever stops the next road, the hero arrives; only what can be tried again is passed on', async () => {
  await noAmbush();
  const src = (await one(`select pg_get_functiondef('public.journey_leg(uuid, text, timestamptz)'::regprocedure) d`)).d;
  const stub = (state) => sql(`create or replace function public.journey_leg(cid uuid, p_region text, p_at timestamptz) returns timestamptz language plpgsql security definer set search_path = public as $$
    begin update public.characters set gold = 1 where id = cid; raise exception 'stopped' using errcode = '${state}'; end $$`);
  await sql(`create function public.next_state(cid uuid) returns text language plpgsql as $$ begin perform public.route_next(cid, now()); return 'done'; exception when others then return sqlstate; end $$`);
  try {
    for (const st of ['P0001', '22003', '23514']) {
      const p = await hero(`Halt${st.toLowerCase().replace(/\d/g, (d) => 'abcdefghij'[d])}`, { at: await entry(await before()) });
      await sql(src); await p.call('plan_route', { p_regions: ['varrow_landing_land', 'dustwater_land'] });
      await stub(st); await arrive(p);
      const h = await p.hero();
      assert.deepEqual([h.location, h.action, h.route, Number(h.gold)], ['varrow_landing', null, [], 100000], st);
      assert.match(await lastLog(p), /is closed to you for now/);
    }
    for (const st of ['40001', '40P01', '55P03']) {
      const p = await hero(`Again${st.toLowerCase().replace(/\d/g, (d) => 'abcdefghij'[d])}`, { at: await entry(await before()) });
      await sql(src); await p.call('plan_route', { p_regions: ['varrow_landing_land', 'dustwater_land'] });
      await stub(st);
      assert.equal((await one(`select public.next_state($1) s`, [p.heroId])).s, st);
      await sql(src); await arrive(p);
      assert.equal((await p.hero()).action_zone, 'dustwater', 'the next try goes on');
    }
  } finally { await sql(src); }
});

// ---- the port that takes a hero in ----
test('the port for a hero lies on a home continent, wherever the hero is; a ship is only left in a far port that it can leave', async () => {
  assert.equal((await one(`select count(*)::int n from public.sea_waters w where public.tow_port(w.x, w.y) = any($1)`, [FAR])).n, 0);
  for (const kind of [1, 2, 3, 4]) {
    const bad = await sql(`select distinct p.city from public.sea_waters w join public.sea_ports p on p.city = public.tow_port(w.x, w.y, $1)
      where not exists (select 1 from public.sea_waters q where p.region = any(q.shore) and q.kind <= $1)`, [kind]);
    assert.deepEqual(bad, [], `a ship for water of kind ${kind}`);
  }
  const all = await sql(`select distinct public.tow_port(w.x, w.y, 4) city from public.sea_waters w`);
  for (const c of FAR) assert.ok(all.some((r) => r.city === c), `${c} still takes strong ships in`);
});

test('beaten in home waters near a far land: a skiff comes to a home port and can sail again', async () => {
  await still();
  for (const city of FAR) {
    const w = (await one(`select w.id from public.sea_waters w where w.kind = 1 and $1 = (select p.city from public.sea_ports p join public.regions r on r.id = p.region order by power(r.x - w.x, 2) + power(r.y - w.y, 2) limit 1) order by w.id limit 1`, [city])).id;
    const p = await captain(`Tow${city}`.slice(0, 12), { water: w, level: 14 });
    await sql(`select public.ship_towed($1, now(), 'battle')`, [p.ship]);
    const s = await ship(p);
    assert.ok(!FAR.includes(s.city), `${s.city} from water ${w}`);
    assert.equal((await p.hero()).location, s.city);
    const out = (await one(`select w.id from public.sea_ports p join public.sea_waters w on p.region = any(w.shore) where p.city = $1 and w.kind = 1 order by w.id limit 1`, [s.city])).id;
    await p.call('ship_sail', { p_ship: p.ship, p_route: [out] });
  }
});

test('a captain who leaves the game: guests come to a home port', async () => {
  await still();
  const w = (await one(`select id from public.sea_waters where kind = 4 order by id limit 1`)).id;
  const p = await captain('Farewella', { water: w }), g = await hero('Leftbehinda');
  await aboard(g, p, w);
  await sql(`select public.hero_leaves($1)`, [p.heroId]);
  const h = await g.hero();
  assert.ok((await one(`select 1 ok from public.sea_ports where city = $1`, [h.location]))?.ok && !FAR.includes(h.location), h.location);
});

// ---- the passage home ----
test('from every far port, far land and isle there is a way to a home port, never to where the hero stands', async () => {
  const p = await hero('Homewarda', { level: 30, gold: 5000 });
  const lands = await sql(`select r.id, r.entry, public.far_land(r.id) far from public.regions r where r.open and r.entry is not null and public.isle_land(r.id)`);
  assert.ok(lands.length > 100);
  for (const l of lands.filter((x, i) => FAR.includes(x.entry) || i % 9 === 0 || /candle|cutpurse/.test(x.id))) {
    await sql(`update public.characters set location = $2, city_spot = null where id = $1`, [p.heroId, l.entry]);
    const s = (await state(p)).stranded;
    assert.ok(s && !FAR.includes(s.city) && s.city !== l.entry, `${l.id}: ${s?.city}`);
    assert.deepEqual([s.far, s.gold, s.secs], l.far ? [true, 1200, 5400] : [false, 600, 2700], l.id);
  }
  await harbour(p, 'mosshithe');
  assert.equal((await state(p)).stranded, null, 'at home nobody has to come');
});

test('the passage home from Brink: 90 minutes, and an almost empty purse is enough', async () => {
  const p = await hero('Pursea', { level: 14, gold: 7 });
  await harbour(p, 'brink');
  const s = (await state(p)).stranded;
  await p.call('sea_rescue');
  let h = await p.hero();
  assert.deepEqual([h.action, h.action_zone, Number(h.gold)], ['travel', s.city, 0]);
  assert.equal(Math.round((new Date(h.action_ends_at) - new Date(h.action_started_at)) / 60000), 90);
  assert.match(await lastLog(p), /^A pilot takes you aboard for the long way home, to .+, for 7 gold\.$/);
  await arrive(p);
  h = await p.hero();
  assert.deepEqual([h.location, h.action], [s.city, null]);
});

test('a boat that is sent back returns its gold, once and only for that journey', async () => {
  const z = (await one(`select r.entry from public.regions r where r.continent = 'isle_salt' order by r.id limit 1`)).entry;
  const p = await hero('Turnbacka', { gold: 5000, at: z });
  await p.call('sea_rescue');
  assert.equal(Number((await p.hero()).gold), 4400);
  await p.call('cancel_travel');
  assert.deepEqual([(await p.hero()).location, Number((await p.hero()).gold)], [z, 5000]);
  assert.equal(await lastLog(p), 'The boat turns back, and you get your 600 gold again.');
  await p.call('cancel_travel');
  assert.equal(Number((await p.hero()).gold), 5000);
  // A boat that has arrived keeps its gold, whatever the hero turns back from later.
  await p.call('sea_rescue'); await arrive(p);
  await sql(`update public.characters set action = 'travel', action_zone = $2, action_started_at = now() + interval '1 second', action_ends_at = now() + interval '1 hour' where id = $1`, [p.heroId, z]);
  await p.call('cancel_travel');
  assert.equal(Number((await p.hero()).gold), 4400);
});

// ---- the tow ----
test('a hull that no longer sails is towed when the captain asks, at the price of a defeat', async () => {
  await still();
  const w = await open(1), p = await captain('Leakya', { water: w, hp: 0.06 }), g = await hero('Bailera');
  await aboard(g, p, w);
  await sql(`insert into public.ship_goods values ($1, 'plank_1', 100)`, [p.ship]);
  const [n] = (await one(`select near from public.sea_waters where id = $1`, [w])).near;
  await fails(p.call('ship_sail', { p_ship: p.ship, p_route: [n] }), 'e_ship_wreck');
  const t = (await state(p)).ships[0].tow;
  assert.deepEqual([t.city, Number(t.part)], [(await one(`select public.tow_port(x, y, 1) c from public.sea_waters where id = $1`, [w])).c, 0.25]);
  await fails(g.call('ship_tow', { p_ship: p.ship }), 'e_ship_not_yours');
  assert.deepEqual(await p.call('ship_tow', { p_ship: p.ship }), { city: t.city, gone: 25 });
  const s = await ship(p);
  assert.deepEqual([s.state, s.city, await goods(p), s.rations], ['docked', t.city, 75, 0]);
  for (const x of [p, g]) assert.deepEqual([(await x.hero()).location, (await x.hero()).city_spot], [t.city, `${t.city}_harbour`]);
  await fails(p.call('ship_tow', { p_ship: p.ship }), 'e_ship_go_aboard');
});

test('a ship that can still sail is not towed', async () => {
  await still();
  const p = await captain('Soundhulla', { water: await open(1), hp: 0.5 });
  assert.equal((await state(p)).ships[0].tow, undefined);
  await fails(p.call('ship_tow', { p_ship: p.ship }), 'e_ship_no_tow');
});

// ---- aboard ----
test('a guest in open water can be fetched while the captain is away', async () => {
  await still();
  const w = await open(1), p = await captain('Absenta', { water: w }), g = await hero('Waitinga', { gold: 5000 });
  await aboard(g, p, w);
  assert.equal((await state(p)).stranded, null, 'the captain has a ship');
  const s = (await state(g)).stranded;
  assert.deepEqual([s.gold, s.far, FAR.includes(s.city)], [600, false, false]);
  await g.call('sea_rescue');
  assert.equal((await one(`select count(*)::int n from public.ship_aboard where character_id = $1`, [g.heroId])).n, 0);
});

test('the hold stays shut during a battle', async () => {
  await still();
  const p = await captain('Holdfasta', { water: await open(1), hull: 'cutter' });
  await sql(`insert into public.ship_goods values ($1, 'plank_1', 100)`, [p.ship]);
  await sql(`insert into public.character_resources values ($1, 'plank_2', 50) on conflict (character_id, resource_id) do update set qty = 50`, [p.heroId]);
  await sql(`select public.sea_begin($1, 'corsair_sloop', 12, 'Captain Test', now(), true)`, [p.ship]);
  await fails(p.call('ship_unload', { p_ship: p.ship, p_goods: { plank_1: 100 } }), 'e_ship_hold_shut');
  await fails(p.call('ship_load', { p_ship: p.ship, p_goods: { plank_2: 50 } }), 'e_ship_hold_shut');
  assert.equal(await goods(p), 100);
});

test('a guest who has been away for a day does not hold the ship back, and comes to the port with it', async () => {
  await still();
  const w = await open(1), p = await captain('Fetchera', { water: w }), g = await hero('Sleepera');
  await aboard(g, p, w); await harbour(p, 'mosshithe');
  assert.equal((await state(p)).ships[0].held, true);
  await fails(p.call('ship_fetch', { p_ship: p.ship }), 'e_ship_aboard');
  await sql(`update public.characters set seen_at = now() - interval '25 hours' where id = $1`, [g.heroId]);
  assert.equal((await state(p)).ships[0].held, false);
  await p.call('ship_fetch', { p_ship: p.ship });
  assert.deepEqual([(await ship(p)).state, (await ship(p)).city], ['coming', 'mosshithe']);
  const h = await g.hero();
  assert.deepEqual([h.location, h.city_spot, h.action], ['mosshithe', 'mosshithe_harbour', null]);
  assert.match(await lastLog(g), /^While you slept, a pilot brought The Fetchera and you to Mosshithe\.$/);
});

test('those aboard hear who comes and who goes', async () => {
  await still();
  const src = (await one(`select pg_get_functiondef('public.poke(uuid, text)'::regprocedure) d`)).d;
  await sql(`create table if not exists public.poked (who uuid)`);
  await sql(`create or replace function public.poke(p_char uuid, p_what text) returns void language plpgsql security definer set search_path = public as $$ begin insert into public.poked values (p_char); end $$`);
  try {
    const beach = await one(`select w.id, w.shore[1] land from public.sea_waters w join public.regions r on r.id = w.shore[1] where w.kind = 1 and cardinality(w.shore) = 1 and r.open and r.side is null and r.entry is not null order by w.id limit 1`);
    const p = await captain('Seesalla', { water: beach.id }), g = await hero('Comesandgoa');
    await aboard(g, p, beach.id);
    const heard = async (x) => { const n = (await one(`select count(*)::int n from public.poked where who = $1`, [x.heroId])).n; await sql(`delete from public.poked where who is not null`); return n; };
    await sql(`delete from public.poked where who is not null`);
    await p.call('ship_ashore', { p_region: beach.land }); assert.equal(await heard(g), 1, 'the captain goes ashore');
    await p.call('ship_board', { p_ship: p.ship }); assert.equal(await heard(g), 1, 'the captain comes back');
    await g.call('ship_ashore', { p_region: beach.land }); assert.equal(await heard(p), 1, 'the guest goes ashore');
  } finally { await sql(src); await sql(`drop table public.poked`); }
});

test('helpers are closed to players', async () => {
  const open = await sql(`select p.proname from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('ship_fare', 'leg_cost', 'route_next', 'far_land', 'tow_port', 'ship_tow_part', 'hero_to_harbour', 'sea_passage', 'ship_held')
    and has_function_privilege('authenticated', p.oid, 'execute')`);
  assert.deepEqual(open, []);
  assert.equal((await one(`select has_table_privilege('authenticated', 'public.sea_fares', 'select') y`)).y, false);
});
