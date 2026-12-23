// v0.38.8: Worldsend. Chains hold the pieces of the world together, and the wind decides who gets across; its giants chain heroes together and break the ground.
// Also here: the galleon of a guild, and the Leviathan, which has one body for all the ships that come.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, GameError, sql, clime } from './helpers.mjs';
import { chainCourse, chainFrom, chainPace, chainWait, rimOpen, windAt, windsOf, windUntil } from '../../src/lib/chains.ts';
import { GIANT, giantView } from '../../src/lib/giants.ts';

useDb();

const one = async (q, v = []) => Object.values((await sql(q, v))[0])[0];
const row = async (q, v = []) => (await sql(q, v))[0];
const code = (e) => { assert.ok(e instanceof GameError, String(e)); return JSON.parse(e.details ?? '{}').k; };
const fails = (promise, k) => assert.rejects(promise, (e) => { assert.equal(code(e), k, e.message); return true; });
/** The wind blows this way, whatever the hour. */
const wind = (w) => sql(`create or replace function public.sea_wind(t timestamptz) returns int language sql stable as $$ select ${w} $$`);
/** Six winds from the turn of now() on, one after the other. */
const winds = (list) => sql(`create or replace function public.sea_wind(t timestamptz) returns int language sql stable as $$ select (array[${list}])[1 + greatest(0, least(${list.length - 1}, floor(extract(epoch from t) / 5400) - floor(extract(epoch from now()) / 5400)))::int] $$`);
const PORT = 'we_tether';
async function hero(name, zone) {
  const p = await Player.create(name);
  await sql(`update public.characters set class = 'warden', level = 70, str = 300, vit = 300, gold = 1000000, city_spot = null where id = $1`, [p.heroId]);
  await sql(`select public.set_hp($1, 1000000000)`, [p.heroId]);
  if (zone) await p.moveTo(zone);
  return p;
}
async function party(...ps) {
  const id = await one(`insert into public.parties (leader_id) values ($1) returning id`, [ps[0].heroId]);
  await sql(`delete from public.party_members where character_id = any($1)`, [ps.map((p) => p.heroId)]);
  for (const p of ps) await sql(`insert into public.party_members (party_id, character_id) values ($1, $2)`, [id, p.heroId]);
}
const group = (p) => row(`select g.* from public.party_fights g join public.battles b on b.group_id = g.id where b.character_id = $1 order by g.id desc limit 1`, [p.heroId]);
const mine = (p) => row(`select * from public.battles where character_id = $1 order by started_at desc, id desc limit 1`, [p.heroId]);
const lost = async (p) => 1000000 - (await mine(p)).hero_hp;
const giantAt = (trick) => row(`select * from public.monsters where kind = 'normal' and $1 = any(tricks) order by level, id limit 1`, [trick]);
/** Heroes of 1,000,000 health in plain skin against a giant that only does what this test asks for. */
async function stage(g, turn, gi) {
  await sql(`update public.party_fights set turn = $2, strikes = 0, monster_heavy = null, stunned = false, m_weak_turns = 0, m_state = jsonb_build_object('gi', $3::jsonb), monster_hp = 1000000000, monster_max_hp = 1000000000 where id = $1`, [g.id, turn, JSON.stringify({ tr: [], ...gi })]);
  await sql(`update public.battles set turn = $2, guarding = false, swings_left = 1, swings_total = 1, hero_hp = 1000000, hero_max_hp = 1000000, shield = 0, distance = 0, monster_hp = 1000000000, monster_max_hp = 1000000000, m_state = jsonb_build_object('gi', $3::jsonb),
    h_state = h_state - 'an' - 'daze' - 'grip' - 'enfeeble' - 'enfeeble_p', pets = '[]', hero = hero || '{"dodge": 0, "block": 0, "thorns": 0, "regen": 0, "armor": 0, "def": 0, "resist": {}, "dmg_red": 0}' where group_id = $1 and status = 'active'`, [g.id, turn, JSON.stringify({ tr: [], ...gi })]);
}
async function fight(trick, n, name) {
  const m = await giantAt(trick), ps = [];
  for (let i = 0; i < n; i++) ps.push(await hero(`${name}${'abcdefgh'[i]}`, m.zone_id));
  await party(...ps);
  await ps[0].call('party_start_fight', { p_monster: m.id });
  return { ps, g: await group(ps[0]) };
}
const turnOf = async (ps, acts) => { for (const [i, p] of ps.entries()) await p.call('fight_action', { p_action: acts[i] ?? 'skip' }); };

test('the client reads the wind over a chain as the server does', async () => {
  await clime({ on: true });
  for (let c = 0; c < 8; c++) for (let w = 0; w < 8; w++) {
    assert.equal(chainCourse(c, w), await one(`select public.chain_course($1, $2)`, [c, w]), `chain ${c}, wind ${w}`);
    assert.equal(rimOpen(c, w), await one(`select public.rim_open($1, $2)`, [c, w]), `rim ${c}, wind ${w}`);
  }
  assert.deepEqual([rimOpen(null, 3), await one(`select public.rim_open(null, 3)`)], [false, false]);
  const p = await hero('Windreader');
  for (const list of [[2, 6, 2, 2, 2], [0, 0, 0, 0, 0], [2, 2, 0, 0, 0], [6, 4, 4, 4, 4], [4, 2, 2, 0, 1]]) {
    await winds(list);
    const map = await p.call('clime_map'), w = windsOf(map);
    assert.deepEqual(map.winds, list);
    const now = Date.parse(await one(`select now()`));
    for (const chain of [0, 1, 2, 5]) for (const after of [0, 3000, 5400, 9000]) {
      const at = now + after * 1000, iso = new Date(at).toISOString();
      const [s] = await sql(`select public.sea_wind($1::timestamptz) w, extract(epoch from public.wind_until($1::timestamptz))::float8 * 1000 u, public.chain_wait($2, $1::timestamptz)::float8 h, public.chain_pace($2, $1::timestamptz)::float8 p`, [iso, chain]);
      assert.equal(windAt(w, at), s.w); assert.equal(windUntil(w, at), s.u);
      assert.ok(Math.abs(chainWait(chain, w, at) - s.h) < 1, `${list}, chain ${chain}, +${after}: ${chainWait(chain, w, at)} and ${s.h}`);
      assert.equal(chainPace(chain, w, at), s.p);
    }
  }
  assert.deepEqual([chainWait(null, null, 0), chainPace(null, null, 0), chainFrom({ a: 'x', chain: 1 }, 'x'), chainFrom({ a: 'x', chain: 1 }, 'y'), chainFrom({ a: 'x' }, 'x')], [0, 1, 1, 5, null]);
});

test('over a chain: quicker with the wind, slower against it, and nobody walks while it blows across', async () => {
  const road = await row(`select r.*, a.entry from_place from public.region_roads r join public.regions a on a.id = r.a where r.chain is not null order by r.a, r.b limit 1`);
  const p = await hero('Chainwalker', road.from_place);
  await sql(`update public.characters set discovered = discovered || (select array_agg(id) from public.zones where region in ($2, $3)) where id = $1`, [p.heroId, road.a, road.b]);
  const go = async (w) => {
    await wind(w);
    await sql(`update public.characters set action = null, action_ends_at = null, location = $2 where id = $1`, [p.heroId, road.from_place]);
    await sql(`delete from public.adventure_log where character_id = $1`, [p.heroId]);
    const secs = await one(`select extract(epoch from public.journey_leg_untolled($1, $2, now()) - now())::float8`, [p.heroId, road.b]);
    return { secs, waits: await one(`select exists (select 1 from public.adventure_log where character_id = $1 and body like 'The wind blows across the chain%')`, [p.heroId]) };
  };
  const behind = await go(road.chain), against = await go((road.chain + 4) % 8), across = await go((road.chain + 2) % 8);
  assert.ok(Math.abs(against.secs / behind.secs - 1.25 / 0.75) < 0.02, JSON.stringify([behind, against]));
  assert.deepEqual([behind.waits, against.waits, across.waits], [false, false, true]);
  // It never turns: after three winds they go anyway.
  assert.ok(across.secs > 2 * 5400 && across.secs < 3 * 5400 + against.secs + 1, `${across.secs}`);
  // And a road without a chain does not care.
  const plain = await row(`select r.*, a.entry from_place from public.region_roads r join public.regions a on a.id = r.a where r.chain is null and r.a like 'we\\_%' order by r.a limit 1`);
  assert.deepEqual([await one(`select public.chain_wait(null, now())::float8`), await one(`select public.chain_pace(null, now())::float8`), plain.chain], [0, 1, null]);
});

test('walking over chains is an errand of the board in Brink', async () => {
  const road = await row(`select r.*, a.entry from_place from public.region_roads r join public.regions a on a.id = r.a where r.chain is not null order by r.a, r.b limit 1`);
  const p = await hero('Errandwalker', road.from_place);
  await wind(road.chain);
  await sql(`insert into public.character_quests (character_id, quest_id, status) values ($1, 'chains_worldsend', 'active')`, [p.heroId]);
  await one(`select public.journey_leg_untolled($1, $2, now())`, [p.heroId, road.b]);
  assert.equal(await one(`select progress from public.character_quests where character_id = $1 and quest_id = 'chains_worldsend'`, [p.heroId]), 1);
  const posts = await one(`select public.board_posts(70, null, $1)`, [PORT]);
  const kinds = await sql(`select kind, count(*)::int n from public.quests where id = any($1) group by 1 order by 1`, [posts]);
  assert.deepEqual(Object.fromEntries(kinds.map((k) => [k.kind, k.n])), { do: 1, kill: 12, land: 12 });
});

test('when the wind blows in over the edge, twice as much is found there', async () => {
  const r = await row(`select id, rim from public.regions where rim is not null order by id limit 1`), inland = await one(`select id from public.regions where continent = 'worldsend' and rim is null order by id limit 1`);
  await wind((r.rim + 4) % 8);
  assert.deepEqual([Number(await one(`select public.beat_rich($1, now())`, [r.id])) > 0, Number(await one(`select public.beat_rich($1, now())`, [inland]))], [true, 0]);
  await wind(r.rim);
  assert.equal(Number(await one(`select public.beat_rich($1, now())`, [r.id])), 0, 'it blows out');
});

test('the chain: exactly one of the two has to Defend', async () => {
  assert.deepEqual([GIANT.chain, GIANT.ledge], [Number(await one(`select public.ct('giant_chain')`)), Number(await one(`select public.ct('giant_ledge')`))]);
  const { ps, g } = await fight('chain', 3, 'Chained'), [a, b, c] = ps, ch = [[a.heroId, b.heroId]];
  await stage(g, 3, { cn: 3, ch });
  assert.deepEqual(giantView({ tr: [], cn: 3, ch }, 3, 1, 1, true, 3).chains, ch);
  await turnOf(ps, ['guard', 'skip', 'skip']);
  assert.deepEqual([await lost(a), await lost(b), await lost(c)], [0, 0, 0], 'one holds, the other strikes');
  assert.ok((await group(a)).log.some((l) => l.k === 'l_gi_chain_ok'));
  await stage(g, 3, { cn: 3, ch });
  await turnOf(ps, ['skip', 'skip', 'guard']);
  const [x, y, z] = [await lost(a), await lost(b), await lost(c)];
  assert.ok(x > 300000 && x <= 455000 && y > 300000 && y <= 455000 && z === 0, `${[x, y, z]}`);
  await stage(g, 3, { cn: 3, ch });
  await turnOf(ps, ['guard', 'guard', 'skip']);
  const both = await lost(a);
  assert.ok(both > 0 && both < x, `both Defend: ${both}, neither: ${x}`);
  assert.ok((await group(a)).log.some((l) => l.k === 'l_gi_chain_bad'));
  // It is over when the turn is: the next one is a turn like any other.
  assert.equal((await group(a)).m_state.gi.ch ?? null, null);
});

test('the breaking ground: half of the heroes hold it', async () => {
  const { ps, g } = await fight('ledge', 4, 'Ledge'), [a, b, c, d] = ps;
  const need = () => one(`select public.gi_stand(g) from public.party_fights g where id = $1`, [g.id]);
  assert.equal(await need(), giantView({ tr: [], lg: 6 }, 6, 1, 1, true, 4).ledge.need);
  await stage(g, 6, { lg: 6 });
  await turnOf(ps, ['guard', 'guard', 'skip', 'skip']);
  assert.deepEqual([await lost(a), await lost(b), await lost(c), await lost(d)], [0, 0, 0, 0]);
  await stage(g, 6, { lg: 6 });
  await turnOf(ps, ['guard', 'skip', 'skip', 'skip']);
  assert.equal(await lost(a), 0, 'on their knees already');
  for (const p of [b, c, d]) assert.ok(await lost(p) > 330000 && await lost(p) <= 505000, `${await lost(p)}`);
});

test('Group Auto-Battle knows who holds and who strikes', async () => {
  const { ps, g } = await fight('chain', 4, 'Autochain');
  const duty = async () => Object.fromEntries((await sql(`select b.character_id c, public.gi_duty(g, b.character_id) d from public.party_fights g join public.battles b on b.group_id = g.id where g.id = $1`, [g.id])).map((r) => [r.c, r.d]));
  await stage(g, 3, { cn: 3, ch: [[ps[0].heroId, ps[1].heroId]] });
  let d = await duty();
  assert.deepEqual([[d[ps[0].heroId], d[ps[1].heroId]].sort(), d[ps[2].heroId], d[ps[3].heroId]], [['free', 'hold'], null, null]);
  await sql(`update public.battles set guarding = true where group_id = $1 and character_id = $2`, [g.id, ps[1].heroId]);
  d = await duty();
  assert.deepEqual([d[ps[0].heroId], d[ps[1].heroId]], ['free', 'hold'], 'whoever holds already goes on');
  await stage(g, 6, { lg: 6 });
  assert.equal(Object.values(await duty()).filter((x) => x === 'hold').length, 2);
  await stage(g, 2, {});
  assert.deepEqual(Object.values(await duty()), [null, null, null, null]);
});

test('the land: 130 lands, one harbour, seven villages, and every one of them can be walked to', async () => {
  const [r] = await sql(`select count(*)::int n, min(min_level) lo, max(min_level) hi, bool_and(side is null and not contestable and open) free, min(gloom) near, count(rim)::int rims from public.regions where continent = 'worldsend'`);
  assert.deepEqual([r.n, r.lo, r.hi, r.free, r.rims], [130, 91, 100, true, 28]);
  assert.ok(r.near >= 1);
  assert.equal(await one(`with recursive s(id) as (select $1::text union select case when x.a = s.id then x.b else x.a end from public.region_roads x join s on s.id in (x.a, x.b)) select count(*)::int from s`, [PORT]), 130);
  assert.equal(await one(`select count(*)::int from public.region_roads where chain is not null`), 42);
  const bad = await sql(`select r.id from public.regions r where r.continent = 'worldsend' and (
      (select count(*) from public.monsters m where m.zone_id = r.entry and m.kind = 'normal' and cardinality(m.tricks) between 1 and 4) <> 2
      or (select count(*) from public.monsters m where m.zone_id = r.entry and m.kind = 'aggressive' and cardinality(m.tricks) = 0 and m.level <= 82) <> 1
      or (select count(*) from public.monsters m where m.zone_id = r.entry and m.kind = 'boss' and cardinality(m.tricks) >= 3 and m.phase2 is not null) <> 1
      or (select count(*) from public.zones z where z.region = r.id and z.gather is not null and z.gather_tier = 18 and z.site = 'wild' and z.roam = r.entry) <> 3
      or exists (select 1 from public.zones z where z.region = r.id and not exists (select 1 from public.place_spots s where s.key = z.id))
      or r.hearth is null or not exists (select 1 from public.zones z join public.regions h on h.id = z.region where z.id = r.hearth and h.continent = 'worldsend')
      or r.owner_ref is distinct from (select m.id from public.monsters m where m.zone_id = r.entry and m.kind = 'boss')
      or (select count(*) from public.quests q where q.land = r.id and q.kind <> 'do') <> 2
      or not exists (select 1 from public.zone_loot l where l.zone_id = r.entry and l.item_id like 'we\\_%'))`);
  assert.deepEqual(bad, []);
  assert.equal(await one(`select count(*)::int from public.zones z join public.regions r on r.id = z.region where r.continent = 'worldsend' and (z.trade is not null or z.city) and exists (select 1 from public.hearths h where h.zone = z.id)`), 8);
  const [w] = await sql(`select count(distinct s)::int lands, min(w.kind) kind, min(w.level) level from public.sea_waters w cross join unnest(w.shore) s where s like 'we\\_%'`);
  assert.deepEqual([w.lands, w.kind, w.level], [18, 4, 70], 'the edge of the world, for the strongest ships');
  assert.ok(await one(`select public.isle_land($1)`, [PORT]));
  const last = await row(`select m.level, m.tricks, m.name from public.monsters m join public.zones z on z.id = m.zone_id join public.regions r on r.id = z.region where r.name = 'World''s End' and m.kind = 'boss'`);
  assert.deepEqual([last.name, last.level, last.tricks.length], ['The Last Titan', 100, 7]);
});

test('what it leaves: the materials of item level 90 and pieces of level 90, and they lie nowhere else', async () => {
  assert.equal(await one(`select public.foe_tier(m.id, m.level) from public.monsters m join public.zones z on z.id = m.zone_id where z.region = $1 and m.kind = 'normal' limit 1`, [PORT]), 18);
  const it = await sql(`select id, min_level, slot, atk, spell_power, str + dex + agi + intellect + spirit + vit + resolve pts, value from public.item_templates where id like 'we\\_%' and base_id is null`);
  assert.equal(it.length, 75);
  for (const x of it) assert.ok(x.min_level === 90 && x.pts > 0 && x.value > 100 && (x.slot !== 'weapon' || x.atk > 0 || Number(x.spell_power) > 0), JSON.stringify(x));
  assert.deepEqual(await sql(`select id from public.item_templates t where id like 'we\\_%' and base_id is null and not exists (select 1 from public.monster_loot l where l.item_id = t.id) and not exists (select 1 from public.zone_loot l where l.item_id = t.id)
    and not exists (select 1 from public.maw_pieces l where l.item_id = t.id)`), []);
  assert.equal(await one(`select count(*)::int from public.maw_pieces`), 5);
  const p = await hero('Deepdigger');
  for (let i = 0; i < 12; i++) await sql(`select public.deep_hoard($1, 70, 7)`, [p.heroId]);
  assert.deepEqual((await sql(`select distinct r.tier from public.character_resources c join public.resources r on r.id = c.resource_id where c.character_id = $1`, [p.heroId])).map((x) => x.tier), [15]);
});

// ---- the galleon ----
const PARTS = { plank: 'plank_9', ingot: 'ingot_9', leather: 'leather_9', cutgem: 'cutgem_2', herb: 'herb_1' };
async function guild(...ps) {
  const id = await one(`insert into public.guilds (name, tag, treasury) values ('The Long Rope', 'ROPE', 1000000) returning id`);
  for (const [i, p] of ps.entries()) await sql(`insert into public.guild_members (guild_id, character_id, rank) values ($1, $2, $3)`, [id, p.heroId, i === 0 ? 'leader' : i === 1 ? 'officer' : 'member']);
  return id;
}
async function yard(p, spot = 'shipyard') {
  await sql(`update public.characters set location = 'mosshithe', action = null, action_ends_at = null where id = $1`, [p.heroId]);
  await sql(`update public.characters set city_spot = $2 where id = $1`, [p.heroId, `mosshithe_${spot}`]);
}
const licence = async (p, xp = 100000000) => { await sql(`insert into public.ship_licences (character_id, paid) values ($1, 25000) on conflict do nothing`, [p.heroId]); await sql(`insert into public.sea_log (character_id, xp) values ($1, $2) on conflict (character_id) do update set xp = excluded.xp`, [p.heroId, xp]); };
const treasury = async (g) => Number(await one(`select treasury from public.guilds where id = $1`, [g]));
const ship = (id) => row(`select * from public.ships where id = $1`, [id]);
/** The galleon of a guild, finished, in the harbour of Mosshithe or on a water. */
async function galleon(g, owner, water = null, more = {}) {
  const id = Number(await one(`insert into public.ships (owner_id, guild_id, name, hull, build, parts, state, city, water, hp, sailors, rations, guns, gun_metal)
    select $1, $2, 'Hold Fast', 'galleon', 'even', $3::jsonb, case when $4::int is null then 'docked' else 'anchored' end, case when $4::int is null then 'mosshithe' end, $4::int, (sp ->> 'hp')::numeric, (sp ->> 'sailors')::int, 900, 'cannon', 'ingot_17' from public.ship_spec('galleon', 'even', $3::jsonb) sp returning id`,
  [owner.heroId, g, JSON.stringify({ ...PARTS, ...more }), water]));
  return id;
}
async function aboard(id, water, ...ps) {
  for (const p of ps) {
    await sql(`insert into public.ship_aboard (character_id, ship_id) values ($1, $2)`, [p.heroId, id]);
    await sql(`update public.characters set location = 'sea_' || $2::int, city_spot = null, action = null, action_ends_at = null, seen_at = now() where id = $1`, [p.heroId, water]);
  }
}

test('a guild builds one galleon with the money of the guild, and everybody brings materials', async () => {
  const [a, b, c, d] = [await hero('Ropeleader'), await hero('Ropeofficer'), await hero('Ropemember'), await hero('Noguildhero')];
  const g = await guild(a, b, c);
  for (const p of [a, b, c, d]) { await yard(p); await licence(p); }
  const begin = (p) => p.call('ship_begin', { p_name: 'Hold Fast', p_hull: 'galleon', p_build: 'even', p_parts: PARTS });
  await assert.rejects(begin(d)); await assert.rejects(begin(c), 'a member may not');
  await sql(`update public.guilds set treasury = 5 where id = $1`, [g]);
  await fails(begin(b), 'e_galleon_gold');
  await sql(`update public.guilds set treasury = 1000000 where id = $1`, [g]);
  const before = (await b.hero()).gold, id = Number(await begin(b));
  assert.deepEqual([await treasury(g), (await b.hero()).gold], [400000, before]);
  await fails(begin(a), 'e_galleon_one');
  // It does not count towards the three ships of a captain.
  const own = await b.call('ship_begin', { p_name: 'Small One', p_hull: 'skiff', p_build: 'even', p_parts: { ...PARTS, plank: 'plank_1' } });
  assert.ok(own);
  // A member brings some.
  await sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, 'plank_9', 100)`, [c.heroId]);
  const seen = (await c.call('ship_state')).here.find((s) => s.id === id);
  assert.deepEqual([seen.guild.tag, seen.helm, seen.mine], ['ROPE', false, false]);
  await c.call('ship_give', { p_ship: id, p_goods: { plank_9: 100 } });
  assert.equal((await ship(id)).need.plank_9, 1300);
  await assert.rejects(d.call('ship_give', { p_ship: id, p_goods: { plank_9: 1 } }), 'not in the guild');
  // Only the leader gives it up: materials into the store, half of the gold into the treasury.
  await assert.rejects(b.call('ship_break', { p_ship: id }));
  await sql(`update public.ships set owner_id = $2 where id = $1`, [id, a.heroId]);
  await a.call('ship_break', { p_ship: id });
  assert.equal(await treasury(g), 700000);
  assert.equal(Number(await one(`select qty from public.guild_resources where guild_id = $1 and resource_id = 'plank_9'`, [g])), 100);
});

test('the helm goes from hand to hand, and the cargo into the store of the guild', async () => {
  const [a, b, c, d] = [await hero('Helmleader'), await hero('Helmofficer'), await hero('Helmmember'), await hero('Helmstranger')];
  const g = await guild(a, b, c), id = await galleon(g, a);
  for (const p of [a, b, c, d]) await yard(p, 'harbour');
  await fails(c.call('ship_helm', { p_ship: id }), 'e_galleon_helm');
  await fails(d.call('ship_helm', { p_ship: id }), 'e_galleon_helm');
  await b.call('ship_helm', { p_ship: id });
  assert.equal((await ship(id)).owner_id, b.heroId);
  assert.equal((await a.call('ship_state')).galleon.id, id, 'the others still see where it is');
  await sql(`insert into public.ship_goods values ($1, 'ore_1', 700)`, [id]);
  await assert.rejects(d.call('ship_store', { p_ship: id }));
  assert.equal(Number((await c.call('ship_store', { p_ship: id })).moved), 700);
  assert.equal(Number(await one(`select qty from public.guild_resources where guild_id = $1 and resource_id = 'ore_1'`, [g])), 700);
  await fails(c.call('ship_store', { p_ship: id }), 'e_galleon_empty');
  // A member may come aboard, a stranger may not, even when the ship is open to all.
  await sql(`update public.ships set open_to = 'all' where id = $1`, [id]);
  await assert.rejects(d.call('ship_board', { p_ship: id }));
  await c.call('ship_board', { p_ship: id });
  // Who leaves the guild leaves the helm.
  await sql(`delete from public.guild_members where character_id = $1`, [b.heroId]);
  assert.equal((await ship(id)).owner_id, a.heroId);
  await sql(`delete from public.guild_members where character_id = $1`, [c.heroId]);
  assert.equal(await one(`select count(*)::int from public.ship_aboard where ship_id = $1`, [id]), 0, 'and the deck');
  // The guild is gone: whoever has the helm keeps the ship.
  await sql(`delete from public.guilds where id = $1`, [g]);
  assert.deepEqual([(await ship(id)).owner_id, (await ship(id)).guild_id], [a.heroId, null]);
});

test('a hero who is deleted does not take the galleon along', async () => {
  const [a, b] = [await hero('Goneleader'), await hero('Goneofficer')];
  const g = await guild(a, b), id = await galleon(g, b);
  await sql(`delete from public.characters where id = $1`, [b.heroId]);
  assert.equal((await ship(id)).owner_id, a.heroId);
});

// ---- the Leviathan ----
const MAW = 420;
/** The hour of the Leviathan: this many minutes after it came up. */
async function maw(minutes) {
  await sql(`create or replace function public.leviathan_no(t timestamptz) returns bigint language sql stable as $$ select case when ${minutes} < 120 then floor(extract(epoch from now()) / 21600)::bigint end $$`);
  await sql(`insert into public.leviathans (id, rises_at, dives_at, hp, hp_max) select floor(extract(epoch from now()) / 21600), now() - $1 * interval '1 minute', now() + (120 - $1) * interval '1 minute', hull, hull from public.sea_foes where id = 'leviathan'
    on conflict (id) do update set dives_at = excluded.dives_at`, [minutes]);
}
const sea = (id) => row(`select * from public.sea_battles where ship_id = $1 order by id desc limit 1`, [id]);
const beast = () => row(`select * from public.leviathans order by id desc limit 1`);
const order = async (p, id, orders = {}) => p.call('sea_order', { p_turn: (await sea(id)).st.turn, p_orders: { helm: 'side', guns: 'round', deck: 'fix', ...orders } });
const keep = (id, st) => sql(`update public.sea_battles set st = st || $2::jsonb where ship_id = $1 and status <> 'over'`, [id, JSON.stringify(st)]);

test('the Leviathan comes up every six hours and stays for two', async () => {
  const at = (h, m = 0) => one(`select public.leviathan_no($1::timestamptz)`, [new Date(Date.UTC(2026, 11, 24, h, m)).toISOString()]);
  assert.ok(await at(0) != null && await at(1, 59) === await at(0));
  assert.deepEqual([await at(2), await at(5, 59)], [null, null]);
  assert.equal(Number(await at(6)), Number(await at(0)) + 1);
  assert.equal(await one(`select kind from public.sea_waters where id = $1`, [MAW]), 4);
  assert.equal(await one(`select name from public.zones where id = 'sea_' || $1::int`, [MAW]), 'The Maw');
});

test('two ships, one beast: what one takes is gone for the other, and both get a share', async () => {
  await maw(10);
  const [a, b] = [await hero('Mawfirst'), await hero('Mawsecond')];
  const s1 = await galleon(null, a, MAW), s2 = await galleon(null, b, MAW);
  await aboard(s1, MAW, a); await aboard(s2, MAW, b);
  const see = await a.call('ship_state');
  assert.deepEqual([see.sights[MAW].k, see.sights[MAW].foe, see.leviathan.up, see.leviathan.water], ['maw', 'leviathan', true, MAW]);
  await a.call('sea_attack');
  await b.call('sea_attack');
  const full = Number((await beast()).hp_max);
  assert.equal(full, 3500);
  await keep(s1, { plan: 'rise', d: 3 }); await order(a, s1);
  const left = Number((await beast()).hp), hurt = full - left;
  assert.ok(hurt > 5, `${hurt}`);
  const seen = await b.call('sea_battle');
  assert.equal(seen.leviathan.ships.find((x) => x.id === s1).hurt, hurt);
  await keep(s2, { plan: 'rise', d: 3 }); await order(b, s2);
  assert.ok(Number((await sea(s2)).st.fh) < left, 'the second ship goes on where the first one was');
  // The last blow: the other ship learns of it, and has its share.
  await sql(`update public.leviathans set hp = 1`);
  await keep(s1, { plan: 'rise', d: 2, mh: 100 }); await order(a, s1);
  assert.deepEqual([(await sea(s1)).status, (await sea(s1)).st.end], ['over', 'dead']);
  assert.ok((await beast()).killed_at);
  await b.call('sea_battle');
  await sql(`select public.sea_step(id, now()) from public.sea_battles where ship_id = $1 and status = 'active'`, [s2]);
  assert.equal((await sea(s2)).st.end, 'dead');
  for (const s of [s1, s2]) {
    const goods = await sql(`select r.tier, g.qty from public.ship_goods g join public.resources r on r.id = g.resource_id where g.ship_id = $1`, [s]);
    assert.ok(goods.length > 0 && goods.every((x) => x.tier === 18 && x.qty > 0), JSON.stringify(goods));
  }
  assert.equal(await one(`select count(*)::int from public.leviathan_ships where not paid`), 0);
  const gone = await a.call('ship_state');
  assert.deepEqual([gone.leviathan.up, gone.sights[MAW]?.k === 'maw'], [false, false], 'and nobody finds it there again before it comes up');
});

test('a ship that had to leave gets its share when the others finish it, and only then', async () => {
  await maw(10);
  const [a, b] = [await hero('Mawleaver'), await hero('Mawidler')];
  const s1 = await galleon(null, a, MAW), s2 = await galleon(null, b, MAW);
  await aboard(s1, MAW, a); await aboard(s2, MAW, b);
  await a.call('sea_attack');
  await b.call('sea_attack');
  await keep(s1, { plan: 'rise', d: 3 }); await order(a, s1);
  await keep(s1, { mh: 1, d: 0, plan: 'bite' }); await order(a, s1, { deck: 'mend' });
  assert.deepEqual([(await sea(s1)).status, (await sea(s1)).st.end], ['over', 'lost']);
  await a.call('sync');
  assert.equal(await one(`select count(*)::int from public.ship_goods where ship_id = $1`, [s1]), 0, 'it is not dead yet');
  await sql(`update public.leviathans set hp = 0, killed_at = now()`);
  await a.call('sync');
  assert.ok(await one(`select coalesce(sum(qty), 0)::int from public.ship_goods where ship_id = $1`, [s1]) > 0);
  // Whoever never hurt it has nothing to share.
  await sql(`select public.sea_step(id, now()) from public.sea_battles where ship_id = $1 and status = 'active'`, [s2]);
  assert.equal(await one(`select count(*)::int from public.ship_goods where ship_id = $1`, [s2]), 0);
});

test('it dives with its wounds, and nobody gets anything', async () => {
  await maw(10);
  const a = await hero('Mawlate'), s = await galleon(null, a, MAW);
  await aboard(s, MAW, a);
  await a.call('sea_attack');
  await keep(s, { plan: 'rise', d: 3 }); await order(a, s);
  await sql(`update public.leviathans set dives_at = now() - interval '1 second'`);
  await maw(130);
  await order(a, s);
  assert.deepEqual([(await sea(s)).status, (await sea(s)).st.end], ['over', 'gone']);
  await a.call('sync');
  assert.equal(await one(`select count(*)::int from public.ship_goods where ship_id = $1`, [s]), 0);
  assert.deepEqual([(await a.call('ship_state')).leviathan.up, (await a.call('ship_state')).sights[MAW]?.k === 'maw'], [false, false]);
});

test('the Maw opens: near is terrible, far is only nearer; without orders the mates turn round', async () => {
  await maw(10);
  const a = await hero('Mawopen'), s = await galleon(null, a, MAW);
  await aboard(s, MAW, a);
  await a.call('sea_attack');
  await keep(s, { plan: 'maw', d: 3, mh: 100 }); await order(a, s);
  let st = (await sea(s)).st;
  assert.deepEqual([st.mh, st.d], [100, 2]);
  await keep(s, { plan: 'maw', d: 1, mh: 100, held: false }); await order(a, s, { deck: 'brace' });
  st = (await sea(s)).st;
  assert.ok(st.mh < 92 && st.d === 0, JSON.stringify([st.mh, st.d]));
  await sql(`select public.sea_alone(id, now()) from public.sea_battles where ship_id = $1`, [s]);
  assert.deepEqual([(await sea(s)).status, (await sea(s)).st.end], ['over', 'fled']);
});

test('helpers of Worldsend are closed to players', async () => {
  const open = await sql(`select p.proname from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname ~ '^(galleon_|leviathan_|chain_|rim_|wind_until|gi_stand|gi_duty|giant_)' and has_function_privilege('authenticated', p.oid, 'execute')`);
  assert.deepEqual(open, []);
  for (const t of ['leviathans', 'leviathan_ships', 'maw_pieces']) assert.equal(await one(`select relrowsecurity from pg_class where oid = ('public.' || $1)::regclass`, [t]), true);
});
