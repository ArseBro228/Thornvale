// v0.39.6: Steady Hands (0304). What leaves a bag leaves it once, a trade closes on the offer both have seen, and nothing gets
// lost on the way. What two connections do to each other is in steady_queue.test.mjs.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { useDb, db, Player, sql } from './helpers.mjs';

useDb();

const one = async (t, p = []) => Object.values((await sql(t, p))[0] ?? {})[0];
const code = (k) => (e) => { assert.equal(JSON.parse(e.details ?? '{}').k, k, e.message); return true; };
const at = async (p, kind, city = 'hearthmoor') => {
  await sql('update public.characters set location = $2 where id = $1', [p.heroId, city]);
  await sql(`update public.characters set city_spot = (select id from public.city_spots where kind = $2 and city = $3 order by id limit 1), action = null, walk_to = null where id = $1`, [p.heroId, kind, city]);
};
const gold = async (p) => Number(await one('select gold from public.characters where id = $1', [p.heroId]));
const item = (p, extra = {}) => one(`insert into public.inventory (character_id, item_id, rarity, bonus) values ($1, 'shop_heavy_chest_5', 'rare', $2) returning id`, [p.heroId, extra.bonus ?? {}]);
async function runed(p) {
  const i = await item(p), kind = await one('select id from public.rune_kinds order by id limit 1');
  const r = await one('insert into public.character_runes (character_id, kind, rank) values ($1, $2, 3) returning id', [p.heroId, kind]);
  await at(p, 'smith');
  await p.call('rune_socket', { p_rune: r, p_inv: i });
  assert.notDeepEqual(await one('select rune_bonus from public.inventory where id = $1', [i]), {});
  return { i, r };
}
async function pair(gold = 1000) {
  const a = await Player.create('Ana'), b = await Player.create('Bob');
  await sql('update public.characters set gold = $2, level = 40 where id = any($1)', [[a.heroId, b.heroId], gold]);
  const t = (await a.call('trade_open', { p_char: b.heroId })).id;
  await b.call('trade_answer', { p_trade: t, p_yes: true });
  return { a, b, t };
}
const stamp = async (p) => (await p.call('trade_state')).trade.stamp;
const long = (t) => sql(`update public.trades set a_moved = now() - interval '9 seconds', b_moved = now() - interval '9 seconds' where id = $1`, [t]);

test('whatever pays for a piece takes it with inv_take(), and starts with the locked hero', async () => {
  // Pieces that were made a moment ago in the same call, and the keepers' own tools.
  const own = ['inv_take', 'admin_take_item', 'auto_ff_wins', 'craft_untaxed', 'ground_leave', 'lab_setup_one'];
  const rest = await sql(`select proname from pg_proc where pronamespace = 'public'::regnamespace and prokind = 'f' and prosrc ~* 'delete\\s+from\\s+(public\\.)?inventory\\y' and proname <> all($1) order by 1`, [own]);
  assert.deepEqual(rest.map((r) => r.proname), [], 'use public.inv_take()');
  const back = await sql(`select proname from pg_proc where pronamespace = 'public'::regnamespace and prokind = 'f' and prosrc ~* 'insert\\s+into\\s+(public\\.)?inventory\\y[^;]*(select r\\.\\*|\\)\\.\\*)' order by 1`);
  assert.deepEqual(back.map((r) => r.proname), [], 'use public.inv_restore()');
  const heroes = await sql(`select proname from pg_proc where pronamespace = 'public'::regnamespace and prokind = 'f' and prosrc ~ 'inv_take\\(' and proname not in ('inv_take', 'dismantle_core')
      and prosrc !~ '(my_hero|city_require|craft_require|home_require|court_require|bank_hero|heroes_lock)\\(|from public\\.characters where id = c\\.id for (no key )?update' order by 1`);
  assert.deepEqual(heroes.map((r) => r.proname), [], 'lock the hero first');
  for (const f of ['inv_take(uuid, bigint[], boolean)', 'inv_restore(jsonb, uuid)', 'my_hero()', 'heroes_lock(uuid[])', 'trade_touch(public.trades)', 'res_back(uuid, text, int)', 'trade_stock_hold(text, text)', 'junk_bid_hero(bigint, int)', 'belt_room(uuid, text)']) {
    assert.equal(await one(`select has_function_privilege('authenticated', 'public.' || $1, 'execute') or has_function_privilege('anon', 'public.' || $1, 'execute')`, [f]), false, f);
  }
  assert.equal(await one(`select has_table_privilege('authenticated', 'public.eco_repairs', 'select')`), false);
});

test('inv_take takes all of the pieces or none', async () => {
  const a = await Player.create('Ana');
  const [i, j] = [await item(a), await item(a)];
  await sql('update public.inventory set locked = true where id = $1', [j]);
  await sql('savepoint s');
  await assert.rejects(sql('select public.inv_take($1, $2)', [a.heroId, [i, j]]), /has changed/);
  await db.query('rollback to savepoint s');
  assert.equal(Number(await one('select count(*) from public.inventory where id = any($1)', [[i, j]])), 2);
  await sql('select public.inv_take($1, $2, true)', [a.heroId, [i, j]]);
  assert.equal(Number(await one('select count(*) from public.inventory where id = any($1)', [[i, j]])), 0);
});

test('a stored piece comes back from every place, also after the bag got a new column', async () => {
  const a = await Player.create('Ana'), b = await Player.create('Bob');
  await sql('update public.characters set gold = 100000, level = 40 where id = any($1)', [[a.heroId, b.heroId]]);
  await at(a, 'auction');
  const mine = await item(a, { bonus: { str: 3 } }), sold = await item(a, { bonus: { str: 4 } }), sent = await item(a, { bonus: { str: 5 } }), left = await item(a, { bonus: { str: 6 } });
  const l1 = await a.call('auction_list', { p_inventory_id: mine, p_price: 10 });
  const l2 = await a.call('auction_list', { p_inventory_id: sold, p_price: 10 });
  await a.call('mail_send', { p_to: 'Bob', p_subject: 'x', p_body: '', p_post: 'hearthmoor', p_items: [sent] });
  await a.call('drop_item', { p_inv: left });
  await sql(`alter table public.inventory add column test_new int not null default 7`);
  await sql(`update public.mail set arrives_at = now() - interval '1 minute' where to_id = $1`, [b.heroId]);
  await a.call('auction_cancel', { p_listing: l1 });
  await a.call('pick_up', { p_id: left });
  await at(b, 'auction');
  await b.call('auction_buy', { p_listing: l2 });
  await b.call('mail_collect', { p_id: await one('select id from public.mail where to_id = $1', [b.heroId]) });
  const rows = await sql('select id::int, character_id, bonus, test_new from public.inventory where id = any($1) order by id', [[mine, sold, sent, left]]);
  assert.deepEqual(rows, [[mine, a, 3], [sold, b, 4], [sent, b, 5], [left, a, 6]].map(([id, p, str]) => ({ id: Number(id), character_id: p.heroId, bonus: { str }, test_new: 7 })));
});

test('a piece with runes inside is not for sale and not for trade', async () => {
  const { a, b, t } = await pair();
  const { i, r } = await runed(a);
  await at(a, 'auction');
  await assert.rejects(a.call('auction_list', { p_inventory_id: i, p_price: 10 }), code('e_item_has_runes'));
  await assert.rejects(a.call('trade_set', { p_trade: t, p_items: [i], p_gold: 0 }), code('e_trade_bad_items'));
  await at(a, 'smith');
  await a.call('rune_unsocket', { p_rune: r });
  await at(b, 'smith');
  await a.call('trade_set', { p_trade: t, p_items: [i], p_gold: 0 });
  // The rune goes in after the offer: the offer has changed, and the trade does not close.
  await b.call('trade_accept', { p_trade: t, p_seen: await stamp(b) });
  await a.call('rune_socket', { p_rune: r, p_inv: i });
  const x = await a.call('trade_accept', { p_trade: t, p_seen: await stamp(a) });
  assert.equal(x.status, 'open');
  assert.equal(x.their_ok, false, 'the other side has to look again');
  const y = await b.call('trade_accept', { p_trade: t, p_seen: await stamp(b) });
  assert.equal(y.status, 'open');
  assert.equal(JSON.parse(y.refused.details).k, 'e_item_changed_worn_locked');
  assert.equal(await one('select character_id from public.inventory where id = $1', [i]), a.heroId);
});

test('accept counts for the offer on the player\'s screen', async () => {
  const { a, b, t } = await pair();
  const i = await item(a);
  await a.call('trade_set', { p_trade: t, p_items: [i], p_gold: 0 });
  const old = (await b.call('trade_set', { p_trade: t, p_items: [], p_gold: 500 })).stamp;
  assert.equal(await stamp(a), old, 'both see the same stamp');
  assert.equal((await a.call('trade_set', { p_trade: t, p_items: [i], p_gold: 0 })).stamp, old, 'the same offer again is the same offer');
  await a.call('trade_set', { p_trade: t, p_items: [], p_gold: 1 });
  const r = await b.call('trade_accept', { p_trade: t, p_seen: old });
  assert.equal(JSON.parse(r.refused.details).k, 'e_trade_changed');
  assert.equal(r.my_ok, false);
  assert.notEqual(r.stamp, old);
  // The answer brings the offer as it is now, and that one can be accepted.
  assert.equal((await b.call('trade_accept', { p_trade: t, p_seen: r.stamp })).my_ok, true);
  assert.equal((await a.call('trade_accept', { p_trade: t, p_seen: r.stamp })).status, 'done');
  assert.deepEqual([await gold(a), await gold(b)], [1499, 501]);
});

test('a window from before the update: accept counts once the other side\'s offer has been still for a few seconds', async () => {
  const { a, b, t } = await pair();
  await a.call('trade_set', { p_trade: t, p_items: [await item(a)], p_gold: 0 });
  await b.call('trade_set', { p_trade: t, p_items: [], p_gold: 500 });
  await assert.rejects(b.call('trade_accept', { p_trade: t }), code('e_trade_changed'));
  await long(t);
  await b.call('trade_accept', { p_trade: t });
  assert.equal((await a.call('trade_accept', { p_trade: t })).status, 'done');
});

test('a piece that changes while it lies on the table clears both accepts', async () => {
  const { a, b, t } = await pair();
  const i = await item(a, { bonus: { str: 9 } });
  await a.call('trade_set', { p_trade: t, p_items: [i], p_gold: 0 });
  await b.call('trade_accept', { p_trade: t, p_seen: await stamp(b) });
  assert.equal((await a.call('trade_state')).trade.their_ok, true);
  await sql(`update public.inventory set bonus = '{"str": 1}' where id = $1`, [i]);
  const r = await a.call('trade_accept', { p_trade: t, p_seen: await stamp(a) });
  assert.equal(r.status, 'open');
  assert.equal(r.their_ok, false);
  assert.equal(await one('select character_id from public.inventory where id = $1', [i]), a.heroId);
});

async function guild() {
  const a = await Player.create('Ana'), b = await Player.create('Bob');
  await sql(`update public.characters set gold = 1000000, level = 40, side = (select id from public.sides where kind = 'kingdom' order by id limit 1) where id = any($1)`, [[a.heroId, b.heroId]]);
  await at(a, 'guild');
  const id = await a.call('guild_found', { p_name: 'Steady Test', p_tag: 'STT' });
  await sql(`insert into public.guild_members (character_id, guild_id, rank) values ($1, $2, 'member')`, [b.heroId, id]);
  await at(a, 'gate'); await at(b, 'gate');
  return { a, b, id };
}

test('a guild that ends gives back the gold of its open orders', async () => {
  for (const end of ['guild_disband', 'guild_leave']) {
    const { a, b } = await guild();
    const g = [await gold(a), await gold(b)];
    await a.call('order_post', { p_prof: 'alchemy', p_what: 'bandage', p_qty: 10, p_gold: 700 });
    if (end === 'guild_disband') await b.call('order_post', { p_prof: 'alchemy', p_what: 'bandage', p_qty: 10, p_gold: 900 });
    else await b.call('guild_leave');
    await a.call(end);
    assert.deepEqual([await gold(a), await gold(b)], g, end);
    assert.equal(Number(await one(`select count(*) from public.adventure_log where character_id = $1 and body like 'The guild is gone. The 700 gold%'`, [a.heroId])), 1);
    await sql(`delete from public.characters where id = any($1)`, [[a.heroId, b.heroId]]);
  }
});

test('an order for medicine takes what fits the belt and pays for that', async () => {
  const { a, b } = await guild();
  await a.call('order_post', { p_prof: 'alchemy', p_what: 'bandage', p_qty: 20, p_gold: 2000 });
  const id = await one('select id from public.guild_orders where poster = $1', [a.heroId]);
  const cap = Number(await one('select carry from public.belt_stats($1)', [a.heroId]));
  await sql(`insert into public.character_consumables (character_id, consumable_id, qty) values ($1, 'bandage', $2), ($3, 'bandage', 20) on conflict (character_id, consumable_id) do update set qty = excluded.qty`, [a.heroId, cap - 5, b.heroId]);
  await sql(`insert into public.character_charter_nodes (character_id, node_id, rank) select $1, id, 1 from public.charter_nodes where effect = 'orders' and prof = 'alchemy'`, [b.heroId]);
  const g = await gold(b);
  await b.call('order_fill', { p_id: id, p_qty: 20 });
  assert.equal(await one(`select qty from public.character_consumables where character_id = $1 and consumable_id = 'bandage'`, [b.heroId]), 15);
  assert.equal(await one(`select qty from public.character_consumables where character_id = $1 and consumable_id = 'bandage'`, [a.heroId]), cap);
  const paid = await gold(b) - g;
  assert.ok(paid > 0 && paid <= 500, `${paid} for 5 of 20`);
  await assert.rejects(b.call('order_fill', { p_id: id, p_qty: 5 }), code('e_order_belt_full'));
});

test('what does not fit the belt after a Junk Dealer auction waits for room', async () => {
  const a = await Player.create('Ana');
  const cap = Number(await one('select carry from public.belt_stats($1)', [a.heroId]));
  await sql(`insert into public.character_consumables (character_id, consumable_id, qty) values ($1, 'bandage', $2) on conflict (character_id, consumable_id) do update set qty = excluded.qty`, [a.heroId, cap - 4]);
  await sql(`insert into public.junk_stock (city, hour, slot, kind, ref, qty, price, bid, bidder, ends_at) values ('hearthmoor', 1, 99, 'consumable', 'bandage', 10, 5, 500, $1, now() - interval '1 minute')`, [a.heroId]);
  const g = await gold(a);
  await sql('select public.junk_settle()');
  assert.equal(await one(`select qty from public.character_consumables where character_id = $1 and consumable_id = 'bandage'`, [a.heroId]), cap);
  assert.equal(await gold(a), g, 'no gold back: the rest is still theirs');
  assert.equal(await one(`select qty from public.pending_goods where character_id = $1 and ref = 'bandage'`, [a.heroId]), 6);
  assert.equal(Number(await one(`select count(*) from public.adventure_log where character_id = $1 and body like 'You had room for 4 of 10.%waits%'`, [a.heroId])), 1);
});

test('a ship is broken up only when its materials fit into the bag', async () => {
  const a = await Player.create('Ana');
  await sql('update public.characters set level = 60, gold = 1000000 where id = $1', [a.heroId]);
  await at(a, 'shipyard', 'bannerhaven');
  const parts = Object.fromEntries((await sql(`select distinct on (part) part, id from public.ship_natures where part in ('plank', 'ingot', 'leather', 'cutgem', 'herb') order by part, id`)).map((x) => [x.part, x.id]));
  const ship = await one(`insert into public.ships (owner_id, name, hull, build, parts, state, city, need, hp, hp_at)
    values ($1, 'Steady', 'frigate', (select id from public.ship_builds order by id limit 1), $2, 'docked', 'bannerhaven', '{}', 100, now()) returning id`, [a.heroId, parts]);
  const cap = Number(await one('select public.res_cap($1)', [a.heroId]));
  await sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, 'ore_1', $2)`, [a.heroId, cap]);
  await assert.rejects(a.call('ship_break', { p_ship: ship }), code('e_mail_res_full'));
  assert.equal(Number(await one('select count(*) from public.ships where id = $1', [ship])), 1);
  await sql(`delete from public.character_resources where character_id = $1`, [a.heroId]);
  await a.call('ship_break', { p_ship: ship });
  assert.equal(Number(await one('select count(*) from public.ships where id = $1', [ship])), 0);
  assert.ok(Number(await one('select public.res_used($1)', [a.heroId])) > 0);
});

test('points never go below none, and empty numbers get a plain answer', async () => {
  const a = await Player.create('Ana');
  await sql('update public.characters set stat_points = 3 where id = $1', [a.heroId]);
  await assert.rejects(a.call('allocate_stat', { p_stat: 'str', p_amount: 4 }), code('e_not_enough_stat_points'));
  await assert.rejects(a.call('allocate_stat', { p_stat: 'str', p_amount: null }), code('e_not_enough_stat_points'));
  await a.call('allocate_stat', { p_stat: 'str', p_amount: 3 });
  await sql('savepoint s');
  await assert.rejects(sql('update public.characters set stat_points = -1 where id = $1', [a.heroId]), /characters_stat_points_ok/);
  await db.query('rollback to savepoint s');
});

test('the seller\'s purse has the same ceiling at the auction as everywhere', async () => {
  const a = await Player.create('Ana'), b = await Player.create('Bob');
  await sql('update public.characters set gold = 2147483600, level = 40 where id = $1', [a.heroId]);
  await sql('update public.characters set gold = 100000, level = 40 where id = $1', [b.heroId]);
  await at(a, 'auction'); await at(b, 'auction');
  const l = await a.call('auction_list', { p_inventory_id: await item(a), p_price: 5000 });
  await b.call('auction_buy', { p_listing: l });
  assert.equal(await gold(a), 2147483647);
});

test('the repair brings runes home, clears stats without a rune and forgives missing points, once', async () => {
  const a = await Player.create('Ana'), b = await Player.create('Bob');
  const { i, r } = await runed(a);
  await sql('update public.inventory set character_id = $2 where id = $1', [i, b.heroId]);
  const l = await one(`insert into public.auction_listings (seller_id, seller_name, item, item_id, name, slot, rarity, min_level, price, expires_at) values ($1, 'Ana', $2, 'shop_heavy_chest_5', 'Test', 'chest', 'rare', 1, 10, now() + interval '1 day') returning id`,
    [a.heroId, { id: 999999999, item_id: 'shop_heavy_chest_5', bonus: { str: 10, vit: 2 }, rune_bonus: { str: 4, vit: 2 } }]);
  await sql('alter table public.characters drop constraint characters_stat_points_ok');
  await sql('update public.characters set stat_points = -6 where id = $1', [a.heroId]);
  const file = readFileSync(new URL('../../supabase/migrations/0304_steady_hands.sql', import.meta.url), 'utf8');
  const from = file.indexOf('do $$', file.indexOf('5. one-time repair'));
  const repair = file.slice(from, file.indexOf('end $$;', from) + 7);
  await sql(repair);
  assert.equal(await one('select socketed_in from public.character_runes where id = $1', [r]), null);
  assert.deepEqual(await one('select rune_bonus from public.inventory where id = $1', [i]), {});
  assert.deepEqual(await one('select item from public.auction_listings where id = $1', [l]), { id: 999999999, item_id: 'shop_heavy_chest_5', bonus: { str: 6 }, rune_bonus: {} });
  assert.equal(await one('select stat_points from public.characters where id = $1', [a.heroId]), 0);
  const n = Number(await one('select count(*) from public.eco_repairs'));
  assert.equal(n, 4);
  await sql(repair);
  assert.equal(Number(await one('select count(*) from public.eco_repairs')), n, 'a second run finds nothing to do');
});
