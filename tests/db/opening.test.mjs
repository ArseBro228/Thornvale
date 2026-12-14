// v0.22.8: the opening story happens where it says: a new hero wakes at the Wreck of the Gull with the first
// story quest in hand, wins two fights there and hands it in to Captain Brannoc at the Watch house.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql, playFight } from './helpers.mjs';

useDb();

const cq = async (p, id) => (await sql(`select * from public.character_quests where character_id = $1 and quest_id = $2`, [p.heroId, id]))[0];

test('a new hero wakes at the wreck with "The wreck of the Gull" already taken', async () => {
  const p = await Player.create('Castaway', { wreck: true });
  const h = await p.hero();
  assert.equal(h.location, 'gull_wreck');
  assert.ok(h.discovered.includes('gull_wreck') && h.discovered.includes('hearthmoor'));
  assert.equal((await cq(p, 'story_wreck')).status, 'active');
  const mons = await sql(`select id, level from public.monsters where zone_id = 'gull_wreck' order by id`);
  assert.deepEqual(mons.map((m) => m.id), ['gull_thornrat', 'shingle_crab', 'wreck_gull']);
  assert.ok(mons.every((m) => m.level <= 2));
  const [{ n }] = await sql(`select count(*)::int n from public.monster_loot where monster_id in ('gull_thornrat', 'shingle_crab', 'wreck_gull')`);
  assert.equal(n, 3);
});

test('two wins at the wreck finish the first quest, and Brannoc takes it at the Watch house', async () => {
  const p = await Player.create('Survivor', { wreck: true });
  await sql(`update public.characters set str = 60, vit = 60 where id = $1`, [p.heroId]);
  for (let i = 0; i < 2; i++) {
    await sql(`update public.characters set hp = 9999 where id = $1`, [p.heroId]);
    await p.call('start_fight', { p_monster: 'gull_thornrat' });
    const { battle } = await playFight(p);
    assert.equal(battle.status, 'won');
  }
  assert.equal((await cq(p, 'story_wreck')).status, 'ready');
  await p.moveTo('hearthmoor');
  await sql(`update public.characters set city_spot = 'hm_watch' where id = $1`, [p.heroId]);
  await p.call('claim_quest', { p_id: 'story_wreck' });
  assert.equal((await cq(p, 'story_wreck')).status, 'claimed');
});

test('every trainer takes a recruit from level 1', async () => {
  const [{ n }] = await sql(`select count(*)::int n from public.quests where reward_class is not null and min_level > 1`);
  assert.equal(n, 0);
  const p = await Player.create('Recruit');
  assert.equal((await p.hero()).level, 1);
  await sql(`update public.characters set city_spot = 'hm_warden' where id = $1`, [p.heroId]);
  await p.call('accept_quest', { p_id: 'init_warden' });
  assert.equal((await cq(p, 'init_warden')).status, 'active');
});
