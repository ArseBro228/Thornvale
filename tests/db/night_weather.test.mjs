// v0.27.1: night dangers, the hearth-light and the gloom beyond it, weather and seasons.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql, clime, monsterAid, playFight } from './helpers.mjs';

useDb();

const one = async (q, params = []) => (await sql(q, params))[0];
const num = async (q, params = []) => Number((await one(`select (${q}) as v`, params)).v);

// kl_heathley: one land beyond Crownwatch's barrier (gloom 2 since v0.27.2, 3 on the wider map of v0.45.4), with a hunting place and a hamlet.
// kl_hollow_wildlands: four lands out.
const NEAR = 'kp_heathley', NEAR_VILLAGE = 'v_kl_heathley', FAR = 'kp_hollow_wildlands';

async function hero(name, { level = 14, zone = NEAR } = {}) {
  const p = await Player.create(name);
  await sql(`update public.characters set class = 'warden', level = $2, str = 40, agi = 30, intellect = 20, vit = 50, gold = 1000 where id = $1`, [p.heroId, level]);
  await p.moveTo(zone);
  await sql(`update public.characters set hp = (select max_hp from public.char_stats($1)), hp_updated_at = now() where id = $1`, [p.heroId]);
  return p;
}
const maxHp = (p) => num(`select max_hp from public.char_stats($1)`, [p.heroId]);
const hpIn = (p, secs, from = 0) => num(`public.hp_at($1, now() + make_interval(secs => $2))`, [p.heroId, secs + from]);
/**
 * Seconds from now to a moment when the weather of a land stays the same for a while. It changes every 3 hours, so a test
 * that looks some minutes ahead from "now" would now and then look into other weather than it counted with.
 */
const steady = async (region) => Math.ceil(await num(`extract(epoch from public.weather_until($1, now()) + interval '30 minutes' - now())`, [region]));
/** Part of the health lost in the 100 seconds from that moment on, and what weather and season make of the gloom there. */
async function bitten(p, region) {
  const t0 = await steady(region);
  await sql(`update public.characters set hp_updated_at = now() + make_interval(secs => $2) where id = $1`, [p.heroId, t0]);
  const full = await maxHp(p);
  const lost = (full - (await hpIn(p, 100, t0))) / full;
  await sql(`update public.characters set hp_updated_at = now() where id = $1`, [p.heroId]);
  return { lost, fx: await num(`public.clime_fx($1, 'gloom', now() + make_interval(secs => $2))`, [region, t0]) };
}

test('the clock: Kyiv time, a 28-day year, nights that grow and shrink', async () => {
  await clime({ on: true });
  // Monday 2026-12-14 is the first day of Winter; a week each.
  const season = async (d) => (await one(`select public.season_at($1::timestamp at time zone 'Europe/Kiev') s`, [d])).s;
  assert.equal(await season('2026-12-14 00:30'), 'winter');
  assert.equal(await season('2026-12-20 23:30'), 'winter');
  assert.equal(await season('2026-12-21 00:30'), 'spring');
  assert.equal(await season('2026-12-28 12:00'), 'summer');
  assert.equal(await season('2027-01-04 12:00'), 'autumn');
  assert.equal(await season('2027-01-11 12:00'), 'winter');
  // Night is 8 hours at mid-spring (21:00 to 05:00), 10 at midwinter, 6 at midsummer.
  const hours = (d) => num(`public.night_hours($1::date)`, [d]);
  assert.ok(Math.abs((await hours('2026-12-24')) - 8) < 0.01);
  assert.ok(Math.abs((await hours('2026-12-17')) - 10) < 0.01);
  assert.ok(Math.abs((await hours('2026-12-31')) - 6) < 0.01);
  const night = async (ts) => (await one(`select (public.clime_phase($1::timestamp at time zone 'Europe/Kiev')).* `, [ts]));
  assert.equal((await night('2026-12-24 20:59')).night, false);
  assert.equal((await night('2026-12-24 21:01')).night, true);
  assert.equal((await night('2026-12-25 04:59')).night, true);
  assert.equal((await night('2026-12-25 05:01')).night, false);
  assert.equal((await night('2026-12-17 20:30')).night, true, 'midwinter dusk is at 20:00');
  assert.equal((await night('2026-12-31 21:30')).night, false, 'midsummer dusk is at 22:00');
  // "until" is the next dusk or dawn.
  const u = await one(`select extract(epoch from (public.clime_phase(ts)).until - ts) / 3600 as h
                         from (select '2026-12-24 12:00'::timestamp at time zone 'Europe/Kiev' as ts) q`);
  assert.ok(Math.abs(Number(u.h) - 9) < 0.02, `noon to dusk ${u.h} h`);
});

test('hearths: every land knows its nearest hearth; cities and villages are out of the gloom, which starts at the walls', async () => {
  const [bad] = await sql(`select count(*)::int n from public.regions where open and not water and hearth is null`);
  assert.equal(bad.n, 0);
  assert.equal(await num(`select gloom from public.regions where id = 'crownwatch_land'`), 1);
  assert.equal(await num(`select gloom from public.regions where id = 'kl_heathley'`), 3);
  assert.ok((await num(`select gloom from public.regions where id = 'kl_hollow_wildlands'`)) >= 5);
  assert.equal(await num(`select max(gloom) from public.regions where public.on_isle(id)`), 1, 'Hearthmoor Isle: the land around its city');
  assert.equal(await num(`select min(gloom) from public.regions where open and not water`), 1, 'no land is free of the gloom');
  await clime({ on: true, night: true });
  assert.equal(await num(`public.zone_gloom($1)`, [NEAR]), 3);
  assert.equal(await num(`public.zone_gloom('old_mill_road')`), 1, 'right outside Hearthmoor');
  assert.equal(await num(`public.zone_gloom($1)`, [NEAR_VILLAGE]), 0, 'a village keeps a hearth-stone');
  assert.equal(await num(`public.zone_gloom('crownwatch')`), 0);
});

test('the gloom takes HP every 5 seconds at night, more the farther out; none by a hearth', async () => {
  await clime({ on: true, night: true });
  const near = await hero('NearDark'), far = await hero('FarDark', { zone: FAR }), safe = await hero('ByTheStone', { zone: NEAR_VILLAGE });
  const m = await maxHp(near);
  assert.equal(await hpIn(near, 4), m, 'nothing before the first 5 seconds');
  const n = await bitten(near, 'kl_heathley'), f = await bitten(far, 'kl_hollow_wildlands');
  // 20 bites of 0.6% x 2^0.65 x weather and season at gloom 3 (v0.45.4: the map is wider)
  assert.ok(Math.abs(n.lost - 20 * 0.006 * Math.pow(3, 0.65) * n.fx) < 0.01, `near lost ${n.lost}`);
  assert.ok(f.lost / f.fx > 1.3 * n.lost / n.fx, `far lost ${f.lost}`);
  assert.equal(await hpIn(safe, 600), await maxHp(safe));
  assert.equal(await hpIn(far, 3 * 3600), 0, 'hours in the deep dark fell anyone');
  // a wounded hero does not mend out there at night, but does by the hearth-stone
  await sql(`update public.characters set hp = 10, hp_updated_at = now() where id = any($1)`, [[near.heroId, safe.heroId]]);
  assert.ok((await hpIn(near, 60)) <= 10);
  assert.ok((await hpIn(safe, 60)) > m * 0.4);
});

test('by day the dark takes nothing and wounds close as usual', async () => {
  await clime({ on: true, night: false });
  const p = await hero('DayWalker', { zone: FAR });
  const m = await maxHp(p);
  assert.equal(await hpIn(p, 3 * 3600), m, 'no damage by day, however far out');
  await sql(`update public.characters set hp = 10, hp_updated_at = now() where id = $1`, [p.heroId]);
  const h = await hpIn(p, 60);
  assert.ok(h > m * 0.45 && h < m * 0.55, `after a minute ${h} of ${m}`);
  const s = (await p.call('get_my_state')).clime;
  assert.equal(s.on, true);
  assert.equal(s.night, false);
  assert.ok(s.gloom >= 5);
  assert.equal(s.regen, 1);
  assert.equal(s.tick, 0);
  assert.ok(['winter', 'spring', 'summer', 'autumn'].includes(s.season));
});

test('right outside the city walls the night takes HP, on Hearthmoor Isle too; new heroes are spared', async () => {
  await clime({ on: true, night: true });
  const p = await hero('IsleNight', { zone: 'old_mill_road' });
  const b = await bitten(p, 'hearthmoor_vale');
  assert.ok(Math.abs(b.lost - 20 * 0.006 * b.fx) < 0.01, `lost ${b.lost}`);
  const s = (await p.call('get_my_state')).clime;
  assert.equal(s.gloom, 1);
  assert.ok(s.tick > 0 && s.regen === 0, JSON.stringify(s));
  assert.equal(s.hearth, 'hearthmoor');
  await sql(`update public.characters set level = 2, hp = 10, hp_updated_at = now() where id = $1`, [p.heroId]);
  assert.ok((await hpIn(p, 60)) > 10, 'below level 3 the dark leaves a hero alone');
});

test('moving between the gloom and a hearth keeps the HP already lost', async () => {
  await clime({ on: true, night: true });
  const p = await hero('Stamped');
  const m = await maxHp(p);
  await sql(`update public.characters set hp_updated_at = now() - interval '100 seconds' where id = $1`, [p.heroId]);
  const before = await num(`public.current_hp($1)`, [p.heroId]);
  assert.ok(before < m);
  await p.moveTo(NEAR_VILLAGE);
  const h = await p.hero();
  assert.equal(h.hp, before, 'written down on arrival');
  assert.equal(await num(`public.current_hp($1)`, [p.heroId]), before);
  assert.ok((await hpIn(p, 30)) > before, 'and mends by the hearth-stone');
});

test('the dark fells a hero: carried to the nearest hearth, a little gold lighter', async () => {
  await clime({ on: true, night: true });
  const p = await hero('Fallen', { zone: FAR });
  await sql(`update public.characters set hp_updated_at = now() - interval '3 hours', watch_at = now() where id = $1`, [p.heroId]);
  const s = await p.call('sync');
  assert.equal(s.character.location, 'v_kl_hollow_wildlands');
  assert.equal(s.character.gold, 950);
  assert.ok(s.hp >= 1);
  assert.ok(s.log.some((l) => /Lamp-wardens carry you/.test(l.body)), s.log[0]?.body);
});

test('a hero felled while the player was away keeps their gold', async () => {
  await clime({ on: true, night: true });
  const p = await hero('AwayFallen', { zone: FAR });
  await sql(`update public.characters set hp_updated_at = now() - interval '3 hours', watch_at = now() - interval '3 hours' where id = $1`, [p.heroId]);
  const s = await p.call('sync');
  assert.equal(s.character.location, 'v_kl_hollow_wildlands');
  assert.equal(s.character.gold, 1000);
  assert.ok(s.log.some((l) => /While you were away/.test(l.body)), s.log[0]?.body);
});

test('a traveller carries a torch: wounds still close on the road at night', async () => {
  await clime({ on: true, night: true });
  const p = await hero('Torch');
  const half = Math.floor((await maxHp(p)) / 2);
  await sql(`update public.characters set hp = $2, hp_updated_at = now() where id = $1`, [p.heroId, half]);
  assert.ok((await hpIn(p, 60)) < half, 'standing idle the dark takes HP');
  await sql(`update public.characters set action = 'travel', action_started_at = now(), action_ends_at = now() + interval '1 hour', hp_updated_at = now() where id = $1`, [p.heroId]);
  assert.ok((await hpIn(p, 60)) > half, 'with a torch the hero mends, slowly');
});

test('at night every ordinary monster ambushes; by day only the aggressive ones', async () => {
  const p = await hero('Ambushed');
  const picks = async () => {
    let n = 0;
    for (let i = 0; i < 300; i++) if ((await one(`select public.ambush_pick($1, $2, 1) m`, [p.heroId, NEAR])).m) n++;
    return n;
  };
  await clime({ on: true, night: false });
  assert.equal(await picks(), 0, 'no aggressive monsters live here');
  await clime({ on: true, night: true });
  const n = await picks();
  // Rain and fog of this very hour change how often it happens, so the bounds go with them.
  const fx = Number((await one(`select public.clime_fx_zone($1, 'ambush', now()) x`, [NEAR])).x);
  assert.ok(n > 6 * Math.min(1, fx) && n < 150 * Math.max(1, fx), `${n} of 300 at night, weather ${fx}`);
  // never inside a hearth place, never the land's boss or its guards
  const [m] = await sql(`select public.ambush_pick_at($1, 'crownwatch', 0, now()) m`, [p.heroId]);
  assert.equal(m.m, null);
  for (let i = 0; i < 100; i++) {
    const r = (await one(`select public.ambush_pick($1, $2, 0) m`, [p.heroId, NEAR])).m;
    if (r) assert.ok(['stray_hound_heathley', 'poacher_heathley', 'highwayman_heathley'].includes(r), r);
  }
});

test('a hero standing idle in the wild at night is found', async () => {
  await clime({ on: true, night: true });
  const p = await hero('Idler');
  let s = await p.call('sync');
  assert.equal(s.battle, null);
  const h = await p.hero();
  assert.ok(h.prowl_at, 'something is on its way');
  await sql(`update public.characters set prowl_at = now() - interval '1 second' where id = $1`, [p.heroId]);
  s = await p.call('sync');
  assert.ok(s.battle, 'attacked');
  assert.equal(s.battle.ambush, true);
  assert.equal(s.character.action, 'fight');
  // by a hearth-stone nothing comes
  const q = await hero('Sleeper', { zone: NEAR_VILLAGE });
  await q.call('sync');
  assert.equal((await q.hero()).prowl_at, null);
  // and by day nothing comes in the wild either
  await clime({ on: true, night: false });
  const d = await hero('Dayling');
  await d.call('sync');
  assert.equal((await d.hero()).prowl_at, null);
});

test('weather is the same for everyone, by land and hour, and has effects', async () => {
  await clime({ on: true });
  const a = await sql(`select r.id, public.weather_at(r.id, now()) w from public.regions r where r.open and not r.water order by r.id`);
  const b = await sql(`select r.id, public.weather_at(r.id, now()) w from public.regions r where r.open and not r.water order by r.id`);
  assert.deepEqual(a, b);
  const kinds = new Set((await sql(`select id from public.weather_kinds`)).map((r) => r.id));
  assert.ok(a.every((r) => kinds.has(r.w)));
  // over a week a land sees several kinds, and none lasts longer than a day
  const week = (await sql(`select public.weather_at('kl_heathley', now() + make_interval(hours => h)) w from generate_series(0, 167) h order by h`)).map((r) => r.w);
  assert.ok(new Set(week).size >= 3, [...new Set(week)].join(','));
  let run = 1, longest = 1;
  for (let i = 1; i < week.length; i++) { run = week[i] === week[i - 1] && week[i] !== 'clear' ? run + 1 : 1; longest = Math.max(longest, run); }
  assert.ok(longest <= 24, `${longest} hours of one weather`);
  // no snow in the desert, no weather underground
  const [snow] = await sql(`select count(*)::int n from public.regions r, generate_series(0, 160, 8) h
                             where r.terrain = 'desert' and public.weather_at(r.id, now() + make_interval(hours => h)) in ('snow', 'blizzard')`);
  assert.equal(snow.n, 0);
  const [cave] = await sql(`select count(*)::int n from public.regions r where r.terrain = 'cavern' and public.weather_at(r.id, now()) <> 'clear'`);
  assert.equal(cave.n, 0);
  // rain in spring: herbs x1.25 x1.2
  await sql(`update public.weather_kinds set weight = case when id = 'rain' then 1 else 0 end`);
  const ts = `'2026-12-22 12:00'::timestamp at time zone 'Europe/Kiev'`;
  assert.equal((await one(`select public.weather_at('kl_heathley', ${ts}) w`)).w, 'rain');
  assert.ok(Math.abs((await num(`public.clime_fx('kl_heathley', 'y_herbs', ${ts})`)) - 1.5) < 0.001);
  assert.equal(await num(`public.clime_fx('kl_heathley', 'travel', ${ts})`), 1.05);
});

test('bad weather slows the road', async () => {
  await clime({ on: true, night: false });
  const walk = async (name) => {
    const p = await hero(name);
    await p.call('journey', { p_region: 'kl_lancefield' });
    const h = await p.hero();
    return (new Date(h.action_ends_at) - new Date(h.action_started_at)) / 1000;
  };
  await sql(`update public.seasons set fx = '{}'`);
  await sql(`update public.weather_kinds set weight = case when id = 'clear' then 1 else 0 end`);
  const fair = await walk('FairRoad');
  await sql(`update public.weather_kinds set weight = case when id = 'blizzard' then 1 else 0 end, terrain_w = '{}', season_w = '{}'`);
  const foul = await walk('FoulRoad');
  assert.ok(Math.abs(foul / fair - 1.35) < 0.01, `${fair} s fair, ${foul} s in a blizzard`);
});

test('a fight won at night in the wild pays more XP', async () => {
  const xp = async (name, night) => {
    await clime({ on: true, night });
    await sql(`update public.seasons set fx = '{}'`);
    await sql(`update public.weather_kinds set weight = case when id = 'clear' then 1 else 0 end`);
    const p = await hero(name, { level: 13 });
    await sql(`update public.characters set str = 4000 where id = $1`, [p.heroId]);
    await p.call('start_fight', { p_monster: 'stray_hound_heathley' });
    let b;
    for (let i = 0; i < 50; i++) { b = (await p.call('fight_action', { p_action: 'attack' })); if ((b.battle ?? b).status !== 'active') break; }
    return Number((b.battle ?? b).xp);
  };
  const day = await xp('DayHunter', false), night = await xp('NightHunter', true);
  assert.ok(Math.abs(night / day - 1.205) < 0.02, `${day} XP by day, ${night} at night`);
});

test('Auto-Battle keeps a camp fire at night; in the deep dark with no fire to speak of it stops', async () => {
  await clime({ on: true, night: true });
  const p = await hero('Camper', { level: 12 });
  await sql(`update public.characters set str = 400, vit = 200 where id = $1`, [p.heroId]);
  await sql(`insert into public.monster_records (character_id, monster_id, kills) values ($1, 'stray_hound_heathley', 100)`, [p.heroId]);
  await sql(`update public.characters set hp = (select max_hp / 4 from public.char_stats($1)), hp_updated_at = now() where id = $1`, [p.heroId]);
  await p.call('start_auto', { p_monster: 'stray_hound_heathley' });
  let h = await p.hero();
  assert.equal(h.action, 'hunt');
  const m = await maxHp(p);
  assert.ok((await hpIn(p, 60)) > m / 4, 'the camp fire mends, slowly');
  const s = (await p.call('get_my_state')).clime;
  assert.equal(s.camp, true);
  assert.ok(s.regen >= 0.35 && s.tick > 0 && s.tick < 0.012);
  // a run of fights, the hero away for an hour
  await sql(`update public.characters set action_ends_at = action_ends_at - interval '1 hour' where id = $1`, [p.heroId]);
  let r, calls = 0;
  do { r = await p.call('sync'); calls++; } while (r?.catching_up && calls < 40);
  const [ses] = await sql(`select * from public.auto_sessions where character_id = $1 order by id desc limit 1`, [p.heroId]);
  assert.ok(ses.fights > 20, `${ses.fights} fights`);
  console.log(`an hour of night Auto-Battle one land out: ${ses.fights} fights, ${ses.won} won, ${ses.ambushes} ambushes, ${ses.est} worked out`);
  assert.ok(ses.ambushes > 0, 'the night brings ambushes');
  // no camp fire can hold against this
  await sql(`update public.combat_tune set val = 0.05 where key = 'gloom_night_tick'`);
  await sql(`update public.characters set hp = 1, hp_updated_at = now() where id = $1`, [p.heroId]);
  await sql(`select public.auto_schedule($1, now())`, [p.heroId]);
  h = await p.hero();
  assert.equal(h.auto_monster, null);
  assert.equal(h.action, null);
});

test('the fast-forward stops at dusk: a block never spans day and night', async () => {
  await clime({ on: true });
  const [u] = await sql(`select public.clime_until($1, now()) u, (public.clime_phase(now())).until p`, [NEAR]);
  assert.ok(new Date(u.u) <= new Date(u.p));
  assert.ok(new Date(u.u) > new Date(), 'ahead of now');
  const sig = async (night) => { await clime({ on: true, night }); return (await one(`select public.clime_sig($1, now()) s`, [NEAR])).s; };
  assert.notEqual(await sig(true), await sig(false));
});

test('the map and the almanac', async () => {
  await clime({ on: true });
  const p = await hero('Reader');
  const map = await p.call('clime_map');
  assert.equal(typeof map.night, 'boolean');
  assert.ok(map.weather && typeof map.weather === 'object');
  const al = await p.call('clime_almanac');
  assert.equal(al.days.length, 28);
  assert.equal(al.seasons.length, 4);
  assert.ok(al.weather.length >= 10);
  assert.equal(Number(al.tune.gloom_night_tick), 0.006);
});

test('at night monsters come to the noise of a fight more often', async () => {
  const p = await hero('Loud', { level: 13 });
  await clime({ on: true, night: false });
  await p.call('start_fight', { p_monster: 'stray_hound_heathley' });
  await sql(`update public.battles set turn = 3 where character_id = $1 and status = 'active'`, [p.heroId]);
  // 500 rolls of the same turn: played fights are too few to tell 15% from its night share.
  const helpers = async (night) => {
    await clime({ on: true, night });
    await monsterAid(0.15);
    return num(`select count(*) from public.battles b, generate_series(1, 500) g
                 where b.character_id = $1 and b.status = 'active' and coalesce(((public.battle_aid(b)).m_state ->> 'aid')::int, 0) + 0 * g > 0`, [p.heroId]);
  };
  const day = await helpers(false), night = await helpers(true);
  assert.ok(day > 40 && night > day * 1.15, `${day} helpers by day, ${night} at night`);
});
