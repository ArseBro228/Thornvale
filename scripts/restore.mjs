#!/usr/bin/env node
// Puts a backup (scripts/backup.mjs) into a NEW or a SPARE project: the game, its heroes, and the accounts with their logins.
//
//   node scripts/restore.mjs <the file> <reference of the project>
//
// The reference is the first part of the project's address, before .supabase.co. Whatever stands in that project goes, so the project of the live
// game is refused. It asks for the host and the password as the backup does. At the end it compares the project with the file, line by line:
// "All of it is there" is the only good end. When to use it, and the few things left to do by hand: docs/RELEASES.md, "Backups".
import { spawn, spawnSync } from 'node:child_process';
import { createReadStream, existsSync } from 'node:fs';
import { createInterface } from 'node:readline';
import { ask, database, JOBS, OUTSIDE, PROJECTS, SETTINGS, stop } from './lib/pgtools.mjs';

const [file, ref] = process.argv.slice(2);
if (!file || !ref) stop('node scripts/restore.mjs <the file> <reference of the project>');
if (!existsSync(file)) stop(`There is no file ${file}.`);
if (ref === PROJECTS.live) stop('That is the project of the live game. Make a new project, or take a spare one: docs/RELEASES.md, "Backups".');
const name = Object.keys(PROJECTS).find((k) => PROJECTS[k] === ref) ?? ref;
const db = await database({ name, ref, program: 'pg_restore' });

/** pg_restore on the file. Hands every line of its answer to `each`; returns how it ended and what it complained about. */
async function restore(args, each = () => {}) {
  const [p, a] = db.cmd('pg_restore', args), run = spawn(p, a, { env: db.env, stdio: ['pipe', 'pipe', 'pipe'] });
  const ended = new Promise((ok) => { run.on('close', ok); run.on('error', () => ok(-1)); });
  run.stdin.on('error', () => {});   // it stops reading when it has what it wants
  createReadStream(file).pipe(run.stdin);
  const said = [];
  createInterface({ input: run.stderr }).on('line', (l) => said.push(l));
  for await (const l of createInterface({ input: run.stdout, crlfDelay: Infinity })) each(l);
  return { ok: (await ended) === 0, said };
}
/** What it complained about in earnest. The programs of version 17 first set a limit (transaction_timeout) that a database of version 15 or 16 does not know, nor need. */
const complaints = (r) => r.said.filter((l) => /error:/i.test(l) && !/"transaction_timeout"/.test(l));
function sql(text) {
  const [p, a] = db.cmd('psql', [...db.to, '-XqAt', '-v', 'ON_ERROR_STOP=1', '-f', '-']);
  const r = spawnSync(p, a, { env: db.env, input: text, encoding: 'utf8' });
  if (r.status !== 0) stop(`The database refused:\n${r.stderr.trim()}`);
  return r.stdout.trim();
}

// ---------------------------------------------------------------- the file, and what stands in the project

const LOGINS = ['users', 'identities', 'sessions', 'refresh_tokens'];   // in this order: each one names rows of those before it
const COMPARE = { heroes: 'public.characters', items: 'public.inventory', guilds: 'public.guilds', translations: 'public.translations', accounts: 'auth.users', 'ways to log in': 'auth.identities', 'open logins': 'auth.sessions' };
const list = [];
await restore(['-l'], (l) => list.push(l));
for (const t of [...Object.values(COMPARE), 'auth.refresh_tokens']) {
  if (!list.some((l) => l.includes(` TABLE DATA ${t.replace('.', ' ')} `))) stop(`${t} is not in this file: it is no whole backup of the game.`);
}
const inFile = {};
for (const [what, t] of Object.entries(COMPARE)) {
  const [schema, table] = t.split('.');
  let on = false, n = 0;
  await restore(['--data-only', '-n', schema, '-t', table, '-f', '-'], (l) => { if (on) { if (l === '\\.') on = false; else n++; } else if (l.startsWith('COPY ')) on = true; });
  inFile[what] = n;
}
console.log(`In the file: ${Object.entries(inFile).map(([k, n]) => `${n.toLocaleString('en')} ${k}`).join(', ')}.`);
const now = JSON.parse(sql(`select json_build_object('accounts', (select count(*) from auth.users), 'tables', (select count(*) from pg_class where relnamespace = to_regnamespace('public') and relkind = 'r'))`));
if (now.accounts || now.tables) {
  console.log(`In the project ${ref}: ${now.tables} tables and ${now.accounts} accounts. ALL OF THEM GO.`);
  if (await ask(`To go on type ${ref}: `) !== ref) stop('Nothing was changed.');
}

// ---------------------------------------------------------------- putting it back

console.log('1 of 4: making room...');
// With the old schema go the rights that a new project gives to everybody in it. What is allowed comes out of the file.
sql(`set statement_timeout = 0; drop schema if exists public cascade; delete from auth.users where true;`);
console.log('2 of 4: the accounts...');
for (const t of LOGINS) {
  const r = await restore([...db.to, '--data-only', '--no-owner', '-n', 'auth', '-t', t]);
  if (complaints(r).length || (!r.ok && !r.said.some((l) => /"transaction_timeout"/.test(l)))) stop(`The accounts did not come back (auth.${t}):\n${r.said.slice(0, 8).join('\n')}\nIs the login service of that project older than the one of the backup? A new project has the newest.`);
}
sql(`select setval('auth.refresh_tokens_id_seq', (select coalesce(max(id), 1) from auth.refresh_tokens));`);
console.log('3 of 4: the game (this takes a few minutes)...');
const game = await restore([...db.to, '--no-owner', '-N', 'auth']);
console.log('4 of 4: the background work, the live news and the settings of the Data API...');
sql(`grant usage on schema public to public;\n${OUTSIDE}`);   // (everybody may look into the schema, as in every project; what is in it has rights of its own)

// ---------------------------------------------------------------- is all of it there?

const got = JSON.parse(sql(`select json_build_object(${Object.entries(COMPARE).map(([k, t]) => `'${k}', (select count(*) from ${t})`).join(', ')},
  'visitors', (select coalesce(array_agg(distinct p.proname::text order by p.proname::text), '{}') = (select array_agg(x order by x) from unnest(public.visitor_functions()) x) from pg_proc p
     where p.pronamespace = 'public'::regnamespace and has_function_privilege('anon', p.oid, 'execute') and not exists (select 1 from pg_depend d where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e')),
  'writes', (select count(*) from pg_class c, unnest(array['anon', 'authenticated']) r, unnest(array['insert', 'update', 'delete', 'truncate']) k where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and has_table_privilege(r, c.oid, k)),
  'open', (select count(*) from pg_class c, unnest(array['anon', 'authenticated']) r where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and has_table_privilege(r, c.oid, 'select') and not c.relrowsecurity),
  'tables', (select count(*) from pg_class where relnamespace = 'public'::regnamespace and relkind = 'r'),
  'functions', (select count(*) from pg_proc where pronamespace = 'public'::regnamespace),
  'rules', (select count(*) from pg_policy p join pg_class c on c.oid = p.polrelid where c.relnamespace = 'public'::regnamespace),
  'jobs', (select count(*) from cron.job where active and jobname like 'tv-%'),
  'settings', (select s.setconfig from pg_db_role_setting s join pg_roles r on r.oid = s.setrole where r.rolname = 'authenticator' and s.setdatabase = 0))`));
const kinds = (k) => list.filter((l) => new RegExp(` ${k} public `).test(l)).length;
const lines = [...Object.keys(COMPARE).map((k) => [k, inFile[k], got[k]]), ['tables', kinds('TABLE'), got.tables], ['functions', kinds('FUNCTION') + kinds('PROCEDURE') + kinds('AGGREGATE'), got.functions],
  ['rules for rows', kinds('POLICY'), got.rules], ['tables without them', 0, got.open], ['tables players write to', 0, got.writes],
  ['background jobs', JOBS.length, got.jobs], ['visitors may call', 'the list', got.visitors ? 'the list' : 'ANOTHER ONE'], ['settings of the Data API', Object.keys(SETTINGS).length, Object.entries(SETTINGS).filter(([k, v]) => got.settings?.includes(`${k}=${v}`)).length]];
console.log(`\n${''.padEnd(26)}${'expected'.padStart(12)}${'there'.padStart(14)}`);
for (const [what, a, b] of lines) console.log(`${what.padEnd(26)}${String(a).padStart(12)}${String(b).padStart(14)}  ${a === b ? '' : '<-- NOT THE SAME'}`);
// Normal in a hosted project: the schema of the accounts is there already, and the rights of the host's own roles are the host's.
const odd = complaints(game).filter((l) => !/schema "?auth"?|supabase_admin|default privileges/i.test(l));
if (odd.length) console.log(`\n${odd.length} complaints on the way:\n${odd.slice(0, 12).join('\n')}`);
if (lines.some(([, a, b]) => a !== b)) stop('NOT ALL OF IT IS THERE. Do not open the game with this database.');
console.log('\nAll of it is there. What is left to do by hand: docs/RELEASES.md, "Backups".');
