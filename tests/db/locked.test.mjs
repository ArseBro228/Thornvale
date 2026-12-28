// What a player may not call. A new function in the schema `public` is open to every signed-in player until a
// migration closes it, and renaming a function and writing a new one in its place loses the lock (v0.35.2 to
// v0.35.7 did that to battle_act and pvp_do). Whoever can call them can send in a fight that never took place.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql, db } from './helpers.mjs';

useDb();

const OPEN = `(has_function_privilege('authenticated', p.oid, 'execute') or has_function_privilege('anon', p.oid, 'execute'))`;

test('no function that works on a fight record with the rights of the server is open to players', async () => {
  const rows = await sql(
    `select p.oid::regprocedure::text as f from pg_proc p
      where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.prosecdef and ${OPEN}
        and p.proargtypes::oid[] && array['public.battles'::regtype::oid, 'public.pvp_fights'::regtype::oid, 'public.party_fights'::regtype::oid]
      order by 1`);
  assert.deepEqual(rows.map((r) => r.f), [], 'close them at the end of the migration that made them (see 0268, last section)');
});

test('a player cannot send in a fight of their own making', async () => {
  const p = await Player.create('Forger');
  for (const [fn, args] of [
    ['battle_act', `null::public.battles, 'attack'`],
    ['pvp_do', `null::public.pvp_fights, 1, 'attack', 2`],
    ['granary_sync', `'hearthmoor', '{}'::jsonb, 1, 0`],
  ]) {
    await db.query('savepoint s');
    await db.query('set local role authenticated');
    await db.query(`select set_config('request.jwt.claim.sub', $1, true)`, [p.userId]);
    await assert.rejects(db.query(`select public.${fn}(${args})`), /permission denied/, fn);
    await db.query('rollback to savepoint s');
  }
});

test('every function of the admin page refuses whoever is no admin, before it looks at anything else', async () => {
  const p = await Player.create('Commoner');
  const doors = await sql(
    `select p.oid::regprocedure::text as f, format('public.%I(%s)', p.proname, (select string_agg('null::' || format_type(t, null), ', ' order by n) from unnest(p.proargtypes) with ordinality u(t, n))) as knock
       from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname like 'admin\\_%' and ${OPEN} order by 1`);
  assert.ok(doors.length >= 70, `${doors.length} functions`);
  for (const { f, knock } of doors) {
    await db.query('savepoint s');
    await db.query('set local role authenticated');
    await db.query(`select set_config('request.jwt.claim.sub', $1, true)`, [p.userId]);
    await assert.rejects(db.query(`select ${knock}`), /^error: Admins only$/, f);
    await db.query('rollback to savepoint s');
  }
});
