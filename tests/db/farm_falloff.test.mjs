// v0.27.0: monsters well below the hero pay far less XP, gold and gear, and big XP/gold bonuses bend past +50%.
// Offline fast-forward follows the same rules.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

test('the level gap', async () => {
  const gap = async (h, m) => Number((await sql(`select public.xp_gap($1, $2) g`, [h, m]))[0].g);
  assert.equal(await gap(20, 18), 1);
  assert.equal(await gap(20, 17), 0.75);
  assert.ok(Math.abs((await gap(20, 10)) - 0.1001) < 0.001);
  assert.ok((await gap(70, 10)) > 0, 'no hard floor, but no zero either');
  assert.equal(await gap(20, 25), 1.4);
  const drop = Number((await sql(`select public.drop_gap(20, 10) g`))[0].g);
  assert.ok(Math.abs(drop - Math.sqrt(0.1001)) < 0.002);
});

async function farmer(name, level) {
  const p = await Player.create(name);
  await sql(`update public.characters set class = 'warden', level = $2, str = 60, agi = 50, intellect = 30, vit = 70 where id = $1`, [p.heroId, level]);
  await sql(`update public.characters set hp = (select max_hp from public.char_stats($1)) where id = $1`, [p.heroId]);
  await p.moveTo('sunken_quarry');
  await sql(`insert into public.monster_records (character_id, monster_id, kills) values ($1, 'cave_troll', 100)
             on conflict (character_id, monster_id) do update set kills = 100`, [p.heroId]);
  await p.call('start_auto', { p_monster: 'cave_troll' });
  await sql(`update public.characters set action_ends_at = action_ends_at - interval '3 hours' where id = $1`, [p.heroId]);
  let r, calls = 0;
  do { r = await p.call('sync'); calls++; } while (r?.catching_up && calls < 40);
  return (await sql(`select * from public.auto_sessions where character_id = $1 order by id desc limit 1`, [p.heroId]))[0];
}

test('Auto-Battle against a monster 10 levels below pays about a tenth, also when worked out offline', async () => {
  const even = await farmer('EvenMatch', 10);
  const high = await farmer('BullyTwenty', 20);
  assert.ok(even.won > 100 && high.won > 100, `${even.won} / ${high.won} wins`);
  assert.ok(high.est > high.won * 0.5, 'most of the high hero\'s fights were worked out offline');
  const xpEven = Number(even.xp) / even.won, xpHigh = Number(high.xp) / high.won;
  const gEven = Number(even.gold) / even.won, gHigh = Number(high.gold) / high.won;
  console.log(`cave troll lv10: lv10 hero ${xpEven.toFixed(0)} XP, ${gEven.toFixed(1)} gold a win; lv20 hero ${xpHigh.toFixed(1)} XP, ${gHigh.toFixed(1)} gold a win`);
  // A few real fights stand for the whole night, and a pack or an ambusher among them moves the average.
  assert.ok(Math.abs(xpHigh / xpEven - 0.1) < 0.045, `XP ratio ${xpHigh / xpEven}`);
  assert.ok(Math.abs(gHigh / gEven - 0.1) < 0.045, `gold ratio ${gHigh / gEven}`);
  // The sample keeps the gold factor (bonus x level gap) that worked-out fights reroll gold with.
  const won = high.sample.filter((f) => f.st === 'won' && f.g[0] === 10);   // the trolls, without who ambushed on the way
  assert.ok(won.length > 0 && won.every((f) => Math.abs(Number(f.g[3]) - 0.1001) < 0.001), JSON.stringify(won[0]?.g));
});
