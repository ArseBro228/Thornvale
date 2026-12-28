// The ladder of the week and a Group Auto-Battle that went on while its heroes were away (one hero alone: ladders.test.mjs).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const ZONE = 'weeping_fen', MONSTER = 'drowned_knight';
const one = async (q, v = []) => Object.values((await sql(q, v))[0] ?? { x: undefined })[0];
const run = async (g) => (await sql(`select *, next_at > now() as ahead from public.party_autos where id = $1`, [g.id]))[0];
const minute = () => one('select public.party_auto_tick()');
const day = async (p) => (await sql('select level, xp::float8 xp from public.hero_days where character_id = $1', [p.heroId]))[0];

/** As if everybody had gone so many minutes ago, and nobody had looked since. */
async function pass(g, min) {
  const v = [g.id, `${min} minutes`];
  await sql(`update public.party_autos set started_at = started_at - $2::interval, next_at = next_at - $2::interval, look_at = null where id = $1`, v);
  await sql(`update public.characters set seen_at = seen_at - $2::interval, hp_updated_at = hp_updated_at - $2::interval, mana_updated_at = mana_updated_at - $2::interval,
      action_started_at = action_started_at - $2::interval, action_ends_at = action_ends_at - $2::interval where group_auto = $1`, v);
  await sql(`update public.auto_sessions set started_at = started_at - $2::interval where group_run = $1`, v);
  await sql(`update public.party_fights set created_at = created_at - $2::interval, ended_at = ended_at - $2::interval where party_id = $1`, [g.party, v[1]]);
}
/** Two heroes in the middle of a Group Auto-Battle that goes on without them: what its fights are like is known. */
async function away(name) {
  const ps = [await Player.create(`${name}a`), await Player.create(`${name}b`)], ids = ps.map((p) => p.heroId);
  await sql(`update public.characters set class = 'warden', level = 20, xp = 0, str = 80, agi = 60, intellect = 60, vit = 200, side = 'sylvarran', location = $2, city_spot = null, seen_at = now(), watch_at = now()
    where id = any($1)`, [ids, ZONE]);
  await sql(`select public.set_hp(id, 1000000) from unnest($1::uuid[]) id`, [ids]);
  const party = await one(`insert into public.parties (leader_id) values ($1) returning id`, [ids[0]]);
  await sql(`insert into public.party_members (party_id, character_id, joined_at) select $1, x.id, now() + x.o * interval '1 second' from unnest($2::uuid[]) with ordinality x(id, o)`, [party, ids]);
  await sql(`insert into public.monster_records (character_id, monster_id, kills) values ($1, $2, 1000)`, [ids[0], MONSTER]);
  await ps[0].call('party_auto_start', { p_monster: MONSTER, p_opts: { keep_going: false } });
  const g = { ps, ids, party, id: Number(await one(`select group_auto from public.characters where id = $1`, [ids[0]])) };
  await pass(g, 30);
  for (let i = 0; i < 40 && !(await run(g)).ahead; i++) { await sql('update public.party_autos set look_at = null where id = $1', [g.id]); await minute(); }
  assert.equal((await run(g)).known, true);
  await sql(`update public.auto_sessions s set sample = (select jsonb_agg(case k when 0 then x.e else x.e || jsonb_build_object('f', -4 * (x.e ->> 'f')::bigint - k) end order by k desc, x.o)
      from jsonb_array_elements(s.sample) with ordinality x(e, o) cross join generate_series(0, 3) k) where group_run = $1`, [g.id]);
  await sql('delete from public.hero_visits where character_id = any($1)', [ids]);
  await sql('delete from public.hero_days where character_id = any($1)', [ids]);
  return g;
}
/** As if the week had begun this many minutes ago, whatever day it is. */
const weekBegan = (min) => sql(`create or replace function public.ladder_week_at() returns timestamptz language plpgsql stable set search_path to 'public' as $f$ begin return now() - interval '${min} minutes'; end $f$`);

test('a group: fights before the week do not count for it, those since do', async () => {
  const g = await away('Nightpair'), [p] = g.ps;
  await pass(g, 80);
  await weekBegan(40);
  const from = (await p.hero()).xp;
  for (let i = 0; i < 20 && !(await run(g)).ahead; i++) await p.call('sync');   // until everything is in the books, as the game does
  const h = await p.hero(), d = await day(p), part = (h.xp - d.xp) / (h.xp - from);
  assert.equal(h.level, 20);
  assert.ok(part > 0.35 && part < 0.65, `${part} of what was won in twice the time`);
});

test('a group: while its run is behind, the start of the week stays open', async () => {
  const g = await away('Latepair'), [p] = g.ps;
  await pass(g, 80);
  await weekBegan(40);
  await sql(`update public.combat_tune set val = 1 where key = 'party_auto_self'`);   // a big group: its fights wait for the job of the minute
  await sql(`update public.party_autos set known = false where id = $1`, [g.id]);
  await p.call('sync');
  assert.deepEqual(await day(p), { level: 20, xp: null });
  const from = (await p.hero()).xp;
  for (let i = 0; i < 40 && !(await run(g)).ahead; i++) { await sql('update public.party_autos set look_at = null where id = $1', [g.id]); await minute(); }
  const h = await p.hero(), d = await day(p), part = (h.xp - d.xp) / (h.xp - from);
  assert.ok(part > 0.35 && part < 0.65, `${part} of what was won in twice the time`);
});
