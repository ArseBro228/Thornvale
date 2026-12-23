// v0.37.5 "The Bank": the account, the vault that opens in every city, deposits, loans, and what happens when a loan is not paid in time.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { db, useDb, Player, GameError, sql } from './helpers.mjs';

useDb();

const code = (e) => { assert.ok(e instanceof GameError, String(e)); return JSON.parse(e.details ?? '{}').k; };
const fails = (promise, k) => assert.rejects(promise, (e) => { assert.equal(code(e), k, e.message); return true; });
const one = async (q, a) => (await sql(q, a))[0];

/** A hero at the counter of a bank. */
async function hero(name, { gold = 100000, level = 20, city = 'rimeholt' } = {}) {
  const p = await Player.create(name);
  await sql(`update public.characters set gold = $2, level = $3 where id = $1`, [p.heroId, gold, level]);
  await at(p, city);
  return p;
}
async function at(p, city, spot = 'bank') {
  await p.moveTo(city);
  await sql(`update public.characters set city_spot = $2 where id = $1`, [p.heroId, `${city}_${spot}`]);
}
/** An act that answers with an amount of gold. */
const did = async (p, fn, args) => Number(await p.call(fn, args));
const purse = async (p) => Number((await p.hero()).gold);
const state = (p) => p.call('bank_state');
const both = async (p) => [await purse(p), Number((await state(p)).gold)];
const give = async (p, mats) => { for (const [k, v] of Object.entries(mats)) await sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, $2, $3) on conflict (character_id, resource_id) do update set qty = excluded.qty`, [p.heroId, k, v]); };
/** Lets days pass for the loan and the deposits of a hero. */
async function days(p, n) {
  await sql(`update public.bank_accounts set loan_at = loan_at - make_interval(hours => $2), loan_due = loan_due - make_interval(hours => $2) where owner_id = $1`, [p.heroId, Math.round(n * 24)]);
  await sql(`update public.bank_deposits set since = since - make_interval(hours => $2), until = until - make_interval(hours => $2) where owner_id = $1`, [p.heroId, Math.round(n * 24)]);
}
const earn = (p, n) => sql(`update public.characters set gold = gold + $2 where id = $1`, [p.heroId, n]);
const logs = async (p) => (await sql(`select body from public.adventure_log where character_id = $1 order by id desc limit 8`, [p.heroId])).map((r) => r.body).join('\n');

test('every city of the world has a bank, the isle has none, and the hero has to stand at the counter', async () => {
  const r = await one(`select count(*) filter (where b.id is null) as without, count(*) as cities from public.zones z left join public.city_spots b on b.city = z.id and b.kind = 'bank'
                        where z.city and z.settlement is null and z.id <> 'hearthmoor'`);
  assert.equal(Number(r.without), 0); assert.ok(Number(r.cities) >= 24);
  assert.equal(Number((await one(`select count(*) as n from public.city_spots where kind = 'bank' and city = 'hearthmoor'`)).n), 0);
  const p = await hero('Bankless');
  await at(p, 'rimeholt', 'market');
  await fails(p.call('bank_put'), 'e_walk_first');
  await p.moveTo('hearthmoor');
  await fails(p.call('bank_put'), 'e_bank_none');
  assert.equal((await state(p)).gold, 0, 'the state can be read everywhere');
});

test('the account keeps gold safe, and is the same in every city', async () => {
  const p = await hero('Saver', { gold: 1000 });
  assert.equal(await did(p, 'bank_put', { p_gold: 600 }), 600);
  assert.deepEqual(await both(p), [400, 600]);
  assert.equal(await did(p, 'bank_put', { p_gold: 5000 }), 400, 'as much as there is');
  await fails(p.call('bank_put'), 'e_bank_nothing');
  await at(p, 'ashcross');
  assert.equal(await did(p, 'bank_take', { p_gold: 250 }), 250);
  await fails(p.call('bank_take', { p_gold: -5 }), 'e_bank_nothing');
  assert.deepEqual(await both(p), [250, 750]);
  assert.equal(await did(p, 'bank_take'), 750, 'all of it');
  assert.deepEqual(await both(p), [1000, 0]);
  const me = await p.call('get_my_state');
  assert.equal(me.bank ?? null, null, 'nothing to show for an empty account');
  await p.call('bank_put', { p_gold: 100 });
  assert.equal((await p.call('get_my_state')).bank.gold, 100);
});

test('nobody else can see or touch what lies in the bank', async () => {
  const p = await hero('Quiet'), x = await hero('Curious');
  await p.call('bank_put', { p_gold: 5000 });
  for (const t of ['bank_accounts', 'bank_deposits', 'bank_items', 'bank_goods', 'bank_vaults']) {
    await db.query('savepoint s'); await db.query('set local role authenticated');
    await assert.rejects(db.query(`select * from public.${t}`), /permission denied/);
    await db.query('rollback to savepoint s');
  }
  for (const f of ['bank_settle(uuid)', 'bank_book(uuid, bigint)', 'bank_pay(public.characters, bigint)', 'bank_tick()', 'bank_hero()'])
    assert.equal((await one(`select has_function_privilege('authenticated', 'public.${f}', 'execute') as ok`)).ok, false, f);
  assert.equal((await state(x)).gold, 0);
  await p.call('bank_lock', { p_gold: 1000, p_days: 3 });
  const id = (await state(p)).deposits[0].id;
  await fails(x.call('bank_unlock', { p_id: id }), 'e_bank_gone');
});

test('the vault: bought step by step, opens in every city, gives back the very same item', async () => {
  const p = await hero('Hoarder', { gold: 9000 });
  await sql(`insert into public.inventory (character_id, item_id, rarity, quality, locked) values ($1, (select id from public.item_templates where slot = 'weapon' order by min_level, id limit 1), 'rare', 'fine', true)`, [p.heroId]);
  const it = await one(`select * from public.inventory where character_id = $1 and locked order by id desc limit 1`, [p.heroId]);
  await fails(p.call('bank_store', { p_items: [Number(it.id)] }), 'e_bank_no_vault');
  await p.call('bank_put', { p_gold: 1500 });
  assert.equal(await p.call('bank_vault_buy'), 1);
  assert.deepEqual(await both(p), [7000, 0], 'the account pays first, the purse the rest');
  await fails(p.call('bank_vault_buy'), 'e_home_gold');
  assert.deepEqual(await p.call('bank_store', { p_items: [Number(it.id)] }), { items: 1, goods: 0 });
  assert.equal((await sql(`select 1 from public.inventory where id = $1`, [it.id])).length, 0);
  const s = await state(p);
  assert.equal(s.items.length, 1); assert.equal(s.items[0].locked, true); assert.equal(s.items[0].rarity, 'rare');
  await at(p, 'ashcross');
  assert.deepEqual(await p.call('bank_fetch', { p_items: [Number(it.id)] }), { items: 1, goods: 0 });
  assert.deepEqual(await one(`select * from public.inventory where id = $1`, [it.id]), it);
});

test('the vault has limits: items, materials, no worn gear, no trade goods, a full bag', async () => {
  const p = await hero('Packrat', { gold: 2000 });
  await p.call('bank_vault_buy');
  const worn = await one(`select id from public.inventory where character_id = $1 and equipped limit 1`, [p.heroId]);
  await fails(p.call('bank_store', { p_items: [Number(worn.id)] }), 'e_bank_bad_items');
  await sql(`insert into public.bank_items (id, owner_id, item) select -g, $1, '{}' from generate_series(1, 15) g`, [p.heroId]);
  const free = await one(`insert into public.inventory (character_id, item_id) values ($1, (select id from public.item_templates where slot = 'weapon' order by min_level, id limit 1)) returning id`, [p.heroId]);
  await fails(p.call('bank_store', { p_items: [Number(free.id)] }), 'e_bank_vault_items');
  await sql(`delete from public.bank_items where owner_id = $1`, [p.heroId]);
  const cargo = (await one(`select id from public.resources where kind = 'cargo' order by id limit 1`))?.id;
  await give(p, { ore_1: 900, wood_1: 400, ...(cargo ? { [cargo]: 5 } : {}) });
  if (cargo) assert.deepEqual(await p.call('bank_store', { p_goods: { [cargo]: 5 } }), { items: 0, goods: 0 });
  assert.equal((await p.call('bank_store', { p_goods: { ore_1: 900, wood_1: 400 } })).goods, 1000, 'as much as there is room for');
  await fails(p.call('bank_store', { p_goods: { wood_1: 100 } }), 'e_bank_vault_goods');
  assert.equal((await p.call('bank_fetch', { p_goods: { ore_1: 100000 } })).goods > 0, true);
  const left = await one(`select (select coalesce(sum(qty), 0) from public.bank_goods where owner_id = $1) + (select coalesce(sum(qty), 0) from public.character_resources where character_id = $1 and resource_id in ('ore_1', 'wood_1')) as n`, [p.heroId]);
  assert.equal(Number(left.n), 1300, 'nothing is lost');
});

test('a deposit pays its interest when its time is over, and nothing before', async () => {
  const p = await hero('Patient', { gold: 100000, level: 20 });
  await fails(p.call('bank_lock', { p_gold: 50, p_days: 7 }), 'e_bank_small');
  await fails(p.call('bank_lock', { p_gold: 500, p_days: 14 }), 'e_bank_choice');
  await p.call('bank_put', { p_gold: 30000 });
  await fails(p.call('bank_lock', { p_gold: 100001, p_days: 3 }), 'e_bank_cap');
  await p.call('bank_lock', { p_gold: 40000, p_days: 30 });
  await p.call('bank_lock', { p_gold: 10000, p_days: 7 });
  assert.deepEqual(await both(p), [50000, 0]);
  await earn(p, 1000);
  await fails(p.call('bank_lock', { p_gold: 50001, p_days: 3 }), 'e_bank_cap');
  await sql(`update public.characters set level = 40 where id = $1`, [p.heroId]);
  await fails(p.call('bank_lock', { p_gold: 51001, p_days: 3 }), 'e_home_gold');
  await days(p, 7);
  const s = await state(p);
  assert.deepEqual(s.deposits.map((d) => d.amount), [10000, 40000]);
  assert.equal(await did(p, 'bank_unlock', { p_id: s.deposits[0].id }), 10300);
  assert.equal(await did(p, 'bank_unlock', { p_id: s.deposits[1].id }), 40000, 'taken out early: no interest');
  assert.deepEqual(await both(p), [51000, 50300]);
  await fails(p.call('bank_unlock', { p_id: s.deposits[1].id }), 'e_bank_gone');
});

test('a loan costs more than a deposit of the same length pays', async () => {
  assert.equal(Number((await one(`select count(*) as n from public.bank_terms where loan <= deposit`)).n), 0);
  // Not for a part of the time either: the best a deposit can pay for a day against the least a loan costs for one.
  const r = await one(`select max(deposit / days) as d, min(loan / days) as l from public.bank_terms`);
  assert.ok(Number(r.l) > Number(r.d), `${r.l} > ${r.d}`);
});

test('a loan: from level 20, up to the limit, one at a time, and interest only for the days used', async () => {
  const p = await hero('Borrower', { gold: 0, level: 19 });
  await fails(p.call('bank_borrow', { p_gold: 1000, p_days: 7 }), 'e_bank_level');
  await sql(`update public.characters set level = 20 where id = $1`, [p.heroId]);
  await fails(p.call('bank_borrow', { p_gold: 6001, p_days: 7 }), 'e_bank_limit');
  await fails(p.call('bank_borrow', { p_gold: 1000, p_days: 3 }), 'e_bank_choice');
  await p.call('bank_borrow', { p_gold: 6000, p_days: 14 });
  assert.deepEqual(await both(p), [0, 6000]);
  await fails(p.call('bank_borrow', { p_gold: 100, p_days: 7 }), 'e_bank_loan');
  assert.equal((await state(p)).loan.owed, 6000 + Math.ceil(900 / 14), 'a day begun is a day');
  await days(p, 6.5);
  assert.equal((await state(p)).loan.owed, 6000 + 450);
  assert.equal(await did(p, 'bank_repay', { p_gold: 2000 }), 2000);
  assert.equal((await state(p)).loan.owed, 4450);
  await earn(p, 1000);
  assert.equal(await did(p, 'bank_repay'), 4450);
  const s = await state(p);
  assert.equal(s.loan, null); assert.equal(s.credit, 1, 'paid in time: the credit rises');
  assert.deepEqual(await both(p), [550, 0]);
  await fails(p.call('bank_repay'), 'e_bank_no_loan');
});

test('the credit rises only with a real loan: big enough and kept for three days', async () => {
  const p = await hero('Trickster', { gold: 50000 });
  await p.call('bank_borrow', { p_gold: 6000, p_days: 7 }); await p.call('bank_repay');
  assert.equal((await state(p)).credit, 0, 'paid back at once');
  await p.call('bank_borrow', { p_gold: 2999, p_days: 7 }); await days(p, 4); await p.call('bank_repay');
  assert.equal((await state(p)).credit, 0, 'less than half of the limit');
  await p.call('bank_borrow', { p_gold: 3000, p_days: 7 }); await days(p, 3); await p.call('bank_repay');
  assert.equal((await state(p)).credit, 1);
});

test('on the day it is due the bank takes the gold from the account, and the hero hears of it', async () => {
  const p = await hero('Punctual', { gold: 1000 });
  await p.call('bank_borrow', { p_gold: 5000, p_days: 7 });
  await p.call('bank_put');
  await days(p, 6.9); await sql('select public.bank_tick()');
  assert.equal((await state(p)).gold, 6000, 'not before');
  await days(p, 0.2); await sql('select public.bank_tick()');
  const s = await state(p);
  assert.equal(s.gold, 600); assert.equal(s.loan, null); assert.equal(s.credit, 1);
  assert.match(await logs(p), /takes 5400 gold from your account/);
});

test('late: one fee, then half of all gold the hero gets, and the debt never grows', async () => {
  const p = await hero('Tardy', { gold: 0 });
  await p.call('bank_borrow', { p_gold: 6000, p_days: 7 });
  await p.call('bank_take', { p_gold: 4000 });
  await days(p, 8);
  await sql(`update public.bank_accounts set credit = 2 where owner_id = $1`, [p.heroId]);
  await sql('select public.minute_tick()');
  let s = await state(p);
  // 6,480 less the 2,000 of the account, and a tenth more.
  assert.equal(s.gold, 0); assert.equal(s.loan.late, true); assert.equal(s.loan.owed, 4928); assert.equal(s.credit, 1);
  await days(p, 100); await sql('select public.bank_tick()');
  assert.equal((await state(p)).loan.owed, 4928, 'it does not grow');
  await earn(p, 101);
  assert.equal(await purse(p), 4050); assert.equal((await state(p)).loan.owed, 4877);
  await sql(`update public.characters set gold = gold - 50 where id = $1`, [p.heroId]);
  assert.equal(await purse(p), 4000, 'spending is free');
  await p.call('bank_put', { p_gold: 1000 });
  s = await state(p);
  assert.equal(s.gold, 0, 'what comes into the account goes to the debt'); assert.equal(s.loan.owed, 3877);
  await fails(p.call('bank_borrow', { p_gold: 100, p_days: 7 }), 'e_bank_loan');
  await earn(p, 20000);
  s = await state(p);
  assert.equal(s.loan, null); assert.equal(s.credit, 1, 'a late loan does not raise the credit');
  assert.equal(await purse(p), 3000 + 20000 - 3877, 'only what was owed');
  await earn(p, 100);
  assert.equal(await purse(p), 3000 + 20000 - 3877 + 100, 'and then the gold is the hero\'s own again');
});

test('a house raises the limit, and cannot be sold while it stands behind the loan', async () => {
  const p = await hero('Landlord', { gold: 100 });
  await sql(`insert into public.homes (owner_id, city, size, paid) values ($1, 'rimeholt', 2, 15000)`, [p.heroId]);
  assert.equal((await state(p)).house, 7500);
  await fails(p.call('bank_borrow', { p_gold: 13501, p_days: 30 }), 'e_bank_limit');
  await p.call('bank_borrow', { p_gold: 13500, p_days: 30 });
  await at(p, 'rimeholt', 'homes');
  await fails(p.call('home_sell'), 'e_bank_house');
  await at(p, 'rimeholt'); await earn(p, 1000); await p.call('bank_repay');
  await at(p, 'rimeholt', 'homes');
  assert.equal(await did(p, 'home_sell'), 7500);
  await at(p, 'rimeholt'); await p.call('bank_borrow', { p_gold: 6000, p_days: 7 });
  await sql(`insert into public.homes (owner_id, city, size, paid) values ($1, 'rimeholt', 1, 3000)`, [p.heroId]);
  await at(p, 'rimeholt', 'homes');
  assert.equal(await did(p, 'home_sell'), 1500, 'a loan within the credit does not touch the house');
});
