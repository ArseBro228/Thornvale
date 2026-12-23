// v0.21.1: the level cap is 70; tiers 8-10 exist for materials and tools.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const hero = async (p) => (await sql('select level, xp, stat_points from public.characters where id = $1', [p.heroId]))[0];

test('a level 40 hero keeps levelling, and stops at 70', async () => {
  const p = await Player.create('Seventy');
  await sql('update public.characters set level = 40, xp = 0, stat_points = 0 where id = $1', [p.heroId]);
  const need = (await sql('select public.xp_to_next(40) n'))[0].n;
  await sql('select public.give_xp($1, $2)', [p.heroId, need]);
  let c = await hero(p);
  assert.equal(c.level, 41);
  assert.ok(c.stat_points >= 5);
  await sql('select public.give_xp($1, $2)', [p.heroId, 2_000_000_000]);
  c = await hero(p);
  assert.equal(c.level, 70);
  assert.ok(c.xp <= (await sql('select public.xp_to_next(70) n'))[0].n);
});

test('points, slots and sockets run on to 70', async () => {
  const [r] = await sql(`select public.perk_points_total(70) web, public.branch_points_total(70) branch,
    public.skill_points_total(70) sp, public.skill_slots(40) s40, public.skill_slots(50) s50, public.skill_slots(70) s70,
    public.skill_sockets(35) k35, public.skill_sockets(50) k50, public.skill_sockets(65) k65`);
  assert.deepEqual(r, { web: 84, branch: 25, sp: 42, s40: 10, s50: 11, s70: 12, k35: 3, k50: 4, k65: 5 });
});

test('the highest tiers: level tiers, materials, refining and tools', async () => {
  const [t] = await sql('select public.level_tier(39) a, public.level_tier(40) b, public.level_tier(50) c, public.level_tier(70) d, public.level_tier(75) e, public.level_tier(80) f, public.level_tier(90) g');
  assert.deepEqual(t, { a: 8, b: 9, c: 11, d: 15, e: 16, f: 17, g: 18 });
  const kinds = await sql("select kind, count(*)::int n from public.resources where tier between 8 and 18 and kind not in ('food', 'oath', 'charter') group by 1");
  assert.equal(kinds.length, 12);   // v0.37.4: rags and cloth too
  assert.ok(kinds.every((k) => k.n === 11));
  // every raw-to-refined chain reaches tier 18, and each recipe's inputs exist
  const bad = await sql(`select r.id from public.recipes r, jsonb_each(r.inputs) e(k, v)
     where r.tier >= 8 and not exists (select 1 from public.resources x where x.id = e.k)
       and not exists (select 1 from public.item_templates i where i.id = e.k)`);
  assert.deepEqual(bad, []);
  const tools = await sql('select tool_kind, max(tool_tier)::int t from public.item_templates where slot = $1 group by 1', ['tool']);
  assert.ok(tools.every((x) => x.t === 18), JSON.stringify(tools));
  assert.equal((await sql('select public.prof_need(18) n'))[0].n, 100);
});
