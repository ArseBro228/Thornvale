#!/usr/bin/env node
// Does a change of the server change what players get? This plays the same hours of the game on two databases, call by call, at the
// same frozen moment and with the same dice, and compares every answer and every table. How to use it: README.md.
import { execFileSync } from 'node:child_process';
import { existsSync, readFileSync, statSync } from 'node:fs';
import { availableParallelism } from 'node:os';
import { basename, dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { parseArgs } from 'node:util';
import { secs } from '../../scripts/lib/dbbox.mjs';
import { md5, migrationFiles, migrationsDir, root } from '../../scripts/lib/migrate.mjs';
import { Compare, show } from './compare.mjs';
import { play } from './play.mjs';
import { SCENARIOS } from './scenarios.mjs';
import { Server, Side } from './server.mjs';
import { build } from './world.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const { values: opt, positionals: given } = parseArgs({
  allowPositionals: true,
  options: {
    only: { type: 'string' }, allow: { type: 'string', default: join(here, 'allowed.mjs') }, most: { type: 'string', default: '40' }, at: { type: 'string' }, dice: { type: 'string' },
    jobs: { type: 'string', default: String(Math.max(1, availableParallelism() >> 1)) },
    times: { type: 'boolean' }, refused: { type: 'boolean' }, list: { type: 'boolean' }, help: { type: 'boolean' },
  },
});
const NAME = process.env.GOLDEN_NAME || 'thornvale-golden', PORT = Number(process.env.GOLDEN_PORT || 54349);

/** What one side of the comparison is made of: a number (0321: the migrations here up to that one), a folder of migrations, or the data folder of a stopped server; more SQL files after commas. */
function sideOf(text) {
  const [first, ...more] = text.split(',').filter(Boolean);
  const own = more.map((f) => ({ name: basename(f), path: resolve(f), md5: md5(readFileSync(f)) }));
  if (/^\d{4}$/.test(first)) return { files: [...migrationFiles().filter((f) => f.name.slice(0, 4) <= first), ...own] };
  if (existsSync(join(first, 'PG_VERSION'))) return { folder: resolve(first), files: own };
  const files = existsSync(first) && statSync(first).isDirectory() ? migrationFiles(resolve(first)) : [];
  if (!files.length) throw new Error(`"${first}" is neither the number of a migration nor a folder of migrations nor the data folder of a Postgres server`);
  return { files: [...files, ...own] };
}

/** The last migration main has: without a word about it, everything this folder has on top of that is what is looked at. */
function lastOnMain() {
  for (const branch of ['origin/main', 'main']) {
    try {
      const list = execFileSync('git', ['-C', root, 'ls-tree', '--name-only', branch, 'supabase/migrations/'], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] });
      return basename(list.trim().split('\n').sort().at(-1)).slice(0, 4);
    } catch { /* there is no such branch here */ }
  }
  throw new Error('No main branch here to compare with: say which migration was the last one before, as in `npm run test:golden -- 0321`');
}

/** Noon of the next Tuesday that is a whole day away: whatever the migrations wrote is past by then. */
function moment() {
  const d = new Date(Date.now() + 86_400_000);
  if (d.getUTCHours() >= 12) d.setUTCDate(d.getUTCDate() + 1);
  d.setUTCHours(12, 0, 0, 0);
  while (d.getUTCDay() !== 2) d.setUTCDate(d.getUTCDate() + 1);
  return d / 1000;
}

const start = Date.now(), since = (t) => `${secs(Date.now() - t)} s`;
const servers = [];

/** A server with the world in its database `gm_world`. */
async function worldOf({ folder, files }, T0) {
  const server = await Server.start({ name: `${NAME}${servers.length || ''}`, port: PORT + servers.length, folder, files, log: console.log });
  servers.push(server);
  await server.copy('postgres', 'gm_world');
  const s = await Side.open(server, 'gm_world');
  const { H, refused } = await build(s, T0);
  await s.close();
  await server.tidy('gm_world');
  console.log(`The world is made with ${folder ?? files.at(-1).name}: ${Object.values(H).filter((h) => h?.uid).length} heroes, ${refused.length} of its steps refused (${since(start)})`);
  for (const r of refused) console.log(`  refused: ${r}`);
  return { server, H };
}

/** One of the two games: the world with what comes on top of it. */
async function gameOf({ server, H }, db, files, T0) {
  const t = Date.now();
  await server.copy('gm_world', db);
  await server.run(db, files, T0);
  if (opt.dice) await server.query(db, `create or replace function public.rnd() returns double precision language sql parallel restricted as 'select ${Number(opt.dice)}::float8'`);
  console.log(`${db === 'gm_before' ? 'Before' : 'After '}: ${files.length ? `${files.map((f) => f.name).join(', ')} (${since(t)})` : 'as the world was made'}`);
  return { server, H, db };
}

const FUNCTIONS = `select p.proname fn, md5(string_agg(concat_ws('|', pg_get_function_identity_arguments(p.oid), pg_get_function_result(p.oid), p.prosrc, p.prosecdef, p.provolatile, p.proconfig), '#' order by p.oid::regprocedure::text)) h
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind in ('f', 'p') and p.prorettype <> 'trigger'::regtype group by 1`;
/** Which functions are other ones after than before. */
async function changedFunctions(A, B) {
  const [a, b] = (await Promise.all([A.sql(FUNCTIONS), B.sql(FUNCTIONS)])).map((rows) => new Map(rows.map((r) => [r.fn, r.h])));
  return { changed: [...b.keys()].filter((f) => a.has(f) && a.get(f) !== b.get(f)).sort(), fresh: [...b.keys()].filter((f) => !a.has(f)).sort(), gone: [...a.keys()].filter((f) => !b.has(f)).sort(), all: b.size };
}

async function main() {
  const before = sideOf(given[0] ?? lastOnMain()), after = sideOf(given[1] ?? migrationsDir);
  const only = opt.only?.split(',').filter(Boolean), scenarios = SCENARIOS.filter((s) => !only || only.some((o) => s.name.startsWith(o)));
  if (!scenarios.length) throw new Error(`No scenario is called ${opt.only}. There are: ${SCENARIOS.map((s) => s.name).join(', ')}`);
  const rules = (await import(pathToFileURL(resolve(opt.allow)))).default;
  const T0 = opt.at ? Date.parse(opt.at) / 1000 : moment();
  console.log(`The clock stands at ${new Date(T0 * 1000).toUTCString()}`);

  // The heroes are there before the change comes, as on the live server: the world is made where both sides are still the same.
  let same = 0;
  while (same < before.files.length && before.files[same].md5 === after.files[same]?.md5) same++;
  const first = await worldOf({ ...before, files: before.files.slice(0, same) }, T0);
  const second = before.folder === after.folder ? first : await worldOf({ ...after, files: after.files.slice(0, same) }, T0);
  const games = [await gameOf(first, 'gm_before', before.files.slice(same), T0), await gameOf(second, 'gm_after', after.files.slice(same), T0)];

  const cmp = new Compare([first.H, second.H]), log = { played: new Set(), took: new Map(), refused: opt.refused };
  const [A, B] = await Promise.all(games.map((g) => Side.open(g.server, g.db)));
  const functions = await changedFunctions(A, B);
  await cmp.tables(A, B, 'the change itself', { all: true });
  await Promise.all([A.close(), B.close()]);
  console.log(`Functions: ${functions.changed.length} changed, ${functions.fresh.length} new, ${functions.gone.length} gone. Rows changed by it: ${cmp.found.length} differences\n`);

  const t = Date.now();
  const parts = scenarios.map(() => cmp.part()), queue = [...scenarios.entries()];
  await Promise.all(Array.from({ length: Number(opt.jobs) }, async (_, n) => {
    for (let next; (next = queue.shift()); ) await play(next[1], games, T0, parts[next[0]], log, n + 1);
  }));
  for (const p of parts) cmp.add(p);
  const calls = [...log.took.values()].reduce((n, e) => n + e.n, 0);
  console.log(`\n${calls} calls of players on each side in ${since(t)}, ${log.played.size} of ${functions.all} functions ran\n`);

  if (opt.times) {
    console.log('Where the time went (ms per call, before → after):');
    for (const [fn, { n, a, b }] of [...log.took].sort((x, y) => y[1].a - x[1].a).slice(0, 30)) console.log(`  ${fn.padEnd(28)} ${String(n).padStart(5)} x ${(a / n).toFixed(1).padStart(7)} → ${(b / n).toFixed(1).padStart(7)}`);
    console.log();
  }
  const [rest, used] = cmp.sort(rules);
  if (cmp.notes.length) console.log(`Notes:\n${cmp.notes.map((n) => `  ${n}`).join('\n')}\n`);
  for (const { rule, n } of used) if (n) console.log(`Allowed: ${String(n).padStart(5)} x ${rule.why}`);
  for (const { rule, n } of used) if (!n && !only) console.log(`This rule of ${basename(opt.allow)} was not needed: ${rule.why}`);
  const unseen = [...functions.changed, ...functions.fresh].filter((f) => !log.played.has(f));
  if (unseen.length && !only) console.log(`\n${unseen.length} functions that are changed or new did not run in any scenario (small SQL functions may have been built into others): ${unseen.join(', ')}`);
  if (rest.length) show(rest, Number(opt.most));
  else console.log(`\nNo ${used.some((u) => u.n) ? 'other ' : ''}differences.`);
  console.log(`\n${since(start)} in all`);
  return rest.length ? 1 : 0;
}

if (opt.help) console.log(readFileSync(join(here, 'README.md'), 'utf8'));
else if (opt.list) for (const s of SCENARIOS) console.log(`${s.name.padEnd(16)} ${s.what}`);
else {
  const stop = async () => { for (const s of servers) await s.stop().catch(() => {}); };
  for (const signal of ['SIGINT', 'SIGTERM']) process.on(signal, () => stop().then(() => process.exit(2)));
  try {
    process.exitCode = await main();
  } catch (e) {
    console.error(`\nThe comparison could not be made: ${e.message}`);
    if (process.env.DEBUG) console.error(e.stack);
    process.exitCode = 2;
  } finally {
    await stop();
  }
}
