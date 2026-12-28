// v0.20.4: the new hunting lands. Every one is complete, every kingdom has low and high ones, and they can be hunted.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql, playFight } from './helpers.mjs';

useDb();

test('every new land has a place, three monsters, a warlord, a garrison, gathering and loot', async () => {
  const bad = await sql(`
    select r.id from public.regions r
     where r.id like 'kl\\_%' and not (
       r.entry is not null and r.owner_kind = 'monster'
       and (select count(*) from public.monsters m join public.zones z on z.id = m.zone_id where z.region = r.id and z.dungeon is null and m.kind = 'normal') = 3
       and (select count(*) from public.monsters m join public.zones z on z.id = m.zone_id where z.region = r.id and m.kind = 'boss' and m.id = r.owner_ref) = 1
       and (select count(*) from public.monsters m join public.zones z on z.id = m.zone_id where z.region = r.id and m.kind = 'guard') = 1
       and (select count(*) from public.zones z where z.region = r.id and z.gather in ('mine', 'forest', 'herbs')) >= 2
       and (select count(*) from public.zone_loot zl where zl.zone_id = r.entry and zl.item_id like 'loc\\_%') = 2
       and not exists (select 1 from public.monsters m join public.zones z on z.id = m.zone_id where z.region = r.id and z.dungeon is null and m.kind = 'normal'
                        and not exists (select 1 from public.monster_loot l where l.monster_id = m.id and l.chance is not null))
       and exists (select 1 from public.monster_loot l where l.monster_id = r.owner_ref and l.chance is null))`);
  assert.deepEqual(bad, []);
  const [{ n }] = await sql(`select count(*)::int n from public.regions where id like 'kl\\_%'`);
  assert.ok(n >= 150, `${n} new lands`);
});

test('every kingdom has lands to grow up in and lands for its veterans', async () => {
  const rows = await sql(`select side, min(min_level)::int lo, max(min_level)::int hi, count(*)::int n
                            from public.regions where side is not null and not water and open and owner_kind = 'monster' group by side`);
  for (const r of rows.filter((r) => r.side !== 'ashcross')) {
    assert.ok(r.lo <= 12, `${r.side} starts at ${r.lo}`);
    assert.ok(r.hi >= 34, `${r.side} tops at ${r.hi}`);
  }
  assert.ok(rows.find((r) => r.side === 'ashcross').lo >= 34, 'the neutral middle is for veterans');
});

test('a new land can be hunted and its monster drops its own piece', async () => {
  const [m] = await sql(`select m.id, m.zone_id from public.monsters m where m.zone_id like 'kp\\_%' and m.kind = 'normal' order by m.level, m.id limit 1`);
  const p = await Player.create('Pathfinder');
  await sql(`update public.characters set level = (select level from public.monsters where id = $2) where id = $1`, [p.heroId, m.id]); // v0.27.0: no drop falloff
  await p.moveTo(m.zone_id);
  await sql(`update public.zone_loot set chance = 0.000001 where zone_id = $1`, [m.zone_id]);
  await sql(`update public.monster_loot set chance = 1 where monster_id = $1 and chance is not null`, [m.id]);
  await sql(`update public.monsters set hp = 5 where id = $1`, [m.id]); // the drop is under test, not the balance
  await p.call('start_fight', { p_monster: m.id });
  const { battle } = await playFight(p);
  assert.equal(battle.status, 'won');
  const got = await sql(`select 1 from public.inventory where character_id = $1 and item_id = $2`, [p.heroId, `sig_${m.id}`]);
  assert.equal(got.length, 1);
});
