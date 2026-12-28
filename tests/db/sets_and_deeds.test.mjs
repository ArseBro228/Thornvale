// v0342: saved sets of gear (gearset_*) and deeds with their titles (deeds_state, deeds_seal, title_wear).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql, db } from './helpers.mjs';

useDb();

const one = async (q, v = []) => Object.values((await sql(q, v))[0] ?? { x: undefined })[0];
const give = async (p, item, slot = null) => Number(await one(`insert into public.inventory (character_id, item_id, equipped, equip_slot) values ($1, $2, $3, $4) returning id`, [p.heroId, item, !!slot, slot]));
const worn = async (p) => Object.fromEntries((await sql(`select equip_slot, id::int from public.inventory where character_id = $1 and equip_slot is not null order by equip_slot`, [p.heroId])).map((r) => [r.equip_slot, r.id]));
const strip = (p) => sql(`update public.inventory set equip_slot = null where character_id = $1`, [p.heroId]);
const skills = async (p) => (await sql(`select skill_id, sigils from public.character_skills where character_id = $1 and equipped order by skill_id`, [p.heroId])).map((r) => [r.skill_id, ...r.sigils]);
const why = (r) => Object.fromEntries(r.missing.map((m) => [m.name, m.w]));

/** A hero with nothing but what the test gives. */
async function hero(name, level = 20) {
  const p = await Player.create(name);
  await sql(`update public.characters set level = $2, class = 'warden', str = 60, agi = 60, intellect = 60 where id = $1`, [p.heroId, level]);
  await sql(`delete from public.inventory where character_id = $1`, [p.heroId]);
  await sql(`delete from public.character_skills where character_id = $1`, [p.heroId]);
  return p;
}

test('a set is what is worn, the skills with their sigils and the belt, and it comes back as it was', async () => {
  const p = await hero('Setkeeper');
  const [head, ringA, ringB, sword, shield, axe] = [await give(p, 'head_t1', 'head'), await give(p, 'craft_might_1', 'ring1'), await give(p, 'craft_might_1', 'ring2'),
    await give(p, 'chapel_mace', 'hand1'), await give(p, 'shop_shield_1', 'hand2'), await give(p, 'tool_axe_1', 'tool_axe')];
  await sql(`insert into public.hero_sigils (character_id, sigil) values ($1, 'swift')`, [p.heroId]);
  await sql(`insert into public.character_skills (character_id, skill_id, equipped, sigils) values ($1, 'bash', true, '{swift}'), ($1, 'rally', false, '{}')`, [p.heroId]);
  await p.call('equip_belt', { p_id: 'bandage' });
  const page = await p.call('gearset_save', { p_no: 1, p_tag: '  My   Hunt ' });
  assert.equal(page.max, 3);
  assert.deepEqual(page.sets.map((s) => [s.no, s.tag, s.gear.head.id, s.skills[0].id, s.belt.heal]), [[1, 'My Hunt', head, 'bash', 'bandage']]);

  // something quite different: another weapon in both hands, the rings the other way round, another skill, no belt
  await strip(p);
  const maul = await give(p, 'borrowed_spade', 'hand1'), cap = await give(p, 'shop_mask_1', 'head'), chain = await give(p, 'heartwood_charm', 'necklace');
  await sql(`update public.inventory set equip_slot = 'ring2' where id = $1`, [ringA]);
  await sql(`update public.inventory set equip_slot = 'ring1' where id = $1`, [ringB]);
  await sql(`update public.character_skills set equipped = skill_id = 'rally', sigils = '{}' where character_id = $1`, [p.heroId]);
  await p.call('equip_belt', { p_id: null, p_slot: 'heal' });

  const r = await p.call('gearset_wear', { p_no: 1 });
  assert.deepEqual(await worn(p), { hand1: sword, hand2: shield, head, ring1: ringA, ring2: ringB, tool_axe: axe }, 'every piece in its old place, and what the set does not have is off');
  assert.deepEqual([r.on, r.of, r.skills, r.skills_of], [6, 6, 1, 1]);
  assert.deepEqual(await skills(p), [['bash', 'swift']]);
  assert.equal(await one(`select consumable_id from public.character_belt where character_id = $1`, [p.heroId]), 'bandage');
  for (const id of [maul, cap, chain]) assert.equal(await one(`select equipped from public.inventory where id = $1`, [id]), false);

  // what was worn before is not lost: it is set 0, and goes back and forth
  assert.deepEqual((await p.call('gearset_state')).sets.map((s) => s.no), [0, 1]);
  assert.deepEqual([r.before.no, r.before.gear.hand1.id], [0, maul]);
  assert.equal((await p.call('gearset_wear', { p_no: 1 })).before, null);
  assert.equal((await p.call('gearset_state')).sets[0].gear.hand1.id, maul, 'the same set once more changes nothing');
  await p.call('gearset_wear', { p_no: 0 });
  assert.deepEqual(await worn(p), { hand1: maul, head: cap, necklace: chain, ring1: ringB, ring2: ringA, tool_axe: axe }, 'tools stay where a set has none');
  assert.deepEqual(await skills(p), [['rally']]);
  await p.call('gearset_wear', { p_no: 0 });
  assert.deepEqual([(await worn(p)).hand1, await skills(p)], [sword, [['bash', 'swift']]]);
  await assert.rejects(p.call('gearset_save', { p_no: 0 }), /You can keep 3 sets/);
});

test('never all or nothing: what is missing is named with the reason, and the rest goes on', async () => {
  const p = await hero('Setloser');
  const ids = { head: await give(p, 'head_t1', 'head'), chest: await give(p, 'quilted_vest', 'chest'), feet: await give(p, 'feet_t1', 'feet'), hand1: await give(p, 'borrowed_spade', 'hand1'), ring1: await give(p, 'craft_might_1', 'ring1') };
  await sql(`insert into public.character_skills (character_id, skill_id, equipped) values ($1, 'bash', true), ($1, 'rally', true)`, [p.heroId]);
  await p.call('gearset_save', { p_no: 2 });
  await strip(p);
  const blade = await give(p, 'chapel_mace', 'hand1'), shield = await give(p, 'shop_shield_1', 'hand2'), hood = await give(p, 'shop_mask_1', 'head');
  // sold, in the bank, a level too low, a skill forgotten
  await sql(`delete from public.inventory where id = any($1)`, [[ids.head, ids.hand1]]);
  await sql(`insert into public.bank_items (id, owner_id, item) select id, character_id, to_jsonb(i) from public.inventory i where id = $1`, [ids.chest]);
  await sql(`delete from public.inventory where id = $1`, [ids.chest]);
  await sql(`update public.item_templates set min_level = 60 where id = 'feet_t1'`);
  await sql(`delete from public.character_skills where character_id = $1 and skill_id = 'rally'`, [p.heroId]);
  const names = Object.fromEntries((await sql(`select id, name from public.item_templates where id in ('head_t1', 'quilted_vest', 'feet_t1', 'borrowed_spade')`)).map((r) => [r.id, r.name]));
  const r = await p.call('gearset_wear', { p_no: 2 });
  assert.deepEqual(await worn(p), { hand1: blade, hand2: shield, head: hood, ring1: ids.ring1 }, 'where a piece is missing the hero keeps what they wear, in both hands too');
  assert.deepEqual([r.on, r.of, r.skills, r.skills_of], [1, 5, 1, 2]);
  assert.deepEqual(why(r), { [names.head_t1]: 'gone', [names.borrowed_spade]: 'gone', [names.quilted_vest]: 'bank', [names.feet_t1]: 'need', [(await one(`select name from public.skills where id = 'rally'`))]: 'skill' });
});

test('a weapon of the set is gone: whoever had one in hand still has it', async () => {
  const p = await hero('Setarmed'), names = Object.fromEntries((await sql(`select id, name from public.item_templates where id in ('chapel_mace', 'shop_shield_1')`)).map((r) => [r.id, r.name]));
  const head = await give(p, 'head_t1', 'head'), mace = await give(p, 'chapel_mace', 'hand1'), shield = await give(p, 'shop_shield_1', 'hand2');
  await p.call('gearset_save', { p_no: 1 });
  await sql(`delete from public.inventory where id = $1`, [mace]);
  const spade = await give(p, 'borrowed_spade'), knife = await give(p, 'shop_pierce1_1');   // one for both hands, one for either
  const over = async (hands) => {
    await strip(p);
    for (const [place, id] of Object.entries(hands)) await sql(`update public.inventory set equip_slot = $2 where id = $1`, [id, place]);
    const r = await p.call('gearset_wear', { p_no: 1 });
    return [await worn(p), why(r), r.on];
  };
  assert.deepEqual(await over({ hand1: spade }), [{ hand1: spade, head }, { [names.chapel_mace]: 'gone', [names.shop_shield_1]: 'need' }, 1], 'the shield has no hand free');
  assert.deepEqual(await over({ hand2: knife }), [{ hand2: knife, head }, { [names.chapel_mace]: 'gone', [names.shop_shield_1]: 'need' }, 1], 'nor here');
  assert.deepEqual(await over({ hand1: knife }), [{ hand1: knife, hand2: shield, head }, { [names.chapel_mace]: 'gone' }, 2], 'next to a weapon for one hand it goes on');
  assert.deepEqual(await over({}), [{ hand2: shield, head }, { [names.chapel_mace]: 'gone' }, 2], 'without a weapon before there is nothing to keep');
  // what was worn before is set 0: nothing at all
  assert.deepEqual((await p.call('gearset_state')).sets.find((s) => s.no === 0).gear, {});
});

test('a piece in one\'s own lot at the auction house is not lost: it is named so, and goes on again when it is back', async () => {
  const p = await hero('Setseller');
  await sql(`update public.characters set gold = 1000, location = 'hearthmoor', city_spot = (select id from public.city_spots where city = 'hearthmoor' and kind = 'auction' limit 1) where id = $1`, [p.heroId]);
  const head = await give(p, 'head_t1', 'head'), ring = await give(p, 'craft_might_1', 'ring1'), name = await one(`select name from public.item_templates where id = 'head_t1'`);
  await p.call('gearset_save', { p_no: 1 });
  await strip(p);
  await p.call('auction_list', { p_inventory_id: head, p_price: 100 });
  assert.deepEqual(why(await p.call('gearset_wear', { p_no: 1 })), { [name]: 'auction' });
  await p.call('auction_cancel', { p_listing: Number(await one(`select id from public.auction_listings where seller_id = $1`, [p.heroId])) });
  assert.deepEqual((await p.call('gearset_wear', { p_no: 1 })).missing, []);
  assert.deepEqual(await worn(p), { head, ring1: ring });
  // sold is sold
  await strip(p);
  await p.call('auction_list', { p_inventory_id: head, p_price: 100 });
  await sql(`update public.auction_listings set status = 'sold' where seller_id = $1 and status = 'open'`, [p.heroId]);
  assert.deepEqual(why(await p.call('gearset_wear', { p_no: 1 })), { [name]: 'gone' });
});

test('a piece that gives the strength for another one is put on first, whatever the order of the places', async () => {
  const p = await hero('Setstrong', 20);
  await sql(`update public.characters set str = 10 where id = $1`, [p.heroId]);
  const ring = await give(p, 'craft_might_1', 'ring1');
  await sql(`update public.inventory set bonus = '{"str": 30}' where id = $1`, [ring]);
  const chest = await give(p, 'quilted_vest');
  await sql(`update public.item_templates set req_str = 30 where id = 'quilted_vest'`);
  await p.call('equip_item', { p_inventory_id: chest });
  await p.call('gearset_save', { p_no: 1 });
  await strip(p);
  assert.deepEqual((await p.call('gearset_wear', { p_no: 1 })).missing, []);
  assert.deepEqual(await worn(p), { chest, ring1: ring });
});

test('a full bag stops it before the first change', async () => {
  const p = await hero('Setfull');
  await give(p, 'chapel_mace', 'hand1');
  await p.call('gearset_save', { p_no: 1 });
  await strip(p);
  for (const [item, slot] of [['head_t1', 'head'], ['quilted_vest', 'chest'], ['craft_might_1', 'ring1']]) await give(p, item, slot);
  const before = await worn(p);
  const free = await one(`select public.bag_capacity($1) - public.bag_used($1)`, [p.heroId]);
  await sql(`insert into public.inventory (character_id, item_id) select $1::uuid, 'head_t1' from generate_series(1, $2::int)`, [p.heroId, free]);
  await assert.rejects(p.call('gearset_wear', { p_no: 1 }), /Your bag needs 2 more free places for that/);   // three come off, the sword leaves the bag
  assert.deepEqual(await worn(p), before);
  await sql(`delete from public.inventory where id in (select id from public.inventory where character_id = $1 and not equipped and item_id = 'head_t1' limit 2)`, [p.heroId]);
  assert.equal((await p.call('gearset_wear', { p_no: 1 })).on, 1);
});

test('not in a fight, not with a trade or a challenge of one\'s own open; tools stay while gathering', async () => {
  const p = await hero('Setbusy'), other = await hero('Setother');
  const axe = await give(p, 'tool_axe_1', 'tool_axe'), head = await give(p, 'head_t1', 'head');
  await p.call('gearset_save', { p_no: 1 });
  await strip(p);
  const refused = (re) => assert.rejects(p.call('gearset_wear', { p_no: 1 }), re);
  await sql(`update public.characters set action = 'fight' where id = $1`, [p.heroId]);
  await refused(/middle of a fight/);
  await sql(`update public.characters set action = null where id = $1`, [p.heroId]);
  const trade = await one(`insert into public.trades (a, b, location) values ($1, $2, 'hearthmoor') returning id`, [other.heroId, p.heroId]);
  assert.equal((await p.call('gearset_wear', { p_no: 1 })).on, 2, 'somebody only asks for a trade');
  await sql(`update public.trades set b_joined = true where id = $1`, [trade]);
  await refused(/Finish your open trade first/);
  await sql(`update public.trades set status = 'done' where id = $1`, [trade]);
  const duel = await one(`insert into public.pvp_fights (location, challenger, target, side_a, side_b, kind) values ('hearthmoor', $1, $2, array[$1::uuid], array[$2::uuid], '1v1') returning id`, [p.heroId, other.heroId]);
  await refused(/challenge is still open/);
  assert.equal((await other.call('gearset_state')).sets.length, 0);
  await sql(`update public.pvp_fights set status = 'cancelled' where id = $1`, [duel]);
  await strip(p);
  await sql(`update public.characters set action = 'gather' where id = $1`, [p.heroId]);
  const r = await p.call('gearset_wear', { p_no: 1 });
  assert.deepEqual([await worn(p), Object.values(why(r))], [{ head }, ['gather']]);
  assert.ok(axe);
});

test('three sets, five from level 40; a name of one\'s own, saved over, forgotten; nobody else\'s', async () => {
  const p = await hero('Setmany', 39), q = await hero('Setnone');
  await assert.rejects(p.call('gearset_save', { p_no: 1 }), /nothing that could be saved/);
  await give(p, 'head_t1', 'head');
  await assert.rejects(p.call('gearset_save', { p_no: 4 }), /You can keep 3 sets/);
  await sql(`update public.characters set level = 40 where id = $1`, [p.heroId]);
  await p.call('gearset_save', { p_no: 5, p_tag: 'A name that is much too long for a chip' });
  assert.deepEqual((await p.call('gearset_state')).sets.map((s) => [s.no, s.tag]), [[5, 'A name that is m']]);
  assert.equal((await p.call('gearset_save', { p_no: 5 })).sets[0].tag, 'A name that is m', 'saving over keeps the name');
  assert.equal((await p.call('gearset_name', { p_no: 5, p_tag: ' ' })).sets[0].tag, null);
  await assert.rejects(q.call('gearset_wear', { p_no: 5 }), /Nothing is saved there yet/);
  assert.deepEqual((await p.call('gearset_drop', { p_no: 5 })).sets, []);
  await assert.rejects(p.call('gearset_wear', { p_no: 5 }), /Nothing is saved there yet/);
});

test('24 deeds in six groups, three growing steps, every one with a number that is really counted', async () => {
  const p = await hero('Deedless');
  const { deeds, title } = await p.call('deeds_state');
  assert.equal(title, null);
  assert.equal(deeds.length, 24);
  const groups = Object.groupBy(deeds, (d) => d.grp);
  assert.deepEqual(Object.values(groups).map((g) => g.length), [4, 4, 4, 4, 4, 4]);
  for (const d of deeds) {
    assert.ok(d.steps.length === 3 && d.steps[0] < d.steps[1] && d.steps[1] < d.steps[2], d.id);
    assert.equal(typeof d.n, 'number', `${d.id} is counted`);
    assert.ok(d.title.length <= 24, `${d.title} fits under a name`);
  }
  assert.deepEqual((await p.call('deeds_seal')).new, []);
  await assert.rejects(p.call('title_wear', { p_deed: 'wins' }), /not earned that title/);
});

test('every deed counts its own source', async () => {
  const p = await hero('Deedcount'), id = p.heroId;
  const boss = await one(`select id from public.monsters where kind = 'boss' and zone_id not like 'dg_%' order by id limit 1`);
  const deep = await one(`select 'dg_' || id || '_' || floors || '_g' from public.dungeons order by id limit 1`);
  const plain = await one(`select id from public.monsters where kind = 'normal' order by id limit 1`);
  await sql(`insert into public.monster_records (character_id, monster_id, kills) values ($1, $2, 2), ($1, $3, 1), ($1, $4, 1), ($1, (select id from public.monsters where kind = 'normal' order by id desc limit 1), 0)`, [id, boss, deep, plain]);
  await sql(`insert into public.hero_deeds (character_id, d) values ($1, '{"wins": 9, "close": 3, "clean": 4, "long": 5, "night": 6}') on conflict (character_id) do update set d = excluded.d`, [id]);
  await sql(`insert into public.hero_combos (character_id, combo_id) select $1, id from public.grand_combos order by sort limit 2`, [id]);
  await sql(`insert into public.town_fame (character_id, filled) values ($1, 12)`, [id]);
  await sql(`insert into public.character_reputation (character_id, side, rep, earned) values ($1, 'kaldmark', 10, 300), ($1, 'sunreach', 0, 40) on conflict (character_id, side) do update set earned = excluded.earned`, [id]);
  await sql(`insert into public.ladder_firsts (week, place, character_id, wins) values ('2026-01-05', 2, $1, 7)`, [id]);
  await sql(`insert into public.hero_embers (character_id, day, week, total) values ($1, current_date, current_date, 21) on conflict (character_id) do update set total = 21`, [id]);
  // a chest of the King's Night counts once, three strikes earn none, and the number stays when the evening itself is swept away
  await sql(`insert into public.king_nights (day, starts_at, ends_at, begun_at, paid_at, falls) select d::date, now(), now(), now(), now(), 2 from unnest(array['2026-01-03', '2026-01-10']) d`);
  await sql(`insert into public.king_night_hits (day, character_id, hits) values ('2026-01-03', $1, 500), ('2026-01-10', $1, 3)`, [id]);
  for (const day of ['2026-01-03', '2026-01-03', '2026-01-10']) await sql(`select public.king_chest_pay($1::date, $2)`, [day, id]);
  await sql(`delete from public.king_nights where day = '2026-01-03'`);
  await sql(`insert into public.sea_log (character_id, miles, wins) values ($1, 120.7, 4) on conflict (character_id) do update set miles = 120.7, wins = 4`, [id]);
  await sql(`insert into public.character_quests (character_id, quest_id, status, claimed_at) select $1, id, 'claimed', now() from public.quests where id in ('first_kaldmark_15', 'first_kaldmark_16', 'first_kaldmark_17') on conflict do nothing`, [id]);
  await sql(`insert into public.character_proficiencies (character_id, prof_id, xp) values ($1, 'mining', 4500), ($1, (select id from public.proficiencies where kind = 'weapon' order by id limit 1), 45000) on conflict (character_id, prof_id) do update set xp = excluded.xp`, [id]);
  await sql(`update public.characters set kills = 77, pvp_wins = 6, xp_over = 600000, discovered = '{hearthmoor,mossy_meadow}' where id = $1`, [id]);
  const n = Object.fromEntries((await p.call('deeds_state')).deeds.map((d) => [d.id, d.n]));
  assert.deepEqual(n, { ...n, kinds: 3, rulers: 2, bottoms: 1, wins: 77, close: 3, clean: 4, long: 5, dark: 6, grand: 2, orders: 12, rep: 340, firsts: 1, embers: 21, nights: 1, miles: 120, seawins: 4, story: 2, craft: 30, duels: 6, past: 600000, places: 2 });
  await sql(`insert into public.story_ends (character_id) values ($1)`, [id]);
  assert.equal((await p.call('deeds_state')).deeds.find((d) => d.id === 'story').n, 15);
});

test('a dish counts once, in whatever quality it came out; the trophies of one home are enough for the last step', async () => {
  const p = await hero('Deedcook'), n = async () => (await p.call('deeds_state')).deeds.find((d) => d.id === 'dishes').n;
  const dish = (sig) => one(`insert into public.dishes (sig, name, name_parts, method, tier, strength, main, harmony, minutes, ingredients) values ($1, $1, '{}', 'boil', 1, 1, 'str', 1, 30, '{}') returning id`, [sig]);
  const stew = await dish('deed stew'), pie = await dish('deed pie');
  const made = (id, times) => sql(`insert into public.character_dishes (character_id, dish_id, qty, made) values ($1, $2, 1, $3)`, [p.heroId, id, times]);
  await made(stew, 5);
  assert.equal(await n(), 1);
  for (const q of [1, 2, 3]) await made(await one(`select public.dish_at($1, $2)`, [stew, q]), 4);
  assert.equal(await n(), 1);
  await made(await one(`select public.dish_at($1, 2)`, [pie]), 1);   // never a plain one
  assert.equal(await n(), 2);
  await made(pie, 0);
  assert.equal(await n(), 2, 'one that somebody gave the hero is not cooked');
  const walls = (await sql(`select (fx ->> 'places')::int n from public.home_room_levels where kind = 'trophies' order by level`)).map((r) => r.n);
  assert.deepEqual((await p.call('deeds_state')).deeds.find((d) => d.id === 'trophies').steps, walls);
});

test('a sealed step stays when the number falls, a title is worn only when it is earned, and the others see it', async () => {
  const p = await hero('Deedproud'), q = await hero('Deedsees');
  await sql(`update public.characters set pvp_wins = 30 where id = $1`, [p.heroId]);
  await sql(`insert into public.character_quests (character_id, quest_id, status, claimed_at) select $1, 'first_kaldmark_' || n, 'claimed', now() from generate_series(16, 26) n`, [p.heroId]);
  const deed = async (id) => (await p.call('deeds_state')).deeds.find((d) => d.id === id);
  assert.deepEqual([(await deed('duels')).got, (await deed('duels')).sealed], [2, 0]);
  await assert.rejects(p.call('title_wear', { p_deed: 'duels' }), /not earned that title/, 'the seal comes first');
  const { new: fresh } = await p.call('deeds_seal');
  assert.deepEqual(fresh, [{ id: 'duels', title: 'Has the Last Word', step: 2, first: true }, { id: 'story', title: 'Finished the Unfinished', step: 2, first: false }]);
  assert.deepEqual((await p.call('deeds_seal')).new, [], 'nothing twice');
  await assert.rejects(p.call('title_wear', { p_deed: 'story' }), /not earned that title/, 'that one comes with the last step');
  await sql(`update public.characters set pvp_wins = 0 where id = $1`, [p.heroId]);
  assert.deepEqual([(await deed('duels')).n, (await deed('duels')).got], [0, 2]);
  assert.equal((await p.call('title_wear', { p_deed: 'duels' })).title, 'Has the Last Word');

  const seen = await q.call('hero_look', { p_name: 'Deedproud' });
  assert.deepEqual([seen.title, seen.title_step], ['Has the Last Word', 2]);
  await sql(`update public.characters set seen_at = now(), location = 'hearthmoor' where id = any($1)`, [[p.heroId, q.heroId]]);
  assert.equal((await q.call('nearby')).here.find((h) => h.name === 'Deedproud').title, 'Has the Last Word');
  await p.call('title_wear', { p_deed: null });
  assert.equal((await q.call('hero_look', { p_name: 'Deedproud' })).title, null);
  // the copy of the own data has both, and they go with the hero
  await give(p, 'head_t1', 'head');
  await p.call('gearset_save', { p_no: 1 });
  const lists = (await sql(`select unnest(public.export_tables()) t`)).map((r) => r.t);
  assert.ok(lists.includes('hero_sets') && lists.includes('hero_titles'));
  await sql(`delete from public.characters where id = $1`, [p.heroId]);
  assert.equal(await one(`select (select count(*) from public.hero_sets where character_id = $1) + (select count(*) from public.hero_titles where character_id = $1)`, [p.heroId]), '0');
});

test('members of a party carry their titles', async () => {
  const p = await hero('Deedleader');
  await sql(`update public.characters set pvp_wins = 5 where id = $1`, [p.heroId]);
  await p.call('deeds_seal'); await p.call('title_wear', { p_deed: 'duels' });
  const party = await one(`insert into public.parties (leader_id) values ($1) returning id`, [p.heroId]);
  await sql(`insert into public.party_members (party_id, character_id) values ($1, $2) on conflict do nothing`, [party, p.heroId]);
  assert.equal((await one(`select public.party_members_json($1)`, [party]))[0].title, 'Has the Last Word');
  assert.ok(db);
});
