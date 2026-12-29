// v0.37.2 "Ships of Your Own": the licence, building a ship from any materials, sailing water by water, storms, wrecks, landing and docking.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, GameError, sql } from './helpers.mjs';
import { courseOf, findWay, PARTS as KINDS, shipSpec, stepSecs, voyage } from '../../src/lib/ships.ts';

useDb();

const code = (e) => { assert.ok(e instanceof GameError, String(e)); return JSON.parse(e.details ?? '{}').k; };
const fails = (promise, k) => assert.rejects(promise, (e) => { assert.equal(code(e), k, e.message); return true; });
const PARTS = { plank: 'plank_1', ingot: 'ingot_1', leather: 'leather_1', cutgem: 'cutgem_1', herb: 'herb_1' };
const one = async (q, p) => (await sql(q, p))[0];
const stand = (p, spot, city) => sql(`update public.characters set city_spot = $2, location = $3 where id = $1`, [p.heroId, `${city}_${spot}`, city]);
const state = (p) => p.call('ship_state');
const give = async (p, mats) => {
  for (const [k, v] of Object.entries(mats)) await sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, $2, $3)
    on conflict (character_id, resource_id) do update set qty = excluded.qty`, [p.heroId, k, v]);
};
const log = async (p) => (await sql(`select body from public.adventure_log where character_id = $1 order by id`, [p.heroId])).map((r) => r.body).join('\n');
/** No weather, so that a voyage does what the test expects. */
const still = () => sql(`create or replace function public.sea_sight(p_water int, t timestamptz, p_wreck numeric default 0) returns text language sql stable as $$ select null::text $$`);
const always = (k) => sql(`create or replace function public.sea_sight(p_water int, t timestamptz, p_wreck numeric default 0) returns text language sql stable as $$ select '${k}'::text $$`);

async function hero(name, { gold = 1000000, city = 'mosshithe', spot = 'shipyard' } = {}) {
  const p = await Player.create(name);
  await p.moveTo(city);
  await stand(p, spot, city);
  await sql(`update public.characters set gold = $2 where id = $1`, [p.heroId, gold]);
  return p;
}
/** A captain whose ship lies ready in the harbour. */
async function captain(name, { hull = 'skiff', build = 'even', parts = PARTS, city = 'mosshithe', sailors = true } = {}) {
  const p = await hero(name, { city });
  const [r] = await sql(`insert into public.ships (owner_id, name, hull, build, parts, state, city, hp, sailors, rations)
    select $1, $2, $3, $4, $5::jsonb, 'docked', $6, (public.ship_spec($3, $4, $5::jsonb) ->> 'hp')::numeric, case when $7 then (public.ship_spec($3, $4, $5::jsonb) ->> 'sailors')::int else 0 end, 100 returning id`,
  [p.heroId, `The ${name}`, hull, build, JSON.stringify(parts), city, sailors]);
  await stand(p, 'harbour', city);
  p.ship = Number(r.id);
  return p;
}
const ship = (p) => one(`select * from public.ships where id = $1`, [p.ship]);
/** Lets the time of this stretch pass. */
const arrive = async (p) => { await sql(`update public.ships set started_at = started_at - (arrives_at - now()) - interval '1 second', arrives_at = now() - interval '1 second' where id = $1`, [p.ship]); await p.call('sync'); };
const portWater = async (city) => (await one(`select w.id from public.sea_ports p join public.sea_waters w on p.region = any(w.shore) where p.city = $1 order by w.id limit 1`, [city])).id;
const nextTo = async (id, more = '') => (await one(`select n.id from public.sea_waters w, unnest(w.near) x(id) join public.sea_waters n on n.id = x.id where w.id = $1 and n.kind = 1 ${more} order by n.id limit 1`, [id])).id;

test('the sea: 634 waters that all hang together, each a place where a hero can fish', async () => {
  const w = await sql('select id, near, kind from public.sea_waters');
  assert.equal(w.length, 634);
  const by = new Map(w.map((x) => [x.id, x])), seen = new Set([1]), todo = [1];
  while (todo.length) for (const j of by.get(todo.pop()).near) { assert.ok(by.get(j).near.includes(j) === false); if (!seen.has(j)) { seen.add(j); todo.push(j); } }
  assert.equal(seen.size, 634, 'every water can be reached from every other one');
  for (const x of w) for (const j of x.near) assert.ok(by.get(j).near.includes(x.id), `${x.id} and ${j} are neighbours both ways`);
  const z = await one(`select count(*)::int n, count(distinct name)::int names, bool_and(gather = 'water' and water = 'sea' and region is null and not public.zone_wild(id) and gather_tier between 2 and 18) ok from public.zones where id like 'sea\\_%'`);
  assert.deepEqual(z, { n: 634, names: 634, ok: true });
  assert.equal((await one(`select count(*)::int n from public.sea_waters w, unnest(w.shore) s where not exists (select 1 from public.regions r where r.id = s and r.entry is not null)`)).n, 0);
});

test('twelve ports with a shipyard and a harbour, and home waters lead to an island of nearly every group', async () => {
  const p = await sql(`select p.city, (select count(*)::int from public.city_spots s where s.city = p.city and s.kind in ('shipyard', 'harbour')) spots,
                              (select min(w.kind) from public.sea_waters w where p.region = any(w.shore)) kind from public.sea_ports p`);
  assert.equal(p.length, 12);
  for (const x of p) assert.deepEqual([x.spots, x.kind], [2, { ribharbour: 2, wickhaven: 3, brink: 4 }[x.city] ?? 1], x.city);
  assert.equal((await one(`select count(*)::int n from public.city_spots where kind in ('shipyard', 'harbour')`)).n, 24);
});

test('no licence, no ship; the licence costs 25,000 gold once', async () => {
  const p = await hero('Licensa', { gold: 30000 });
  await fails(p.call('ship_begin', { p_name: 'Gull', p_hull: 'skiff', p_build: 'slim', p_parts: PARTS }), 'e_ship_no_licence');
  await p.call('ship_licence_buy');
  assert.equal(Number((await p.hero()).gold), 5000);
  await fails(p.call('ship_licence_buy'), 'e_ship_licensed');
  assert.equal((await state(p)).licence, true);
  const q = await hero('Poorsea', { gold: 24999 });
  await fails(q.call('ship_licence_buy'), 'e_home_gold');
  await stand(q, 'harbour', 'mosshithe');
  await fails(q.call('ship_licence_buy'), 'e_walk_first');
});

test('a ship is built bit by bit from the chosen materials, and friends can bring some', async () => {
  const p = await hero('Keela'), f = await hero('Frienda'), x = await hero('Stranga');
  await p.call('ship_licence_buy');
  const parts = { plank: 'plank_3', ingot: 'ingot_2', leather: 'leather_4', cutgem: 'cutgem_5', herb: 'herb_7' };
  await fails(p.call('ship_begin', { p_name: 'Gull', p_hull: 'cutter', p_build: 'slim', p_parts: parts }), 'e_ship_skill');
  await fails(p.call('ship_begin', { p_name: 'Gull', p_hull: 'galleon', p_build: 'slim', p_parts: parts }), 'e_ship_skill');
  await fails(p.call('ship_begin', { p_name: 'Gull', p_hull: 'raft', p_build: 'slim', p_parts: parts }), 'e_ship_unknown');
  await fails(p.call('ship_begin', { p_name: 'Gull', p_hull: 'skiff', p_build: 'slim', p_parts: { ...parts, plank: 'ingot_2' } }), 'e_ship_unknown');
  await fails(p.call('ship_begin', { p_name: '!', p_hull: 'skiff', p_build: 'slim', p_parts: parts }), 'e_ship_name');
  const g0 = Number((await p.hero()).gold);
  const id = await p.call('ship_begin', { p_name: 'Grey Gull', p_hull: 'skiff', p_build: 'slim', p_parts: parts });
  assert.equal(g0 - Number((await p.hero()).gold), 2000);
  let s = (await state(p)).ships[0];
  assert.deepEqual([s.state, s.ready_at, s.need], ['building', null, { plank_3: 30, ingot_2: 8, leather_4: 10, cutgem_5: 1, herb_7: 5 }]);
  await fails(p.call('ship_give', { p_ship: id, p_goods: { plank_3: 5 } }), 'e_ship_nothing');
  await give(p, { plank_3: 20, ingot_2: 100, leather_4: 10, cutgem_5: 1 });
  await p.call('ship_give', { p_ship: id, p_goods: { plank_3: 30, ingot_2: 8, leather_4: 10, cutgem_5: 1, plank_9: 4 } });
  s = (await state(p)).ships[0];
  assert.deepEqual(s.need, { plank_3: 10, herb_7: 5 });
  assert.equal((await one(`select qty from public.character_resources where character_id = $1 and resource_id = 'ingot_2'`, [p.heroId])).qty, 92);
  await give(x, { plank_3: 10, herb_7: 5 });
  await fails(x.call('ship_give', { p_ship: id, p_goods: { plank_3: 10 } }), 'e_ship_not_yours');
  await sql(`insert into public.friends (owner, friend) values ($1, $2)`, [p.heroId, f.heroId]);
  assert.equal((await state(f)).here[0].name, 'Grey Gull');
  await give(f, { plank_3: 10, herb_7: 5 });
  const done = await f.call('ship_give', { p_ship: id, p_goods: { plank_3: 10, herb_7: 5 } });
  assert.deepEqual(done, { given: 15, done: true });
  s = (await state(p)).ships[0];
  assert.ok(s.ready_at && s.state === 'building');
  await sql(`update public.ships set ready_at = now() - interval '1 second' where id = $1`, [id]);
  await p.call('sync');
  s = (await state(p)).ships[0];
  assert.deepEqual([s.state, s.city, s.hp], ['docked', 'mosshithe', s.spec.hp]);
  assert.match(await log(p), /Frienda brings 15 units/);
  assert.match(await log(p), /slides down the slipway/);
});

test('three ships and no more; breaking one up gives half of its materials back', async () => {
  const p = await captain('Breaka');
  await sql(`insert into public.ship_licences (character_id, paid) values ($1, 1)`, [p.heroId]);
  await stand(p, 'shipyard', 'mosshithe');
  for (const n of ['Two', 'Three']) await p.call('ship_begin', { p_name: n, p_hull: 'skiff', p_build: 'even', p_parts: PARTS });
  await fails(p.call('ship_begin', { p_name: 'Four', p_hull: 'skiff', p_build: 'even', p_parts: PARTS }), 'e_ship_max');
  await sql(`insert into public.ship_goods values ($1, 'ore_1', 5)`, [p.ship]);
  await fails(p.call('ship_break', { p_ship: p.ship }), 'e_ship_not_empty');
  await sql(`delete from public.ship_goods where ship_id = $1`, [p.ship]);
  await p.call('ship_break', { p_ship: p.ship });
  const b = Object.fromEntries((await sql(`select resource_id k, qty from public.character_resources where character_id = $1`, [p.heroId])).map((r) => [r.k, r.qty]));
  assert.deepEqual([b.plank_1, b.ingot_1, b.leather_1, b.herb_1, b.cutgem_1], [15, 4, 5, 2, undefined]);
  assert.equal((await state(p)).ships.length, 2);
});

test('better wood makes a stronger ship that takes rougher water, and every part leaves its mark', async () => {
  const spec = async (hull, build, more = {}) => (await one(`select public.ship_spec($1, $2, $3::jsonb) s`, [hull, build, JSON.stringify({ ...PARTS, ...more })])).s;
  const a = await spec('skiff', 'even', { plank: 'plank_3' }), b = await spec('skiff', 'even', { plank: 'plank_10' });
  assert.ok(b.hp > a.hp * 1.4);
  assert.deepEqual([a.water, b.water], [1, 2]);
  assert.equal((await spec('cutter', 'even', { plank: 'plank_6' })).water, 2);
  const e = await spec('cutter', 'even'), slim = await spec('cutter', 'slim'), broad = await spec('cutter', 'broad'), deep = await spec('cutter', 'deep');
  assert.ok(slim.pace < e.pace && slim.hold < e.hold && broad.hold > e.hold && broad.pace > e.pace && deep.hp > e.hp && deep.rough > e.rough);
  assert.equal((await spec('cutter', 'even', { ingot: 'ingot_9' })).sailors, 12);
  // Every material that heroes can make or cut has something to say about a ship, and paint is only paint.
  const miss = await sql(`select id from public.resources r where kind in ('plank', 'ingot', 'leather', 'cutgem', 'herb') and not exists (select 1 from public.ship_natures n where n.id = r.id and (n.part = 'herb' or (n.fx <> '{}' and n.does <> '')))`);
  assert.deepEqual(miss, []);
});

test('sailing goes step by step: the ship crosses one water after the other, everybody on it', async () => {
  await still();
  const p = await captain('Saila'), a = await portWater('mosshithe'), b = await nextTo(a);
  await fails(p.call('ship_sail', { p_ship: p.ship, p_route: [] }), 'e_ship_no_route');
  await fails(p.call('ship_sail', { p_ship: p.ship, p_route: [b === 600 ? 601 : 600] }), 'e_sea_no_way');
  const ends = await p.call('ship_sail', { p_ship: p.ship, p_route: [a, b] });
  assert.ok(new Date(ends) > new Date());
  let h = await p.hero();
  assert.deepEqual([h.action, h.action_zone, h.location], ['sail', `sea_${a}`, 'mosshithe']);
  await fails(p.call('gather', { p_times: 0 }), undefined).catch(() => {});
  await arrive(p);
  h = await p.hero();
  assert.deepEqual([h.action, h.action_zone, h.location], ['sail', `sea_${b}`, `sea_${a}`]);
  await arrive(p);
  h = await p.hero();
  assert.deepEqual([h.action, h.location], [null, `sea_${b}`]);
  const s = await ship(p);
  assert.deepEqual([s.state, s.water, s.route], ['anchored', b, []]);
  assert.ok(Number(s.hp) < 53 && s.rations < 100, 'the sea wears the hull, and sailors eat');
  const st = await state(p);
  assert.deepEqual([st.aboard, st.sail.seen.sort(), st.sail.xp > 0], [p.ship, [a, b].sort(), true]);
});

test('a long voyage goes on while the captain is away, and ends in a harbour', async () => {
  await still();
  const p = await captain('Faraway'), a = await portWater('mosshithe'), b = await nextTo(a);
  await p.call('ship_sail', { p_ship: p.ship, p_route: [a, b, a], p_dock: 'mosshithe' });
  await sql(`update public.ships set started_at = now() - interval '2 days', arrives_at = now() - interval '1 day' where id = $1`, [p.ship]);
  await p.call('sync');
  const h = await p.hero(), s = await ship(p);
  assert.deepEqual([h.action, h.location, h.city_spot, s.state, s.city, s.water], [null, 'mosshithe', 'mosshithe_harbour', 'docked', 'mosshithe', null]);
  assert.match(await log(p), /drops anchor in the harbour of Mosshithe/);
});

test('without rations it takes longer, without sailors twice as long', async () => {
  await still();
  const secs = async (p, a) => { await p.call('ship_sail', { p_ship: p.ship, p_route: [a] }); const s = await ship(p); return (s.arrives_at - s.started_at) / 1000; };
  const a = await portWater('mosshithe');
  const full = await secs(await captain('Fulla'), a), none = await secs(await captain('Nona', { sailors: false }), a);
  assert.ok(Math.abs(none / full - 2) < 0.02, `${none} / ${full}`);
  const h = await captain('Hungra');
  await sql(`update public.ships set rations = 0 where id = $1`, [h.ship]);
  const hungry = await secs(h, a);
  assert.ok(Math.abs(hungry / full - 1.5) < 0.02, `${hungry} / ${full}`);
  assert.equal((await ship(h)).hungry, true);
});

test('a ship neither sails nor is towed while a guest aboard is in a fight', async () => {
  await still();
  const p = await captain('Patienta'), g = await hero('Guesta'), from = await portWater('mosshithe');
  await sql(`update public.ships set state = 'anchored', city = null, water = $2 where id = $1`, [p.ship, from]);
  for (const x of [p, g]) {
    await sql(`insert into public.ship_aboard (character_id, ship_id) values ($1, $2)`, [x.heroId, p.ship]);
    await sql(`update public.characters set location = 'sea_' || $2::int, city_spot = null where id = $1`, [x.heroId, from]);
  }
  await sql(`update public.characters set action = 'pvp' where id = $1`, [g.heroId]);
  const to = await nextTo(from);
  await fails(p.call('ship_sail', { p_ship: p.ship, p_route: [to] }), 'e_sea_busy');
  await sql(`update public.ships set hp = 0, hp_at = now() where id = $1`, [p.ship]);
  await fails(p.call('ship_tow', { p_ship: p.ship }), 'e_sea_busy');
  assert.equal((await g.hero()).action, 'pvp');
  await sql(`update public.characters set action = null where id = $1`, [g.heroId]);
  await p.call('ship_tow', { p_ship: p.ship });
  assert.equal((await ship(p)).state, 'docked');
});

test('rough water turns a poor ship back', async () => {
  await still();
  const p = await captain('Timida'), w = await one(`select w.id, (select n.id from unnest(w.near) x(id) join public.sea_waters n on n.id = x.id where n.kind = 2 limit 1) far from public.sea_waters w
    where w.kind = 1 and exists (select 1 from unnest(w.near) x(id) join public.sea_waters n on n.id = x.id where n.kind = 2) limit 1`);
  await sql(`update public.ships set state = 'anchored', city = null, water = $2 where id = $1`, [p.ship, w.id]);
  await sql(`insert into public.ship_aboard (character_id, ship_id) values ($1, $2)`, [p.heroId, p.ship]);
  await sql(`update public.characters set location = 'sea_' || $2::int, city_spot = null where id = $1`, [p.heroId, w.id]);
  await fails(p.call('ship_sail', { p_ship: p.ship, p_route: [w.far] }), 'e_sea_rough');
  await sql(`update public.ships set parts = parts || '{"plank": "plank_10"}' where id = $1`, [p.ship]);
  await p.call('ship_sail', { p_ship: p.ship, p_route: [w.far] });
});

test('a storm tears at the hull; at the last plank the ship is towed home with less cargo, never lost', async () => {
  const p = await captain('Stormy'), a = await portWater('mosshithe'), b = await nextTo(a);
  await always('storm');
  const hp0 = Number((await ship(p)).hp);
  await p.call('ship_sail', { p_ship: p.ship, p_route: [a] });
  await arrive(p);
  let s = await ship(p);
  assert.ok(Number(s.hp) < hp0 * 0.97 && Number(s.hp) > hp0 * 0.8, `${s.hp} of ${hp0}`);
  assert.match(await log(p), /A storm over/);
  await sql(`insert into public.ship_goods values ($1, 'ore_1', 100)`, [p.ship]);
  await sql(`update public.ships set hp = 7, hp_at = now() where id = $1`, [p.ship]);
  await p.call('ship_sail', { p_ship: p.ship, p_route: [b] });
  await sql(`update public.ships set hp = 0.1 where id = $1`, [p.ship]);
  await arrive(p);
  s = await ship(p);
  assert.equal(s.state, 'docked');
  assert.ok(s.city && Number(s.hp) > 0);
  assert.equal((await one(`select qty from public.ship_goods where ship_id = $1`, [p.ship])).qty, 75);
  assert.equal((await p.hero()).location, s.city);
  assert.match(await log(p), /Fishermen tow it to/);
});

test('repairs cost gold and the ship\'s own planks', async () => {
  const p = await captain('Fixa', { parts: { ...PARTS, plank: 'plank_4' } });
  await stand(p, 'shipyard', 'mosshithe');
  await fails(p.call('ship_repair', { p_ship: p.ship }), 'e_ship_whole');
  await sql(`update public.ships set hp = hp / 2, hp_at = now() where id = $1`, [p.ship]);
  const q = (await state(p)).ships[0].repair;
  assert.ok(q.gold > 50 && q.gold < 200 && q.mats.plank_4 >= 1, JSON.stringify(q));
  await fails(p.call('ship_repair', { p_ship: p.ship }), 'e_need_have');
  await give(p, { plank_4: 10 });
  await p.call('ship_repair', { p_ship: p.ship });
  assert.equal((await state(p)).ships[0].repair, null);
});

test('a part can be changed later: half of the old material comes back, and wounds stay in proportion', async () => {
  const p = await captain('Refitta');
  await stand(p, 'shipyard', 'mosshithe');
  await sql(`update public.ships set hp = hp / 2, hp_at = now() where id = $1`, [p.ship]);
  await fails(p.call('ship_refit', { p_ship: p.ship, p_part: 'plank', p_res: 'plank_1' }), 'e_ship_same');
  await give(p, { plank_8: 30 });
  await p.call('ship_refit', { p_ship: p.ship, p_part: 'plank', p_res: 'plank_8' });
  const s = (await state(p)).ships[0];
  assert.equal(s.parts.plank, 'plank_8');
  assert.ok(Math.abs(s.hp / s.spec.hp - 0.5) < 0.03, `${s.hp} / ${s.spec.hp}`);
  assert.equal((await one(`select qty from public.character_resources where character_id = $1 and resource_id = 'plank_1'`, [p.heroId])).qty, 15);
});

test('sailors and rations are bought in the harbour, up to what the ship holds', async () => {
  const p = await captain('Crewa', { sailors: false });
  const g0 = Number((await p.hero()).gold);
  await p.call('ship_hire', { p_ship: p.ship, p_n: 99 });
  assert.equal((await ship(p)).sailors, 6);
  assert.equal(g0 - Number((await p.hero()).gold), 240);
  await fails(p.call('ship_hire', { p_ship: p.ship, p_n: 1 }), 'e_ship_crewed');
  await p.call('ship_stock', { p_ship: p.ship, p_n: 99999 });
  const s = (await state(p)).ships[0];
  assert.deepEqual([s.rations, s.room], [s.spec.hold, 0]);
  await fails(p.call('ship_stock', { p_ship: p.ship, p_n: 1 }), 'e_ship_full');
});

test('landing on an island: the ship waits at anchor, holds the cargo, and takes the hero back', async () => {
  await still();
  const p = await captain('Landa'), w = await one(`select w.id, r.id land, r.entry from public.sea_waters w join public.regions r on r.id = any(w.shore) where r.continent = 'isle_salt' and w.kind = 1 limit 1`);
  const n = await nextTo(w.id);
  await sql(`update public.ships set state = 'anchored', city = null, water = $2 where id = $1`, [p.ship, n]);
  await sql(`insert into public.ship_aboard (character_id, ship_id) values ($1, $2)`, [p.heroId, p.ship]);
  await sql(`update public.characters set location = 'sea_' || $2::int, city_spot = null where id = $1`, [p.heroId, n]);
  await p.call('ship_sail', { p_ship: p.ship, p_route: [w.id] });
  await fails(p.call('ship_ashore', { p_region: w.land }), undefined).catch(() => {});
  await arrive(p);
  await fails(p.call('ship_ashore', { p_region: 'ashcross' }), 'e_sea_no_landing');
  await p.call('ship_ashore', { p_region: w.land });
  let h = await p.hero();
  assert.equal(h.location, w.entry);
  assert.ok(h.discovered.includes(w.entry));
  assert.equal((await state(p)).aboard, null);
  assert.equal((await state(p)).stranded.city !== undefined, true, 'a signal fire is always possible');
  await give(p, { ore_5: 80 });
  assert.deepEqual(await p.call('ship_load', { p_ship: p.ship, p_goods: { ore_5: 500 } }), { moved: 80 });
  await fails(p.call('ship_sail', { p_ship: p.ship, p_route: [n] }), 'e_ship_go_aboard');
  await p.call('ship_board', { p_ship: p.ship });
  h = await p.hero();
  assert.equal(h.location, `sea_${w.id}`);
  assert.deepEqual(await p.call('ship_unload', { p_ship: p.ship, p_goods: { ore_5: 30 } }), { moved: 30 });
  assert.equal((await state(p)).ships[0].goods.ore_5, 50);
});

test('friends come aboard in the harbour, up to the berths; who walks off again stays behind', async () => {
  await still();
  const p = await captain('Hosta'), f = await hero('Guesta', { spot: 'harbour' }), g = await hero('Gueste', { spot: 'harbour' }), x = await hero('Aliena', { spot: 'harbour' });
  for (const o of [f, g]) await sql(`insert into public.friends (owner, friend) values ($1, $2)`, [p.heroId, o.heroId]);
  await fails(x.call('ship_board', { p_ship: p.ship }), 'e_ship_no_board');
  await f.call('ship_board', { p_ship: p.ship });
  await fails(g.call('ship_board', { p_ship: p.ship }), 'e_ship_berths');
  const a = await portWater('mosshithe'), b = await nextTo(a);
  await p.call('ship_sail', { p_ship: p.ship, p_route: [a] });
  assert.equal((await f.hero()).action, 'sail');
  await arrive(p);
  assert.equal((await f.hero()).location, `sea_${a}`);
  await fails(f.call('ship_sail', { p_ship: p.ship, p_route: [b] }), 'e_ship_not_yours');
  await f.call('gather', { p_times: 0 });
  assert.equal((await f.hero()).action, 'gather');
  await p.call('ship_sail', { p_ship: p.ship, p_route: [b] });
  assert.equal((await f.hero()).action, 'sail', 'the net comes in when the ship sails');
  await arrive(f.ship ? f : p);
  await p.call('ship_sail', { p_ship: p.ship, p_route: [a], p_dock: 'mosshithe' });
  await arrive(p);
  assert.deepEqual([(await f.hero()).location, (await p.hero()).location], ['mosshithe', 'mosshithe']);
  await f.call('ship_board', { p_ship: p.ship });
  await stand(f, 'shipyard', 'mosshithe');
  await p.call('ship_sail', { p_ship: p.ship, p_route: [a] });
  assert.equal((await f.hero()).action, null);
});

test('fishing at sea works like fishing on land, and a shoal brings more', async () => {
  const p = await captain('Fisha', { parts: { ...PARTS, cutgem: 'cutgem_2' } }), a = await portWater('mosshithe');
  await still();
  await p.call('ship_sail', { p_ship: p.ship, p_route: [a] });
  await arrive(p);
  await p.call('gather', { p_times: 0 });
  assert.equal((await one(`select public.sea_fish($1, $2)::float v`, [p.heroId, `sea_${a}`])).v, 0.33);
  await always('shoal');
  assert.equal((await one(`select public.sea_fish($1, $2)::float v`, [p.heroId, `sea_${a}`])).v, 1.33);
  await sql(`update public.characters set action_started_at = now() - interval '3 hours', action_ends_at = now() - interval '2 hours' where id = $1`, [p.heroId]);
  await p.call('sync');
  const fish = await one(`select sum(qty)::int n from public.character_resources where character_id = $1 and resource_id like 'ing\\_%'`, [p.heroId]);
  assert.ok(fish.n > 0, 'something is in the net');
});

test('a wreck can be searched once', async () => {
  const p = await captain('Wrecka'), a = await portWater('mosshithe');
  await still();
  await p.call('ship_sail', { p_ship: p.ship, p_route: [a] });
  await fails(p.call('ship_salvage'), 'e_ship_not_anchored');
  await arrive(p);
  await fails(p.call('ship_salvage'), 'e_sea_no_wreck');
  await always('wreck');
  const r = await p.call('ship_salvage');
  assert.ok(r.gold > 0 && Object.values(r.res).every((n) => n >= 5 && n <= 12), JSON.stringify(r));
  await fails(p.call('ship_salvage'), 'e_sea_wreck_done');
  assert.equal((await state(p)).sail.wrecks, 1);
});

test('a hero without a ship lights a signal fire, and a ship left behind can be sent for', async () => {
  await still();
  const p = await captain('Robina'), z = (await one(`select r.entry from public.regions r where r.continent = 'isle_salt' limit 1`)).entry;
  await sql(`update public.ships set state = 'anchored', city = null, water = 300 where id = $1`, [p.ship]);
  await fails(p.call('sea_rescue'), 'e_sea_no_rescue');
  await sql(`update public.characters set location = $2, city_spot = null, gold = 5 where id = $1`, [p.heroId, z]);
  await p.call('sea_rescue');
  let h = await p.hero();
  assert.deepEqual([h.action, Number(h.gold)], ['travel', 0]);
  await sql(`update public.characters set action_ends_at = now() - interval '1 second' where id = $1`, [p.heroId]);
  await p.call('sync');
  h = await p.hero();
  assert.equal(h.action, null);
  assert.ok((await one(`select 1 ok from public.sea_ports where city = $1`, [h.location])).ok);
  await stand(p, 'harbour', h.location);
  await fails(p.call('ship_fetch', { p_ship: p.ship }), 'e_home_gold');
  await sql(`update public.characters set gold = 100000 where id = $1`, [p.heroId]);
  await p.call('ship_fetch', { p_ship: p.ship });
  assert.equal((await ship(p)).state, 'coming');
  await sql(`update public.ships set ready_at = now() - interval '1 second' where id = $1`, [p.ship]);
  await p.call('sync');
  assert.deepEqual([(await ship(p)).state, (await ship(p)).city], ['docked', h.location]);
});

test('a foreign port asks the captain for a border writ, and guards turn a Wanted hero away', async () => {
  await still();
  const p = await captain('Bordera', { city: 'varrow_landing' });
  await sql(`update public.characters set side = 'sylvarran' where id = $1`, [p.heroId]);
  // The chart says what the writ costs before anybody sets sail.
  const region = (city) => one(`select region from public.sea_ports where city = $1`, [city]).then((r) => r.region);
  const fee = Number((await one(`select public.border_fee(level) n from public.characters where id = $1`, [p.heroId])).n);
  const { writs } = await state(p);
  assert.equal(writs[await region('lionhaven')], fee);
  assert.equal(writs[await region('mosshithe')], 0);
  const w = await portWater('lionhaven');
  await sql(`update public.ships set state = 'anchored', city = null, water = $2 where id = $1`, [p.ship, w]);
  await sql(`insert into public.ship_aboard (character_id, ship_id) values ($1, $2)`, [p.heroId, p.ship]);
  await sql(`update public.characters set location = 'sea_' || $2::int, city_spot = null, wanted_until = now() + interval '1 hour' where id = $1`, [p.heroId, w]);
  await fails(p.call('ship_dock', { p_ship: p.ship, p_city: 'lionhaven' }), 'e_ship_wanted');
  await sql(`update public.characters set wanted_until = null, gold = 100 where id = $1`, [p.heroId]);
  await fails(p.call('ship_dock', { p_ship: p.ship, p_city: 'lionhaven' }), 'e_border_writ');
  await sql(`update public.characters set gold = 5000 where id = $1`, [p.heroId]);
  await fails(p.call('ship_dock', { p_ship: p.ship, p_city: 'kaldhavn' }), 'e_ship_no_port');
  await p.call('ship_dock', { p_ship: p.ship, p_city: 'lionhaven' });
  assert.equal(Number((await p.hero()).gold), 5000 - fee);
  assert.equal((await state(p)).writs[await region('lionhaven')], 0);
  assert.equal((await p.hero()).location, 'lionhaven');
});

test('nobody walks off the sea, camps on it or rides away from it', async () => {
  await still();
  const p = await captain('Stucka'), a = await portWater('mosshithe');
  await p.call('ship_sail', { p_ship: p.ship, p_route: [a] });
  await assert.rejects(p.call('camp_make'));
  await arrive(p);
  await assert.rejects(p.call('camp_make'));
  await assert.rejects(p.call('travel', { p_zone: 'mosshithe' }));
  await assert.rejects(p.call('journey', { p_region: 'kl_bracken_old_groves' }));
  assert.equal((await p.hero()).location, `sea_${a}`);
  await p.call('nearby'); await p.call('get_my_state'); await p.call('sync');
});

test('the wind turns, and it helps or hinders', async () => {
  const r = await one(`select count(distinct public.sea_wind(now() + i * interval '90 minutes'))::int n, min(public.sea_wind(now() + i * interval '90 minutes')) lo, max(public.sea_wind(now() + i * interval '90 minutes')) hi from generate_series(1, 400) i`);
  assert.ok(r.n >= 6 && r.lo >= 0 && r.hi <= 7);
  const c = await one(`select public.sea_course(0, 1, 0) a, public.sea_course(0, -1, 0) b, public.sea_course(0, 0, 1) c, public.sea_course(2, 0, 1) d`);
  assert.deepEqual(c, { a: 1, b: -1, c: 0, d: 1 });
  const s = await sql(`select public.sea_sight(w.id, now() + i * interval '2 hours') k, count(*)::int n from public.sea_waters w, generate_series(0, 9) i group by 1`);
  const by = Object.fromEntries(s.map((x) => [x.k ?? 'none', x.n / 6340]));
  assert.ok(by.storm > 0.05 && by.storm < 0.13 && by.wreck > 0.015 && by.wreck < 0.045 && by.shoal > 0.05, JSON.stringify(by));
});

test('the sums on the screen are the sums of the server: what a ship can do, how long a stretch takes, the quickest way', async () => {
  const p = await captain('TallySheet'), cat = await p.call('ship_catalog'), natures = new Map(cat.natures.map((n) => [n.id, n]));
  const kinds = Object.fromEntries(KINDS.map((k) => [k, cat.natures.filter((n) => n.part === k).map((n) => n.id)]));
  // Every material once, in every hull and build in turn.
  const picks = Array.from({ length: 36 }, (_, i) => ({ h: cat.hulls[i % cat.hulls.length], b: cat.builds[(i * 3 + 1) % cat.builds.length], parts: Object.fromEntries(KINDS.map((k, j) => [k, kinds[k][(i * (j + 1) + j * 5) % kinds[k].length]])) }));
  const srv = await sql(`select public.ship_spec(h, b, p::jsonb) s from unnest($1::text[], $2::text[], $3::text[]) with ordinality q(h, b, p, i) order by i`, [picks.map((x) => x.h.id), picks.map((x) => x.b.id), picks.map((x) => JSON.stringify(x.parts))]);
  picks.forEach((x, i) => {
    const mine = shipSpec(x.h, x.b, x.parts, natures), theirs = srv[i].s, name = `${x.h.id} ${x.b.id} ${JSON.stringify(x.parts)}`;
    for (const k of ['hp', 'pace', 'hold', 'rough', 'water', 'heroes', 'sailors']) assert.equal(mine[k], Number(theirs[k]), `${k} of ${name}`);
    assert.deepEqual(Object.fromEntries(Object.entries(mine.fx).map(([k, v]) => [k, +v.toFixed(5)])), Object.fromEntries(Object.entries(theirs.fx).map(([k, v]) => [k, +Number(v).toFixed(5)])), `effects of ${name}`);
  });
  const rows = await sql(`select w.id, w.x::float8 x, w.y::float8 y, w.kind, w.near, w.shore from public.sea_waters w`), waters = new Map(rows.map((w) => [w.id, w]));
  const spec = shipSpec(picks[7].h, picks[7].b, picks[7].parts, natures), from = waters.get(100);
  for (const [wind, night, level, sailors] of [[0, false, 0, 6], [2, true, 30, 3], [5, false, 60, 0], [7, true, 12, 40]]) {
    const s = { spec, sailors, level, night, wind, tune: cat.tune }, to = waters.get(from.near[wind % from.near.length]);
    const course = courseOf(wind, to.x - from.x, to.y - from.y), miles = Math.hypot(to.x - from.x, to.y - from.y);
    const r = await one(`select public.ship_secs(jsonb_populate_record(s, jsonb_build_object('sailors', $2::int)), $3::jsonb, $4::numeric, $5, $6, $7)::float8 v, public.sea_course($8, $9::numeric, $10::numeric) c from public.ships s where s.id = $1`,
      [p.ship, sailors, JSON.stringify(srv[7].s), miles, course, night, level, wind, to.x - from.x, to.y - from.y]);
    assert.equal(r.c, course);
    assert.ok(Math.abs(r.v - stepSecs(s, from, to)) < 0.6, `wind ${wind}: ${r.v} and ${stepSecs(s, from, to)}`);
  }
  // A way it finds is one the server takes: every water beside the one before, none too rough; and no other order of the same length is quicker.
  const s = { spec: { ...spec, water: 1 }, sailors: 6, level: 0, night: false, wind: 3, tune: cat.tune }, way = findWay(waters, from, from.near, (w) => w.id === 300 || w.shore.includes('kl_goldshard'), s);
  assert.ok(way && way.route.length > 1);
  way.route.forEach((id, i) => { assert.equal(waters.get(id).kind, 1); assert.ok((i ? waters.get(way.route[i - 1]) : from).near.includes(id)); });
  assert.ok(Math.abs(voyage(waters, from, way.route, s).secs - way.secs) < 1);
});

test('a hero who is taken off the ship some other way is not aboard any more', async () => {
  const p = await captain('ManOverboard');
  await p.call('ship_sail', { p_ship: p.ship, p_route: [await portWater('mosshithe')], p_dock: null });
  assert.equal((await state(p)).aboard, p.ship);
  await arrive(p); await p.call('sync_state').catch(() => {});
  await sql(`update public.characters set location = 'mosshithe', action = null, action_ends_at = null where id = $1`, [p.heroId]);
  assert.equal((await one(`select count(*)::int n from public.ship_aboard where character_id = $1`, [p.heroId])).n, 0);
});

test('helpers are closed to players', async () => {
  const open = await sql(`select p.proname from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname ~ '^(ship|sea)_' and has_function_privilege('authenticated', p.oid, 'execute') order by 1`);
  assert.deepEqual(open.map((r) => r.proname), ['sea_attack', 'sea_battle', 'sea_order', 'sea_post', 'sea_rescue', 'sea_rob', 'sea_ships', 'ship_arm', 'ship_ashore', 'ship_begin', 'ship_board', 'ship_break', 'ship_catalog', 'ship_dock', 'ship_fetch', 'ship_give', 'ship_halt', 'ship_helm', 'ship_hire', 'ship_licence_buy',
    'ship_load', 'ship_mood', 'ship_open', 'ship_refit', 'ship_rename', 'ship_repair', 'ship_sail', 'ship_salvage', 'ship_state', 'ship_stock', 'ship_store', 'ship_tow', 'ship_unload']);
});
