// v0.30.1: guild villages, watchtowers, castles and cities trade.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, sql, Player } from './helpers.mjs';

useDb();

const one = async (q, a) => (await sql(q, a))[0];

async function holding(region, type, level = 1) {
  const tag = (type.slice(0, 2) + region.slice(0, 2)).toUpperCase();
  const [{ id: gid }] = await sql(`insert into public.guilds (name, tag) values ($1, $2) returning id`, [`Trade ${type} ${region}`.replace(/_/g, " ").slice(0, 24), tag]);
  await sql(`update public.regions set owner_kind = 'guild', owner_ref = $2 where id = $1`, [region, gid]);
  const [{ id }] = await sql(`insert into public.settlements (region, guild_id, type, name, x, y, level) select $1, $2, $3, $4, r.x + 0.3, r.y, $5
                                from public.regions r where r.id = $1 returning id`,
    [region, gid, type, `Trade ${type} ${region}`.replace(/_/g, ' ').slice(0, 32), level]);
  return one(`select s.id, s.zone, s.guild_id from public.settlements s where id = $1`, [id]);
}

test('a guild village gets a trade post that anyone can trade at, and it grows into a market town', async () => {
  const s = await holding('sedgemoor', 'village', 2);
  const tp = await one(`select tp.size, z.trade from public.trade_posts tp join public.zones z on z.id = tp.zone where tp.zone = $1`, [s.zone]);
  assert.deepEqual(tp, { size: 'village', trade: 'village' });

  const p = await Player.create('Villagetrader');
  await sql(`update public.characters set level = 20, gold = 100000 where id = $1`, [p.heroId]);
  await p.moveTo(s.zone);
  const board = await p.call('trade_post');
  assert.equal(board.zone, s.zone);
  assert.ok(board.goods.length >= 5, String(board.goods.length));
  const g = board.goods.find((x) => x.ask > 0);
  const paid = Number(await p.call('trade_buy', { p_res: g.id, p_qty: 3 }));
  assert.ok(paid > 0);
  const got = Number(await p.call('trade_sell', { p_res: g.id, p_qty: 3 }));
  assert.ok(got > 0 && got < paid);

  await sql(`update public.settlements set level = 5 where id = $1`, [s.id]);
  const up = await one(`select tp.size, z.trade from public.trade_posts tp join public.zones z on z.id = tp.zone where tp.zone = $1`, [s.zone]);
  assert.deepEqual(up, { size: 'town', trade: 'town' });
});

test('watchtowers and castles trade, camps and mines do not', async () => {
  const tower = await holding('rotmire', 'watchtower');
  const castle = await holding('sedgemoor', 'castle');
  const camp = await holding('thornspire_heights', 'camp');
  const sizes = Object.fromEntries((await sql(`select zone, size from public.trade_posts where zone = any($1)`, [[tower.zone, castle.zone, camp.zone]]))
    .map((r) => [r.zone, r.size]));
  assert.equal(sizes[tower.zone], 'hamlet');
  assert.equal(sizes[castle.zone], 'village');
  assert.equal(sizes[camp.zone], undefined);
  // The post goes with its building.
  await sql(`delete from public.settlements where id = $1`, [tower.id]);
  assert.equal((await sql(`select 1 from public.trade_posts where zone = $1`, [tower.zone])).length, 0);
});

test('a guild city has a Market beside its gate from its founding', async () => {
  const s = await holding('rotmire', 'city');
  const spot = await one(`select id, kind from public.city_spots where city = $1 and kind = 'market'`, [s.zone]);
  assert.equal(spot.id, `c${s.id}_trade`);
  const tp = await one(`select size, 'craft' = any (makes) craft from public.trade_posts where zone = $1`, [s.zone]);
  assert.deepEqual(tp, { size: 'city', craft: true });

  const p = await Player.create('Citytrader');
  await sql(`update public.characters set level = 20, gold = 100000 where id = $1`, [p.heroId]);
  await p.moveTo(s.zone);
  await sql(`update public.characters set city_spot = $2 where id = $1`, [p.heroId, spot.id]);
  const board = await p.call('trade_post');
  assert.equal(board.size, 'city');
  assert.ok(board.goods.length >= 10, String(board.goods.length));
});

test('players cannot call the new helpers', async () => {
  const [{ ok }] = await sql(`select has_function_privilege('authenticated', 'public.settlement_trade_sync(public.settlements)', 'execute') ok`);
  assert.equal(ok, false);
});
