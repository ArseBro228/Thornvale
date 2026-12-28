// v0.36.1: a night away is worked out hour by hour. What a fight taught the hero, the meals, the weather and the dark count as they were at that hour,
// in Auto-Battle, in Group Auto-Battle and at work.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql, clime } from './helpers.mjs';

useDb();

const one = async (q, params = []) => (await sql(q, params))[0];
const num = async (q, params = []) => Number((await one(`select (${q}) as v`, params)).v);

async function hero(name, { cls = 'warden', level = 20, zone = 'mossy_hollow', role = null } = {}) {
  const p = await Player.create(name);
  await sql(`update public.characters set class = $2, role = $3, level = $4, str = 60, agi = 40, intellect = 60, vit = 60, gold = 1000 where id = $1`, [p.heroId, cls, role, level]);
  await p.moveTo(zone);
  await sql(`update public.characters set hp = (select max_hp from public.char_stats($1)), hp_updated_at = now() where id = $1`, [p.heroId]);
  return p;
}
async function auto(p, monster = 'thornrat') {
  await sql(`insert into public.monster_records (character_id, monster_id, kills) values ($1, $2, 100) on conflict (character_id, monster_id) do update set kills = 100`, [p.heroId, monster]);
  await p.call('start_auto', { p_monster: monster });
}
const back = (p, h) => sql(`update public.characters set action_started_at = action_started_at - $2::interval, action_ends_at = action_ends_at - $2::interval,
  hp_updated_at = hp_updated_at - $2::interval where id = $1`, [p.heroId, `${h} hours`]);
async function catchUp(p, max = 60) {
  let r, n = 0;
  do { r = await p.call('sync'); n++; } while (r?.catching_up && n < max);
  return r;
}
const session = (p) => one(`select * from public.auto_sessions where character_id = $1 order by id desc limit 1`, [p.heroId]);
const deeds = async (p) => (await one(`select d from public.hero_deeds where character_id = $1`, [p.heroId]))?.d ?? {};
const logs = async (p) => (await sql(`select body from public.adventure_log where character_id = $1 order by id`, [p.heroId])).map((r) => r.body);

/** A gathering place: wild (beyond the hearth-light, gloom 2 or more) or a town's own works. */
const site = async (wild) => (await one(`select z.id from public.zones z join public.regions r on r.id = z.region
   where z.gather = 'herbs' and r.open and z.min_level <= 20 and public.zone_safe(z) = $1 and r.gloom >= $2 order by z.min_level desc, z.id limit 1`, [!wild, wild ? 2 : 1])).id;
// Nothing jumps out of the bushes in these tests: they are about the dark.
const calm = () => sql(`create or replace function public.site_ambush_secs() returns numeric language sql immutable as 'select 1000000000000::numeric'`);
async function work(p, zone, h) {
  await p.moveTo(zone);
  await p.call('gather', { p_times: 0 });
  await sql(`update public.characters set gather_run = gather_run || jsonb_build_object('started', now() - $2::interval) where id = $1`, [p.heroId, `${h} hours`]);
  await back(p, h);
  await catchUp(p);
  return (await p.hero()).gather_run;
}

test('the end of a fight is saved in one piece: Auto-Battle counts blows, combos and crits for the growing nodes', async () => {
  // Every fight blow by blow: a worked-out block repeats a dozen fights, and a dozen fights may see no crit.
  await sql(`create or replace function public.auto_ff_min_sample() returns int language sql immutable as 'select 100000'`);
  const p = await hero('Nwdeed');
  await auto(p);
  await back(p, 0.4);
  await catchUp(p);
  const s = await session(p);
  const d = await deeds(p);
  assert.ok(s.won >= 10, `${s.won} won`);
  assert.equal(Number(d.wins), Number(s.won), JSON.stringify(d));
  assert.ok(Number(d.crits) > 0, `no crit was counted: ${JSON.stringify(d)}`);
  assert.ok(Number(d.blows ?? 0) + Number(d.clean ?? 0) > 0, `neither a blow nor a clean fight: ${JSON.stringify(d)}`);
});

test('the quick way and the fights blow by blow teach the same', async () => {
  const per = async (name, sample) => {
    if (sample) await sql(`create or replace function public.auto_ff_min_sample() returns int language sql immutable as 'select ${sample}'`);
    const p = await hero(name);
    await auto(p);
    await back(p, 1.5);
    await catchUp(p);
    const s = await session(p), d = await deeds(p);
    return { est: s.est, won: Number(s.won), blows: Number(d.blows ?? 0) / Number(s.won), clean: Number(d.clean ?? 0) / Number(s.won), wins: Number(d.wins) };
  };
  const quick = await per('Nwquick');
  const real = await per('Nwreal', 100000);
  assert.ok(quick.est > quick.won / 2, `${quick.est} of ${quick.won} worked out`);
  assert.equal(real.est, 0);
  assert.equal(quick.wins, quick.won);
  // A dozen real fights stand for the whole night, so the numbers differ a little. Before, every worked-out win counted as 4 blows and 2 crits.
  assert.ok(Math.abs(quick.blows - real.blows) < 0.3, `blows a win: ${quick.blows} and ${real.blows}`);
  assert.ok(Math.abs(quick.clean - real.clean) < 0.3, `clean wins: ${quick.clean} and ${real.clean}`);
});

test('a hero whose numbers change in a fight gets the quick way too', async () => {
  const p = await hero('Nwbones', { cls: 'necromancer' });
  await auto(p);
  await back(p, 2);
  await catchUp(p);
  const s = await session(p);
  assert.ok(s.est > s.fights / 2, `${s.est} of ${s.fights} worked out`);
});

test('a Mimic learns Echoes in Auto-Battle', async () => {
  const p = await hero('Nwmimic', { cls: 'mimic', level: 24, zone: 'weeping_fen' });
  await sql(`delete from public.character_skills where character_id = $1 and skill_id in (select id from public.skills where scope = 'echo')`, [p.heroId]);
  await auto(p, 'reed_strangler');
  await back(p, 0.5);
  await catchUp(p);
  const got = await sql(`select k.fx ->> 'echo' e from public.character_skills x join public.skills k on k.id = x.skill_id where x.character_id = $1 and k.scope = 'echo'`, [p.heroId]);
  assert.ok(got.length > 0, 'nothing was learned from half an hour of fights');
});

test('a meal works for the hours it lasted, not for the hour of the return', async () => {
  const p = await hero('Nwmeal');
  const [dish] = await sql(`insert into public.dishes (sig, name, name_parts, method, drink, tier, strength, main, side, harmony, minutes, ingredients)
      values ('nwmeal', 'Test Roast', '[]', 'roast', false, 3, 5, 'hearty', null, 1, 60, '{}') returning id`);
  await sql(`select public.play_at(array[$1::uuid], now() - interval '3 hours')`, [p.heroId]);
  await sql(`insert into public.character_meals (character_id, slot, dish_id, until) values ($1, 'meal', $2, now() - interval '2 hours')`, [p.heroId, dish.id]);
  await sql(`select public.play_at(null, null)`);
  const bare = await num(`select max_hp from public.char_stats($1)`, [p.heroId]);
  const works = async (ago) => {
    await sql(`select public.play_at(array[$1::uuid], now() - $2::interval)`, [p.heroId, ago]);
    const hp = await num(`select max_hp from public.char_stats($1)`, [p.heroId]);
    await sql(`select public.play_at(null, null)`);
    return hp > bare;
  };
  assert.equal(await works('4 hours'), false, 'not eaten yet');
  assert.equal(await works('150 minutes'), true, 'it works');
  assert.equal(await works('1 hour'), false, 'over');
  assert.equal(await num(`extract(epoch from public.meal_edge($1, now() - interval '4 hours') - now()) / 3600`, [p.heroId]), -3);
  assert.equal(await num(`extract(epoch from public.meal_edge($1, now() - interval '150 minutes') - now()) / 3600`, [p.heroId]), -2);
  assert.equal((await one(`select current_setting('tv.at', true) v`)).v, '', 'the clock is back');
  // v0.36.2: a second helping while the first still works makes the meal longer, it does not move its start
  const since = () => num(`select extract(epoch from now() - since) / 60 from public.character_meals where character_id = $1`, [p.heroId]);
  await sql(`update public.character_meals set until = now() + interval '20 minutes' where character_id = $1`, [p.heroId]);
  assert.ok(await since() < 1, 'the old meal was over: this one is new');
  await sql(`alter table public.character_meals disable trigger meal_since`);
  await sql(`update public.character_meals set since = now() - interval '40 minutes' where character_id = $1`, [p.heroId]);
  await sql(`alter table public.character_meals enable trigger meal_since`);
  await sql(`update public.character_meals set until = now() + interval '80 minutes' where character_id = $1`, [p.heroId]);
  assert.ok(Math.abs(await since() - 40) < 1, 'the same dish again: it has worked for 40 minutes');
});

test('in the wild the night ends the work when it takes the last health; the haul stays and the way home is free', async () => {
  await clime({ on: true, night: true });
  await calm();
  const p = await hero('Nwwild');
  const zone = await site(true);
  const run = await work(p, zone, 8);
  assert.equal(run.why, 'dark', JSON.stringify(run));
  assert.ok(run.tries > 5, `${run.tries} tries`);
  assert.equal(run.dark_at, undefined);
  const h = await p.hero();
  assert.notEqual(h.location, zone);
  assert.equal(h.action, null);
  assert.equal(await num(`public.zone_gloom($1)`, [h.location]), 0, 'by a hearth');
  assert.equal(Number(h.gold), 1000, 'nobody pays for a rescue while away');
  assert.ok(await num(`public.current_hp($1)`, [p.heroId]) > 0.9 * await num(`select max_hp from public.char_stats($1)`, [p.heroId]), 'has slept since');
  assert.ok((await logs(p)).some((l) => l.startsWith('The dark takes the last of your strength while you work.')));
});

test("a town's own works are safe all night, and by day the wild is too", async () => {
  await clime({ on: true, night: true });
  const a = await hero('Nwtown');
  const zoneA = await site(false);
  const night = await work(a, zoneA, 4);
  assert.ok(!night.ended || night.why === 'full', JSON.stringify(night));
  assert.equal((await a.hero()).location, zoneA);
  await clime({ on: true, night: false });
  await calm();
  const b = await hero('Nwday');
  const zoneB = await site(true);
  const day = await work(b, zoneB, 1);
  assert.notEqual(day.why, 'dark');
  assert.equal((await b.hero()).location, zoneB);
});

test('twelve hours count, and a night that ended the work long ago is not lost', async () => {
  await clime({ on: true, night: true });
  await calm();
  const p = await hero('Nwlate');
  const run = await work(p, await site(true), 20);
  assert.equal(run.why, 'dark');
  assert.ok(run.tries > 5, `${run.tries} tries: the time before the fall counts`);
});

async function group(names, zone, monster, rest = 60) {
  const hs = [];
  for (const n of names) hs.push(await hero(n, { zone }));
  const [{ id: pid }] = await sql(`insert into public.parties (leader_id) values ($1) returning id`, [hs[0].heroId]);
  for (const p of hs) await sql(`insert into public.party_members (character_id, party_id) values ($1, $2)`, [p.heroId, pid]);
  const [r] = await sql(`insert into public.party_autos (party_id, leader_id, monster_id, monster_name, zone_id, rest_at)
      select $1, $2, m.id, m.name, $4, $5 from public.monsters m where m.id = $3 returning *`, [pid, hs[0].heroId, monster, zone, rest]);
  await sql(`update public.characters set group_auto = $1, action = 'group', seen_at = now() where id = any($2::uuid[])`, [r.id, hs.map((p) => p.heroId)]);
  await sql(`insert into public.auto_sessions (character_id, monster_id, monster_name, group_run) select x, $2, 'x', $3 from unnest($1::uuid[]) x`, [hs.map((p) => p.heroId), monster, r.id]);
  return { hs, rid: r.id };
}
const wild = () => one(`select m.id, m.zone_id from public.monsters m join public.zones z on z.id = m.zone_id join public.regions r on r.id = z.region
   where m.kind = 'normal' and not z.city and z.dungeon is null and r.open and r.gloom = 3 and z.min_level <= 20 order by m.id limit 1`);
const schedule = (rid) => num(`select extract(epoch from public.party_auto_schedule(r, now()) - now()) from public.party_autos r where r.id = ${Number(rid)}`);

test('a group rests as slowly in the dark as a hero alone', async () => {
  const m = await wild();
  const { hs, rid } = await group(['Nwgone', 'Nwgtwo'], m.zone_id, m.id, 80);
  const hurt = () => sql(`update public.characters set hp = 0.4 * (select max_hp from public.char_stats(id)), hp_updated_at = now() where id = $1`, [hs[1].heroId]);
  await clime({ on: true, night: false });
  await hurt();
  const day = await schedule(rid);
  await clime({ on: true, night: true });
  await hurt();
  const night = await schedule(rid);
  assert.ok(night > day * 1.5, `by day ${day} s, at night ${night} s`);
  const alone = await num(`select public.rest_secs(c, floor(0.4 * s.max_hp)::int, ceil(0.8 * s.max_hp)::int, s.max_hp, now()) from public.characters c cross join public.char_stats(c.id) s where c.id = '${hs[1].heroId}'`);
  assert.ok(night >= alone, `${night} s for the group, ${alone} s alone`);
});

test('where no camp fire can keep up, the group goes home, and everybody reads why', async () => {
  const m = await wild();
  const { hs, rid } = await group(['Nwdone', 'Nwdtwo'], m.zone_id, m.id, 80);
  await clime({ on: true, night: true });
  await sql(`update public.combat_tune set val = 0.2 where key = 'gloom_night_tick'`);
  await sql(`update public.characters set hp = 1, hp_updated_at = now() where id = $1`, [hs[1].heroId]);
  await schedule(rid);
  const r = await one(`select status, end_reason from public.party_autos where id = $1`, [rid]);
  assert.deepEqual([r.status, r.end_reason], ['ended', 'dark']);
  for (const p of hs) {
    const h = await p.hero();
    assert.equal(h.group_auto, null);
    assert.equal(h.action, null);
    assert.equal((await session(p)).end_reason, 'dark');
    assert.ok((await logs(p)).some((l) => l.includes('the dark presses in faster than your camp fires can mend you')));
  }
});

test('the summary of a night says when the run ended and that it was the dark', async () => {
  const m = await wild();
  const p = await hero('Nwstop', { zone: m.zone_id });
  await auto(p, m.id);
  await sql(`update public.auto_sessions set started_at = now() - interval '6 hours' where character_id = $1`, [p.heroId]);
  await clime({ on: true, night: true });
  await sql(`update public.combat_tune set val = 0.2 where key = 'gloom_night_tick'`);
  await sql(`update public.characters set hp = 1, hp_updated_at = now() - interval '5 hours' where id = $1`, [p.heroId]);
  await sql(`select public.play_at(array[$1::uuid], now() - interval '5 hours')`, [p.heroId]);
  await sql(`select public.auto_schedule($1, now() - interval '5 hours')`, [p.heroId]);
  await sql(`select public.play_at(null, null)`);
  const s = await session(p);
  assert.equal(s.end_reason, 'dark');
  const h = await num(`select extract(epoch from now() - ended_at) / 3600 from public.auto_sessions where id = ${Number(s.id)}`);
  assert.ok(Math.abs(h - 5) < 0.01, `ended ${h} hours ago`);
  // The next stop is an ordinary one again.
  await clime({ on: false });
  await auto(p, m.id);
  await p.call('stop_auto');
  assert.equal((await session(p)).end_reason, 'stopped');
});

test('the skills of a fight ask once for the Sigils and the rules of the tree', async () => {
  const src = (await one(`select prosrc s from pg_proc where oid = 'public.battle_skills(public.battles)'::regprocedure`)).s;
  assert.equal(src.split('sigils_owned(').length - 1, 1);
  assert.equal(src.split('hero_rules(').length - 1, 1);
  assert.match(src.slice(0, src.indexOf('from public.character_skills')), /sigils_owned\(.*hero_rules\(/s, 'before the query, not in it');
});
