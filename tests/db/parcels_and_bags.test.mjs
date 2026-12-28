// Letters with something in them, and the small functions under everything that moves goods (inv_take, inv_restore, res_take,
// dish_take, res_add).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { db, useDb, Player, GameError, sql } from './helpers.mjs';

useDb();

const POST = 'hearthmoor', FAR = 'crownwatch';
const one = async (q, a = []) => (await sql(q, a))[0];
const code = (e) => { assert.ok(e instanceof GameError, String(e)); return JSON.parse(e.details ?? '{}').k; };
const fails = (promise, k) => assert.rejects(promise, (e) => { assert.equal(code(e), k, e.message); return true; });
/** Something inside the server that has to refuse. */
const inside = async (q, a, re) => { await db.query('savepoint inside'); await assert.rejects(sql(q, a), re); await db.query('rollback to savepoint inside'); };
const gold = async (p) => Number((await p.hero()).gold);
const item = async (p, set = '') => Number((await one(`insert into public.inventory (character_id, item_id${set ? `, ${set}` : ''}) values ($1, 'pale_cleaver'${set ? ', true' : ''}) returning id`, [p.heroId])).id);
const pieces = async (p) => Number((await one(`select count(*) n from public.inventory where character_id = $1 and item_id = 'pale_cleaver'`, [p.heroId])).n);
const has = async (p, res) => Number((await one(`select coalesce((select qty from public.character_resources where character_id = $1 and resource_id = $2), 0) q`, [p.heroId, res])).q);
const give = (p, res, n) => sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, $2, $3) on conflict (character_id, resource_id) do update set qty = excluded.qty`, [p.heroId, res, n]);
const fill = (p, room) => sql(`insert into public.inventory (character_id, item_id) select $1::uuid, 'pale_cleaver' from generate_series(1, public.bag_capacity($1::uuid) - public.bag_used($1::uuid) - $2::int)`, [p.heroId, room]);
async function hero(name, { gold: g = 1000, at = POST } = {}) {
  const p = await Player.create(name);
  await sql(`update public.characters set gold = $2, level = 20 where id = $1`, [p.heroId, g]);
  await p.moveTo(at);
  return p;
}
const letter = (to, more = {}) => ({ p_to: to, p_subject: 'For you', p_body: 'Take care.', p_post: POST, p_items: [], p_res: JSON.stringify({}), p_gold: 0, ...more });
const arrive = (id) => sql(`update public.mail set arrives_at = now() - interval '1 second' where id = $1`, [id]);
const FEE = async (stacks) => Number((await one('select public.mail_parcel_fee($1) f', [stacks])).f);

test('gold in a letter: what leaves one purse reaches the other, and the postage is paid', async () => {
  const a = await hero('Sender'), b = await hero('Reader', { gold: 0 });
  const r = await a.call('mail_send', letter('Reader', { p_gold: 300 }));
  assert.equal(r.fee, await FEE(0)); assert.ok(r.fee > 0);
  assert.equal(await gold(a), 1000 - 300 - r.fee);
  await arrive(r.id);
  await b.call('mail_collect', { p_id: r.id });
  assert.equal(await gold(b), 300);
  await fails(b.call('mail_collect', { p_id: r.id }), 'e_mail_parcel_gone');
  await fails(b.call('mail_return', { p_id: r.id }), 'e_mail_parcel_gone');
  assert.equal(await gold(b), 300);
});

test('no gold comes out of a letter with a minus, and the postage has to be there too', async () => {
  const a = await hero('Trickster'), b = await hero('Victim');
  const g0 = await gold(a), r = await a.call('mail_send', letter('Victim', { p_gold: -1000000 }));
  assert.ok((await gold(a)) <= g0, 'a letter never makes the sender richer');
  assert.equal(Number((await one('select gold from public.mail where id = $1', [r.id])).gold), 0);
  await arrive(r.id); await b.call('mail_collect', { p_id: r.id }).catch(() => {});
  assert.equal(await gold(b), 1000);
  const fee = await FEE(0);
  await sql(`update public.characters set gold = 300 where id = $1`, [a.heroId]);
  await fails(a.call('mail_send', letter('Victim', { p_gold: 300 - fee + 1 })), 'e_mail_need_gold');
  await a.call('mail_send', letter('Victim', { p_gold: 300 - fee }));
  assert.equal(await gold(a), 0);
  await assert.rejects(a.call('mail_send', letter('Victim', { p_res: JSON.stringify({ ore_1: 5 }) })), 'goods that are not there');
  await give(a, 'ore_1', 10); await sql(`update public.characters set gold = 1000 where id = $1`, [a.heroId]);
  await a.call('mail_send', letter('Victim', { p_res: JSON.stringify({ ore_1: -50 }) }));
  assert.equal(await has(a, 'ore_1'), 10, 'a parcel of minus fifty ore gives nobody any');
});

test('a parcel is only opened where there is room for it', async () => {
  const a = await hero('Packer'), b = await hero('Crammed');
  const r = await a.call('mail_send', letter('Crammed', { p_items: [await item(a), await item(a)] }));
  await arrive(r.id); await fill(b, 1);
  const n = await pieces(b);
  await fails(b.call('mail_collect', { p_id: r.id }), 'e_mail_bag_full');
  assert.equal(await pieces(b), n);
  await sql(`delete from public.inventory where id = (select max(id) from public.inventory where character_id = $1)`, [b.heroId]);
  await b.call('mail_collect', { p_id: r.id });
  assert.equal(await pieces(b), n + 1);
  assert.ok((await one('select public.bag_used($1) <= public.bag_capacity($1) ok', [b.heroId])).ok);
});

test('sent back by hand: the parcel goes to its sender with everything in it, once', async () => {
  const a = await hero('Giver'), b = await hero('Refuser', { gold: 0 });
  const r = await a.call('mail_send', letter('Refuser', { p_items: [await item(a)], p_gold: 200 }));
  await arrive(r.id);
  await b.call('mail_return', { p_id: r.id });
  await assert.rejects(b.call('mail_collect', { p_id: r.id })); await assert.rejects(b.call('mail_return', { p_id: r.id }));
  await arrive(r.id);
  const g = await gold(a);
  await fails(a.call('mail_return', { p_id: r.id }), 'e_mail_cant_return');
  await a.call('mail_collect', { p_id: r.id });
  assert.deepEqual([await gold(a), await pieces(a), await gold(b), await pieces(b)], [g + 200, 1, 0, 0]);
});

test('left lying for two weeks a parcel goes home by itself: only one that nobody opened, and only once', async () => {
  const a = await hero('Oldfriend'), b = await hero('Forgetful', { gold: 0 });
  const days = Number((await one('select public.mail_keep_days() d')).d), late = (id) => sql(`update public.mail set arrives_at = now() - make_interval(days => $2, mins => 1) where id = $1`, [id, days]);
  const [opened, left, note] = [await a.call('mail_send', letter('Forgetful', { p_gold: 100 })), await a.call('mail_send', letter('Forgetful', { p_gold: 50 })), await a.call('mail_send', letter('Forgetful'))];
  await arrive(opened.id); await b.call('mail_collect', { p_id: opened.id });
  for (const m of [opened, left, note]) await late(m.id);
  await sql('select public.mail_settle($1)', [b.heroId]);
  const mail = async (id) => one('select to_id, returned, post, collected_at from public.mail where id = $1', [id]);
  assert.deepEqual([(await mail(opened.id)).to_id, (await mail(opened.id)).returned], [b.heroId, false], 'one that was opened stays where it is: its gold is spent');
  assert.deepEqual([(await mail(left.id)).to_id, (await mail(left.id)).returned], [a.heroId, true]);
  assert.equal((await mail(note.id)).returned, false, 'a letter without a parcel does not travel');
  // Not collected at home either: it waits there, it does not go back and forth.
  await late(left.id); await sql('select public.mail_settle($1)', [a.heroId]);
  assert.equal((await mail(left.id)).to_id, a.heroId);
  const g = await gold(a); await a.call('mail_collect', { p_id: left.id });
  assert.equal(await gold(a), g + 50);
});

test('pieces: only one\'s own, only those not worn, a locked one only when asked for, all of them or none', async () => {
  const a = await hero('Holder'), b = await hero('Neighbour');
  const [mine, worn, locked, theirs] = [await item(a), await item(a, 'equipped'), await item(a, 'locked'), await item(b)];
  for (const bad of [worn, locked, theirs, 999999999]) await inside('select public.inv_take($1, $2)', [a.heroId, [mine, bad]], /has changed/);
  await inside('select public.inv_take($1, $2, true)', [a.heroId, [worn]], /has changed/);
  assert.deepEqual([await pieces(a), await pieces(b)], [3, 1], 'nothing was taken on the way');
  await sql('select public.inv_take($1, $2)', [a.heroId, [mine, mine]]);
  await sql('select public.inv_take($1, $2, true)', [a.heroId, [locked]]);
  assert.deepEqual([await pieces(a), await pieces(b)], [1, 1]);
});

test('a piece that comes back is the same piece, not worn, in the hands of the one it is given to', async () => {
  const a = await hero('Mender'), b = await hero('Newowner');
  await sql('delete from public.inventory where character_id = $1', [a.heroId]);
  const id = await item(a);
  await sql(`update public.inventory set equipped = true, equip_slot = 'hand1', upgrade = 3, quality = 'fine', durability = 17 where id = $1`, [id]);
  const { j } = await one('select to_jsonb(i) j from public.inventory i where id = $1', [id]);
  await sql('delete from public.inventory where id = $1', [id]);
  await sql('select public.inv_restore($1, $2)', [JSON.stringify(j), b.heroId]);
  const { j: k } = await one('select to_jsonb(i) j from public.inventory i where id = $1', [id]);
  assert.deepEqual([k.character_id, k.equipped, k.equip_slot], [b.heroId, false, null]);
  for (const f of Object.keys(j).filter((x) => !['character_id', 'equipped', 'equip_slot'].includes(x))) assert.deepEqual(k[f], j[f], f);
});

test('materials and dishes never go below nothing, and the Resource Bag has a bottom', async () => {
  const a = await hero('Hoarder');
  await give(a, 'ore_1', 10);
  await inside(`select public.res_take($1, 'ore_1', 11)`, [a.heroId], /You need/);
  await inside(`select public.res_take($1, 'ore_2', 1)`, [a.heroId], /You need/);
  await sql(`select public.res_take($1, 'ore_1', 10)`, [a.heroId]);
  assert.equal((await sql(`select 1 from public.character_resources where character_id = $1 and resource_id = 'ore_1'`, [a.heroId])).length, 0);
  const { id } = await one(`insert into public.dishes (sig, name, name_parts, method, drink, tier, strength, main, side, harmony, minutes, ingredients)
    values ('test#bags', 'Bag Stew', '{"adj":"hearty","ing":"Turnip","noun":"stew"}'::jsonb, 'stew', false, 1, 1, 'hearty', 'vigor', 1, 30, '{}'::jsonb) returning id`);
  await sql('select public.dish_give($1, $2, 3)', [a.heroId, id]);
  await inside('select public.dish_take($1, $2, 4)', [a.heroId, id], /do not have that many/);
  await sql('select public.dish_take($1, $2, 3)', [a.heroId, id]);
  // The bag takes what fits and says how much that was.
  const { room } = await one('select public.res_cap($1) - public.res_used($1) room', [a.heroId]);
  assert.equal((await one(`select public.res_add($1::uuid, 'ore_1', $2::int) n`, [a.heroId, room - 5])).n, room - 5);
  assert.equal((await one(`select public.res_add($1::uuid, 'ore_2', 100) n`, [a.heroId])).n, 5);
  assert.equal((await one(`select public.res_add($1::uuid, 'ore_2', 1) n`, [a.heroId])).n, 0);
  assert.equal((await one(`select public.res_add($1::uuid, 'ore_1', -5) n`, [a.heroId])).n, 0);
  assert.deepEqual([await has(a, 'ore_1'), await has(a, 'ore_2')], [room - 5, 5]);
});
