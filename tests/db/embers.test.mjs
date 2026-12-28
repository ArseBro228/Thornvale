// The Day's Embers: ten kinds of deeds, each counts once a day; three light the ember of the day, five embers in a week open the
// hearth chest. Two requests at the same moment are in embers_queue.test.mjs.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const one = async (q, v = []) => Object.values((await sql(q, v))[0] ?? { x: undefined })[0];
const code = (k) => (e) => { assert.equal(JSON.parse(e.details ?? '{}').k, k, e.message); return true; };
const BIT = { bounty: 1, court: 2, ruler: 4, make: 8, cook: 16, gather: 32, town: 64, king: 128, company: 256, own: 512 };

/** A sworn hero of level 30 (or another) who stands at such a building. */
async function hero(name, { level = 30, side = 'varnholt', at = 'gate', city = 'hearthmoor' } = {}) {
  const p = await Player.create(name);
  await sql(`update public.characters set level = $2, side = $3, gold = 1000, class = 'warden' where id = $1`, [p.heroId, level, side]);
  await stand(p, at, city);
  return p;
}
async function stand(p, kind, city = 'hearthmoor') {
  await sql(`update public.characters set location = $2, action = null, walk_to = null where id = $1`, [p.heroId, city]);
  // A new place begins at its gate, so the building goes in an update of its own.
  await sql(`update public.characters set city_spot = (select id from public.city_spots where city = $2 and (kind = $3 or station = $3 or npc = $3) order by id limit 1) where id = $1`, [p.heroId, city, kind]);
}
const row = async (p) => (await sql(`select day::text, done, week::text, days, chest::text, total from public.hero_embers where character_id = $1`, [p.heroId]))[0];
const done = async (p) => (await row(p))?.done ?? 0;
const doIt = (p, ...acts) => sql(`select public.ember_do($1, x) from unnest($2::text[]) with ordinality u(x, n) order by n`, [p.heroId, acts]);
const purse = async (p) => { const h = await p.hero(); return { gold: h.gold, xp: Number(await one(`select coalesce(sum(public.xp_to_next(l)), 0) from generate_series(1, $1::int - 1) l`, [h.level])) + h.xp }; };
const shown = async (p) => (await p.call('get_my_state')).embers;
const lines = async (p, like) => (await sql(`select body from public.adventure_log where character_id = $1 and body like $2 order by id`, [p.heroId, like])).map((r) => r.body);

/** The court's clock at this moment instead of the real one: day and week follow from it. */
async function clock(at) {
  await sql(`create or replace function public.court_day() returns date language plpgsql stable as $$
    begin return (current_setting('test.now')::timestamptz at time zone 'Europe/Kyiv')::date; end $$`);
  await sql(`select set_config('test.now', $1, true)`, [at]);
}

test('the panel knows the same ten deeds, and when the Leviathan comes up', async () => {
  const { DEEDS, leviathanAt } = await import('../../src/lib/deeds.ts');
  assert.deepEqual(Object.fromEntries(DEEDS.map((d) => [d.id, d.bit])), BIT);
  const told = { own: ['perk', 'auction'], company: ['company', 'duel'] };       // the names under which the server hears of them
  for (const d of DEEDS) for (const act of told[d.id] ?? [d.id]) assert.equal(await one('select public.ember_bit($1)', [act]), d.bit, act);
  for (let t = Date.parse('2026-12-28T00:00:00Z'), i = 0; i < 40; i++, t += 3_333_333) {
    const [next, before] = [leviathanAt(t), leviathanAt(t) - 1000].map((x) => one('select public.leviathan_no($1)::int', [new Date(x).toISOString()]));
    assert.equal(await before, null, 'a second earlier the sea is calm');
    assert.equal(await next, Math.floor(leviathanAt(t) / 21600_000));
    assert.ok(leviathanAt(t) > t && leviathanAt(t) - t <= 21600_000);
  }
});

// ---------------------------------------------------------------- the ten deeds, each done as a player does it

test('answering a bounty', async () => {
  const p = await hero('Embbounty', { at: 'board' });
  const q = await one(`select id from public.quests where npc = 'board' order by id limit 1`);
  await sql(`insert into public.character_quests (character_id, quest_id, status, progress) select $1, id, 'ready', need from public.quests where id = $2`, [p.heroId, q]);
  await p.call('claim_quest', { p_id: q });
  assert.equal(await done(p), BIT.bounty);
});

test('serving the crown', async () => {
  const p = await Player.create('Embcrown');
  const [s] = await sql(`select id, city from public.city_spots where kind = 'court' and npc = 'varnholt'`);
  await sql(`update public.characters set level = 30, side = 'varnholt', location = $2 where id = $1`, [p.heroId, s.city]);
  await sql(`update public.characters set city_spot = $2 where id = $1`, [p.heroId, s.id]);
  await sql(`insert into public.character_court (character_id, task_id, pkey, side, status, progress, need) values ($1, 'd_stores', public.court_key('daily'), 'varnholt', 'ready', 12, 12)`, [p.heroId]);
  await p.call('court_claim', { p_task: 'd_stores' });
  assert.equal(await done(p), BIT.court);
});

test('bringing down a ruler or a guardian, with a task of the court or without', async () => {
  const p = await hero('Embruler');
  const boss = await one(`select id from public.monsters where kind = 'boss' order by id limit 1`), wolf = await one(`select id from public.monsters where kind = 'normal' order by id limit 1`);
  const kills = (ks) => sql('select public.kill_credit($1, $2)', [p.heroId, JSON.stringify(ks)]);
  await kills({ [wolf]: 3 });
  assert.equal(await row(p), undefined, 'ordinary monsters are no such deed');
  await sql('select public.court_kills($1, null)', [p.heroId]);
  await kills({ [wolf]: 1, [boss]: 1 });
  assert.equal(await done(p), BIT.ruler);
});

test('a ruler beaten in a fight', async (t) => {
  // battle_conclude() tells the court of the monster that was fought since 0326.
  if (!/court_kills\(/.test(await one(`select prosrc from pg_proc where proname = 'battle_conclude'`))) return t.skip('needs 0326');
  const m = (await sql(`select m.id, m.zone_id from public.monsters m join public.zones z on z.id = m.zone_id where m.kind = 'boss' and z.dungeon is null and m.level >= 10 order by m.level, m.id limit 1`))[0];
  const p = await hero('Embfight', { level: 60 });
  await sql(`update public.characters set location = $2, city_spot = null, str = 900, vit = 900 where id = $1`, [p.heroId, m.zone_id]);
  await sql(`select public.set_hp($1, 1000000)`, [p.heroId]);
  await p.call('start_fight', { p_monster: m.id });
  for (let i = 0; i < 60; i++) {
    await sql(`update public.battles set monster_hp = least(monster_hp, 1), hero_hp = hero_max_hp where character_id = $1 and status = 'active'`, [p.heroId]);
    if ((await p.call('fight_action', { p_action: 'attack' })).status !== 'active') break;
  }
  assert.equal(await one(`select status from public.battles where character_id = $1 order by id desc limit 1`, [p.heroId]), 'won');
  assert.equal(await done(p) & BIT.ruler, BIT.ruler);
});

test('making something and cooking something are two deeds, and a pot is one of them', async () => {
  const p = await hero('Embmaker', { at: 'general' });
  await sql(`select public.res_add($1::uuid, 'ore_1', 30)`, [p.heroId]);
  await sql('update public.characters set gold = 100000 where id = $1', [p.heroId]);
  await p.call('craft', { p_recipe: 'r_ingot_1', p_times: 2 });
  await sql(`update public.characters set action_started_at = now() - interval '1 day', action_ends_at = now() - interval '1 second' where id = $1`, [p.heroId]);
  await sql('select public.craft_finish($1)', [p.heroId]);
  assert.equal((await p.hero()).craft_last.n, 2);
  assert.equal(await done(p), BIT.make);

  const c = await hero('Embcook', { at: 'kitchen' }), stew = { ing_barley: 2, ing_turnips: 1, ing_well_water: 1, ing_rock_salt: 1 };
  for (const [k, n] of Object.entries(stew)) await sql('select public.res_add($1::uuid, $2::text, $3::int)', [c.heroId, k, n]);
  await c.cook({ p_items: stew, p_method: 'stew' });
  assert.equal(await done(c), BIT.cook);
});

test('gathering', async () => {
  const p = await hero('Embgather');
  await p.moveTo('g_herbs_hearthmoor_vale');
  await p.call('gather', { p_times: 1 });
  await sql(`update public.characters set action_started_at = now() - interval '1 hour', action_ends_at = now() - interval '1 second' where id = $1`, [p.heroId]);
  await sql('select public.gather_finish($1)', [p.heroId]);
  assert.equal(await done(p), BIT.gather);
});

test('filling an order of a town', async () => {
  const p = await hero('Embtown', { at: 'melee' });
  await sql(`insert into public.character_proficiencies (character_id, prof_id, xp) select $1, id, public.prof_xp_for(30) from public.proficiencies on conflict (character_id, prof_id) do update set xp = excluded.xp`, [p.heroId]);
  await p.call('town_orders_state');
  // An order for material: the simplest one to have in the bag.
  const id = await one(`update public.town_orders set kind = 'resource', what = 'ore_1', qty = 5 where id = (select min(id) from public.town_orders where character_id = $1) returning id`, [p.heroId]);
  await sql(`select public.res_add($1::uuid, 'ore_1', 5)`, [p.heroId]);
  await p.call('town_order_fill', { p_id: id });
  assert.equal(await done(p), BIT.town);
});

test('wounding the Briar King', async () => {
  const p = await hero('Embking');
  await p.call('attack_boss');
  assert.equal(await done(p), BIT.king);
});

test('fighting side by side counts for everybody who was in it, won or lost; alone it does not', async () => {
  const ps = [await hero('Embsidea', { level: 14 }), await hero('Embsideb', { level: 14 })], [a, b] = ps, ids = ps.map((p) => p.heroId);
  await sql(`update public.characters set location = 'mossy_hollow', city_spot = null, str = 80, vit = 200 where id = any($1)`, [ids]);
  await sql(`select public.set_hp(id, 1000000) from unnest($1::uuid[]) id`, [ids]);
  const party = await one('insert into public.parties (leader_id) values ($1) returning id', [a.heroId]);
  await sql('insert into public.party_members (party_id, character_id) select $1, unnest($2::uuid[])', [party, ids]);
  await a.call('party_start_fight', { p_monster: 'bramble_wolf' });
  assert.equal(await row(a), undefined, 'not for the beginning');
  const g = await one('select max(group_id) from public.battles where character_id = $1', [a.heroId]);
  // One of them falls on the way.
  await sql(`select public.battle_conclude(jsonb_populate_record(x, '{"status": "lost", "hero_hp": 0}')) from public.battles x where group_id = $1 and character_id = $2`, [g, b.heroId]);
  await sql(`select public.party_finish(x, 'won') from public.party_fights x where id = $1`, [g]);
  assert.deepEqual([await done(a), await done(b)], [BIT.company, BIT.company]);

  const c = await hero('Embalone', { level: 14 });
  await sql(`update public.characters set location = 'mossy_hollow', city_spot = null, str = 200, vit = 200 where id = $1`, [c.heroId]);
  await c.call('start_fight', { p_monster: 'thornrat' });
  await sql(`select public.battle_conclude(jsonb_populate_record(x, '{"status": "won"}')) from public.battles x where character_id = $1 and status = 'active'`, [c.heroId]);
  assert.equal(await row(c), undefined);
});

test('a duel counts for both', async () => {
  const [a, b] = [await hero('Embduela'), await hero('Embduelb')];
  const id = await a.call('pvp_challenge', { p_target: b.heroId });
  await b.call('pvp_accept', { p_id: id });
  await a.call('pvp_act', { p_id: id, p_action: 'yield' });
  assert.deepEqual([await done(a), await done(b)], [BIT.company, BIT.company]);
});

test('learning a passive, and selling or buying at the auction house, is the tenth', async () => {
  const a = await hero('Embseller', { at: 'auction' }), b = await hero('Embbuyer', { at: 'auction' }), c = await hero('Embbulk', { at: 'auction' });
  await sql('update public.characters set gold = 100000 where id = any($1)', [[a.heroId, b.heroId, c.heroId]]);
  const i = await one(`insert into public.inventory (character_id, item_id, rarity) values ($1, 'shop_heavy_chest_5', 'rare') returning id`, [a.heroId]);
  const l = await a.call('auction_list', { p_inventory_id: i, p_price: 10, p_scope: 'global' });
  assert.equal(await done(a), BIT.own);
  await b.call('auction_buy', { p_listing: l });
  assert.equal(await done(b), BIT.own);
  await sql(`select public.res_add($1::uuid, 'ore_1', 5)`, [a.heroId]);
  const r = await a.call('auction_list_resource', { p_res: 'ore_1', p_qty: 5, p_unit_price: 2 });
  await c.call('auction_buy_resource', { p_listing: r, p_qty: 5 });
  assert.equal(await done(c), BIT.own);

  const d = await hero('Emblearner');
  await sql('update public.characters set bonus_perk_points = 3 where id = $1', [d.heroId]);
  const start = await one('select public.web_start_of(c) from public.characters c where id = $1', [d.heroId]);
  const near = await one(`select p.id from public.perks p join public.perks s on s.id = $1 where p.class = 'web' and (p.id = any(s.links) or s.id = any(p.links)) and p.req_start is null and coalesce(p.kind, '') <> 'start' order by p.id limit 1`, [start]);
  await d.call('learn_perk', { p_perk: near });
  assert.equal(await done(d), BIT.own);
});

// ---------------------------------------------------------------- the ember and the chest

test('the third deed of the day lights the ember and pays once; the same deed twice is one', async () => {
  const p = await hero('Embthree', { level: 60 }), before = await purse(p);
  await doIt(p, 'gather', 'gather', 'cook', 'gather', 'cook');
  assert.equal(await done(p), BIT.gather | BIT.cook);
  assert.deepEqual(await purse(p), before, 'two deeds pay nothing');
  await doIt(p, 'king');
  assert.deepEqual(await purse(p), { gold: before.gold + 2190, xp: before.xp + 2904 }, 'six fights in gold, four wins in XP');
  assert.deepEqual(await lines(p, 'Three deeds%'), ['Three deeds, one ember. +2190 gold, +2904 XP. Embers this week: 1 of 5.']);
  await doIt(p, 'bounty', 'court', 'town', 'king', 'duel', 'perk', 'make', 'ruler');
  assert.deepEqual(await purse(p), { gold: before.gold + 2190, xp: before.xp + 2904 }, 'one ember a day');
  const e = await row(p);
  assert.deepEqual([e.done, e.total, e.chest], [1023, 1, null]);
  assert.deepEqual([e.day, e.week], [await one('select public.court_day()::text'), await one(`select public.court_key('weekly')::text`)]);
});

test('what is no deed, a hero of the isle, a hero of the test lab: nothing', async () => {
  const p = await hero('Embnone'), isle = await Player.create('Embisle'), bot = await hero('Embbot');
  await sql(`insert into public.lab_bots (character_id, user_id, n) values ($1, $2, 1)`, [bot.heroId, bot.userId]);
  await doIt(p, 'craft', 'party', 'mail', 'level', 'nonsense'); await doIt(isle, 'gather', 'cook', 'king'); await doIt(bot, 'gather', 'cook', 'king');
  await sql(`select public.ember_do($1, null)`, [p.heroId]);
  for (const x of [p, isle, bot]) assert.equal(await row(x), undefined);
  assert.equal(await shown(isle), null, 'the panel is for the sworn');
  assert.equal((await shown(p)).done, 0);
});

test('a week of embers: the days, the chest, and a new week, by the clock of the court', async () => {
  const p = await hero('Embweek', { level: 30 });
  // Monday 2026-12-07, half past midnight in Kyiv: in Greenwich it is still Sunday.
  await clock('2026-12-06T22:30:00Z');
  assert.equal(await one(`select public.court_key('weekly')::text`), '2026-12-07');
  await doIt(p, 'gather', 'cook', 'king');
  assert.deepEqual(await row(p), { day: '2026-12-07', done: 176, week: '2026-12-07', days: 1, chest: null, total: 1 });
  await assert.rejects(p.call('ember_chest'), code('e_ember_chest'));
  // Tuesday brings two deeds and no ember, Wednesday is missed: nothing is lost by it.
  await clock('2026-12-08T10:00:00Z');
  assert.deepEqual([(await shown(p)).done, (await shown(p)).days, (await shown(p)).today], [0, 1, 2], 'the deeds of yesterday are gone, its ember burns');
  await doIt(p, 'gather', 'cook');
  for (const d of ['10', '11', '12', '13']) { await clock(`2026-12-${d}T20:59:00Z`); await doIt(p, 'gather', 'cook', 'town'); }
  let e = await row(p);
  assert.deepEqual([e.days, e.total, e.week], [0b1111001, 5, '2026-12-07']);
  const s = await shown(p);
  assert.deepEqual([s.waits, s.opened, s.today, s.week, s.need], [true, false, 7, 5, 3]);
  assert.equal(new Date(s.week_ends).toISOString(), '2026-12-13T22:00:00.000Z', 'Sunday midnight in Kyiv');

  // The chest: forty fights in gold, as many wins of two thirds in XP, a piece and a cipher.
  await sql(`delete from public.inventory where character_id = $1`, [p.heroId]);
  const before = await purse(p), got = await p.call('ember_chest');
  assert.deepEqual([got.gold, got.xp, got.cipher], [7400, 9760, 1]);
  assert.deepEqual(await purse(p), { gold: before.gold + 7400, xp: before.xp + 9760 });
  assert.equal(await one(`select qty from public.character_resources where character_id = $1 and resource_id = 'charter_1'`, [p.heroId]), 1);
  const bag = await sql(`select t.min_level, t.name from public.inventory i join public.item_templates t on t.id = i.item_id where i.character_id = $1`, [p.heroId]), [piece] = bag;
  assert.ok(bag.length === 1 && piece.min_level <= 30 && got.item.includes(piece.name), JSON.stringify([bag, got.item]));
  assert.match((await lines(p, 'You open the hearth chest%'))[0], /^You open the hearth chest of the week: 7400 gold, 9760 XP, .+, 1 Guild Cipher\.$/);
  await assert.rejects(p.call('ember_chest'), code('e_ember_chest'), 'once');
  assert.deepEqual([(await shown(p)).waits, (await shown(p)).opened], [false, true]);

  // Two seconds past midnight it is Monday: everything begins again, and the sixth ember of a week opens nothing.
  await clock('2026-12-13T22:00:02Z');
  assert.deepEqual([(await shown(p)).days, (await shown(p)).opened, (await shown(p)).waits], [0, false, false]);
  await doIt(p, 'gather', 'cook', 'town');
  e = await row(p);
  assert.deepEqual([e.week, e.days, e.total, e.chest], ['2026-12-14', 1, 6, '2026-12-07']);
});

test('the change to summer time and back moves neither day nor week', async () => {
  const p = await hero('Embsummer');
  // Sunday 2027-03-28 has 23 hours in Kyiv, Sunday 2027-10-31 has 25.
  for (const [sunday, first, last, next] of [
    ['2027-03-28', '2027-03-27T22:00:01Z', '2027-03-28T20:59:59Z', '2027-03-28T21:00:00Z'],
    ['2027-10-31', '2027-10-30T21:00:01Z', '2027-10-31T21:59:59Z', '2027-10-31T22:00:00Z']]) {
    await clock(first);
    await doIt(p, 'gather', 'cook');
    await clock(last);
    assert.equal(new Date((await shown(p)).day_ends).toISOString(), next.replace('Z', '.000Z'));
    assert.equal((await shown(p)).done, BIT.gather | BIT.cook, `${sunday}: the same day from its first second to its last`);
    await doIt(p, 'king');
    assert.deepEqual([(await row(p)).day, (await row(p)).days], [sunday, 64]);
    await clock(next);
    assert.deepEqual([(await shown(p)).done, (await shown(p)).days, (await shown(p)).today], [0, 0, 1]);
  }
  assert.equal((await row(p)).total, 2);
});

test('a chest that nobody opened opens by itself with the first deed of the next week, and a full bag is no loss', async () => {
  const p = await hero('Emblate');
  await clock('2026-12-20T12:00:00Z');
  await sql(`insert into public.hero_embers (character_id, day, done, week, days, total) values ($1, '2026-12-20', 176, '2026-12-14', 124, 5)`, [p.heroId]);
  await clock('2026-12-23T12:00:00Z');
  assert.deepEqual([(await shown(p)).waits, (await shown(p)).days], [true, 0], 'it still waits on Wednesday');
  // Not a slot left in either bag.
  await sql(`insert into public.inventory (character_id, item_id) select $1, 'worn_belt' from generate_series(1, 400)`, [p.heroId]);
  await sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, 'ore_1', public.res_cap($1)) on conflict (character_id, resource_id) do update set qty = excluded.qty`, [p.heroId]);
  await assert.rejects(p.call('ember_chest'), code('e_make_room_in_bag'));
  const before = await purse(p), n = await one('select count(*)::int from public.inventory where character_id = $1', [p.heroId]);
  await doIt(p, 'gather');
  const now = await purse(p);
  assert.ok(now.gold > before.gold + 7400 + 300, 'the piece and the cipher that found no room are paid in gold');
  assert.equal(await one(`select count(*)::int from public.character_resources where character_id = $1 and resource_id = 'charter_1'`, [p.heroId]), 0);
  assert.equal(now.xp, before.xp + 9760);
  assert.equal(await one('select count(*)::int from public.inventory where character_id = $1', [p.heroId]), n);
  assert.deepEqual(await row(p), { day: '2026-12-23', done: 32, week: '2026-12-21', days: 0, chest: '2026-12-14', total: 5 });
  await doIt(p, 'cook');
  assert.deepEqual(await purse(p), now, 'once');
  await assert.rejects(p.call('ember_chest'), code('e_ember_chest'));
});

test('no room for the cipher: the chest stays shut until there is, and the one that opens by itself pays it in gold', async () => {
  const p = await hero('Embfull');
  await sql(`insert into public.hero_embers (character_id, day, week, days, total) values ($1, public.court_day(), public.court_key('weekly'), 31, 5)`, [p.heroId]);
  await sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, 'ore_1', public.res_cap($1)) on conflict (character_id, resource_id) do update set qty = excluded.qty`, [p.heroId]);
  await assert.rejects(p.call('ember_chest'), code('e_make_room_in_resource_2'));
  await sql(`delete from public.character_resources where character_id = $1`, [p.heroId]);
  assert.equal((await p.call('ember_chest')).cipher, 1);
  await sql(`update public.character_resources set qty = public.res_cap($1) where character_id = $1`, [p.heroId]);
  await sql(`update public.hero_embers set week = week - 7, days = 31, chest = null where character_id = $1`, [p.heroId]);
  const { gold } = await purse(p);
  await doIt(p, 'gather');
  assert.equal((await purse(p)).gold, gold + 7400 + 300);
  assert.match((await lines(p, 'You open the hearth chest%')).at(-1), /: 7700 gold, 9760 XP, [^,]+\.$/);
});

test('a request from before midnight that ends after it counts for the new day, and nothing goes back', async () => {
  const p = await hero('Emblatecall');
  await clock('2026-12-13T21:59:59Z');   // Sunday, the last second
  await sql(`insert into public.hero_embers (character_id, day, done, week, days, total) values ($1, '2026-12-14', 48, '2026-12-14', 0, 0)`, [p.heroId]);   // Monday's have been here
  await doIt(p, 'king');
  assert.deepEqual(await row(p), { day: '2026-12-14', done: 176, week: '2026-12-14', days: 1, chest: null, total: 1 });
});

test('the numbers of the ember stand in the state and in combat_tune', async () => {
  const p = await hero('Embnumbers', { level: 60 });
  let s = await shown(p);
  assert.deepEqual([s.pay, s.chest, s.need, s.week], [[2190, 2904], [14600, 19360], 3, 5]);
  assert.equal(new Date(s.day_ends).getTime(), new Date(await one(`select public.court_ends('daily')`)).getTime());
  await sql(`update public.combat_tune set val = 2 where key = 'ember_need'`);
  await doIt(p, 'gather', 'cook');
  s = await shown(p);
  assert.deepEqual([s.need, s.days], [2, 1 << (s.today - 1)]);
});

test('a repeated press of the button answers the same and pays once', async () => {
  const p = await hero('Embtwice');
  await sql(`insert into public.hero_embers (character_id, day, week, days, total) values ($1, public.court_day(), public.court_key('weekly'), 31, 5)`, [p.heroId]);
  const before = await purse(p), press = () => p.call('play', { p: JSON.stringify({ k: 'ember-chest-once', i: 'tab-1', n: 1, t: Date.now(), c: [{ f: 'ember_chest', g: 'a' }, { f: 'get_my_state', g: 'a' }] }) });
  const [a, b] = [await press(), await press()];
  assert.ok(a.r[0].d?.gold > 0, JSON.stringify(a.r[0]).slice(0, 300));
  assert.deepEqual(b.r[0].d, a.r[0].d);
  assert.equal(b.dup, true);
  assert.equal((await purse(p)).gold, before.gold + a.r[0].d.gold);
});

test('the inner functions and the table are not for players', async () => {
  const p = await hero('Embsneak');
  await assert.rejects(p.call('ember_do', { cid: p.heroId, p_act: 'king' }), /permission denied/);
  await assert.rejects(p.call('ember_chest_pay', { cid: p.heroId, lv: 70, w: '2026-12-14' }), /permission denied/);
  for (const r of ['anon', 'authenticated']) assert.equal(await one(`select has_table_privilege($1, 'public.hero_embers', 'select, insert, update, delete')`, [r]), false);
  await assert.rejects(p.call('ember_chest'), code('e_ember_chest'));
});
