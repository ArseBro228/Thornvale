// v0.22.26: companion rarities, classes and trees; recruit board; companion XP; Ascension with Oath materials.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, GameError, sql, playFight } from './helpers.mjs';

useDb();

async function atTavern(p, level = 20) {
  await sql(`update public.characters set level = $2, gold = 5000000, str = 300, vit = 300, dex = 150, agi = 80,
               location = 'hearthmoor', city_spot = 'hm_tavern' where id = $1`, [p.heroId, level]);
  await sql(`update public.characters set hp = (select max_hp from public.char_stats($1)) where id = $1`, [p.heroId]);
}
async function hireOne(p, rarity = 'rare', merc = 'hedge_witch') {
  await p.call('tavern_state');
  await sql(`update public.tavern_boards set recruits = jsonb_set(jsonb_set(jsonb_set(recruits, '{0,taken}', 'false'), '{0,rarity}', to_jsonb($2::text)), '{0,merc}', to_jsonb($3::text))
              where character_id = $1`, [p.heroId, rarity, merc]);
  await p.call('tavern_hire_recruit', { p_slot: 1 });
  return (await sql(`select * from public.character_companions where character_id = $1`, [p.heroId]))[0];
}

test('every class has two branches of 7 nodes; rarities grow the tree', async () => {
  const br = await sql(`select cls, branch, count(*)::int n from public.companion_nodes where cls is not null group by 1, 2`);
  const classes = (await sql(`select count(distinct class)::int n from public.subclasses`))[0].n;
  assert.equal(br.length, 2 * classes);
  assert.ok(br.every((b) => b.n === 7));
  const mercs = await sql(`select distinct cls from public.mercenaries`);
  assert.equal(mercs.length, classes);
  const r = await sql(`select id, cap, array_length(branches, 1) nb, depth from public.companion_rarities order by sort`);
  assert.deepEqual(r.map((x) => x.cap), [20, 30, 40, 50, 60, 70]);
  assert.deepEqual(r.map((x) => x.nb), [2, 3, 4, 5, 6, 7]);
});

test('the recruit board offers 4 recruits; hiring one takes it off the board', async () => {
  const p = await Player.create('Recruiter');
  await atTavern(p);
  const st = await p.call('tavern_state');
  assert.equal(st.board.length, 4);
  assert.ok(st.board.every((b) => b.rarity !== 'mythical' && b.cls));
  await p.call('tavern_hire_recruit', { p_slot: 2 });
  const st2 = await p.call('tavern_state');
  assert.equal(st2.board[1].taken, true);
  assert.equal(st2.mine.length, 1);
  assert.equal(st2.mine[0].rarity, st.board[1].rarity);
  assert.ok(st2.mine[0].level <= st.board[1].cap);
  await assert.rejects(p.call('tavern_hire_recruit', { p_slot: 2 }), (e) => /e_cmp_recruit_gone/.test(e.details));
  await p.call('tavern_reroll');
  const st3 = await p.call('tavern_state');
  assert.ok(st3.board.every((b) => !b.taken));
});

test('points follow level; nodes need the one before; branches follow rarity and class', async () => {
  const p = await Player.create('Treewright');
  await atTavern(p, 20);
  const cc = await hireOne(p, 'common', 'hedge_witch');   // a druid
  assert.equal(cc.level, 20);
  await assert.rejects(p.call('companion_learn', { p_id: cc.id, p_node: 'cls_druid_a_1' }), (e) => /e_cmp_need_prev/.test(e.details));
  await assert.rejects(p.call('companion_learn', { p_id: cc.id, p_node: 'might_0' }), (e) => /e_cmp_not_in_tree/.test(e.details));
  await assert.rejects(p.call('companion_learn', { p_id: cc.id, p_node: 'cls_warden_a_0' }), (e) => /e_cmp_not_in_tree/.test(e.details));
  await assert.rejects(p.call('companion_learn', { p_id: cc.id, p_node: 'cls_druid_a_3' }), (e) => /e_cmp_not_in_tree|e_cmp_need_prev/.test(e.details));
  for (const n of ['cls_druid_a_0', 'cls_druid_a_0', 'cls_druid_a_0', 'cls_druid_a_1']) await p.call('companion_learn', { p_id: cc.id, p_node: n });
  await assert.rejects(p.call('companion_learn', { p_id: cc.id, p_node: 'cls_druid_a_0' }), (e) => /e_cmp_mastered/.test(e.details));
  await sql(`update public.character_companions set level = 3 where id = $1`, [cc.id]);
  await assert.rejects(p.call('companion_learn', { p_id: cc.id, p_node: 'guard_0' }), (e) => /e_cmp_no_points/.test(e.details));
  await p.call('companion_tree_reset', { p_id: cc.id });
  const [after] = await sql(`select tree from public.character_companions where id = $1`, [cc.id]);
  assert.deepEqual(after.tree, {});
});

test('a companion with a full tree fights, levels from the win and keeps its cap', async () => {
  const p = await Player.create('Packleader');
  await atTavern(p, 30);
  const cc = await hireOne(p, 'legendary', 'shieldmaiden');
  // every node of its tree, maxed
  await sql(`update public.character_companions cc set level = 20, xp = 0, tree = (
      select jsonb_object_agg(n.id, n.max_rank) from public.companion_nodes n, public.companion_rarities r
       where r.id = 'legendary' and n.branch = any(r.branches) and n.depth < r.depth and (n.cls is null or n.cls = 'warden'))
     where id = $1`, [cc.id]);
  await p.moveTo('mossy_hollow');
  await sql(`update public.characters set city_spot = null where id = $1`, [p.heroId]);
  await p.call('start_fight', { p_monster: 'thornrat' });
  const { battle } = await playFight(p);
  const pet = battle.pets.find((x) => x.hired);
  assert.ok(pet && pet.fx && pet.rarity === 'legendary');
  assert.equal(battle.status, 'won');
  const [after] = await sql(`select level, xp, wins from public.character_companions where id = $1`, [cc.id]);
  assert.ok(after.xp > 0 || after.level > 20, JSON.stringify(after));
  // XP never lifts it past its hero
  await sql(`select public.companion_give_xp($1, 999999999)`, [cc.id]);
  const [capped] = await sql(`select level from public.character_companions where id = $1`, [cc.id]);
  assert.equal(capped.level, 30);
});

test('long fights with every class tree play out without errors', async () => {
  const p = await Player.create('Gauntlet');
  await atTavern(p, 70);
  await sql(`update public.characters set str = 1, dex = 1, intellect = 1, vit = 5000 where id = $1`, [p.heroId]);
  const mercs = ['sellsword', 'ember_adept', 'hedge_archer', 'temple_acolyte', 'wandering_monk', 'grave_scholar', 'grove_keeper', 'wandering_bard'];
  for (const m of mercs) {
    await sql(`delete from public.character_companions where character_id = $1`, [p.heroId]);
    await sql(`update public.characters set location = 'hearthmoor' where id = $1`, [p.heroId]);
    await sql(`update public.characters set city_spot = 'hm_tavern' where id = $1`, [p.heroId]);
    const cc = await hireOne(p, 'mythical', m);
    const [{ cls }] = await sql(`select cls from public.mercenaries where id = $1`, [m]);
    await sql(`update public.character_companions set tree = (
        select jsonb_object_agg(n.id, n.max_rank) from public.companion_nodes n where n.cls is null or n.cls = $2) where id = $1`, [cc.id, cls]);
    await p.moveTo('mossy_hollow');
    await sql(`update public.characters set city_spot = null, hp = 1000000 where id = $1`, [p.heroId]);
    await sql(`update public.monsters set hp = hp * 400 where id = 'thornrat'`);
    await p.call('start_fight', { p_monster: 'thornrat' });
    const { battle } = await playFight(p, 'attack', 300);
    await sql(`update public.monsters set hp = hp / 400 where id = 'thornrat'`);
    assert.ok(battle.log.some((l) => l.k === 'l_cmp_skill'), `${m}: no skill used (${battle.turn} turns, ${battle.status})`);
  }
});

test('Ascension needs the cap, gold and dungeon Oath materials', async () => {
  const p = await Player.create('Ascender');
  await atTavern(p, 40);
  const cc = await hireOne(p, 'common', 'sellsword');
  await sql(`update public.character_companions set level = 19 where id = $1`, [cc.id]);
  await assert.rejects(p.call('companion_ascend', { p_id: cc.id }), (e) => /e_cmp_ascend_level/.test(e.details));
  await sql(`update public.character_companions set level = 20 where id = $1`, [cc.id]);
  await assert.rejects(p.call('companion_ascend', { p_id: cc.id }), (e) => /e_need/.test(e.details));
  await sql(`select public.res_add($1, 'oath_1', 3)`, [p.heroId]);
  assert.equal(await p.call('companion_ascend', { p_id: cc.id }), 'uncommon');
  await p.call('companion_train', { p_id: cc.id });
  const [after] = await sql(`select level, rarity from public.character_companions where id = $1`, [cc.id]);
  assert.deepEqual(after, { level: 30, rarity: 'uncommon' });
});

test('dungeon guardians drop Oath materials', async () => {
  const p = await Player.create('Seeker');
  const [g] = await sql(`select m.id, m.level from public.monsters m join public.zones z on z.id = m.zone_id
                          where z.dungeon is not null and m.kind = 'boss' order by m.level limit 1`);
  const got = await sql(`select public.oath_drop_many($1, $2, 10) n`, [p.heroId, g.id]);
  assert.ok(got[0].n >= 10);
  const [r] = await sql(`select coalesce(sum(qty), 0)::int q from public.character_resources where character_id = $1 and resource_id like 'oath_%'`, [p.heroId]);
  assert.ok(r.q >= 10);
  const none = await sql(`select public.oath_drop_many($1, 'thornrat', 50) n`, [p.heroId]);
  assert.equal(none[0].n, 0);
});

// v0.44.9: companion power made a nameless "Companion" (and any Arcanist a Thornling) out of nothing.
const names = (pets) => pets.map((x) => x.name);

test('companion power brings nobody: only the Ranger wolf and the Rootcaller Thornling come with a hero', async () => {
  const of = async (cls, subclass, pet) => names((await sql(`select public.hero_pets($1::jsonb) p`,
    [JSON.stringify({ class: cls, subclass, pet, max_hp: 1000, def: 40 })]))[0].p);
  const classes = (await sql(`select distinct class from public.class_roles`)).map((r) => r.class);
  for (const cls of [...classes, null]) assert.deepEqual(await of(cls, null, 0.5), cls === 'ranger' ? ['Young Wolf'] : [], String(cls));
  assert.deepEqual(await of('arcanist', 'bonecaller', 0.5), []);
  assert.deepEqual(await of('arcanist', 'rootcaller', 0), ['Thornling']);
  assert.deepEqual(await of('arcanist', 'rootcaller', 0.3), ['Elder Thornling']);
});

test('a Siegewright with nobody hired fights alone, though the role gives companion power', async () => {
  const p = await Player.create('Engineer');
  await sql(`update public.characters set class = 'artificer', role = 'siegewright', level = 10, city_spot = null where id = $1`, [p.heroId]);
  await p.moveTo('mossy_hollow');
  await p.call('start_fight', { p_monster: 'thornrat' });
  const [b] = await sql(`select pets, hero from public.battles where character_id = $1`, [p.heroId]);
  assert.ok(Number(b.hero.pet) > 0, 'the fight knows the stat');
  assert.deepEqual(b.pets, []);
});

test('with no wolf or Thornling, companion power goes to the first hired companion', async () => {
  const p = await Player.create('Quartermaster');
  await atTavern(p, 30);
  await hireOne(p, 'common', 'sellsword');
  await sql(`insert into public.character_companions (character_id, merc_id, name, level, rarity, active)
             select $1, 'hedge_archer', 'Second', 30, 'common', true`, [p.heroId]);
  const hired = async (cls, subclass, h) => {
    // in steps: the hero keeps a role and a subclass only when they fit what is already there
    await sql(`update public.characters set class = $2 where id = $1`, [p.heroId, cls]);
    await sql(`update public.characters set role = (select role from public.subclasses where id = $2) where id = $1`, [p.heroId, subclass]);
    await sql(`update public.characters set subclass = $2 where id = $1`, [p.heroId, subclass]);
    assert.equal((await p.hero()).subclass, subclass);
    return (await sql(`select public.hired_pets($1, $2::jsonb) p`, [p.heroId, JSON.stringify({ atk: 1000, max_hp: 1000, def: 40, ...h })]))[0].p;
  };
  const bare = await hired('warden', null, { pet: 0 });
  const boosted = await hired('warden', null, { pet: 0.2 });
  assert.equal(boosted[0].atk - bare[0].atk, 200);
  assert.equal(Math.round((boosted[0].power - bare[0].power) * 1000), 200);
  assert.deepEqual(boosted[1], bare[1], 'only one of them gets it');
  // A hero whose own creature already has it, and a Necromancer (summons only), leave the hired ones as they were.
  for (const [cls, subclass] of [['ranger', null], ['arcanist', 'rootcaller'], ['necromancer', null]]) {
    assert.deepEqual(await hired(cls, subclass, { pet: 0.2 }), bare, cls);
  }
  // The battle for a land passes the bare stats: the hero's own companion power still counts.
  await sql(`update public.characters set class = 'artificer' where id = $1`, [p.heroId]);
  await sql(`update public.characters set role = 'siegewright' where id = $1`, [p.heroId]);
  const [{ pet }] = await sql(`select pet from public.perk_set($1)`, [p.heroId]);
  assert.ok(Number(pet) > 0);
  const siege = (await sql(`select public.hired_pets($1, '{"atk": 1000, "max_hp": 1000, "def": 40}') p`, [p.heroId]))[0].p;
  assert.equal(siege[0].atk - bare[0].atk, Math.round(1000 * Number(pet)));
});
