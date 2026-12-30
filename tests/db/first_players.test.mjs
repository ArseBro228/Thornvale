// v0.45.2 (0388): the rarity Secret and the mount "Exclusive sorries for first players": a design of the Free Forge, one for every hero.
// The migration ran when this database had no heroes, so its block is run again here with some around.
import { test, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { useDb, Player, GameError, sql, db } from './helpers.mjs';

useDb();

const NAME = 'Exclusive sorries for first players';
const block = /^do \$gift\$[^]*?^end \$gift\$;$/m.exec(readFileSync(new URL('../../supabase/migrations/0388_first_players_gift.sql', import.meta.url), 'utf8'))[0];
const one = async (q, a = []) => (await sql(q, a))[0];
const val = async (q, a = []) => Object.values((await one(q, a)) ?? {})[0];
const num = async (q, a = []) => Number(await val(q, a));
const copies = (who) => sql(`select i.* from public.inventory i join public.item_templates t on t.id = i.item_id where i.character_id = $1 and t.name = $2`, [who.heroId, NAME]);
const code = (e) => { assert.ok(e instanceof GameError, String(e)); try { return JSON.parse(e.details ?? '{}').k; } catch { return e.message; } };
const fails = (promise, k) => assert.rejects(promise, (e) => { assert.equal(code(e), k, e.message); return true; }, `not refused: ${k}`);
/** The release, as if the mount had not been there: every hero of this test counts as a first player. */
async function release() {
  await sql('delete from public.forge_designs');
  await sql(`delete from public.item_templates where id like 'forge~%'`);
  await db.query(block);
}

let boss, p, q, bot;
beforeEach(async () => {
  boss = await Player.create('Keeperone'); p = await Player.create('Playerone'); q = await Player.create('Playertwo'); bot = await Player.create('Labhero');
  await sql(`insert into public.admins (user_id, added_by) values ($1, 'test')`, [boss.userId]);
  await sql('insert into public.lab_bots (character_id, user_id, n) values ($1, $2, 1)', [bot.heroId, bot.userId]);
  await sql(`update public.characters set level = 30, gold = 1000 where id = $1`, [q.heroId]);
});

test('the update itself puts the mount into the Free Forge', async () => {
  const [d] = (await boss.call('admin_forge_list')).filter((x) => x.item.name === NAME);
  assert.deepEqual([d.item.rarity, d.item.slot, d.item.min_level, d.item.forge.bound, d.created_by, d.retired, d.max_copies], ['secret', 'mount', 25, true, 'v0.45.2', false, null]);
  assert.deepEqual([Number(d.item.mount_speed), d.item.capacity, d.item.res_capacity, d.base_name], [3, 27, 2700, 'Thornbred Charger']);
});

test('every hero gets one, the heroes of the test lab none, and a second run gives nothing more', async () => {
  await release();
  for (const h of [boss, p, q]) {
    const c = await copies(h);
    assert.equal(c.length, 1);
    assert.deepEqual([c[0].rarity, c[0].locked, c[0].equipped, c[0].bonus, c[0].durability, c[0].quality], ['secret', true, false, {}, null, 'normal']);
    assert.equal(await val('select body from public.adventure_log where character_id = $1 order by id desc limit 1', [h.heroId]), `The keepers of Thornvale gave you ${NAME}.`);
  }
  assert.equal((await copies(bot)).length, 0);
  const heroes = await num('select count(*) from public.characters') - 1;
  assert.deepEqual([await num('select count(*) from public.forge_gifts'), await num('select count(distinct character_id) from public.forge_gifts')], [heroes, heroes]);
  assert.equal(await val(`select target_name from public.admin_actions where action = 'forge_give' order by id desc limit 1`), `everyone (${heroes})`);
  await db.query(block);
  assert.deepEqual([await num('select count(*) from public.forge_designs'), await num('select count(*) from public.forge_gifts'), (await copies(p)).length], [1, heroes, 1]);
});

test('it is ridden from level 25 on, faster than a Fen Courser and slower than the best horse', async () => {
  await release();
  const [i] = await copies(p), room = () => num('select public.bag_capacity($1)', [p.heroId]), before = await room();
  const wear = (level) => sql('update public.characters set level = $2 where id = $1', [p.heroId, level]).then(() => p.call('equip_item', { p_inventory_id: i.id }));
  for (const level of [1, 24]) await fails(wear(level), 'e_need_level_for_that');
  assert.deepEqual([(await copies(p))[0].equip_slot, await room()], [null, before]);
  await wear(25);
  assert.equal((await copies(p))[0].equip_slot, 'mount');
  assert.equal(await room() - before, 27);
  const speed = (id) => num('select mount_speed from public.item_templates where id = $1', [id]);
  assert.ok(3 > await speed('fen_courser') && 3 < await speed('thornbred'));
});

test('it stays with its hero: not unlocked, dropped, sold, taken apart, listed, traded or sent', async () => {
  await release();
  const [i] = await copies(q), at = async (kind, ...who) => {
    const id = await val(`select id from public.city_spots where city = 'hearthmoor' and kind = $1 limit 1`, [kind]);
    for (const w of who) { await w.moveTo('hearthmoor'); await sql('update public.characters set city_spot = $2, action = null where id = $1', [w.heroId, id]); }
  };
  await fails(q.call('lock_item', { p_inventory_id: i.id, p_locked: false }), 'e_forge_bound');
  await fails(q.call('drop_item', { p_inv: i.id }), 'e_locked_2');
  const said = {}, tries = async (k, promise) => { said[k] = await promise.then((r) => JSON.stringify(r), (e) => code(e)); };
  await at('junk', q);
  await tries('sell', q.call('sell_items', { p_ids: [i.id] }));
  await tries('sell one', q.call('sell_item', { p_inventory_id: i.id }));
  await tries('apart', q.call('dismantle_items', { p_ids: [i.id] }));
  await at('auction', q);
  await tries('list', q.call('auction_list', { p_inventory_id: i.id, p_price: 100 }));
  await at('gate', p, q);
  const t = await q.call('trade_open', { p_char: p.heroId });
  await p.call('trade_open', { p_char: q.heroId });
  await tries('trade', q.call('trade_set', { p_trade: t.id, p_items: [i.id], p_gold: 0 }));
  await tries('send', q.call('mail_send', { p_to: 'Playerone', p_subject: 'Yours', p_body: '', p_post: 'hearthmoor', p_items: [i.id] }));
  assert.deepEqual(said, { sell: 'e_nothing_sell_equipped_locked', 'sell one': 'e_that_item_locked_unlock', apart: 'e_locked_2', list: 'e_that_item_locked_unlock',
    trade: 'e_trade_bad_items', send: 'e_mail_bad_items' });
  assert.equal((await copies(q)).length, 1);
});

test('an admin changes it in the Free Forge and every copy follows, still secret', async () => {
  await release();
  const [d] = await boss.call('admin_forge_list');
  assert.deepEqual([d.made, d.holders], [3, 3].map(() => d.made));
  const { mount_speed: _, ...rest } = d.item;
  const after = await boss.call('admin_forge_save', { p_design: { ...rest, base: d.base_id, bonus: {}, typed: d.item.forge.typed, bound: true, mount_speed: 5, capacity: 40 }, p_id: d.id });
  assert.deepEqual([after.item.rarity, Number(after.item.mount_speed), after.item.capacity, after.item.name], ['secret', 5, 40, NAME]);
  const [i] = await copies(p);
  assert.deepEqual([i.rarity, i.locked], ['secret', true]);
  // and who starts later can still be given one by hand
  const late = await Player.create('Latecomer');
  assert.equal((await copies(late)).length, 0);
  await boss.call('admin_forge_give', { p_design: d.id, p_heroes: [late.heroId], p_count: 1 });
  assert.equal((await copies(late))[0].rarity, 'secret');
});

test('secret stands above mythical, and only the Free Forge can make it', async () => {
  const rank = (r) => num('select public.rarity_rank($1)', [r]);
  assert.ok(await rank('secret') > await rank('mythical'));
  assert.deepEqual([await val(`select public.rarity_next('mythical')`), await val(`select public.rarity_next('secret')`)], ['mythical', 'secret']);
  await fails(boss.call('admin_give_item', { p_char: p.heroId, p_item: 'shop_heavy_chest_5', p_count: 1, p_random: false, p_rarity: 'secret' }), 'e_unknown_rarity');
  const m = await boss.call('admin_forge_defaults', { p_base: 'shop_heavy_chest_5', p_rarity: 'mythical' }), s = await boss.call('admin_forge_defaults', { p_base: 'shop_heavy_chest_5', p_rarity: 'secret' });
  assert.ok(s.nums.def > m.nums.def, `${s.nums.def} is not above ${m.nums.def}`);
  assert.deepEqual([Object.keys(m.lines).length, Object.keys(s.lines).length], [4, 5]);
  assert.equal(await num(`select count(*) from public.item_templates where rarity = 'secret' and base_id is null`), 0);
});
