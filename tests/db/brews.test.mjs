// v0.38.7: brews in several forms, one extra herb for a brew or a pot of food.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { fileURLToPath } from 'node:url';
import { build } from 'esbuild';
import { useDb, Player, GameError, sql, clime, plainCooking } from './helpers.mjs';

useDb();

const one = async (q, v = []) => Object.values((await sql(q, v))[0] ?? { x: null })[0];
const NUMS = ['heal_pct', 'mana_pct', 'atk_pct', 'ward_pct', 'crit_pct', 'bomb_mult', 'buff_turns'];
const nums = (c) => Object.fromEntries(NUMS.map((k) => [k, Number(c[k])]));
const brew = async (id) => (await sql(`select * from public.consumables where id = $1`, [id]))[0];
const make = (id, form, herb) => one(`select public.brew_template($1, $2, $3)`, [id, form, herb]);
const qty = async (p, id) => Number(await one(`select coalesce((select qty from public.character_consumables where character_id = $1 and consumable_id = $2), 0)`, [p.heroId, id]));
const res = async (p, id) => Number(await one(`select coalesce((select qty from public.character_resources where character_id = $1 and resource_id = $2), 0)`, [p.heroId, id]));
const give = (p, id, n) => sql(`insert into public.character_consumables (character_id, consumable_id, qty) values ($1, $2, $3) on conflict (character_id, consumable_id) do update set qty = $3`, [p.heroId, id, n]);
const refused = (promise, re) => assert.rejects(promise, (e) => e instanceof GameError && re.test(e.message));

/** src/lib/brews.ts in English, without the dictionary. */
async function client() {
  const words = `const fill = (s, v = []) => s.replace(/\\{(\\d+)\\}/g, (_, i) => v[i]); export const __t = fill, trData = (s) => s, trObj = (o) => o, i18n = { lang: 'en' }, herbed = (n, h) => n + ' with ' + h;`;
  const r = await build({ entryPoints: [fileURLToPath(new URL('../../src/lib/brews.ts', import.meta.url))], bundle: true, format: 'esm', write: false, logLevel: 'error',
    plugins: [{ name: 'words', setup(b) { b.onResolve({ filter: /i18n\/index\.svelte$/ }, () => ({ path: 'words', namespace: 'words' })); b.onLoad({ filter: /.*/, namespace: 'words' }, () => ({ contents: words, loader: 'js' })); } }] });
  return import('data:text/javascript;base64,' + Buffer.from(r.outputFiles[0].text).toString('base64'));
}
/** A hero at the alchemy bench with a purse, materials and this much Alchemy. */
async function alchemist(name, skill = 100, level = 60) {
  const p = await Player.create(name);
  await sql(`update public.characters set level = $2, gold = 10000000, vit = 80, class = 'arcanist', role = (select role from public.subclasses where class = 'arcanist' order by role limit 1),
     city_spot = (select id from public.city_spots where station = 'alchemy' and city = 'hearthmoor' limit 1) where id = $1`, [p.heroId, level]);
  await sql(`insert into public.character_resources (character_id, resource_id, qty) select $1, id, 500 from public.resources where kind in ('herb', 'gem', 'essence', 'hide', 'ore', 'wood', 'cloth_raw') or id like 'rag_%' on conflict (character_id, resource_id) do update set qty = 500`, [p.heroId]);
  // after the herbs: every herb that comes into the bag teaches a little Alchemy
  await sql(`insert into public.character_proficiencies (character_id, prof_id, xp) values ($1, 'alchemy', public.prof_xp_for($2)) on conflict (character_id, prof_id) do update set xp = excluded.xp`, [p.heroId, skill]);
  await sql(`delete from public.character_consumables where character_id = $1`, [p.heroId]);
  return p;
}
async function craft(p, recipe, o = {}) {
  await p.call('craft_start', { p_recipe: recipe, p_times: o.n ?? 1, p_aim: null, p_temper: o.herb ?? null, p_heart: null, p_shape: o.form ?? null });
  const job = (await p.hero()).craft_job;
  await sql(`update public.characters set action_started_at = now() - interval '2 days', action_ends_at = now() - interval '1 second' where id = $1`, [p.heroId]);
  await sql(`select public.craft_finish($1)`, [p.heroId]);
  return { job, last: (await p.hero()).craft_last };
}

test('the client counts every brew in every form with every herb like the server, and all names differ', async () => {
  const C = await client();
  const plain = await sql(`select * from public.consumables where base_id is null and stem is not null`);
  assert.equal(plain.length, Object.keys(C.STEMS).length);
  const seen = new Set((await sql(`select name from public.consumables where base_id is null union select name from public.item_templates union select name from public.resources union select name from public.skills`)).map((x) => x.name));
  let n = 0;
  for (const b of plain) {
    const forms = C.formsFor(b);
    assert.equal(forms.length, 4, b.id);
    const rows = await sql(`select f.id form, h.id herb, x.* from (select null::text id union all select id from public.brew_forms where family = public.brew_family($1::public.consumables)) f
        cross join (select null::text id union all select id from public.herbs) h
        cross join lateral public.brew_numbers($1::public.consumables, (select y from public.brew_forms y where y.id = f.id), (select y from public.herbs y where y.id = h.id)) x`, [await one(`select k::text from public.consumables k where id = $1`, [b.id])]);
    assert.equal(rows.length, 5 * 19);
    for (const s of rows) {
      if (!s.form && !s.herb) continue;
      const c = C.brewed(b, C.formOf(s.form), C.herbOf(s.herb));
      assert.deepEqual([c.name, c.bomb_type ?? null, c.flavor, nums(c)], [s.name, s.bomb_type, s.flavor, nums(s)], `${b.id} ${s.form} ${s.herb}`);
      assert.ok(!seen.has(s.name), `${s.name} is taken`); seen.add(s.name);
      assert.ok(s.price > 0 && s.brewed_only && s.base_id === b.id && s.min_level === b.min_level && s.category === b.category, s.name);
      n++;
    }
  }
  assert.equal(n, 33 * 94);
});

test('a form changes the lot: bottles, materials, name; the plain recipe stays as it was', async () => {
  const C = await client(), p = await alchemist('Kettle');
  const recipes = Object.fromEntries((await sql(`select * from public.recipes where kind = 'medicine'`)).map((r) => [r.id, r]));
  const cons = Object.fromEntries((await sql(`select * from public.consumables where base_id is null`)).map((r) => [r.id, r]));
  await sql(`update public.combat_tune set val = 0 where key like 'craft_fail%'`);
  for (const [rid, form, herb] of [['r_healing_draught', null, null], ['r_healing_draught', 'dram', null], ['r_healing_draught', 'cordial', 'herb_5'], ['r_healing_draught', 'decoction', null], ['r_healing_draught', null, 'herb_3'],
    ['r_bandage', 'gauze', 'herb_1'], ['r_elixir_of_might', 'resin', 'herb_18'], ['r_firepot', 'cask', 'herb_5'], ['r_wellspring_essence', 'philter', null], ['r_heartvine_draught', 'bitters', 'herb_10']]) {
    const r = recipes[rid], want = C.brewRecipe(r, C.formOf(form), C.herbOf(herb)), out = C.brewed(cons[r.out_id], C.formOf(form), C.herbOf(herb));
    const before = Object.fromEntries(await Promise.all(Object.keys(want.inputs).map(async (k) => [k, await res(p, k)])));
    const { job, last } = await craft(p, rid, { form, herb });
    assert.equal(job.name, out.name); assert.equal(last.name, out.name);
    for (const [k, v] of Object.entries(want.inputs)) assert.equal(before[k] - await res(p, k), v, `${rid} ${form} ${herb} ${k}`);
    if (last.ok) assert.ok(await qty(p, out.id) >= want.out_qty, `${out.id}: ${await qty(p, out.id)} of ${want.out_qty}`);
    await sql(`delete from public.character_consumables where character_id = $1`, [p.heroId]);
  }
  assert.deepEqual((await sql(`select * from public.recipes where kind = 'medicine'`)).map((r) => r.id).sort(), Object.keys(recipes).sort(), 'no new recipes');
});

test('what the bench refuses', async () => {
  const p = await alchemist('Novice', 20);
  const start = (recipe, form, herb) => p.call('craft_start', { p_recipe: recipe, p_times: 1, p_aim: null, p_temper: herb, p_heart: null, p_shape: form });
  await refused(start('r_healing_draught', 'bitters', null), /To make a Bitters you need Alchemy 25 \(you have 20\)/);
  await refused(start('r_healing_draught', null, 'herb_8'), /To brew with Duskbloom you need Alchemy 60 \(you have 20\)/);
  await refused(start('r_healing_draught', 'gauze', null), /no such shape for Healing Draught/);
  await refused(start('r_healing_draught', 'sabre', null), /no such shape/);
  await refused(start('r_healing_draught', null, 'ore_1'), /Only a herb/);
  assert.equal((await p.hero()).action, null);
  await sql(`delete from public.character_resources where character_id = $1 and resource_id = 'herb_1'`, [p.heroId]);
  await assert.rejects(start('r_healing_draught', null, 'herb_1'), GameError);
  assert.equal((await craft(p, 'r_healing_draught', { form: 'dram' })).job.shape, 'dram');
});

test('a brew does in a fight what it says; a weak boost does not end a strong one', async () => {
  const p = await alchemist('Drinker');
  await clime({ on: false });
  await p.moveTo('mossy_hollow');
  const cordial = await make('healing_draught', 'cordial', 'herb_7'), titan = 'titan_brew', whet = 'whetstone_oil', flare = await make('firepot', 'flare', 'herb_5');
  for (const id of [cordial, titan, whet, flare]) await give(p, id, 9);
  const f = await p.call('start_fight', { p_monster: 'thornrat' });
  const id = f.id;
  await sql(`update public.battles set monster_hp = 9000000, monster_max_hp = 9000000, hero_hp = 10, mana = 0, hero = hero || '{"belt_uses": 50}' where id = $1`, [id]);
  const use = async (x) => { const b = await p.call('fight_action', { p_action: `use:${x}` }); await sql(`update public.battles set hero_hp = 10, mana = 0 where id = $1`, [id]); return b; };
  const buff = (b, k) => b.hero.buffs.find((x) => x.k === k);
  assert.ok(f.hero.kit.some((k) => k.id === cordial && k.name === 'Healing Cordial with Thornrose'), 'in the list of the fight');
  let b = await use(cordial);
  const said = b.log.find((l) => /Healing Cordial with Thornrose \(/.test(l.x)).x;
  assert.match(said, /\+\d+ HP, \+\d+ mana, \+6% attack for 3 turns, \+5% to all resistances for 3 turns/);
  assert.ok(Number(/\+(\d+) mana/.exec(said)[1]) > 0);
  assert.equal(await qty(p, cordial), 8);
  b = await use(titan);
  assert.equal(buff(b, 'atk').name, 'Titan Brew');
  const strong = buff(b, 'atk').add;
  b = await use(cordial);
  assert.equal(buff(b, 'atk').add, strong, 'the strong one stays');
  assert.equal(buff(b, 'ward').name, 'Healing Cordial with Thornrose');
  await refused(p.call('fight_action', { p_action: `use:${whet}` }), /stronger boost/);
  assert.equal(await qty(p, whet), 9, 'nothing is wasted');
  const until = buff(b, 'atk').until;
  b = await use(titan);
  assert.ok(buff(b, 'atk').until > until && buff(b, 'atk').add === strong, 'the same one again starts anew');
  b = await use(flare);
  assert.ok(buff(b, 'crit') && b.log.some((l) => /Your Fire Flare with Frostleaf bursts/.test(l.x)), JSON.stringify(b.log.slice(-4)));
  assert.match(b.log.find((l) => /Fire Flare with Frostleaf bursts/.test(l.x)).x, /frost/i);
});

test('the pouch, the belt and field care take them; shops, carts and town orders know only the plain ones', async () => {
  const p = await alchemist('Carrier'), id = await make('bandage', 'compress', 'herb_1'), other = await make('bandage', 'plaster', null);
  await give(p, id, 7);
  let s = await p.call('get_city_state');
  assert.equal(s.pouch[id], 7);
  assert.ok(s.shop.some((k) => k.id === id && k.name === 'Meadow Compress with Meadowsweet'));
  assert.ok(!s.shop.some((k) => k.id === other), 'not the ones of others');
  await p.call('equip_belt', { p_id: id, ...(/p_slot/.test(await one(`select pg_get_function_arguments(oid) from pg_proc where proname = 'equip_belt' limit 1`)) ? { p_slot: 'heal' } : {}) });
  await give(p, id, 0);
  s = await p.call('get_city_state');
  assert.equal(s.belt, id);
  assert.ok(s.shop.some((k) => k.id === id), 'what is on the belt is known even when it is used up');
  await give(p, id, 3);
  await sql(`update public.characters set hp = 5 where id = $1`, [p.heroId]);
  const r = await p.call('field_use', { p_id: id });
  assert.ok(r.healed > 0, JSON.stringify(r));
  await refused(p.call('buy_consumable', { p_id: id, p_qty: 1 }), /./);
  assert.equal(Number(await one(`select count(*) from public.recipes where out_kind = 'consumable' and out_id like '%~%'`)), 0);
});

const STEW = { ing_barley: 2, ing_turnips: 1, ing_well_water: 1, ing_rock_salt: 1 };
async function cook(name) {
  const p = await Player.create(name);
  await sql(`update public.characters set location = 'hearthmoor', city_spot = 'hearthmoor_kitchen' where id = $1`, [p.heroId]);
  await sql(`insert into public.character_proficiencies (character_id, prof_id, xp) values ($1, 'cooking', public.prof_xp_for(90)) on conflict (character_id, prof_id) do update set xp = excluded.xp`, [p.heroId]);
  for (const [k, q] of Object.entries({ ...STEW, herb_5: 1, herb_1: 1, herb_18: 1 })) await sql('select public.res_add($1::uuid, $2::text, $3::int)', [p.heroId, k, q * 40]);
  return p;
}

test('one herb goes into a pot and adds its nature; the dish is discovered without it', async () => {
  await plainCooking();
  const p = await cook('Herbwife');
  const plain = (await sql(`select (public.pot_dish($1, 'stew')).*`, [STEW]))[0], d = (await sql(`select (public.pot_dish($1, 'stew')).*`, [{ ...STEW, herb_5: 1 }]))[0];
  assert.equal(d.name, `${plain.name} with Frostleaf`);
  assert.deepEqual([d.strength, d.tier, d.main, d.minutes, d.nourish], [plain.strength, plain.tier, plain.main, plain.minutes, plain.nourish]);
  const bonus = (x) => one(`select public.dish_bonus(x) from public.pot_dish($1, 'stew') x`, [x]);
  const b0 = await bonus(STEW), b5 = await bonus({ ...STEW, herb_5: 1 }), b18 = await bonus({ ...STEW, herb_18: 1 });
  assert.ok(Number(b5.def_pct ?? 0) > Number(b0.def_pct ?? 0), JSON.stringify([b0, b5]));
  assert.ok(Number(b18.gold_pct) > 0, JSON.stringify(b18));
  for (const [k, v] of Object.entries(b0)) assert.ok(Number(b5[k]) >= Number(v), k);
  await refused(p.call('cook_preview', { p_items: { ...STEW, herb_5: 2 }, p_method: 'stew' }), /One herb/);
  await refused(p.call('cook_preview', { p_items: { ...STEW, herb_5: 1, herb_1: 1 }, p_method: 'stew' }), /One herb/);
  await refused(p.call('cook_preview', { p_items: { ing_barley: 2, herb_1: 1 }, p_method: 'stew' }), /2 to 6/);

  const pre = await p.call('cook_preview', { p_items: { ...STEW, herb_5: 1 }, p_method: 'stew' });
  assert.equal(pre.known, false);
  const r = await p.cook({ p_items: { ...STEW, herb_5: 1 }, p_method: 'stew', p_times: 5 });
  assert.equal(r.new, true);
  assert.equal(await res(p, 'herb_5'), 35);
  const l = await p.call('larder'), mine = l.dishes.find((x) => x.id === r.dish_id);
  assert.ok(mine.name.startsWith(`${plain.name} with Frostleaf`) && mine.herb === 'herb_5' && mine.name_parts.herb === 'Frostleaf', JSON.stringify(mine));
  assert.ok(Number(mine.bonus.def_pct) > Number(b0.def_pct ?? 0));
  assert.deepEqual(l.world.filter((x) => x.name.includes('Barley')).map((x) => x.name), [plain.name], 'the world knows the plain dish');
  // the plain pot and another herb are no discoveries any more
  const pre2 = await p.call('cook_preview', { p_items: { ...STEW, herb_18: 1 }, p_method: 'stew' });
  assert.equal(pre2.known, true); assert.ok(Number(pre2.herb.gold_pct) > 0, JSON.stringify(pre2));
  assert.equal((await p.cook({ p_items: { ...STEW, herb_18: 1 }, p_method: 'stew' })).new, false);
  const r0 = await p.cook({ p_items: STEW, p_method: 'stew' });
  assert.equal(r0.new, false);
  assert.equal(mine.base_id, Number(await one(`select coalesce(base_id, id) from public.dishes where id = $1`, [r0.dish_id])));
  // it is eaten and works
  await p.call('eat_dish', { p_dish: r.dish_id });
  assert.ok(Number((await p.call('larder')).active[0].bonus.def_pct) > 0);
});

test('better makes of a dish keep its herb, and a feast takes three herbs', async () => {
  await sql(`update public.combat_tune set val = 5 where key = 'cook_q_spread'`);
  await sql(`update public.combat_tune set val = 3 where key = 'cook_kitchen_q'`);
  const p = await cook('Feaster');
  const r = await p.cook({ p_items: { ...STEW, herb_1: 1 }, p_method: 'stew', p_times: 10 });
  assert.ok(r.made > 0);
  for (const d of await sql(`select d.* from public.character_dishes c join public.dishes d on d.id = c.dish_id where c.character_id = $1`, [p.heroId])) {
    assert.equal(d.herb, 'herb_1', JSON.stringify(d)); assert.match(d.name, /with Meadowsweet/);
    assert.equal(await one(`select herb from public.dishes where id = $1`, [d.base_id]), null, 'the root is the plain dish');
  }
  // a feast for the party in the Kitchen
  const pal = await cook('Diner'), gid = await one(`insert into public.parties (leader_id) values ($1) returning id`, [p.heroId]);
  await sql(`insert into public.party_members (party_id, character_id) values ($1, $2), ($1, $3)`, [gid, p.heroId, pal.heroId]);
  const before = await res(p, 'herb_18');
  const f = await p.call('cook_feast', { p_items: { ...STEW, herb_18: 1 }, p_method: 'stew' });
  assert.equal(f.served, 2, JSON.stringify(f));
  assert.equal(before - await res(p, 'herb_18'), 3);
});
