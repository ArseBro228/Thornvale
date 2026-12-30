// v0.45.1: arrows, bolts and shot can be traded, put up on the auction house and sold to the Junk Dealer.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, GameError, sql } from './helpers.mjs';
import { ammoBundleYield } from '../../src/lib/ammo.ts';

useDb();

const code = (e) => { assert.ok(e instanceof GameError, String(e)); return JSON.parse(e.details ?? '{}').k; };
/** A refused call rolls the whole test back to before it, so the next one still runs. */
async function fails(call, k) {
  await sql('savepoint refused');
  await assert.rejects(call(), (e) => { assert.equal(code(e), k, e.message); return true; });
  await sql('rollback to savepoint refused');
}
const ammo = async (p, id) => Number((await sql(`select coalesce((select qty from public.character_arrows where character_id = $1 and item_id = $2), 0) q`, [p.heroId, id]))[0].q);
const load = (p, id, n) => sql(`select public.arrows_add($1, $2, $3)`, [p.heroId, id, n]);
const gold = async (p) => Number((await p.hero()).gold);
const journal = async (p) => (await sql(`select body from public.adventure_log where character_id = $1 order by id desc limit 3`, [p.heroId])).map((x) => x.body).join(' | ');
const fighting = (p) => sql(`insert into public.battles (character_id, monster_id, monster_name, monster_level, monster_atk, mode, status, hero_hp, hero_max_hp, monster_hp, monster_max_hp, hero)
  values ($1, (select id from public.monsters order by id limit 1), 'x', 1, 1, 'manual', 'active', 10, 10, 10, 10, '{}'::jsonb)`, [p.heroId]);

async function pair(an, bn) {
  const a = await Player.create(an), b = await Player.create(bn);
  await sql(`update public.characters set location = (select location from public.characters where id = $1) where id = $2`, [a.heroId, b.heroId]);
  const t = await a.call('trade_open', { p_char: b.heroId });
  await b.call('trade_answer', { p_trade: t.id, p_yes: true });
  return { a, b, id: t.id };
}
const accept = async (p, id) => p.call('trade_accept', { p_trade: id, p_seen: (await p.call('trade_state')).trade.stamp });

async function inCity(name, kind) {
  const p = await Player.create(name);
  await sql(`update public.characters set gold = 100000, level = 20 where id = $1`, [p.heroId]);
  await p.moveTo('hearthmoor');
  await stand(p, kind);
  return p;
}
const stand = (p, kind) => sql(`update public.characters set action = null,
  city_spot = (select id from public.city_spots where city = 'hearthmoor' and kind = $2 order by id limit 1) where id = $1`, [p.heroId, kind]);

test('ammunition changes hands in the trade window, by the piece', async () => {
  const { a, b, id } = await pair('Fletching', 'Quarrel');
  await load(a, 'arrows_rough', 450);
  await load(b, 'bolts_rough', 100);
  await fails(() => a.call('trade_set_goods', { p_trade: id, p_goods: { 'ammo:arrows_rough': 451 } }), 'e_trade_goods_short');
  await fails(() => a.call('trade_set_goods', { p_trade: id, p_goods: { 'ammo:no_such': 1 } }), 'e_trade_goods_short');
  const mine = await a.call('trade_set_goods', { p_trade: id, p_goods: { 'ammo:arrows_rough': 300 } });
  assert.deepEqual(mine.my_goods.map((g) => [g.key, g.kind, g.qty, g.tier]), [['ammo:arrows_rough', 'ammo', 300, 1]]);
  await b.call('trade_set_goods', { p_trade: id, p_goods: { 'ammo:bolts_rough': 100 } });
  await accept(a, id);
  assert.equal((await accept(b, id)).status, 'done');
  assert.deepEqual([await ammo(a, 'arrows_rough'), await ammo(a, 'bolts_rough'), await ammo(b, 'arrows_rough'), await ammo(b, 'bolts_rough')], [150, 100, 300, 0]);
});

test('nobody is handed more than they can carry, and nobody gives ammunition away in a fight', async () => {
  const { a, b, id } = await pair('Stockpiler', 'Brimful');
  await load(a, 'arrows_rough', 2000);
  await load(b, 'arrows_broadhead', 450);
  await a.call('trade_set_goods', { p_trade: id, p_goods: { 'ammo:arrows_rough': 51 } });
  await accept(b, id);
  await fails(() => accept(a, id), 'e_trade_ammo_full');
  // swapping the same number of the same kind needs no room
  await b.call('trade_set_goods', { p_trade: id, p_goods: { 'ammo:arrows_broadhead': 51 } });
  await fighting(a);
  await accept(b, id);
  await fails(() => accept(a, id), 'e_trade_ammo_fight');
  await sql(`delete from public.battles where character_id = $1`, [a.heroId]);
  assert.equal((await accept(a, id)).status, 'done');
  assert.deepEqual([await ammo(a, 'arrows_broadhead'), await ammo(b, 'arrows_rough'), await ammo(b, 'arrows_broadhead')], [51, 51, 399]);
});

test('the auction house sells ammunition by the hundred', async () => {
  const s = await inCity('Bowyer', 'auction'), b = await inCity('Marksman', 'auction');
  await load(s, 'bolts_broadhead', 950);
  await fails(() => s.call('auction_list_ammo', { p_item: 'bolts_broadhead', p_qty: 10, p_unit_price: 30 }), 'e_dish_not_enough');
  await fails(() => s.call('auction_list_ammo', { p_item: 'ore_1', p_qty: 1, p_unit_price: 30 }), 'e_those_are_not_arrows');
  const lid = await s.call('auction_list_ammo', { p_item: 'bolts_broadhead', p_qty: 9, p_unit_price: 30 });
  assert.equal(await ammo(s, 'bolts_broadhead'), 50);
  assert.match(await journal(s), /You put 900 .* at 30 gold a hundred/);
  const find = async (args) => (await b.call('auction_browse_resources', args)).find((e) => Number(e.id) === Number(lid));
  const seen = await find({ p_kind: 'ammo', p_tier: 2 });
  assert.deepEqual([seen.kind, seen.ammo_id, seen.qty, seen.unit_price, seen.tier], ['ammo', 'bolts_broadhead', 9, 30, 2]);
  assert.ok(await find({ p_search: seen.name, p_sort: 'tier' }));
  assert.equal(await find({ p_kind: 'ore' }), undefined);
  assert.equal(await find({ p_kind: 'ammo', p_tier: 1 }), undefined);

  // a hero with no pouch carries 500: the last hundred may go over, no more than that
  await load(b, 'bolts_rough', 150);
  await fails(() => b.call('auction_buy_resource', { p_listing: lid, p_qty: 5 }), 'e_ammo_room_lots');
  const g0 = await gold(s), b0 = await gold(b);
  await b.call('auction_buy_resource', { p_listing: lid, p_qty: 4 });
  assert.equal(await ammo(b, 'bolts_broadhead'), 400);
  assert.equal(await gold(b), b0 - 120);
  assert.equal(await gold(s), g0 + 120 - Math.ceil(120 * 0.05));
  assert.match(await journal(b), /You bought 400 /);
  assert.match(await journal(s), /bought 400 /);
  await fails(() => b.call('auction_buy_resource', { p_listing: lid, p_qty: 1 }), 'e_bolts_full');

  // taken back while there is room at all, the whole rest of it
  await load(s, 'bolts_rough', 450);
  await fails(() => s.call('auction_cancel_resource', { p_listing: lid }), 'e_bolts_full');
  await sql(`delete from public.character_arrows where character_id = $1 and item_id = 'bolts_rough'`, [s.heroId]);
  await s.call('auction_cancel_resource', { p_listing: lid });
  assert.equal(await ammo(s, 'bolts_broadhead'), 550);
});

test('the Junk Dealer buys ammunition for a sixth of the Fletcher\'s price, rounded down over the sale', async () => {
  const p = await inCity('Ragpicker', 'junk');
  const [t] = await sql(`select t.value, t.ammo, s.price from public.item_templates t join public.shop_stock s on s.item_id = t.id and s.npc = 'fletcher' where t.id = 'arrows_broadhead'`);
  assert.deepEqual([t.value, t.ammo, t.price], [25, 400, 75]);
  await load(p, 'arrows_broadhead', 400);
  await load(p, 'arrows_rough', 400);
  const g0 = await gold(p);
  // one arrow is worth no whole coin, however often it is sold
  for (let i = 0; i < 3; i++) await p.call('junk_sell_bulk', { p_ammo: { arrows_broadhead: 1 } });
  assert.equal(await gold(p), g0);
  const r = await p.call('junk_sell_bulk', { p_ammo: { arrows_broadhead: 397, arrows_rough: 400 } });
  assert.deepEqual([r.ammo, r.gold, r.items], [797, Math.floor((397 * 25) / 800 + 3), 0]);
  assert.equal(await gold(p), g0 + r.gold);
  assert.ok(r.gold < (75 + 18) / 5);   // two bundles at the Fletcher cost 93
  assert.match(await journal(p), /Sold ammunition to the Junk Dealer: 797 for 15 gold/);
  await fails(() => p.call('junk_sell_bulk', { p_ammo: { arrows_rough: 1 } }), 'e_dish_not_enough');

  // with other things in one sale
  await load(p, 'arrows_broadhead', 400);
  await sql(`select public.res_add($1::uuid, 'ore_1', 5)`, [p.heroId]);
  const [{ value }] = await sql(`select value from public.resources where id = 'ore_1'`);
  const both = await p.call('junk_sell_bulk', { p_res: { ore_1: 5 }, p_ammo: { arrows_broadhead: 400 } });
  assert.deepEqual([both.materials, both.ammo, both.gold], [5, 400, 5 * value + 12]);

  await load(p, 'arrows_broadhead', 400);
  await fighting(p);
  await fails(() => p.call('junk_sell_bulk', { p_ammo: { arrows_broadhead: 400 } }), 'e_finish_fight_first');
});

test('taken apart by the bundle, ammunition gives back a few logs or ore and never its materials one for one', async () => {
  const p = await Player.create('Fletch');
  await load(p, 'arrows_rough', 900);
  await load(p, 'shot_vael', 400);
  await fails(() => p.call('ammo_dismantle', { p_item: 'arrows_rough', p_bundles: 3 }), 'e_dish_not_enough');
  await fails(() => p.call('ammo_dismantle', { p_item: 'arrows_rough', p_bundles: 0 }), 'e_dish_not_enough');
  assert.deepEqual(await p.call('ammo_dismantle', { p_item: 'arrows_rough', p_bundles: 2 }), { wood_1: 2 });
  assert.equal(await ammo(p, 'arrows_rough'), 100);
  assert.deepEqual(await p.call('ammo_dismantle', { p_item: 'shot_vael', p_bundles: 1 }), { ore_15: 9 });
  await fighting(p);
  await fails(() => p.call('ammo_dismantle', { p_item: 'arrows_rough', p_bundles: 1 }), 'e_finish_fight_first');
  // What the screen promises is what the server gives.
  const recipes = await sql('select id, out_id, out_qty, inputs from public.recipes where out_id in (select id from public.item_templates where slot = \'arrows\')');
  const resources = Object.fromEntries((await sql('select id, value from public.resources')).map((r) => [r.id, r]));
  const rows = await sql("select id, public.ammo_yield(t, 1) as y from public.item_templates t where slot = 'arrows'");
  assert.ok(rows.length >= 57);
  for (const r of rows) {
    const c = ammoBundleYield(r.id, recipes, resources);
    assert.deepEqual(r.y, { [c.id]: c.qty }, r.id);
  }
});
