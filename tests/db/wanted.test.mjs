// Wanted goods (migration 0343): buying orders for materials. What these tests hold on to: every coin and every piece is somewhere at each step.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { db, useDb, Player, sql } from './helpers.mjs';

useDb();

const ORE = 'ore_3';
const one = async (q, p = []) => Object.values((await sql(q, p))[0] ?? {})[0];
const at = async (p, zone, kind = 'auction') => {
  await p.moveTo(zone);
  await sql(`update public.characters set city_spot = (select id from public.city_spots where city = $2 and kind = $3 order by id limit 1) where id = $1`, [p.heroId, zone, kind]);
};
async function hero(name, { side = 'valdremar', gold = 100000, zone = 'crownwatch', ore = 0, level = 20 } = {}) {
  const p = await Player.create(name);
  await sql(`update public.characters set gold = $2, level = $3, side = $4 where id = $1`, [p.heroId, gold, level, side]);
  await at(p, zone);
  if (ore) await sql(`select public.res_add($1::uuid, $2, $3)`, [p.heroId, ORE, ore]);
  return p;
}
const gold = async (p) => Number((await p.hero()).gold);
const has = (p, id = ORE) => one(`select coalesce(sum(qty), 0)::int from public.character_resources where character_id = $1 and resource_id = $2`, [p.heroId, id]);
/** All gold and all ore of these heroes, wherever it lies: in a purse, with an order, in a bag, in a parcel. */
async function all(...ps) {
  const ids = ps.map((p) => p.heroId);
  return {
    gold: Number(await one(`select (select coalesce(sum(gold), 0) from public.characters where id = any($1)) + (select coalesce(sum(kept), 0) from public.want_orders where buyer_id = any($1))
                               + (select coalesce(sum(gold), 0) from public.mail where to_id = any($1) and collected_at is null)`, [ids])),
    ore: Number(await one(`select (select coalesce(sum(qty), 0) from public.character_resources where character_id = any($1) and resource_id = $2)
                              + (select coalesce(sum((res ->> $2)::int), 0) from public.mail where to_id = any($1) and collected_at is null)`, [ids, ORE])),
  };
}
const post = (p, qty, price, scope = 'global', res = ORE) => p.call('want_post', { p_res: res, p_qty: qty, p_price: price, p_scope: scope });
const sell = (p, id, qty) => p.call('want_sell', { p_order: id, p_qty: qty });
const seen = async (p, args = {}) => (await p.call('want_list', args)).orders;
const mine = async (p) => (await p.call('want_list')).mine;
const cut = (n) => Math.ceil(n * 0.05);
const arrive = (p) => sql(`update public.mail set arrives_at = now() - interval '1 minute' where to_id = $1 and collected_at is null`, [p.heroId]);

test('an order sets the gold aside at once, with a fee of two in a hundred, and others find it', async () => {
  const a = await hero('Askera'), b = await hero('Bringer', { ore: 10 });
  const o = await post(a, 40, 50);
  assert.equal(o.fee, 40);
  assert.equal(await gold(a), 100000 - 2000 - 40);
  assert.equal(o.kept, 2000);
  const [found] = (await seen(b)).filter((x) => x.id === o.id);
  assert.deepEqual([found.left, found.price, found.buyer_name, found.city, found.mine, found.kept], [40, 50, 'Askera', 'crownwatch', false, 0]);
  assert.ok(!(await seen(a)).some((x) => x.id === o.id), 'the own order stands under "mine"');
  assert.deepEqual((await mine(a)).map((x) => [x.id, x.kept]), [[o.id, 2000]]);
  assert.deepEqual((await a.call('auction_my_resources')).wants, { open: 1, waits: 0 });
  // what the seller carries comes first, whatever else pays more; and one material can be asked for alone
  await post(a, 1, 9000, 'global', 'ore_9');
  assert.equal((await seen(b))[0].resource_id, ORE);
  assert.deepEqual((await seen(b, { p_res: 'ore_9', p_sort: 'dear' })).map((x) => x.price), [9000]);
  assert.equal((await b.call('want_list', { p_res: 'ore_9' })).mine, null);
  assert.ok((await seen(b, { p_kind: 'wood' })).every((x) => x.kind === 'wood'));
  // a search may hold several names: what was typed, and the names that fit in the language of the player
  const nine = await one(`select name from public.resources where id = 'ore_9'`);
  assert.deepEqual((await seen(b, { p_search: `руда|${nine}` })).map((x) => x.resource_id), ['ore_9']);
  assert.deepEqual(await seen(b, { p_search: 'руда' }), []);
  await b.call('auction_list_resource', { p_res: ORE, p_qty: 2, p_unit_price: 7, p_scope: 'global' });
  const silver = await one(`select name from public.resources where id = $1`, [ORE]);
  for (const [q, n] of [[silver.slice(1), 1], [`руда|${silver}`, 1], ['руда', 0], ['', 1]]) {
    assert.equal((await a.call('auction_browse_resources', { p_search: q })).filter((x) => x.resource_id === ORE && x.unit_price === 7).length, n, q);
  }
});

test('what an order may be: price, amount, gold, five at a time, in the auction house', async () => {
  const a = await hero('Askerb');
  const value = await one(`select value from public.resources where id = $1`, [ORE]);
  await assert.rejects(post(a, 1, value - 1), /at least/);
  await assert.rejects(post(a, 0, 50), /1 to 999/);
  await assert.rejects(post(a, 1000, 50), /1 to 999/);
  await assert.rejects(post(a, 900, 10000000), /2,000,000,000/);
  await assert.rejects(post(a, 100, 1000), /takes 102000 gold: 100000 for the goods and a fee of 2000/);
  await assert.rejects(post(a, 1, 50, 'guild'), /Join a guild/);
  await assert.rejects(post(a, 1, 50, 'global', 'no_such'), /Unknown material/);
  for (let i = 0; i < 5; i++) await post(a, 1, 50);
  await assert.rejects(post(a, 1, 50), /5 orders at a time/);
  assert.equal(await gold(a), 100000 - 5 * 51);
  const far = await hero('Askerc'); await at(far, 'crownwatch', 'gate');
  await assert.rejects(post(far, 1, 50), /auction house/);
  const young = await hero('Askerd', { level: 4 });
  await assert.rejects(post(young, 1, 50), /level 5/);
});

test('two heroes sell into one order, in parts: the last coin and the last piece are accounted for', async () => {
  const a = await hero('Askere'), b = await hero('Bringef', { ore: 25 }), c = await hero('Carriera', { ore: 60, zone: 'saltgrave', side: 'duskmere' });
  const before = await all(a, b, c);
  const { id, fee } = await post(a, 70, 33);
  const s1 = await sell(b, id, 25);
  assert.deepEqual([s1.sold, s1.paid, s1.left], [25, 825 - cut(825), 45]);
  assert.equal(await has(b), 0);
  let now = await all(a, b, c);
  assert.deepEqual([now.gold, now.ore], [before.gold - fee - cut(825), before.ore]);
  // the second brings more than is missing and keeps the rest
  const s2 = await sell(c, id, 60);
  assert.deepEqual([s2.sold, s2.paid, s2.left, s2.status], [45, 1485 - cut(1485), 0, 'done']);
  assert.equal(await has(c), 15);
  now = await all(a, b, c);
  assert.deepEqual([now.gold, now.ore], [before.gold - fee - cut(825) - cut(1485), before.ore]);
  assert.equal(await gold(a), 100000 - 70 * 33 - fee);
  await assert.rejects(sell(c, id, 1), /Nobody asks/);
  assert.equal(await has(c), 15);
  // one parcel on the road, to the city of the order, and nothing of it can go back to somebody who was paid
  const letters = await sql(`select id, res, post, from_id, subject from public.mail where to_id = $1`, [a.heroId]);
  assert.equal(letters.length, 1);
  assert.deepEqual([letters[0].res[ORE], letters[0].post, letters[0].from_id, letters[0].subject.startsWith('Order: 70 × ')], [70, 'crownwatch', null, true]);
  await sql(`update public.mail set arrives_at = now() - interval '30 days' where to_id = $1`, [a.heroId]);
  assert.equal((await a.call('mail_state')).inbox[0].expires_at, null, 'nobody to go back to: it waits');
  await assert.rejects(a.call('mail_return', { p_id: letters[0].id }), /can't go back/);
  await a.call('mail_collect', { p_id: letters[0].id });
  assert.equal(await has(a), 70);
  assert.deepEqual(await all(a, b, c), now);
});

test('what comes after the parcel has arrived travels in a new one', async () => {
  const a = await hero('Askerf'), b = await hero('Bringeg', { ore: 30 });
  const { id } = await post(a, 30, 40);
  await sell(b, id, 10);
  await arrive(a);
  await sell(b, id, 5); await sell(b, id, 5);
  const letters = await sql(`select res from public.mail where to_id = $1 order by id`, [a.heroId]);
  assert.deepEqual(letters.map((m) => m.res[ORE]), [10, 10]);
  // a parcel takes more of the same for a quarter of an hour: one that waited for everybody would never arrive
  await sql(`update public.mail set sent_at = now() - interval '16 minutes', arrives_at = now() + interval '5 minutes' where to_id = $1`, [a.heroId]);
  await sell(b, id, 4);
  assert.deepEqual((await sql(`select res from public.mail where to_id = $1 order by id`, [a.heroId])).map((m) => m.res[ORE]), [10, 10, 4]);
});

test('goods are handed in at the board of a village too, and nowhere on the road', async () => {
  const a = await hero('Askerg'), b = await hero('Bringeh', { ore: 10 });
  const { id } = await post(a, 10, 40);
  const village = await one(`select id from public.zones where trade is not null and not city order by id limit 1`);
  await b.moveTo(village);
  assert.equal((await sell(b, id, 4)).sold, 4);
  await b.moveTo(await one(`select id from public.zones where trade is null and not city and gather is null order by id limit 1`));
  await assert.rejects(sell(b, id, 4), /city/);
  await at(b, 'crownwatch', 'gate');
  await assert.rejects(sell(b, id, 4), /auction house/);
  assert.equal(await has(b), 6);
  await sql(`update public.characters set action = 'gather' where id = $1`, [b.heroId]); await sql(`update public.characters set location = $2 where id = $1`, [b.heroId, village]);
  await assert.rejects(sell(b, id, 4), /gathering/);
});

test('who may not see a lot in the auction house may not see an order either', async () => {
  const a = await hero('Askerh'), kin = await hero('Kinsmab', { ore: 10 }), far = await hero('Farlanda', { side: 'duskmere', zone: 'saltgrave', ore: 10 });
  const king = await post(a, 5, 40, 'kingdom'), open = await post(a, 5, 41);
  const gid = await one(`insert into public.guilds (name, tag, side) values ('Want Hand', 'WANT', 'valdremar') returning id`);
  await sql(`insert into public.guild_members (character_id, guild_id, rank) values ($1, $2, 'leader')`, [a.heroId, gid]);
  const guild = await post(a, 5, 42, 'guild');
  const ids = async (p) => (await seen(p, { p_res: ORE })).map((o) => o.id).filter((i) => [king.id, open.id, guild.id].includes(i)).sort((x, y) => x - y);
  assert.deepEqual(await ids(kin), [king.id, open.id]);
  assert.deepEqual(await ids(far), [open.id]);
  await assert.rejects(sell(far, king.id, 1), /Nobody asks/);
  await assert.rejects(sell(kin, guild.id, 1), /Nobody asks/);
  await assert.rejects(sell(a, open.id, 1), /own order/);
  assert.equal((await sell(kin, king.id, 1)).sold, 1);
});

test('taken back or run out: the gold of what is missing comes home', async () => {
  const a = await hero('Askeri'), b = await hero('Bringei', { ore: 10 });
  const before = await all(a, b);
  const x = await post(a, 10, 40), y = await post(a, 10, 50);
  await sell(b, x.id, 3); await sell(b, y.id, 4);
  await assert.rejects(b.call('want_cancel', { p_order: x.id }), /closed/);
  assert.equal((await a.call('want_cancel', { p_order: x.id })).back, 280);
  await assert.rejects(a.call('want_cancel', { p_order: x.id }), /closed/);
  await sql(`update public.want_orders set expires_at = now() - interval '1 second' where id = $1`, [y.id]);
  await assert.rejects(sell(b, y.id, 1), /Nobody asks/);
  assert.ok(!(await seen(b)).some((o) => o.id === y.id));
  await sql(`select public.want_tick()`); await sql(`select public.want_tick()`);
  const paid = 120 + 200, fees = x.fee + y.fee;
  assert.equal(await gold(a), 100000 - paid - fees);
  const now = await all(a, b);
  assert.deepEqual([now.gold, now.ore], [before.gold - fees - cut(120) - cut(200), before.ore]);
  assert.deepEqual((await mine(a)).map((o) => [o.status, o.kept]), [['expired', 0], ['cancelled', 0]]);
  assert.match(await one(`select body from public.adventure_log where character_id = $1 order by id desc limit 1`, [a.heroId]), /has run out: 4 of 10 came\. 300 gold is back/);
});

test('a full purse: nothing is lost, neither for the one who sells nor for the one who asked', async () => {
  const a = await hero('Askerj', { gold: 1000000 }), b = await hero('Bringej', { ore: 10, gold: 1999999990 });
  const { id } = await post(a, 100, 100);
  await assert.rejects(sell(b, id, 5), /purse cannot hold 475 more gold/);
  assert.deepEqual([await has(b), await gold(b)], [10, 1999999990]);
  await sql(`update public.characters set gold = 1999995000 where id = $1`, [a.heroId]);
  await assert.rejects(a.call('want_cancel', { p_order: id }), /purse cannot hold 10000 more gold/);
  await sql(`update public.want_orders set expires_at = now() - interval '1 second' where id = $1`, [id]);
  await sql(`select public.want_tick()`);
  assert.equal(await gold(a), 1999995000);
  assert.deepEqual((await mine(a)).map((o) => [o.status, o.kept]), [['expired', 10000]]);
  assert.deepEqual((await a.call('auction_my_resources')).wants, { open: 1, waits: 1 }, 'it still takes a place, and says that gold waits');
  await sql(`select public.want_tick()`); await sql(`select public.retention_sweep()`);
  await sql(`update public.characters set gold = 5 where id = $1`, [a.heroId]);
  assert.equal((await a.call('want_cancel', { p_order: id })).back, 10000);
  assert.equal(await gold(a), 10005);
});

test('a buyer who leaves the game: the order goes along, whoever sold keeps the gold', async () => {
  const a = await hero('Askerk'), b = await hero('Bringek', { ore: 10 });
  const { id } = await post(a, 10, 40);
  await sell(b, id, 4);
  const g = await gold(b);
  await sql(`select public.hero_leaves($1)`, [a.heroId]);
  assert.equal(Number(await one(`select count(*) from public.want_orders where id = $1`, [id])), 0);
  assert.equal(Number(await one(`select count(*) from public.mail where to_id = $1`, [b.heroId])), 0, 'the goods were paid for');
  await assert.rejects(sell(b, id, 1), /Nobody asks/);
  assert.deepEqual([await gold(b), await has(b)], [g, 6]);
});

test('the table holds the gold of an order to the price of what is missing', async () => {
  const a = await hero('Askerl');
  const { id } = await post(a, 10, 40);
  for (const change of ['kept = kept - 1', 'filled = 1', `status = 'done'`, 'filled = 11, kept = 0']) {
    await db.query('savepoint s');
    await assert.rejects(sql(`update public.want_orders set ${change} where id = $1`, [id]), /want_orders_/, change);
    await db.query('rollback to savepoint s');
  }
  assert.deepEqual((await sql(`select fn from public.play_rules where fn like 'want\\_%'`)).map((r) => r.fn), ['want_list'], 'only the question goes into a batch that is asked again');
});

test('the quartermaster of every capital asks for three materials a day, those the market was offered least of', async () => {
  await sql(`delete from public.want_orders where true`);
  const s = await hero('Sellera');
  // everything raw was on offer this week but one material of the lower, one of the middle and one of the higher tiers
  const rare = (await sql(`select distinct on ((tier - 1) / 5) id from public.resources where kind = 'ore' and tier <= 15 order by (tier - 1) / 5, id`)).map((r) => r.id);
  await sql(`insert into public.resource_listings (seller_id, seller_name, resource_id, qty, qty_start, unit_price, expires_at)
             select $1, 'x', id, 1, 5, 1, now() from public.resources where kind in ('ore', 'wood', 'herb', 'hide', 'rag') and id <> all($2)`, [s.heroId, rare]);
  await sql(`select public.want_tick()`); await sql(`select public.want_tick()`);
  const rows = await sql(`select o.*, r.tier, r.value from public.want_orders o join public.resources r on r.id = o.resource_id order by o.crown, r.tier`);
  const sides = await sql(`select id from public.sides where public.side_capital_zone(id) is not null`);
  assert.equal(rows.length, 3 * sides.length);
  for (const { id } of sides) {
    const [low, mid, high] = rows.filter((r) => r.crown === id);
    assert.ok(low.tier <= 5 && mid.tier > 5 && mid.tier <= 10 && high.tier > 10 && high.tier <= 15);
    for (const o of [low, mid, high]) {
      assert.ok(o.qty <= 200);
      assert.equal(o.unit_price, Math.max(1, Math.floor(o.value * 2 * 0.8)));   // a shop sells at twice what the Junk Dealer pays
      assert.equal(Number(o.kept), 0);
    }
  }
  // of every tier band one was not on offer at all, and that is what everybody asks for
  assert.deepEqual([...new Set(rows.map((r) => r.resource_id))].sort(), rare.sort());
  // their own kingdom sees them; what is sold is paid and used up
  const own = await hero('Sellerb'), far = await hero('Sellerc', { side: 'duskmere', zone: 'saltgrave' });
  const o = rows.find((r) => r.crown === 'valdremar');
  await sql(`select public.res_add($1::uuid, $2, 300)`, [own.heroId, o.resource_id]);
  assert.deepEqual((await seen(own)).filter((x) => x.crown).map((x) => x.crown), ['valdremar', 'valdremar', 'valdremar']);
  assert.ok((await seen(far)).every((x) => x.crown === 'duskmere'));
  await assert.rejects(sell(far, o.id, 1), /Nobody asks/);
  const g = await gold(own), r = await sell(own, o.id, 300);
  assert.deepEqual([r.sold, r.paid, r.status], [200, 200 * o.unit_price - cut(200 * o.unit_price), 'done']);
  assert.deepEqual([await gold(own), await has(own, o.resource_id)], [g + r.paid, 100]);
  assert.equal(Number(await one(`select count(*) from public.mail where to_id = $1`, [own.heroId])), 0);
  // filled is filled: the next list comes with the next day
  await sql(`select public.want_tick()`);
  assert.equal(Number(await one(`select count(*) from public.want_orders where crown = 'valdremar'`)), 3);
  await sql(`update public.want_orders set expires_at = now() - interval '1 second' where crown is not null`);
  await sql(`select public.want_tick()`);
  assert.equal(Number(await one(`select count(*) from public.want_orders where crown = 'valdremar' and status = 'open'`)), 3);
  await sql(`update public.combat_tune set val = 0 where key = 'want_crown_n'`);
  await sql(`update public.want_orders set expires_at = now() - interval '1 second' where crown is not null`);
  await sql(`select public.want_tick()`);
  assert.equal(Number(await one(`select count(*) from public.want_orders where status = 'open'`)), 0);
});

test('a post that is torn down hands on what is still to come', async () => {
  const a = await hero('Askerm'), b = await hero('Bringem', { ore: 10 });
  const { id } = await post(a, 10, 40);
  await sql(`select public.mail_post_gone('crownwatch', 'Crownwatch', 'saltgrave')`);
  assert.equal((await sell(b, id, 10)).city, 'saltgrave');
  assert.equal(await one(`select post from public.mail where to_id = $1`, [a.heroId]), 'saltgrave');
});
