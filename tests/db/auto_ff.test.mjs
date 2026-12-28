// v0.22.19: a long Auto-Battle backlog is worked out in blocks from the hero's latest real fights
// instead of being replayed fight by fight, with the same rewards a fight gives.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { counted, useDb, Player, sql } from './helpers.mjs';

useDb();

async function autoHero(name, { level = 12, monster = 'thornrat', zone = 'mossy_hollow' } = {}) {
  const p = await Player.create(name);
  await sql(`update public.characters set class = 'warden', level = $2, str = 25, agi = 25, intellect = 25, vit = 30 where id = $1`, [p.heroId, level]);
  await sql(`update public.characters set hp = (select max_hp from public.char_stats($1)) where id = $1`, [p.heroId]);
  await p.moveTo(zone);
  await sql(`insert into public.monster_records (character_id, monster_id, kills) values ($1, $2, 100)
             on conflict (character_id, monster_id) do update set kills = 100`, [p.heroId, monster]);
  await p.call('start_auto', { p_monster: monster });
  return p;
}
// As if `min` minutes had passed since the next fight was due.
const passTime = (p, min) => sql(`update public.characters set action_ends_at = action_ends_at - $2::interval where id = $1`, [p.heroId, `${min} minutes`]);
const session = async (p) => (await sql(`select * from public.auto_sessions where character_id = $1 order by id desc limit 1`, [p.heroId]))[0];
async function catchUp(p, max = 40) {
  let calls = 0, r;
  do { r = await p.call('sync'); calls++; } while (r?.catching_up && calls < max);
  return { calls, state: r };
}

test('a night away is worked out in a few requests, not hundreds', async () => {
  const p = await autoHero('NightOwl');
  await passTime(p, 6 * 60);
  const { calls, state } = await catchUp(p);
  const s = await session(p);
  assert.ok(!state.catching_up, 'caught up');
  // Each request works for a second or two and then answers, so a busy machine needs some more of them (usually it is 1 or 2).
  assert.ok(calls <= 20, `${calls} requests`);
  // 10-second searches plus the fights themselves (2 s a turn, v0.22.24) for six hours.
  assert.ok(s.fights > 1300 && s.fights < 1900, `${s.fights} fights`);
  assert.ok(s.est > s.fights * 0.9, `${s.est} of ${s.fights} worked out`);
  assert.equal(s.won, s.fights);
  const h = await p.hero();
  assert.equal(h.action, 'hunt');
  assert.ok(new Date(h.action_ends_at) > new Date(state.server_time), 'the next fight is ahead');
  // v0.22.29: helpers that came running and fell count as kills of their own.
  assert.ok(h.kills >= s.won, `${h.kills} kills, ${s.won} won fights`);
  const [all] = await sql(`select sum(kills)::int k from public.monster_records where character_id = $1`, [p.heroId]);
  assert.equal(all.k - 100, h.kills, 'every kill is on some monster record');
  const [rec] = await sql(`select fights, kills from public.monster_records where character_id = $1 and monster_id = 'thornrat'`, [p.heroId]);
  assert.ok(rec.kills >= 100 + s.won - s.ambushes);
  // The client's list of sessions does not carry the sample.
  const mine = await p.call('auto_sessions_mine', { p_limit: 5 });
  assert.equal(mine[0].est, s.est);
  assert.equal(mine[0].sample, undefined);
});

test('worked-out fights bring what real fights bring, at the same rates', async () => {
  // v0.27.0: the rates below are the thornrat's own; switch the level-gap falloff off (rolled back after the test).
  await sql(`update public.combat_tune set val = 1 where key = 'reward_gap_step'`);
  const p = await autoHero('Ratcatcher');
  await sql(`update public.characters set auto_salvage = '{"on": true, "keep": {}, "rules": [{"name": "Simple", "on": true, "rarities": ["trash", "common", "uncommon", "rare", "epic", "legendary", "mythical"]}]}'::jsonb where id = $1`, [p.heroId]);
  await passTime(p, 5 * 60);
  await catchUp(p);
  const s = await session(p);
  const wins = s.won - s.ambushes;
  // Gear: every drop of the place and the monster has its own chance each fight; one of those that came up is found.
  const [{ p_any }] = await sql(`select 1 - exp(sum(ln(1 - chance))) as p_any from (
      select chance from public.zone_loot where zone_id = 'mossy_hollow'
      union all select chance from public.monster_loot where monster_id = 'thornrat' and chance is not null) x`);
  const drops = (await sql(`select coalesce(sum(qty), 0)::int n from public.character_resources where character_id = $1 and (resource_id like 'ingot%' or resource_id like 'leather%' or resource_id like 'cloth%' or resource_id like 'plank%')`, [p.heroId]))[0].n;
  assert.ok(drops > 0, 'dismantled gear left materials');
  const kinds = new Set(s.items.map((i) => i.id));
  assert.ok(kinds.size >= 5, `only ${[...kinds]} dropped: drops must be rolled per fight`);
  assert.ok(s.items.length === 300, 'the session list is full (300 at most)');
  // Thornrat: gold 2-5 a fight (v0.36.4); two hides from 35% of kills (ambushers leave more, and the smallest dismantled pieces give two), meat from 30%. A thornrat is a beast, so its essence comes from dismantled gear alone (v0.37.4). How many ambushers (who pay more) the sample holds is up to chance.
  assert.ok(Number(s.gold) / s.won > 3.15 && Number(s.gold) / s.won < 4.4, `gold per fight ${Number(s.gold) / s.won}`);
  const res = s.res;
  assert.ok(res.hide_1 / wins > 0.6 && res.hide_1 / wins < 1.05, `hides ${res.hide_1 / wins}`);
  assert.ok((res.essence_1 ?? 0) / wins < 0.1, `essence ${res.essence_1 / wins}`);
  assert.ok(Math.abs(res.ing_stringy_meat / wins - 0.30) < 0.05, `meat ${res.ing_stringy_meat / wins}`);
  assert.ok(Number(p_any) > 0.3);
  const h = await p.hero();
  // With the falloff off the hero levels up: count the XP the new levels took.
  const [{ spent }] = await sql(`select coalesce(sum(public.xp_to_next(l)), 0)::bigint spent from generate_series(12, $1::int - 1) l`, [h.level]);
  assert.equal(Number(h.xp) + Number(spent), Number(s.xp));
  // Proficiency with the weapon in hand: 2 a win at tier 1.
  const [prof] = await sql(`select max(xp)::int xp from public.character_proficiencies where character_id = $1 and prof_id not in ('skinning', 'enchanting')`, [p.heroId]);
  assert.ok(prof.xp >= 2 * s.won, `weapon practice ${prof.xp} for ${s.won} wins`);
  // Wear happened too.
  const [{ worn }] = await sql(`select coalesce(sum(max_durability - durability), 0)::int worn from public.inventory where character_id = $1 and equipped`, [p.heroId]);
  assert.ok(worn > 0, 'gear wore down');
});

test('the sample starts over when the hero changes', async () => {
  const p = await autoHero('Turncoat');
  await passTime(p, 2);
  await catchUp(p);
  let s = await session(p);
  assert.ok(s.sample.length >= 8, `${s.sample.length} fights sampled`);
  assert.equal(s.est, 0, 'a short absence is played for real');
  // Much stronger now: what the old fights showed no longer holds.
  await sql(`update public.characters set str = str + 40 where id = $1`, [p.heroId]);
  await passTime(p, 0.2);
  await p.call('sync');
  s = await session(p);
  assert.equal(s.sample.length, 1);
});

test('a defeat in the sample can end a worked-out block, and Auto-Battle stops', async () => {
  const p = await autoHero('Unlucky');
  await sql(`update public.characters set gold = 1000 where id = $1`, [p.heroId]);
  await passTime(p, 2);
  await catchUp(p);
  let s = await session(p);
  assert.ok(s.sample.length >= 8);
  // Pretend most of the recent fights were lost.
  await sql(`update public.auto_sessions set sample = (select jsonb_agg(x || '{"st": "lost", "xp": 0, "gold": 0, "hp": 0}'::jsonb) from jsonb_array_elements(sample) x) where id = $1`, [s.id]);
  await passTime(p, 60);
  const { calls } = await catchUp(p);
  s = await session(p);
  const h = await p.hero();
  assert.ok(calls <= 2);
  assert.equal(h.auto_monster, null, 'Auto-Battle stopped');
  assert.equal(s.end_reason, 'defeat');
  assert.equal(s.lost, 1);
  const [b] = await sql(`select status, log from public.battles where character_id = $1 order by id desc limit 1`, [p.heroId]);
  assert.equal(b.status, 'lost');
  assert.ok(b.log.some((l) => l.k === 'l_auto_ff_lost'), 'the fight row says it was worked out');
  assert.equal(h.hp, 0);
});

test('a block stops at a level-up and real fights take a new sample', async () => {
  const p = await autoHero('Climber', { level: 3 });
  await passTime(p, 2);
  await catchUp(p);
  let s = await session(p);
  const xpEach = Number(s.xp) / s.won;
  assert.ok(xpEach > 0);
  // A few fights short of the next level.
  await sql(`update public.characters set xp = public.xp_to_next(level) - $2::int where id = $1`, [p.heroId, Math.round(xpEach * 20)]);
  await passTime(p, 20);
  const [{ r }] = await sql(`select public.auto_ff(id, action_ends_at) r from public.characters where id = $1`, [p.heroId]);
  const h = await p.hero();
  // Twenty minutes hold over a hundred fights. How many the level takes depends on how rare the first few monsters were.
  assert.ok(r.n >= 10 && r.n <= 45, `the block ended at the level-up: ${JSON.stringify(r)}`);
  assert.equal(h.level, 4);
  assert.ok(Number(h.xp) < xpEach * 3, `only just past the level: ${h.xp} XP`);
  // The next real fight sees a different hero and starts the sample again.
  await p.call('sync');
  s = await session(p);
  assert.ok(s.sample.length < 8 || s.est > r.n, JSON.stringify({ sample: s.sample.length, est: s.est }));
});

test('supplies are not spent beyond what the pouch holds', async () => {
  const p = await autoHero('Thrifty');
  await passTime(p, 2);
  await catchUp(p);
  const s = await session(p);
  const belt = s.sample_ctx.belt;
  assert.ok(belt, 'a healing item is on the belt');
  // Pretend every recent fight needed two of them, with only five left.
  await sql(`update public.auto_sessions set sample = (select jsonb_agg(x || '{"uh": 2}'::jsonb) from jsonb_array_elements(sample) x) where id = $1`, [s.id]);
  await sql(`update public.character_consumables set qty = 5 where character_id = $1 and consumable_id = $2`, [p.heroId, belt]);
  await passTime(p, 30);
  const [{ r }] = await sql(`select public.auto_ff(id, action_ends_at) r from public.characters where id = $1`, [p.heroId]);
  const [{ qty }] = await sql(`select qty from public.character_consumables where character_id = $1 and consumable_id = $2`, [p.heroId, belt]);
  assert.deepEqual([r.n, qty], [2, 1], 'two such fights, and the third is fought for real');
  await p.call('sync');
});

test('only the time that has passed is worked out', async () => {
  const p = await autoHero('Punctual');
  await passTime(p, 2);
  await catchUp(p);
  const s = await session(p);
  await sql(`update public.auto_sessions set sample = (select jsonb_agg(x || '{"secs": 20, "xp": 1}'::jsonb) from jsonb_array_elements(sample) x) where id = $1`, [s.id]);
  await sql(`update public.characters set action_ends_at = now() - interval '10 minutes' where id = $1`, [p.heroId]);
  const [{ r, ahead }] = await sql(`select r, extract(epoch from (r ->> 'next')::timestamptz - now())::numeric::int ahead from (select public.auto_ff(id, action_ends_at) r from public.characters where id = $1) x`, [p.heroId]);
  assert.deepEqual([r.n, ahead], [31, 20], 'one fight every 20 seconds, the last one begins now');
});

test('a plain state refresh works the stat sheet out once', async () => {
  const p = await autoHero('Idler');
  await p.call('stop_auto');
  await p.call('sync');
  const sheets = await counted('char_stats_calc');
  for (let i = 0; i < 5; i++) await p.call('sync');
  assert.ok((await sheets()) <= 5, `${await sheets()} times for 5 requests`);
  // The remembered numbers never leak into the next statement.
  const [{ on, val, sheet }] = await sql(`select current_setting('tv.cs_on', true) as on, public.stats_recall('pb', $1) as val, public.stats_recall('cs', $1) as sheet`, [p.heroId]);
  assert.equal(on, '0');
  assert.deepEqual([val, sheet], [null, null]);
});

test('remembered bonuses match fresh ones', async () => {
  const p = await autoHero('Checker');
  await sql(`insert into public.character_perks (character_id, perk_id, rank) select $1, id, 1 from public.perks where class = 'web' order by id limit 25 on conflict do nothing`, [p.heroId]);
  const effs = ['atk_pct', 'hp_pct', 'crit', 'dodge', 'xp_pct', 'gold_pct', 'loot_pct', 'a_str', 'a_vit', 'hunt_speed', 'lifesteal'];
  const fresh = await sql(`select e, public.perk_bonus($1, e)::text v from unnest($2::text[]) e`, [p.heroId, effs]);
  await sql(`select set_config('tv.cs_on', '1', true)`);
  const first = await sql(`select e, public.perk_bonus($1, e)::text v from unnest($2::text[]) e`, [p.heroId, effs]);
  const again = await sql(`select e, public.perk_bonus($1, e)::text v from unnest($2::text[]) e`, [p.heroId, effs]);
  assert.deepEqual(first.map((r) => Number(r.v)), fresh.map((r) => Number(r.v)));
  assert.deepEqual(again.map((r) => Number(r.v)), fresh.map((r) => Number(r.v)));
  // Learning something new mid-replay is noticed.
  await sql(`insert into public.character_perks (character_id, perk_id, rank)
             select $1, id, 1 from public.perks where class = 'web' and id not in (select perk_id from public.character_perks where character_id = $1) order by id limit 40`, [p.heroId]);
  const after = await sql(`select e, public.perk_bonus($1, e)::text v from unnest($2::text[]) e`, [p.heroId, effs]);
  await sql(`select set_config('tv.cs_on', '0', true)`);
  const truth = await sql(`select e, public.perk_bonus($1, e)::text v from unnest($2::text[]) e`, [p.heroId, effs]);
  assert.deepEqual(after.map((r) => Number(r.v)), truth.map((r) => Number(r.v)));
});
