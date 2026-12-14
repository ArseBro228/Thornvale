// v0.22.10: dungeons. A stair of floors under a land; each floor's guardian bars the way down until beaten;
// deeper floors are harder and pay better; a beaten hero wakes at the entrance.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, GameError, sql, playFight } from './helpers.mjs';

useDb();

const D = 'gnawed_deep';   // the isle's dungeon, under the Old Quarry Road
const floor = (n) => `dg_${D}_${n}`;
async function strong(p) {
  await sql(`update public.characters set level = 12, str = 400, vit = 400, dex = 200, agi = 100 where id = $1`, [p.heroId]);
  await sql(`update public.characters set hp = (select max_hp from public.char_stats($1)) where id = $1`, [p.heroId]);
}

test('dungeons lie all over the world, each with 3 to 7 floors that get harder', async () => {
  const ds = await sql(`select d.*, r.continent, r.side from public.dungeons d join public.regions r on r.id = d.region`);
  assert.ok(ds.length >= 50, `${ds.length} dungeons`);
  for (const c of ['varrowmere', 'kharzul', 'cradle']) assert.ok(ds.some((d) => d.continent === c), c);
  assert.ok(new Set(ds.map((d) => d.side).filter(Boolean)).size >= 6);
  assert.ok(ds.every((d) => d.floors >= 3 && d.floors <= 7 && d.floor_names.length === d.floors && d.relic));
  const floors = await sql(`
    select z.dungeon, z.floor, z.min_level,
           count(*) filter (where m.kind = 'normal')::int normals, count(*) filter (where m.kind = 'boss')::int bosses,
           avg(m.hp) filter (where m.kind = 'normal')::float8 hp, max(m.level)::int lvl,
           (select count(*) from public.zone_loot zl where zl.zone_id = z.id)::int loot
      from public.zones z join public.monsters m on m.zone_id = z.id where z.dungeon is not null group by z.id order by z.dungeon, z.floor`);
  assert.equal(floors.length, ds.reduce((a, d) => a + d.floors, 0));
  for (const f of floors) {
    assert.equal(f.normals, 3, `${f.dungeon} ${f.floor}`);
    assert.equal(f.bosses, 1, `${f.dungeon} ${f.floor}`);
    assert.ok(f.loot >= 3, `${f.dungeon} ${f.floor} loot`);
  }
  for (let i = 1; i < floors.length; i++) {
    const a = floors[i - 1], b = floors[i];
    if (a.dungeon !== b.dungeon) continue;
    assert.ok(b.lvl >= a.lvl && b.min_level >= a.min_level, `${b.dungeon} ${b.floor} level`);
  }
  // every floor hangs on a path: the first from the entrance, the rest from the floor above
  const [{ n }] = await sql(`select count(*)::int n from public.zones z where z.dungeon is not null and not exists (
      select 1 from public.zone_paths p where p.b = z.id and p.a = case when z.floor = 1 then (select entry from public.dungeons where id = z.dungeon)
                                                                         else 'dg_' || z.dungeon || '_' || (z.floor - 1) end)`);
  assert.equal(n, 0);
});

test('the stair down is barred until the guardian above is beaten', async () => {
  const p = await Player.create('Delver');
  const [{ entry }] = await sql(`select entry from public.dungeons where id = $1`, [D]);
  await p.moveTo(entry);
  await p.call('travel', { p_zone: floor(1) });
  await p.moveTo(floor(1));
  await assert.rejects(p.call('travel', { p_zone: floor(2) }), (e) => e instanceof GameError && /e_dungeon_stair_barred/.test(e.details));
  await assert.rejects(p.call('plan_walk', { p_zones: [floor(2)] }), (e) => /e_dungeon_stair_barred/.test(e.details));
  await strong(p);
  await p.call('start_fight', { p_monster: floor(1) + '_g' });
  const { battle } = await playFight(p);
  assert.equal(battle.status, 'won');
  const log = await sql(`select body as text from public.adventure_log where character_id = $1 order by id desc limit 6`, [p.heroId]);
  assert.ok(log.some((l) => /stair down to floor 2/.test(l.text)), JSON.stringify(log));
  await p.call('travel', { p_zone: floor(2) });
});

test('deeper floors pay more, and the last guardian gives the relic on the first clear', async () => {
  const [a] = await sql(`select public.dungeon_mult($1) m`, [floor(1) + '_1']);
  const [b] = await sql(`select public.dungeon_mult($1) m`, [floor(3) + '_1']);
  const [c] = await sql(`select public.dungeon_mult('thornrat') m`);
  assert.equal(Number(c.m), 1);
  assert.ok(Number(a.m) > 1 && Number(b.m) > Number(a.m));
  const p = await Player.create('Bottom');
  await strong(p);
  await sql(`update public.characters set level = 20, str = 3000, vit = 3000 where id = $1`, [p.heroId]);
  await sql(`update public.characters set hp = (select max_hp from public.char_stats($1)) where id = $1`, [p.heroId]);
  await p.moveTo(floor(3));
  const gold0 = Number((await p.hero()).gold);
  await p.call('start_fight', { p_monster: floor(3) + '_g' });
  const { battle } = await playFight(p);
  assert.equal(battle.status, 'won');
  const [{ relic }] = await sql(`select relic from public.dungeons where id = $1`, [D]);
  const inv = await sql(`select item_id from public.inventory where character_id = $1 and item_id = $2`, [p.heroId, relic]);
  assert.ok(inv.length >= 1, 'relic in the bag');
  assert.ok(Number((await p.hero()).gold) > gold0 + 300);
});

test('a hero beaten in a dungeon wakes at its entrance', async () => {
  const p = await Player.create('Carried');
  await p.moveTo(floor(2));
  await sql(`update public.characters set hp = 1 where id = $1`, [p.heroId]);
  await p.call('start_fight', { p_monster: floor(2) + '_1' });
  const { battle } = await playFight(p);
  assert.equal(battle.status, 'lost');
  const [{ entry }] = await sql(`select entry from public.dungeons where id = $1`, [D]);
  assert.equal((await p.hero()).location, entry);
});
