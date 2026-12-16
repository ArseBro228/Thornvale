// v0.26.6: villages and trade posts: local prices, the spread, stock that saturates and fades, the ledger.
import { before, test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();
// v0.26.7: world events and kingdom drift would move these prices; the checks here are about the post alone.
before(async () => {
  await sql(`delete from public.trade_events`);
  await sql(`update public.trade_nation set mult = base where base is not null`);
});

async function trader(name, zone, gold = 100000, level = 30) {
  const p = await Player.create(name);
  await sql(`update public.characters set level = $2, gold = $3, location = $4, action = null where id = $1`, [p.heroId, level, gold, zone]);
  return p;
}
const posts = (size) => sql(`select tp.zone from public.trade_posts tp join public.zones z on z.id = tp.zone
    where tp.size = $1 and (tp.size = 'city' or z.min_level between 10 and 30) order by tp.zone`, [size]);

test('about one land in three has a village with a path to it, every city has a Market', async () => {
  const [{ v, unpathed, cities, markets }] = await sql(`select
      (select count(*)::int from public.zones where trade is not null) v,
      (select count(*)::int from public.zones z where z.trade is not null
          and not exists (select 1 from public.zone_paths p where p.a = z.id or p.b = z.id)) unpathed,
      (select count(*)::int from public.zones where city) cities,
      (select count(*)::int from public.city_spots where kind = 'market') markets`);
  assert.ok(v >= 140 && v <= 200, `villages: ${v}`);
  assert.equal(unpathed, 0);
  assert.equal(markets, cities);
  const [{ dup }] = await sql(`select count(*)::int dup from (select name from public.zones where trade is not null group by name having count(*) > 1) x`);
  assert.equal(dup, 0);
});

test('every post deals in goods it makes and goods it lacks; what it makes is cheaper', async () => {
  for (const size of ['hamlet', 'village', 'town', 'city']) {
    const [{ zone }] = await posts(size);
    const rows = await sql(`select g.rel, count(*)::int n from public.trade_goods($1) g group by 1`, [zone]);
    const by = Object.fromEntries(rows.map((r) => [r.rel, r.n]));
    assert.ok(by.makes >= 2 && by.needs >= 2, `${zone}: ${JSON.stringify(by)}`);
  }
  // The same good at a post that makes it and one that lacks it.
  const [pair] = await sql(`select a.zone za, b.zone zb, r.id res from public.trade_posts a join public.trade_posts b on b.zone <> a.zone
      cross join lateral public.trade_goods(a.zone) ga join public.resources r on r.id = ga.res
      where ga.rel = 'makes' and exists (select 1 from public.trade_goods(b.zone) gb where gb.res = ga.res and gb.rel = 'needs') limit 1`);
  assert.ok(pair, 'a good made in one place and lacked in another');
  const [{ cheap }] = await sql(`select (select ask from public.trade_quote($1, $3, 1)) < (select bid from public.trade_quote($2, $3, 1)) cheap`, [pair.za, pair.zb, pair.res]);
  assert.equal(cheap, true, 'buying where it is made and selling where it is lacked pays');
});

test('buying and selling in one place always loses, and a post never undercuts the Junk Dealer', async () => {
  const [{ bad }] = await sql(`select count(*)::int bad from public.trade_posts tp cross join lateral public.trade_goods(tp.zone) g
      join public.resources r on r.id = g.res cross join lateral public.trade_quote(tp.zone, g.res, 1) q
      where q.bid >= q.ask or q.ask < r.value * 1.1`);
  assert.equal(bad, 0);
  // In a city, farm food never sells to the Market for as much as the Grocer asks (2x value).
  const [{ dear }] = await sql(`select count(*)::int dear from public.trade_posts tp cross join lateral public.trade_goods(tp.zone) g
      join public.ingredients i on i.id = g.res and i.source = 'farm' join public.resources r on r.id = g.res
      cross join lateral public.trade_quote(tp.zone, g.res, 1) q where tp.size = 'city' and q.bid >= r.value * 2`);
  assert.equal(dear, 0);
});

test('trading moves the price, the push fades, and the ledger remembers', async () => {
  const [{ zone }] = await posts('village');
  const p = await trader('Peddla', zone);
  const board = await p.call('trade_post');
  assert.equal(board.zone, zone);
  const g = board.goods.find((x) => x.rel === 'makes');
  const before = g.ask;
  const paid = await p.call('trade_buy', { p_res: g.id, p_qty: 40 });
  assert.ok(paid >= before * 40);
  const after = (await p.call('trade_post')).goods.find((x) => x.id === g.id);
  assert.ok(after.ask > before, `${after.ask} > ${before}`);
  assert.equal(after.have, 40);
  // Selling it straight back loses gold.
  const got = await p.call('trade_sell', { p_res: g.id, p_qty: 40 });
  assert.ok(got < paid, `${got} < ${paid}`);
  // A day later the push has faded.
  await sql(`update public.trade_stock set at = now() - interval '48 hours' where zone = $1`, [zone]);
  const later = (await p.call('trade_post')).goods.find((x) => x.id === g.id);
  assert.ok(Math.abs(later.ask - before) <= 1, `${later.ask} ~ ${before}`);
  const ledger = await p.call('trade_ledger');
  assert.equal(ledger[0].zone, zone);
  assert.ok(ledger[0].prices[g.id]);
});

test('a post sells only what it deals in, only to a free hero standing there', async () => {
  const [{ zone }] = await posts('hamlet');
  const p = await trader('Wanderer', zone);
  const [{ res }] = await sql(`select r.id res from public.resources r where r.trade_grp is not null
      and not exists (select 1 from public.trade_goods($1) g where g.res = r.id) limit 1`, [zone]);
  await assert.rejects(p.call('trade_buy', { p_res: res, p_qty: 1 }), /does not deal in that/);
  await assert.rejects(p.call('trade_sell', { p_res: (await p.call('trade_post')).goods[0].id, p_qty: 1 }), /none to sell/);
  const [{ hunt }] = await sql(`select id hunt from public.zones where trade is null and not city and gather is null limit 1`);
  await sql(`update public.characters set location = $2 where id = $1`, [p.heroId, hunt]);
  await assert.rejects(p.call('trade_post'), /no trade post here/);
  // A city's Market: only at the Market itself.
  const [m] = await sql(`select id, city from public.city_spots where kind = 'market' limit 1`);
  await sql(`update public.characters set location = $2 where id = $1`, [p.heroId, m.city]);
  await assert.rejects(p.call('trade_post'), /Walk to/);
  await sql(`update public.characters set city_spot = $2 where id = $1`, [p.heroId, m.id]);
  const b = await p.call('trade_post');
  assert.equal(b.size, 'city');
  assert.ok(b.goods.length >= 10);
});

test('v0.27.4: buying or selling 0 asks for an amount, even with a full bag', async () => {
  const [{ zone }] = await posts('village');
  const p = await trader('Zeroqty', zone);
  const g = (await p.call('trade_post')).goods[0];
  await sql(`update public.characters set gold = 0 where id = $1`, [p.heroId]);
  for (const q of [0, -5, null]) {
    await assert.rejects(p.call('trade_buy', { p_res: g.id, p_qty: q }), /Pick an amount/);
    await assert.rejects(p.call('trade_sell', { p_res: g.id, p_qty: q }), /Pick an amount/);
  }
});
