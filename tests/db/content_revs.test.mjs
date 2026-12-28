// v0.22.4: the server notes every real change to the world's data, so devices can keep a copy of it and ask only
// "has anything changed?" (content_revs).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, db, Player, sql } from './helpers.mjs';

useDb();

const TABLES = ['zones', 'zone_paths', 'regions', 'region_roads', 'city_spots', 'monsters', 'monster_traits', 'monster_moves',
  'item_templates', 'weapon_types', 'resources', 'ingredients', 'recipes', 'trainings', 'proficiencies',
  'subclasses', 'class_roles', 'perks', 'skills', 'masteries', 'sigils'];
const revs = async () => (await sql(`select public.content_revs() r`))[0].r;

test('every table the client keeps has a change count, and a player can ask for them', async () => {
  const p = await Player.create('Keeper');
  const r = await p.call('content_revs');
  for (const t of TABLES) assert.ok(Number(r[t]) >= 1, `${t} has a count`);
  assert.equal(r._w, false);
});

test('a real change raises the count of its table only; rewriting the same values does not', async () => {
  const a = await revs();
  await sql(`update public.regions set name = name`);
  await sql(`update public.monsters set hp = hp where level = 1`);
  await sql(`delete from public.zones where id = 'no such place'`);
  assert.deepEqual(await revs(), a);

  await sql(`update public.regions set description = description || ' (changed)' where id = (select id from public.regions order by id limit 1)`);
  const b = await revs();
  assert.equal(b.regions, a.regions + 1);
  assert.deepEqual({ ...b, regions: 0 }, { ...a, regions: 0 });

  await sql(`insert into public.zone_paths (a, b, seconds) select a, b || '_x', seconds from public.zone_paths limit 0`);
  assert.equal((await revs()).zone_paths, a.zone_paths, 'an insert of nothing is no change');
  await sql(`delete from public.zone_paths where ctid = (select ctid from public.zone_paths limit 1)`);
  assert.equal((await revs()).zone_paths, a.zone_paths + 1);
});

test('the every-minute jobs do not look like changes to the world', async () => {
  const a = await revs();
  await sql(`select public.junk_settle(), public.pvp_settle_all(), public.siege_tick(), public.party_auto_tick(), public.city_builds_settle()`);
  await sql(`select public.economy_tick(id) from public.regions where exists (select 1 from public.settlements s where s.region = regions.id)`);
  assert.deepEqual(await revs(), a);
});

test('folding the log keeps every count as it is', async () => {
  await sql(`update public.content_changes set at = now() - interval '2 days'`);
  await sql(`update public.skills set name = name || '!' where id = (select id from public.skills order by id limit 1)`);
  const a = await revs();
  const before = (await sql(`select count(*)::int c from public.content_changes`))[0].c;
  await sql(`select public.content_changes_fold()`);
  assert.deepEqual(await revs(), a);
  const after = (await sql(`select count(*)::int c from public.content_changes`))[0].c;
  assert.ok(after <= before);
});

test('players cannot read or fold the log; visitors may ask for the counts', async () => {
  const p = await Player.create('Snoop');
  await assert.rejects(p.call('content_changes_fold'), /permission denied/);
  await db.query('savepoint s');
  await db.query('set local role authenticated');
  const rows = await db.query('select * from public.content_changes').then((r) => r.rows, () => 'denied');
  await db.query('rollback to savepoint s');
  await db.query('set local role anon');
  const r = (await db.query('select public.content_revs() r')).rows[0].r;
  await db.query('set local role postgres');
  assert.ok(rows === 'denied' || rows.length === 0);
  assert.ok(r.zones >= 1);
});
