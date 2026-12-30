// Reforging (0286): a piece goes one tier up and keeps what is on it.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const one = async (q, v = []) => Object.values((await sql(q, v))[0] ?? { x: null })[0];
const stock = (p, res, n) => sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, $2, $3) on conflict (character_id, resource_id) do update set qty = excluded.qty`, [p.heroId, res, n]);
const res = async (p, id) => Number(await one(`select coalesce(sum(qty), 0) q from public.character_resources where character_id = $1 and resource_id = $2`, [p.heroId, id]));
const prof = (p, id, lvl) => sql(`insert into public.character_proficiencies (character_id, prof_id, xp) values ($1, $2, public.prof_xp_for($3)) on conflict (character_id, prof_id) do update set xp = excluded.xp`, [p.heroId, id, lvl]);
const row = async (id) => (await sql(`select * from public.inventory where id = $1`, [id]))[0];
const tpl = async (id) => (await sql(`select * from public.item_templates where id = $1`, [id]))[0];
const ATTRS = ['str', 'dex', 'agi', 'intellect', 'spirit', 'vit', 'resolve'];
const attrs = (t) => ATTRS.reduce((s, a) => s + t[a], 0);
/** A hero at a workshop of Hearthmoor with every skill, a purse and every material. */
async function smith(name, { station = 'melee', level = 60 } = {}) {
  const p = await Player.create(name);
  const spot = await one(`select id from public.city_spots where station = $1 and city = 'hearthmoor' limit 1`, [station]);
  await sql(`update public.characters set level = $2, class = 'warden', role = (select role from public.subclasses where class = 'warden' order by role limit 1), gold = 100000000, str = 400, dex = 400, agi = 400, vit = 60, city_spot = $3 where id = $1`, [p.heroId, level, spot]);
  for (const { id } of await sql(`select distinct prof id from public.recipes where kind in ('weapon', 'armor', 'jewelry')`)) await prof(p, id, 100);
  for (const { id } of await sql(`select distinct k id from public.recipes r, jsonb_object_keys(r.inputs) k where r.kind in ('weapon', 'armor', 'jewelry')`)) await stock(p, id, 1000);
  return p;
}
const no = (p, fn, args, re) => assert.rejects(p.call(fn, args), (e) => { assert.match(e.message, re); return true; });
async function piece(p, item, o = {}) {
  const id = Number(await one(`insert into public.inventory (character_id, item_id, rarity, quality_mult, bonus, ench, rune_bonus, upgrade, maker, maker_id, durability, max_durability) values ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, 60, 60) returning id`,
    [p.heroId, item, o.rarity ?? 'rare', o.quality ?? 1, o.bonus ?? {}, o.ench ?? {}, o.runes ?? {}, o.upgrade ?? 0, o.maker ?? null, o.maker ? p.heroId : null]));
  if (o.temper) await sql(`update public.inventory set temper = $2 where id = $1`, [id, o.temper]);
  if (o.heart) await sql(`update public.inventory set heart = $2 where id = $1`, [id, o.heart]);
  if (o.temper) await sql(`select public.temper_sync($1)`, [id]);
  if (o.heart) await sql(`select public.heart_sync($1)`, [id]);
  return id;
}

test('a piece made after a pattern becomes the next pattern and keeps everything on it', async () => {
  const p = await smith('Reforger');
  // tiers 7 to 8: vitality grows with the level, critical chance does not, a rune stays as it is
  const id = await piece(p, 'shop_slash1_7', { rarity: 'epic', quality: 1.26, upgrade: 2, bonus: { vit: 30, crit: 0.05, str: 7 }, ench: { vit: 10 }, runes: { str: 7 }, maker: 'Reforger', temper: 'ingot_5', heart: 'heart_fire' });
  const a = await row(id);
  const from = await tpl(a.item_id), next = await one(`select out_id from public.recipes where kind = 'weapon' and tier = 1 + (select tier from public.recipes where out_id = $1) and out_id like 'shop\\_slash1\\_%'`, [a.item_id]);
  const r = (await sql(`select * from public.recipes where out_id = $1`, [next]))[0];
  const look = await p.call('reforge_look', { p_inv: id });
  assert.equal(look.item.id, next);
  assert.deepEqual(look.inputs, Object.fromEntries(Object.entries(r.inputs).map(([k, n]) => [k, n * 2])));
  assert.equal(look.gold, r.gold * 2);
  assert.deepEqual(Object.keys(look.piece).sort(), ['bonus', 'heart_bonus', 'quality_mult', 'temper_bonus', 'upgrade'], 'a hidden curse is not told');
  assert.ok(look.smith > 0, 'the +2 costs what the smith would ask more');
  const gold = await one(`select gold from public.characters where id = $1`, [p.heroId]), mats = {};
  for (const k of Object.keys(r.inputs)) mats[k] = await res(p, k);
  const xp = Number(await one(`select xp from public.character_proficiencies where character_id = $1 and prof_id = $2`, [p.heroId, r.prof]));
  await p.call('reforge_item', { p_inv: id, p_station: 'melee' });
  const b = await row(id), to = await tpl(b.item_id);
  assert.equal(b.item_id, next);
  assert.equal(b.reforged, a.item_id);
  for (const k of ['rarity', 'quality', 'quality_mult', 'upgrade', 'maker', 'maker_id', 'temper', 'heart', 'rune_bonus', 'curse', 'ench_count', 'locked']) assert.deepEqual(b[k], a[k], k);
  const f = Number(await one(`select public.ench_max('vit', $1, 0) / public.ench_max('vit', $2, 0)`, [to.min_level, from.min_level]));
  assert.ok(f > 1.05);
  assert.equal(b.ench.vit, Math.round(10 * f));
  assert.ok(Math.abs(b.bonus.crit - (b.temper_bonus.crit ?? 0) - 0.05) < 1e-6, `crit ${b.bonus.crit}`);
  // the same piece built from nothing has the same lines
  const fresh = await piece(p, next, { bonus: { vit: Math.round(20 * f) + b.ench.vit, crit: 0.05, str: 7 }, temper: 'ingot_5', heart: 'heart_fire' });
  const c = await row(fresh);
  assert.deepEqual(b.bonus, c.bonus); assert.deepEqual(b.temper_bonus, c.temper_bonus); assert.deepEqual(b.heart_bonus, c.heart_bonus);
  for (const k of Object.keys(r.inputs)) assert.equal(await res(p, k), mats[k] - r.inputs[k] * 2, k);
  assert.ok(gold - Number(await one(`select gold from public.characters where id = $1`, [p.heroId])) >= look.gold + look.smith - 1);
  assert.ok(Number(await one(`select xp from public.character_proficiencies where character_id = $1 and prof_id = $2`, [p.heroId, r.prof])) >= xp);
});

test('a named piece keeps its name, grows as its kind does, and goes up tier by tier to the last one', async () => {
  const p = await smith('Namer');
  const t0 = await tpl('kingsthorn_blade');
  const id = await piece(p, 'kingsthorn_blade', { rarity: t0.rarity });
  let t = t0, k = await one(`select public.level_tier($1)`, [t0.min_level]);
  while (k < 18) {
    await p.call('reforge_item', { p_inv: id, p_station: 'melee' });
    const i = await row(id), n = await tpl(i.item_id);
    assert.equal(await one(`select public.level_tier($1)`, [n.min_level]), ++k);
    assert.equal(n.name, t0.name); assert.equal(n.base_id, 'kingsthorn_blade'); assert.equal(i.reforged, 'kingsthorn_blade');
    assert.ok(n.atk > t.atk && attrs(n) >= attrs(t) && n.value > t.value, `${n.id}: ${n.atk} after ${t.atk}, ${attrs(n)} after ${attrs(t)}`);
    for (const a of ATTRS) assert.ok(n[a] >= t0[a], a);
    t = n;
  }
  assert.equal(t.min_level, 90);
  // as strong as a usual named weapon of that level
  const plain = Number(await one(`select round(public.plain_curve('weapon', $1, 90, 'atk') * (1 + 0.06 * (public.rarity_rank($2) - public.rarity_rank('trash'))))`, [t.wtype, t.rarity]));
  assert.ok(Math.abs(t.atk / plain - 1) < 0.105, `${t.atk} beside ${plain}`);
  assert.equal(Number(await one(`select public.reforge_grow(6, 3, 200)`)), 220);
  assert.equal(Number(await one(`select public.reforge_grow(3, 6, 200)`)), 180);
  assert.equal(Number(await one(`select public.reforge_grow(50, 20, 40)`)), 50);
  await no(p, 'reforge_item', { p_inv: id, p_station: 'melee' }, /last tier/);
  // making the template twice, or from a reforged one, gives the same row
  assert.equal(await one(`select public.reforged_template($1, 90)`, [t.id]), t.id);
});

test('no number of a named piece goes down, and every kind of piece has a workshop', async () => {
  const kinds = `t.base_id is null and t.min_level < 90 and t.slot in ('weapon', 'shield', 'head', 'shoulders', 'chest', 'hands', 'legs', 'feet', 'necklace', 'ring', 'artifact')`;
  // every piece with a pattern of its own, and one of each kind of the others: their pattern goes by slot, kind, tier and spikes
  const oneEach = `select distinct on (slot, wtype, armor_type, tier, spikes > 0, case when made then id end) id from (select t.*, public.level_tier(greatest(1, t.min_level)) as tier,
    exists (select 1 from public.recipes r where r.out_kind = 'item' and r.out_id = t.id) as made from public.item_templates t where ${kinds}) t order by slot, wtype, armor_type, tier, spikes > 0, case when made then id end, md5(id)`;
  // (`offset 0`: first the choice, then the question)
  assert.deepEqual(await sql(`select x.id from (select t.id, t from public.item_templates t where t.id in (${oneEach}) offset 0) x where (public.reforge_recipe(x.t)).tier is distinct from public.level_tier(greatest(1, (x.t).min_level)) + 1 limit 5`), []);
  const rows = await sql(`select t.id, public.reforged_template(t.id, public.reforge_level(t.min_level)) nid from (select distinct on (slot, wtype, armor_type, public.level_tier(min_level) / 9) * from public.item_templates t where ${kinds}
    and not exists (select 1 from public.recipes r where r.out_kind = 'item' and r.out_id = t.id) order by slot, wtype, armor_type, public.level_tier(min_level) / 9, md5(id)) t`);
  assert.ok(rows.length > 100);
  const bad = await sql(`select b.id from public.item_templates b join public.item_templates a on a.id = b.base_id where b.shape is null and b.forge is null and (b.atk < a.atk or b.def < a.def or b.spell_power < a.spell_power or b.value < a.value or b.spikes < a.spikes
    or b.str < a.str or b.dex < a.dex or b.agi < a.agi or b.intellect < a.intellect or b.spirit < a.spirit or b.vit < a.vit or b.resolve < a.resolve
    or b.req_str < a.req_str or b.req_dex < a.req_dex or b.req_agi < a.req_agi or b.req_int < a.req_int or b.prof is distinct from a.prof or b.name <> a.name or b.rarity <> a.rarity)`);
  assert.deepEqual(bad, []);
});

test('the +N can stay behind: then the smith asks nothing', async () => {
  const p = await smith('Cheap');
  const id = await piece(p, 'shop_slash1_3', { quality: 1.4, upgrade: 5 });
  const full = await p.call('reforge_look', { p_inv: id }), bare = await p.call('reforge_look', { p_inv: id, p_keep: false });
  assert.ok(full.smith > 0); assert.equal(bare.smith, 0);
  assert.equal(Number(full.piece.quality_mult), 1.4); assert.equal(Number(bare.piece.quality_mult), 1);
  await p.call('reforge_item', { p_inv: id, p_station: 'melee', p_keep: false });
  const i = await row(id);
  assert.equal(i.upgrade, 0); assert.equal(Number(i.quality_mult), 1);
});

test('the +N costs as much as it would at the smith on the new tier', async () => {
  const p = await smith('Smithy');
  const id = await piece(p, 'shop_slash1_3', { quality: 1.24, upgrade: 3 });
  const look = await p.call('reforge_look', { p_inv: id });
  let want = 0;
  for (let u = 0; u < 3; u++) want += Number(await one(`select greatest(0, public.upgrade_cost(jsonb_populate_record(i, jsonb_build_object('upgrade', $2::int, 'quality_mult', 1 + 0.08 * $2::int)), n) - public.upgrade_cost(jsonb_populate_record(i, jsonb_build_object('upgrade', $2::int, 'quality_mult', 1 + 0.08 * $2::int)), o))
    from public.inventory i, public.item_templates n, public.item_templates o where i.id = $1 and o.id = i.item_id and n.id = $3`, [id, u, look.item.id]));
  assert.ok(Math.abs(look.smith - want) <= 1, `${look.smith} is not ${want}`);
});

test('what is refused, and nothing is taken then', async () => {
  const p = await smith('Refused');
  const sword = await piece(p, 'shop_slash1_7'), ring = await piece(p, (await sql(`select out_id from public.recipes r join public.item_templates t on t.id = r.out_id where r.kind = 'jewelry' and t.slot = 'ring' and r.tier = 3 limit 1`))[0].out_id);
  const tool = await piece(p, await one(`select id from public.item_templates where slot = 'tool' order by id limit 1`));
  const top = await piece(p, await one(`select out_id from public.recipes where tier = 18 and kind = 'weapon' limit 1`));
  const go = (id, re, station = 'melee') => no(p, 'reforge_item', { p_inv: id, p_station: station }, re);
  const look = await p.call('reforge_look', { p_inv: sword }), gold = await one(`select gold from public.characters where id = $1`, [p.heroId]);
  await go(tool, /pattern/); await go(top, /last tier/); await go(ring, /pattern/); await go(sword, /Walk to/, 'jewelry'); await go(sword, /Walk to/, 'general');
  await sql(`update public.inventory set equipped = false, equip_slot = null where character_id = $1`, [p.heroId]);
  await sql(`update public.inventory set equipped = true, equip_slot = 'hand1' where id = $1`, [sword]);
  await go(sword, /Take .* off first/);
  await sql(`update public.inventory set equipped = false, equip_slot = null where id = $1`, [sword]);
  await prof(p, look.prof, look.need - 1);
  await go(sword, /To reforge .* you need/);
  await prof(p, look.prof, look.need);
  const [k, n] = Object.entries(look.inputs)[0];
  await stock(p, k, n - 1);
  await go(sword, /You need/);
  await stock(p, k, n);
  await sql(`update public.characters set gold = 0 where id = $1`, [p.heroId]);
  await go(sword, /asks/);
  await sql(`update public.characters set gold = $2 where id = $1`, [p.heroId, gold]);
  assert.equal(await res(p, k), n);
  const other = await smith('Stranger');
  await no(other, 'reforge_item', { p_inv: sword, p_station: 'melee' }, /not in your bag/);
  await no(other, 'reforge_look', { p_inv: sword }, /not in your bag/);
  await p.call('reforge_item', { p_inv: sword, p_station: 'melee' });
  assert.equal(await res(p, k), 0);
});

test('jewelry is reforged at the Jewelry Workshop', async () => {
  const p = await smith('Jeweller', { station: 'jewelry' });
  const t = (await sql(`select t.* from public.item_templates t where t.slot = 'ring' and t.min_level between 20 and 40 and t.base_id is null and not exists (select 1 from public.recipes r where r.out_id = t.id) order by t.id limit 1`))[0];
  const id = await piece(p, t.id, { bonus: { luck: 0.02 } });
  await p.call('reforge_item', { p_inv: id, p_station: 'jewelry' });
  const i = await row(id);
  assert.ok(i.item_id.startsWith(`${t.id}~`));
  const e = (await p.call('get_my_state')).inventory.find((x) => x.id === id);
  assert.equal(e.reforged, t.name); assert.equal(e.upgrade, 0); assert.equal(e.item.id, i.item_id); assert.equal(e.item.name, t.name);
});

test('the Junk Dealer pays for a reforged piece what he paid before', async () => {
  const p = await smith('Seller');
  const pay = (id) => one(`select public.junk_pay(i, t) from public.inventory i join public.item_templates t on t.id = i.item_id where i.id = $1`, [id]);
  for (const [item, o] of [['shop_slash1_7', { maker: 'Seller', quality: 1.1 }], ['kingsthorn_blade', { rarity: 'legendary' }]]) {
    const id = await piece(p, item, o), was = Number(await pay(id));
    await p.call('reforge_item', { p_inv: id, p_station: 'melee' });
    const now = Number(await pay(id));
    assert.ok(now === was, `${item}: ${now} after ${was}`);
  }
});

test('reforged pieces are nobody\'s loot: not in the Junk Dealer\'s crates, not in the translations, and no device loads the item list again', async () => {
  const p = await smith('Quiet');
  const id = await piece(p, 'briar_crown');
  const n = Number(await one(`select count(*) from public.content_changes`));
  await p.call('reforge_item', { p_inv: id, p_station: 'melee' });
  assert.ok((await row(id)).item_id.includes('~'));
  assert.equal(Number(await one(`select count(*) from public.content_changes`)), n);
  assert.equal(Number(await one(`select count(*) from public.item_templates where base_id is not null and id not like '%~%'`)), 0);
  for (const f of ['junk_refresh', 'lab_setup_one', 'tr_content_rows']) {
    const src = await one(`select string_agg(prosrc, '') from pg_proc where proname = $1`, [f]);
    assert.match(src, /base_id is null/, f);
  }
  // an ordinary change of an ordinary piece still counts
  await sql(`update public.item_templates set value = value + 1 where id = 'briar_crown'`);
  assert.equal(Number(await one(`select count(*) from public.content_changes`)), n + 1);
});

test('v0.43.1: a tool goes one tier up at the General Workshop and keeps everything on it', async () => {
  const p = await smith('Toolsmith', { station: 'general' });
  for (const { id } of await sql(`select distinct prof id from public.recipes where kind = 'tool'`)) await prof(p, id, 100);
  for (const { id } of await sql(`select distinct k id from public.recipes r, jsonb_object_keys(r.inputs) k where r.kind = 'tool'`)) await stock(p, id, 1000);
  const id = await piece(p, 'tool_hammer_1', { rarity: 'epic', quality: 1.3, upgrade: 2, bonus: { w_speed: 0.05, w_thrift: 0.03 }, maker: 'Toolsmith', temper: 'plank_3' });
  const a = await row(id);
  const look = await p.call('reforge_look', { p_inv: id });
  const r = (await sql(`select * from public.recipes where id = 'r_tool_hammer_2'`))[0];
  assert.equal(look.item.id, r.out_id);
  assert.equal(look.item.tool_tier, 2);
  assert.equal(look.tier, 2);
  assert.deepEqual(look.inputs, Object.fromEntries(Object.entries(r.inputs).map(([k, n]) => [k, n * 2])));
  assert.equal(look.gold, r.gold * 2);
  await p.call('reforge_item', { p_inv: id, p_station: 'general' });
  const b = await row(id);
  assert.equal(b.item_id, r.out_id);
  assert.equal(b.reforged, 'tool_hammer_1');
  for (const k of ['rarity', 'quality', 'quality_mult', 'upgrade', 'maker', 'maker_id', 'temper', 'locked']) assert.deepEqual(b[k], a[k], k);
  // A line grows as the best a tool of the tier can roll grows.
  const f = Number(await one(`select public.work_base('w_speed', 2) / public.work_base('w_speed', 1)`));
  const own = (i, k) => Number(i.bonus[k]) - Number(i.temper_bonus?.[k] ?? 0);
  assert.ok(f > 1);
  assert.ok(Math.abs(own(b, 'w_speed') - own(a, 'w_speed') * f) < 2e-4, `${own(b, 'w_speed')} from ${own(a, 'w_speed')}`);
  for (const k of Object.keys(a.bonus)) assert.ok(Number(b.bonus[k]) >= Number(a.bonus[k]) - 1e-9, `${k} does not go down`);
});

test('v0.43.1: every kind of tool climbs all the tiers, and the last is the end', async () => {
  const kinds = await sql(`select distinct tool_kind k from public.item_templates where slot = 'tool'`);
  assert.equal(kinds.length, 13);
  const bad = await sql(`select t.id from public.item_templates t where t.slot = 'tool' and t.base_id is null and t.tool_tier < 18
      and (public.reforge_recipe(t)).tier is distinct from t.tool_tier + 1`);
  assert.deepEqual(bad, []);
  const p = await smith('Topper', { station: 'general' });
  const top = await piece(p, await one(`select id from public.item_templates where slot = 'tool' and tool_kind = 'pick' and tool_tier = 18 limit 1`));
  await no(p, 'reforge_look', { p_inv: top }, /last tier/);
});

test('v0.43.1: a shaped tool keeps its shape when it is reforged', async () => {
  const p = await smith('Shaper', { station: 'general' });
  for (const { id } of await sql(`select distinct prof id from public.recipes where kind = 'tool'`)) await prof(p, id, 100);
  for (const { id } of await sql(`select distinct k id from public.recipes r, jsonb_object_keys(r.inputs) k where r.kind = 'tool'`)) await stock(p, id, 1000);
  const shaped = await one(`select public.shape_template('tool_pick_3', 'mattock')`);
  const id = await piece(p, shaped);
  await p.call('reforge_item', { p_inv: id, p_station: 'general' });
  const next = await one(`select out_id from public.recipes where id = 'r_tool_pick_4'`);
  assert.equal((await row(id)).item_id, `${next}~mattock`);
});
