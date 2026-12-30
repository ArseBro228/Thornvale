// Work close to the hero: the board of bounties in every village, the crown's post, who waits by the road, and what grows near a city.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { useDb, Player, GameError, sql, clime } from './helpers.mjs';

useDb();

const one = async (q, a = []) => (await sql(q, a))[0];
const set = (p, s, a = []) => sql(`update public.characters set ${s} where id = $1`, [p.heroId, ...a]);
const cq = (p, id) => one(`select status, progress, times_done from public.character_quests where character_id = $1 and quest_id = $2`, [p.heroId, id]);
const fails = (promise, code) => assert.rejects(promise, (e) => { assert.ok(e instanceof GameError); assert.equal(JSON.parse(e.details).k, code, e.message); return true; });

// ---------------------------------------------------------------- the board of a village

test('a bounty is taken and handed in at the board of any village, with the pay and the limits of a city', async () => {
  const p = await Player.create('Villager');
  await set(p, `level = 16, side = 'valdremar'`);
  const v = await sql(`select z.id, z.trade from public.zones z join public.regions r on r.id = z.region where z.trade is not null and r.side = 'valdremar' order by z.trade, z.id`);
  assert.deepEqual([...new Set(v.map((z) => z.trade))], ['hamlet', 'town', 'village']);
  const home = v.find((z) => z.trade === 'hamlet').id, other = v.find((z) => z.trade === 'village').id;
  await p.moveTo(home);
  const board = (await p.call('get_city_state')).quests.filter((q) => q.npc === 'board');
  assert.ok(board.length >= 8, `${board.length} notices`);
  const q = board.find((x) => !x.status);
  await p.call('accept_quest', { p_id: q.id });
  assert.equal((await cq(p, q.id)).status, 'active');
  await sql(`update public.character_quests set status = 'ready', progress = $3 where character_id = $1 and quest_id = $2`, [p.heroId, q.id, q.need]);
  await p.moveTo(other);
  const gold = Number((await p.hero()).gold);
  await p.call('claim_quest', { p_id: q.id });
  assert.equal(Number((await p.hero()).gold), gold + q.reward_gold);
  assert.deepEqual(await cq(p, q.id), { status: 'claimed', progress: q.need, times_done: 1 });
  // The same notice needs its time, and there is room for so many at once, as in a city.
  await fails(p.call('accept_quest', { p_id: q.id }), 'e_board_has_nothing_new');
  await sql(`insert into public.character_quests (character_id, quest_id, status, progress, accepted_at) select $1, id, 'active', 0, now() from public.quests where npc = 'board' and id <> $2 order by id limit public.quest_max_active()
             on conflict (character_id, quest_id) do nothing`, [p.heroId, q.id]);
  await fails(p.call('accept_quest', { p_id: (await one(`select q.id from public.quests q where npc = 'board' and min_level <= 16 and (max_level is null or max_level >= 16) and requires is null
     and not exists (select 1 from public.character_quests c where c.character_id = $1 and c.quest_id = q.id) order by id limit 1`, [p.heroId])).id }), 'e_can_carry_at_most');
});

test('no board in the wild, none for a hero on the move or at work, and a steward keeps his own desk', async () => {
  const p = await Player.create('Wildling');
  await set(p, `level = 10, side = 'valdremar'`);
  const q = (await one(`select id from public.quests where npc = 'board' and min_level <= 10 and (max_level is null or max_level >= 10) and requires is null order by id limit 1`)).id;
  const { id: village } = await one(`select z.id from public.zones z join public.regions r on r.id = z.region where z.trade is not null and r.side = 'valdremar' order by z.id limit 1`);
  await p.moveTo('hh_crownwatch');
  await fails(p.call('accept_quest', { p_id: q }), 'e_need_board');
  await p.moveTo(village);
  for (const [action, word] of [['travel', /on the road/], ['gather', /gathering/], ['hunt', /Auto-Battle/]]) {
    await set(p, `action = $2, action_ends_at = now() + interval '1 hour'`, [action]);
    await assert.rejects(p.call('accept_quest', { p_id: q }), word);
  }
  await set(p, `action = null, action_ends_at = null`);
  await fails(p.call('accept_quest', { p_id: 'first_valdremar_1' }), 'e_need_be_in_city');
  // In a city the board hangs where it hangs.
  await sql(`update public.characters set location = 'crownwatch' where id = $1`, [p.heroId]);
  await set(p, `city_spot = 'crownwatch_gate'`);
  await fails(p.call('accept_quest', { p_id: q }), 'e_walk_first');
});

test('every land with a village has a board to read, and no two places of a side share the name of a crown', async () => {
  const [{ n }] = await sql(`select count(*)::int n from public.zones where trade is not null and not city`);
  assert.ok(n >= 185, `${n} villages`);
  assert.deepEqual(await sql(`select z.id from public.zones z join public.sides s on s.name = z.name or s.capital = z.name where not z.city`), []);
});

// ---------------------------------------------------------------- the crown's post

/** Seconds a hero needs from the land's entry to the next land. */
async function leg(p, from, to) {
  await p.moveTo((await one(`select entry from public.regions where id = $1`, [from])).entry);
  await sql(`select public.journey_leg_untolled($1, $2, now())`, [p.heroId, to]);
  const { s } = await one(`select extract(epoch from action_ends_at - action_started_at)::float8 s from public.characters where id = $1`, [p.heroId]);
  await set(p, `action = null, action_zone = null, action_ends_at = null, road_from = null, road_ambush_monster = null, road_ambush_at = null`);
  return s;
}

test('until level 15 a sworn hero without a horse rides the crown\'s post on the long roads; from 16 on it is the own feet', async () => {
  await clime({ on: false });
  const p = await Player.create('Postrider');
  const { id: to } = await one(`select case when a = 'aurelis_land' then b else a end id from public.region_roads where 'aurelis_land' in (a, b) and kind = 'road' order by 1 limit 1`);
  const near = (a, b, why) => assert.ok(Math.abs(a - b) < 1, `${why}: ${a} is not ${b}`);
  await set(p, `side = 'sunreach', level = 16`);
  const foot = await leg(p, 'aurelis_land', to);
  assert.ok(foot >= 600, `${foot} seconds on foot`);
  const post = async (why) => near(await leg(p, 'aurelis_land', to), foot / 4.75, why);
  const walk = async (why) => near(await leg(p, 'aurelis_land', to), foot, why);
  await set(p, 'level = 7');
  await post('level 7');
  assert.equal((await one(`select body from public.adventure_log where character_id = $1 order by id desc limit 1`, [p.heroId])).body.slice(0, 16), 'You ride out for');
  await set(p, 'level = 15');
  await post('level 15');
  // A load of trade goods is too heavy for the post, and a pack mule goes at its own pace.
  await sql(`insert into public.character_resources (character_id, resource_id, qty) select $1, id, 1 + public.trade_load_limit() from public.resources where kind = 'cargo' order by id limit 1`, [p.heroId]);
  await walk('with a load of goods');
  await sql(`delete from public.character_resources where character_id = $1 and resource_id in (select id from public.resources where kind = 'cargo')`, [p.heroId]);
  await post('unloaded');
  const mule = await one(`select id, drag::float8 drag from public.pack_mounts where drag > 1 order by drag limit 1`);
  await sql(`insert into public.inventory (character_id, item_id, equipped, equip_slot) values ($1, $2, true, 'mount')`, [p.heroId, mule.id]);
  near(await leg(p, 'aurelis_land', to), foot * mule.drag, 'with a pack mule');
  await sql(`delete from public.inventory where character_id = $1 and equip_slot = 'mount'`, [p.heroId]);
  // Only for who serves a crown.
  await set(p, 'side = null');
  assert.equal(Number((await one(`select public.mount_road_speed($1) s`, [p.heroId])).s), 0);
});

test('a horse of the own goes before the post, and the last ride is told once', async () => {
  const p = await Player.create('Horseless');
  await set(p, `side = 'sunreach', level = 14, xp = 0`);
  const speed = async () => Number((await one(`select public.mount_road_speed($1) s`, [p.heroId])).s);
  const ride = (b) => 1 - 1 / (1 + 5 * b), near = (a, b) => assert.ok(Math.abs(a - b) < 1e-9, `${a} is not ${b}`);
  near(await speed(), ride(0.75));
  // The slowest horse in the stables is as fast as the post, a better one is faster.
  const [pony, cob] = await sql(`select id, speed::float8 s from public.mounts order by price limit 2`);
  near(pony.s, Number((await one(`select public.ct('post_speed') s`)).s));
  await sql(`insert into public.inventory (character_id, item_id, equipped, equip_slot) values ($1, $2, true, 'mount')`, [p.heroId, cob.id]);
  near(await speed(), ride(cob.s));
  await sql(`delete from public.inventory where character_id = $1 and equip_slot = 'mount'`, [p.heroId]);

  const told = async () => (await sql(`select body from public.adventure_log where character_id = $1 and body like 'The post rider%'`, [p.heroId])).length;
  const levelUp = async () => sql(`select public.give_xp($1, (select public.xp_to_next(level) - xp from public.characters where id = $1)::int)`, [p.heroId]);
  await levelUp();
  assert.equal((await p.hero()).level, 15);
  assert.equal(await told(), 0);
  near(await speed(), ride(0.75));
  await levelUp();
  assert.equal(await told(), 1);
  near(await speed(), 0);
  await levelUp();
  assert.equal(await told(), 1);
  // Two levels at once pass the line too, and a rider with a horse hears nothing.
  const q = await Player.create('Doublejump');
  await set(q, `side = 'kaldmark', level = 14, xp = 0`);
  await sql(`select public.give_xp($1, (public.xp_to_next(14) + public.xp_to_next(15) + 1)::int)`, [q.heroId]);
  assert.equal((await q.hero()).level, 16);
  assert.equal((await sql(`select 1 from public.adventure_log where character_id = $1 and body like 'The post rider%'`, [q.heroId])).length, 1);
});

test('the banner chooser names the roads of the steward\'s story as they are on the map, with the post as far as it goes', async () => {
  const src = (f) => readFileSync(new URL(`../../src/${f}`, import.meta.url), 'utf8');
  const told = Object.fromEntries([.../STORY_ROAD[^{]*\{([^}]+)\}/.exec(src('components/SidePicker.svelte'))[1].matchAll(/(\w+): (\d+)/g)].map((m) => [m[1], Number(m[2])]));
  const [level, speed] = ['POST_LEVEL', 'POST_SPEED'].map((k) => Number(new RegExp(`${k} = ([\\d.]+)`).exec(src('lib/types.ts'))[1]));
  const roads = new Map();
  for (const { a, b, seconds } of await sql(`select rr.a, rr.b, rr.seconds from public.region_roads rr join public.regions x on x.id = rr.a and x.open join public.regions y on y.id = rr.b and y.open where x.entry is not null and y.entry is not null`))
    for (const [x, y] of [[a, b], [b, a]]) roads.set(x, [...(roads.get(x) ?? []), [y, seconds]]);
  const counted = {};
  for (const { id, land } of await sql(`select s.id, z.region land from public.sides s join public.city_spots c on c.kind = 'court' and c.npc = s.id join public.zones z on z.id = c.city`)) {
    const d = new Map([[land, 0]]), open = new Map(d);
    while (open.size) {
      const [at, t] = [...open].reduce((x, y) => (y[1] < x[1] ? y : x));
      open.delete(at);
      for (const [to, s] of roads.get(at) ?? []) if (t + s < (d.get(to) ?? Infinity)) { d.set(to, t + s); open.set(to, t + s); }
    }
    const goals = await sql(`select q.min_level, case q.kind when 'land' then q.target when 'zone' then (select region from public.zones where id = q.target)
      when 'kill' then (select z.region from public.monsters m join public.zones z on z.id = m.zone_id where m.id = q.target) end land from public.quests q where starts_with(q.id, 'first_' || $1 || '_') and q.min_level <= 30`, [id]);   // the steward's; from 31 on it is the surveyor's story, beyond the sea
    assert.ok(goals.length >= 15, id);
    counted[id] = Math.round(goals.reduce((n, g) => n + (g.land ? d.get(g.land) : 0) / (g.min_level <= level ? 1 + 5 * speed : 1), 0) / 60);
  }
  assert.deepEqual(told, counted);
});

// ---------------------------------------------------------------- who waits by the road

test('who waits by the road is not far above the hero; below level 20 nobody comes where only stronger ones live', async () => {
  const pick = async (a, b, l, n = 40) => (await sql(`select m.level, m.kind from (select public.road_ambusher($1, $2, $3) id from generate_series(1, $4)) x left join public.monsters m on m.id = x.id`, [a, b, l, n]));
  // Two lands that have monsters below and above the hero.
  const mix = await one(`select rr.a, rr.b, min(m.level) lo, max(m.level) hi from public.region_roads rr join public.zones z on z.region in (rr.a, rr.b) join public.monsters m on m.zone_id = z.id
     where rr.kind = 'road' and not coalesce(z.city, false) and m.kind <> 'boss' and cardinality(m.tricks) = 0 and m.id not like 'guard\\_%' group by 1, 2 having min(m.level) between 8 and 12 and max(m.level) >= 20 order by 1, 2 limit 1`);
  for (const r of await pick(mix.a, mix.b, mix.lo)) assert.ok(r.level <= mix.lo + 3, `level ${r.level} for a hero of level ${mix.lo}`);
  const all = await pick(mix.a, mix.b, 70);
  assert.ok(all.every((r) => r.level));
  // Only much stronger ones: a hero of level 7 walks on alone, one of level 25 does not.
  const hard = await one(`select r.id, min(m.level) lo from public.regions r join public.zones z on z.region = r.id join public.monsters m on m.zone_id = z.id
     where not coalesce(z.city, false) and m.kind <> 'boss' and cardinality(m.tricks) = 0 and m.id not like 'guard\\_%' and r.side is not null group by 1 having min(m.level) between 30 and 34 order by 1 limit 1`);
  assert.ok((await pick(hard.id, hard.id, 7)).every((r) => r.level === null));
  assert.ok((await pick(hard.id, hard.id, 19)).every((r) => r.level === null));
  assert.ok((await pick(hard.id, hard.id, 25)).every((r) => r.level >= hard.lo));
});

// ---------------------------------------------------------------- what grows near the cities

test('every side finds ore, wood and herbs of tier 1 to 7 within an hour and a half on foot from its cities, in own lands or lands without a crown', async () => {
  const lands = Object.fromEntries((await sql(`select id, side, entry, open and continent is null and not public.on_isle(id) home from public.regions`)).map((r) => [r.id, r]));
  const net = (rows) => { const n = new Map(); for (const { a, b, seconds } of rows) { n.set(a, [...(n.get(a) ?? []), [b, seconds]]); n.set(b, [...(n.get(b) ?? []), [a, seconds]]); } return n; };
  const roads = net(await sql(`select a, b, seconds from public.region_roads where kind = 'road'`)), paths = net(await sql(`select a, b, seconds from public.zone_paths`));
  /** Seconds from the starts (place or land -> seconds already walked) to everything that can be reached. */
  const walk = (net, starts, may = () => true) => {
    const d = new Map(starts), open = new Map(starts);
    while (open.size) {
      const [at, t] = [...open].reduce((x, y) => (y[1] < x[1] ? y : x));
      open.delete(at);
      for (const [to, s] of net.get(at) ?? []) if (may(to) && t + s < (d.get(to) ?? Infinity)) { d.set(to, t + s); open.set(to, t + s); }
    }
    return d;
  };
  const inside = new Map();
  const fromEntry = (land) => { if (!inside.has(land)) inside.set(land, walk(paths, [[lands[land].entry, 0]])); return inside.get(land); };
  const sites = await sql(`select id, region, gather, gather_tier tier from public.zones where gather in ('mine', 'forest', 'herbs') and gather_tier <= 7 and settlement is null`);
  const cities = await sql(`select z.id, z.region, r.side, exists (select 1 from public.sides s where s.capital = z.name) capital from public.zones z join public.regions r on r.id = z.region join public.sides s on s.id = r.side and s.kind in ('kingdom', 'neutral') where z.city and z.settlement is null`);
  const far = [], atTheGate = [];
  for (const side of new Set(cities.map((c) => c.side))) {
    const own = cities.filter((c) => c.side === side), may = (l) => lands[l].home && (!lands[l].side || lands[l].side === side);
    const secs = new Map();   // site -> seconds from the nearest city of the side
    for (const c of own) {
      const near = walk(paths, [[c.id, 0]]), land = walk(roads, [[c.region, near.get(lands[c.region].entry) ?? 0]], may);
      for (const z of sites) {
        const t = Math.min(z.region === c.region ? near.get(z.id) ?? Infinity : Infinity, (land.get(z.region) ?? Infinity) + (fromEntry(z.region).get(z.id) ?? Infinity));
        if (t < (secs.get(z.id) ?? Infinity)) secs.set(z.id, t);
        if (c.capital && z.tier === 2 && t <= 300) atTheGate.push(`${side} ${z.gather}`);
      }
    }
    for (const gather of ['mine', 'forest', 'herbs']) for (let tier = 1; tier <= 7; tier++) {
      const best = Math.min(...sites.filter((z) => z.gather === gather && z.tier === tier).map((z) => secs.get(z.id) ?? Infinity));
      if (best > 5400) far.push(`${side} ${gather} ${tier}: ${Math.round(best / 60)} min`);
    }
  }
  assert.deepEqual(far, []);
  assert.equal(new Set(atTheGate).size, 21, 'iron, oak and bloodmoss are five minutes from the gate of each of the seven capitals at most');
});

// ---------------------------------------------------------------- a bout among friends
test('two of one party fight a duel, the others look on, and the party stays', async () => {
  const [a, b, c] = [await Player.create('Boutera'), await Player.create('Bouterb'), await Player.create('Bouterc')];
  for (const x of [b, c]) {
    await a.call('party_invite', { p_name: (await x.hero()).name });
    await x.call('party_accept', { p_party: (await x.call('party_state')).invites[0].party_id });
  }
  const id = await a.call('pvp_challenge', { p_target: b.heroId, p_stake: 0 });
  const row = async () => (await sql('select side_a, side_b, kind, status, live from public.pvp_fights where id = $1', [id]))[0];
  assert.deepEqual(await row(), { side_a: [a.heroId], side_b: [b.heroId], kind: '1v1', status: 'pending', live: false });
  await b.call('pvp_accept', { p_id: id });
  assert.deepEqual(await row(), { side_a: [a.heroId], side_b: [b.heroId], kind: '1v1', status: 'active', live: true });
  assert.equal((await c.hero()).action, null, 'the third one is free');
  assert.equal((await a.call('party_state')).party.members.length, 3);
});

test('who joins the party of the challenger before answering fights alone too', async () => {
  const [a, b, c] = [await Player.create('Latera'), await Player.create('Laterb'), await Player.create('Laterc')];
  const join = async (x) => { await a.call('party_invite', { p_name: (await x.hero()).name }); await x.call('party_accept', { p_party: (await x.call('party_state')).invites[0].party_id }); };
  await join(c);
  const id = await a.call('pvp_challenge', { p_target: b.heroId, p_stake: 0 });
  assert.equal((await sql('select kind from public.pvp_fights where id = $1', [id]))[0].kind, 'party_v_one');
  await join(b);
  await b.call('pvp_accept', { p_id: id });
  assert.deepEqual((await sql('select side_a, side_b, kind from public.pvp_fights where id = $1', [id]))[0], { side_a: [a.heroId], side_b: [b.heroId], kind: '1v1' });
});
