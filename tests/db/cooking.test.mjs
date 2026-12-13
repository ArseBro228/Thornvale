// v0.21.8: Cooking: the pot formula, kitchens and campfires, the Larder and meal bonuses.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, GameError, sql } from './helpers.mjs';

useDb();

const STEW = { ing_barley: 2, ing_turnips: 1, ing_well_water: 1, ing_rock_salt: 1 };
const give = (p, items, n = 1) => Promise.all(Object.entries(items).map(([k, q]) => sql('select public.res_add($1::uuid, $2::text, $3::int)', [p.heroId, k, q * n])));

test('the same pot is always the same dish, whatever the order', async () => {
  const [a] = await sql(`select (public.pot_dish($1, 'stew')).*`, [STEW]);
  const [b] = await sql(`select (public.pot_dish($1, 'stew')).*`, [{ ing_rock_salt: 1, ing_well_water: 1, ing_turnips: 1, ing_barley: 2 }]);
  assert.equal(a.sig, b.sig);
  assert.equal(a.name, 'Hearty Barley Stew');
  assert.equal(a.main, 'hearty');
  assert.ok(Number(a.strength) > 0 && a.minutes >= 30 && a.minutes <= 90);
  const [hi] = await sql(`select (public.pot_dish($1, 'bake')).*`, [{ ing_thorn_wheat: 3, ing_briarbeast_heart: 2, ing_cheese_wheel: 1 }]);
  assert.ok(Number(hi.strength) > 5 * Number(a.strength), 'tier 10 pots are much stronger');
});

test('a pot needs 2-6 ingredients and what its method asks for', async () => {
  const p = await Player.create('Cookie');
  for (const [items, method] of [[{ ing_barley: 2 }, 'stew'], [{ ing_barley: 1, ing_turnips: 1 }, 'brew'], [{ ing_turnips: 1, ing_onions: 1 }, 'bake'],
    [{ ing_turnips: 1, ing_onions: 1 }, 'stew'], [{ ing_turnips: 1, ing_onions: 1 }, 'grill']]) {
    await assert.rejects(p.call('cook_preview', { p_items: items, p_method: method }), GameError);
  }
});

test('cooking in a kitchen makes portions, discovers the dish, and eating it gives its bonus', async () => {
  const p = await Player.create('Chef');
  await sql(`update public.characters set location = 'hearthmoor', city_spot = 'hearthmoor_kitchen' where id = $1`, [p.heroId]);
  await give(p, STEW, 3);
  const r = await p.call('cook', { p_items: STEW, p_method: 'stew', p_times: 3 });
  assert.equal(r.new, true);
  assert.ok(r.made + r.burnt * 0 > 0, JSON.stringify(r));
  const [{ left }] = await sql(`select coalesce(sum(qty), 0)::int left from public.character_resources where character_id = $1 and resource_id like 'ing\\_%'`, [p.heroId]);
  assert.equal(left, 0);
  const l = await p.call('larder');
  const dish = l.dishes.find((d) => d.id === r.dish_id);
  assert.equal(dish.discovered_name, 'Chef');
  assert.ok(dish.first);
  const [{ hp0 }] = await sql('select max_hp hp0 from public.char_stats($1)', [p.heroId]);
  await p.call('eat_dish', { p_dish: r.dish_id });
  const [{ hp1 }] = await sql('select max_hp hp1 from public.char_stats($1)', [p.heroId]);
  assert.ok(hp1 > hp0, `${hp0} -> ${hp1}`);
  const l2 = await p.call('larder');
  assert.equal(l2.active.length, 1);
  const [{ xp }] = await sql(`select xp from public.character_proficiencies where character_id = $1 and prof_id = 'cooking'`, [p.heroId]);
  assert.ok(xp > 0);
  // a second cook of the same pot is no discovery
  const q = await Player.create('Copycat');
  await sql(`update public.characters set location = 'hearthmoor', city_spot = 'hearthmoor_kitchen' where id = $1`, [q.heroId]);
  await give(q, STEW);
  const r2 = await q.call('cook', { p_items: STEW, p_method: 'stew' });
  assert.equal(r2.dish_id, r.dish_id);
  assert.equal(r2.new, false);
});

test('outside a city a campfire only roasts and boils low-tier food', async () => {
  const p = await Player.create('Camper');
  await p.moveTo('mossy_hollow');
  const roast = { ing_stringy_meat: 2, ing_wild_garlic: 1 };
  await give(p, roast);
  const r = await p.call('cook', { p_items: roast, p_method: 'roast' });
  assert.ok(r.dish_id);
  await give(p, STEW);
  await assert.rejects(p.call('cook', { p_items: { ing_barley: 2, ing_well_water: 1 }, p_method: 'bake' }), GameError);
  await give(p, { ing_bear_steak: 1, ing_well_water: 1 });
  await assert.rejects(p.call('cook', { p_items: { ing_bear_steak: 1, ing_well_water: 1 }, p_method: 'boil' }), GameError);
});
