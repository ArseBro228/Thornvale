// v0.30.0: settlement gold grows with the people living there (x1 + x1 per 6 residents, shared out by housing).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, sql, Player } from './helpers.mjs';

useDb();

async function village(region, level, extra = []) {
  const [{ id: gid }] = await sql(`insert into public.guilds (name, tag) values ($1, $2) returning id`, [`Pay ${region.replace(/_/g, ' ')}`.slice(0, 30), 'PAY' + region.slice(0, 1).toUpperCase()]);
  await sql(`update public.regions set owner_kind = 'guild', owner_ref = $2 where id = $1`, [region, gid]);
  const ids = [];
  for (const [i, t] of [['village', level], ...extra].entries()) {
    const [{ id }] = await sql(`insert into public.settlements (region, guild_id, type, name, x, y, level) select $1, $2, $3, $4, r.x + $5 * 0.3, r.y, $6
                                  from public.regions r where r.id = $1 returning id`,
      [region, gid, t[0], `Pay ${t[0]} ${region} ${i}`.replace(/_/g, ' ').slice(0, 32), i + 1, t[1]]);
    ids.push(id);
  }
  return ids;
}
const one = async (q, a) => (await sql(q, a))[0];

test('a full level 3 village earns 21 times its base, a starving one much less', async () => {
  const r = 'sedgemoor';
  const [id] = await village(r, 3);
  await sql(`insert into public.land_economy (region, population) values ($1, 120)
             on conflict (region) do update set population = 120, updated_at = now()`, [r]);
  const s = await one(`select public.settlement_residents(s)::float res, public.settlement_pop_mult(s)::float m,
                              public.settlement_gold_hour(s)::float g, public.settlement_stash_cap(s)::float cap
                         from public.settlements s where id = $1`, [id]);
  assert.equal(s.res, 120);
  assert.equal(s.m, 21);
  assert.equal(s.g, 60 * 21);
  assert.equal(s.cap, 3000 * 21);
  // Two hours of income land in the stash.
  await sql(`update public.settlements set stash = 0, stash_at = now() - interval '2 hours' where id = $1`, [id]);
  const st = await one(`select public.settlement_stash(s)::float v from public.settlements s where id = $1`, [id]);
  assert.ok(Math.abs(st.v - 2520) <= 2, String(st.v));
  await sql(`update public.land_economy set population = 19 where region = $1`, [r]);
  const low = await one(`select public.settlement_pop_mult(s)::float m from public.settlements s where id = $1`, [id]);
  assert.equal(low.m, 4.17);
});

test('residents are shared by housing and buildings that earn nothing still earn nothing', async () => {
  const r = 'rotmire';
  const [v, camp, mine] = await village(r, 1, [['camp', 1], ['mine', 1]]);
  await sql(`insert into public.land_economy (region, population) values ($1, 75)
             on conflict (region) do update set population = 75, updated_at = now()`, [r]);
  const rows = await sql(`select id, public.settlement_residents(s)::float res, public.settlement_gold_hour(s)::float g
                            from public.settlements s where region = $1 order by id`, [r]);
  const by = Object.fromEntries(rows.map((x) => [x.id, x]));
  assert.equal(by[v].res, 60);   // 60 of 75 beds
  assert.equal(by[camp].res, 15);
  assert.equal(by[v].g, 30 * 11);
  assert.equal(by[camp].g, 40 * 3.5);
  assert.equal(by[mine].g, 0);
});

test('settlement_state reports the multiplier, and players cannot call the helpers', async () => {
  const [v, camp] = await village('rotmire', 1, [['camp', 1]]);
  await sql(`update public.land_economy set population = 75, updated_at = now() where region = 'rotmire'`);
  const p = await Player.create('Tallyman');
  const st = Object.fromEntries((await p.call('settlement_state')).settlements.map((x) => [x.id, x]));
  assert.deepEqual([st[v].pop_mult, st[v].residents, st[v].gold_hour], [11, 60, 330]);
  assert.deepEqual([st[camp].pop_mult, st[camp].residents, st[camp].gold_hour], [3.5, 15, 140]);
  const [{ ok }] = await sql(`select has_function_privilege('authenticated', 'public.settlement_gold_hour(public.settlements)', 'execute') ok`);
  assert.equal(ok, false);
});
