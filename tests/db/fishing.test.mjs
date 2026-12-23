// v0.21.7: Fishing, ingredients from every source, and the Grocer.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, GameError, sql } from './helpers.mjs';

useDb();

const res = async (p) => Object.fromEntries((await sql(`select cr.resource_id, cr.qty from public.character_resources cr
  where cr.character_id = $1`, [p.heroId])).map((r) => [r.resource_id, r.qty]));

test('every land with water has a fishing spot people can walk to, and every tier has a catch', async () => {
  const [{ spots, lost }] = await sql(`select count(*)::int spots,
      count(*) filter (where not exists (select 1 from public.zone_paths p where z.id in (p.a, p.b)))::int lost
    from public.zones z where z.gather = 'water' and z.region is not null`);
  assert.ok(spots > 200, `${spots} fishing spots`);
  assert.equal(lost, 0);
  const [{ isle }] = await sql(`select count(*)::int isle from public.zones where gather = 'water' and region = 'hearthmoor_vale'`);
  assert.equal(isle, 1);
  const tiers = await sql(`select distinct r.tier from public.ingredients g join public.resources r on r.id = g.id
    where g.source = 'fishing' and 'fresh' = any (g.waters) order by 1`);
  assert.deepEqual(tiers.map((t) => t.tier), [1, 2, 3, 4, 5, 6, 7, 9, 11, 13]);
  const [{ bad }] = await sql(`select count(*)::int bad from public.ingredients g where g.virtues = '{}' or g.tastes = '{}' and g.family <> 'water'`);
  assert.equal(bad, 0);
});

test('a hero with a rod fishes, gets fish of the spot and learns Fishing', async () => {
  const p = await Player.create('Angler');
  const [rod] = await sql(`insert into public.inventory (character_id, item_id) values ($1, 'tool_fishrod_1') returning id`, [p.heroId]);
  await p.call('equip_item', { p_inventory_id: rod.id });
  await p.moveTo('g_water_hearthmoor_vale');
  await p.call('gather', { p_times: 30 });
  await sql(`update public.characters set action_started_at = now() - interval '2 hours' where id = $1`, [p.heroId]);
  await sql('select public.gather_finish($1)', [p.heroId]);
  const got = await res(p);
  const ids = Object.keys(got);
  assert.ok(ids.length > 0, 'caught nothing');
  const [{ n }] = await sql(`select count(*)::int n from public.ingredients g where g.id = any ($1) and g.source = 'fishing' and 'sea' = any (g.waters)`, [ids.filter((i) => i.startsWith('ing_'))]);
  assert.equal(n, ids.filter((i) => i.startsWith('ing_')).length, `not all sea catches: ${ids}`);
  const [{ xp }] = await sql(`select coalesce((select xp from public.character_proficiencies where character_id = $1 and prof_id = 'fishing'), 0) xp`, [p.heroId]);
  assert.ok(xp > 0);
  const sheet = await p.call('profession_sheet');
  assert.equal(sheet.gather.water.tool.tier, 1, JSON.stringify(sheet.gather.water) + JSON.stringify(await sql('select item_id, equip_slot from public.inventory where character_id = $1', [p.heroId])));
});

test('herb glades, woods and mines sometimes give something for the pot', async () => {
  const p = await Player.create('Forager');
  for (const z of ['g_herbs_hearthmoor_vale', 'g_forest_hearthmoor_vale', 'g_mine_hearthmoor_vale']) {
    await sql(`select public.gather_food($1, z, 0, 150, '{}') from public.zones z where z.id = $2`, [p.heroId, z]);
  }
  const got = await res(p);
  assert.ok(got.ing_wild_garlic > 0 && got.ing_hazelnuts > 0 && got.ing_rock_salt > 0, JSON.stringify(got));
});

test('beasts leave meat; people and the dead leave none', async () => {
  const [k] = await sql(`select public.monster_food_kind('Moor Wolf') a, public.monster_food_kind('Ghost Centurion') b,
    public.monster_food_kind('Deserter Knight') c, public.monster_food_kind('Wood Spider') d, public.monster_food_kind('Briar Dragon') e`);
  assert.deepEqual([k.a, k.b, k.c, k.d, k.e], ['beast', null, null, 'venom', 'wyrm']);
  const p = await Player.create('Butcher');
  const [m] = await sql(`select id, name, level from public.monsters where name = 'Moor Wolf' limit 1`);
  for (let i = 0; i < 40; i++) {
    await sql(`select public.monster_food(jsonb_populate_record(null::public.battles, jsonb_build_object('character_id', $1::uuid,
                 'monster_id', $2::text, 'monster_name', $3::text, 'monster_level', $4::int, 'mode', 'auto')))`, [p.heroId, m.id, m.name, m.level]);
  }
  const got = await res(p);
  assert.ok(Object.keys(got).some((i) => i.startsWith('ing_')), JSON.stringify(got));
});

test('the Grocer sells farm goods up to the city tier, and water is free', async () => {
  const p = await Player.create('Shopper');
  await sql(`update public.characters set gold = 1000, location = 'hearthmoor', city_spot = 'hearthmoor_grocer' where id = $1`, [p.heroId]);
  const [{ spot }] = await sql(`select count(*)::int spot from public.city_spots where id = 'hearthmoor_grocer'`);
  assert.equal(spot, 1);
  const goods = await p.call('grocer_goods');
  assert.equal(goods.tier, 3);
  assert.ok(goods.goods.every((g) => g.tier <= 3));
  assert.ok(goods.goods.some((g) => g.id === 'ing_well_water' && g.price === 0));
  assert.equal(await p.call('buy_food', { p_res: 'ing_well_water', p_qty: 10 }), 10);
  assert.equal(await p.call('buy_food', { p_res: 'ing_barley', p_qty: 5 }), 5);
  const h = await p.hero();
  assert.equal(Number(h.gold), 1000 - 5 * 2);
  await assert.rejects(p.call('buy_food', { p_res: 'ing_thorn_wheat', p_qty: 1 }), GameError);
});
