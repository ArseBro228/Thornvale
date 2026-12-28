// The second hunting place behind the gate of every capital (0330).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, playFight, sql } from './helpers.mjs';

useDb();

const PLACES = { aurelis: 'hh_sun_baths', lirethal: 'hh_syl_rows', saltgrave: 'hh_dusk_stores', skarnhold: 'hh_kal_cellars', crownwatch: 'hh_val_menagerie', ashcross: 'hh_ash_graves', emberdeep: 'hh_var_flues' };
const one = async (q, a = []) => (await sql(q, a))[0];

test('behind the field at the gate of each of the seven capitals lies a second one, two minutes from the city', async () => {
  for (const [city, place] of Object.entries(PLACES)) {
    const z = await one(`select region, min_level, description from public.zones where id = $1`, [place]);
    assert.equal(z.region, `${city}_land`);
    assert.ok(z.description.length > 60, place);
    const road = await one(`select p.seconds + q.seconds as secs from public.zone_paths p join public.zone_paths q on (q.a = $2 and q.b = p.b) or (q.b = $2 and q.a = p.b) where p.a = $1`, [city, place]);
    assert.equal(road?.secs, 120, place);
  }
});

test('each has four beasts of rising level, each with a piece only it leaves; two pieces belong to the place, and all can be found', async () => {
  for (const place of Object.values(PLACES)) {
    const m = await sql(`select id, level, flavor, (select count(*)::int from public.monster_loot l where l.monster_id = m.id) as own from public.monsters m where zone_id = $1 order by level`, [place]);
    assert.equal(m.length, 4, place);
    m.forEach((x, i) => {
      assert.equal(x.own, 1, x.id);
      assert.ok(x.flavor.length > 20, x.id);
      if (i) assert.ok(x.level > m[i - 1].level && x.level - m[i - 1].level <= 5, `${place}: from ${m[i - 1].level} to ${x.level}`);
    });
    const { min_level } = await one(`select min_level from public.zones where id = $1`, [place]);
    assert.ok(Math.abs(min_level - m[0].level) <= 1, `${place}: from ${min_level}, first beast ${m[0].level}`);
    const { n } = await one(`select count(*)::int n from public.zone_loot l join public.item_templates t on t.id = l.item_id where l.zone_id = $1 and t.id like 'loc!_' || $1 || '!_%' escape '!'`, [place]);
    assert.equal(n, 2, place);
  }
});

test('a hero sworn to the city walks there, wins, and the bounty of the place counts it', async () => {
  const p = await Player.create('Bathgoer');
  await sql(`update public.characters set level = 14, side = 'sunreach', str = 60, vit = 60, hp = 5000 where id = $1`, [p.heroId]);
  await p.moveTo('aurelis');
  await sql(`update public.characters set city_spot = 'aurelis_gate' where id = $1`, [p.heroId]);
  await sql(`insert into public.character_quests (character_id, quest_id, status, progress, accepted_at) values ($1, 'hunt_hh_sun_baths', 'active', 0, now())`, [p.heroId]);
  await p.moveTo('hh_sun_baths');
  await p.call('start_fight', { p_monster: 'tile_asp' });
  const { battle } = await playFight(p);
  assert.equal(battle.status, 'won');
  assert.equal((await one(`select progress from public.character_quests where character_id = $1 and quest_id = 'hunt_hh_sun_baths'`, [p.heroId])).progress, 1);
});
