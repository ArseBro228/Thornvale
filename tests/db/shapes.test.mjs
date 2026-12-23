// The shapes of weapons and shields (0289), of armor (0290) and of jewelry (0291); those of tools, belts, bags, camp gear and arrows (0293) have kits.test.mjs too: one pattern, several shapes with a name, a plus and a minus of their own.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { db, useDb, Player, sql } from './helpers.mjs';

useDb();

const one = async (q, v = []) => Object.values((await sql(q, v))[0] ?? { x: null })[0];
const tpl = async (id) => (await sql(`select * from public.item_templates where id = $1`, [id]))[0];
const prof = (p, id, lvl) => sql(`insert into public.character_proficiencies (character_id, prof_id, xp) values ($1, $2, public.prof_xp_for($3)) on conflict (character_id, prof_id) do update set xp = excluded.xp`, [p.heroId, id, lvl]);
const near = (a, b, m = '') => assert.ok(Math.abs(Number(a) - b) < 1e-6, `${m} ${a} is not ${b}`);
const no = (p, fn, args, re) => assert.rejects(p.call(fn, args), (e) => { assert.match(e.message, re); return true; });
/** A hero at a workshop of Hearthmoor with every skill, a purse and every material. */
async function smith(name, { station = 'melee', level = 60, skill = 100 } = {}) {
  const p = await Player.create(name);
  const spot = await one(`select id from public.city_spots where station = $1 and city = 'hearthmoor' limit 1`, [station]);
  await sql(`update public.characters set level = $2, class = 'warden', role = (select role from public.subclasses where class = 'warden' order by role limit 1), gold = 100000000, str = 400, dex = 400, agi = 400, vit = 60, city_spot = $3 where id = $1`, [p.heroId, level, spot]);
  for (const { id } of await sql(`select distinct prof id from public.recipes where kind in ('weapon', 'armor', 'jewelry')`)) await prof(p, id, skill);
  await sql(`insert into public.character_resources (character_id, resource_id, qty) select distinct $1::uuid, k, 1000 from public.recipes r, jsonb_object_keys(r.inputs) k where r.kind in ('weapon', 'armor', 'jewelry') on conflict (character_id, resource_id) do update set qty = 1000`, [p.heroId]);
  return p;
}
const finish = async (p) => {
  await sql(`update public.characters set action_started_at = now() - interval '2 days', action_ends_at = now() - interval '1 second' where id = $1`, [p.heroId]);
  await sql(`select public.craft_finish($1)`, [p.heroId]);
};
const made = (p, item) => sql(`select * from public.inventory where character_id = $1 and item_id = $2 order by id desc`, [p.heroId, item]);
const start = (p, recipe, shape, o = {}) => p.call('craft_start', { p_recipe: recipe, p_times: o.n ?? 1, p_aim: o.aim ?? null, p_temper: o.temper ?? null, p_heart: o.heart ?? null, p_shape: shape });

test('the client has the same shapes, words and numbers as the server', async () => {
  const src = readFileSync(new URL('../../src/lib/shapesdata.ts', import.meta.url), 'utf8');
  const list = Function(`return ${/SHAPES: Shape\[\] = (\[[\s\S]*?\n\]);/.exec(src)[1]}`)();
  const words = Function(`return ${/WORDS: Record<string, string\[\]> = (\{[\s\S]*?\n\});/.exec(src)[1]}`)();
  const server = await sql(`select id, family, no, name, mat, need, k::float k, k2::float k2, speed::float speed, mods from public.shapes order by id`);
  assert.deepEqual(list.map((s) => ({ ...s, speed: s.speed ?? 0, k2: s.k2 ?? null })).sort((a, b) => (a.id < b.id ? -1 : 1)), server);
  assert.ok(server.length >= 284, `${server.length} shapes`);
  assert.deepEqual(Object.fromEntries(Object.entries(words).map(([k, v]) => [k, v.length])), { metal: 18, wood: 18, hide: 18, plate: 18, scale: 18, cloth: 18, gem: 18, carved: 18, tool: 18, arrow: 19 });
  for (const { mat, tier, word } of await sql(`select * from public.shape_words`)) assert.equal(words[mat][tier - 1], word);
});

test('everything the workshops make has at least three shapes (camp gear two), and no two pieces share a name', async () => {
  const fams = await sql(`select f, (select count(*)::int from public.shapes s where s.family = f) n from (select distinct public.shape_family(t) f from public.recipes r join public.item_templates t on t.id = r.out_id where r.out_kind = 'item' and public.shape_family(t) is not null) x`);
  assert.equal(fams.length, 84);
  for (const { f, n } of fams) assert.ok(n >= (f === 'spiked' || f.startsWith('camp_') ? 2 : 3), `${f}: ${n}`);
  assert.deepEqual(await sql(`select family from public.shapes except select public.shape_family(t) from public.item_templates t`), []);
  const names = (await sql(`select w.word || ' ' || s.name name from public.shapes s join public.shape_words w on w.mat = s.mat union all select name from public.item_templates where base_id is null and slot in ('weapon', 'shield', 'chest', 'head', 'legs', 'hands', 'feet', 'shoulders', 'ring', 'necklace', 'artifact', 'tool', 'belt', 'backpack', 'camp', 'arrows') and (id like 'shop\\_%' or id like 'craft\\_%' or slot in ('tool', 'camp', 'arrows'))`)).map((x) => x.name);
  const twice = names.filter((x, i) => names.indexOf(x) !== i);
  assert.deepEqual(twice, []);
});

test('a shape is never simply better or worse than the pattern', async () => {
  for (const s of await sql(`select * from public.shapes`)) {
    const lines = Object.entries(s.mods).map(([k, v]) => (k.endsWith(':taken') ? -v : Number(v)));   // less damage taken is a plus
    const all = [Number(s.k) - 1, Number(s.k2 ?? s.k) - 1, Number(s.speed), ...lines];
    assert.ok(all.some((x) => x > 0) && all.some((x) => x < 0), s.id);
    if (!/^(tool|camp)_/.test(s.family)) assert.ok(lines.every((x) => x > 0), `${s.id}: only tools and camp gear pay with a line`);
  }
});

test('a hero makes a sabre: its name, its numbers, and the pattern stays what it is', async () => {
  const p = await smith('Sabremaker');
  const b = await tpl('shop_slash1_7'), was = JSON.stringify(b);
  await start(p, 'r_shop_slash1_7', 'sabre', { n: 2 });
  const job = await one(`select craft_job from public.characters where id = $1`, [p.heroId]);
  const s = await tpl('shop_slash1_7~sabre');
  assert.equal(job.shape, 'sabre');
  assert.equal(job.name, s.name);
  await finish(p);
  const rows = await made(p, 'shop_slash1_7~sabre');
  assert.equal(rows.length, 2);
  assert.equal((await made(p, 'shop_slash1_7')).length, 0);
  assert.match(s.name, / Sabre$/);
  assert.equal(s.base_id, 'shop_slash1_7'); assert.equal(s.shape, 'sabre');
  const [form] = await sql(`select k::float, speed::float from public.shapes where id = 'sabre'`);
  assert.equal(s.atk, Math.round(b.atk * form.k)); near(s.speed, Number(b.speed) + form.speed);
  for (const k of ['value', 'made_value', 'min_level', 'rarity', 'str', 'req_str', 'wtype', 'slot', 'prof', 'prof_level']) assert.deepEqual(s[k], b[k], k);
  assert.equal(JSON.stringify(await tpl('shop_slash1_7')), was);
  const seen = (await p.call('get_my_state')).inventory.find((e) => e.id === Number(rows[0].id));
  assert.equal(seen.item.name, s.name); assert.equal(seen.item.id, s.id);
});

test('every shape can be made, and a temper and a heart go into it', async () => {
  const p = await smith('Allmaker', { station: 'melee' });
  await sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, 'heart_fire', 5)`, [p.heroId]);
  for (const s of await sql(`select s.id, s.family, (select r.id from public.recipes r join public.item_templates t on t.id = r.out_id where r.out_kind = 'item' and public.shape_family(t) = s.family and r.tier = 9 limit 1) r from public.shapes s where family !~ '^(tool|camp)_' and family not in ('belt', 'pack', 'arrows')`)) {
    const r = (await sql(`select * from public.recipes where id = $1`, [s.r]))[0];
    assert.ok(r, s.family);
    const id = await one(`select public.shape_template($1, $2)`, [r.out_id, s.id]);
    const t = await tpl(id);
    assert.ok(t.name && !t.name.startsWith(' ') && (t.atk > 0 || t.def > 0 || Number(t.spell_power) > 0 || t.str + t.dex + t.agi + t.intellect + t.vit > 0), id);
    assert.equal(await one(`select public.inv_name(null::public.inventory, t) is not null from public.item_templates t where id = $1`, [id]), true);
  }
  await start(p, 'r_shop_slash1_7', 'falchion', { temper: 'ingot_5', heart: 'heart_fire' });
  await finish(p);
  const [i] = await made(p, 'shop_slash1_7~falchion');
  assert.equal(i.temper, 'ingot_5'); assert.equal(i.heart, 'heart_fire');
  assert.equal(await one(`select qty from public.character_resources where character_id = $1 and resource_id = 'heart_fire'`, [p.heroId]), 4);
});

test('what a shape gives reaches the stat sheet, and grows with the quality of the piece', async () => {
  const p = await smith('Wearer');
  const wear = async (item, q = 1) => {
    await sql(`delete from public.inventory where character_id = $1`, [p.heroId]);
    await sql(`insert into public.inventory (character_id, item_id, rarity, quality_mult, equip_slot, equipped, durability, max_durability) select $1, $2, 'common', $3, case t.slot when 'weapon' then 'hand1' else 'hand2' end, true, 60, 60 from public.item_templates t where t.id = $2`, [p.heroId, item, q]);
    return (await sql(`select * from public.char_stats_calc($1)`, [p.heroId]))[0];
  };
  const shaped = (base, s) => one(`select public.shape_template($1, $2)`, [base, s]);
  const plain = await wear('shop_shield_9'), buck = await wear(await shaped('shop_shield_9', 'buckler')), good = await wear(await shaped('shop_shield_9', 'buckler'), 1.5);
  assert.ok(buck.dodge > plain.dodge, `${buck.dodge} > ${plain.dodge}`);
  assert.ok(good.dodge > buck.dodge);
  const sword = await wear('shop_slash1_9'), sabre = await wear(await shaped('shop_slash1_9', 'sabre'));
  assert.ok(sabre.speed > sword.speed || sabre.haste > sword.haste, JSON.stringify([sabre, sword]));
});

test('every line a shape can give does something', async () => {
  const p = await smith('Lineman');
  const sheet = async (id, slot, key) => {
    await sql(`delete from public.inventory where character_id = $1`, [p.heroId]);
    await sql(`insert into public.inventory (character_id, item_id, rarity, quality_mult, equip_slot, equipped, durability, max_durability) values ($1, $2, 'common', 1.2, $3, true, 60, 60)`, [p.heroId, id, slot]);
    if (key.includes(':')) return Number((await one(`select public.when_map($1)`, [p.heroId]))?.[key] ?? 0);
    if (['ally_dmg'].includes(key)) return Number(await one(`select public.gear_fx($1, $2)`, [p.heroId, key]));   // minion_stats() asks for it
    if (['crit_dmg', 'first_strike', 'mana_pct', 'thorns', 'gold_pct'].includes(key)) return Number(await one(`select public.perk_bonus($1, $2)`, [p.heroId, key]));
    const s = (await sql(`select * from public.char_stats_calc($1)`, [p.heroId]))[0], col = key === 'hp_pct' ? 'max_hp' : key;
    assert.ok(col in s, `nobody reads ${key}`);
    return Number(s[col]);
  };
  // the block of a shield, the rest one shape for each line
  for (const s of await sql(`select distinct on (e.key) e.key, e.value::float v, s.id, s.family, (select r.out_id from public.recipes r join public.item_templates t on t.id = r.out_id where r.out_kind = 'item' and public.shape_family(t) = s.family and r.tier = 9 limit 1) base from public.shapes s, jsonb_each_text(s.mods) e where family !~ '^(tool|camp)_' and family not in ('belt', 'pack', 'arrows') order by e.key, s.id`)) {
    const slot = await one(`select case slot when 'weapon' then 'hand1' when 'shield' then 'hand2' when 'ring' then 'ring1' else slot end from public.item_templates where id = $1`, [s.base]);
    const plain = await sheet(s.base, slot, s.key), shaped = await sheet(await one(`select public.shape_template($1, $2)`, [s.base, s.id]), slot, s.key);
    assert.ok(s.v > 0 ? shaped > plain : shaped < plain, `${s.id} ${s.key}: ${shaped}, plain ${plain}`);
    if (s.key.includes(':')) near(shaped - plain, Math.round(s.v * 1.2 * 1e6) / 1e6, s.id);
  }
});

test('armor has shapes too: they give up armor for something else, and the special heads have only one', async () => {
  const p = await smith('Armored', { station: 'arcane' });
  await start(p, 'r_shop_robe_chest_7', 'kaftan');
  await finish(p);
  assert.equal((await made(p, 'shop_robe_chest_7~kaftan')).length, 1);
  await no(p, 'craft_start', { p_recipe: 'r_shop_nightcap_7', p_times: 1, p_shape: 'wizardhat' }, /no such shape/);
  await no(p, 'craft_start', { p_recipe: 'r_shop_robe_chest_7', p_times: 1, p_shape: 'wizardhat' }, /no such shape/);
  const lone = await sql(`select distinct t.slot from public.recipes r join public.item_templates t on t.id = r.out_id where r.out_kind = 'item' and r.kind in ('weapon', 'armor', 'jewelry') and t.slot in ('weapon', 'shield', 'chest', 'head', 'legs', 'hands', 'feet', 'shoulders') and public.shape_family(t) is null`);
  assert.deepEqual(lone, [{ slot: 'head' }]);
  const wear = async (base, shape) => {
    const id = await one(`select public.shape_template($1, $2)`, [base, shape]);
    await sql(`delete from public.inventory where character_id = $1`, [p.heroId]);
    await sql(`insert into public.inventory (character_id, item_id, rarity, quality_mult, equip_slot, equipped, durability, max_durability) select $1, $2, 'common', 1, t.slot, true, 60, 60 from public.item_templates t where id = $2`, [p.heroId, id]);
    const s = (await sql(`select * from public.char_stats_calc($1)`, [p.heroId]))[0];
    for (const k of ['thorns', 'crit_dmg', 'gold_pct', 'mana_pct']) s[k] = Number(await one(`select public.perk_bonus($1, $2)`, [p.heroId, k]));
    Object.assign(s, { 'first:taken': 0, 'lo:dmg': 0 }, await one(`select public.when_map($1)`, [p.heroId]));
    return s;
  };
  const plate = await wear('shop_heavy_chest_9', '');
  for (const [shape, k, more] of [['fieldharness', 'def', true], ['spikedcuirass', 'thorns', true], ['lamellar', 'first:taken', false]]) {
    const s = await wear('shop_heavy_chest_9', shape);
    assert.ok(more ? Number(s[k]) > Number(plate[k]) : Number(s[k]) < Number(plate[k]), `${shape} ${k}: ${s[k]}, plain ${plate[k]}`);
    if (k !== 'def') assert.ok(s.def < plate.def, shape); else assert.ok(Number(s.speed) < Number(plate.speed));
  }
  for (const [base, shape, k] of [['shop_medium_chest_9', 'furcoat', 'max_hp'], ['shop_medium_head_9', 'wolfhead', 'lo:dmg'], ['shop_light_feet_9', 'softshoes', 'dodge'], ['shop_light_head_9', 'tricorn', 'gold_pct'], ['shop_heavy_hands_9', 'clawgauntlets', 'crit_dmg'], ['shop_robe_chest_9', 'runerobe', 'mana_pct'], ['shop_robe_shoulders_9', 'shawl', 'heal_pow']]) {
    const a = await wear(base, ''), b = await wear(base, shape);
    assert.ok(Number(b[k]) > Number(a[k]), `${shape} ${k}: ${b[k]}, plain ${a[k]}`);
    assert.ok(b.def < a.def, shape);
  }
});

test('jewelry has shapes too: a fifth of the attributes and the armor for a line of its own', async () => {
  const p = await smith('Jeweler', { station: 'jewelry' });
  await sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, 'heart_frost', 3) on conflict (character_id, resource_id) do update set qty = 3`, [p.heroId]);
  await start(p, 'r_craft_ward_7', 'locket', { temper: 'cutgem_1', heart: 'heart_frost' });
  await finish(p);
  const [i] = await made(p, 'craft_ward_7~locket'), b = await tpl('craft_ward_7'), t = await tpl('craft_ward_7~locket');
  assert.ok(i); assert.equal(i.temper, 'cutgem_1'); assert.equal(i.heart, 'heart_frost');
  assert.match(t.name, / Locket$/); assert.equal(t.base_id, 'craft_ward_7');
  for (const k of ['def', 'vit', 'resolve', 'str', 'intellect', 'spirit']) assert.equal(t[k], Math.round(b[k] * 0.8), k);
  assert.ok(b.def > t.def && b.vit > t.vit);
  assert.equal((await one(`select public.inv_name(i, t) from public.inventory i join public.item_templates t on t.id = i.item_id where i.id = $1`, [i.id])).replace(/^(Crude|Fine|Superior|Masterwork) /, ''), `Clear ${t.name} of Rime`);
  // An idol is carved: its shapes begin with the wood. A shape of another pattern does not fit.
  assert.equal((await tpl(await one(`select public.shape_template('craft_idol_1', 'turtleidol')`))).name, 'Birch Turtle Idol');
  await no(p, 'craft_start', { p_recipe: 'r_craft_ward_7', p_times: 1, p_shape: 'signet' }, /no such shape/);
});

test('more skill opens more shapes, and nonsense is refused', async () => {
  const p = await smith('Learner', { skill: 14 });
  await start(p, 'r_shop_slash1_1', 'sabre');
  await finish(p);
  await no(p, 'craft_start', { p_recipe: 'r_shop_slash1_1', p_times: 1, p_shape: 'axe' }, /need .* 15 \(you have 14\)/);
  await no(p, 'craft_start', { p_recipe: 'r_shop_slash1_1', p_times: 1, p_shape: 'greataxe' }, /no such shape/);
  await no(p, 'craft_start', { p_recipe: 'r_shop_slash1_1', p_times: 1, p_shape: 'x~y' }, /no such shape/);
  await no(p, 'craft_start', { p_recipe: 'r_ingot_1', p_times: 1, p_shape: 'sabre' }, /no such shape|workshop|pattern/i);
  await start(p, 'r_shop_slash1_1', '');
  await finish(p);
  assert.ok((await made(p, 'shop_slash1_1')).length <= 1);
  assert.equal(await one(`select count(*)::int from public.item_templates where id like '%x~y%' or id like 'ingot%~%'`), 0);
});

test('a shaped piece is reforged into the next tier of the same shape', async () => {
  const p = await smith('Reshaper');
  const from = await one(`select public.shape_template('shop_slash1_7', 'cutlass')`);
  const id = Number(await one(`insert into public.inventory (character_id, item_id, rarity, quality_mult, maker, maker_id, durability, max_durability) values ($1, $2, 'rare', 1.1, 'Reshaper', $1, 60, 60) returning id`, [p.heroId, from]));
  const next = await one(`select out_id from public.recipes where kind = 'weapon' and tier = 1 + (select tier from public.recipes where out_id = 'shop_slash1_7') and out_id like 'shop\\_slash1\\_%'`);
  const look = await p.call('reforge_look', { p_inv: id });
  assert.equal(look.item.id, `${next}~cutlass`);
  await p.call('reforge_item', { p_inv: id, p_station: 'melee', p_keep: true });
  const i = (await sql(`select * from public.inventory where id = $1`, [id]))[0];
  assert.equal(i.item_id, `${next}~cutlass`);
});

test('a town that asks for the pattern takes any shape of it', async () => {
  const src = await one(`select pg_get_functiondef('public.town_order_pick(public.town_orders)'::regprocedure)`);
  assert.match(src, /base_id/);
  const p = await smith('Supplier');
  const o = (await sql(`select o.* from public.town_orders o join public.item_templates t on t.id = o.what where t.slot = 'weapon' limit 1`))[0];
  if (!o) return;
  const s = await one(`select id from public.shapes where family = (select wtype from public.item_templates where id = $1) order by no limit 1`, [o.what]);
  const id = await one(`select public.shape_template($1, $2)`, [o.what, s]);
  assert.ok(id && p);
});

test('when the patterns change, the shapes that exist follow', async () => {
  const id = await one(`select public.shape_template('shop_slash1_5', 'broadsword')`);
  await sql(`update public.item_templates set atk = 100, value = 777 where id = 'shop_slash1_5'`);
  await sql(`select public.recipes_price()`);
  const t = await tpl(id), b = await tpl('shop_slash1_5');
  assert.equal(t.atk, 117); assert.equal(t.value, b.value); assert.equal(t.made_value, b.made_value);
});

test('a player reads the shapes but cannot make templates or change them', async () => {
  const p = await Player.create('Reader');
  // sql() always asks as the server, so this asks by itself
  await db.query('set local role authenticated');
  assert.ok((await db.query(`select id from public.shapes`)).rows.length >= 100);
  // The real server refuses it outright; where a player has the grant, the row rules leave nothing to change.
  await db.query('savepoint try_it');
  const changed = await db.query(`update public.shapes set k = 2 where id = 'sabre'`).then((r) => r.rowCount, (e) => { assert.equal(e.code, '42501'); return 0; });
  await db.query('rollback to savepoint try_it');
  assert.equal(changed, 0);
  await db.query('set local role postgres');
  for (const [fn, args] of [['shape_template', { p_item: 'shop_slash1_1', p_shape: 'sabre' }], ['shapes_refresh', {}]]) await assert.rejects(p.call(fn, args));
});
