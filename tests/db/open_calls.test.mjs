// v0.43.0 (0358): only what the game calls can be run. A function is open to players when something asks for it in the
// player's name, and only then: the client, play() and play_rules, a function that runs with its caller's rights, a row
// rule, Realtime, the orders of the Test lab. Both directions are checked, so a new function neither stays shut when the
// page needs it (grant it in its migration) nor stays open when nobody does (revoke it there).
//
// Before a release, pages that are still open count too: CLIENT_SRC=/path/to/released/src npm run test:db -- open_calls
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readdirSync, readFileSync, statSync } from 'node:fs';
import { join } from 'node:path';
import { useDb, sql } from './helpers.mjs';

useDb();

const root = new URL('../../', import.meta.url).pathname;
// Every file that reaches a browser.
const DIRS = [process.env.CLIENT_SRC ?? join(root, 'src'), join(root, 'public'), join(root, 'pwa')];

// Words of the client that are spelt like a function and are none of its calls.
const NOT_CALLS = [
  'ct', 'owed', 'rnd',                 // class names of the page
  'gather_speed', 'mount_speed', 'tool_tier', 'prof_level',   // names of numbers on a hero or a piece
  'siege_muster', 'siege_truce',       // names of buttons in the Test lab
  'siege_won',                         // a kind of line in the war's journal
  'sunless',                           // a continent
];

const files = (dir) => readdirSync(dir).flatMap((f) => {
  const p = join(dir, f);
  return statSync(p).isDirectory() ? files(p) : /\.(ts|svelte|js|html)$/.test(f) && !/patchnotes|textcodes/.test(f) ? [p] : [];
});
/** Every word the client writes in quotes, or asks for by its address (/watch writes .../rpc/name). */
function words() {
  const found = new Set();
  for (const text of DIRS.flatMap(files).map((f) => readFileSync(f, 'utf8'))) {
    for (const m of text.matchAll(/(['"`])([a-z][a-z0-9_]*)\1|rpc\/([a-z0-9_]+)/g)) found.add(m[2] ?? m[3]);
  }
  return found;
}

/** By name: does it run with its owner's rights (all forms), is any form open to players, its bodies and default values. */
async function functions() {
  const rows = await sql(`select proname fn, prosecdef def, prosrc src, pg_get_function_arguments(oid) args,
      has_function_privilege('authenticated', oid, 'execute') open
    from pg_proc where pronamespace = 'public'::regnamespace and prorettype <> 'trigger'::regtype`);
  return Map.groupBy(rows, (r) => r.fn);
}

const uncommented = (s) => s.replace(/\/\*[\s\S]*?\*\//g, ' ').replace(/^([^'\n]*(?:'[^'\n]*'[^'\n]*)*?)--.*$/gm, '$1');

/** What somebody asks for in a player's name, and why. */
async function needed(fns) {
  const why = new Map();
  const add = (fn, by) => { if (fns.has(fn) && !why.has(fn)) why.set(fn, by); };
  for (const w of words()) if (!NOT_CALLS.includes(w)) add(w, 'the client');
  for (const r of await sql('select fn from public.play_rules')) add(r.fn, 'play_rules');
  add('play', 'the client, through play()');
  for (const r of await sql('select unnest(public.visitor_functions()) fn')) add(r.fn, 'visitors');
  for (const r of await sql(`select distinct p.proname fn from pg_depend d join pg_proc p on p.oid = d.refobjid
       where d.refclassid = 'pg_proc'::regclass and d.classid in ('pg_policy'::regclass, 'pg_rewrite'::regclass)
         and p.pronamespace = 'public'::regnamespace`)) add(r.fn, 'a row rule or a view');
  add('rt_can_listen', 'the rule of realtime.messages (not in this database)');
  // The orders of the Test lab's heroes go through lab_call(), which takes only what players may run.
  for (const f of [...fns.values()].flat()) {
    for (const m of f.src.matchAll(/lab_try\(\s*[^,]+,([^;]*)/g)) for (const w of m[1].matchAll(/'([a-z0-9_]+)'/g)) add(w[1], 'the Test lab');
  }
  // A function that runs with its caller's rights asks in the player's name for whatever it calls, and so does a default value.
  for (const fn of why.keys()) {
    for (const f of fns.get(fn)) {
      const text = [f.def ? '' : uncommented(f.src), ...(f.args.match(/DEFAULT .*/g) ?? [])].join(' ');
      for (const m of text.matchAll(/\b([a-z0-9_]+)"?\s*\(/g)) add(m[1], `${fn}()`);
    }
  }
  return why;
}

const isOpen = (forms) => forms.some((f) => f.open);

test('everything that is asked for in a player\'s name is open to players', async () => {
  const fns = await functions();
  const why = await needed(fns);
  assert.ok(why.size > 450, `only ${why.size} found: has the client's way of calling changed?`);
  // A call whose name is a variable, the address /watch writes, a helper of play(), the rule of Realtime.
  for (const fn of ['pvp_rob', 'lab_hero_names', 'play_stmt', 'rt_can_listen']) assert.ok(why.has(fn), `${fn} was not found`);
  const shut = [...why].filter(([fn]) => !isOpen(fns.get(fn))).map(([fn, by]) => `${fn} (asked for by ${by})`);
  assert.deepEqual(shut, [], 'grant execute on function public.x(...) to authenticated, in the migration');
});

test('nothing else is open to players', async () => {
  if (process.env.CLIENT_SRC) return;   // an older client names less than is open for today's
  const fns = await functions();
  const why = await needed(fns);
  const more = await sql(`select p.oid::regprocedure::text f, p.proname fn from pg_proc p
      where p.pronamespace = 'public'::regnamespace and has_function_privilege('authenticated', p.oid, 'execute')
        and not exists (select 1 from pg_depend d where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e') order by 1`);
  assert.deepEqual(more.filter((r) => !why.has(r.fn)).map((r) => r.f), [],
    'nobody asks for these in a player\'s name: revoke execute on function public.x(...) from authenticated, in the migration');
});

test('the list of words that are no calls is not out of date', async () => {
  if (process.env.CLIENT_SRC) return;
  const fns = await functions(), said = words();
  assert.deepEqual(NOT_CALLS.filter((w) => !fns.has(w) || !said.has(w)), [], 'take them off the list');
});

test('what was taken back is written down, and one statement gives it back', async () => {
  const dir = join(root, 'supabase', 'migrations');   // found by its name: numbers change when branches are joined
  const head = readFileSync(join(dir, readdirSync(dir).find((f) => f.endsWith('_only_what_is_called.sql'))), 'utf8');
  const back = head.match(/^--\s+(do \$\$[\s\S]*?end \$\$;)/m)[1].replace(/^--/gm, '');
  const [{ n }] = await sql(`select count(*)::int n from public.closed_calls`);
  assert.ok(n > 300, `${n} rights written down`);
  const open = async () => (await sql(`select count(*)::int n from public.closed_calls c
      where has_function_privilege(c.who, to_regprocedure(c.fn), 'execute')`))[0].n;
  assert.equal(await open(), 0);
  await sql(back);
  assert.equal(await open(), n);
  for (const r of ['anon', 'authenticated']) {
    assert.equal((await sql(`select has_table_privilege($1, 'public.closed_calls', 'select') ok`, [r]))[0].ok, false, r);
  }
});
