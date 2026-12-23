// v0.38.2: Whalefall. Giants (counted for three heroes, the grip, the shared blow, the sweep, two must finish them), the land they live on, and the roads that open and close with the heart.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';
import { beatNo, beatOpen, beatUntil, beatWait } from '../../src/lib/beat.ts';
import { GIANT } from '../../src/lib/giants.ts';

useDb();

const one = async (q, v = []) => Object.values((await sql(q, v))[0])[0];
const code = (re) => (e) => re.test(`${typeof e.details === 'string' ? e.details : JSON.stringify(e.details)} ${e.message}`);
async function hero(name, zone) {
  const p = await Player.create(name);
  await sql(`update public.characters set class = 'warden', level = 70, str = 300, vit = 300, gold = 1000 where id = $1`, [p.heroId]);
  await sql(`select public.set_hp($1, 1000000000)`, [p.heroId]);
  if (zone) await p.moveTo(zone);
  return p;
}
async function party(...ps) {
  const [{ id }] = await sql(`insert into public.parties (leader_id) values ($1) returning id`, [ps[0].heroId]);
  await sql(`delete from public.party_members where character_id = any($1)`, [ps.map((p) => p.heroId)]);
  for (const p of ps) await sql(`insert into public.party_members (party_id, character_id) values ($1, $2)`, [id, p.heroId]);
}
const giantOf = async (zone, trick) => (await sql(`select * from public.monsters where zone_id = $1 and kind = 'normal' and $2 = any(tricks) order by id limit 1`, [zone, trick]))[0];
const placeWith = async (trick) => one(`select zone_id from public.monsters where kind = 'normal' and tricks @> array[$1] order by level, id limit 1`, [trick]);
const group = async (p) => (await sql(`select g.* from public.party_fights g join public.battles b on b.group_id = g.id where b.character_id = $1 order by g.id desc limit 1`, [p.heroId]))[0];
const mine = async (p) => (await sql(`select * from public.battles where character_id = $1 order by started_at desc, id desc limit 1`, [p.heroId]))[0];
/** Heroes of 1,000,000 health in plain skin against a giant that only does what this test asks for. */
async function stage(g, turn, gi, more = '') {
  await sql(`update public.party_fights set turn = $2, strikes = 0, monster_heavy = null, stunned = false, m_weak_turns = 0, m_state = jsonb_build_object('gi', $3::jsonb) ${more} where id = $1`, [g.id, turn, JSON.stringify({ tr: [], ...gi })]);
  await sql(`update public.battles set turn = $2, guarding = false, swings_left = 1, swings_total = 1, hero_hp = 1000000, hero_max_hp = 1000000, shield = 0, distance = 0, m_state = jsonb_build_object('gi', $3::jsonb), h_state = h_state - 'an' - 'daze' - 'grip',
    pets = '[]', hero = hero || '{"dodge": 0, "block": 0, "thorns": 0, "regen": 0, "armor": 0, "def": 0, "resist": {}, "dmg_red": 0}' where group_id = $1 and status = 'active'`, [g.id, turn, JSON.stringify({ tr: [], ...gi })]);
}
const lost = async (p) => 1000000 - (await mine(p)).hero_hp;

test('the client explains the giants with the numbers of the server', async () => {
  for (const [k, v] of Object.entries(GIANT)) assert.equal(Number(await one(`select val from public.combat_tune where key = $1`, [`giant_${k}`])), v, k);
});

test('a giant is only fought the party way, and always counts for three heroes at least', async () => {
  const z = await placeWith('blow'), m = await giantOf(z, 'blow');
  const a = await hero('Aloneone', z), b = await hero('Pairtwo', z), c = await hero('Pairthree', z);
  await assert.rejects(a.call('start_fight', { p_monster: m.id }), code(/e_giant_party/));
  await assert.rejects(a.call('start_auto', { p_monster: m.id }), code(/e_giant_auto/));
  await a.call('party_start_fight', { p_monster: m.id });
  let g = await group(a);
  assert.deepEqual([g.monster_max_hp, g.strikes, g.party_id], [Math.round(m.hp * 2.5), 2, null]);
  assert.equal(g.log[0].k, 'l_gi_faces');
  assert.equal((await a.call('party_state')).fight.id, Number(g.id), 'the fight window finds a fight without a party');
  await party(b, c);
  await b.call('party_start_fight', { p_monster: m.id });
  g = await group(b);
  assert.equal(g.monster_max_hp, Math.round(m.hp * 2.5), 'two heroes meet the same giant');
  assert.equal(await one(`select public.group_hp(m, 5) from public.monsters m where id = $1`, [m.id]), Math.round(m.hp * 4.75), 'a fifth hero counts double (v0.38.4)');
  // A usual monster is counted as before, and still needs somebody else for a party fight.
  assert.equal(await one(`select public.group_hp(m, 2)::float8 / m.hp from public.monsters m where id = 'bramble_wolf'`) > 1.7, true);
  const d = await hero('Wolfalone', 'mossy_hollow');
  await assert.rejects(d.call('party_start_fight', { p_monster: 'bramble_wolf' }), code(/e_are_not_in_party/));
});

test('the great blow is shared by everybody who defends', async () => {
  const z = await placeWith('blow'), m = await giantOf(z, 'blow');
  const a = await hero('Blowtarget', z), b = await hero('Blowsharer', z), c = await hero('Blowwatcher', z);
  await party(a, b, c);
  await a.call('party_start_fight', { p_monster: m.id });
  const g = await group(a);
  await stage(g, 5, { blow: a.heroId, bt: 5 });
  await a.call('fight_action', { p_action: 'skip' }); await b.call('fight_action', { p_action: 'skip' }); await c.call('fight_action', { p_action: 'skip' });
  const alone = await lost(a);
  assert.ok(alone > 900000 || (await mine(a)).status === 'lost', `alone it takes more than all: ${alone}`);
  assert.equal(await lost(b), 0); assert.equal(await lost(c), 0);
  const p = await hero('Sharetarget', z), q = await hero('Sharesecond', z), r = await hero('Sharethird', z);
  await party(p, q, r);
  await p.call('party_start_fight', { p_monster: m.id });
  const h = await group(p);
  await stage(h, 5, { blow: p.heroId, bt: 5 });
  for (const x of [p, q, r]) await x.call('fight_action', { p_action: 'guard' });
  const each = [await lost(p), await lost(q), await lost(r)];
  for (const x of each) assert.ok(x > 100000 && x < 1000000 * GIANT.blow / 3, `${each}`);
  assert.ok(Math.max(...each) - Math.min(...each) < 60000, `everybody takes the same: ${each}`);
  const log = (await group(p)).log.map((l) => l.k);
  assert.ok(log.includes('l_gi_share') && !log.includes('l_gi_alone'));
});

test('the sweep hits everybody', async () => {
  const z = await placeWith('sweep'), m = await giantOf(z, 'sweep');
  const a = await hero('Sweepone', z), b = await hero('Sweeptwo', z);
  await party(a, b);
  await a.call('party_start_fight', { p_monster: m.id });
  await stage(await group(a), 7, { sw: 7 });
  await a.call('fight_action', { p_action: 'skip' }); await b.call('fight_action', { p_action: 'guard' });
  const [x, y] = [await lost(a), await lost(b)];
  assert.ok(x > 200000 && x <= 500000 && y > 0 && y < x * 0.8, `${x} ${y}`);
});

test('the grip: the held hero cannot strike, and the others tear them loose', async () => {
  const z = await placeWith('grip'), m = await giantOf(z, 'grip');
  const a = await hero('Heldhero', z), b = await hero('Freeinghero', z);
  await party(a, b);
  await a.call('party_start_fight', { p_monster: m.id });
  const g = await group(a);
  const hold = async (hp) => {
    await stage(g, 2, { hold: a.heroId, hu: 3 }, `, monster_hp = ${hp}, monster_max_hp = ${hp}`);
    await sql(`update public.battles set monster_hp = ${hp}, monster_max_hp = ${hp} where group_id = $1`, [g.id]);
    await sql(`update public.battles set h_state = h_state || '{"grip": 1, "daze": 1}' where group_id = $1 and character_id = $2`, [g.id, a.heroId]);
  };
  await hold(1000000000);
  await assert.rejects(a.call('fight_action', { p_action: 'attack' }), code(/daz|grip|hold/i));
  await b.call('fight_action', { p_action: 'attack' });
  assert.equal((await group(a)).m_state.gi.hold, a.heroId, 'one blow against so much health is not enough');
  await a.call('fight_action', { p_action: 'guard' });
  assert.ok(await lost(a) > 0, 'the grip hurts');
  await hold(3000);
  await b.call('fight_action', { p_action: 'attack' });
  const f = await group(a);
  assert.ok(f.status !== 'active' || !f.m_state.gi.hold, 'torn loose');
  assert.ok(f.log.some((l) => l.k === 'l_gi_free') || f.status !== 'active');
});

test('two must finish it: struck down by one it gets up, once', async () => {
  const z = await placeWith('blow'), m = await giantOf(z, 'blow');
  const a = await hero('Lastone', z), b = await hero('Lasttwo', z);
  await party(a, b);
  await a.call('party_start_fight', { p_monster: m.id });
  const g = await group(a), low = async (gi) => { await stage(g, 3, gi, ', monster_hp = 1'); await sql(`update public.battles set monster_hp = 1 where group_id = $1`, [g.id]); };
  await low({});
  await a.call('fight_action', { p_action: 'attack' });
  let f = await group(a);
  assert.equal(f.status, 'active');
  assert.ok(f.monster_hp > 0.1 * f.monster_max_hp && f.monster_hp <= 0.16 * f.monster_max_hp, `${f.monster_hp}`);
  assert.equal(f.m_state.gi.up, true);
  assert.ok(f.log.some((l) => l.k === 'l_gi_up'));
  await low({ up: true });
  await a.call('fight_action', { p_action: 'attack' });
  f = await group(a);
  assert.equal(f.status, 'won', 'the second time it stays down');
  const spoils = await sql(`select r.tier, r.kind, cr.qty from public.character_resources cr join public.resources r on r.id = cr.resource_id where cr.character_id = any($1)`, [[a.heroId, b.heroId]]);
  for (const s of spoils) assert.equal(s.tier, 16, `${s.kind} of tier ${s.tier}`);
});

test('the land: 121 places on the body, one harbour, four villages, everything within reach of the harbour', async () => {
  const [r] = await sql(`select count(*)::int n, min(min_level) lo, max(min_level) hi, count(distinct beat)::int beats, bool_and(side is null and not contestable and open) free, min(gloom) near, max(gloom) far from public.regions where continent = 'whalefall'`);
  assert.deepEqual([r.n, r.lo, r.hi, r.beats, r.free], [121, 71, 80, 121, true]);
  assert.ok(r.near >= 1 && r.far <= 8, JSON.stringify(r));
  const reach = (open) => one(`with recursive s(id) as (select 'wf_ribsend' union select case when x.a = s.id then x.b else x.a end from public.region_roads x join s on s.id in (x.a, x.b) ${open ? 'where x.beat is null' : ''}) select count(*)::int from s`);
  assert.equal(await reach(false), 121);
  assert.equal(await reach(true), 121, 'from every land one way to the harbour never closes');
  assert.equal(await one(`select count(*)::int from public.region_roads x join public.regions a on a.id = x.a join public.regions b on b.id = x.b where (a.continent = 'whalefall') <> (b.continent = 'whalefall')`), 0, 'no road leads there');
  const bad = await sql(`select r.id from public.regions r where r.continent = 'whalefall' and (
      (select count(*) from public.monsters m where m.zone_id = r.entry and m.kind = 'normal' and cardinality(m.tricks) between 1 and 3) <> 2
      or (select count(*) from public.monsters m where m.zone_id = r.entry and m.kind = 'aggressive' and cardinality(m.tricks) = 0 and m.level <= 74) <> 1
      or (select count(*) from public.monsters m where m.zone_id = r.entry and m.kind = 'boss' and cardinality(m.tricks) = 3 and m.phase2 is not null) <> 1
      or (select count(*) from public.zones z where z.region = r.id and z.gather is not null and z.gather_tier = 16 and z.site = 'wild' and z.roam = r.entry) <> 3
      or exists (select 1 from public.zones z where z.region = r.id and not exists (select 1 from public.place_spots s where s.key = z.id))
      or r.hearth is null or not exists (select 1 from public.zones z join public.regions h on h.id = z.region where z.id = r.hearth and h.continent = 'whalefall')
      or r.owner_ref is distinct from (select m.id from public.monsters m where m.zone_id = r.entry and m.kind = 'boss')
      or (select count(*) from public.quests q where q.land = r.id) <> 2
      or not exists (select 1 from public.zone_loot l where l.zone_id = r.entry and l.item_id like 'wf\\_%'))`);
  assert.deepEqual(bad, []);
  assert.deepEqual((await sql(`select z.id from public.zones z join public.regions r on r.id = z.region where r.continent = 'whalefall' and (z.trade is not null or z.city) and exists (select 1 from public.hearths h where h.zone = z.id) and exists (select 1 from public.trade_posts t where t.zone = z.id)`)).length, 5);
  // The waters around it are the outer ocean, and one can pull up a boat in some places only.
  const [w] = await sql(`select count(distinct s)::int lands, min(w.kind) kind from public.sea_waters w cross join unnest(w.shore) s where s like 'wf\\_%'`);
  assert.equal(w.kind, 2);
  assert.equal(w.lands, 15);
  assert.ok(await one(`select public.isle_land('wf_ribsend') and not public.isle_land('aurelis_land')`));
  assert.equal(await one(`select public.pvp_area((select entry from public.regions where id = 'wf_the_heart' or id = 'wf_heart' limit 1))`), 'open');
});

test('nothing giant leaps at a lone hero', async () => {
  const z = 'g_mine_wf_ribsend', p = await hero('Lonedigger', z);
  for (let i = 0; i < 12; i++) {
    const m = await one(`select public.site_ambusher($1, $2)`, [p.heroId, z]);
    if (m) assert.equal(await one(`select cardinality(tricks) from public.monsters where id = $1`, [m]), 0, m);
  }
  assert.equal(await one(`select count(*)::int from pg_proc where proname in ('ambush_pick_at', 'night_watch', 'site_ambusher', 'road_ambusher') and prosrc like '%.tricks) = 0%'`), 4);
});

test('the heart: the client and the server agree about every road and land, and a closed road is waited for', async () => {
  const t0 = Date.UTC(2026, 11, 24, 7, 13, 20);
  for (let i = 0; i < 40; i++) {
    const at = t0 + i * 2_345_678, iso = new Date(at).toISOString();
    const [r] = await sql(`select public.beat_no($1::timestamptz)::int n, public.beat_until($1::timestamptz) u, array(select round(public.beat_wait(b, $1::timestamptz), 3)::float8 from generate_series(0, 2) b order by b) w,
      array(select public.beat_open(b, $1::timestamptz) from generate_series(0, 120) b order by b) o`, [iso]);
    assert.equal(r.n, beatNo(at));
    assert.equal(new Date(r.u).getTime(), beatUntil(at));
    assert.deepEqual(r.w, [0, 1, 2].map((b) => Math.round(beatWait(b, at) * 1000) / 1000));
    assert.equal(r.w.filter((x) => x > 0).length, 1, 'a third of the roads is closed');
    assert.deepEqual(r.o, Array.from({ length: 121 }, (_, b) => beatOpen(b, at)));
    assert.equal(r.o.filter(Boolean).length, 11);
  }
  assert.equal(await one(`select public.beat_wait(null, now())`) * 1, 0);
  const [road] = await sql(`select * from public.region_roads where beat = 1 and a like 'wf\\_%' order by a, b limit 1`);
  const leg = async (at) => {
    const p = await hero(`Walker${at % 97}`.replace(/\d/g, (d) => 'abcdefghij'[d]), await one(`select entry from public.regions where id = $1`, [road.a]));
    await sql(`update public.characters set discovered = discovered || array(select entry from public.regions where id = $2) where id = $1`, [p.heroId, road.b]);
    await sql(`select public.journey_leg_untolled($1, $2, $3::timestamptz)`, [p.heroId, road.b, new Date(at).toISOString()]);
    const h = await p.hero();
    return { secs: (new Date(h.action_ends_at) - at) / 1000, log: await one(`select count(*)::int from public.adventure_log where character_id = $1 and body like '%next beat of the heart%'`, [p.heroId]) };
  };
  let shut = beatUntil(Date.now()) + 60_000; while (!beatWait(1, shut)) shut += 3 * 3600_000;
  const closed = await leg(shut), open = await leg(shut + 3 * 3600_000);
  assert.ok(open.secs > 300 && open.secs < 6000, `${open.secs}`);
  assert.ok(Math.abs(closed.secs - open.secs - beatWait(1, shut)) < open.secs * 0.6, `${closed.secs} ${open.secs}`);
  assert.deepEqual([closed.log, open.log], [1, 0]);
});

test('what it leaves: the materials of item level 75, named pieces of level 75, and nothing of it elsewhere', async () => {
  assert.equal(await one(`select public.foe_tier(id, level) from public.monsters where zone_id = 'wp_ribsend' and kind = 'normal' limit 1`), 16);
  assert.equal(await one(`select public.foe_tier('bramble_wolf', 5)`), 2);
  assert.deepEqual(await sql(`select m.id from public.monsters m join public.zones z on z.id = m.zone_id left join public.regions r on r.id = z.region where coalesce(r.continent, '') not in ('whalefall', 'sunless', 'worldsend') and public.foe_tier(m.id, m.level) > 15`), []);
  const it = await sql(`select id, rarity, min_level, slot, atk, spell_power, def, str + dex + agi + intellect + spirit + vit + resolve pts, value from public.item_templates where id like 'wf\\_%'`);
  assert.equal(it.length, 78);
  for (const x of it) assert.ok(x.min_level === 75 && x.pts > 0 && x.value > 100 && (x.slot !== 'weapon' || x.atk > 0 || Number(x.spell_power) > 0), JSON.stringify(x));
  assert.deepEqual(await sql(`select id from public.item_templates t where id like 'wf\\_%' and not exists (select 1 from public.monster_loot l where l.item_id = t.id) and not exists (select 1 from public.zone_loot l where l.item_id = t.id)`), []);
  assert.deepEqual(await sql(`select m.id from public.monsters m where m.zone_id like 'wp\\_%' and not exists (select 1 from public.monster_loot l where l.monster_id = m.id and l.item_id like 'wf\\_%')`), []);
});
