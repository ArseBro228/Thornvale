// The tools of the administrators: each does what its button says, writes it into the list of what administrators did, and refuses everybody else.
import { test, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, GameError, sql } from './helpers.mjs';

useDb();

const LAND = 'sedgemoor';
const one = async (q, a = []) => (await sql(q, a))[0];
const val = async (q, a = []) => Object.values((await one(q, a)) ?? {})[0];
const num = async (q, a = []) => Number(await val(q, a));
const code = (e) => { assert.ok(e instanceof GameError, String(e)); try { return JSON.parse(e.details ?? '{}').k; } catch { return `no words of the game: ${e.message}`; } };
const fails = (promise, k) => assert.rejects(promise, (e) => { assert.equal(code(e), k, e.message); return true; }, `not refused: ${k}`);
const NOBODY = '00000000-0000-0000-0000-000000000000';

let boss, p;
beforeEach(async () => {
  boss = await Player.create('Keeperone'); p = await Player.create('Playerone');
  await sql(`insert into public.admins (user_id, added_by) values ($1, 'test')`, [boss.userId]);
  await sql(`update public.characters set level = 30, side = 'sunreach', gold = 1000 where id = $1`, [p.heroId]);
});

/** One press of a button of the administrators: a player may not, the administrator may, and it is written down. Gives back the answer. */
async function tool(fn, args, note) {
  await fails(p.call(fn, args), 'e_admins_only');
  const before = await num('select coalesce(max(id), 0) from public.admin_actions');
  const r = await boss.call(fn, args);
  const rows = await sql('select admin_name, target_id, target_name, action, detail from public.admin_actions where id > $1 order by id', [before]);
  if (note === null) assert.deepEqual(rows, [], `${fn} only looks`);
  else {
    assert.equal(rows.length, 1, `${fn} is written down once`);
    assert.deepEqual([rows[0].admin_name, rows[0].action], ['Keeperone', note[0]]);
    assert.ok([rows[0].target_name, rows[0].detail].join(' | ').includes(note[1]), `${rows[0].target_name} | ${rows[0].detail}`);
    if ('p_char' in args) assert.equal(rows[0].target_id, args.p_char);
  }
  return r;
}
const journal = (q = '%') => val('select body from public.adventure_log where character_id = $1 and body like $2 order by id desc limit 1', [p.heroId, q]);
const hero = () => p.hero();

async function guild(name = 'Tool Hall', tag = 'TOOL', { gold = 0, folk = [[p, 'leader']] } = {}) {
  const { id } = await one(`insert into public.guilds (name, tag, side, treasury, color) values ($1, $2, 'sunreach', $3, '#cc3333') returning id`, [name, tag, gold]);
  for (const [q, rank] of folk) await sql('insert into public.guild_members (guild_id, character_id, rank) values ($1, $2, $3)', [id, q.heroId, rank]);
  return id;
}
async function town(gid, type = 'city') {
  await sql(`update public.regions set owner_kind = 'guild', owner_ref = $2, owner_name = 'Tool Hall' where id = $1`, [LAND, gid]);
  const { id } = await one(`insert into public.settlements (region, guild_id, type, name, x, y, stash_at) select $1, $2, $3, 'Toolstead', r.x + 0.3, r.y, now() from public.regions r where r.id = $1 returning id`, [LAND, gid, type]);
  return { id: Number(id), zone: await val('select zone from public.settlements where id = $1', [id]) };
}

// ---------------------------------------------------------------- one hero

test('healing, mana, experience and points go to the hero who was meant, and the hero reads of it', async () => {
  await sql(`update public.characters set hp = 1, hp_updated_at = now(), mana = 0, mana_updated_at = now(), stat_points = 3 where id = $1`, [p.heroId]);
  const full = await num('select max_hp from public.char_stats($1)', [p.heroId]);
  assert.equal(await tool('admin_heal', { p_char: p.heroId }, ['heal', `healed to ${full} HP`]), full);
  assert.equal(await num('select public.current_hp($1)', [p.heroId]), full);
  await tool('admin_fill_mana', { p_char: p.heroId }, ['mana', 'mana filled']);
  assert.equal(await num('select public.current_mana($1)', [p.heroId]), await num('select max_mana from public.char_stats($1)', [p.heroId]));
  assert.equal(await tool('admin_give_points', { p_char: p.heroId, p_amount: 5 }, ['stat_points', '+5 stat points (now 8)']), 8);
  assert.match(await journal('%stat points%'), /granted you 5 stat points/);
  assert.equal(await tool('admin_give_points', { p_char: p.heroId, p_amount: -100 }, ['stat_points', '-100']), 0, 'never below nothing');
  await fails(boss.call('admin_give_points', { p_char: p.heroId, p_amount: 1001 }), 'e_stat_points_must_be');
  const need = await num('select public.xp_to_next(30)');
  assert.equal(await tool('admin_give_xp', { p_char: p.heroId, p_amount: need }, ['xp', `+${need} XP (1 level gained)`]), 1);
  assert.equal((await hero()).level, 31);
  for (const n of [0, -5, 10000001, null]) await fails(boss.call('admin_give_xp', { p_char: p.heroId, p_amount: n }), 'e_xp_must_be_1');
  await fails(boss.call('admin_heal', { p_char: NOBODY }), 'e_no_such_hero');
});

test('gear is given as rolled or exactly as asked for, within the bounds', async () => {
  const gear = () => sql(`select i.item_id, i.quality, i.rarity, i.bonus, i.quality_mult::float q, i.durability from public.inventory i where i.character_id = $1 and i.item_id = 'pale_cleaver' order by i.id`, [p.heroId]);
  assert.equal(await tool('admin_give_item', { p_char: p.heroId, p_item: 'pale_cleaver', p_count: 3 }, ['item', '3 x']), 3);
  assert.equal((await gear()).length, 3);
  assert.match(await journal('%keepers%'), /gave you 3 ×/);
  const own = { p_char: p.heroId, p_item: 'pale_cleaver', p_random: false, p_quality: 'superior', p_rarity: 'epic', p_bonus: { crit: 0.02 } };
  await tool('admin_give_item', own, ['item', 'epic']);
  const last = (await gear()).at(-1);
  assert.deepEqual([last.quality, last.rarity, last.bonus], ['superior', 'epic', { crit: 0.02 }]);
  assert.ok(last.q > 1.2 && last.durability > 0);
  const n = (await gear()).length;
  await fails(boss.call('admin_give_item', { ...own, p_bonus: { crit: 1001 } }), 'e_bonus_must_be_between');
  await fails(boss.call('admin_give_item', { ...own, p_bonus: { luck: 1 } }), 'e_unknown_bonus');
  await fails(boss.call('admin_give_item', { ...own, p_bonus: { crit: 'much' } }), 'e_bonus_must_be_number');
  await fails(boss.call('admin_give_item', { ...own, p_quality: 'divine' }), 'e_unknown_quality');
  await fails(boss.call('admin_give_item', { ...own, p_quality: null }), 'e_unknown_quality');
  await fails(boss.call('admin_give_item', { ...own, p_rarity: 'divine' }), 'e_unknown_rarity');
  await fails(boss.call('admin_give_item', { ...own, p_count: 21 }), 'e_give_1_20_at');
  await fails(boss.call('admin_give_item', { ...own, p_item: 'no_such_thing' }), 'e_no_such_item');
  assert.equal((await gear()).length, n, 'nothing came of what was refused');
});

test('materials, potions and runes are given and taken, and never fall below nothing', async () => {
  const has = (t, k, id) => num(`select coalesce((select qty from public.character_${t} where character_id = $1 and ${k} = $2), 0)`, [p.heroId, id]);
  assert.equal(await tool('admin_give_resource', { p_char: p.heroId, p_res: 'ore_1', p_qty: 40 }, ['resource', '(now 40)']), 40);
  assert.equal(await tool('admin_give_resource', { p_char: p.heroId, p_res: 'ore_1', p_qty: -15 }, ['resource', '-15']), 25);
  assert.equal(await tool('admin_give_resource', { p_char: p.heroId, p_res: 'ore_1', p_qty: -1000 }, ['resource', '(now 0)']), 0);
  assert.equal(await tool('admin_give_resource', { p_char: p.heroId, p_res: 'ore_1', p_qty: 1000000000 }, ['resource', '+1000000000']), 1000000000);
  await tool('admin_give_resource', { p_char: p.heroId, p_res: 'ore_1', p_qty: 1000000000 }, ['resource', '2000000000']);
  assert.equal(await tool('admin_give_resource', { p_char: p.heroId, p_res: 'ore_1', p_qty: 1000000000 }, ['resource', '2147483647']), 2147483647, 'as many as fit into the bag');
  await fails(boss.call('admin_give_resource', { p_char: p.heroId, p_res: 'moonbeam', p_qty: 1 }), 'e_unknown_resource_2');
  await fails(boss.call('admin_give_resource', { p_char: p.heroId, p_res: 'ore_1', p_qty: 0 }), 'e_amount_must_be_1_2');
  await sql('delete from public.character_consumables where character_id = $1', [p.heroId]);
  assert.equal(await tool('admin_give_consumable', { p_char: p.heroId, p_id: 'bandage', p_qty: 500 }, ['consumable', '(now 500)']), 500, 'more than a pouch holds, if it is meant');
  assert.equal(await has('consumables', 'consumable_id', 'bandage'), 500);
  assert.equal(await tool('admin_give_consumable', { p_char: p.heroId, p_id: 'bandage', p_qty: -600 }, ['consumable', '(now 0)']), 0);
  await fails(boss.call('admin_give_consumable', { p_char: p.heroId, p_id: 'moonbeam', p_qty: 1 }), 'e_unknown_consumable');

  const runes = () => sql('select id, kind, rank, refine, socketed_in from public.character_runes where character_id = $1 order by id', [p.heroId]);
  assert.equal(await tool('admin_give_rune', { p_char: p.heroId, p_kind: 'uruz', p_rank: 3, p_refine: 2, p_count: 2 }, ['rune', 'rank 3, refine 2']), 2);
  const [r1, r2] = await runes();
  assert.deepEqual([r1.kind, r1.rank, r1.refine, r2.kind], ['uruz', 3, 2, 'uruz']);
  await fails(boss.call('admin_give_rune', { p_char: p.heroId, p_kind: 'uruz', p_rank: 11 }), 'e_rank_must_be_1');
  await fails(boss.call('admin_give_rune', { p_char: p.heroId, p_kind: 'uruz', p_count: 51 }), 'e_count_must_be_1');
  await fails(boss.call('admin_give_rune', { p_char: p.heroId, p_kind: 'uruz', p_refine: -1 }), 'e_refine_must_be_0');
  await fails(boss.call('admin_give_rune', { p_char: p.heroId, p_kind: 'moonbeam' }), 'e_unknown_rune');
  await fails(boss.call('admin_take_rune', { p_char: boss.heroId, p_rune: r1.id }), 'e_no_such_rune', 'a rune of another hero is not theirs');
  await tool('admin_take_rune', { p_char: p.heroId, p_rune: r1.id }, ['rune', 'rank 3']);
  assert.deepEqual((await runes()).map((r) => r.id), [r2.id]);
});

test('a rune that is taken out of a piece leaves the piece without its bonus', async () => {
  const { id } = await one(`insert into public.inventory (character_id, item_id) values ($1, 'pale_cleaver') returning id`, [p.heroId]);
  await tool('admin_give_rune', { p_char: p.heroId, p_kind: 'uruz', p_rank: 5 }, ['rune', 'rank 5']);
  const rune = await num('select id from public.character_runes where character_id = $1', [p.heroId]);
  await sql('update public.character_runes set socketed_in = $2, pos = 1 where id = $1', [rune, id]); await sql('select public.rune_sync($1)', [id]);
  const bonus = () => val('select rune_bonus from public.inventory where id = $1', [id]);
  assert.ok(Object.keys(await bonus() ?? {}).length > 0, 'the rune works in the piece');
  await tool('admin_take_rune', { p_char: p.heroId, p_rune: rune }, ['rune', 'rank 5']);
  assert.equal(Object.keys(await bonus() ?? {}).length, 0);
});

test('a skill of the hands and the training of a horse are set, within the bounds', async () => {
  const xp = () => num(`select xp from public.character_proficiencies where character_id = $1 and prof_id = 'mining'`, [p.heroId]);
  assert.equal(await tool('admin_set_prof', { p_char: p.heroId, p_prof: 'mining', p_level: 40 }, ['proficiency', 'set to 40']), 40);
  assert.equal(await xp(), await num('select public.prof_xp_for(40)'));
  await tool('admin_set_prof', { p_char: p.heroId, p_prof: 'mining', p_level: 0 }, ['proficiency', 'set to 0']);
  assert.equal(await xp(), 0);
  await fails(boss.call('admin_set_prof', { p_char: p.heroId, p_prof: 'mining', p_level: 101 }), 'e_level_must_be_0');
  await fails(boss.call('admin_set_prof', { p_char: p.heroId, p_prof: 'juggling', p_level: 1 }), 'e_unknown_proficiency');

  const { id: horse } = await one(`insert into public.inventory (character_id, item_id) values ($1, 'hill_pony') returning id`, [p.heroId]);
  const { id: blade } = await one(`insert into public.inventory (character_id, item_id) values ($1, 'pale_cleaver') returning id`, [p.heroId]);
  const t = { p_char: p.heroId, p_inv: horse, p_gait: 3, p_bags: 2, p_barding: 1 };
  await tool('admin_train_mount', t, ['mount', 'gait 3, bags 2, barding 1']);
  const train = () => val('select mount_train from public.inventory where id = $1', [horse]);
  assert.deepEqual(await train(), { gait: 3, bags: 2, barding: 1 });
  for (const bad of [{ p_gait: -1 }, { p_bags: 1001 }, { p_barding: null }]) await fails(boss.call('admin_train_mount', { ...t, ...bad }), 'e_training_levels_must_be');
  await fails(boss.call('admin_train_mount', { ...t, p_inv: blade }), 'e_that_not_one_their');
  await fails(boss.call('admin_train_mount', { ...t, p_char: boss.heroId }), 'e_that_not_one_their');
  assert.deepEqual(await train(), { gait: 3, bags: 2, barding: 1 });
});

// ---------------------------------------------------------------- what everybody hears

test('the administrators talk among themselves, and what they announce is heard by all', async () => {
  await fails(p.call('admin_say', { p_body: 'let me in' }), 'e_admins_only');
  await boss.call('admin_say', { p_body: '  the gate is open  ' });
  assert.deepEqual(await one('select character_id, author, kind, body from public.admin_chat order by id desc limit 1'), { character_id: boss.heroId, author: 'Keeperone', kind: 'player', body: 'the gate is open' });
  await boss.call('admin_say', { p_body: 'x'.repeat(900) });
  assert.equal(await num('select length(body) from public.admin_chat order by id desc limit 1'), 500);
  await fails(boss.call('admin_say', { p_body: '   ' }), 'e_say_something');
  await tool('admin_announce', { p_text: '  The market opens at noon.  ' }, ['announce', 'everyone | The market opens at noon.']);
  assert.deepEqual(await one('select kind, body from public.chat_messages order by id desc limit 1'), { kind: 'system', body: 'The market opens at noon.' });
  await fails(boss.call('admin_announce', { p_text: ' ' }), 'e_write_something_announce');
});

test('the lines of one hero are taken out of the chat, those of the last hours only', async () => {
  const say = (q, body, hours) => sql(`insert into public.chat_messages (character_id, author, kind, body, created_at) values ($1, 'x', 'player', $2, now() - make_interval(hours => $3))`, [q.heroId, body, hours]);
  await say(p, 'just now', 0); await say(p, 'an hour ago', 1); await say(p, 'long ago', 30); await say(boss, 'not mine', 0);
  assert.equal(await tool('admin_mod_purge', { p_char: p.heroId, p_hours: 24 }, ['chat_purge', '2 lines from the last 24 h']), 2);
  assert.deepEqual((await sql(`select body from public.chat_messages where character_id = any ($1) order by id`, [[p.heroId, boss.heroId]])).map((r) => r.body), ['long ago', 'not mine']);
});

test('a trade is called off: both read of it and keep what is theirs', async () => {
  const other = await Player.create('Traderone');
  const { id } = await one(`insert into public.trades (a, b, status) values ($1, $2, 'open') returning id`, [p.heroId, other.heroId]);
  const { id: blade } = await one(`insert into public.inventory (character_id, item_id) values ($1, 'pale_cleaver') returning id`, [p.heroId]);
  await tool('admin_trade_cancel', { p_id: id }, ['trade', 'Playerone & Traderone']);
  const t = await one('select status, closed_at from public.trades where id = $1', [id]);
  assert.equal(t.status, 'cancelled'); assert.ok(t.closed_at);
  assert.match(await journal('Your trade%'), /with Traderone was called off/);
  assert.equal(await val('select character_id from public.inventory where id = $1', [blade]), p.heroId);
  await fails(boss.call('admin_trade_cancel', { p_id: id }), 'e_that_trade_not_open');
});

// ---------------------------------------------------------------- guilds, towns and lands

test('a guild is looked at with its people, its storehouse, its lands and its towns, and the storehouse is filled', async () => {
  const g = await guild('Tool Hall', 'TOOL', { gold: 700 }), t = await town(g);
  assert.equal(Number(await tool('admin_guild_resource', { p_guild: g, p_res: 'ore_1', p_qty: 90 }, ['guild_resource', 'Tool Hall | +90'])), 90);
  assert.equal(Number(await tool('admin_guild_resource', { p_guild: g, p_res: 'ore_1', p_qty: -40 }, ['guild_resource', '(now 50)'])), 50);
  const a = await tool('admin_guild', { p_guild: g }, null);
  assert.deepEqual([a.guild.name, Number(a.guild.treasury)], ['Tool Hall', 700]);
  assert.deepEqual(a.members.map((m) => [m.name, m.rank]), [['Playerone', 'leader']]);
  assert.deepEqual(a.storehouse.map((r) => [r.id, Number(r.qty)]), [['ore_1', 50]]);
  assert.deepEqual(a.lands.map((l) => l.id), [LAND]);
  assert.deepEqual(a.settlements.map((s) => [Number(s.id), s.type, s.zone]), [[t.id, 'city', t.zone]]);
  assert.equal(Number(await tool('admin_guild_resource', { p_guild: g, p_res: 'ore_1', p_qty: -400 }, ['guild_resource', '(now 0)'])), 0);
  await fails(boss.call('admin_guild_resource', { p_guild: g, p_res: 'moonbeam', p_qty: 1 }), 'e_unknown_resource_2');
  await fails(boss.call('admin_guild_resource', { p_guild: g, p_res: 'ore_1', p_qty: 0 }), 'e_amount_must_not_be');
  await fails(boss.call('admin_guild_resource', { p_guild: NOBODY, p_res: 'ore_1', p_qty: 1 }), 'e_no_such_guild');
  await fails(boss.call('admin_guild', { p_guild: NOBODY }), 'e_no_such_guild');
});

test('a building of a city: begun, paid for, finished or called off with everything given back', async () => {
  const g = await guild(), t = await town(g), at = (p_op, p_fac = 'junk') => ({ p_id: t.id, p_fac, p_op });
  const stands = (fac) => num(`select count(*) from public.city_spots where id = 'c' || $1 || '_' || $2`, [t.id, fac]);
  const work = (fac = 'junk') => one('select gold_paid::int gold, paid, ends_at > now() as runs from public.city_builds where settlement_id = $1 and facility = $2', [t.id, fac]);
  await fails(boss.call('admin_city_build', at('finish')), 'e_nothing_being_built_there');
  await tool('admin_city_build', at('start'), ['city', 'start:']);
  assert.deepEqual(await work(), { gold: 0, paid: {}, runs: null });
  await tool('admin_city_build', at('deliver'), ['city', 'deliver:']);
  const cost = await one(`select cost::int, res from public.city_facilities where id = 'junk'`);
  assert.deepEqual(await work(), { gold: cost.cost, paid: cost.res, runs: true });
  assert.deepEqual(await val(`select public.city_build_left(b) from public.city_builds b where settlement_id = $1`, [t.id]), {}, 'nothing is missing any more');
  await tool('admin_city_build', at('finish'), ['city', 'finish:']);
  assert.equal(await stands('junk'), 1); assert.equal(await work(), undefined);
  await fails(boss.call('admin_city_build', at('start')), 'e_already_built');

  await tool('admin_city_build', at('start', 'tools'), ['city', 'start:']);
  await sql(`update public.city_builds set gold_paid = 200, paid = '{"plank_1": 7}' where settlement_id = $1 and facility = 'tools'`, [t.id]);
  await tool('admin_city_build', at('cancel', 'tools'), ['city', 'cancel:']);
  assert.equal(await num('select treasury from public.guilds where id = $1', [g]), 200);
  assert.equal(await num(`select qty from public.guild_resources where guild_id = $1 and resource_id = 'plank_1'`, [g]), 7);
  assert.equal(await stands('tools'), 0);
  await fails(boss.call('admin_city_build', at('start', 'moonbeam')), 'e_unknown_building');
  await sql(`insert into public.city_builds (settlement_id, facility) values ($1, 'tools')`, [t.id]);
  await fails(boss.call('admin_city_build', at('dance', 'tools')), 'e_unknown_step');
  await fails(boss.call('admin_city_build', { ...at('start'), p_id: -1 }), 'e_no_such_city');
});

test('a building is put into a city or taken away, and whoever stood in it is outside', async () => {
  const g = await guild(), t = await town(g), at = (p_add, p_fac = 'junk') => ({ p_id: t.id, p_fac, p_add }), spot = `c${t.id}_junk`;
  await sql(`insert into public.city_builds (settlement_id, facility) values ($1, 'junk')`, [t.id]);
  await tool('admin_city_facility', at(true), ['city', 'added']);
  assert.equal(await val('select city from public.city_spots where id = $1', [spot]), t.zone);
  assert.equal(await num('select count(*) from public.city_builds where settlement_id = $1', [t.id]), 0, 'the building site is gone');
  await p.moveTo(t.zone); await sql('update public.characters set city_spot = $2 where id = $1', [p.heroId, spot]);
  await tool('admin_city_facility', at(false), ['city', 'removed']);
  assert.equal(await num('select count(*) from public.city_spots where id = $1', [spot]), 0);
  assert.deepEqual([(await hero()).city_spot, (await hero()).location], [null, t.zone]);
  await fails(boss.call('admin_city_facility', at(true, 'moonbeam')), 'e_unknown_building');
  const v = await one(`insert into public.settlements (region, guild_id, type, name, x, y) select $1, $2, 'village', 'Toolham', r.x - 0.3, r.y from public.regions r where r.id = $1 returning id`, [LAND, g]);
  await fails(boss.call('admin_city_facility', { ...at(true), p_id: v.id }), 'e_no_such_city');
});

test('what a building costs is set, in gold, materials and time', async () => {
  const is = () => one(`select cost::int, res, build_secs::int secs from public.city_facilities where id = 'junk'`), was = await is();
  await tool('admin_facility_cost', { p_fac: 'junk', p_cost: 1234, p_res: { ore_1: 5 }, p_secs: 60 }, ['city', '1234 gold']);
  assert.deepEqual(await is(), { cost: 1234, res: { ore_1: 5 }, secs: 60 });
  await tool('admin_facility_cost', { p_fac: 'junk', p_cost: was.cost, p_res: null, p_secs: 0 }, ['city', '{}']);
  assert.deepEqual(await is(), { cost: was.cost, res: {}, secs: 0 });
  await fails(boss.call('admin_facility_cost', { p_fac: 'junk', p_cost: -1, p_res: {}, p_secs: 60 }), 'e_numbers_must_be_0');
  await fails(boss.call('admin_facility_cost', { p_fac: 'junk', p_cost: 1, p_res: { moonbeam: 1 }, p_secs: 60 }), 'e_unknown_resource');
  await fails(boss.call('admin_facility_cost', { p_fac: 'moonbeam', p_cost: 1, p_res: {}, p_secs: 60 }), 'e_unknown_building');
});

test('a settlement is given its level and its soldiers, or taken off the map, and the people in it stand on the road', async () => {
  const g = await guild(), t = await town(g);
  await tool('admin_settlement_set', { p_id: t.id, p_level: 7, p_soldiers: 321 }, ['settlement', 'level 7, 321 soldiers']);
  assert.deepEqual(await one('select level, soldiers from public.settlements where id = $1', [t.id]), { level: 7, soldiers: 321 });
  for (const [bad, k] of [[{ p_level: 0 }, 'e_level_must_be_1'], [{ p_level: 1001 }, 'e_level_must_be_1'], [{ p_soldiers: -1 }, 'e_soldiers_must_be_0'], [{ p_soldiers: null }, 'e_soldiers_must_be_0'], [{ p_id: -1 }, 'e_no_such_settlement']]) {
    await fails(boss.call('admin_settlement_set', { p_id: t.id, p_level: 5, p_soldiers: 5, ...bad }), k);
  }
  await boss.call('admin_city_facility', { p_id: t.id, p_fac: 'junk', p_add: true });
  await p.moveTo(t.zone); await sql('update public.characters set city_spot = $2 where id = $1', [p.heroId, `c${t.id}_junk`]);
  await tool('admin_settlement_delete', { p_id: t.id }, ['settlement', 'Toolstead | deleted']);
  assert.equal(await num('select count(*) from public.settlements where id = $1', [t.id]), 0);
  assert.equal(await num('select count(*) from public.city_spots where city = $1', [t.zone]), 0);
  assert.equal(await num('select count(*) from public.zones where id = $1', [t.zone]), 0);
  const h = await hero();
  assert.deepEqual([h.location, h.city_spot, h.action], [await val('select entry from public.regions where id = $1', [LAND]), null, null]);
  await fails(boss.call('admin_settlement_delete', { p_id: t.id }), 'e_no_such_settlement');
});

test('the people, the food and the peace of a land are set', async () => {
  const land = { p_region: LAND, p_pop: 500, p_food: 800, p_stab: 75 };
  await tool('admin_land_economy', land, ['land_economy', 'population 500, food 800, stability 75']);
  const is = () => one('select population::int pop, food::int, stability::int stab, updated_at = now() as fresh from public.land_economy where region = $1', [LAND]);
  assert.deepEqual(await is(), { pop: 500, food: 800, stab: 75, fresh: true });
  for (const bad of [{ p_pop: -1 }, { p_food: -1 }, { p_stab: 101 }, { p_stab: -1 }, { p_pop: null }, { p_stab: null }]) await fails(boss.call('admin_land_economy', { ...land, ...bad }), 'e_population_food_must_be');
  await fails(boss.call('admin_land_economy', { ...land, p_region: 'moonbeam' }), 'e_unknown_land');
  assert.deepEqual(await is(), { pop: 500, food: 800, stab: 75, fresh: true });
});

test('places are moved on the map of their own land only, and not far', async () => {
  const [z, far] = [await val('select id from public.zones where region = $1 order by id limit 1', [LAND]), await val(`select id from public.zones where region <> $1 and region is not null order by id limit 1`, [LAND])];
  const is = () => one('select region, dx::float, dy::float, locked from public.place_spots where key = $1', [z]);
  assert.equal(await tool('admin_place_spots_save', { p_region: LAND, p_spots: JSON.stringify([{ key: z, dx: 1.25, dy: -0.5 }]) }, ['places', 'placed 1 places']), 1);
  assert.deepEqual(await is(), { region: LAND, dx: 1.25, dy: -0.5, locked: true });
  await tool('admin_place_spots_save', { p_region: LAND, p_spots: JSON.stringify([{ key: z, dx: 2, dy: 0, locked: false }]) }, ['places', 'placed 1 places']);
  assert.deepEqual(await is(), { region: LAND, dx: 2, dy: 0, locked: false });
  await fails(boss.call('admin_place_spots_save', { p_region: LAND, p_spots: JSON.stringify([{ key: z, dx: 3, dy: 0 }, { key: far, dx: 0, dy: 0 }]) }), 'e_place_not_in_land');
  await fails(boss.call('admin_place_spots_save', { p_region: LAND, p_spots: JSON.stringify([{ key: z, dx: 7, dy: 0 }]) }), 'e_place_too_far');
  await fails(boss.call('admin_place_spots_save', { p_region: LAND, p_spots: JSON.stringify({}) }), 'e_place_spots_none');
  await fails(boss.call('admin_place_spots_save', { p_region: 'moonbeam', p_spots: JSON.stringify([]) }), 'e_no_such_land');
  assert.deepEqual(await is(), { region: LAND, dx: 2, dy: 0, locked: false }, 'nothing of what was refused was kept');
});

// ---------------------------------------------------------------- sieges

/** A siege of the land by one guild against another (or against a crown): it begins in so many minutes. */
async function siege(inMin, { defender = null } = {}) {
  await sql('delete from public.sieges where region = $1', [LAND]);
  const att = await guild('Tool Rams', 'RAMS', { folk: [] });
  return num(`insert into public.sieges (region, attacker, attacker_name, attacker_tag, attacker_color, defender_kind, defender_ref, starts_at, ends_at, garrison_max, garrison_hp)
    values ($1, $2, 'Tool Rams', 'RAMS', '#cc3333', $3, $4, now() + make_interval(mins => $5), now() + make_interval(mins => $5) + public.siege_window(), 1000, 1000) returning id`, [LAND, att, defender ? 'guild' : 'kingdom', defender ?? 'sunreach', inMin]);
}
const siegeIs = (id) => one('select status, starts_at <= now() as open, breached_at is not null as breached, resolved_at is not null as over, garrison_hp::int hp from public.sieges where id = $1', [id]);
const heard = (q) => num('select count(*) from public.chat_messages where created_at >= now() and body like $1', [q]);

test('a siege is called off: the land stays with its holders', async () => {
  const id = await siege(-10), owner = await one('select owner_kind, owner_ref from public.regions where id = $1', [LAND]);
  await tool('admin_siege_cancel', { p_id: id }, ['siege', 'siege cancelled']);
  assert.deepEqual(await siegeIs(id), { status: 'cancelled', open: true, breached: false, over: true, hp: 1000 });
  assert.deepEqual(await one('select owner_kind, owner_ref from public.regions where id = $1', [LAND]), owner);
  assert.equal(await heard('The siege of % was called off%'), 1);
  await fails(boss.call('admin_siege_cancel', { p_id: id }), 'e_no_such_siege_running');
  await fails(boss.call('admin_siege_step', { p_id: id }), 'e_no_such_siege_running');
});

test('a siege is taken one step further each time: it opens, the walls break, the battle is fought', async () => {
  const id = await siege(60, { defender: await guild('Tool Wall', 'WALL') });
  assert.equal(await tool('admin_siege_step', { p_id: id }, ['siege', 'assault opened']), 'assault opened');
  assert.deepEqual(await siegeIs(id), { status: 'pending', open: true, breached: false, over: false, hp: 1000 });
  assert.equal(await tool('admin_siege_step', { p_id: id }, ['siege', 'walls broken']), 'walls broken');
  assert.deepEqual(await siegeIs(id), { status: 'pending', open: true, breached: true, over: false, hp: 0 });
  assert.equal(await tool('admin_siege_step', { p_id: id }, ['siege', 'battle fought']), 'battle fought');
  const s = await siegeIs(id);
  assert.ok(s.over || await num(`select count(*) from public.pvp_fights where siege_id = $1`, [id]) === 1, JSON.stringify(s));
});

// ---------------------------------------------------------------- the Junk Dealer's cart

test('the cart of the Junk Dealer is filled again as often as it is wanted, and lots with a bid stay with the bidder', async () => {
  const city = 'hearthmoor', h = await num('select public.junk_hour()');
  const lots = () => sql('select hour, slot, ref, bidder from public.junk_stock where city = $1 and hour = $2 order by slot', [city, h]);
  await sql('select public.junk_refresh($1)', [city]);
  assert.ok((await lots()).length > 3);
  for (let round = 0; round < 3; round++) {
    const mine = await one(`update public.junk_stock set bidder = $1, bid = 50, bid_at = now(), bids = 1, ends_at = now() + interval '10 minutes' where city = $2 and hour = $3 and slot = (select min(slot) from public.junk_stock where city = $2 and hour = $3) returning ref, price`, [p.heroId, city, h]);
    const n = await tool('admin_junk_restock', { p_city: city }, ['junk', 'restocked']);
    assert.equal((await lots()).length, n); assert.ok(n > 3);
    assert.ok((await lots()).every((l) => l.bidder === null), 'a new cart');
    assert.equal(await num('select count(*) from public.junk_stock where city = $1 and bidder = $2 and not settled', [city, p.heroId]), round + 1, `${mine.ref} still has its bidder`);
  }
  await fails(boss.call('admin_junk_restock', { p_city: LAND }), 'e_that_city_has_no');
});

test('auctions of the cart that have ended are settled at once: the piece goes to the bidder', async () => {
  const city = 'hearthmoor', h = await num('select public.junk_hour()');
  await sql('select public.junk_refresh($1)', [city]);
  const lot = await one(`update public.junk_stock set bidder = $1, bid = 50, bid_at = now(), bids = 1, kind = 'resource', ref = 'ore_1', qty = 3, stock = 1, ends_at = now() - interval '1 second'
     where city = $2 and hour = $3 and slot = (select min(slot) from public.junk_stock where city = $2 and hour = $3) returning slot`, [p.heroId, city, h]);
  const ore = () => num(`select coalesce((select sum(qty) from public.character_resources where character_id = $1 and resource_id = 'ore_1'), 0)`, [p.heroId]);
  assert.equal(await tool('admin_junk_settle', {}, ['junk', 'settled 1 ended auctions']), 1);
  assert.equal(await val('select settled from public.junk_stock where city = $1 and hour = $2 and slot = $3', [city, h, lot.slot]), true);
  assert.ok(await ore() > 0);
  assert.equal(await tool('admin_junk_settle', {}, ['junk', 'settled 0']), 0, 'once');
});
