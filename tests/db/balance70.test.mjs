// v0.21.6: the XP curve bends past 40, monsters past 62 grow more slowly, and arrows go on to tier 10.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, sql } from './helpers.mjs';

useDb();

test('levels 1-40 keep the old XP curve and later levels need less than before', async () => {
  const r = (await sql(`select public.xp_to_next(10) a, public.xp_to_next(40) b, public.xp_to_next(50) c, public.xp_to_next(69) d,
    (select sum(public.xp_to_next(l)) from generate_series(40, 69) l)::bigint t`))[0];
  assert.equal(r.a, Math.round(40 * 10 ** 2.5 + 100));
  assert.equal(r.b, Math.round(40 * 40 ** 2.5 + 100));
  assert.ok(r.c > r.b && r.c < 40 * 50 ** 2.5 + 100);
  assert.ok(r.d > r.c && r.d < 900_000);
  assert.ok(Number(r.t) > 15_000_000 && Number(r.t) < 21_000_000);
});

test('arrows exist for tiers 8-10 with a recipe and a shop', async () => {
  const rows = await sql(`select t.id, t.min_level, (select count(*) from public.recipes r where r.out_id = t.id)::int rc,
    (select count(*) from public.shop_stock s where s.item_id = t.id)::int sc
    from public.item_templates t where t.id in ('arrows_dusk', 'arrows_sky', 'arrows_heart') order by t.min_level`);
  assert.deepEqual(rows.map((r) => r.min_level), [40, 50, 60]);
  for (const r of rows) { assert.equal(r.rc, 1); assert.ok(r.sc >= 1); }
});

test('monster strength still rises with level past 62', async () => {
  const r = await sql(`select level, avg(hp)::float hp from public.monsters where level between 62 and 70 and kind = 'normal'
    and zone_id not like 'dg\\_%'   -- dungeon floors (v0.22.10) are stronger than their level on purpose
    group by level order by level`);
  for (let i = 1; i < r.length; i++) assert.ok(r[i].hp > r[i - 1].hp * 0.95, `level ${r[i].level}`);
});
