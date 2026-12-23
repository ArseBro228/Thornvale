// v0.36.2: materials are worth the work they take, no trade with a workshop or a shop makes gold out of nothing, and the ten tiers are the same on both sides.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { useDb, sql } from './helpers.mjs';

useDb();

test('an hour of gathering is worth about 60% of an hour of fights, at every tier', async () => {
  // A hero with the skill and the tool of the tier; 50 wins an hour; gems of a mine included.
  const rows = await sql(`
    with t as (select g tier, public.prof_need(g) sk, public.tier_level(g) lv from generate_series(1, 10) g),
    c as (select *, greatest(4, (20 + 5 * tier) / (1 + 0.02 * sk + 0.1 * tier)) secs, least(0.97, public.gather_chance(tier, tier) + 0.004 * sk) p from t)
    select c.tier, (3600 / secs * p * ((1 + public.gather_tool_extra(c.tier)) * o.value + public.gather_gem_chance(c.tier) * g.value) / (50 * public.fight_income(lv)))::float share
      from c join public.resources o on o.id = 'ore_' || c.tier join public.resources g on g.id = 'gem_' || c.tier order by 1`);
  assert.equal(rows.length, 10);
  for (const r of rows) assert.ok(r.share > 0.5 && r.share < 0.7, `tier ${r.tier}: ${r.share.toFixed(2)}`);
});

test('no recipe pays more at the Junk Dealer than it costs', async () => {
  const bad = await sql(`
    with cost as (select r.id, r.out_kind, r.out_id, r.out_qty, r.gold + coalesce((select sum(x.value * q.value::int) from jsonb_each_text(r.inputs) q join public.resources x on x.id = q.key), 0) c from public.recipes r)
    select cost.id, cost.c, coalesce(x.value * cost.out_qty, t.value) v from cost
      left join public.resources x on x.id = cost.out_id
      left join public.item_templates t on t.id = cost.out_id and cost.out_kind = 'item'
     where coalesce(x.value * cost.out_qty, t.value) > cost.c`);
  assert.deepEqual(bad, []);
});

test('nothing bought or crafted comes apart into more than it cost', async () => {
  const worth = (tpl) => `(select sum(x.value * q.value::int) from jsonb_each_text(public.dismantle_yield(null::public.inventory, ${tpl})) q join public.resources x on x.id = q.key)`;
  const shop = await sql(`select t.id, s.price, ${worth('t')} g from public.shop_stock s join public.item_templates t on t.id = s.item_id where s.price <= ${worth('t')}`);
  assert.deepEqual(shop, []);
  const made = await sql(`select t.id, r.gold, ${worth('t')} g from public.recipes r join public.item_templates t on t.id = r.out_id where r.out_kind = 'item' and
    ${worth('t')} >= r.gold + (select sum(x.value * q.value::int) from jsonb_each_text(r.inputs) q join public.resources x on x.id = q.key)`);
  assert.deepEqual(made, []);
});

test('every material goes up with its tier; what is not a material keeps its price', async () => {
  const rows = await sql(`select kind, array_agg(value order by tier) v from public.resources where kind in ('ore', 'wood', 'herb', 'hide', 'gem', 'ingot', 'plank', 'leather', 'cutgem', 'essence') group by 1`);
  assert.equal(rows.length, 10);
  for (const r of rows) for (let i = 1; i < 10; i++) assert.ok(r.v[i] > r.v[i - 1], r.kind);
  assert.deepEqual(rows.find((r) => r.kind === 'ore').v, [3, 7, 11, 14, 16, 18, 20, 23, 26, 29]);
  const [k] = await sql(`select (select value from public.resources where id = 'ing_golden_fish') fish, (select value from public.resources where id = 'ing_well_water') water,
    (select value from public.resources where id = 'charter_1') charter, (select value from public.resources where id = 'oath_1') oath`);
  assert.deepEqual(k, { fish: 1500, water: 0, charter: 300, oath: 40 });
});

test('the last three tiers open at 40, 50 and 60: gear, brews, lands and the client agree', async () => {
  const old = await sql(`select t.id from public.item_templates t where t.min_level in (42, 52, 62)
    and (exists (select 1 from public.shop_stock s where s.item_id = t.id) or exists (select 1 from public.recipes r where r.out_id = t.id))`);
  assert.deepEqual(old, []);
  const crafted = await sql(`select r.id from public.recipes r join public.item_templates t on t.id = r.out_id
    where r.out_kind = 'item' and r.kind in ('weapon', 'armor', 'jewelry', 'gear') and public.level_tier(greatest(1, t.min_level)) <> r.tier`);
  assert.deepEqual(crafted, [], 'a recipe makes gear of its own tier');
  const [{ n }] = await sql(`select count(*)::int n from public.zones where gather is not null and gather_tier <> public.level_tier(min_level)`);
  assert.equal(n, 0);
  const src = readFileSync(new URL('../../src/lib/types.ts', import.meta.url), 'utf8');
  const starts = JSON.parse(/levelTier = .*?(\[[\d, ]+\])/.exec(src)[1]);
  const bands = [.../TIER_LEVELS = \[(.*?)\]/.exec(src)[1].matchAll(/'(\d+)/g)].map((m) => Number(m[1]));
  const names = [.../TIER_NAME: .*?\{(.*?)\}/.exec(src)[1].matchAll(/'(\w+)'/g)].map((m) => m[1]);
  const db = await sql('select public.tier_level(g) lv, public.tier_name(g) nm from generate_series(1, 10) g order by g');
  assert.deepEqual([1, ...starts], db.map((r) => r.lv));
  assert.deepEqual(bands, db.map((r) => r.lv));
  assert.deepEqual(names, db.map((r) => r.nm));
  for (const { lv } of db) {
    const [r] = await sql('select public.level_tier($1::int) a, public.level_tier($1::int - 1) b', [lv]);
    assert.ok(lv === 1 || r.a === r.b + 1, `level ${lv}`);
  }
});
