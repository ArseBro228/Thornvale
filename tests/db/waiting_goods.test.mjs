// Nothing a player made or paid for is destroyed for lack of room: what does not fit waits and arrives when there is room.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

/** A rich hero at the General Workshop with metal and planks to spare. */
async function crafter(name) {
  const p = await Player.create(name);
  await sql(`update public.characters set city_spot = 'hm_workshop', gold = 10000000 where id = $1`, [p.heroId]);
  await sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, 'ingot_1', 300), ($1, 'plank_1', 300)`, [p.heroId]);
  return p;
}
const bag = async (p) => (await sql(`select public.bag_used($1) used, public.bag_capacity($1) cap`, [p.heroId]))[0];
const hammers = async (p) => Number((await sql(`select count(*) n from public.inventory where character_id = $1 and item_id = 'tool_hammer_1'`, [p.heroId]))[0].n);

/** The running job ends now. */
async function finish(p) {
  await sql(`update public.characters set action_started_at = now() - interval '2 days', action_ends_at = now() - interval '1 second' where id = $1`, [p.heroId]);
  await sql(`select public.craft_finish($1)`, [p.heroId]);
}

/** The hero wins one lot at the Junk Dealer (his auction settles by itself, also while the hero is away). */
async function winLot(p, kind, ref, qty = 1) {
  await sql(`insert into public.junk_stock (city, hour, slot, kind, ref, qty, stock, price, bid, bidder, bid_at, ends_at, bids)
             values ('hearthmoor', 1, (select coalesce(max(slot), 0) + 1 from public.junk_stock where hour = 1), $2, $3, $4, $4, 10, 10, $1, now(), now() - interval '1 second', 1)`,
    [p.heroId, kind, ref, qty]);
  await sql(`select public.junk_settle()`);
}

test('a batch that exactly fits is not lost when a won lot takes a slot meanwhile', async () => {
  const p = await crafter('Fullbag');
  const b0 = await bag(p);
  const free = b0.cap - b0.used;
  await p.call('craft_start', { p_recipe: 'r_tool_hammer_1', p_times: free });
  await winLot(p, 'tool', 'tool_pick_1');
  await finish(p);
  const h = await p.hero();
  assert.equal(h.craft_last.error, undefined, 'the work does not come to nothing');
  assert.equal(h.craft_last.ok + h.craft_last.failed, free);
  const [{ n: waiting }] = await sql(`select count(*)::int n from public.pending_goods where character_id = $1`, [p.heroId]);
  assert.equal(await hammers(p) + waiting, h.craft_last.units + h.craft_last.junk, 'every piece is in the bag or waits');
});

const waiting = async (p) => sql(`select kind, ref, qty, item, source from public.pending_goods where character_id = $1 order by id`, [p.heroId]);
const res = async (p, id) => Number((await sql(`select coalesce(sum(qty), 0) q from public.character_resources where character_id = $1 and resource_id = $2`, [p.heroId, id]))[0].q);
const pouch = async (p, id) => Number((await sql(`select coalesce(sum(qty), 0) q from public.character_consumables where character_id = $1 and consumable_id = $2`, [p.heroId, id]))[0].q);

/** A batch of `free` hammers with one slot taken mid-job: one piece ends up waiting. */
async function oneWaits(name) {
  const p = await crafter(name);
  const b = await bag(p), free = b.cap - b.used;
  await p.call('craft_start', { p_recipe: 'r_tool_hammer_1', p_times: free });
  await winLot(p, 'tool', 'tool_pick_1');
  await finish(p);
  return { p, free };
}

test('a waiting piece arrives by itself when a slot frees up, once, and just as it was made', async () => {
  const { p } = await oneWaits('Patient');
  const [w] = await waiting(p);
  assert.equal(w.kind, 'item');
  await p.call('sync');
  assert.equal((await waiting(p)).length, 1, 'no room yet: it stays');
  const [{ id }] = await sql(`select id from public.inventory where character_id = $1 and item_id = 'tool_hammer_1' limit 1`, [p.heroId]);
  await sql(`select public.inv_take($1, array[$2]::bigint[])`, [p.heroId, id]);
  const state = await p.call('sync');
  assert.equal((await waiting(p)).length, 0);
  assert.equal(state.bag.waiting.length, 0);
  const rows = await sql(`select id, quality, rarity, quality_mult, bonus, maker from public.inventory where id = $1`, [w.item.id]);
  assert.equal(rows.length, 1, 'the same piece');
  assert.equal(rows[0].quality, w.item.quality);
  assert.equal(rows[0].maker, 'Patient');
  assert.deepEqual(rows[0].bonus, w.item.bonus);
  const n = await hammers(p);
  await p.call('sync');
  assert.equal(await hammers(p), n, 'a second look brings nothing twice');
  const b = await bag(p);
  assert.equal(b.used, b.cap);
});

test('the state says which slots are spoken for and what waits', async () => {
  const p = await crafter('Counter');
  const before = await p.call('sync');
  assert.equal(before.bag.reserved, 0);
  assert.deepEqual(before.bag.waiting, []);
  await p.call('craft_start', { p_recipe: 'r_tool_hammer_1', p_times: 3 });
  await sql(`insert into public.junk_stock (city, hour, slot, kind, ref, qty, stock, price, bid, bidder, bid_at, ends_at, bids)
             values ('hearthmoor', 1, 90, 'tool', 'tool_pick_1', 1, 1, 10, 10, $1, now(), now() + interval '5 minutes', 1)`, [p.heroId]);
  assert.equal((await p.call('sync')).bag.reserved, 4, 'three hammers and the lot in the lead');
});

test('a batch that does not fit at all is still refused when it begins', async () => {
  const p = await crafter('Greedy');
  const b = await bag(p);
  await assert.rejects(p.call('craft_start', { p_recipe: 'r_tool_hammer_1', p_times: b.cap - b.used + 1 }), /bag is full/);
});

test('materials that no longer fit the Resource Bag wait instead of vanishing', async () => {
  const p = await crafter('Smelter');
  await sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, 'ore_1', 30)`, [p.heroId]);
  await p.call('craft_start', { p_recipe: 'r_ingot_1', p_times: 10 });
  // The bag is filled up to the brim while the furnace works.
  const [{ room }] = await sql(`select public.res_cap($1) - public.res_used($1) room`, [p.heroId]);
  await sql(`select public.res_add($1, 'wood_1', $2::int)`, [p.heroId, room + 30]);
  const had = await res(p, 'ingot_1');
  await finish(p);
  const h = await p.hero();
  assert.equal(h.craft_last.error, undefined);
  const kept = (await waiting(p)).filter((w) => w.ref === 'ingot_1').reduce((a, w) => a + w.qty, 0);
  assert.equal(await res(p, 'ingot_1') - had + kept, h.craft_last.units);
  await sql(`delete from public.character_resources where character_id = $1 and resource_id = 'wood_1'`, [p.heroId]);
  await p.call('sync');
  assert.equal((await waiting(p)).length, 0);
  assert.equal(await res(p, 'ingot_1') - had, h.craft_last.units);
});

test('brews that no longer fit the pouch wait instead of undoing the batch', async () => {
  const p = await Player.create('Brewer');
  await sql(`update public.characters set city_spot = 'hm_herbs', gold = 100000 where id = $1`, [p.heroId]);
  await sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, 'herb_1', 100)`, [p.heroId]);
  await sql(`delete from public.character_consumables where character_id = $1 and consumable_id = 'bandage'`, [p.heroId]);
  const [{ cap }] = await sql(`select carry cap from public.belt_stats($1)`, [p.heroId]);
  await p.call('craft_start', { p_recipe: 'r_bandage', p_times: 2 });
  await sql(`insert into public.character_consumables (character_id, consumable_id, qty) values ($1, 'bandage', $2)
             on conflict (character_id, consumable_id) do update set qty = excluded.qty`, [p.heroId, cap - 1]);
  await finish(p);
  const h = await p.hero();
  assert.equal(h.craft_last.error, undefined);
  const kept = (await waiting(p)).reduce((a, w) => a + w.qty, 0);
  assert.equal(await pouch(p, 'bandage') - (cap - 1) + kept, h.craft_last.units);
  await sql(`update public.character_consumables set qty = 0 where character_id = $1 and consumable_id = 'bandage'`, [p.heroId]);
  await p.call('sync');
  assert.equal(await pouch(p, 'bandage'), kept);
});

test('a Royal task pays its piece and relics also into full bags', async () => {
  const p = await Player.create('Sworn');
  const [s] = await sql(`select id, city from public.city_spots where kind = 'court' and npc = 'varnholt'`);
  await sql(`update public.characters set level = 30, side = 'varnholt', location = $2, action = null where id = $1`, [p.heroId, s.city]);
  await sql(`update public.characters set city_spot = $2 where id = $1`, [p.heroId, s.id]);
  await sql(`insert into public.character_court (character_id, task_id, pkey, side, status, progress, need)
             values ($1, 'h_purge', public.court_key('hard'), 'varnholt', 'ready', 40, 40)`, [p.heroId]);
  await sql(`create or replace function public.court_reward(t public.court_tasks, p_level integer) returns jsonb language sql as
             $$ select '{"gold": 1, "xp": 1, "rep": 1, "item": 1, "relics": {"charter_1": 1}}'::jsonb $$`);
  // Both bags full to the brim.
  await sql(`insert into public.inventory (character_id, item_id) select $1, 'tool_pick_1' from generate_series(1, public.bag_capacity($1) - public.bag_used($1))`, [p.heroId]);
  await sql(`select public.res_add($1, 'wood_1', (public.res_cap($1) - public.res_used($1))::int)`, [p.heroId]);
  await p.call('court_claim', { p_task: 'h_purge' });
  const w = await waiting(p);
  assert.deepEqual(w.map((x) => x.kind).sort(), ['item', 'resource']);
  const b = await bag(p);
  assert.equal(b.used, b.cap);
});

test('brews and materials won at the Junk Dealer with full bags wait, and nothing is paid back', async () => {
  const p = await Player.create('Winner');
  const [{ cap }] = await sql(`select carry cap from public.belt_stats($1)`, [p.heroId]);
  await sql(`insert into public.character_consumables (character_id, consumable_id, qty) values ($1, 'bandage', $2)
             on conflict (character_id, consumable_id) do update set qty = excluded.qty`, [p.heroId, cap]);
  await sql(`select public.res_add($1, 'wood_1', (public.res_cap($1) - public.res_used($1))::int)`, [p.heroId]);
  const gold = (await p.hero()).gold;
  await winLot(p, 'consumable', 'bandage', 4);
  await winLot(p, 'resource', 'ore_1', 7);
  await sql(`select public.junk_settle()`);   // the next round finds nothing left to do
  assert.equal((await p.hero()).gold, gold, 'no gold comes back: the lot is the winner\'s');
  assert.deepEqual((await waiting(p)).map((w) => [w.kind, w.ref, w.qty]), [['consumable', 'bandage', 4], ['resource', 'ore_1', 7]]);
  await sql(`update public.character_consumables set qty = 0 where character_id = $1 and consumable_id = 'bandage'`, [p.heroId]);
  await sql(`delete from public.character_resources where character_id = $1 and resource_id = 'wood_1'`, [p.heroId]);
  await p.call('sync');
  await p.call('sync');
  assert.equal(await pouch(p, 'bandage'), 4);
  assert.equal(await res(p, 'ore_1'), 7);
  assert.equal((await waiting(p)).length, 0);
});

test('two lots won with one slot free both arrive, once, while the hero is away', async () => {
  const p = await Player.create('Away');
  await sql(`insert into public.inventory (character_id, item_id) select $1, 'tool_pick_1' from generate_series(1, public.bag_capacity($1) - public.bag_used($1) - 1)`, [p.heroId]);
  for (const [slot, ref] of [[81, 'tool_hammer_1'], [82, 'tool_axe_1']]) {
    await sql(`insert into public.junk_stock (city, hour, slot, kind, ref, qty, stock, price, bid, bidder, bid_at, ends_at, bids)
               values ('hearthmoor', 1, $1, 'tool', $2, 1, 1, 10, 10, $3, now(), now() - interval '1 second', 1)`, [slot, ref, p.heroId]);
  }
  // What the server's own minute does, with nobody logged in (minute_run.test.mjs holds the clock itself).
  const [{ parts }] = await sql(`select public.tick_parts()::text parts`);
  assert.match(parts, /junk_settle/);
  await sql(`select public.junk_settle()`);
  await sql(`select public.junk_settle()`);
  const got = await sql(`select item_id, count(*)::int n from public.inventory where character_id = $1 and item_id in ('tool_hammer_1', 'tool_axe_1') group by 1 order by 1`, [p.heroId]);
  assert.deepEqual(got, [{ item_id: 'tool_axe_1', n: 1 }, { item_id: 'tool_hammer_1', n: 1 }]);
});
