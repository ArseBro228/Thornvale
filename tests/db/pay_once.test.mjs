// Rewards: paid once, for what was really done, and only when there is room for them.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { db, useDb, Player, GameError, playFight, sql } from './helpers.mjs';

useDb();

const one = async (q, a = []) => (await sql(q, a))[0];
const num = async (q, a = []) => Number(Object.values(await one(q, a))[0]);
const code = (e) => { assert.ok(e instanceof GameError, String(e)); return JSON.parse(e.details ?? '{}').k; };
const fails = (promise, k) => assert.rejects(promise, (e) => { assert.equal(code(e), k, e.message); return true; });
const gold = async (p) => Number((await p.hero()).gold);
const carried = (p, r) => num('select coalesce(sum(qty), 0) from public.character_resources where character_id = $1 and resource_id = $2', [p.heroId, r]);
const give = (p, r, n) => sql('insert into public.character_resources (character_id, resource_id, qty) values ($1, $2, $3) on conflict (character_id, resource_id) do update set qty = excluded.qty', [p.heroId, r, n]);
const fill = (p, room = 0) => sql(`insert into public.inventory (character_id, item_id) select $1::uuid, 'pale_cleaver' from generate_series(1, public.bag_capacity($1::uuid) - public.bag_used($1::uuid) - $2::int)`, [p.heroId, room]);
const stand = async (p, city, spot) => { await p.moveTo(city); await sql('update public.characters set city_spot = $2 where id = $1', [p.heroId, `${city}_${spot}`]); };
async function hero(name, { level = 20, gold: g = 1000, zone = 'mossy_hollow', strong = true } = {}) {
  const p = await Player.create(name);
  await sql(`update public.characters set class = 'warden', level = $2, gold = $3${strong ? ', str = 60, agi = 30, vit = 80' : ''} where id = $1`, [p.heroId, level, g]);
  await p.moveTo(zone);
  await sql('update public.characters set hp = (select max_hp from public.char_stats($1)), hp_updated_at = now() where id = $1', [p.heroId]);
  return p;
}

test('a won fight pays once, however often the server comes back to it', async () => {
  const p = await hero('Victor', { level: 6 });
  await p.call('start_fight', { p_monster: 'thornrat' });
  const { battle } = await playFight(p);
  assert.equal(battle.status, 'won');
  const all = async () => one('select gold, xp, level, kills from public.characters where id = $1', [p.heroId]), pieces = () => num('select count(*) from public.inventory where character_id = $1', [p.heroId]);
  const [h, n] = [await all(), await pieces()];
  for (let i = 0; i < 3; i++) await sql(`select public.battle_conclude(b) from public.battles b where b.character_id = $1`, [p.heroId]);
  assert.deepEqual([await all(), await pieces()], [h, n]);
});

test('monsters far below the hero pay less and less gold, not only less XP', async () => {
  const pay = async (name, level) => { const p = await hero(name, { level }); await p.call('start_fight', { p_monster: 'thornrat' }); const { battle } = await playFight(p); assert.equal(battle.status, 'won'); return one('select b.xp, b.gold, public.xp_gap($2, b.monster_level) gap, public.kill_coins(b.monster_level) coins from public.battles b where b.character_id = $1', [p.heroId, level]); };
  const near = await pay('Beginner', 3), far = await pay('Veteran', 40);
  assert.ok(Number(far.gap) < 0.5 * Number(near.gap), `${far.gap} against ${near.gap}`);
  assert.ok(Number(far.gold) <= Math.ceil(Number(far.coins) * Number(far.gap) * 1.6), `${far.gold} gold for a rat, a fair price is ${far.coins} x ${far.gap}`);
  assert.ok(Number(far.gold) < Number(near.gold) || Number(near.gold) <= 1);
});

test('a quest that gives a piece waits until there is room for it', async () => {
  const q = await one(`select id, reward_gold, reward_item from public.quests where reward_item is not null and reward_class is null order by id limit 1`), p = await hero('Quester', { level: 60 });
  await sql(`insert into public.character_quests (character_id, quest_id, status, progress) values ($1, $2, 'ready', 1)`, [p.heroId, q.id]);
  await fill(p);
  const claim = () => sql(`select set_config('request.jwt.claim.sub', $1, true)`, [p.userId]).then(() => sql('select public.claim_quest_core($1)', [q.id]));
  await db.query('savepoint bag_full'); await assert.rejects(claim(), /Make room/); await db.query('rollback to savepoint bag_full');
  assert.equal((await one('select status from public.character_quests where character_id = $1 and quest_id = $2', [p.heroId, q.id])).status, 'ready');
  await sql(`delete from public.inventory where id = (select max(id) from public.inventory where character_id = $1)`, [p.heroId]);
  const g = await gold(p); await claim();
  assert.equal(await gold(p), g + q.reward_gold); assert.equal(await num('select count(*) from public.inventory where character_id = $1 and item_id = $2', [p.heroId, q.reward_item]), 1);
  await db.query('savepoint paid_twice'); await assert.rejects(claim(), /not finished/); await db.query('rollback to savepoint paid_twice');
  assert.equal(await gold(p), g + q.reward_gold);
});

test('a merchant\'s contract is paid for goods that are handed over', async () => {
  const p = await hero('Hauler', { level: 30, gold: 100000 });
  await stand(p, 'mosshithe', 'embassy'); await p.call('embassy_register');
  const o = (await p.call('embassy_state')).offers[0]; await p.call('contract_take', { p_offer: o.offer });
  const k = await one('select res, qty, zone, reward from public.merchant_contracts where character_id = $1', [p.heroId]);
  await give(p, k.res, k.qty + 3);
  await p.moveTo(k.zone); await sql(`update public.characters set city_spot = (select id from public.city_spots where city = $2 and kind = 'market' order by id limit 1) where id = $1`, [p.heroId, k.zone]);
  const g = await gold(p);
  assert.equal(Number(await p.call('contract_deliver')), Number(k.reward));
  assert.deepEqual([await gold(p), await carried(p, k.res)], [g + Number(k.reward), 3]);
  await fails(p.call('contract_deliver'), 'e_contract_none');
});

test('the market remembers what was sold to it: the next load brings less, and what was bought raises the price', async () => {
  const p = await hero('Peddler', { level: 30, gold: 1000000 });
  await stand(p, 'rimeholt', 'trade');
  const { res } = await one(`select g.res from public.trade_goods('rimeholt') g join public.resources r on r.id = g.res where not exists (select 1 from public.ingredients i where i.id = g.res) order by r.value desc, g.res limit 1`);
  await give(p, res, 1000);
  const bid = () => num(`select bid from public.trade_quote('rimeholt', $1, 1, public.trade_my_spread($2))`, [res, p.heroId]), ask = () => num(`select ask from public.trade_quote('rimeholt', $1, 1, public.trade_my_spread($2))`, [res, p.heroId]);
  const b0 = await bid(), got = [];
  for (let i = 0; i < 3; i++) { const g = await gold(p); assert.equal(Number(await p.call('trade_sell', { p_res: res, p_qty: 300 })), (await gold(p)) - g); got.push((await gold(p)) - g); }
  assert.ok(got[1] < got[0] && got[2] <= got[1], `three loads of the same: ${got}`);
  assert.ok((await bid()) < b0); assert.equal(await carried(p, res), 100);
  await sql('delete from public.trade_stock where res = $1', [res]);
  const a0 = await ask(); await p.call('trade_buy', { p_res: res, p_qty: 300 }); assert.ok((await ask()) > a0, 'and buying makes it dearer');
});

test('the vault gives back what lies in it, not more', async () => {
  const p = await hero('Saver', { gold: 1000000 });
  await stand(p, 'rimeholt', 'bank'); await p.call('bank_vault_buy', { p_grade: 1 }); await give(p, 'ore_1', 50);
  await p.call('bank_store', { p_items: [], p_goods: JSON.stringify({ ore_1: 40 }) });
  const lies = () => num(`select coalesce(sum(qty), 0) from public.bank_goods where owner_id = $1 and resource_id = 'ore_1'`, [p.heroId]);
  await p.call('bank_fetch', { p_items: [], p_goods: JSON.stringify({ ore_1: 15 }) }); assert.deepEqual([await lies(), await carried(p, 'ore_1')], [25, 25]);
  await p.call('bank_fetch', { p_items: [], p_goods: JSON.stringify({ ore_1: 999 }) }); assert.deepEqual([await lies(), await carried(p, 'ore_1')], [0, 50]);
  const r = await p.call('bank_fetch', { p_items: [], p_goods: JSON.stringify({ ore_1: 5 }) }).catch(() => ({ goods: 0 })); assert.equal(Number(r.goods), 0); assert.equal(await carried(p, 'ore_1'), 50);
});

test('what is made at the bench needs room in the bag', async () => {
  const p = await hero('Crafter', { gold: 100000 }), r = await one(`select id, inputs, station from public.recipes where out_kind = 'item' and station = 'general' and tier = 1 and prof_level = 0 order by id limit 1`);
  await stand(p, 'rimeholt', 'workshop'); for (const [k, v] of Object.entries(r.inputs)) await give(p, k, v * 5);
  await fill(p);
  const before = await Promise.all(Object.keys(r.inputs).map((k) => carried(p, k))), g = await gold(p);
  const done = await p.call('craft_start', { p_recipe: r.id, p_times: 2, p_aim: null }).then(async () => {
    await sql(`update public.characters set action_started_at = now() - interval '1 day', action_ends_at = now() - interval '1 second' where id = $1`, [p.heroId]);
    await sql(`select set_config('request.jwt.claim.sub', $1, true)`, [p.userId]); await sql('select public.craft_finish($1)', [p.heroId]); return 'made';
  }).catch((e) => e.message);
  assert.ok(await num('select public.bag_capacity($1) - public.bag_used($1)', [p.heroId]) >= 0, `the bag holds more than it can (${done})`);
  if (done !== 'made') { assert.deepEqual(await Promise.all(Object.keys(r.inputs).map((k) => carried(p, k))), before); assert.equal(await gold(p), g); }
});

test('beating the same friend again and again moves the duel rating less and less', async () => {
  const a = await hero('Champion', { zone: 'crownwatch' }), b = await hero('Friendly', { zone: 'crownwatch' });
  const rating = async (p) => Number((await p.hero()).pvp_rating), moves = [];
  for (let i = 0; i < 4; i++) {
    const { id } = await one(`insert into public.pvp_fights (location, challenger, target, side_a, side_b, kind, stake, status, live, started_at, state, log)
      values ('crownwatch', $1, $2, array[$1]::uuid[], array[$2]::uuid[], 'duel', 0, 'active', true, now(), '{"f": [], "order": [], "round": 1}', '[]') returning id`, [a.heroId, b.heroId]);
    await sql('update public.characters set pvp_rating = 1000 where id = any($1)', [[a.heroId, b.heroId]]);
    await sql(`update public.pvp_fights p set state = q.state, status = 'done', ended_at = now(), log = q.log from (select r.* from public.pvp_fights f cross join lateral public.pvp_finish_v0204(f, 'a') r where f.id = $1) q where p.id = $1`, [id]);
    moves.push((await rating(a)) - 1000);
    assert.equal(await rating(b), 1000 - moves.at(-1), 'one gains what the other loses');
  }
  assert.ok(moves[0] > 0); for (let i = 1; i < 4; i++) assert.ok(moves[i] < moves[i - 1], `${moves}`);
});
