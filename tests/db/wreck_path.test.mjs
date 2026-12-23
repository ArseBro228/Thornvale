// v0.26.0: the Wreck of the Gull had no path, so new heroes could never leave the beach.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

test('a new hero can walk from the wreck to Hearthmoor', async () => {
  const p = await Player.create('Beachwalker', { wreck: true });
  assert.equal((await p.hero()).location, 'gull_wreck');
  await p.call('plan_walk', { p_zones: ['hearthmoor'] });
  const h = await p.hero();
  assert.equal(h.action, 'travel');
  assert.equal(h.action_zone, 'hearthmoor');
});

test('every place can be reached on foot from every other place of its land', async () => {
  const cut = await sql(`
    with recursive reach(region, start, z) as (
      select region, min(id), min(id) from public.zones group by region
      union
      select r.region, r.start, case when p.a = r.z then p.b else p.a end
        from reach r join public.zone_paths p on r.z in (p.a, p.b)
    )
    select z.id from public.zones z
     where z.region is not null and not exists (select 1 from reach r where r.region = z.region and r.z = z.id)
     order by z.id`);
  assert.deepEqual(cut.map((r) => r.id), []);
});
