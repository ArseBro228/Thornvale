// The small choices of a player (a way through the city, a portrait, arrows, settings, who comes along): each one changes the own
// hero only, and only to something that exists.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, GameError, sql } from './helpers.mjs';

useDb();

const code = (e) => { assert.ok(e instanceof GameError, String(e)); return JSON.parse(e.details ?? '{}').k; };
const fails = (promise, k) => assert.rejects(promise, (e) => { assert.equal(code(e), k, e.message); return true; });
const one = async (q, a = []) => Object.values((await sql(q, a))[0] ?? { x: null })[0];
const set = (p, what, ...a) => sql(`update public.characters set ${what} where id = $1`, [p.heroId, ...a]);
/** A hero in the middle of a fight. */
async function fighter(name) {
  const p = await Player.create(name);
  await p.moveTo('mossy_hollow');
  await p.call('start_fight', { p_monster: 'thornrat' });
  return p;
}

test('a walk through the city takes its time, and starts anew when the player thinks again', async () => {
  const p = await Player.create('Stroller');
  await fails(p.call('city_walk', { p_spot: 'hm_gate' }), 'e_are_already_there');
  await fails(p.call('city_walk', { p_spot: 'crownwatch_board' }), 'e_that_not_in_this');
  await fails(p.call('city_walk', { p_spot: 'nowhere' }), 'e_that_not_in_this');
  await p.call('city_walk', { p_spot: 'hm_harbour' });
  let h = await p.hero();
  assert.deepEqual([h.action, h.city_spot, h.walk_to], ['walk', 'hm_gate', 'hm_harbour']);
  assert.ok(h.action_ends_at > h.action_started_at);
  await p.call('city_walk', { p_spot: 'hm_workshop_melee' });
  h = await p.hero();
  assert.deepEqual([h.city_spot, h.walk_to], ['hm_gate', 'hm_workshop_melee'], 'still from where the walk began');
  await set(p, `action_ends_at = now()`);
  await p.call('sync');
  h = await p.hero();
  assert.deepEqual([h.action, h.city_spot, h.walk_to], [null, 'hm_workshop_melee', null]);
  await set(p, `action = 'craft', action_ends_at = now() + interval '1 hour'`);
  await fails(p.call('city_walk', { p_spot: 'hm_gate' }), 'e_are_busy');
});

test('a planned way is given up by its own hero, and goes on leg by leg', async () => {
  const [p, q] = [await Player.create('Wayfarer'), await Player.create('Pilgrim')];
  for (const x of [p, q]) await set(x, `route = '{millbrook}', walk_route = '{hm_harbour}', level = 20`);
  await p.call('stop_route'); await p.call('stop_walk');
  assert.deepEqual([(await p.hero()).route, (await p.hero()).walk_route], [[], []]);
  assert.deepEqual([(await q.hero()).route, (await q.hero()).walk_route], [['millbrook'], ['hm_harbour']]);
  await fails(p.call('continue_route'), 'e_have_no_route_planned');
  await set(q, `auto_monster = 'thornrat'`);
  await fails(q.call('continue_route'), 'e_stop_auto_combat_first');
  await set(q, 'auto_monster = null');
  await q.call('continue_route');
  const h = await q.hero();
  assert.deepEqual([h.action, h.route], ['travel', []]);
  assert.ok(h.action_ends_at > h.action_started_at);
  await set(q, `route = '{millbrook}'`);
  await assert.rejects(q.call('continue_route'), GameError, 'one leg at a time');
});

test('a portrait is one of the two there are', async () => {
  const [p, q] = [await Player.create('Sitter'), await Player.create('Painter')], was = (await q.hero()).portrait;
  for (const look of ['f', 'm']) { assert.equal(await p.call('set_portrait', { p_look: look }), look); assert.equal((await p.hero()).portrait, look); }
  for (const look of ['x', '', null]) await fails(p.call('set_portrait', { p_look: look }), 'e_portrait_unknown');
  assert.deepEqual([(await p.hero()).portrait, (await q.hero()).portrait], ['m', was]);
});

test('arrows are chosen among those the hero can use, not in a fight', async () => {
  const p = await Player.create('Fletcher');
  await set(p, 'level = 8');
  await p.call('set_arrows', { p_item: 'arrows_broadhead' });
  assert.equal((await p.hero()).arrow_pick, 'arrows_broadhead');
  await fails(p.call('set_arrows', { p_item: 'arrows_fire' }), 'e_need_level_for');
  await fails(p.call('set_arrows', { p_item: 'pale_cleaver' }), 'e_those_are_not_arrows');
  assert.equal((await p.hero()).arrow_pick, 'arrows_broadhead');
  await p.call('set_arrows', { p_item: null });
  assert.equal((await p.hero()).arrow_pick, null, 'whatever is there');
  await fails((await fighter('Archer')).call('set_arrows', { p_item: 'arrows_rough' }), 'e_finish_fight_first');
});

test('rules for salvaging: a list of at most twelve, and nothing that is no list of rules', async () => {
  const p = await Player.create('Sorter'), rule = { name: 'Plain', on: true, rarities: ['trash'] }, kept = async () => (await p.hero()).auto_salvage;
  const cfg = { on: true, keep: {}, rules: Array(12).fill(rule) };
  await p.call('set_auto_salvage', { p_cfg: cfg });
  assert.deepEqual(await kept(), cfg);
  await fails(p.call('set_auto_salvage', { p_cfg: { ...cfg, rules: Array(13).fill(rule) } }), 'e_at_most_12_rules');
  await fails(p.call('set_auto_salvage', { p_cfg: { ...cfg, rules: [{ ...rule, name: 'x'.repeat(20000) }] } }), 'e_too_many_settings');
  await fails(p.call('set_auto_salvage', { p_cfg: '[]' }), 'e_bad_settings');
  assert.deepEqual(await kept(), cfg, 'what is refused changes nothing');
  await p.call('set_auto_salvage', { p_cfg: { on: true, rules: 'everything' } });
  assert.deepEqual(await kept(), { on: true, rules: [] }, 'no list, no rules');
});

test('how a hero fights alone and in a group stays within its limits', async () => {
  const p = await Player.create('Tactician');
  assert.deepEqual(await p.call('set_auto_style', { p_monster: 'thornrat', p_style: { heal_below: 200, flee_below: -5, rest_at: 5 } }), { skill: true, heal_below: 90, flee_below: 0, rest_at: 10, keep_going: false });
  assert.equal(await one(`select auto_style ->> 'heal_below' from public.monster_records where character_id = $1 and monster_id = 'thornrat'`, [p.heroId]), '90');
  await fails(p.call('set_auto_style', { p_monster: 'mother_bramble', p_style: {} }), 'e_auto_combat_works_on');
  await p.call('set_group_style', { p_style: { role: 'tank', potions: true } });
  const s = await p.call('set_group_style', { p_style: { heal_ally_below: 300, guard_ally_below: -1, join: false } });
  assert.deepEqual([s.role, s.potions, s.heal_ally_below, s.guard_ally_below, s.join], ['tank', true, 100, 0, false], 'what is not named stays');
  assert.deepEqual((await p.hero()).group_style, s);
  await fails(p.call('set_group_style', { p_style: { role: 'king' } }), 'e_unknown_role');
});

test('one companion fights beside a hero, two from level 25, and only the own ones', async () => {
  const [p, q] = [await Player.create('Captain'), await Player.create('Rival')];
  const hire = (h, name) => one(`insert into public.character_companions (character_id, merc_id, name, level, active) select $1, id, $2, 5, false from public.mercenaries order by id limit 1 returning id`, [h.heroId, name]).then(Number);
  const [a, b, c, other] = [await hire(p, 'Ana'), await hire(p, 'Bor'), await hire(p, 'Cel'), await hire(q, 'Dan')];
  const go = (id, on = true) => p.call('companion_set_active', { p_id: id, p_active: on });
  const along = async () => (await sql(`select name from public.character_companions where active order by name`)).map((r) => r.name);
  await set(p, 'level = 24');
  await go(a); await go(a);
  await fails(go(b), 'e_only_companion_can_fight');
  await set(p, 'level = 25');
  await go(b);
  await fails(go(c), 'e_only_companion_can_fight');
  await fails(go(other), 'e_not_companion');
  assert.deepEqual(await along(), ['Ana', 'Bor']);
  await go(a, false); await go(c);
  assert.deepEqual(await along(), ['Bor', 'Cel']);
  const f = await fighter('Embattled'), mine = await hire(f, 'Eve');
  await fails(f.call('companion_set_active', { p_id: mine, p_active: true }), 'e_not_in_middle_fight');
});

test('a guild hears its members, not too fast and not too long', async () => {
  const [p, out] = [await Player.create('Speaker'), await Player.create('Stranger')];
  const g = await one(`insert into public.guilds (name, tag, side) values ('Talkers', 'TLK', 'kaldmark') returning id`);
  await sql(`insert into public.guild_members (character_id, guild_id, rank) values ($1, $2, 'member')`, [p.heroId, g]);
  const said = async () => (await sql(`select author, body from public.guild_chat where guild_id = $1 and character_id is not null order by id`, [g])).map((r) => `${r.author}: ${r.body}`);
  await p.call('guild_say', { p_body: '  Good evening  ' });
  await fails(p.call('guild_say', { p_body: 'and again' }), 'e_slow_down_little');
  await p.call('guild_say', { p_body: '   ' });
  await fails(out.call('guild_say', { p_body: 'hello' }), 'e_are_not_in_guild');
  assert.deepEqual(await said(), ['Speaker: Good evening']);
  await set(p, `last_chat_at = now() - interval '1 minute'`);
  await p.call('guild_say', { p_body: 'la '.repeat(200) });
  assert.ok((await said())[1].length <= 'Speaker: '.length + 280);
});

test('a contract of the war is given back by the one who took it', async () => {
  const [p, q] = [await Player.create('Deserter'), await Player.create('Soldier')];
  for (const x of [p, q]) await sql(`insert into public.war_contracts (character_id, front, need, reward, expires_at) select $1, id, 5, 100, now() + interval '1 day' from public.war_fronts order by id limit 1`, [x.heroId]);
  await p.call('war_drop');
  assert.deepEqual((await sql('select character_id from public.war_contracts where character_id = any ($1)', [[p.heroId, q.heroId]])).map((r) => r.character_id), [q.heroId]);
  assert.equal(Number((await p.hero()).gold), 10, 'nothing is paid for it');
});

test('the goods an order can ask for belong to the trade', async () => {
  const p = await Player.create('Client');
  const mining = await p.call('order_catalog_for', { p_prof: 'mining' }), none = await p.call('order_catalog_for', { p_prof: 'juggling' });
  assert.ok(mining.length > 0 && mining.every((x) => x.kind && x.what && x.name && x.tier >= 1), JSON.stringify(mining.slice(0, 2)));
  assert.deepEqual(none, []);
});
