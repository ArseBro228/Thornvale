// v0.33.9: auto-eat, the camp fire as a cooking fire, camp_info for the Camp tab.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const wildZone = async () => (await sql(`select z.id from public.zones z join public.regions r on r.id = z.region
   where not z.city and z.dungeon is null and z.trade is null and z.settlement is null and coalesce(z.site, '') <> 'safe'
     and public.zone_wild(z.id) order by r.gloom, z.id limit 1`))[0].id;
async function dish(name, drink, strength) {
  const [{ id }] = await sql(`insert into public.dishes (sig, name, name_parts, method, drink, tier, strength, main, side, harmony, minutes, ingredients)
    values ($1, $1, '{"adj":"hearty","ing":"Turnip","noun":"stew"}'::jsonb, 'stew', $2, 1, $3, 'hearty', 'vigor', 1, 30, '{}'::jsonb) returning id`, ['t#' + name, drink, strength]);
  return id;
}

test('auto-eat: the strongest meal when a fight starts, the strongest drink when gathering starts; off by default', async () => {
  const p = await Player.create('Glutton');
  const weak = await dish('Weak Stew', false, 1), strong = await dish('Strong Stew', false, 3), tea = await dish('Camp Tea', true, 2);
  for (const d of [weak, strong, tea]) await sql('select public.dish_give($1, $2, 2)', [p.heroId, d]);
  const [{ mid }] = await sql(`select id mid from public.monsters where kind = 'normal' order by level limit 1`);
  await sql(`select public.battle_new($1, $2, 'manual')`, [p.heroId, mid]);
  assert.equal((await sql('select count(*)::int n from public.character_meals where character_id = $1', [p.heroId]))[0].n, 0, 'off by default');
  assert.equal(await p.call('food_set_auto', { p_on: true }), true);
  await sql(`delete from public.battles where character_id = $1`, [p.heroId]);
  await sql(`select public.battle_new($1, $2, 'manual')`, [p.heroId, mid]);
  const [m] = await sql(`select dish_id from public.character_meals where character_id = $1 and slot = 'meal'`, [p.heroId]);
  assert.equal(String(m.dish_id), String(strong));
  await sql(`select public.food_auto_eat($1, 'meal')`, [p.heroId]);
  assert.equal((await sql('select qty from public.character_dishes where character_id = $1 and dish_id = $2', [p.heroId, strong]))[0].qty, 1, 'a working meal is not replaced');
  await sql(`delete from public.battles where character_id = $1`, [p.heroId]);
  await sql(`update public.characters set action = null, auto_monster = null where id = $1`, [p.heroId]);
  const [{ gz }] = await sql(`select id gz from public.zones where gather is not null and min_level <= 1 order by id limit 1`);
  await p.moveTo(gz);
  await p.call('gather', { p_times: 1 });
  const [d] = await sql(`select dish_id from public.character_meals where character_id = $1 and slot = 'drink'`, [p.heroId]);
  assert.equal(String(d.dish_id), String(tea));
});

test('a burning camp cooks every method a little better; gear raises its own methods', async () => {
  const p = await Player.create('Firecook');
  await p.moveTo(await wildZone());
  await sql(`select public.res_add($1::uuid, 'wood_1', 20)`, [p.heroId]);
  const q = async (m) => Number((await sql(`select public.camp_station_q($1, $2, false) q`, [p.heroId, m]))[0].q);
  assert.equal(await q('stew'), 0, 'no camp, no bonus');
  await p.call('camp_make');
  const [{ k }] = await sql(`select public.ct('cook_kitchen_q') k`);
  assert.ok(Math.abs(await q('stew') - Number(k) * 0.25) < 1e-9);
  assert.equal(await q('raw'), 0);
  const [{ id }] = await sql(`select public.roll_item($1, 'camp_cauldron_10') id`, [p.heroId]);
  await p.call('camp_pack', { p_inventory_id: id });
  assert.ok(Math.abs(await q('stew') - Number(k)) < 1e-9);
});

test('camp_info: the camp, the kit and what the next tier of each kind takes', async () => {
  const p = await Player.create('Planner');
  await sql(`select public.roll_item($1, 'camp_bedroll_2')`, [p.heroId]);
  const info = await p.call('camp_info');
  assert.equal(info.camp, null);
  const bed = info.ladder.find((l) => l.kind === 'bedroll');
  assert.equal(bed.have, 2);
  assert.equal(bed.recipe.id, 'r_camp_bedroll_3');
  assert.equal(bed.recipe.prof, 'tailoring');
  assert.ok(bed.shop > 0);
  assert.deepEqual(Object.keys(bed.recipe.held).sort(), Object.keys(bed.recipe.inputs).sort());
  assert.equal(info.ladder.length, 6);
});
