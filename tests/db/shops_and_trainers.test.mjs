// What heroes pay for in a city: potions and bandages, lessons and new beginnings at the trainer, the horse at Hobb's, a mercenary
// from the tavern, runes, a lifted curse. Each pays its price, once, and nothing without it.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, GameError, sql } from './helpers.mjs';

useDb();

const CITY = 'rimeholt';
const one = async (q, a = []) => (await sql(q, a))[0];
const num = async (q, a = []) => Number(Object.values(await one(q, a))[0]);
const code = (e) => { assert.ok(e instanceof GameError, String(e)); return JSON.parse(e.details ?? '{}').k; };
const fails = (promise, k) => assert.rejects(promise, (e) => { assert.equal(code(e), k, e.message); return true; });
const gold = async (p) => Number((await p.hero()).gold);
const purse = (p, n) => sql(`update public.characters set gold = $2 where id = $1`, [p.heroId, n]);
const stand = async (p, kind, npc = null) => {
  await sql(`update public.characters set location = $2 where id = $1`, [p.heroId, CITY]);   // arriving puts a hero at the gate
  const r = await sql(`update public.characters set city_spot = (select id from public.city_spots where city = $2 and kind = $3 and ($4::text is null or npc = $4) order by id limit 1) where id = $1 returning city_spot`, [p.heroId, CITY, kind, npc]);
  assert.ok(r[0].city_spot, `${CITY} has no ${kind} ${npc ?? ''}`);
};
async function hero(name, { level = 20, gold: g = 100000, cls = 'warden', role = null, sub = null } = {}) {
  const p = await Player.create(name);
  await sql(`update public.characters set level = $2, gold = $3, class = $4, role = $5, subclass = $6 where id = $1`, [p.heroId, level, g, cls, role, sub]);
  return p;
}
/** What it costs: runs it once without the last coin (refused, nothing changes), then with exactly the price. */
async function priced(p, price, k, act) {
  assert.ok(price > 0, `price ${price}`);
  await purse(p, price - 1); await fails(act(), k); assert.equal(await gold(p), price - 1, 'refused: nothing is paid');
  await purse(p, price); const r = await act(); assert.equal(await gold(p), 0, 'the whole price, and only the price');
  return r;
}
const belt = async (p, id) => num(`select coalesce((select qty from public.character_consumables where character_id = $1 and consumable_id = $2), 0)`, [p.heroId, id]);

test('potions and bandages: price times number, no more than the belt carries, only what this level may use', async () => {
  const p = await hero('Patient', { level: 5 });
  await stand(p, 'apothecary'); await sql('delete from public.character_consumables where character_id = $1', [p.heroId]);   // a new hero has some
  const { price } = await one(`select price from public.consumables where id = 'bandage'`), carry = await num('select carry from public.belt_stats($1)', [p.heroId]);
  await priced(p, price * 3, 'e_that_costs_gold', () => p.call('buy_consumable', { p_id: 'bandage', p_qty: 3 }));
  assert.equal(await belt(p, 'bandage'), 3);
  await purse(p, 100000);
  for (const n of [0, -1, -1000]) await fails(p.call('buy_consumable', { p_id: 'bandage', p_qty: n }), 'e_pick_amount');
  await fails(p.call('buy_consumable', { p_id: 'bandage', p_qty: carry - 2 }), 'e_belt_carries_at_most');
  await p.call('buy_consumable', { p_id: 'bandage', p_qty: carry - 3 });
  assert.equal(await belt(p, 'bandage'), carry);
  assert.equal(await gold(p), 100000 - price * (carry - 3));
  await fails(p.call('buy_consumable', { p_id: 'kings_elixir', p_qty: 1 }), 'e_need_level_for_that');
  await fails(p.call('buy_consumable', { p_id: 'moonbeam', p_qty: 1 }), 'e_unknown_item');
  await stand(p, 'smith');
  await assert.rejects(p.call('buy_consumable', { p_id: 'bandage', p_qty: 1 }), 'only where they are sold');
});

test('the first bottle bought hangs on the belt by itself, the next one does not take its place', async () => {
  const p = await hero('Firstaid', { level: 12 });
  await stand(p, 'apothecary');
  const on = () => one('select consumable_id heal, mana_id mana from public.character_belt where character_id = $1', [p.heroId]);
  await p.call('buy_consumable', { p_id: 'bandage', p_qty: 1 }); await p.call('buy_consumable', { p_id: 'dewdrop_vial', p_qty: 1 });
  assert.deepEqual(await on(), { heal: 'bandage', mana: 'dewdrop_vial' });
  await p.call('buy_consumable', { p_id: 'healing_draught', p_qty: 1 });
  assert.deepEqual(await on(), { heal: 'bandage', mana: 'dewdrop_vial' });
});

test('the armourer: ten pieces cost ten times one, and only as many as fit into the bag', async () => {
  const p = await hero('Outfitter', { level: 5 }), id = 'shop_light_chest_1';
  const s = await one('select price, npc from public.shop_stock where item_id = $1', [id]);
  await stand(p, 'shop', s.npc);
  const have = () => num('select count(*) from public.inventory where character_id = $1 and item_id = $2', [p.heroId, id]);
  assert.equal(await priced(p, s.price * 4, 'e_costs_gold_have', () => p.call('buy_item', { p_item: id, p_count: 4 })), 4);
  assert.equal(await have(), 4);
  await purse(p, 100000);
  await sql(`insert into public.inventory (character_id, item_id) select $1::uuid, 'pale_cleaver' from generate_series(1, public.bag_capacity($1::uuid) - public.bag_used($1::uuid) - 2)`, [p.heroId]);
  await fails(p.call('buy_item', { p_item: id, p_count: 3 }), 'e_bag_full');
  assert.equal(await gold(p), 100000);
  assert.equal(await p.call('buy_item', { p_item: id, p_count: 2 }), 2);
});

test('new stats at the trainer: every point comes back, for the price, and the base of the class stays', async () => {
  const p = await hero('Rethinker', { level: 20 });
  await sql(`update public.characters c set str = b.b[1] + 9, agi = b.b[2] + 3, intellect = b.b[3], vit = b.b[4] + 5, dex = b.b[5], spirit = b.b[6], resolve = b.b[7], stat_points = 2 from (select public.class_base('warden') b) b where c.id = $1`, [p.heroId]);
  await stand(p, 'trainer', 'arcanist');
  await fails(p.call('trainer_reset_stats'), 'e_only_trainer_can_reset');
  await stand(p, 'trainer', 'warden');
  const cost = await num('select public.reset_stats_cost(20)');
  assert.equal(await priced(p, cost, 'e_resetting_stats_costs_gold', () => p.call('trainer_reset_stats')), cost);
  const h = await p.hero(), { b } = await one(`select public.class_base('warden') b`);
  assert.deepEqual([h.str, h.agi, h.intellect, h.vit, h.dex, h.spirit, h.resolve], b);
  assert.equal(h.stat_points, 2 + 9 + 3 + 5);
  await purse(p, 100000); await fails(p.call('trainer_reset_stats'), 'e_nothing_reset_stats_are');
  assert.equal(await gold(p), 100000);
  // More points than there are, or fewer than none, are never spent.
  for (const n of [0, -3, 20, null]) await fails(p.call('allocate_stat', { p_stat: 'str', p_amount: n }), 'e_not_enough_stat_points');
  await fails(p.call('allocate_stat', { p_stat: 'gold', p_amount: 1 }), 'e_unknown_stat');
  await p.call('allocate_stat', { p_stat: 'vit', p_amount: 19 });
  assert.deepEqual([(await p.hero()).vit, (await p.hero()).stat_points], [b[3] + 19, 0]);
});

test('another subclass, another specialization, a new tree: the price, the right trainer, nothing of another class', async () => {
  const roles = (await sql(`select id from public.class_roles where class = 'warden' order by id`)).map((r) => r.id), other = (await one(`select id from public.class_roles where class <> 'warden' order by id limit 1`)).id;
  const subs = (await sql(`select id, role from public.subclasses where class = 'warden' order by sort, id`)), mine = subs.filter((s) => s.role === roles[0]), theirs = subs.filter((s) => s.role === roles[1]);
  const p = await hero('Turncoat', { role: roles[0], sub: mine[0].id }), cost = await num('select public.switch_spec_cost(20)');
  await stand(p, 'trainer', 'monk');
  for (const [fn, a] of [['trainer_switch_role', { p_role: roles[1] }], ['trainer_switch_spec', { p_which: 1, p_subclass: mine[1].id }], ['trainer_reset_tree', {}]]) await assert.rejects(p.call(fn, a), GameError, `${fn} at a strange trainer`);
  await stand(p, 'trainer', 'warden');
  await fails(p.call('trainer_switch_spec', { p_which: 1, p_subclass: mine[0].id }), 'e_already_follow');
  await fails(p.call('trainer_switch_spec', { p_which: 1, p_subclass: theirs[0].id }), 'e_belongs_subclass_change_subclass');
  await priced(p, cost, 'e_switching_costs_gold', () => p.call('trainer_switch_spec', { p_which: 1, p_subclass: mine[1].id }));
  assert.equal((await p.hero()).subclass, mine[1].id);
  await fails(p.call('trainer_switch_role', { p_role: roles[0] }), 'e_are_already');
  await fails(p.call('trainer_switch_role', { p_role: other }), 'e_that_subclass_not_for');
  await priced(p, cost, 'e_changing_subclass_costs_gold', () => p.call('trainer_switch_role', { p_role: roles[1] }));
  assert.deepEqual([(await p.hero()).role, (await p.hero()).subclass], [roles[1], null]);
  // The tree: all nodes come back as points.
  const start = await one(`select id from public.perks where class = 'web' order by id limit 1`);
  await sql(`insert into public.character_perks (character_id, perk_id, rank) values ($1, $2, 1)`, [p.heroId, start.id]);
  await sql(`update public.characters set free_respec_until = null where id = $1`, [p.heroId]);
  await priced(p, 20 * 25, 'e_resetting_costs_gold', () => p.call('trainer_reset_tree'));
  assert.equal(await num('select count(*) from public.character_perks where character_id = $1', [p.heroId]), 0);
  await purse(p, 1000); await fails(p.call('trainer_reset_tree'), 'e_nothing_reset');
});

test('one passive is given back for a price, the last one of its branch first, and for nothing while a change is free', async () => {
  const p = await hero('Regretful', { level: 20 });
  const next = async () => (await one(`with mine as (select perk_id from public.character_perks where character_id = $1)
    select p.id from public.perks p where p.class = 'web' and p.kind not in ('start', 'gate') and p.req_level <= 20 and p.req_start is null and p.req_subclass is null and p.id not in (table mine)
      and exists (select 1 from public.perks o where (case when exists (table mine) then o.id in (table mine) else o.start_class = 'warden' end) and (o.id = any(p.links) or p.id = any(o.links)))
      and not exists (select 1 from public.perks o where exists (table mine) and o.start_class = 'warden' and (o.id = any(p.links) or p.id = any(o.links))) order by p.id limit 1`, [p.heroId])).id;
  const first = await next(); await p.call('learn_perk', { p_perk: first });
  const second = await next(); await p.call('learn_perk', { p_perk: second });
  const mine = async () => (await sql('select perk_id id from public.character_perks where character_id = $1 order by 1', [p.heroId])).map((r) => r.id);
  await sql('update public.characters set free_respec_until = null where id = $1', [p.heroId]);
  await stand(p, 'trainer', 'monk'); await fails(p.call('refund_perk', { p_perk: second }), 'e_walk_first');
  await stand(p, 'trainer', 'warden'); await fails(p.call('refund_perk', { p_perk: first }), 'e_refund_cuts_off');
  assert.equal(await priced(p, 200, 'e_refund_costs_gold', () => p.call('refund_perk', { p_perk: second })), 200);
  assert.deepEqual(await mine(), [first]);
  await fails(p.call('refund_perk', { p_perk: second }), 'e_node_not_owned');
  await purse(p, 7); await sql(`update public.characters set free_respec_until = now() + interval '1 hour' where id = $1`, [p.heroId]);
  assert.equal(await p.call('refund_perk', { p_perk: first }), 0);
  assert.deepEqual([await mine(), await gold(p)], [[], 7]);
});

test('skills cost points and gold, and an Ancient Tome teaches one time', async () => {
  const s = await one(`select id, skill_points, unlock_gold from public.skills where class = 'warden' and scope = 'class' and coalesce(tome, false) = false and skill_points > 0 and unlock_gold > 0 and min_level <= 20 order by min_level, id limit 1`);
  const p = await hero('Student', { level: 20 });
  // No point left: everything went into other skills.
  const { left } = await one('select public.skill_points_left(c) "left" from public.characters c where id = $1', [p.heroId]);
  const other = await one(`select id from public.skills where class = 'warden' and id <> $1 order by id limit 1`, [s.id]);
  await sql('insert into public.character_skills (character_id, skill_id, equipped, points_paid) values ($1, $2, false, $3)', [p.heroId, other.id, left - s.skill_points + 1]);
  await fails(p.call('learn_skill', { p_skill: s.id }), 'e_needs_skill_point_get');
  await sql('update public.character_skills set points_paid = points_paid - 1 where character_id = $1', [p.heroId]);
  await priced(p, s.unlock_gold, 'e_costs_gold_2', () => p.call('learn_skill', { p_skill: s.id }));
  await purse(p, 100000); await fails(p.call('learn_skill', { p_skill: s.id }), 'e_already_know');
  // A tome skill: the book is used up.
  const t = await one(`select s.id, s.class, s.role, s.subclass, s.min_level from public.skills s where s.tome and s.class is not null order by s.min_level, s.id limit 1`);
  const q = await hero('Bookworm', { level: 60, cls: t.class, role: t.role ?? null, sub: t.subclass ?? null, gold: 2000000 }), books = () => num(`select count(*) from public.inventory where character_id = $1 and item_id = 'ancient_tome'`, [q.heroId]);
  await fails(q.call('learn_skill', { p_skill: t.id }), 'e_also_needs_ancient_tome');
  await sql(`insert into public.inventory (character_id, item_id) values ($1, 'ancient_tome'), ($1, 'ancient_tome')`, [q.heroId]);
  await q.call('learn_skill', { p_skill: t.id });
  assert.equal(await books(), 1);
});

test('lessons of the masters: a price that grows, a level that is asked for, a last rank', async () => {
  const t = await one(`select * from public.trainings where kind = 'prof' and master = 'alchemy' and max_rank >= 2 order by req_level, id limit 1`), p = await hero('Apprentice');
  await stand(p, 'master', 'alchemy');
  await fails(p.call('train', { p_id: 'juggling' }), 'e_no_master_teaches_that');
  if (t.req_level > 0) await fails(p.call('train', { p_id: t.id }), 'e_rank_needs_have');
  await sql(`insert into public.character_proficiencies (character_id, prof_id, xp) values ($1, 'alchemy', public.prof_xp_for(100)) on conflict (character_id, prof_id) do update set xp = excluded.xp`, [p.heroId]);
  for (const rank of [1, 2]) assert.deepEqual(await priced(p, await num('select public.training_cost($1, $2)', [t.cost, rank]), 'e_lesson_costs_gold_have', () => p.call('train', { p_id: t.id })).then((r) => [r.id, r.rank]), [t.id, rank]);
  assert.ok((await num('select public.training_cost($1, 2)', [t.cost])) > (await num('select public.training_cost($1, 1)', [t.cost])));
  await sql(`update public.character_trainings set rank = $3 where character_id = $1 and training_id = $2`, [p.heroId, t.id, t.max_rank]);
  await purse(p, 2000000); await fails(p.call('train', { p_id: t.id }), 'e_there_nothing_more_learn');
  await stand(p, 'master', 'smithing'); await assert.rejects(p.call('train', { p_id: t.id }), GameError);
});

test('Hobb trains the horse that is saddled, step by step, for a price that grows', async () => {
  const p = await hero('Rider');
  await stand(p, 'stable');
  await fails(p.call('train_mount', { p_track: 'gait' }), 'e_saddle_horse_first_hobb');
  const { id } = await one(`insert into public.inventory (character_id, item_id, equipped) values ($1, 'hill_pony', true) returning id`, [p.heroId]);
  await fails(p.call('train_mount', { p_track: 'dancing' }), 'e_hobb_does_not_know');
  const cost = () => num(`select public.mount_train_cost(i, 'bags') from public.inventory i where id = $1`, [id]), c1 = await cost(), room = await num('select public.bag_capacity($1)', [p.heroId]);
  assert.equal(await priced(p, c1, 'e_that_training_costs_gold', () => p.call('train_mount', { p_track: 'bags' })), 1);
  assert.equal(await num('select public.bag_capacity($1)', [p.heroId]), room + 2);
  assert.ok((await cost()) > c1);
  await sql(`update public.inventory set mount_train = mount_train || '{"bags": 5}' where id = $1`, [id]);
  await purse(p, 2000000); await fails(p.call('train_mount', { p_track: 'bags' }), 'e_has_learned_all_hobb');
});

test('a companion from the board of the tavern is paid once, and a hero has only so many', async () => {
  const p = await hero('Employer', { level: 30 });
  await stand(p, 'tavern');
  await sql('select public.tavern_board_get($1)', [p.heroId]);
  const cost = () => num(`select round(public.companion_hire_cost(m, 30) * r.hire_mult) from public.tavern_boards b join public.mercenaries m on m.id = b.recruits -> 0 ->> 'merc' join public.companion_rarities r on r.id = b.recruits -> 0 ->> 'rarity' where b.character_id = $1`, [p.heroId]);
  const n = () => num('select count(*) from public.character_companions where character_id = $1', [p.heroId]), hire = () => p.call('tavern_hire_recruit', { p_slot: 1 });
  const back = () => sql(`update public.tavern_boards set recruits = jsonb_set(recruits, '{0,taken}', 'false') where character_id = $1`, [p.heroId]);
  await priced(p, await cost(), 'e_hiring_costs_gold', hire);
  assert.equal(await n(), 1);
  await fails(hire(), 'e_cmp_recruit_gone');
  const mx = await num('select public.companion_roster_max()'); await purse(p, 2000000);
  for (let i = 1; i < mx; i++) { await back(); await hire(); }
  await back(); await fails(hire(), 'e_already_have_companions_dismiss');
  const [c, stranger] = [(await one('select id from public.character_companions where character_id = $1 order by id limit 1', [p.heroId])).id, await hero('Stranger')];
  await assert.rejects(stranger.call('companion_dismiss', { p_id: c })); assert.equal(await n(), mx);
  await p.call('companion_dismiss', { p_id: c }); assert.equal(await n(), mx - 1);
});

test('runes: inscribing, refining and prising out take their price, three become one of the next rank', async () => {
  const p = await hero('Runesmith'), kind = (await one('select id from public.rune_kinds order by id limit 1')).id;
  const give = (m) => sql(`insert into public.character_resources (character_id, resource_id, qty) select $1, e.key, e.value::int from jsonb_each_text($2) e on conflict (character_id, resource_id) do update set qty = excluded.qty`, [p.heroId, JSON.stringify(m)]), has = (r) => num('select coalesce((select qty from public.character_resources where character_id = $1 and resource_id = $2), 0)', [p.heroId, r]);
  await stand(p, 'smith'); await give({ essence_1: 4 });
  await assert.rejects(p.call('rune_inscribe', { p_kind: kind }), GameError, 'no cut gem');
  assert.equal(await has('essence_1'), 4);
  await give({ essence_1: 4, cutgem_1: 1 });
  const id = await priced(p, 40, 'e_inscribing_costs_40_gold', () => p.call('rune_inscribe', { p_kind: kind }));
  assert.deepEqual([await has('essence_1'), await has('cutgem_1')], [0, 0]);
  const c = (await one('select public.rune_refine_cost($1, 1, 0) c', [p.heroId])).c; await give({ [`essence_${c.essence_tier}`]: Number(c.essence) });
  assert.equal(await priced(p, Number(c.gold), 'e_refining_costs_gold', () => p.call('rune_refine', { p_rune: id })), 1);
  assert.equal(await has(`essence_${c.essence_tier}`), 0);
  // three into one: half of the best refinement stays
  await sql(`insert into public.character_runes (character_id, kind, refine) values ($1, $2, 5), ($1, $2, 0)`, [p.heroId, kind]); await give({ essence_2: 2 });
  await sql(`insert into public.character_proficiencies (character_id, prof_id, xp) values ($1, 'runecrafting', public.prof_xp_for(100)) on conflict (character_id, prof_id) do update set xp = excluded.xp`, [p.heroId]);
  const nid = await p.call('rune_combine', { p_rune: id });
  assert.deepEqual(await sql('select id::int, rank, refine from public.character_runes where character_id = $1', [p.heroId]), [{ id: Number(nid), rank: 2, refine: 2 }]);
  await fails(p.call('rune_combine', { p_rune: nid }), 'e_need_3_loose_runes');
  // in a piece and out again: ten gold a rank
  const inv = (await one(`insert into public.inventory (character_id, item_id, rarity) values ($1, 'pale_cleaver', 'epic') returning id`, [p.heroId])).id;
  await sql('update public.character_runes set socketed_in = $2, pos = 0 where id = $1', [nid, inv]);
  await priced(p, 20, 'e_prising_out_costs_gold', () => p.call('rune_unsocket', { p_rune: nid }));
  assert.equal((await one('select socketed_in s from public.character_runes where id = $1', [nid])).s, null);
});

test('a curse that is known can be burnt out, for its price; a piece can be taken off, but not in a fight', async () => {
  const p = await hero('Cursed'), q = await hero('Onlooker'); await stand(p, 'smith');
  const { id } = await one(`insert into public.inventory (character_id, item_id, equipped, curse) values ($1, 'pale_cleaver', true, '{"id": "leech", "known": false}') returning id`, [p.heroId]);
  await fails(p.call('lift_curse', { p_inv: id }), 'e_know_no_curse_on');
  await sql(`update public.inventory set curse = curse || '{"known": true}' where id = $1`, [id]);
  await priced(p, await num('select public.curse_lift_cost($1)', [id]), 'e_lifting_curse_costs_gold', () => p.call('lift_curse', { p_inv: id }));
  assert.equal((await one('select curse from public.inventory where id = $1', [id])).curse, null);
  await purse(p, 100000); await fails(p.call('lift_curse', { p_inv: id }), 'e_there_no_curse_on');
  const worn = async () => (await one('select equipped from public.inventory where id = $1', [id])).equipped;
  await q.call('unequip_item', { p_inventory_id: id }); assert.equal(await worn(), true, 'nobody undresses another hero');
  await p.moveTo('mossy_hollow'); await p.call('start_fight', { p_monster: 'thornrat' });
  await fails(p.call('unequip_item', { p_inventory_id: id }), 'e_cannot_change_gear_in');
  await sql(`update public.battles set status = 'fled' where character_id = $1`, [p.heroId]); await sql('update public.characters set action = null where id = $1', [p.heroId]);
  await p.call('unequip_item', { p_inventory_id: id }); assert.equal(await worn(), false);
});
