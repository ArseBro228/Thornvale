// The page of the settlements and the step of a land do each piece of work once, and the page says about another guild's
// buildings only what its screen shows.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, sql, Player, counted } from './helpers.mjs';

useDb();

const LAND = 'sedgemoor';
async function town() {
  const [{ id: gid }] = await sql(`insert into public.guilds (name, tag) values ('Lighter Lands', 'LL') returning id`);
  await sql(`update public.regions set owner_kind = 'guild', owner_ref = $2 where id = $1`, [LAND, gid]);
  const ids = [];
  for (const [i, [type, level]] of [['village', 3], ['camp', 2], ['farm', 1], ['mine', 2], ['castle', 1], ['city', 1]].entries()) {
    const [{ id }] = await sql(`insert into public.settlements (region, guild_id, type, name, x, y, level, upgrades)
      select $1, $2, $3, $4, r.x + $5 * 0.05, r.y, $6, (select coalesce(jsonb_object_agg(k, 2), '{}') from public.settlement_types t, jsonb_object_keys(t.tracks) k where t.id = $3)
        from public.regions r where r.id = $1 returning id`, [LAND, gid, type, `Lighter ${type}`, i, level]);
    ids.push(id);
  }
  await sql(`insert into public.land_economy (region, population, food) values ($1, 90, 500)
             on conflict (region) do update set population = 90, food = 500`, [LAND]);
  return { gid, ids };
}

test('the step of a land works out the numbers of each building once, however many stand in it', async () => {
  const { ids } = await town();
  await sql(`update public.land_economy set updated_at = now() - interval '3 hours' where region = $1`, [LAND]);
  const worked = await counted('stl_numbers');
  await sql('select public.economy_tick($1)', [LAND]);
  assert.equal(await worked(), ids.length);
  const [{ stash }] = await sql(`select sum(stash)::float stash from public.settlements where region = $1`, [LAND]);
  assert.ok(stash > 0, 'taxes were paid');
});

test('the numbers of a building go over its improvements once, and are the sum of every effect', async () => {
  await town();
  const want = await sql(`select s.id, floor(t.housing * public.settlement_mult(s.level) * (1 + public.stl_eff(s, t, 'housing')))::float housing,
      round(t.food_hour * public.settlement_mult(s.level) * (1 + public.stl_eff(s, t, 'out')), 1)::float food,
      (t.stability + public.stl_eff(s, t, 'stab'))::float stability, public.stl_eff(s, t, 'tax')::float tax
    from public.settlements s join public.settlement_types t on t.id = s.type where s.region = $1 order by s.id`, [LAND]);
  // (from here on nothing may ask for one effect by itself)
  await sql(`create or replace function public.stl_eff(s public.settlements, t public.settlement_types, e text) returns numeric
             language plpgsql as $$ begin raise exception 'one effect at a time'; end $$`);
  const got = await sql(`select s.id, (n ->> 'housing')::float housing, (n ->> 'food')::float food, (n ->> 'stability')::float stability, (n ->> 'tax')::float tax
    from public.settlements s, public.stl_numbers(s) n where s.region = $1 order by s.id`, [LAND]);
  assert.deepEqual(got, want);
});

test('what a building costs to raise and improve is told to its own guild only', async () => {
  const { gid } = await town();
  const owner = await Player.create('Lighterone'), other = await Player.create('Lightertwo');
  await sql(`insert into public.guild_members (guild_id, character_id, rank) values ($1, $2, 'leader')`, [gid, owner.heroId]);
  const mine = (await owner.call('settlement_state')).settlements, theirs = (await other.call('settlement_state')).settlements;
  assert.equal(mine.length, 6);
  for (const b of mine) {
    assert.ok(b.upgrade_cost > 0, 'upgrade cost');
    assert.equal(typeof b.improve_costs, 'object');
    assert.ok('governor' in b);
  }
  for (const [i, b] of theirs.entries()) {
    for (const k of ['upgrade_cost', 'improve_costs', 'governor']) assert.ok(!(k in b), k);
    // what the screen of somebody else's building shows is all there, and the same as its owner sees
    for (const k of ['name', 'level', 'stash', 'stash_cap', 'res_stash', 'soldiers', 'max_soldiers', 'guard', 'gold_hour', 'pop_mult', 'residents', 'numbers', 'upgrades']) assert.deepEqual(b[k], mine[i][k], k);
  }
  for (const b of [...mine, ...theirs]) for (const k of ['built_at', 'upkeep_at', 'base_gold_hour', 'garrison_pct']) assert.ok(!(k in b), k);
});
