// v0.43.1: the workbench says what XP the running job will give, and a job left alone loses nothing.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

async function crafter(name) {
  const p = await Player.create(name);
  await sql(`update public.characters set city_spot = 'hm_workshop', gold = 10000000 where id = $1`, [p.heroId]);
  await sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, 'ore_1', 3000), ($1, 'ingot_1', 100), ($1, 'plank_1', 100)`, [p.heroId]);
  return p;
}
const xp = async (p) => Number((await sql(`select coalesce(sum(xp), 0) x from public.character_proficiencies where character_id = $1 and prof_id = 'smithing'`, [p.heroId]))[0].x);
const shown = async (p) => (await p.call('get_my_state')).character.craft_job;
/** The app was closed and opened again after the job had ended. */
async function comeBack(p) {
  await sql(`update public.characters set action_started_at = now() - interval '3 days', action_ends_at = now() - interval '1 day' where id = $1`, [p.heroId]);
  await p.call('sync');
}

test('a pattern that cannot fail says exactly what it will give', async () => {
  const p = await crafter('Sure');
  await sql(`insert into public.character_proficiencies (character_id, prof_id, xp) values ($1, 'smithing', public.prof_xp_for(30))`, [p.heroId]);
  await p.call('craft_start', { p_recipe: 'r_ingot_1', p_times: 40 });
  const job = await shown(p);
  assert.equal(job.xp_sure, true);
  assert.equal(job.xp_due, 40, 'one a plank or ingot of the first tier');
  const before = await xp(p);
  assert.equal(before, Number((await sql(`select public.prof_xp_for(30) x`))[0].x), 'nothing before the end');
  await comeBack(p);
  assert.equal(await xp(p) - before, job.xp_due);
  assert.equal((await p.call('get_my_state')).character.craft_job, null);
});

test('a job that can fail says about what it will give, and gives it after the app was closed', async () => {
  const p = await crafter('Novice');
  await p.call('craft_start', { p_recipe: 'r_tool_hammer_1', p_times: 10 });
  const job = await shown(p);
  const [{ need, lv }] = await sql(`select prof_level need, public.prof_level($1, prof) lv from public.recipes where id = 'r_tool_hammer_1'`, [p.heroId]);
  assert.equal(job.xp_sure, need <= lv);
  assert.ok(job.xp_due >= 10 && job.xp_due <= 45, `${job.xp_due}`);
  assert.equal(await xp(p), 0);
  await comeBack(p);
  const got = await xp(p);
  assert.ok(got >= 10 && got <= 45, `${got}`);
});

test('the number on the job follows the failure chance of the pattern', async () => {
  const p = await crafter('Trying');
  // the pattern asks more skill than the hero has: some pieces fail, and a failed one teaches a third
  await sql(`update public.recipes set prof_level = 5 where id = 'r_ingot_1'`);
  await p.call('craft_start', { p_recipe: 'r_ingot_1', p_times: 100 });
  const job = await shown(p);
  const [{ f }] = await sql(`select public.craft_fail_chance(0, 5, 0)::float8 f`);
  assert.equal(job.xp_sure, false);
  assert.equal(job.xp_due, Math.round(100 * (f / 3 + (1 - f) * 1.5)));
});
