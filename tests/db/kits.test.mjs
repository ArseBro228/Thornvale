// v0.38.5: tools, belts, backpacks, camp gear and arrows have shapes too; a tool takes a handle, a belt or a backpack a lining.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql, clime } from './helpers.mjs';

useDb();

const one = async (q, v = []) => Object.values((await sql(q, v))[0] ?? { x: null })[0];
const near = (a, b, m = '') => assert.ok(Math.abs(Number(a) - b) < 1e-6, `${m} ${a} is not ${b}`);
const shaped = (base, s) => one(`select public.shape_template($1, $2)`, [base, s]);
const tpl = async (id) => (await sql(`select * from public.item_templates where id = $1`, [id]))[0];
const work = async (p, prof) => Object.fromEntries(Object.entries(await one(`select public.tool_work($1, $2)`, [p.heroId, prof])).map(([k, v]) => [k, isNaN(Number(v)) ? v : Number(v)]));
const row = async (id) => (await sql(`select * from public.inventory where id = $1`, [id]))[0];
/** A hero at a workshop of Hearthmoor with every skill, a purse and every material. */
async function maker(name, station = 'general', level = 60) {
  const p = await Player.create(name);
  await sql(`update public.characters set level = $2, class = 'ranger', role = (select role from public.subclasses where class = 'ranger' order by role limit 1), gold = 100000000, str = 400, dex = 400, agi = 400, vit = 60,
     city_spot = (select id from public.city_spots where station = $3 and city = 'hearthmoor' limit 1) where id = $1`, [p.heroId, level, station]);
  await sql(`insert into public.character_proficiencies (character_id, prof_id, xp) select distinct $1::uuid, prof, public.prof_xp_for(100) from public.recipes where prof is not null on conflict (character_id, prof_id) do update set xp = excluded.xp`, [p.heroId]);
  await sql(`insert into public.character_resources (character_id, resource_id, qty) select $1, id, 1000 from public.resources where kind in ('ingot', 'plank', 'leather', 'cloth', 'cutgem', 'wood', 'heart') on conflict (character_id, resource_id) do update set qty = 1000`, [p.heroId]);
  await sql(`insert into public.character_resources (character_id, resource_id, qty) select distinct $1::uuid, k, 1000 from public.recipes r, jsonb_object_keys(r.inputs) k on conflict (character_id, resource_id) do update set qty = 1000`, [p.heroId]);
  await sql(`delete from public.inventory where character_id = $1`, [p.heroId]);
  return p;
}
const put = async (p, item, slot, o = {}) => Number(await one(`insert into public.inventory (character_id, item_id, rarity, quality, quality_mult, equip_slot, equipped, durability, max_durability) values ($1, $2, 'common', $4, 1, $3::text, $3::text is not null, 60, 60) returning id`,
  [p.heroId, item, slot, o.quality ?? 'normal']));
const craft = async (p, recipe, o = {}) => {
  await p.call('craft_start', { p_recipe: recipe, p_times: o.n ?? 1, p_aim: null, p_temper: o.temper ?? null, p_heart: o.heart ?? null, p_shape: o.shape ?? null });
  await sql(`update public.characters set action_started_at = now() - interval '2 days', action_ends_at = now() - interval '1 second' where id = $1`, [p.heroId]);
  await sql(`select public.craft_finish($1)`, [p.heroId]);
  return (await p.hero()).craft_last;
};

test('every tool, belt, backpack, piece of camp gear and arrow can be made in every shape of every tier, with a name of its own', async () => {
  const made = await sql(`select r.out_id base, s.id shape, public.shape_template(r.out_id, s.id) id from public.recipes r join public.item_templates b on b.id = r.out_id join public.shapes s on s.family = public.shape_family(b)
     where r.out_kind = 'item' and b.slot in ('tool', 'belt', 'backpack', 'camp', 'arrows')`);
  assert.equal(made.length, 13 * 3 * 18 + 10 * 18 + 6 * 2 * 18 + 5 * 19);
  const rows = await sql(`select t.*, b.name plain, b.tool_tier btier, b.belt_uses buses, b.belt_carry bcarry, b.capacity bcap, b.res_capacity bres, b.atk batk, s.k::float sk, s.k2::float sk2, s.name sname from public.item_templates t join public.item_templates b on b.id = t.base_id join public.shapes s on s.id = t.shape
     where t.slot in ('tool', 'belt', 'backpack', 'camp', 'arrows')`);
  assert.equal(rows.length, made.length);
  assert.equal(new Set(rows.map((r) => r.name)).size, rows.length, 'two pieces with the same name');
  for (const r of rows) {
    assert.ok(r.name.endsWith(` ${r.sname}`) && !r.name.startsWith(' '), `${r.id}: ${r.name}`);
    assert.equal(r.tool_tier, r.btier, r.id);
    if (r.slot === 'belt') assert.deepEqual([r.belt_uses, r.belt_carry], [Math.max(1, Math.round(r.buses * r.sk)), Math.round(r.bcarry * r.sk2)], r.id);
    if (r.slot === 'backpack') assert.deepEqual([r.capacity, r.res_capacity], [Math.round(r.bcap * r.sk), Math.round(r.bres * r.sk2)], r.id);
    if (r.slot === 'arrows') assert.equal(r.atk, Math.round(r.batk * r.sk), r.id);
  }
});

test('the shape of a tool works: what it gives grows with the make, what it takes does not', async () => {
  const p = await maker('Digger');
  const plain = async (item, quality) => { await sql(`delete from public.inventory where character_id = $1`, [p.heroId]); await put(p, item, 'tool_pick', { quality }); return work(p, 'mining'); };
  const base = await plain('tool_pick_9'), light = await plain(await shaped('tool_pick_9', 'lightpick')), best = await plain(await shaped('tool_pick_9', 'lightpick'), 'masterwork');
  near(light.speed - base.speed, 0.1); near(light.yield - base.yield, -0.06);
  assert.ok(best.speed > light.speed, `${best.speed} > ${light.speed}`); near(best.yield, light.yield);
  assert.equal(light.tier, base.tier); assert.equal(light.power, base.power);
  // It helps its own trade only.
  near((await work(p, 'woodcutting')).speed, 0);
  // Every shape of every tool changes the work of its own trade.
  for (const s of await sql(`select s.*, r.out_id base, t.tool_kind kind from public.shapes s join lateral (select r.out_id from public.recipes r join public.item_templates t on t.id = r.out_id where public.shape_family(t) = s.family and r.tier = 5 limit 1) r on true join public.item_templates t on t.id = r.out_id where s.family like 'tool\\_%'`)) {
    await sql(`delete from public.inventory where character_id = $1`, [p.heroId]);
    await put(p, await shaped(s.base, s.id), `tool_${s.kind}`);
    const prof = await one(`select id from public.proficiencies x where (public.tool_work($1, x.id) ->> 'kind') = $2 limit 1`, [p.heroId, s.kind]);
    assert.ok(prof, s.kind);
    const w = await work(p, prof);
    for (const [k, v] of Object.entries(s.mods)) near(w[k.slice(2)], Number(v), `${s.id} ${k}`);
  }
});

test('a pickaxe that costs yield brings less, a mattock more', async () => {
  const p = await maker('Counter');
  const src = await one(`select pg_get_functiondef('public.gather_finish_v0206(uuid)'::regprocedure)`);
  assert.match(src, /x_extra < 0/);
  // The rule itself, 4,000 times: 6 of 100 finds are one smaller.
  const n = Number(await one(`select sum(3 - (public.rnd() < 0.06)::int) from generate_series(1, 4000)`));
  assert.ok(n > 11680 && n < 11840, `${n}`);
  await put(p, await shaped('tool_pick_9', 'lightpick'), 'tool_pick');
  near(await one(`select public.tool_stat($1, 'mining', 'yield')`, [p.heroId]), -0.06);
});

test('a handle: a tool takes the nature of a wood, at the General Workshop or while it is made', async () => {
  const p = await maker('Handler');
  const pick = await put(p, 'tool_pick_9', 'tool_pick'), was = await work(p, 'mining');
  assert.equal(await p.call('temper_item', { p_inv: pick, p_temper: 'plank_3', p_station: 'general' }), 'Springy');
  const i = await row(pick), now = await work(p, 'mining');
  assert.deepEqual(Object.keys(i.temper_bonus).sort(), ['w_speed', 'w_steady']);
  near(now.speed - was.speed, Number(i.temper_bonus.w_speed)); near(now.steady - was.steady, Number(i.temper_bonus.w_steady));
  // Metal is no handle, a tool has no heart, and the smiths of the melee workshop do not fit handles.
  await assert.rejects(p.call('temper_item', { p_inv: pick, p_temper: 'ingot_3', p_station: 'general' }), (e) => /e_temper_other/.test(e.details));
  await assert.rejects(p.call('heart_item', { p_inv: pick, p_heart: 'heart_fire', p_station: 'general' }));
  const sword = await put(p, 'shop_slash1_9', null);
  await assert.rejects(p.call('temper_item', { p_inv: sword, p_temper: 'ingot_3', p_station: 'general' }), /workshop/i);
  await sql(`update public.characters set city_spot = (select id from public.city_spots where station = 'melee' and city = 'hearthmoor' limit 1) where id = $1`, [p.heroId]);
  await assert.rejects(p.call('temper_item', { p_inv: pick, p_temper: 'plank_1', p_station: 'melee' }), /workshop/i);
  // Made at once: shape and handle together.
  await sql(`update public.characters set city_spot = (select id from public.city_spots where station = 'general' and city = 'hearthmoor' limit 1) where id = $1`, [p.heroId]);
  const last = await craft(p, 'r_tool_axe_9', { n: 6, shape: 'splittingaxe', temper: 'plank_16' });
  assert.equal(last.temper, 'plank_16'); assert.ok(last.ok > 0);
  const made = await sql(`select * from public.inventory where character_id = $1 and item_id = 'tool_axe_9~splittingaxe'`, [p.heroId]);
  assert.ok(made.length > 0);
  assert.deepEqual(Object.keys(made.find((x) => x.temper).temper_bonus).sort(), ['w_finesse', 'w_speed', 'w_yield']);
  await assert.rejects(p.call('craft_start', { p_recipe: 'r_tool_axe_9', p_times: 1, p_heart: 'heart_fire' }));
  await assert.rejects(p.call('craft_start', { p_recipe: 'r_tool_axe_9', p_times: 1, p_shape: 'mattock' }), /no such shape/);
});

test('a lining: a belt and a backpack take the nature of a leather, a third of what armor gets', async () => {
  const p = await maker('Liner');
  const sheet = async () => (await sql(`select * from public.char_stats_calc($1)`, [p.heroId]))[0];
  const belt = await put(p, 'craft_belt_9', 'belt'), pack = await put(p, 'craft_pack_9', 'backpack'), a = await sheet();
  assert.equal(await p.call('temper_item', { p_inv: belt, p_temper: 'leather_4', p_station: 'general' }), 'Padded');
  await p.call('temper_item', { p_inv: pack, p_temper: 'leather_2', p_station: 'general' });
  const b = await sheet();
  assert.ok(Number(b.max_hp) > Number(a.max_hp)); assert.ok(Number(b.dodge) > Number(a.dodge));
  const chest = await one(`select public.temper_line('leather_4', t) ->> 'hp_pct' from public.item_templates t where id = 'shop_medium_chest_9'`);
  near((await row(belt)).temper_bonus.hp_pct, Math.round(Number(chest) * 0.35 * 10000) / 10000);
  await assert.rejects(p.call('heart_item', { p_inv: belt, p_heart: 'heart_fire', p_station: 'general' }));
});

test('belts and backpacks: the shapes reach the sheet, the bag and every kind of work', async () => {
  const p = await maker('Bagger');
  const wear = async (item, slot) => { await sql(`delete from public.inventory where character_id = $1`, [p.heroId]); await put(p, item, slot); return (await sql(`select * from public.char_stats_calc($1)`, [p.heroId]))[0]; };
  for (const [base, slot, shape, key] of [['craft_belt_9', 'belt', 'sash', 'dodge'], ['craft_pack_9', 'backpack', 'scoutpack', 'dodge'], ['craft_pack_9', 'backpack', 'healerbag', 'heal_pow']]) {
    const a = await wear(base, slot), b = await wear(await shaped(base, shape), slot);
    assert.ok(Number(b[key]) > Number(a[key]), `${shape} ${key}: ${b[key]} > ${a[key]}`);
  }
  for (const [base, slot, shape, key] of [['craft_belt_9', 'belt', 'moneybelt', 'gold_pct'], ['craft_belt_9', 'belt', 'knifebelt', 'first_strike'], ['craft_pack_9', 'backpack', 'peddlerbox', 'gold_pct']]) {
    await wear(base, slot); const a = Number(await one(`select public.perk_bonus($1, $2)`, [p.heroId, key]));
    await wear(await shaped(base, shape), slot); assert.ok(Number(await one(`select public.perk_bonus($1, $2)`, [p.heroId, key])) > a, `${shape} ${key}`);
  }
  await wear(await shaped('craft_belt_9', 'toolbelt'), 'belt');
  for (const prof of ['mining', 'smithing', 'cooking', 'fishing']) near((await work(p, prof)).speed, 0.06, prof);
  // The two numbers of a bag count in the bag.
  const room = async (item) => { await wear(item, 'backpack'); return [Number(await one(`select public.bag_capacity($1)`, [p.heroId])), Number(await one(`select public.res_cap($1)`, [p.heroId]))]; };
  const plain = await room('craft_pack_9'), dbl = await room(await shaped('craft_pack_9', 'doublebag')), basket = await room(await shaped('craft_pack_9', 'packbasket'));
  assert.ok(dbl[0] > plain[0] && dbl[1] < plain[1], `${plain} ${dbl}`);
  assert.ok(basket[0] < plain[0] && basket[1] > plain[1], `${plain} ${basket}`);
});

test('camp gear: k weakens or strengthens the piece, the line works at the whole camp', async () => {
  const parts = async (gear) => { const [r] = await sql(`select regen::float, tick::float from public.camp_parts(3, true, 1.5, $1::jsonb)`, [JSON.stringify(gear)]); return r; };
  const none = await parts({}), bed = await parts({ bedroll: 9 });
  const hammock = await parts({ bedroll: 9, k_bedroll: 0.8, c_dark: 0.12 }), skins = await parts({ bedroll: 9, k_bedroll: 1.25, c_dark: -0.08 });
  assert.ok(hammock.regen < bed.regen && hammock.regen > none.regen && hammock.tick < bed.tick, JSON.stringify([bed, hammock]));
  assert.ok(skins.regen > bed.regen && skins.tick > bed.tick, JSON.stringify([bed, skins]));
  const tent = await parts({ tent: 9 }), yurt = await parts({ tent: 9, k_tent: 0.8, c_rest: 0.1 });
  assert.ok(yurt.tick > tent.tick && yurt.tick < none.tick); near(yurt.regen, none.regen * 1.1);

  const p = await maker('Camper');
  const pack = async (item) => { const id = await put(p, item, null); await p.call('camp_pack', { p_inventory_id: id }); };
  await pack(await shaped('camp_bedroll_9', 'hammock')); await pack(await shaped('camp_cauldron_9', 'tripod')); await pack(await shaped('camp_spit_9', 'grill')); await pack(await shaped('camp_wards_9', 'bellline')); await pack('camp_tent_9');
  const kit = await one(`select public.camp_kit($1)`, [p.heroId]);
  assert.deepEqual(Object.fromEntries(Object.entries(kit).map(([k, v]) => [k, Math.round(v * 1000) / 1000])), { bedroll: 11, cauldron: 11, spit: 11, wards: 11, tent: 11, k_bedroll: 0.8, k_cauldron: 1.2, k_spit: 0.8, k_wards: 0.8, c_dark: 0.12, c_fire: 0.03, c_rest: 0.08 });

  // The fire: ten logs burn 3% longer, and so does every log laid on later.
  await p.moveTo(await one(`select z.id from public.zones z join public.regions r on r.id = z.region where not z.city and z.dungeon is null and z.trade is null and z.settlement is null and coalesce(z.site, '') <> 'safe' and public.zone_wild(z.id) and r.gloom >= 1 order by r.gloom, z.id limit 1`));
  await p.call('camp_make');
  const burns = async () => Number(await one(`select extract(epoch from lit_until - now()) from public.camps where owner_id = $1`, [p.heroId]));
  const secs = Number(await one(`select public.ct('camp_wood_secs')`)), n = Number(await one(`select public.ct('camp_wood')`));
  const first = await burns();
  assert.ok(Math.abs(first - n * secs * 1.03) < 30, `${first} s, ${n} logs of ${secs} s`);
  await p.call('camp_feed', { p_logs: 10 });
  assert.ok(Math.abs((await burns()) - first - 10 * secs * 1.03) < 30, `${await burns()}`);
  // Cooking at the fire: the kettle on a tripod is better than a plain cauldron, the grill worse than a plain spit.
  const q = async (m) => Number(await one(`select public.camp_station_q($1, $2, false)`, [p.heroId, m]));
  const [stew, roast] = [await q('stew'), await q('roast')];
  await pack('camp_cauldron_9'); await pack('camp_spit_9');
  assert.ok(stew > (await q('stew')), `${stew} > ${await q('stew')}`); assert.ok(roast < (await q('roast')));
  // What a guest sees and what the clock of the night reads stays a kit of numbers.
  await clime({ on: true, night: true });
  assert.equal((await one(`select public.clime_state($1)`, [p.heroId])).camp_gear.tent, 11);
  await clime({ on: false });
});

test('arrows: a shape goes into the quiver, and its line works with a bow in the hands only', async () => {
  const p = await maker('Fletcher', 'ranged');
  // v0.44.1: twenty bundles need a quiver.
  await sql(`insert into public.inventory (character_id, item_id, rarity, equip_slot, equipped) values ($1, 'quiver_18', 'rare', 'holder_arrow', true)`, [p.heroId]);
  const last = await craft(p, 'r_arrows_storm', { n: 20, shape: 'whistlers' });
  assert.ok(last.ok > 0);
  const got = await sql(`select item_id, qty from public.character_arrows where character_id = $1 and item_id like 'arrows_storm%'`, [p.heroId]);
  assert.deepEqual(got.map((x) => x.item_id), ['arrows_storm~whistlers']); assert.ok(got[0].qty > 0);
  const t = await tpl('arrows_storm~whistlers'), b = await tpl('arrows_storm');
  assert.equal(t.name, 'Stormcrag Whistling Arrows'); assert.equal(t.atk, Math.round(b.atk * 0.85)); assert.equal(t.atk_type, b.atk_type); assert.equal(t.ammo, b.ammo);
  await sql(`delete from public.character_arrows where character_id = $1 and item_id not like '%~%'`, [p.heroId]);
  const map = async () => (await one(`select public.when_map($1)`, [p.heroId])) ?? {};
  assert.equal((await map())['early:dmg'] ?? 0, 0);
  const bow = await one(`select id from public.item_templates where wtype = 'bow' and id like 'shop\\_%\\_9' limit 1`);
  await put(p, bow, 'hand1');
  await sql(`insert into public.inventory (character_id, item_id, rarity, equip_slot, equipped) select $1, id, 'common', 'quiver', true from public.item_templates where slot = 'quiver' order by min_level desc limit 1`, [p.heroId]);
  near((await map())['early:dmg'], 0.07);
  assert.ok((await p.call('get_my_state')));
});

test('taken apart, a tool of a high tier gives its own metal back, and half of its handle', async () => {
  const p = await maker('Breaker');
  const yieldOf = async (id) => one(`select public.dismantle_yield(i, t) from public.inventory i join public.item_templates t on t.id = i.item_id where i.id = $1`, [id]);
  const no = async (kind, tier) => one(`select id from public.resources where kind = $1 and tier = $2 and id ~ '^[a-z]+_[0-9]+$' limit 1`, [kind, tier]);
  for (const [item, kind] of [['tool_pick_9', 'ingot'], ['camp_spit_9', 'ingot'], ['camp_wards_9', 'plank'], ['camp_bedroll_9', 'leather']]) {
    const tier = await one(`select tool_tier from public.item_templates where id = $1`, [item]), y = await yieldOf(await put(p, item, null));
    assert.ok(Object.keys(y).includes(await no(kind, tier)), `${item}: ${JSON.stringify(y)}, tier ${tier}`);
  }
  const pick = await put(p, 'tool_pick_9', 'tool_pick');
  await p.call('temper_item', { p_inv: pick, p_temper: 'plank_16', p_station: 'general' });
  const units = Number(await one(`select public.temper_units(t) from public.item_templates t where id = 'tool_pick_9'`));
  assert.ok(Number((await yieldOf(pick)).plank_16 ?? 0) >= Math.floor(units / 2));
});

test('whoever hands out tools by their tier never hands out a shape', async () => {
  await sql(`select public.shape_template(t.id, s.id) from public.item_templates t join public.shapes s on s.family = public.shape_family(t) where t.slot = 'tool' and t.base_id is null`);
  const p = await maker('Finder');
  for (let i = 0; i < 40; i++) await sql(`select public.tool_find($1, 40, 1)`, [p.heroId]).catch(() => {});
  assert.equal(Number(await one(`select count(*) from public.inventory where character_id = $1 and item_id like '%~%'`, [p.heroId])), 0);
  assert.equal(Number(await one(`select count(*) from public.shop_stock where item_id like '%~%'`)), 0);
});
