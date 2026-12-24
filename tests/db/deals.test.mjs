// v0.40.0: gold and things that change hands: the Junk Dealer's auction, taking a listing back, a called-off trade,
// the smith, a piece dropped on the ground, a duel nobody wants.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const one = async (q, a = []) => (await sql(q, a))[0];
async function hero(name, kind, { gold = 1_000_000 } = {}) {
  const p = await Player.create(name);
  await sql(`update public.characters set level = 20, gold = $2, side = 'sunreach', class = 'warden', action = null,
               city_spot = coalesce((select id from public.city_spots where city = 'hearthmoor' and kind = $3 order by id limit 1), city_spot) where id = $1`, [p.heroId, gold, kind ?? null]);
  return p;
}
const gold = async (p) => Number((await p.hero()).gold);
const item = async (p, id = 'pale_cleaver') => (await one(`insert into public.inventory (character_id, item_id) values ($1, $2) returning id`, [p.heroId, id])).id;
const holder = async (id) => (await one(`select max(character_id::text) c from public.inventory where id = $1`, [id])).c;

test('Junk Dealer: a bid is paid at once, and whoever is outbid gets every coin back', async () => {
  const [a, b] = [await hero('Bidderone', 'junk'), await hero('Biddertwo', 'junk')];
  const lot = (await a.call('junk_state')).stock.find((s) => s.kind === 'consumable');
  const at = { p_hour: lot.hour, p_slot: lot.slot };
  const [a0, b0] = [await gold(a), await gold(b)];
  for (const n of [lot.min_bid - 1, 0, -5, null]) await assert.rejects(a.call('junk_bid', { ...at, p_amount: n }), /at least/, `a bid of ${n}`);
  await a.call('junk_bid', { ...at, p_amount: lot.min_bid });
  assert.equal(await gold(a), a0 - lot.min_bid);
  await assert.rejects(a.call('junk_bid', { ...at, p_amount: lot.min_bid * 3 }), /already hold/);

  const mine = (await b.call('junk_state')).stock.find((s) => s.slot === lot.slot);
  assert.ok(mine.min_bid > lot.min_bid && mine.top === 'Bidderone' && !mine.mine);
  await assert.rejects(b.call('junk_bid', { ...at, p_amount: lot.min_bid }), /at least/);
  await b.call('junk_bid', { ...at, p_amount: mine.min_bid + 7 });
  assert.deepEqual([await gold(a), await gold(b)], [a0, b0 - mine.min_bid - 7], 'the first bidder has all of it back, the second paid their own bid');

  // The hammer falls: the winner gets the lot once, the other keeps the gold.
  await sql(`update public.junk_stock set ends_at = now() - interval '1 second' where city = 'hearthmoor' and hour = $1 and slot = $2`, [lot.hour, lot.slot]);
  await assert.rejects(a.call('junk_bid', { ...at, p_amount: 100000 }), /gone|sold/);
  await b.call('junk_state');
  await b.call('junk_state');
  const won = await one(`select qty from public.character_consumables where character_id = $1 and consumable_id = $2`, [b.heroId, lot.ref]);
  assert.equal(won.qty, lot.qty);
  assert.deepEqual([await gold(a), await gold(b)], [a0, b0 - mine.min_bid - 7]);
});

test('Junk Dealer: no bid without the gold, and none from far away', async () => {
  const poor = await hero('Bidpoor', 'junk', { gold: 0 });
  const lot = (await poor.call('junk_state')).stock[0];
  const bid = { p_hour: lot.hour, p_slot: lot.slot, p_amount: lot.min_bid };
  await assert.rejects(poor.call('junk_bid', bid), /only 0 gold/);
  await sql(`update public.characters set gold = 1000000, city_spot = 'hm_gate' where id = $1`, [poor.heroId]);
  await assert.rejects(poor.call('junk_bid', bid), /Junk Dealer/);
  assert.equal(await gold(poor), 1000000);
});

test('auction: the seller takes a listing back once, nobody else can, and a sold one stays sold', async () => {
  const [a, b] = [await hero('Sellerone', 'auction'), await hero('Buyerone', 'auction')];
  const inv = await item(a);
  const id = await a.call('auction_list', { p_inventory_id: inv, p_price: 1000 });
  assert.equal(await holder(inv), null, 'a listed piece is out of the bag');
  await assert.rejects(b.call('auction_cancel', { p_listing: id }), /closed/);
  await a.call('auction_cancel', { p_listing: id });
  assert.equal((await one(`select count(*)::int n from public.inventory where character_id = $1 and item_id = 'pale_cleaver'`, [a.heroId])).n, 1);
  await assert.rejects(a.call('auction_cancel', { p_listing: id }), /closed/);
  await assert.rejects(b.call('auction_buy', { p_listing: id }));

  const again = (await one(`select id from public.inventory where character_id = $1 and item_id = 'pale_cleaver'`, [a.heroId])).id;
  const sold = await a.call('auction_list', { p_inventory_id: again, p_price: 1000 });
  await b.call('auction_buy', { p_listing: sold });
  await assert.rejects(a.call('auction_cancel', { p_listing: sold }), /closed/);
  assert.equal((await one(`select count(*)::int n from public.inventory where character_id = any($1) and item_id = 'pale_cleaver'`, [[a.heroId, b.heroId]])).n, 1, 'one piece all along');
});

test('trade: either side calls it off, a stranger cannot, and everybody keeps what they had', async () => {
  const [a, b, c] = [await hero('Tradeone'), await hero('Tradetwo'), await hero('Tradethree')];
  const inv = await item(a);
  const g0 = [await gold(a), await gold(b)];
  for (const quitter of [a, b]) {
    const t = await a.call('trade_open', { p_char: b.heroId });
    await b.call('trade_open', { p_char: a.heroId });
    await a.call('trade_set', { p_trade: t.id, p_items: [inv], p_gold: 500 });
    const status = async () => (await one('select status from public.trades where id = $1', [t.id])).status;
    await c.call('trade_cancel', { p_trade: t.id });
    assert.equal(await status(), 'open');
    await quitter.call('trade_cancel', { p_trade: t.id });
    assert.equal(await status(), 'cancelled');
    await assert.rejects(a.call('trade_set', { p_trade: t.id, p_items: [inv], p_gold: 1 }));
    assert.equal(await holder(inv), a.heroId);
    assert.deepEqual([await gold(a), await gold(b)], g0);
  }
});

test('smith: an upgrade takes its price, raises one piece by one, and needs the smith, the gold and your own piece', async () => {
  const [a, b] = [await hero('Smithone', 'smith'), await hero('Smithtwo', 'smith')];
  const inv = await item(a);
  const state = () => one('select upgrade, quality_mult::float q from public.inventory where id = $1', [inv]);
  const was = await state();
  const { cost } = await one(`select public.upgrade_cost(i, t)::int cost from public.inventory i join public.item_templates t on t.id = i.item_id where i.id = $1`, [inv]);
  assert.ok(cost > 0);
  await assert.rejects(b.call('upgrade_item', { p_inventory_id: inv }), /not found/);
  const g0 = await gold(a);
  assert.equal(await a.call('upgrade_item', { p_inventory_id: inv }), was.upgrade + 1);
  assert.equal(await gold(a), g0 - cost);
  const now = await state();
  assert.ok(now.upgrade === was.upgrade + 1 && now.q > was.q);
  await sql(`update public.characters set gold = 0 where id = $1`, [a.heroId]);
  await assert.rejects(a.call('upgrade_item', { p_inventory_id: inv }), /costs/);
  await sql(`update public.characters set gold = 1000000, city_spot = 'hm_gate' where id = $1`, [a.heroId]);
  await assert.rejects(a.call('upgrade_item', { p_inventory_id: inv }), /Enhancement Center/);
  assert.deepEqual(await state(), now);
});

test('a dropped piece lies on the ground, once; nobody drops what is not theirs', async () => {
  const [a, b] = [await hero('Dropone'), await hero('Droptwo')];
  const inv = await item(a);
  await assert.rejects(b.call('drop_item', { p_inv: inv }), /not in your bag/);
  await a.call('drop_item', { p_inv: inv });
  await assert.rejects(a.call('drop_item', { p_inv: inv }), /not in your bag/);
  assert.equal((await one('select count(*)::int n from public.ground_items where id = $1', [inv])).n, 1);
  assert.equal(await holder(inv), null);
});

test('a challenge is declined by the one it was sent to and withdrawn by the one who sent it', async () => {
  const [a, b, c] = [await hero('Duelone'), await hero('Dueltwo'), await hero('Duelthree')];
  const status = async (id) => (await one('select status from public.pvp_fights where id = $1', [id])).status;
  const send = async () => (await one(`insert into public.pvp_fights (location, challenger, target, side_a, side_b, kind) values ('hearthmoor', $1, $2, array[$1::uuid], array[$2::uuid], 'duel') returning id`, [a.heroId, b.heroId])).id;
  const first = await send();
  for (const p of [a, c]) { await p.call('pvp_decline', { p_id: first }); assert.equal(await status(first), 'pending'); }
  for (const p of [b, c]) { await p.call('pvp_cancel', { p_id: first }); assert.equal(await status(first), 'pending'); }
  await b.call('pvp_decline', { p_id: first });
  assert.equal(await status(first), 'declined');
  await a.call('pvp_cancel', { p_id: first });
  assert.equal(await status(first), 'declined', 'an answered challenge stays answered');
  const second = await send();
  await a.call('pvp_cancel', { p_id: second });
  assert.equal(await status(second), 'cancelled');
});

test('selling: worn and locked pieces stay, everything else is paid for once', async () => {
  const [a, b] = [await hero('Vendorone', 'junk', { gold: 0 }), await hero('Vendortwo', 'junk', { gold: 0 })];
  const [plain, locked, worn, other] = [await item(a), await item(a), await item(a), await item(b)];
  await assert.rejects(b.call('lock_item', { p_inventory_id: locked, p_locked: true }), /not found/);
  await a.call('lock_item', { p_inventory_id: locked, p_locked: true });
  await sql('update public.inventory set equipped = true where id = $1', [worn]);
  const { pay } = await one('select public.junk_pay(i, t)::int pay from public.inventory i join public.item_templates t on t.id = i.item_id where i.id = $1', [plain]);
  const all = [plain, plain, locked, worn, other];
  assert.deepEqual(await a.call('sell_items', { p_ids: all }), { count: 1, gold: pay });
  assert.equal(await gold(a), pay);
  await assert.rejects(a.call('sell_items', { p_ids: all }), /Nothing to sell/);
  await assert.rejects(a.call('junk_sell_bulk', { p_items: all }), /Nothing to sell/);
  assert.deepEqual([await holder(locked), await holder(worn), await holder(other)], [a.heroId, a.heroId, b.heroId]);

  await sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, 'ore_1', 10)`, [a.heroId]);
  const { value } = await one(`select value from public.resources where id = 'ore_1'`);
  const g0 = await gold(a);
  assert.equal(Number(await a.call('sell_resource', { p_res: 'ore_1', p_qty: 4 })), 4 * value);
  await assert.rejects(a.call('sell_resource', { p_res: 'ore_1', p_qty: 7 }));
  assert.equal((await a.call('junk_sell_bulk', { p_res: { ore_1: 6 } })).gold, 6 * value);
  await assert.rejects(a.call('junk_sell_bulk', { p_res: { ore_1: 1 } }));
  await assert.rejects(a.call('junk_sell_bulk', { p_res: { ore_1: -5 } }), /Nothing to sell/);
  assert.equal(await gold(a), g0 + 10 * value);
});

test('repairs and horses take their price, and nothing happens without the gold', async () => {
  const a = await hero('Payerone', 'smith');
  const inv = await item(a);
  await sql('update public.inventory set durability = 1, max_durability = 100 where id = $1', [inv]);
  const worn = async () => (await one('select durability d from public.inventory where id = $1', [inv])).d;
  await sql('update public.characters set gold = 0 where id = $1', [a.heroId]);
  await assert.rejects(a.call('repair_items', { p_inventory_id: inv }), /costs/);
  assert.equal(await worn(), 1);
  await sql('update public.characters set gold = 1000000 where id = $1', [a.heroId]);
  const cost = await a.call('repair_items', { p_inventory_id: inv });
  assert.ok(cost > 0);
  assert.deepEqual([await gold(a), await worn()], [1000000 - cost, 100]);
  await assert.rejects(a.call('repair_items', { p_inventory_id: inv }), /Nothing to repair/);

  const { id, price } = await one('select id, price from public.mounts where min_level <= 20 order by price limit 1');
  const b = await hero('Riderone', 'stable', { gold: price });
  const horses = async () => (await one('select count(*)::int n from public.inventory where character_id = $1 and item_id = $2', [b.heroId, id])).n;
  await b.call('buy_mount', { p_id: id });
  assert.deepEqual([await gold(b), await horses()], [0, 1]);
  await assert.rejects(b.call('buy_mount', { p_id: id }), /costs/);
  assert.equal(await horses(), 1);
});
