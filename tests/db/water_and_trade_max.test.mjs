// v0.30.5: Royal Reputation in the hero's state, Buy max at trade posts, cooking anywhere, and water sources.
import { before, test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, GameError, sql } from './helpers.mjs';

useDb();
before(async () => {
  await sql(`delete from public.trade_events`);
  await sql(`update public.trade_nation set mult = base where base is not null`);
});

async function at(name, zone, gold = 0) {
  const p = await Player.create(name);
  await sql(`update public.characters set level = 30, gold = $3, location = $2, city_spot = null, action = null where id = $1`, [p.heroId, zone, gold]);
  return p;
}

test('the hero state carries Royal Reputation per kingdom', async () => {
  const p = await Player.create('Courtly');
  const [{ side }] = await sql(`select id side from public.sides order by id limit 1`);
  await sql(`select public.court_rep_add($1::uuid, $2::text, 40)`, [p.heroId, side]);
  const s = await p.call('get_my_state');
  assert.equal(s.reps[side], 40);
  assert.ok(s.character);
});

test('Buy max buys as many as the gold pays for, even as the price climbs', async () => {
  const [{ zone }] = await sql(`select tp.zone from public.trade_posts tp join public.zones z on z.id = tp.zone
    where tp.size = 'village' and z.min_level between 10 and 30 order by tp.zone limit 1`);
  const p = await at('Maxbuyer', zone, 5000);
  const g = (await p.call('trade_post')).goods.find((x) => x.rel === 'makes');
  const paid = Number(await p.call('trade_buy_max', { p_res: g.id }));
  const [{ gold }] = await sql(`select gold from public.characters where id = $1`, [p.heroId]);
  assert.equal(Number(gold), 5000 - paid);
  const after = (await p.call('trade_post')).goods.find((x) => x.id === g.id);
  assert.ok(after.have > 0);
  assert.ok(paid >= 4500, `spent ${paid} of 5000`);
  await sql(`update public.characters set gold = 0 where id = $1`, [p.heroId]);
  await assert.rejects(p.call('trade_buy_max', { p_res: g.id }), GameError);
});

test('every water source gives its own water, free', async () => {
  // a city well
  const c = await at('Welldrawer', 'hearthmoor');
  const w = await c.call('water_sources');
  assert.ok(w.some((x) => x.id === 'ing_well_water' && x.from === 'well'), JSON.stringify(w));
  assert.equal(await c.call('draw_water', { p_res: 'ing_well_water', p_qty: 7 }), 7);
  await assert.rejects(c.call('draw_water', { p_res: 'ing_sea_water', p_qty: 1 }), GameError);
  // a fishing spot by each kind of water
  const spots = await sql(`select distinct on (water) id, water from public.zones where water is not null and not city order by water, id`);
  assert.ok(spots.length >= 4, JSON.stringify(spots));
  for (const s of spots) {
    const p = await at(`Fisher${s.water}`, s.id);
    const ws = await p.call('water_sources');
    const mine = ws.filter((x) => x.from === 'spot');
    assert.equal(mine.length, 1, `${s.id} ${JSON.stringify(ws)}`);
    assert.ok((await p.call('draw_water', { p_res: mine[0].id, p_qty: 3 })) > 0);
  }
  // weather: rain gives Rainwater wherever it falls
  const [{ zone, w: kind }] = await sql(`select z.id zone, public.weather_at(z.region, now()) w from public.zones z
    where not z.city and z.water is null and z.region is not null order by z.id limit 1`);
  const p = await at('Raincatcher', zone);
  const got = await p.call('water_sources');
  assert.equal(got.some((x) => x.from === 'weather'), ['rain', 'storm', 'snow', 'blizzard'].includes(kind), `${kind} ${JSON.stringify(got)}`);
});

test('cooking works anywhere: every method and tier in the wild and in a city street', async () => {
  const p = await at('Wildchef', 'mossy_hollow');
  const pot = { ing_bear_steak: 1, ing_river_water: 1 };
  await sql(`select public.res_add($1::uuid, k, 2) from unnest(array['ing_bear_steak', 'ing_river_water', 'ing_barley', 'ing_well_water']) k`, [p.heroId]);
  assert.ok((await p.call('cook', { p_items: pot, p_method: 'boil' })).dish_id);
  assert.ok((await p.call('cook', { p_items: { ing_barley: 1, ing_well_water: 1 }, p_method: 'bake' })).dish_id);
  await sql(`update public.characters set location = 'hearthmoor', city_spot = null where id = $1`, [p.heroId]);
  assert.ok((await p.call('cook', { p_items: pot, p_method: 'stew' })).dish_id);
});
