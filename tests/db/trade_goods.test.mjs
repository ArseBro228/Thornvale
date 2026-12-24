// v0.32.7: materials and dishes in the hand-to-hand trade window.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, GameError, sql } from './helpers.mjs';

useDb();

const qty = async (p, id) => Number((await sql(`select coalesce((select qty from public.character_resources where character_id = $1 and resource_id = $2), 0) q`, [p.heroId, id]))[0].q);
const dishes = async (p, id) => Number((await sql(`select coalesce((select qty from public.character_dishes where character_id = $1 and dish_id = $2), 0) q`, [p.heroId, id]))[0].q);

async function pair(an, bn) {
  const a = await Player.create(an), b = await Player.create(bn);
  await sql(`update public.characters set location = (select location from public.characters where id = $1) where id = $2`, [a.heroId, b.heroId]);
  const t = await a.call('trade_open', { p_char: b.heroId });
  await b.call('trade_answer', { p_trade: t.id, p_yes: true });
  return { a, b, id: t.id };
}
/** v0.39.6: accept says which offer the player sees, as the trade window does. */
const accept = async (p, id) => p.call('trade_accept', { p_trade: id, p_seen: (await p.call('trade_state')).trade.stamp });
async function aDish() {
  const [{ id }] = await sql(`insert into public.dishes (sig, name, name_parts, method, drink, tier, strength, main, side, harmony, minutes, ingredients)
    values ('test#trade', 'Trade Stew', '{"adj":"hearty","ing":"Turnip","noun":"stew"}'::jsonb, 'stew', false, 1, 1, 'hearty', 'vigor', 1, 30, '{}'::jsonb) returning id`);
  return id;
}

test('materials and dishes change hands with items and gold when both accept', async () => {
  const { a, b, id } = await pair('Hawker', 'Haggler');
  const dish = await aDish();
  await sql(`select public.res_add($1::uuid, 'ore_1', 20)`, [a.heroId]);
  await sql(`select public.dish_give($1, $2, 3)`, [b.heroId, dish]);
  const t1 = await a.call('trade_set_goods', { p_trade: id, p_goods: { ore_1: 15 } });
  assert.deepEqual(t1.my_goods.map((g) => [g.key, g.qty]), [['ore_1', 15]]);
  await b.call('trade_set_goods', { p_trade: id, p_goods: { [`dish:${dish}`]: 2 } });
  await b.call('trade_set', { p_trade: id, p_items: [], p_gold: 0 });
  const seen = await accept(a, id);
  assert.deepEqual(seen.their_goods.map((g) => [g.kind, g.name, g.qty]), [['dish', 'Trade Stew', 2]]);
  const done = await accept(b, id);
  assert.equal(done.status, 'done');
  assert.equal(await qty(a, 'ore_1'), 5);
  assert.equal(await qty(b, 'ore_1'), 15);
  assert.equal(await dishes(a, dish), 2);
  assert.equal(await dishes(b, dish), 1);
});

test('every kind of material can be offered, whatever its name is', async () => {
  const { a, b, id } = await pair('Essencer', 'Gemmer');
  const ids = (await sql(`select distinct on (kind) id from public.resources where kind <> 'cargo' order by kind, id desc`)).map((r) => r.id);
  for (const r of ids) await sql(`select public.res_add($1::uuid, $2, 2)`, [a.heroId, r]);
  const have = [];
  for (const r of ids) if (await qty(a, r) >= 1) have.push(r);
  assert.ok(have.some((r) => r.startsWith('essence_')) && have.length > 8, have.join());
  const goods = Object.fromEntries(have.slice(0, 12).map((r) => [r, 1]));
  const t = await a.call('trade_set_goods', { p_trade: id, p_goods: goods });
  assert.deepEqual(t.my_goods.map((g) => g.key).sort(), Object.keys(goods).sort());
  await b.call('trade_set', { p_trade: id, p_items: [], p_gold: 0 });
  await accept(a, id);
  assert.equal((await accept(b, id)).status, 'done');
  for (const r of Object.keys(goods)) assert.equal(await qty(b, r), 1, r);
});

test('you can only offer what you have; a change clears both accepts; goods that vanish stop the swap', async () => {
  const { a, b, id } = await pair('Peddler', 'Bargainer');
  await sql(`select public.res_add($1::uuid, 'wood_1', 5)`, [a.heroId]);
  await assert.rejects(a.call('trade_set_goods', { p_trade: id, p_goods: { wood_1: 6 } }), (e) => e instanceof GameError && /that many/.test(e.message));
  await assert.rejects(a.call('trade_set_goods', { p_trade: id, p_goods: { no_such_thing: 1 } }), (e) => e instanceof GameError);
  await a.call('trade_set_goods', { p_trade: id, p_goods: { wood_1: 5, ore_1: 0 } });
  await accept(b, id);
  const t = await a.call('trade_set_goods', { p_trade: id, p_goods: { wood_1: 4 } });
  assert.equal(t.their_ok, false, 'a change clears both accepts');
  await accept(a, id);
  await sql(`select public.res_take($1, 'wood_1', 3)`, [a.heroId]);
  await assert.rejects(accept(b, id), (e) => e instanceof GameError && /changed/.test(e.message));
  assert.equal(await qty(b, 'wood_1'), 0);
});

test('the Resource Bag must hold what comes in', async () => {
  const { a, b, id } = await pair('Hoarder', 'Stuffed');
  const [{ cap }] = await sql('select public.res_cap($1) cap', [b.heroId]);
  await sql(`update public.characters set level = 70 where id = $1`, [a.heroId]);
  await sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, 'ore_1', $2)`, [a.heroId, cap + 5]);
  await sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, 'herb_1', 1)`, [b.heroId]);
  await a.call('trade_set_goods', { p_trade: id, p_goods: { ore_1: cap } });
  await accept(b, id);
  await assert.rejects(accept(a, id), (e) => e instanceof GameError && /Resource Bag is too full/.test(e.message));
  assert.equal(await qty(b, 'ore_1'), 0);
});
