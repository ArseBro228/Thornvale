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
/** A guild with a city of its own, an auction house in it, and the city tax it takes there. `lead` is its only member. */
async function guildCity(lead, tax = 0.05) {
  const gid = await one(`insert into public.guilds (name, tag, side) values ($1, $2, 'valdremar') returning id`, [`${lead} Hall`, lead.slice(-4).toUpperCase()]), p = await hero(lead);
  await sql(`insert into public.guild_members (character_id, guild_id, rank) values ($1, $2, 'leader')`, [p.heroId, gid]);
  const land = await one(`select r.id from public.regions r where r.entry is not null and not public.on_isle(r.id) and owner_kind is distinct from 'guild' and not exists (select 1 from public.zones z where z.region = r.id and z.city) order by r.id limit 1`);
  await sql(`update public.regions set owner_kind = 'guild', owner_ref = $2 where id = $1`, [land, gid]);
  const id = await one(`insert into public.settlements (region, guild_id, type, name, x, y, policy) select r.id, $2, 'city', $3, r.x + 0.3, r.y, jsonb_build_object('auction_tax', $4::numeric) from public.regions r where r.id = $1 returning id`, [land, gid, `${lead}ton`, tax]);
  const zone = await one(`select zone from public.settlements where id = $1`, [id]);
  await sql(`insert into public.city_spots (id, city, name, kind, x, y) values ($1 || '_ah', $1, 'Auction house', 'auction', 1, 1)`, [zone]);
  return { lead: p, gid, land, id, zone, stash: async () => Number(await one(`select stash from public.settlements where id = $1`, [id])) };
}
const row = async (id) => (await sql(`select status, kept::int, tax::int, tax_left::int, filled, city from public.want_orders where id = $1`, [id]))[0];
const says = async (p, n = 1) => (await sql(`select body from public.adventure_log where character_id = $1 order by id desc limit $2`, [p.heroId, n])).map((r) => r.body);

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
  await assert.rejects(post(a, 1, 10000001), /Offer 10,000,000 gold for one at most/);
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
  for (const change of ['kept = kept - 1', 'filled = 1', `status = 'done'`, 'filled = 11, kept = 0', 'kept = kept + 1, tax_left = 1', 'kept = kept + 1, tax = 1']) {
    await db.query('savepoint s');
    await assert.rejects(sql(`update public.want_orders set ${change} where id = $1`, [id]), /want_orders_/, change);
    await db.query('rollback to savepoint s');
  }
  assert.deepEqual((await sql(`select fn from public.play_rules where fn like 'want\\_%'`)).map((r) => r.fn), ['want_list'], 'only the question goes into a batch that is asked again');
});

test('the quartermaster of every capital asks for three materials a day, those the market was offered least of', async () => {
  await sql(`delete from public.want_orders where true`);
  await sql(`delete from public.trade_posts where true`);   // what they have on sale is the matter of the next test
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

test('a quartermaster pays 1.6 times what the Junk Dealer does, but no more than a trade post asks', async () => {
  const lists = async () => {
    await sql(`delete from public.want_orders where true`);
    await sql(`select public.want_tick()`);
    const rows = await sql(`select o.unit_price pay, o.qty, greatest(1, floor(r.value * public.ct('want_crown_pay')))::int best, r.value,
        (select min((public.trade_quote(p.zone, r.id, o.qty)).ask) from public.trade_posts p cross join lateral public.trade_goods(p.zone) g where g.res = r.id)::int ask
      from public.want_orders o join public.resources r on r.id = o.resource_id where o.crown is not null`);
    assert.ok(rows.length >= 9);
    for (const r of rows) {
      assert.equal(r.pay, Math.min(r.best, r.ask ?? r.best));
      assert.ok(r.pay >= r.value, 'never less than the Junk Dealer');
      if (r.ask) assert.ok(r.qty * r.pay - cut(r.qty * r.pay) < r.qty * r.ask, 'nothing to be gained between two counters');
    }
    return rows;
  };
  await lists();   // the prices as they are today
  // every trade post is a large one, makes everything raw itself and has it cheap
  await sql(`delete from public.trade_events where true`);
  await sql(`update public.trade_posts set size = 'city', needs = '{}', makes = array(select distinct trade_grp from public.resources where kind in ('ore', 'wood', 'herb', 'hide', 'rag'))`);
  await sql(`insert into public.trade_nation (side, grp, mult) select s.side, r.grp, 0.7 from (select distinct coalesce(side, 'free') side from public.regions) s, (select distinct trade_grp grp from public.resources where trade_grp is not null) r
             on conflict (side, grp) do update set mult = 0.7`);
  assert.ok((await lists()).some((r) => r.pay < r.best), 'the trade posts set the price');
  // no trade post at all
  await sql(`delete from public.trade_posts where true`);
  assert.ok((await lists()).every((r) => r.pay === r.best));
});

test('a guild city that goes away hands on its orders, also one that nobody has sold into yet', async () => {
  const ways = {
    'its leader tears it down': (c) => c.lead.call('settlement_demolish', { p_id: c.id }),
    'the guild is disbanded': (c) => c.lead.call('guild_disband'),
    'the last member leaves': (c) => c.lead.call('guild_leave'),
    'the land is lost': (c) => sql(`select public.land_set_owner($1, null)`, [c.land]),
  };
  const b = await hero('Bringem', { ore: 40 });
  for (const [n, [way, go]] of Object.entries(ways).entries()) {
    const c = await guildCity(`Mayor${'abcd'[n]}`), a = await hero(`Askerm${'abcd'[n]}`, { zone: c.zone });
    const { id, city } = await post(a, 10, 40);
    assert.equal(city, c.zone);
    await go(c);
    assert.equal(Number(await one(`select count(*) from public.zones where id = $1`, [c.zone])), 0, way);
    const sold = await sell(b, id, 10);
    assert.ok(await one(`select 1 from public.zones where id = $1 and city and settlement is null`, [sold.city]), way);
    await arrive(a); await a.moveTo(sold.city);
    const [letter] = (await a.call('mail_state')).inbox;
    assert.deepEqual([letter.post, letter.post_name], [sold.city, sold.city_name], way);
    await a.call('mail_collect', { p_id: letter.id });
    assert.equal(await has(a), 10, way);
  }
});

test('a hero who sails away from the starting isle takes orders and parcels along', async () => {
  const a = await hero('Sailora', { side: null, level: 5, zone: 'hearthmoor' }), b = await hero('Sailorb', { ore: 30 });
  const { id, city } = await post(a, 20, 40);
  assert.equal(city, 'hearthmoor');
  await sell(b, id, 8); await arrive(a); await sell(b, id, 4);   // one parcel waits, one is on the road
  const { id: sent } = await a.call('mail_send', { p_to: 'Sailorb', p_subject: '', p_body: '', p_post: 'crownwatch', p_gold: 5 });
  // what others have there is their own matter
  const c = await hero('Sailorc', { side: null, level: 5, zone: 'hearthmoor' }), other = await post(c, 5, 40);
  await sell(b, other.id, 1);

  await sql(`update public.characters set level = 6, city_spot = 'hm_harbour' where id = $1`, [a.heroId]);
  await sql(`insert into public.character_quests (character_id, quest_id, status, claimed_at, times_done) values ($1, 'story_moot', 'claimed', now(), 1) on conflict (character_id, quest_id) do update set times_done = 1`, [a.heroId]);
  await a.call('choose_side', { p_side: 'duskmere' });
  const home = (await a.hero()).location;
  assert.notEqual(home, 'hearthmoor');
  assert.equal((await row(id)).city, home);
  assert.equal((await sell(b, id, 8)).city, home);
  await arrive(a);
  const inbox = (await a.call('mail_state')).inbox;
  assert.ok(inbox.length >= 2 && inbox.every((m) => m.post === home));
  for (const m of inbox) await a.call('mail_collect', { p_id: m.id });
  assert.equal(await has(a), 20);
  // a parcel that is sent back comes to where the hero is now
  await sql(`update public.mail set arrives_at = now() - interval '1 minute' where id = $1`, [sent]);
  await b.call('mail_return', { p_id: sent });
  assert.equal(await one(`select post from public.mail where id = $1`, [sent]), home);
  assert.deepEqual([(await row(other.id)).city, await one(`select post from public.mail where to_id = $1`, [c.heroId])], ['hearthmoor', 'hearthmoor']);
});

test('the city tax of an order falls on the goods that come, and no coin is made or lost on the way', async () => {
  const c = await guildCity('Taxera', 0.07), a = await hero('Askern', { zone: c.zone }), b = await hero('Bringen', { ore: 200 });
  const every = async () => (await all(a, b)).gold + (await c.stash()), start = await every();
  // 97 × 41 = 3,977 gold, a fee of 80, and seven in a hundred of both: 283.99
  const o = await post(a, 97, 41);
  assert.deepEqual([o.fee, o.tax, o.kept, await gold(a), await c.stash()], [80, 284, 3977 + 284, 100000 - 3977 - 80 - 284, 0]);
  assert.equal((await says(a))[0].replace(/^.* gold each\. /, ''), 'Set aside: 4261 gold, 284 of it for the city tax (fee 80).');
  assert.deepEqual([(await mine(a))[0].kept, (await mine(a))[0].tax, (await seen(b)).find((x) => x.id === o.id).tax], [4261, 284, 0], 'nobody else is told');
  let sold = 0, cuts = 0;
  for (const n of [1, 13, 30, 2, 50]) {
    const s = await sell(b, o.id, n), r = await row(o.id);
    sold += n; cuts += cut(n * 41);
    assert.equal(s.paid, n * 41 - cut(n * 41));
    assert.equal(await c.stash(), Math.floor(284 * sold / 97), `${sold} have come`);
    assert.deepEqual([r.kept, r.tax_left], [(97 - sold) * 41 + r.tax_left, 284 - (await c.stash())]);
    assert.equal(await every(), start - 80 - cuts, 'every coin is somewhere');
  }
  // one is still missing: its price and its part of the tax come home
  const { back } = await a.call('want_cancel', { p_order: o.id });
  assert.deepEqual([back, await c.stash(), await gold(a)], [41 + 3, 281, 100000 - 80 - 96 * 41 - 281]);
  assert.equal(await every(), start - 80 - cuts);

  // all of it comes, each piece alone: the parts are the whole tax, and nothing is left with the order
  const p = await post(a, 7, 33), before = await c.stash();   // 231 + 5, a tax of 16.52
  assert.equal(p.tax, 17);
  for (let i = 0; i < 7; i++) await sell(b, p.id, 1);
  assert.deepEqual([await c.stash() - before, await row(p.id)], [17, { status: 'done', kept: 0, tax: 17, tax_left: 0, filled: 7, city: c.zone }]);
  assert.match((await says(a))[0], /^Your order is filled/, 'nothing came back, so nothing is said about it');

  // nothing came: only the fee is gone, whether it is taken back or runs out
  const g = await gold(a), x = await post(a, 10, 50), y = await post(a, 10, 50), stash = await c.stash();
  assert.deepEqual([x.tax, (await a.call('want_cancel', { p_order: x.id })).back], [36, 536]);
  await sql(`update public.want_orders set expires_at = now() - interval '1 second' where id = $1`, [y.id]);
  await sql(`select public.want_tick()`);
  assert.deepEqual([await gold(a), await c.stash()], [g - x.fee - y.fee, stash]);
  assert.match((await says(a))[0], /has run out: 0 of 10 came\. 536 gold is back in your purse\.$/);
});

test('where nobody takes the city tax any more, it stays with the order and comes home', async () => {
  const c = await guildCity('Taxerb', 0.25), b = await hero('Bringeo', { ore: 100 });
  const mate = await hero('Matee', { zone: c.zone }), a = await hero('Askero', { zone: c.zone });
  await sql(`insert into public.guild_members (character_id, guild_id, rank) values ($1, $2, 'member')`, [mate.heroId, c.gid]);
  assert.deepEqual([(await post(mate, 10, 50)).tax, (await post(mate, 10, 50)).kept], [0, 500], 'the guild takes nothing from its own');
  const policy = (n) => sql(`update public.settlements set policy = jsonb_build_object('auction_tax', $2::numeric) where id = $1`, [c.id, n]);

  // the guild gives the tax up after the first sale: the rest comes back with the last one
  const o = await post(a, 10, 50);
  assert.equal(o.tax, 128);                    // a quarter of 510 is 127.5
  await sell(b, o.id, 4);
  assert.equal(await c.stash(), 51);
  await policy(0);
  await sell(b, o.id, 3);
  assert.deepEqual([await c.stash(), (await row(o.id)).tax_left], [51, 77]);
  await policy(0.01);                          // one that is taken again is the one that was agreed on
  await sell(b, o.id, 1);
  assert.deepEqual([await c.stash(), (await row(o.id)).tax_left], [51 + 13, 64]);
  await policy(0);
  const g = await gold(a);
  await sell(b, o.id, 2);
  assert.deepEqual([await gold(a) - g, await row(o.id)], [64, { status: 'done', kept: 0, tax: 128, tax_left: 0, filled: 10, city: c.zone }]);
  assert.equal((await says(a))[0], 'The city took less tax than you set aside for your order: 64 gold is back in your purse.');

  // the buyer has joined the guild, or the city is gone
  await policy(0.25);
  const x = await post(a, 10, 50), y = await post(a, 10, 50);
  await sql(`insert into public.guild_members (character_id, guild_id, rank) values ($1, $2, 'member')`, [a.heroId, c.gid]);
  await sell(b, x.id, 10);
  assert.equal(await c.stash(), 64);
  await sql(`delete from public.guild_members where character_id = $1`, [a.heroId]);
  await c.lead.call('settlement_demolish', { p_id: c.id });
  await sell(b, y.id, 10);
  assert.deepEqual([(await row(x.id)).kept, (await row(y.id)).kept, await gold(a)], [0, 0, 100000 - 64 - 3 * (500 + 10)]);
});

test('the tax is asked for in advance, and waits like the gold when the purse is full', async () => {
  const c = await guildCity('Taxerc', 0.1), a = await hero('Askerp', { zone: c.zone, gold: 560 }), b = await hero('Bringep', { ore: 10 });
  await assert.rejects(post(a, 10, 50), /You also owe 51 gold in city tax \(10\.0 %\)/);
  assert.equal(await gold(a), 560);
  await sql(`update public.characters set gold = 561 where id = $1`, [a.heroId]);
  const { id } = await post(a, 10, 50);
  assert.equal(await gold(a), 0);
  await sql(`update public.settlements set policy = '{"auction_tax": 0}' where id = $1`, [c.id]);
  await sql(`update public.characters set gold = 2000000000 where id = $1`, [a.heroId]);
  await sell(b, id, 10);
  assert.deepEqual([(await mine(a)).map((o) => [o.status, o.kept]), (await a.call('auction_my_resources')).wants], [[['done', 51]], { open: 1, waits: 1 }]);
  await assert.rejects(a.call('want_cancel', { p_order: id }), /purse cannot hold 51 more gold/);
  await sql(`update public.characters set gold = 0 where id = $1`, [a.heroId]);
  assert.equal((await a.call('want_cancel', { p_order: id })).back, 51);
  assert.deepEqual([await gold(a), (await mine(a)).map((o) => [o.status, o.kept])], [51, [['done', 0]]], 'it was filled, not called off');
  await assert.rejects(a.call('want_cancel', { p_order: id }), /closed/);
});

test('a page far beyond the last is empty, and a search takes 400 names', async () => {
  const a = await hero('Askerq'), b = await hero('Bringeq', { ore: 1 });
  const { id } = await post(b, 1, 50), found = async (names) => (await seen(a, { p_search: names, p_sort: 'new' })).some((o) => o.id === id);
  for (const page of [1000, 100000000, 2147483647]) {
    assert.deepEqual([await seen(a, { p_page: page }), await a.call('auction_browse', { p_page: page }), await a.call('auction_browse_resources', { p_page: page })], [[], [], []]);
  }
  const names = (n) => [...Array(n).keys()].map((i) => `no ${i}`).join('|'), silver = await one(`select name from public.resources where id = $1`, [ORE]);
  assert.deepEqual([await found(`${names(399)}|${silver}`), await found(`${names(400)}|${silver}`)], [true, false]);
  assert.equal(await one(`select cardinality(public.name_marks($1))`, ['x|'.repeat(100000)]), 400);
  // every material there is still goes into one search
  const [{ list, n }] = await sql(`select string_agg(name, '|') list, count(distinct name)::int n from (select distinct name from public.resources) x`);
  assert.ok(n < 400);
  assert.equal(await one(`select cardinality(public.name_marks($1))`, [list]), n);
});

test('whoever owes the bank reads what it keeps of the gold that comes back from an order', async () => {
  const a = await hero('Debtora');
  const o = await post(a, 40, 50);
  await sql(`insert into public.bank_accounts (owner_id, gold, loan, loan_rate, loan_days, loan_at, loan_due, loan_paid, late, credit) values ($1, 0, 5000, 0.1, 7, now() - interval '9 days', now() - interval '2 days', 0, 5000, 0)
    on conflict (owner_id) do update set loan = 5000, late = 5000, loan_paid = 0, loan_rate = 0.1, loan_days = 7, loan_at = excluded.loan_at, loan_due = excluded.loan_due`, [a.heroId]);
  const before = await gold(a);
  await sql(`select public.want_close($1, 'expired')`, [o.id]);
  const half = await one(`select ceil(2000 * public.ct('bank_late_keep'))::int`);
  assert.equal(await gold(a) - before, 2000 - half);
  assert.deepEqual(await says(a, 2), [`Your order for ${await one(`select name from public.resources where id = $1`, [ORE])} has run out: 0 of 40 came. 2000 gold is back in your purse.`, `The bank keeps ${half} gold of it for your loan.`]);
});
