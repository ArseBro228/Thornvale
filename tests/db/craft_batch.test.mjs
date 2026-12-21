// v0.31.3: a workshop job is no longer cut at 500 pieces, and arrows reach the quiver in one go.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

/** A hero standing at the bench of `station` in Hearthmoor with gold and the given materials. */
async function crafter(name, station, mats) {
  const p = await Player.create(name);
  const [ws] = await sql(`select id, city from public.city_spots where station = $1 and city = 'hearthmoor' limit 1`, [station]);
  await sql(`update public.characters set location = $2, gold = 10000000 where id = $1`, [p.heroId, ws.city]);
  await sql(`update public.characters set city_spot = $2 where id = $1`, [p.heroId, ws.id]);
  for (const [k, v] of Object.entries(mats)) {
    await sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, $2, $3)
               on conflict (character_id, resource_id) do update set qty = excluded.qty`, [p.heroId, k, v]);
  }
  return p;
}
const res = async (p, id) => Number((await sql(`select coalesce(sum(qty), 0) q from public.character_resources where character_id = $1 and resource_id = $2`, [p.heroId, id]))[0].q);

test('one job takes far more than 500 pieces: 2,400 ingots from 7,200 ore', async () => {
  const p = await crafter('Bigsmelter', 'general', { ore_1: 7200 });
  await p.call('craft', { p_recipe: 'r_ingot_1', p_times: 2400 });
  const h = await p.hero();
  assert.equal(h.action, 'craft');
  assert.equal(h.craft_job.n, 2400, 'the job holds every piece asked for');
  const secs = (new Date(h.action_ends_at) - new Date(h.action_started_at)) / 1000;
  assert.ok(Math.abs(secs - 2400 * Number(h.craft_job.secs)) < 1, 'the time is per piece');
  assert.equal(await res(p, 'ore_1'), 7200, 'nothing is spent before the job ends');

  // The work ends: everything is spent and rolled at once.
  await sql(`update public.characters set action_started_at = action_started_at - interval '2 days',
               action_ends_at = now() - interval '1 second' where id = $1`, [p.heroId]);
  await sql(`select public.craft_finish($1)`, [p.heroId]);
  const done = await p.hero();
  assert.equal(done.action, null);
  assert.equal(done.craft_last.n, 2400);
  assert.equal(done.craft_last.ok + done.craft_last.failed, 2400);
  assert.equal(await res(p, 'ingot_1'), done.craft_last.units);
  assert.equal(await res(p, 'ore_1'), 3 * done.craft_last.saved, 'all the ore is used (but what a lesson saved)');
});

test('stopping a big job makes the pieces already finished and spends nothing for the rest', async () => {
  const p = await crafter('Halfway', 'general', { ore_1: 6000 });
  await p.call('craft', { p_recipe: 'r_ingot_1', p_times: 2000 });
  const job = (await p.hero()).craft_job;
  await sql(`update public.characters set action_started_at = now() - make_interval(secs => $2),
               action_ends_at = now() + interval '1 hour' where id = $1`, [p.heroId, 700.5 * Number(job.secs)]);
  await p.call('craft_stop');
  const h = await p.hero();
  assert.equal(h.craft_last.n, 700);
  assert.equal(await res(p, 'ore_1'), 6000 - 3 * (700 - h.craft_last.saved));
});

test('the guard still holds: a job never goes past craft_batch_max()', async () => {
  const [{ m }] = await sql(`select public.craft_batch_max() m`);
  assert.ok(m >= 100000);
  const p = await crafter('Greedy', 'general', { ore_1: 30 });
  await assert.rejects(p.call('craft', { p_recipe: 'r_ingot_1', p_times: 11 }), /You need 33/);
  await p.call('craft', { p_recipe: 'r_ingot_1', p_times: 10 });
  assert.equal((await p.hero()).craft_job.n, 10);
});

test('arrows are counted and reach the quiver in one go: no gear rows, no chat announcements', async () => {
  const p = await crafter('Fletch', 'ranged', { ingot_1: 3000, plank_1: 6000 });
  const [{ ammo }] = await sql(`select ammo from public.item_templates where id = 'arrows_rough'`);
  const [{ n: chat0 }] = await sql(`select count(*)::int n from public.chat_messages`);
  const [{ n: inv0 }] = await sql(`select count(*)::int n from public.inventory where character_id = $1`, [p.heroId]);
  await sql(`select set_config('request.jwt.claim.sub', $1, true)`, [p.userId]);
  await sql(`select public.craft_now('r_arrows_rough', 3000)`);
  const last = (await p.hero()).craft_last;
  assert.equal(last.ok + last.failed, 3000);
  const [{ qty }] = await sql(`select qty from public.character_arrows where character_id = $1 and item_id = 'arrows_rough'`, [p.heroId]);
  // Every good bundle is `ammo` arrows; an exceptional one counts twice.
  assert.equal(qty, (last.ok + last.exc) * ammo);
  const [{ n: inv1 }] = await sql(`select count(*)::int n from public.inventory where character_id = $1`, [p.heroId]);
  assert.equal(inv1, inv0, 'arrows are not bag items');
  const [{ n: chat1 }] = await sql(`select count(*)::int n from public.chat_messages`);
  assert.equal(chat1, chat0, 'no "found a Thornblessed arrows" lines');
});
