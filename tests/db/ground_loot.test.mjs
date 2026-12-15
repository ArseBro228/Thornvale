// v0.25.1: loot that does not fit in a full bag lies on the ground where the hero fought (30 minutes).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql, playFight } from './helpers.mjs';

useDb();

async function fullBagHero(name, { salvage = false } = {}) {
  const p = await Player.create(name);
  await sql(`update public.characters set class = 'warden', level = 12, str = 25, agi = 25, intellect = 25, vit = 30 where id = $1`, [p.heroId]);
  await sql(`update public.characters set hp = (select max_hp from public.char_stats($1)) where id = $1`, [p.heroId]);
  await p.moveTo('mossy_hollow');
  await sql(`insert into public.monster_records (character_id, monster_id, kills) values ($1, 'thornrat', 100)
             on conflict (character_id, monster_id) do update set kills = 100`, [p.heroId]);
  // Every fight drops something.
  await sql(`update public.zone_loot set chance = 0.9 where zone_id = 'mossy_hollow'`);
  if (salvage) {
    await sql(`update public.characters set auto_salvage = $2 where id = $1`,
      [p.heroId, JSON.stringify({ on: true, rules: [{ name: 'Charms', on: true, rarities: ['trash', 'common', 'uncommon', 'rare'], slots: ['necklace'] }] })]);
  }
  const { c } = (await sql(`select public.bag_capacity($1) c`, [p.heroId]))[0];
  await sql(`insert into public.inventory (character_id, item_id) select $1, 'head_t1' from generate_series(1, $2 - public.bag_used($1))`, [p.heroId, c]);
  return { p, cap: c };
}
const ground = (p) => sql(`select * from public.ground_items where dropped_by = $1`, [p.heroId]);

test('a drop that does not fit lies on the ground, and its finder can pick it up later', async () => {
  const { p, cap } = await fullBagHero('Overfull');
  await p.call('start_fight', { p_monster: 'thornrat' });
  const { battle } = await playFight(p);
  assert.equal(battle.status, 'won');
  assert.ok(battle.loot_item, 'the fight dropped something');
  const g = await ground(p);
  assert.equal(g.length, 1);
  assert.equal(g[0].zone_id, 'mossy_hollow');
  assert.equal(g[0].left_full, true);
  assert.equal(g[0].item_id, battle.loot_item);
  assert.equal((await sql(`select public.bag_used($1) u`, [p.heroId]))[0].u, cap, 'the bag did not grow');
  const here = await p.call('ground_here');
  assert.equal(here.length, 1);
  assert.equal(here[0].left_full, true);
  assert.equal(here[0].mine, true);
  // Make room, then pick it up.
  await sql(`delete from public.inventory where id = (select min(id) from public.inventory where character_id = $1 and item_id = 'head_t1')`, [p.heroId]);
  await p.call('pick_up', { p_id: g[0].id });
  assert.equal((await ground(p)).length, 0);
  assert.equal((await sql(`select count(*)::int n from public.inventory where id = $1 and character_id = $2`, [g[0].id, p.heroId]))[0].n, 1);
});

test('Auto-Battle with a full bag: kept drops go to the ground, charms are still dismantled, the session says so', async () => {
  const { p } = await fullBagHero('Autofull', { salvage: true });
  await p.call('start_auto', { p_monster: 'thornrat' });
  await sql(`update public.characters set action_ends_at = action_ends_at - interval '5 minutes' where id = $1`, [p.heroId]);
  await sql(`update public.auto_sessions set started_at = started_at - interval '5 minutes' where character_id = $1`, [p.heroId]);
  await p.call('sync');
  const s = (await sql(`select items from public.auto_sessions where character_id = $1 order by id desc limit 1`, [p.heroId]))[0];
  const left = s.items.filter((i) => i.fate === 'left');
  assert.ok(left.length > 0, JSON.stringify(s.items).slice(0, 400));
  assert.ok(left.every((i) => i.ground === true), JSON.stringify(left[0]));
  assert.ok(s.items.every((i) => i.fate !== 'left' || i.slot !== 'necklace'), 'charms are dismantled, not left');
  const g = await ground(p);
  assert.ok(g.length > 0 && g.length <= 30, `${g.length} on the ground`);
});

test('a long night away leaves at most 30 finds on the ground', async () => {
  const { p } = await fullBagHero('Nightfull');
  await p.call('start_auto', { p_monster: 'thornrat' });
  await sql(`update public.characters set action_ends_at = action_ends_at - interval '6 hours' where id = $1`, [p.heroId]);
  await sql(`update public.auto_sessions set started_at = started_at - interval '6 hours' where character_id = $1`, [p.heroId]);
  for (let i = 0; i < 4; i++) await p.call('sync');
  const s = (await sql(`select fights, items from public.auto_sessions where character_id = $1 order by id desc limit 1`, [p.heroId]))[0];
  assert.ok(s.fights > 100, `${s.fights} fights`);
  const g = await ground(p);
  assert.ok(g.length > 0 && g.length <= 30, `${g.length} on the ground`);
  assert.ok(g.every((x) => x.left_full && x.zone_id === 'mossy_hollow'));
});
