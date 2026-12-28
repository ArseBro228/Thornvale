// v0.40.0: plpgsql looks at the inside of a function only when a line runs. plpgsql_check looks at all of them: columns,
// tables and functions that are not there, wrong types, a missing RETURN.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, sql } from './helpers.mjs';

useDb();

// What it may complain about, and why that is fine.
const ALLOWED = [
  [/^gloom_rebuild\(\): relation "_gl" does not exist/, 'makes that temporary table itself, a helper of migrations'],
  [/^rt_send\(.*\): function realtime\.send\(.*\) does not exist/, 'Realtime is not part of the test database; the call is guarded'],
  [/^admin_set_password\(uuid,text\): relation "auth\.sessions" does not exist/, 'made by the login service, which is not part of the test database; the call is guarded'],
];

test('no function names something that does not exist', async () => {
  // Inside the transaction of the test: the database stays without the extension.
  await sql('create extension if not exists plpgsql_check with schema extensions');
  const found = await sql(`
    with f as (
      select p.oid, 0::oid rel, null::name was, null::name is_now from pg_proc p join pg_language l on l.oid = p.prolang where l.lanname = 'plpgsql' and p.pronamespace = 'public'::regnamespace and p.prorettype <> 'trigger'::regtype
      union
      select t.tgfoid, t.tgrelid, t.tgoldtable, t.tgnewtable from pg_trigger t join pg_proc p on p.oid = t.tgfoid join pg_language l on l.oid = p.prolang where l.lanname = 'plpgsql' and p.pronamespace = 'public'::regnamespace and not t.tgisinternal)
    select f.oid::regprocedure::text fn, c.lineno, c.message
      from f cross join lateral extensions.plpgsql_check_function_tb(f.oid, f.rel, oldtable := f.was, newtable := f.is_now, fatal_errors := false, other_warnings := false, extra_warnings := false, performance_warnings := false) c
     where c.level = 'error' group by f.oid, c.lineno, c.message
    -- One trigger function for several tables asks which one it is on: only what is wrong on every one of them is wrong.
    having count(distinct f.rel) = (select count(distinct a.rel) from f a where a.oid = f.oid) order by 1, 2`);
  // GoTrue's columns are missing in databases that were not made by npm run test:db.
  const [{ n }] = await sql(`select count(*)::int n from pg_attribute where attrelid = 'auth.users'::regclass and attname = 'is_anonymous'`);
  const allowed = n ? ALLOWED : [...ALLOWED, [/is_anonymous/, 'an older database']];
  const lines = found.map((r) => `${r.fn}: ${r.message}, line ${r.lineno}`);
  assert.deepEqual(lines.filter((l) => !allowed.some(([re]) => re.test(l))), []);
});
