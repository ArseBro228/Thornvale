// v0.36.2: nothing bought comes apart into more than it cost, and the eighteen tiers are the same on both sides. What the work itself pays: honest_pay.test.mjs.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { useDb, sql } from './helpers.mjs';

useDb();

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
  for (const r of rows) for (let i = 1; i < 18; i++) assert.ok(r.v[i] > r.v[i - 1], r.kind);
  assert.deepEqual(rows.find((r) => r.kind === 'ore').v, [4, 13, 22, 27, 30, 32, 34, 36, 39, 42, 44, 47, 49, 52, 54, 70, 85, 110]);
  const [k] = await sql(`select (select value from public.resources where id = 'ing_golden_fish') fish, (select value from public.resources where id = 'ing_well_water') water,
    (select value from public.resources where id = 'charter_1') charter, (select value from public.resources where id = 'oath_1') oath`);
  assert.deepEqual(k, { fish: 1500, water: 0, charter: 300, oath: 40 });
});

test('a tier opens every five levels up to 70, then at item levels 75, 80 and 90: gear, brews, lands and the client agree', async () => {
  const old = await sql(`select t.id from public.item_templates t where t.min_level in (42, 52, 62)
    and (exists (select 1 from public.shop_stock s where s.item_id = t.id) or exists (select 1 from public.recipes r where r.out_id = t.id))`);
  assert.deepEqual(old, []);
  const crafted = await sql(`select r.id from public.recipes r join public.item_templates t on t.id = r.out_id
    where r.out_kind = 'item' and r.kind in ('weapon', 'armor', 'jewelry', 'gear') and public.level_tier(greatest(1, t.min_level)) <> r.tier`);
  assert.deepEqual(crafted, [], 'a recipe makes gear of its own tier');
  const [{ n }] = await sql(`select count(*)::int n from public.zones z where gather is not null and region is not null and gather_tier <> public.level_tier(min_level)
    and not exists (select 1 from public.regions r where r.id = z.region and r.continent in ('whalefall', 'sunless', 'worldsend'))`);   // the far lands have one tier each
  assert.equal(n, 0);
  const src = readFileSync(new URL('../../src/lib/types.ts', import.meta.url), 'utf8');
  const starts = JSON.parse(/TIER_LEVEL = (\[[\d, ]+\])/.exec(src)[1]);
  const bands = [.../TIER_LEVELS = \[(.*?)\]/.exec(src)[1].matchAll(/'(\d+)/g)].map((m) => Number(m[1]));
  const names = [.../TIER_NAME: .*?\{(.*?)\}/s.exec(src)[1].matchAll(/'(\w+)'/g)].map((m) => m[1]);
  const db = await sql('select public.tier_level(g) lv, public.tier_name(g) nm from generate_series(1, 18) g order by g');
  assert.deepEqual(starts, db.map((r) => r.lv));
  assert.deepEqual(bands, db.map((r) => r.lv));
  assert.deepEqual(names, db.map((r) => r.nm));
  for (const { lv } of db) {
    const [r] = await sql('select public.level_tier($1::int) a, public.level_tier($1::int - 1) b', [lv]);
    assert.ok(lv === 1 || r.a === r.b + 1, `level ${lv}`);
  }
});
