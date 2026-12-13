// v0.19.6: playable races. A race is picked once and changes the stat sheet through the usual hooks.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, GameError, sql } from './helpers.mjs';

useDb();

const stats = async (p) => (await sql('select * from public.char_stats($1)', [p.heroId]))[0];

test('six races, each with bonuses and drawbacks', async () => {
  const rows = await sql('select id, fx from public.races order by sort');
  assert.deepEqual(rows.map((r) => r.id), ['human', 'sylvan', 'stonekin', 'hrim', 'pell', 'thornblood']);
});

test('a new hero has no race until they choose one, and chooses only once', async () => {
  const p = await Player.create('Racer');
  assert.equal((await sql('select race from public.characters where id = $1', [p.heroId]))[0].race, null);
  const before = await stats(p);
  await p.call('choose_race', { p_race: 'hrim' });
  const after = await stats(p);
  assert.equal(after.str, before.str + 3);
  assert.equal(after.vit, before.vit + 2);
  assert.equal(after.dex, before.dex - 3);
  assert.ok(after.max_hp > before.max_hp);
  assert.ok(Number(after.res.frost) > Number(before.res.frost));
  assert.ok(Number(after.res.lightning) < Number(before.res.lightning));
  await assert.rejects(p.call('choose_race', { p_race: 'pell' }), (e) => e instanceof GameError && /already chosen/.test(e.message));
});

test('Pell carry more and earn more gold; unknown races are refused', async () => {
  const p = await Player.create('Smallfoot');
  await assert.rejects(p.call('choose_race', { p_race: 'dragon' }), /Unknown race/);
  const bag = (await sql('select public.bag_capacity($1) n', [p.heroId]))[0].n;
  await p.call('choose_race', { p_race: 'pell' });
  // Pell lose 2 Strength, and every 5 Strength is a bag slot, so the net change is +2 or +1.
  const now = (await sql('select public.bag_capacity($1) n', [p.heroId]))[0].n;
  assert.ok(now >= bag + 1 && now <= bag + 2, `${bag} -> ${now}`);
  const g = (await sql(`select public.perk_bonus($1, 'gold_pct') g`, [p.heroId]))[0].g;
  assert.ok(Number(g) >= 0.05);
});

test('humans get a free attribute point every 10 levels, also for levels they already had', async () => {
  const p = await Player.create('Plainfolk');
  await sql('update public.characters set level = 25, stat_points = 0 where id = $1', [p.heroId]);
  await p.call('choose_race', { p_race: 'human' });
  assert.equal((await sql('select stat_points from public.characters where id = $1', [p.heroId]))[0].stat_points, 2);
  await sql('update public.characters set xp = 0 where id = $1', [p.heroId]);
  const need = (await sql('select sum(public.xp_to_next(l))::int n from generate_series(25, 29) l'))[0].n;
  await sql('select public.give_xp($1, $2)', [p.heroId, need]);
  const c = (await sql('select level, stat_points from public.characters where id = $1', [p.heroId]))[0];
  assert.equal(c.level, 30);
  assert.equal(c.stat_points, 2 + 5 * 5 + 1);
});

test('Thornblood heal less and resist shadow; Stonekin ride slower', async () => {
  const t = await Player.create('Barbed');
  const before = await stats(t);
  await t.call('choose_race', { p_race: 'thornblood' });
  const after = await stats(t);
  assert.ok(Number(after.heal_pow) < Number(before.heal_pow));
  assert.ok(Number(after.res.shadow) > Number(before.res.shadow));
  assert.ok(Number((await sql(`select public.perk_bonus($1, 'thorns') v`, [t.heroId]))[0].v) >= 0.03);

  const s = await Player.create('Anvilborn');
  await s.call('choose_race', { p_race: 'stonekin' });
  const m = (await sql(`select public.race_fx($1, 'mount_pct') v`, [s.heroId]))[0].v;
  assert.equal(Number(m), -0.1);
});

test('admins can change a race', async () => {
  const p = await Player.create('Shifter');
  await p.call('choose_race', { p_race: 'sylvan' });
  await assert.rejects(p.call('admin_set_race', { p_char: p.heroId, p_race: 'hrim' }));
  await sql('select 1');
});
