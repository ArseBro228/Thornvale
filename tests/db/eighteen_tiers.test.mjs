// v0.36.8: eighteen tiers. A tier every five levels up to 70, then item levels 75, 80 and 90 that a hero of level 70 wears with skill 90, 95 and 100.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { useDb, Player, GameError, sql } from './helpers.mjs';

useDb();

const one = async (q, v = []) => Object.values((await sql(q, v))[0])[0];
const types = readFileSync(new URL('../../src/lib/types.ts', import.meta.url), 'utf8');
const list = (name) => JSON.parse(new RegExp(`${name} = (\\[[\\d., ]+\\])`).exec(types)[1]);

test('every family of gear, every tool and every material has all eighteen tiers', async () => {
  // A family is an id without the number at its end. Whatever climbs from tier 1 to 7 climbs on to 18.
  const short = await sql(`
    with f as (select regexp_replace(id, '_\\d+$', '') fam, array_agg(distinct case when slot = 'tool' then tool_tier else public.level_tier(greatest(1, min_level)) end) t
                 from public.item_templates where id ~ '_\\d+$' and (id like 'shop\\_%' or id like 'craft\\_%' or slot = 'tool' or id like 'camp\\_%') and id !~ 'hearth' group by 1)
    select fam, t from f where t @> array[1, 2, 3, 4, 5, 6, 7] and cardinality(t) <> 18`);
  assert.deepEqual(short, []);
  const kinds = await sql(`select kind, array_agg(tier order by tier) t, bool_and(id = kind || '_' || public.mat_no(tier)) ids from public.resources
    where kind in ('ore', 'wood', 'herb', 'hide', 'gem', 'ingot', 'plank', 'leather', 'cutgem', 'essence') group by 1`);
  assert.equal(kinds.length, 10);
  for (const k of kinds) { assert.deepEqual(k.t, Array.from({ length: 18 }, (_, i) => i + 1), k.kind); assert.ok(k.ids, k.kind); }
  // The number in an id and the tier behind it translate both ways, the same on both sides.
  const no = await sql(`select g, public.mat_no(g) no, public.no_tier(public.mat_no(g)) back from generate_series(1, 18) g order by g`);
  assert.ok(no.every((r) => r.back === r.g));
  assert.deepEqual(list('MAT_NO'), no.map((r) => r.no));
  const names = await sql(`select name, count(*)::int n from (select name from public.resources union all select name from public.item_templates where id ~ '_1[1-8]$') x group by 1 having count(*) > 1`);
  assert.deepEqual(names, [], 'two things with one name');
});

test('every tier is stronger, dearer and asks for more skill than the one below', async () => {
  const rows = await sql(`
    with f as (select t.*, regexp_replace(t.id, '_\\d+$', '') fam, coalesce(t.tool_tier, public.level_tier(greatest(1, t.min_level))) tier from public.item_templates t
                where t.id ~ '^(shop|craft)_.*_\\d+$' and t.slot not in ('belt', 'pack', 'bag', 'mount')),
         g as (select *, lag(atk + def + str + agi + intellect + vit + dex + spirit + resolve) over w p, lag(prof_level) over w s, lag(value) over w v, lag(tier) over w lt,
                      atk + def + str + agi + intellect + vit + dex + spirit + resolve sum from f window w as (partition by fam order by tier))
    select id, sum, p, value, v, prof_level, s from g where tier >= 8 and lt = tier - 1 and (sum < p or value <= v or prof_level < s) limit 10`);
  assert.deepEqual(rows, []);
  const [w] = await sql(`select array_agg(atk order by min_level) atk, array_agg(min_level order by min_level) lv, array_agg(prof_level order by min_level) sk from public.item_templates where id ~ '^shop_slash1_\\d+$'`);
  assert.deepEqual(w.lv, list('TIER_LEVEL'));
  assert.deepEqual(w.sk, await sql(`select public.prof_need(g) n from generate_series(1, 18) g order by g`).then((r) => r.map((x) => x.n)));
  for (let i = 1; i < 18; i++) assert.ok(w.atk[i] > w.atk[i - 1] * 1.04, `tier ${i + 1}: ${w.atk[i - 1]} to ${w.atk[i]}`);
});

test('a hero of level 70 wears item levels 75, 80 and 90 with the skill; a hero of level 69 does not', async () => {
  const p = await Player.create('Worldsmith');
  const give = (id) => one(`insert into public.inventory (character_id, item_id) values ($1, $2) returning id`, [p.heroId, id]);
  const skill = (n) => sql(`insert into public.character_proficiencies (character_id, prof_id, xp) values ($1, 'blades', public.prof_xp_for($2)) on conflict (character_id, prof_id) do update set xp = excluded.xp`, [p.heroId, n]);
  await sql(`update public.characters set level = 70, str = 900, agi = 900, dex = 900 where id = $1`, [p.heroId]);
  for (const [no, need] of [[16, 90], [17, 95], [18, 100]]) {
    const id = await give(`shop_slash1_${no}`);
    await skill(need - 1);
    await assert.rejects(p.call('equip_item', { p_inventory_id: id }), (e) => e instanceof GameError, `tier ${no} at skill ${need - 1}`);
    await skill(need);
    await sql(`update public.characters set level = 69 where id = $1`, [p.heroId]);
    await assert.rejects(p.call('equip_item', { p_inventory_id: id }), /level 70/);
    await sql(`update public.characters set level = 70 where id = $1`, [p.heroId]);
    await p.call('equip_item', { p_inventory_id: id });
    assert.equal(await one(`select equipped from public.inventory where id = $1`, [id]), true);
  }
});

test('every pattern takes materials of its own tier, and the chains climb one tier at a time', async () => {
  const odd = await sql(`select r.id, r.tier, x.id mat, x.tier mt from public.recipes r, jsonb_object_keys(r.inputs) k join public.resources x on x.id = k
    where r.kind in ('weapon', 'armor', 'jewelry', 'tool', 'ammo', 'gear') and x.kind in ('ingot', 'plank', 'leather', 'cutgem') and x.tier <> r.tier and r.tier >= 8 limit 10`);
  assert.deepEqual(odd, []);
  const chain = await sql(`select r.id, o.tier - x.tier step from public.recipes r join public.resources o on o.id = r.out_id, jsonb_object_keys(r.inputs) k join public.resources x on x.id = k where r.kind = 'material'`);
  for (const r of chain) {
    const want = /^r_essence_up_|^r_transmute_/.test(r.id) ? 1 : /^r_essence_down_/.test(r.id) ? -1 : 0;
    assert.equal(r.step, want, r.id);
  }
  // The list in a workshop runs by tier inside every family.
  const mixed = await sql(`with f as (select regexp_replace(id, '_\\d+$', '') fam, tier, sort, lag(sort) over (partition by regexp_replace(id, '_\\d+$', '') order by tier) p from public.recipes where id ~ '_\\d+$') select * from f where sort <= p limit 5`);
  assert.deepEqual(mixed, []);
});

test('the shops sell up to item level 70; the three tiers above are only made', async () => {
  const top = await sql(`select s.item_id from public.shop_stock s join public.item_templates t on t.id = s.item_id where t.min_level > 70 or t.tool_tier > 15`);
  assert.deepEqual(top, []);
  assert.ok((await one(`select count(*)::int from public.shop_stock s join public.item_templates t on t.id = s.item_id where t.min_level = 70`)) > 60);
  // Neither does the Junk Dealer, nor a guild's trading post.
  for (let i = 0; i < 6; i++) await sql(`select public.junk_refresh('hearthmoor')`);
  assert.ok((await one(`select count(*)::int from public.junk_stock where city = 'hearthmoor'`)) > 0);
  assert.equal(await one(`select count(*)::int from public.junk_stock j join public.item_templates t on t.id = j.ref where t.min_level > 70 or t.tool_tier > 15`), 0);
  assert.equal(await one(`select count(*)::int from public.junk_stock j join public.resources x on x.id = j.ref where x.tier > 15`), 0);
});

test('under the guardians of the deepest dungeons lie the materials of high tiers (those of level 75 and 80 only on Whalefall and the Sunless Coast)', async () => {
  const p = await Player.create('Deepdelver');
  const have = async () => sql(`select x.tier, x.kind, cr.qty from public.character_resources cr join public.resources x on x.id = cr.resource_id where cr.character_id = $1 and x.tier >= 15`, [p.heroId]);
  await sql(`select public.deep_hoard($1, 64, 7)`, [p.heroId]);
  assert.deepEqual(await have(), [], 'a guardian below level 65 leaves nothing');
  for (const [floor, tier] of [[1, 15], [3, 15], [4, 15], [6, 15], [7, 18]]) {
    await sql(`delete from public.character_resources where character_id = $1`, [p.heroId]);
    await sql(`select public.deep_hoard($1, 70, $2)`, [p.heroId, floor]);
    const got = await have();
    assert.equal(got.length, 1, `floor ${floor}`);
    assert.equal(got[0].tier, tier, `floor ${floor}`);
    assert.ok(got[0].qty >= 2 && got[0].qty <= 18, `${got[0].qty}`);
  }
  // And a real guardian leaves them when its floor is cleared.
  const [g] = await sql(`select m.id, z.floor from public.monsters m join public.zones z on z.id = m.zone_id where z.dungeon is not null and m.kind = 'boss' and m.level >= 65 order by z.floor desc limit 1`);
  assert.ok(g, 'there is a dungeon guardian of level 65 or more');
  await sql(`delete from public.character_resources where character_id = $1`, [p.heroId]);
  await sql(`select public.dungeon_floor_cleared($1, $2)`, [p.heroId, g.id]);
  assert.equal((await have()).length, 1);
  assert.equal(await one(`select count(*)::int from public.adventure_log where character_id = $1 and body like 'Below the last stones of this floor%'`, [p.heroId]), 6);
});

test('the client knows the same skills, cooking tiers and colors for all eighteen', async () => {
  const prof = readFileSync(new URL('../../src/lib/profbonus.ts', import.meta.url), 'utf8');
  const need = (n) => JSON.parse(new RegExp(`${n} = (\\[[\\d, ]+\\])`).exec(prof)[1]);
  assert.deepEqual(need('TIER_NEED'), (await sql(`select public.prof_need(g) n from generate_series(1, 18) g order by g`)).map((r) => r.n));
  assert.deepEqual(need('MATERIAL_NEED'), (await sql(`select prof_level n from public.recipes where id like 'r\\_ingot\\_%' order by tier`)).map((r) => r.n));
  const food = JSON.parse(/foodTier = .*?(\[[\d, ]+\])/.exec(types)[1]);
  assert.deepEqual(food, (await sql(`select public.food_tier(g) n from generate_series(1, 18) g order by g`)).map((r) => r.n));
  const metal = JSON.parse(/METAL_COLOR = (\[.*?\])/.exec(types)[1].replace(/'/g, '"'));
  assert.equal(new Set(metal).size, 18);
  // What the pot gets from a place of the tier exists.
  const missing = await sql(`select distinct z.gather_tier from public.zones z where z.gather = 'water' and not exists (select 1 from public.resources r join public.ingredients g on g.id = r.id where g.source = 'fishing' and r.tier = public.food_tier(z.gather_tier))`);
  assert.deepEqual(missing, []);
});
