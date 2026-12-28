// What two players do with each other's gold and pieces: the trade window and the auction house.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, GameError, sql } from './helpers.mjs';

useDb();

const one = async (q, a = []) => (await sql(q, a))[0];
const code = (e) => { assert.ok(e instanceof GameError, String(e)); return JSON.parse(e.details ?? '{}').k; };
const fails = (promise, k) => assert.rejects(promise, (e) => { assert.equal(code(e), k, e.message); return true; });
const gold = async (p) => Number((await p.hero()).gold);
const purse = (p, n) => sql(`update public.characters set gold = $2 where id = $1`, [p.heroId, n]);
const item = async (p, id = 'pale_cleaver') => Number((await one(`insert into public.inventory (character_id, item_id) values ($1, $2) returning id`, [p.heroId, id])).id);
const owner = async (inv) => (await one(`select character_id c from public.inventory where id = $1`, [inv]))?.c ?? null;
const ore = async (p) => Number((await one(`select coalesce((select qty from public.character_resources where character_id = $1 and resource_id = 'ore_1'), 0) q`, [p.heroId])).q);
/** Fills the bag up to `room` free places. */
const fill = (p, room) => sql(`insert into public.inventory (character_id, item_id) select $1::uuid, 'pale_cleaver' from generate_series(1, public.bag_capacity($1::uuid) - public.bag_used($1::uuid) - $2::int)`, [p.heroId, room]);
/** The bag never holds more than it can. */
const fits = async (p) => (await one(`select public.bag_used($1) <= public.bag_capacity($1) ok`, [p.heroId])).ok;

// ---- the trade window
async function pair(an, bn, { ga = 1000, gb = 1000 } = {}) {
  const a = await Player.create(an), b = await Player.create(bn);
  await purse(a, ga); await purse(b, gb);
  const t = await a.call('trade_open', { p_char: b.heroId });
  await b.call('trade_answer', { p_trade: t.id, p_yes: true });
  return { a, b, id: t.id };
}
const offer = (p, id, items, g) => p.call('trade_set', { p_trade: id, p_items: items, p_gold: g });
const accept = async (p, id) => p.call('trade_accept', { p_trade: id, p_seen: (await p.call('trade_state')).trade.stamp });
const row = (id) => one(`select a_ok, b_ok, status, a_gold, b_gold, a_goods, b_goods from public.trades where id = $1`, [id]);

test('a trade: both give what they offered, both get what the other offered, and nothing is made or lost', async () => {
  const { a, b, id } = await pair('Gives', 'Takes');
  const x = await item(a), y = await item(b);
  await offer(a, id, [x], 150); await offer(b, id, [y], 40);
  assert.equal((await accept(a, id)).status, 'open');
  assert.equal((await accept(b, id)).status, 'done');
  assert.deepEqual([await owner(x), await owner(y)], [b.heroId, a.heroId]);
  assert.deepEqual([await gold(a), await gold(b)], [1000 - 150 + 40, 1000 - 40 + 150]);
  await assert.rejects(accept(b, id), 'a trade that is over cannot be accepted again');
});

test('an offer of gold is what the hero has: never more, never less than nothing', async () => {
  const { a, b, id } = await pair('Debtor', 'Lender');
  await fails(offer(a, id, [], 1001), 'e_don_t_have_that');
  await fails(offer(a, id, [], -500), 'e_don_t_have_that');
  await fails(offer(b, id, [], -1), 'e_don_t_have_that');
  assert.deepEqual([(await row(id)).a_gold, (await row(id)).b_gold].map(Number), [0, 0]);
  assert.equal(Number((await offer(a, id, [], 1000)).my_gold), 1000);
});

test('worn and locked pieces, and those of others, cannot be offered', async () => {
  const { a, b, id } = await pair('Wearer', 'Watcher');
  const [worn, locked, theirs] = [await item(a), await item(a), await item(b)];
  await sql(`update public.inventory set equipped = true where id = $1`, [worn]);
  await sql(`update public.inventory set locked = true where id = $1`, [locked]);
  for (const x of [worn, locked, theirs]) await fails(offer(a, id, [x], 0), 'e_trade_bad_items');
});

test('whatever changes in an offer, both have to accept again', async () => {
  const { a, b, id } = await pair('Changer', 'Trusting');
  await sql(`select public.res_add($1::uuid, 'ore_1', 20)`, [a.heroId]); await sql(`select public.res_add($1::uuid, 'ore_1', 20)`, [b.heroId]);
  for (const [who, other, change] of [[a, b, (p) => offer(p, id, [], 10)], [b, a, (p) => offer(p, id, [], 20)],
    [a, b, (p) => p.call('trade_set_goods', { p_trade: id, p_goods: { ore_1: 3 } })], [b, a, (p) => p.call('trade_set_goods', { p_trade: id, p_goods: { ore_1: 4 } })]]) {
    await accept(other, id);
    let r = await row(id);
    assert.ok(r.a_ok || r.b_ok, 'one side has accepted');
    await change(who);
    r = await row(id);
    assert.deepEqual([r.a_ok, r.b_ok, r.status], [false, false, 'open'], 'the yes of before does not count for the new offer');
  }
});

test('at the last yes everything is looked at again: the place, the gold, the pieces, the room in the bags', async () => {
  // The two have walked apart.
  let t = await pair('Walker', 'Stayer');
  await offer(t.a, t.id, [], 100); await accept(t.a, t.id);
  await t.a.moveTo('crownwatch');
  await fails(accept(t.b, t.id), 'e_must_stand_in_same');
  assert.deepEqual([await gold(t.a), await gold(t.b)], [1000, 1000]);

  // The gold has been spent.
  t = await pair('Spender', 'Waiter');
  await offer(t.a, t.id, [], 900); await accept(t.a, t.id);
  await purse(t.a, 100);
  await fails(accept(t.b, t.id), 'e_not_enough_gold_on');
  assert.deepEqual([await gold(t.a), await gold(t.b)], [100, 1000]);

  // The piece was put on, or locked, after it was offered.
  for (const [n, set] of [['Dresser', 'equipped = true'], ['Locker', 'locked = true']]) {
    t = await pair(n, `${n}pal`);
    const x = await item(t.a);
    await offer(t.a, t.id, [x], 0); await offer(t.b, t.id, [], 300); await accept(t.a, t.id);
    await sql(`update public.inventory set ${set} where id = $1`, [x]);
    for (const p of [t.b, t.a, t.b]) {   // not even when both say yes again to what they see now
      const r = await accept(p, t.id).catch((e) => ({ refused: e.message }));
      assert.notEqual(r.status, 'done');
    }
    assert.equal(await owner(x), t.a.heroId); assert.equal(await gold(t.b), 1000);
  }

  // No room for what comes.
  for (const full of ['a', 'b']) {
    t = await pair(`Full${full}`, `Giver${full}`);
    const giver = full === 'a' ? t.b : t.a, taker = full === 'a' ? t.a : t.b, x = await item(giver), y = await item(giver);
    await fill(taker, 1);
    await offer(giver, t.id, [x, y], 0); await accept(giver, t.id);
    await fails(accept(taker, t.id), 'e_bag_too_full');
    assert.equal(await owner(x), giver.heroId); assert.ok(await fits(taker));
  }
});

// ---- the auction house
async function seller(name, { level = 20, purse: g = 100000 } = {}) {
  const p = await Player.create(name);
  await sql(`update public.characters set gold = $2, level = $3, location = 'hearthmoor' where id = $1`, [p.heroId, g, level]);
  await sql(`update public.characters set city_spot = (select id from public.city_spots where city = 'hearthmoor' and kind = 'auction' limit 1) where id = $1`, [p.heroId]);
  return p;
}
const list = async (p, price) => { const inv = await item(p); await p.call('auction_list', { p_inventory_id: inv, p_price: price, p_scope: 'global' }); return Number((await one(`select max(id) id from public.auction_listings where seller_id = $1`, [p.heroId])).id); };
const pieces = async (p) => Number((await one(`select count(*) n from public.inventory where character_id = $1 and item_id = 'pale_cleaver'`, [p.heroId])).n);

test('a piece at the auction: the buyer pays the price, the seller gets it less the cut, once', async () => {
  const s = await seller('Auctioner'), b = await seller('Bidder'), late = await seller('Latecomer');
  const id = await list(s, 10000), cut = Number((await one('select public.auction_cut(10000) c')).c);
  assert.ok(cut > 0 && cut < 10000);
  const [gs, gb] = [await gold(s), await gold(b)];
  await fails(s.call('auction_buy', { p_listing: id }), 'e_that_own_listing');
  await b.call('auction_buy', { p_listing: id });
  assert.equal(await gold(b), gb - 10000);
  assert.equal(await gold(s), gs + 10000 - cut);
  assert.deepEqual([await pieces(s), await pieces(b)], [0, 1]);
  for (const p of [late, b]) await fails(p.call('auction_buy', { p_listing: id }), 'e_that_item_no_longer');
  await assert.rejects(s.call('auction_cancel', { p_listing: id }));
  assert.deepEqual([await pieces(s), await pieces(b), await pieces(late)], [0, 1, 0]);
  assert.deepEqual([await gold(s), await gold(late)], [gs + 10000 - cut, 100000]);
});

test('no piece from the auction without the gold or without room in the bag', async () => {
  const s = await seller('Vendor'), poor = await seller('Pauper', { purse: 9999 }), full = await seller('Packed');
  const id = await list(s, 10000);
  await fails(poor.call('auction_buy', { p_listing: id }), 'e_costs_gold');
  await fill(full, 0);
  await fails(full.call('auction_buy', { p_listing: id }), 'e_bag_full');
  assert.equal(await gold(full), 100000); assert.ok(await fits(full));
  await sql(`update public.auction_listings set expires_at = now() - interval '1 second' where id = $1`, [id]);
  await fails((await seller('Tooslow')).call('auction_buy', { p_listing: id }), 'e_that_item_no_longer');
});

test('materials at the auction: never more than there is, paid for what was taken, taken back once', async () => {
  const s = await seller('Miner'), b = await seller('Smelter');
  await sql(`select public.res_add($1::uuid, 'ore_1', 30)`, [s.heroId]);
  await s.call('auction_list_resource', { p_res: 'ore_1', p_qty: 30, p_unit_price: 10, p_scope: 'global' });
  const id = Number((await one(`select max(id) id from public.resource_listings where seller_id = $1`, [s.heroId])).id), left = async () => Number((await one(`select qty from public.resource_listings where id = $1`, [id])).qty);
  assert.equal(await ore(s), 0);
  await fails(b.call('auction_buy_resource', { p_listing: id, p_qty: 31 }), 'e_only_left_in_that');
  for (const n of [0, -5]) await fails(b.call('auction_buy_resource', { p_listing: id, p_qty: n }), 'e_buy_at_least_1');
  await fails(s.call('auction_buy_resource', { p_listing: id, p_qty: 1 }), 'e_that_own_listing');
  const [gs, gb] = [await gold(s), await gold(b)];
  await b.call('auction_buy_resource', { p_listing: id, p_qty: 12 });
  assert.deepEqual([await ore(b), await left()], [12, 18]);
  assert.equal(await gold(b), gb - 120);
  assert.equal(await gold(s), gs + 120 - 6);
  await b.call('auction_buy_resource', { p_listing: id, p_qty: 8 });
  assert.equal(await s.call('auction_cancel_resource', { p_listing: id }), 10);
  assert.equal(await ore(s), 10);
  await fails(s.call('auction_cancel_resource', { p_listing: id }), 'e_that_listing_closed');
  await fails(b.call('auction_buy_resource', { p_listing: id, p_qty: 1 }), 'e_that_listing_no_longer');
  assert.deepEqual([await ore(s), await ore(b)], [10, 20], 'thirty before, thirty after');
});

test('a guild that holds a city takes its auction tax from strangers, not from its own', async () => {
  const [{ id: gid }] = await sql(`insert into public.guilds (name, tag, treasury) values ('Tax Hall', 'TAXH', 0) returning id`);
  await sql(`update public.regions set owner_kind = 'guild', owner_ref = $1 where id = 'sedgemoor'`, [gid]);
  const city = await one(`insert into public.settlements (region, guild_id, type, name, x, y) select r.id, $1, 'city', 'Taxton', r.x + 0.3, r.y from public.regions r where r.id = 'sedgemoor' returning id, zone`, [gid]);
  const zone = city.zone ?? (await one('select zone from public.settlements where id = $1', [city.id])).zone;
  const stash = async () => Number((await one('select stash from public.settlements where id = $1', [city.id])).stash);
  const s = await seller('Stranger'), own = await seller('Citizen');
  await sql(`insert into public.guild_members (guild_id, character_id, rank) values ($1, $2, 'leader')`, [gid, own.heroId]);
  const rate = Number((await one(`select (public.city_policy(s) ->> 'auction_tax')::numeric r from public.settlements s where id = $1`, [city.id])).r);
  assert.ok(rate > 0 && rate < 1, `the auction tax is ${rate}`);
  for (const p of [s, own]) await sql(`update public.characters set location = $2 where id = $1`, [p.heroId, zone]);
  const t0 = await stash(), tax = Math.ceil(1000 * rate), take = async (p) => { const g = await gold(p); await sql(`select public.city_tax($1, 1000, 'auction_tax')`, [p.heroId]); return g - (await gold(p)); };
  assert.equal(await take(s), tax);
  assert.equal(await stash(), t0 + tax, 'what the stranger pays lies in the city');
  assert.equal(await take(own), 0);
  // At the auction house of that city: the price, and the tax on top of it.
  await sql(`insert into public.city_spots (id, city, name, kind, x, y) values ('taxton_auction', $1, 'Auction house', 'auction', 1, 1)`, [zone]);
  for (const [p, extra] of [[s, tax], [own, 0]]) {
    const lot = await list(await seller(`Maker${extra}`), 1000);
    await sql(`update public.characters set city_spot = 'taxton_auction' where id = $1`, [p.heroId]);
    await purse(p, 1000 + extra);
    if (extra) { await purse(p, 999 + extra); await fails(p.call('auction_buy', { p_listing: lot }), 'e_also_owe_gold_in'); assert.equal(await gold(p), 999 + extra); await purse(p, 1000 + extra); }
    const before = await stash();
    await p.call('auction_buy', { p_listing: lot });
    assert.deepEqual([await gold(p), await pieces(p), (await stash()) - before], [0, 1, extra]);
  }
});
