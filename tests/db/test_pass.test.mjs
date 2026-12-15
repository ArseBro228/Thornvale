// v0.22.22: fixes from the full test pass of December 15.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql, db } from './helpers.mjs';

useDb();

test('a fresh castaway whose race adds health starts at full health', async () => {
  const p = await Player.create('Pebble', { wreck: true });
  await p.call('choose_race', { p_race: 'stonekin' });
  const [r] = await sql(`select hp, (select max_hp from public.char_stats(id)) as max_hp from public.characters where id = $1`, [p.heroId]);
  assert.ok(r.max_hp > 193, `stonekin adds health (${r.max_hp})`);
  assert.equal(r.hp, r.max_hp);
});

test('a hurt hero keeps the same share of health when the race changes the maximum', async () => {
  const p = await Player.create('Bruise', { wreck: true });
  const [{ max_hp: m0 }] = await sql(`select max_hp from public.char_stats($1)`, [p.heroId]);
  await sql(`update public.characters set hp = $2, hp_updated_at = now() + interval '1 hour' where id = $1`, [p.heroId, Math.round(m0 / 2)]);
  await p.call('choose_race', { p_race: 'stonekin' });
  const [r] = await sql(`select hp, (select max_hp from public.char_stats(id)) as max_hp from public.characters where id = $1`, [p.heroId]);
  assert.ok(Math.abs(r.hp / r.max_hp - 0.5) < 0.02, `${r.hp}/${r.max_hp}`);
});

test('an admin can set and clear a hero side', async () => {
  const admin = await Player.create('Overseer');
  await sql(`insert into public.admins (user_id) values ($1) on conflict do nothing`, [admin.userId]);
  const p = await Player.create('Turncoat');
  await admin.call('admin_set_side', { p_char: p.heroId, p_side: 'kaldmark' });
  assert.equal((await p.hero()).side, 'kaldmark');
  await admin.call('admin_set_side', { p_char: p.heroId, p_side: null });
  assert.equal((await p.hero()).side, null);
  await assert.rejects(p.call('admin_set_side', { p_char: p.heroId, p_side: 'kaldmark' }));
});

// v0.22.23: the first line of a live duel no longer reads "A face B." for two single heroes.
test('a live duel opens with "The fight begins"', async () => {
  const [{ src }] = await sql(`select prosrc as src from pg_proc where oid = 'public.pvp_accept(bigint)'::regprocedure`);
  assert.ok(src.includes(`'The fight begins: %s against %s.%s'`));
  assert.ok(!src.includes(`'%s face %s.%s'`));
});

// v0.22.27: two purchases at the same moment could both pass the gold check and leave a hero in debt.
test('gold never goes below zero, even when a price is taken twice', async () => {
  const p = await Player.create('Spendthrift');
  await sql(`update public.characters set gold = 100 where id = $1`, [p.heroId]);
  await sql('savepoint g');
  await assert.rejects(sql(`update public.characters set gold = gold - 150 where id = $1`, [p.heroId]), /Not enough gold/);
  await db.query('rollback to savepoint g');
  assert.equal(Number((await p.hero()).gold), 100);
  await sql(`update public.characters set gold = gold - 100 where id = $1`, [p.heroId]);
  assert.equal(Number((await p.hero()).gold), 0);
  // gold that rises is never refused
  await sql(`update public.characters set gold = gold + 5 where id = $1`, [p.heroId]);
  assert.equal(Number((await p.hero()).gold), 5);
});
