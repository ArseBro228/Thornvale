#!/usr/bin/env node
// Prints one text for the Supabase SQL editor with every migration a database does not have yet (docs/RELEASES.md).
// Everything runs in one transaction: either all files are in, or nothing has changed.
//
//   node scripts/release-bundle.mjs --after 0303 > trial.sql        a trial: everything runs and is rolled back
//   node scripts/release-bundle.mjs --after 0303 --go > release.sql the real run
//   ... --to 0306       stop after this one (the release does not take the newest)
//   ... --no-log        the database has no table migration_log yet (before 0307)
//   --after 0307 --log  only the statement that notes the files in migration_log, for a new project that got them one by one
//
// --after is the last migration the database has:
//   select name from public.migration_log order by name desc limit 1;
// The text checks that itself, looks for gaps before it, and refuses to run on any other database or a second time.
// With --no-log nothing can be checked: compare scripts/fingerprint.sql first.
import { createHash } from 'node:crypto';
import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const args = process.argv.slice(2);
const value = (n) => { const i = args.indexOf(n); return i < 0 ? null : args[i + 1] ?? ''; };
const fail = (text) => { console.error(text); process.exit(1); };
const dir = value('--dir') ?? fileURLToPath(new URL('../supabase/migrations', import.meta.url));
const after = value('--after') ?? '', to = value('--to'), go = args.includes('--go'), log = !args.includes('--no-log');
const known = ['--dir', '--after', '--to', '--go', '--no-log', '--log'];
const odd = args.filter((a) => a.startsWith('--') && !known.includes(a));
if (odd.length) fail(`Unknown: ${odd.join(', ')}`);
if (!/^\d{4}/.test(after)) fail('Say which migration the database has last: --after 0303');
if (to !== null && !/^\d{4}/.test(to)) fail('--to takes a number: --to 0306');

const no = (f) => f.slice(0, 4);
const all = readdirSync(dir).filter((f) => f.endsWith('.sql')).sort();
if (!all.some((f) => no(f) === no(after))) fail(`There is no migration ${no(after)} in ${dir}`);
const before = all.filter((f) => no(f) <= no(after));
const todo = all.filter((f) => no(f) > no(after) && (to === null || no(f) <= no(to)));
if (!todo.length) fail(`Nothing to run after ${before.at(-1)}.`);

const q = (s) => `'${s.replaceAll("'", "''")}'`;
const texts = todo.map((name) => ({ name, text: readFileSync(join(dir, name), 'utf8') }));
// What stands between comments, texts and function bodies: those may say begin; or commit; themselves.
const bare = (t) => t.replace(/--.*|\/\*[\s\S]*?\*\/|\bE'(?:\\[\s\S]|''|[^'\\])*'|'(?:[^']|'')*'|\$(\w*)\$[\s\S]*?\$\1\$/g, ' ');
const alone = texts.filter((t) => /(^|;)\s*(begin|start\s+transaction|commit|end|rollback|vacuum)\b|\bconcurrently\b/i.test(bare(t.text)));
if (alone.length) fail(`${alone.map((t) => t.name).join(', ')}: has its own begin or commit, or cannot run in a transaction. Release up to the one before (--to), run it by itself, note it in migration_log, then go on after it.`);

// A new project that got every file one by one (docs/DEVELOPMENT.md): only the note of what has run.
const rows = texts.map((t) => `(${q(t.name)}, ${q(createHash('md5').update(t.text).digest('hex'))})`).join(', ');
const noted = `insert into public.migration_log (name, md5) values ${rows}\n    on conflict (name) do update set md5 = excluded.md5;`;
if (args.includes('--log')) { console.log(noted); process.exit(0); }

const out = [
  `-- Thornvale, ${go ? 'THE REAL RUN' : 'a trial: everything is rolled back'}. After ${before.at(-1)}: ${todo.join(', ')}`,
  'begin;',
  // Better to give up and try again than to hold up every player behind a table somebody is using.
  `set local lock_timeout = '5s';`,
  // New items and monsters ask the same few questions thousands of times. Each is planned once, for data that lies in memory: the locks are held a third as long.
  `set local plan_cache_mode = 'force_generic_plan';`,
  'set local random_page_cost = 1.1;',
  'do $guard$',
  'declare l text; gap text;',
  'begin',
  `  perform pg_advisory_xact_lock(hashtext('thornvale-migrations'));`,
];
if (log) out.push(
  `  if to_regclass('public.migration_log') is null then raise exception 'This database has no migration_log. Compare fingerprints, then make this text with --no-log'; end if;`,
  '  select max(left(name, 4)) into l from public.migration_log;',
  `  if l is distinct from ${q(no(after))} then raise exception 'This database is at %, and this text continues after ${no(after)}', coalesce(l, 'nothing'); end if;`,
  `  select string_agg(n, ', ' order by n) into gap from unnest(array[${before.map((f) => q(no(f))).join(',')}]) n where not exists (select 1 from public.migration_log m where left(m.name, 4) = n);`,
  `  if gap is not null then raise exception 'This database never got: %', gap; end if;`,
);
else out.push(`  if to_regclass('public.migration_log') is not null then raise exception 'This database has a migration_log: make this text without --no-log'; end if;`);
out.push('end $guard$;',
  // Every table of the game at one moment, or none. A migration that takes them one after the other waits for a request that waits for the migration, and
  // the database ends one of the two. This step never waits, so nobody stands behind it: it tries again until no request is under way, half a minute long.
  // A hosted project borrows tables of the login, the storage and the live channels whenever a migration changes a row rule (supautils.policy_grants names
  // them), and a player who joins a channel holds one of those while asking for a table of the game: they belong to the same moment.
  'do $all$',
  'declare t text; n int := 0;',
  'begin',
  `  select string_agg(format('only %I.%I', s.nspname, c.relname), ', ' order by c.oid) into t from pg_class c join pg_namespace s on s.oid = c.relnamespace`,
  `   where c.relkind in ('r', 'p') and case when s.nspname = 'public' then pg_has_role(c.relowner, 'usage')`,
  `     else s.nspname || '.' || c.relname in (select jsonb_array_elements_text(nullif(g.setting, '')::jsonb -> current_user::text) from pg_settings g where g.name = 'supautils.policy_grants')`,
  `      and has_schema_privilege(s.oid, 'usage') and has_table_privilege(c.oid, 'update, delete, truncate') end;`,
  '  loop',
  '    begin',
  `      if t is not null then execute 'lock table ' || t || ' in access exclusive mode nowait'; end if;`,
  '      exit;',
  '    exception when lock_not_available then',
  '      n := n + 1;',
  `      if n > 300 then raise exception 'The game was busy all the time. Nothing was changed: try again in a quieter moment'; end if;`,
  '      perform pg_sleep(0.1);',
  '    end;',
  '  end loop;',
  'end $all$;');
for (const { name, text } of texts) out.push(`-- ================ ${name}`, text.trimEnd(),
  // What a file left for later (constraints) is checked now, and its temporary tables and functions do not get in the way of
  // the next one's.
  ';', 'set constraints all immediate;', 'discard temp;');
out.push(
  '-- ================ what has run',
  'do $log$ begin',
  `  if to_regclass('public.migration_log') is not null then`,
  `    ${noted}`,
  '  end if;',
  'end $log$;',
  go ? `commit;\nselect 'DONE: ${todo.length} migrations, now at ${no(todo.at(-1))}' as result;`
    : `rollback;\nselect 'TRIAL OK, nothing was changed' as result, ${q(todo.join(', '))} as would_run;`,
);
const sql = `${out.join('\n')}\n`;
console.error(`${go ? 'Real run' : 'Trial'}: ${todo.length} files, ${(Buffer.byteLength(sql) / 1024).toFixed(0)} KB`);
process.stdout.write(sql);
