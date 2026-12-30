// v0.45.3: what happened while the player was away stands in the journal at the hour it happened, not at the hour of the return.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql, clime } from './helpers.mjs';

useDb();

const one = async (q, params = []) => (await sql(q, params))[0];
async function hero(name, { zone = 'mossy_hollow', level = 20 } = {}) {
  const p = await Player.create(name);
  await sql(`update public.characters set class = 'warden', level = $2, str = 60, agi = 40, intellect = 60, vit = 60, gold = 100000 where id = $1`, [p.heroId, level]);
  await p.moveTo(zone);
  await sql(`update public.characters set hp = (select max_hp from public.char_stats($1)), hp_updated_at = now() where id = $1`, [p.heroId]);
  await sql(`delete from public.adventure_log where character_id = $1`, [p.heroId]);
  return p;
}
/** What the hero does has gone on for so many hours, and nobody has looked since. */
const back = async (p, h) => {
  await sql(`update public.characters set action_started_at = action_started_at - $2::interval, action_ends_at = action_ends_at - $2::interval, hp_updated_at = hp_updated_at - $2::interval where id = $1`, [p.heroId, `${h} hours`]);
  await sql(`insert into public.hero_visits (character_id, last_at) values ($1, now() - $2::interval) on conflict (character_id) do update set last_at = excluded.last_at, away_from = null, back_at = null`, [p.heroId, `${h} hours`]);
};
async function catchUp(p, max = 60) {
  let r, n = 0;
  do { r = await p.call('sync'); n++; } while (r?.catching_up && n < max);
}
/** [{ kind, body, ago }], the oldest first; ago in minutes. */
const lines = (p) => sql(`select kind, body, extract(epoch from now() - created_at)::float8 / 60 as ago from public.adventure_log where character_id = $1 order by id`, [p.heroId]);
const line = async (p, re) => { const all = await lines(p), hit = all.find((l) => re.test(l.body)); assert.ok(hit, `no line ${re} in ${JSON.stringify(all)}`); return hit; };
const near = (a, b, by, what) => assert.ok(Math.abs(a - b) <= by, `${what}: ${a} minutes ago, not about ${b}`);
const site = async (wild) => (await one(`select z.id from public.zones z join public.regions r on r.id = z.region
   where z.gather = 'herbs' and r.open and z.min_level <= 20 and public.zone_safe(z) = $1 and r.gloom >= $2 order by z.min_level desc, z.id limit 1`, [!wild, wild ? 2 : 1])).id;

test('hours of work: every level, ambush and the end of it have their own time, and "While you were away" goes by it', async () => {
  await clime({ on: true, night: true });
  await sql(`create or replace function public.site_ambush_secs() returns numeric language sql immutable as 'select 900::numeric'`);
  await sql(`update public.combat_tune set val = val / 8 where key = 'gloom_night_tick'`);   // a night that takes hours
  const p = await hero('Ttnight', { zone: await site(true), level: 45 });
  await sql(`update public.characters set vit = 400, str = 400 where id = $1`, [p.heroId]);
  await sql(`update public.characters set hp = (select max_hp from public.char_stats($1)) where id = $1`, [p.heroId]);
  await p.call('gather', { p_times: 0 });
  await back(p, 5);
  await sql(`insert into public.adventure_log (character_id, kind, body, created_at) values ($1, 'trade', 'Somebody bought your sword', now() - interval '290 minutes')`, [p.heroId]);
  await catchUp(p);
  const all = await lines(p), rises = all.filter((l) => /rises to/.test(l.body));
  assert.ok(rises.length > 1 && new Set(rises.map((l) => Math.round(l.ago))).size > 1, `levels at different times: ${JSON.stringify(rises)}`);
  for (const l of all) assert.ok(l.ago > 0 && l.ago <= 300, `${l.body}: ${l.ago}`);
  const fall = await line(p, /^While you were away the dark/), haul = await line(p, /^The dark takes the last/), fights = await line(p, /^Ambushes while you gathered/);
  assert.ok(fall.ago > 5, `${fall.ago}`);
  near(haul.ago, fall.ago, 5, 'the haul and the fall'); near(fights.ago, haul.ago, 0.01, 'the ambushes are told with the haul');
  const { news, since } = await p.call('while_away');
  assert.ok(news.every((n) => Date.parse(n.created_at) > Date.parse(since)));
  assert.deepEqual(news.map((n) => Date.parse(n.created_at)), news.map((n) => Date.parse(n.created_at)).sort((a, b) => b - a), 'the newest first');
  assert.ok(news.findIndex((n) => /bought your sword/.test(n.body)) > 0, 'a sale stands at its hour, though it was written first');
  assert.equal((await one(`select current_setting('tv.log_at', true) v`)).v, '', 'the clock is put back');
});

test('one long stretch of work: a level stands in the middle of it, the haul at the end', async () => {
  const p = await hero('Ttday', { zone: await site(false) });
  await p.call('gather', { p_times: 0 });
  await sql(`insert into public.character_proficiencies (character_id, prof_id, xp) values ($1, 'herbalism', public.prof_xp_for(10) - 20) on conflict (character_id, prof_id) do update set xp = excluded.xp`, [p.heroId]);
  await back(p, 4);
  await sql(`select public.gather_finish($1)`, [p.heroId]);
  const [rise] = (await lines(p)).filter((l) => /^Herbalism rises to/.test(l.body));
  assert.ok(rise.ago > 1 && rise.ago < 239, `${rise.ago}`);
});

test('a hero who stands in the dark falls when the strength runs out', async () => {
  await clime({ on: true, night: true });
  const p = await hero('Ttidle', { zone: await site(true) });
  await sql(`update public.characters set prowl_at = null, hp_updated_at = now() - interval '10 hours', watch_at = now() - interval '10 hours' where id = $1`, [p.heroId]);
  const at = (await one(`select extract(epoch from now() - public.dark_fall_at($1, now() - interval '10 hours', now()))::float8 / 60 v`, [p.heroId])).v;
  await p.call('sync');
  near((await line(p, /^While you were away the dark/)).ago, at, 0.2, 'the fall');
  assert.ok(at > 10, `${at}`);
});

test('Auto-Battle: a level gained at noon was gained at noon', async () => {
  const p = await hero('Ttauto', { level: 6 });
  await sql(`insert into public.monster_records (character_id, monster_id, kills) values ($1, 'thornrat', 100)`, [p.heroId]);
  await p.call('start_auto', { p_monster: 'thornrat' });
  await back(p, 6);
  await catchUp(p);
  const got = (await lines(p)).filter((l) => l.kind !== 'win');
  assert.ok(got.length > 2, JSON.stringify(got));
  assert.ok(Math.max(...got.map((l) => l.ago)) > 120 && got.every((l) => l.ago <= 360), JSON.stringify(got.map((l) => l.ago)));
  const est = Number((await one(`select est from public.auto_sessions where character_id = $1 order by id desc limit 1`, [p.heroId])).est);
  assert.ok(est > 0, 'some of it was worked out in blocks');
});

test('the road and the workbench: arrived and finished then, not now', async () => {
  const p = await hero('Ttroad');
  const [to] = await sql(`select id, name from public.zones where id <> 'mossy_hollow' and region = (select region from public.zones where id = 'mossy_hollow') and city limit 1`);
  await sql(`update public.characters set action = 'travel', action_zone = $2, action_started_at = now() - interval '3 hours', action_ends_at = now() - interval '2 hours' where id = $1`, [p.heroId, to?.id ?? 'mossy_hollow']);
  await p.call('sync');
  near((await line(p, /^You (arrive|discover)/)).ago, 120, 0.01, 'the arrival');
  await sql(`update public.characters set action = 'craft', craft_job = '{"recipe": "no_such_recipe", "name": "a Thing", "n": 1, "secs": 60}', action_started_at = now() - interval '61 minutes', action_ends_at = now() - interval '1 hour' where id = $1`, [p.heroId]);
  await p.call('sync');
  near((await line(p, /^The work on a Thing/)).ago, 60, 0.01, 'the work');
});

test('what happens now is written down with the time of now', async () => {
  const p = await hero('Ttnow');
  await sql(`select public.write_log($1, 'info', 'Now')`, [p.heroId]);
  await sql(`select public.log_at(now() + interval '1 hour')`);
  await sql(`select public.write_log($1, 'info', 'Never later than now')`, [p.heroId]);
  assert.deepEqual((await lines(p)).map((l) => l.ago), [0, 0]);
});
