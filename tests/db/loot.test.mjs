// v0.18.3: each place has loot of its own and each ordinary monster drops its own piece.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql, playFight } from './helpers.mjs';

useDb();

test('every ordinary monster has one piece only it drops', async () => {
  const missing = await sql(`
    select m.id from public.monsters m
     where m.kind in ('normal', 'aggressive') and m.zone_id not like 'dg\\_%'   -- dungeon monsters (v0.22.10) drop their floor's loot; in the far lands all of one name share a piece
       and (select count(*) from public.monster_loot l where l.monster_id = m.id and l.chance is not null) <> 1`);
  assert.deepEqual(missing, []);
  const shared = await sql(`select item_id from public.monster_loot where chance is not null and item_id not like 'wf\\_%' and item_id not like 'sl\\_%' and item_id not like 'we\\_%'
        and monster_id not in (select m.id from public.monsters m join public.zones z on z.id = m.zone_id join public.regions r on r.id = z.region where r.id like 'rl\\_%' or r.id in ('gull_meadows', 'driftwood_shore', 'cloudberry_moor', 'beacon_hill'))   -- v0.45.4: along the rivers all of one name share a piece too
      group by 1 having count(*) > 1
    union all select l.item_id from public.monster_loot l join public.monsters m on m.id = l.monster_id where l.chance is not null and (l.item_id like 'wf\\_%' or l.item_id like 'sl\\_%' or l.item_id like 'we\\_%' or l.item_id like 'sig\\_%') group by 1 having count(distinct m.name) > 1`);
  assert.deepEqual(shared, []);
  const bossesOwn = await sql(`
    select l.monster_id from public.monster_loot l join public.monsters m on m.id = l.monster_id
     where m.kind = 'boss' and l.chance is not null`);
  assert.deepEqual(bossesOwn, []);
});

test('every hunting place has items no other place drops', async () => {
  const r = await sql(`
    select z.id from public.zones z
     where exists (select 1 from public.monsters m where m.zone_id = z.id and m.kind in ('normal', 'aggressive'))
       and z.dungeon is null and z.region is not null and z.id not like 'wp\\_%' and z.id not like 'sp\\_%' and z.id not like 'ep\\_%'   -- (the places of one part of the far lands share theirs)
       -- the deck of a corsair ship is no hunting place
       and (select count(*) from public.zone_loot l where l.zone_id = z.id
             and not exists (select 1 from public.zone_loot o where o.item_id = l.item_id and o.zone_id <> z.id)) < 2`);
  assert.deepEqual(r, []);
  const names = await sql(`select lower(name) n from public.item_templates group by 1 having count(*) > 1 and bool_or(id like 'sig\\_%' or id like 'loc\\_%')`);
  assert.deepEqual(names, []);
});

test('new pieces sit on the named-drop curve and can be worn at their level', async () => {
  const bad = await sql(`
    select id from public.item_templates
     where (id like 'sig\\_%' or id like 'loc\\_%')
       and (value < 1 or min_level not between 1 and public.max_level()
            or (slot = 'weapon' and atk <= 0 and spell_power <= 0)
            or (slot in ('head','shoulders','chest','hands','legs','feet','shield') and def <= 0)
            or str + dex + agi + intellect + spirit + vit + resolve <= 0)`);
  assert.deepEqual(bad, []);
});

test('a win rolls the monster\'s own piece with the place\'s list', async () => {
  const p = await Player.create('Collector');
  await sql(`update public.characters set level = 3 where id = $1`, [p.heroId]); // v0.27.0: near the thornrat, no drop falloff
  await p.moveTo('mossy_hollow');
  // Only the thornrat's own piece can drop, every time.
  await sql(`update public.zone_loot set chance = 0.000001 where zone_id = 'mossy_hollow'`);
  await sql(`update public.monster_loot set chance = 1 where monster_id = 'thornrat' and chance is not null`);
  await p.call('start_fight', { p_monster: 'thornrat' });
  const { battle } = await playFight(p);
  assert.equal(battle.status, 'won');
  const own = (await sql(`select item_id from public.monster_loot where monster_id = 'thornrat' and chance is not null`))[0].item_id;
  const got = await sql(`select item_id from public.inventory where character_id = $1 and item_id = $2`, [p.heroId, own]);
  assert.equal(got.length, 1);
});
