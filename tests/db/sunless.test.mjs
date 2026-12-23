// v0.38.6: the Sunless Coast. It is always night there, a lamp makes day for everybody in its land, and its giants swallow the light and look for whoever shines the most.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { useDb, Player, sql, clime } from './helpers.mjs';
import { PARTY, moreTurns } from '../../src/lib/bigparty.ts';
import { flamesNeed, starePart, GIANT } from '../../src/lib/giants.ts';

useDb();

const one = async (q, v = []) => Object.values((await sql(q, v))[0])[0];
const code = (re) => (e) => re.test(`${typeof e.details === 'string' ? e.details : JSON.stringify(e.details)} ${e.message}`);
const LAND = 'sl_wicks_end', PLACE = 'sp_wicks_end';
async function hero(name, zone = PLACE) {
  const p = await Player.create(name);
  await sql(`update public.characters set class = 'warden', level = 70, str = 300, vit = 300, gold = 1000 where id = $1`, [p.heroId]);
  await sql(`select public.set_hp($1, 1000000000)`, [p.heroId]);
  await p.moveTo(zone);
  return p;
}
async function party(...ps) {
  const [{ id }] = await sql(`insert into public.parties (leader_id) values ($1) returning id`, [ps[0].heroId]);
  await sql(`delete from public.party_members where character_id = any($1)`, [ps.map((p) => p.heroId)]);
  for (const p of ps) await sql(`insert into public.party_members (party_id, character_id) values ($1, $2)`, [id, p.heroId]);
}
const wood = (p, n) => sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, 'wood_1', $2) on conflict (character_id, resource_id) do update set qty = excluded.qty`, [p.heroId, n]);
const logs = async (p) => Number(await one(`select coalesce(sum(qty), 0) from public.character_resources cr join public.resources r on r.id = cr.resource_id and r.kind = 'wood' where character_id = $1`, [p.heroId]));
const dark = async () => { await clime({ on: true }); await sql(`delete from public.lamp_lights where region is not null`); };
const sky = async (p) => (await p.call('get_my_state')).clime;
const group = async (p) => (await sql(`select g.* from public.party_fights g join public.battles b on b.group_id = g.id where b.character_id = $1 order by g.id desc limit 1`, [p.heroId]))[0];
const mine = async (p) => (await sql(`select * from public.battles where character_id = $1 order by started_at desc, id desc limit 1`, [p.heroId]))[0];
const giantAt = async (trick) => (await sql(`select * from public.monsters where kind = 'normal' and $1 = any(tricks) order by level, id limit 1`, [trick]))[0];
/** Heroes of 1,000,000 health in plain skin against a giant that only does what this test asks for. */
async function stage(g, turn, gi) {
  await sql(`update public.party_fights set turn = $2, strikes = 0, monster_heavy = null, stunned = false, m_weak_turns = 0, m_state = jsonb_build_object('gi', $3::jsonb), monster_hp = 1000000000, monster_max_hp = 1000000000 where id = $1`, [g.id, turn, JSON.stringify({ tr: [], ...gi })]);
  await sql(`update public.battles set turn = $2, guarding = false, swings_left = 1, swings_total = 1, hero_hp = 1000000, hero_max_hp = 1000000, shield = 0, distance = 0, monster_hp = 1000000000, monster_max_hp = 1000000000, m_state = jsonb_build_object('gi', $3::jsonb),
    h_state = h_state - 'an' - 'daze' - 'grip' - 'enfeeble' - 'enfeeble_p', pets = '[]', hero = hero || '{"dodge": 0, "block": 0, "thorns": 0, "regen": 0, "armor": 0, "def": 0, "resist": {}, "dmg_red": 0}' where group_id = $1 and status = 'active'`, [g.id, turn, JSON.stringify({ tr: [], ...gi })]);
}
const lost = async (p) => 1000000 - (await mine(p)).hero_hp;

test('the client knows the numbers of the lamps', async () => {
  const src = readFileSync(new URL('../../src/lib/clime.svelte.ts', import.meta.url), 'utf8');
  const [, secs, hours] = /LAMP_LOG_SECS = (\d+), LAMP_MAX_H = (\d+)/.exec(src);
  assert.deepEqual([Number(secs), Number(hours)], [Number(await one(`select public.ct('lamp_secs')`)), Number(await one(`select public.ct('lamp_hours')`))]);
});

test('it is always night on the Sunless Coast, and as ever elsewhere', async () => {
  await dark();
  for (let h = 0; h < 24; h += 3) {
    const at = new Date(Date.UTC(2026, 5, 1, h)).toISOString();
    assert.equal(await one(`select public.sun_night($1, $2::timestamptz)`, [LAND, at]), true, at);
    assert.equal(await one(`select public.sun_night('aurelis_land', $1::timestamptz) = public.world_night($1::timestamptz)`, [at]), true, at);
    assert.equal(await one(`select public.sun_night(null, $1::timestamptz) = public.world_night($1::timestamptz)`, [at]), true, at);
  }
});

test('nothing that asks for the night of a hero or a place asks the sky of the whole world', async () => {
  const left = await sql(`select p.proname from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prosrc ~ 'world_night|clime_phase'
    and p.proname not in ('world_night', 'clime_phase', 'sun_phase', 'clime_map', 'ship_leg', 'ship_state', 'skill_moment')`);   // the map as a whole, ships at sea, and the old short form
  assert.deepEqual(left, []);
});

test('wood in the lamp makes day for everybody in the land, and for nobody else', async () => {
  await dark();
  const a = await hero('Lampbearer'), b = await hero('Lampguest', 'g_mine_sl_wicks_end'), c = await hero('Farguest', 'sp_oil_quay');
  await wood(a, 100);
  let k = await sky(a);
  assert.deepEqual([k.night, k.lamp], [true, {}]);
  assert.ok(k.tick > 0, 'the dark takes health');
  const r = await a.call('lamp_feed', { p_logs: 10 });
  assert.equal(r.by, 'Lampbearer');
  assert.equal(await logs(a), 90);
  const left = (new Date(r.until) - Date.now()) / 1000;
  assert.ok(left > 3500 && left < 3700, `${left}`);
  for (const p of [a, b]) {
    k = await sky(p);
    assert.equal(k.night, false); assert.equal(k.tick ?? 0, 0); assert.equal(k.lamp.by, 'Lampbearer');
    assert.equal(new Date(k.until).getTime(), new Date(r.until).getTime(), 'the day ends with the lamp');
  }
  assert.equal((await sky(c)).night, true, 'the next land stays dark');
  assert.deepEqual(Object.keys((await a.call('clime_map')).lamps), [LAND]);
  // More wood adds to it, and it is never more than twelve hours. What does not fit stays in the bag.
  await a.call('lamp_feed', { p_logs: 5 });
  await wood(b, 500);
  const full = await b.call('lamp_feed', { p_logs: 500 });
  assert.equal(full.by, 'Lampguest');
  assert.ok((new Date(full.until) - Date.now()) / 3600_000 <= 12.01);
  assert.ok(await logs(b) >= 500 - 120 + 14, `${await logs(b)}`);
  await assert.rejects(b.call('lamp_feed', { p_logs: 1 }), code(/e_lamp_full/));
  assert.equal(await one(`select count(*)::int from public.lamp_lights where region = $1`, [LAND]), 1, 'one fire, not three');
});

test('no lamp elsewhere, none without wood, and none on the road', async () => {
  await dark();
  const a = await hero('Nolamp', 'mossy_hollow');
  await wood(a, 20);
  await assert.rejects(a.call('lamp_feed', { p_logs: 10 }), code(/e_lamp_none/));
  await a.moveTo(PLACE);
  await wood(a, 3);
  await assert.rejects(a.call('lamp_feed', { p_logs: 10 }));
  assert.equal(await one(`select count(*)::int from public.lamp_lights`), 0);
  await sql(`update public.characters set action = 'travel', action_zone = $2, action_ends_at = now() + interval '1 hour' where id = $1`, [a.heroId, PLACE]);
  await assert.rejects(a.call('lamp_feed', { p_logs: 1 }), code(/e_lamp_busy|busy|travel/));
});

test('hours in the past find the light that was there: the dark only bites after the lamp went out', async () => {
  await dark();
  const a = await hero('Awayhero'), zone = PLACE;
  const bite = async (lit) => {
    await dark();
    if (lit) await sql(`insert into public.lamp_lights (region, lit_from, lit_until, by_name) values ($1, now() - interval '61 minutes', now() - interval '2 minutes', 'x')`, [LAND]);
    return one(`select 100000 - public.gloom_hp(c, 100000, 3, now()) from (select (jsonb_populate_record(c, jsonb_build_object('hp', 100000, 'hp_updated_at', now() - interval '4 minutes', 'location', $2::text, 'action', null, 'food_at', null, 'hunger', 0, 'thirst', 0))).* from public.characters c where c.id = $1) c`, [a.heroId, zone]);
  };
  const all = await bite(false), half = await bite(true);
  assert.ok(all > 0 && all < 100000 && half > 0, `${half} of ${all}`);
  assert.ok(Math.abs(half / all - 0.5) < 0.06, `${half} of ${all}`);
});

test('dark is rich: half as many tries again, by lamplight and elsewhere none', async () => {
  await dark();
  const m = (await giantAt('snuff')).id, tries = (id) => one(`select avg(public.dark_tries(3, $1, now()))::float8 from generate_series(1, 400)`, [id]);
  const rich = await tries(m);
  assert.ok(rich > 4.3 && rich < 4.7, `${rich}`);
  assert.equal(await tries('bramble_wolf'), 3);
  await sql(`insert into public.lamp_lights (region, lit_from, lit_until, by_name) select z.region, now(), now() + interval '1 hour', 'x' from public.monsters m join public.zones z on z.id = m.zone_id where m.id = $1`, [m]);
  assert.equal(await tries(m), 3);
  await dark();
});

test('the long breath: somebody has to shelter the light', async () => {
  const m = await giantAt('snuff');
  const a = await hero('Flameone', m.zone_id), b = await hero('Flametwo', m.zone_id);
  await party(a, b);
  await a.call('party_start_fight', { p_monster: m.id });
  const g = await group(a);
  await stage(g, 3, { sn: 3 });
  await a.call('fight_action', { p_action: 'skip' }); await b.call('fight_action', { p_action: 'skip' });
  let f = await group(a);
  assert.ok(f.log.some((l) => l.k === 'l_gi_dark'));
  for (const p of [a, b]) { const h = (await mine(p)).h_state; assert.ok(h.enfeeble >= 2 && Number(h.enfeeble_p) === GIANT.dark, JSON.stringify(h)); }
  assert.deepEqual([await lost(a), await lost(b)], [0, 0], 'the breath itself does not hurt');
  await stage(g, 3, { sn: 3 });
  await a.call('fight_action', { p_action: 'guard' }); await b.call('fight_action', { p_action: 'skip' });
  f = await group(a);
  assert.equal(f.log.filter((l) => l.k === 'l_gi_dark').length, 1, 'not a second time');
  assert.ok(f.log.some((l) => l.k === 'l_gi_flame'));
  assert.ok(!(await mine(b)).h_state.enfeeble);
  assert.equal(await one(`select public.gi_flame(g) from public.party_fights g where id = $1`, [g.id]), flamesNeed(2));
  assert.deepEqual([1, 4, 5, 6, 10, 11, 20].map(flamesNeed), [1, 1, 1, 2, 2, 3, 4]);
});

test('the hungry eye: it strikes whoever hurt it the most, by their share', async () => {
  const m = await giantAt('stare');
  const a = await hero('Brighthero', m.zone_id), b = await hero('Dimhero', m.zone_id);
  await party(a, b);
  await a.call('party_start_fight', { p_monster: m.id });
  const g = await group(a);
  const eye = async (x, y, act) => {
    await stage(g, 6, { st: 6, t: 6, h: { ...(x ? { [a.heroId]: x } : {}), ...(y ? { [b.heroId]: y } : {}) } });
    await a.call('fight_action', { p_action: act }); await b.call('fight_action', { p_action: 'skip' });
    return [await lost(a), await lost(b)];
  };
  const [x, y] = await eye(6000, 4000, 'skip');
  assert.equal(y, 0);
  assert.ok(x > 1000000 * starePart(0.6, 2) * 0.55 && x <= 1000000 * starePart(0.6, 2) * 1.01, `${x}`);
  const [guarded] = await eye(6000, 4000, 'guard');
  assert.ok(guarded > 0 && guarded < x * 0.7, `${guarded} ${x}`);
  assert.deepEqual(await eye(0, 0, 'skip'), [0, 0], 'nobody hurt it, so it finds nobody');
  assert.ok((await group(a)).log.some((l) => l.k === 'l_gi_blind'));
  const [, second] = await eye(4000, 6000, 'skip');
  assert.ok(second > 0);
});

test('a monster stays longer for a big party', async () => {
  assert.equal(PARTY.turns, Number(await one(`select public.ct('party_turns')`)));
  assert.deepEqual([1, 4, 5, 12, 20].map(moreTurns), [0, 0, 5, 40, 80]);
  const m = await giantAt('snuff'), ps = [];
  for (let i = 0; i < 6; i++) ps.push(await hero(`Longfight${'abcdef'[i]}`, m.zone_id));
  await party(...ps);
  await ps[0].call('party_start_fight', { p_monster: m.id });
  const g = await group(ps[0]);
  assert.equal(await one(`select public.party_turns($1)`, [g.id]), 10);
  assert.equal(await one(`select public.party_turns(null)`), 0);
  const at = async (turn) => { await stage(g, turn, {}); for (const p of ps) await p.call('fight_action', { p_action: 'skip' }); return (await group(ps[0])).status; };
  assert.equal(await at(85), 'active');
  assert.equal(await at(90), 'fled');
});

test('Group Auto-Battle shelters the light with as many as it takes, not with everybody', async () => {
  const m = await giantAt('snuff'), z = m.zone_id;
  const ps = [await hero('Autoflamea', z), await hero('Autoflameb', z), await hero('Autoflamec', z)];
  await party(...ps);
  await ps[0].call('party_start_fight', { p_monster: m.id });
  const g = await group(ps[0]);
  await stage(g, 3, { sn: 3 });
  const keeps = async () => (await sql(`select public.gi_keeps(g, b.character_id) k from public.party_fights g join public.battles b on b.group_id = g.id where g.id = $1`, [g.id])).filter((r) => r.k).length;
  assert.equal(await keeps(), 1);
  await sql(`update public.battles set guarding = true where group_id = $1 and character_id = $2`, [g.id, ps[1].heroId]);
  assert.equal(await keeps(), 0, 'one already stands over the flame');
});

test('the land: 94 dark lands, one harbour, six villages, everything within reach of the harbour', async () => {
  const [r] = await sql(`select count(*)::int n, min(min_level) lo, max(min_level) hi, bool_and(side is null and not contestable and open) free, min(gloom) near, max(gloom) far from public.regions where continent = 'sunless'`);
  assert.deepEqual([r.n, r.lo, r.hi, r.free], [94, 81, 90, true]);
  assert.ok(r.near >= 1 && r.far <= 6, JSON.stringify(r));
  assert.equal(await one(`select bool_and(public.sunless(id) = (continent is not distinct from 'sunless')) from public.regions`), true);
  assert.equal(await one(`with recursive s(id) as (select $1::text union select case when x.a = s.id then x.b else x.a end from public.region_roads x join s on s.id in (x.a, x.b)) select count(*)::int from s`, [LAND]), 94);
  const bad = await sql(`select r.id from public.regions r where r.continent = 'sunless' and (
      (select count(*) from public.monsters m where m.zone_id = r.entry and m.kind = 'normal' and cardinality(m.tricks) between 1 and 3) <> 2
      or (select count(*) from public.monsters m where m.zone_id = r.entry and m.kind = 'aggressive' and cardinality(m.tricks) = 0 and m.level <= 78) <> 1
      or (select count(*) from public.monsters m where m.zone_id = r.entry and m.kind = 'boss' and cardinality(m.tricks) >= 3 and m.phase2 is not null) <> 1
      or (select count(*) from public.zones z where z.region = r.id and z.gather is not null and z.gather_tier = 17 and z.site = 'wild' and z.roam = r.entry) <> 3
      or exists (select 1 from public.zones z where z.region = r.id and not exists (select 1 from public.place_spots s where s.key = z.id))
      or r.hearth is null or not exists (select 1 from public.zones z join public.regions h on h.id = z.region where z.id = r.hearth and h.continent = 'sunless')
      or r.owner_ref is distinct from (select m.id from public.monsters m where m.zone_id = r.entry and m.kind = 'boss')
      or (select count(*) from public.quests q where q.land = r.id and q.kind <> 'do') <> 2
      or not exists (select 1 from public.zone_loot l where l.zone_id = r.entry and l.item_id like 'sl\\_%'))`);
  assert.deepEqual(bad, []);
  assert.equal(await one(`select count(*)::int from public.zones z join public.regions r on r.id = z.region where r.continent = 'sunless' and (z.trade is not null or z.city) and exists (select 1 from public.hearths h where h.zone = z.id)`), 7);
  const [w] = await sql(`select count(distinct s)::int lands, min(w.kind) kind, min(w.level) level from public.sea_waters w cross join unnest(w.shore) s where s like 'sl\\_%'`);
  assert.deepEqual([w.lands, w.kind, w.level], [17, 3, 70], 'dark water all around, for the strongest crews');
  assert.ok(await one(`select public.isle_land($1)`, [LAND]));
  assert.deepEqual((await sql(`select tricks from public.monsters where zone_id = 'sp_suns_grave' and kind = 'boss'`))[0].tricks.length, 5, 'She Who Ate the Sun knows everything');
});

test('what it leaves: the materials of item level 80 and pieces of level 80', async () => {
  assert.equal(await one(`select public.foe_tier(id, level) from public.monsters where zone_id = $1 and kind = 'normal' limit 1`, [PLACE]), 17);
  const it = await sql(`select id, min_level, slot, atk, spell_power, str + dex + agi + intellect + spirit + vit + resolve pts, value from public.item_templates where id like 'sl\\_%' and base_id is null`);
  assert.equal(it.length, 71);
  for (const x of it) assert.ok(x.min_level === 80 && x.pts > 0 && x.value > 100 && (x.slot !== 'weapon' || x.atk > 0 || Number(x.spell_power) > 0), JSON.stringify(x));
  assert.deepEqual(await sql(`select id from public.item_templates t where id like 'sl\\_%' and base_id is null and not exists (select 1 from public.monster_loot l where l.item_id = t.id) and not exists (select 1 from public.zone_loot l where l.item_id = t.id)`), []);
  assert.deepEqual(await sql(`select m.id from public.monsters m where m.zone_id like 'sp\\_%' and not exists (select 1 from public.monster_loot l where l.monster_id = m.id and l.item_id like 'sl\\_%')`), []);
});

test('the boards of the far lands: giants, lords and the lamps, other ones every day', async () => {
  const p = await hero('Boardreader', 'wickhaven');
  await sql(`update public.characters set city_spot = null where id = $1`, [p.heroId]);
  const posts = await one(`select public.board_posts(70, null, 'sl_wicks_end')`);
  const kinds = await sql(`select kind, count(*)::int n from public.quests where id = any($1) group by 1 order by 1`, [posts]);
  assert.deepEqual(Object.fromEntries(kinds.map((k) => [k.kind, k.n])), { do: 1, kill: 12, land: 12 });
  // The lamps: every log counts.
  await sql(`insert into public.character_quests (character_id, quest_id, status) values ($1, 'lamps_sunless', 'active')`, [p.heroId]);
  await dark();
  await p.moveTo(PLACE);
  await wood(p, 90);
  await p.call('lamp_feed', { p_logs: 40 });
  assert.equal(await one(`select progress from public.character_quests where character_id = $1 and quest_id = 'lamps_sunless'`, [p.heroId]), 40);
  await p.call('lamp_feed', { p_logs: 40 });
  assert.equal(await one(`select status from public.character_quests where character_id = $1 and quest_id = 'lamps_sunless'`, [p.heroId]), 'ready');
});

test('only the Undying Heart is as strong as the Undying Heart', async () => {
  const lords = await sql(`select m.zone_id, m.hp, m.phase2 ->> 'hp' p2, (select count(*)::int from public.monster_loot l join public.item_templates i on i.id = l.item_id where l.monster_id = m.id and i.rarity = 'legendary' and i.id like 'wf\\_%') own
    from public.monsters m where m.zone_id like 'wp\\_%' and m.kind = 'boss' and m.level = 80 order by m.hp desc`);
  assert.equal(lords.length, 12);
  assert.deepEqual([lords[0].zone_id, lords[0].p2, lords[0].own], ['wp_heart', '0.8', 6]);
  for (const l of lords.slice(1)) assert.ok(l.hp < lords[0].hp * 0.75 && l.p2 === '0.6' && l.own === 0, JSON.stringify(l));
});
