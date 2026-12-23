// v0.22.20: ordinary monsters are rolled a size and a rarity when a fight starts. Health and damage
// follow the roll, and so does what the win pays.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql, playFight, variant } from './helpers.mjs';

useDb();

async function fighter(name, level = 12) {
  const p = await Player.create(name);
  await sql(`update public.characters set class = 'warden', level = $2, str = 40, agi = 25, intellect = 25, vit = 40 where id = $1`, [p.heroId, level]);
  await sql(`update public.characters set hp = (select max_hp from public.char_stats($1)) where id = $1`, [p.heroId]);
  await p.moveTo('mossy_hollow');
  return p;
}
const rat = async () => (await sql(`select * from public.monsters where id = 'thornrat'`))[0];
const codes = (b) => b.log.map((l) => l.k).filter(Boolean);

test('sizes and rarities come up as often as their weights say', async () => {
  await variant(null);
  const rows = await sql(`select v ->> 'size' size, v ->> 'rar' rar, (v ->> 'hp')::numeric hp, (v ->> 'dmg')::numeric dmg
                            from (select public.mvar_roll(20) v from generate_series(1, 20000)) r`);
  const share = (k, id) => rows.filter((r) => r[k] === id).length / rows.length;
  assert.ok(Math.abs(share('size', 'normal') - 0.55) < 0.02, `normal ${share('size', 'normal')}`);
  assert.ok(Math.abs(share('size', 'small') - 0.20) < 0.02);
  assert.ok(Math.abs(share('size', 'huge') - 0.07) < 0.01);
  assert.ok(Math.abs(share('rar', 'common') - 0.78) < 0.02);
  assert.ok(Math.abs(share('rar', 'rare') - 0.055) < 0.01);
  assert.ok(share('rar', 'legendary') > 0.0005 && share('rar', 'legendary') < 0.005, `legendary ${share('rar', 'legendary')}`);
  // A plain one still differs a little from fight to fight: health within 10%, damage within 8%.
  const plain = rows.filter((r) => r.size === 'normal' && r.rar === 'common');
  const hp = plain.map((r) => Number(r.hp)), dmg = plain.map((r) => Number(r.dmg));
  assert.ok(Math.min(...hp) >= 0.9 && Math.max(...hp) <= 1.1 && Math.max(...hp) - Math.min(...hp) > 0.15);
  assert.ok(Math.min(...dmg) >= 0.92 && Math.max(...dmg) <= 1.08 && Math.max(...dmg) - Math.min(...dmg) > 0.1);
});

test('low monsters are spared the dangerous rolls', async () => {
  await variant(null);
  const rows = await sql(`select distinct v ->> 'size' size, v ->> 'rar' rar from (select public.mvar_roll(2) v from generate_series(1, 6000)) r`);
  assert.ok(!rows.some((r) => r.size === 'huge'), 'no huge monsters under level 4');
  assert.ok(!rows.some((r) => ['rare', 'epic', 'legendary'].includes(r.rar)), 'nothing past uncommon under level 4');
  // v0.22.22: Uncommon and Large wait for level 3 too, so the isle's first fights are plain (Arsen's call).
  assert.ok(!rows.some((r) => r.rar === 'uncommon' || r.size === 'large'), 'nothing tougher than normal/common under level 3');
  const at3 = await sql(`select distinct v ->> 'size' size, v ->> 'rar' rar from (select public.mvar_roll(3) v from generate_series(1, 6000)) r`);
  assert.ok(at3.some((r) => r.rar === 'uncommon') && at3.some((r) => r.size === 'large'));
});

test('a huge rare monster has the health, the blow and the pay of one', async () => {
  const m = await rat();
  const p = await fighter('Bigfoot', 2);   // level 2: a level 1 rat still pays full XP
  await variant('normal/common');
  await p.call('start_fight', { p_monster: 'thornrat' });
  const plain = (await playFight(p)).battle;
  assert.equal(plain.status, 'won');
  assert.deepEqual([plain.variant.size, plain.variant.rar], ['normal', 'common']);
  assert.equal(plain.monster_max_hp, m.hp);
  assert.ok(!codes(plain).some((c) => c.startsWith('l_var_')), 'a plain monster needs no remark');

  await sql(`update public.characters set hp = (select max_hp from public.char_stats($1)) where id = $1`, [p.heroId]);
  await variant('huge/rare');
  const start = await p.call('start_fight', { p_monster: 'thornrat' });
  assert.deepEqual([start.variant.size, start.variant.rar], ['huge', 'rare']);
  assert.equal(start.monster_max_hp, Math.round(m.hp * 1.6 * 1.6));
  assert.ok(Math.abs(Number(start.monster_atk) / Number(plain.monster_atk) - 1.2 * 1.15) < 0.01, `attack ${start.monster_atk} against ${plain.monster_atk}`);
  assert.ok(codes(start).includes('l_var_huge') && codes(start).includes('l_var_rare'), codes(start).join());
  const big = (await playFight(p)).battle;
  assert.equal(big.status, 'won');
  // XP has no random part: 1.35 x 2 of a plain one's.
  assert.ok(Math.abs(big.xp / plain.xp - 2.7) < 0.05, `XP ${big.xp} against ${plain.xp}`);
  assert.ok(big.gold >= Math.floor((m.level + 1) * 2.7) && big.gold <= Math.ceil((2 * m.level + 3) * 2.7), `gold ${big.gold}`);   // kill_coins(level) x 2.7
});

test('bosses are never rolled', async () => {
  const p = await fighter('Giantkiller', 30);
  const [boss] = await sql(`select m.id, m.zone_id, m.hp from public.monsters m where m.kind = 'boss' order by m.level limit 1`);
  await p.moveTo(boss.zone_id);
  await variant('huge/legendary');
  const b = await p.call('start_fight', { p_monster: boss.id });
  assert.equal(b.variant, null);
  assert.equal(b.monster_max_hp, boss.hp);
});

test('left to chance, the same monster is not the same twice', async () => {
  await variant(null);
  const m = await rat();
  const p = await fighter('Counter');
  const seen = new Set();
  for (let i = 0; i < 12; i++) {
    const [b] = await sql(`select * from public.battle_new($1, 'thornrat', 'manual', now(), false)`, [p.heroId]);
    seen.add(b.monster_max_hp);
    assert.ok(b.variant && b.monster_max_hp >= Math.floor(m.hp * 0.72) && b.monster_max_hp <= Math.ceil(m.hp * 5.3), `${b.monster_max_hp} HP`);
    await sql(`delete from public.battles where id = $1`, [b.id]);
  }
  assert.ok(seen.size >= 6, `only ${seen.size} different health bars in 12 fights`);
});

test('worked-out Auto-Battle wins roll their own size and rarity for the pay', async () => {
  const p = await fighter('Sleeper');
  await sql(`insert into public.monster_records (character_id, monster_id, kills) values ($1, 'thornrat', 100)
             on conflict (character_id, monster_id) do update set kills = 100`, [p.heroId]);
  await p.call('start_auto', { p_monster: 'thornrat' });
  const back = (min) => sql(`update public.characters set action_ends_at = action_ends_at - $2::interval where id = $1`, [p.heroId, `${min} minutes`]);
  const session = async () => (await sql(`select * from public.auto_sessions where character_id = $1 order by id desc limit 1`, [p.heroId]))[0];
  // A sample of plain fights. Fights take no time here (v0.22.24 made them last 2 s a turn), so two minutes
  // give the same dozen fights as before and the plain gold average is not left to a handful of rolls.
  await sql(`update public.combat_tune set val = 0 where key = 'auto_turn'`);
  await back(2);
  for (let i = 0; i < 6 && (await p.call('sync'))?.catching_up; i++);
  let s = await session();
  assert.ok(s.sample.length >= 8, `sample of ${s.sample.length}`);
  const xpEach = Number(s.xp) / s.won;
  // A plain thornrat carries 2 to 5 coins (kill_coins), times the share a hero of this level gets: often less than half a coin, so the average comes from the rule and not from the rounded sample.
  const goldEach = s.sample.reduce((a, x) => a + (1.5 * x.g[0] + 2) * x.g[1] * x.g[3], 0) / s.sample.length;
  // Now every monster met is legendary: six times the XP and gold, though the sampled fights were plain.
  await sql(`update public.characters set level = 30, xp = 0 where id = $1`, [p.heroId]);
  await variant('normal/legendary');
  await back(15);
  const [{ r }] = await sql(`select public.auto_ff(id, action_ends_at) r from public.characters where id = $1`, [p.heroId]);
  assert.ok(r.n >= 30, JSON.stringify(r));
  assert.ok(Math.abs(r.xp / r.won / xpEach - 6) < 0.3, `XP per win ${r.xp / r.won} against ${xpEach}`);
  assert.ok(Math.abs(r.gold / r.won / goldEach - 6) < 1.2, `gold per win ${r.gold / r.won} against ${goldEach}`);
});
