#!/usr/bin/env node
// Server tests without the UI: starts a throwaway Postgres (Supabase's image) in Docker, applies every
// migration in order, then runs the tests in tests/db with Node's built-in test runner, several files at a time:
// every worker has its own copy of the migrated database.
//
//   npm run test:db                 fresh database, all tests
//   npm run test:db -- fight        only test files whose name contains "fight" (several words: any of them)
//   npm run test:db -- --prepare    only make the migrated database and leave it running
//   npm run test:db -- --times      all tests, and save how long each file takes (tests/db/times.json)
//   KEEP_DB=1 npm run test:db       leave the database running, so the next run only applies new migrations
//   TEST_DB_AT=2027-01-02T23:30Z npm run test:db -- weather   as if it were then: does a test need a certain hour or day?
//   TEST_DB_URL=postgres://... npm run test:db   use a database you already have (no Docker, one file at a time)
//
// Settings (environment):
//   SHARDS=3               files at a time (default: processors - 1, at most 6)
//   CI_SHARD=1/2           only the first of two equal slices of the files, for two machines in CI
//   TEST_DB_PORT=54329     port on this machine
//   TEST_DB_NAME=...       name of the container (default thornvale-test-db)
//   TEST_DB_CACHE=folder   where the migrated data folder is kept (default node_modules/.cache/thornvale-test-db; "off" = nowhere)
//
// Applying every migration takes minutes, so the data folder of the migrated database is saved (about 90 MB) and the next
// fresh database starts from it, then gets the migrations that are newer. An edited migration makes the saved one useless.
// Needs Docker and the Node version in .node-version.
import { spawn } from 'node:child_process';
import { appendFileSync, existsSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { availableParallelism } from 'node:os';
import { join } from 'node:path';
import { Clock } from './lib/clock.mjs';
import { boxRuns, boxUrl, copyDb, findSaved, IMAGE, openDoor, removeBox, saveBox, secs, startBox } from './lib/dbbox.mjs';
import { applyMigrations, connect, migrationFiles, once, root } from './lib/migrate.mjs';

const NAME = process.env.TEST_DB_NAME || 'thornvale-test-db';
const PORT = Number(process.env.TEST_DB_PORT || 54329);
const TIMES = join(root, 'tests', 'db', 'times.json');
const FILE_LIMIT = 15 * 60_000; // a test file that takes longer hangs
const args = process.argv.slice(2);
const prepare = args.includes('--prepare');
const filters = args.filter((a) => !a.startsWith('--'));
const own = !process.env.TEST_DB_URL; // our own container, or a database somebody else looks after
const at = own ? process.env.TEST_DB_AT : null;
const shift = at ? Date.parse(at) - Date.now() : 0;
const clock = at ? new Clock() : null;
const keep = (!!process.env.KEEP_DB || prepare) && !at;
const url = process.env.TEST_DB_URL ?? boxUrl(PORT);

// Postgres counts its tables by itself, but only after a minute, and until then it may read whole tables where an index would do (one file
// took 236 s instead of 4). The empty ones are left alone: of a table counted as empty it expects no rows, and the tests fill those.
const COUNT = `do $$ declare t regclass; filled boolean; begin
  for t in select oid from pg_class where relkind = 'r' and relnamespace = 'public'::regnamespace loop
    execute format('select exists (select 1 from %s)', t) into filled;
    if filled then execute format('analyze %s', t); end if;
  end loop; end $$`;

async function start() {
  const files = migrationFiles(), saved = findSaved(files);
  console.log(`Starting ${IMAGE} on port ${PORT}${saved ? `, from a saved database at ${saved.list.at(-1).name}` : ''}...`);
  clock?.moveBy(shift / 1000);
  await startBox({ name: NAME, port: PORT, saved, box: clock?.box });
}

// ---------------------------------------------------------------- one copy of the database for each worker

// On a busy machine the server may fall over when its background workers are sent out for the copy. It gets up by itself: then once more.
async function copies(n) {
  for (let left = 2; ; left--) {
    try {
      return await copyAll(n);
    } catch (e) {
      if (!left) throw e;
      console.log(`The copies did not come about (${e.message}). Once more.`);
      await openDoor(PORT);
    }
  }
}

// The migrated database is `postgres` (pg_cron can only live there).
async function copyAll(n) {
  const admin = await connect(boxUrl(PORT, 'template1', 'supabase_admin'), 5);
  try {
    await copyDb(admin, 'postgres', 'tv_template');
    await admin.query('alter database tv_template with allow_connections false'); // no background worker may hold it either
    for (let i = 1; i <= n; i++) {
      await admin.query(`drop database if exists tv_t${i} with (force)`);
      await admin.query(`create database tv_t${i} template tv_template owner postgres`);
    }
  } finally {
    await admin.end();
  }
  return Array.from({ length: n }, (_, i) => boxUrl(PORT, `tv_t${i + 1}`));
}

async function dropCopies(n) {
  const admin = await connect(boxUrl(PORT, 'template1', 'supabase_admin'), 5);
  for (const d of [...Array.from({ length: n }, (_, i) => `tv_t${i + 1}`), 'tv_template']) await admin.query(`drop database if exists ${d} with (force)`);
  await admin.end();
}

// ---------------------------------------------------------------- the tests

const times = existsSync(TIMES) ? JSON.parse(readFileSync(TIMES, 'utf8')) : {};
const time = (f) => times[f] ?? 2; // the file only names those that take 3 seconds and more

/** The files to run, slowest first, so that no long one is left alone at the end. */
function pick() {
  let list = readdirSync(join(root, 'tests', 'db')).filter((f) => f.endsWith('.test.mjs') && (!filters.length || filters.some((w) => f.includes(w))))
    .sort((a, b) => time(b) - time(a) || a.localeCompare(b));
  if (process.env.CI_SHARD) {
    const [k, n] = process.env.CI_SHARD.split('/').map(Number);
    if (!(k >= 1 && k <= n)) throw new Error(`CI_SHARD=${process.env.CI_SHARD}: write it like 1/2`);
    const slices = Array.from({ length: n }, () => ({ sum: 0, list: [] }));
    for (const f of list) {
      const s = slices.reduce((a, b) => (b.sum < a.sum ? b : a));
      s.sum += time(f);
      s.list.push(f);
    }
    list = slices[k - 1].list;
  }
  return list;
}

const running = new Set();
function runFile(f, dbUrl) {
  return new Promise((done) => {
    const t0 = Date.now();
    const out = [];
    const p = spawn(process.execPath, ['--test', '--test-reporter=spec', join(root, 'tests', 'db', f)], { cwd: root, env: { ...process.env, TEST_DB_URL: dbUrl, TEST_DB_SHIFT: shift } });
    running.add(p);
    let hung = false;
    const limit = setTimeout(() => { hung = true; p.kill('SIGKILL'); }, FILE_LIMIT);
    p.stdout.on('data', (d) => out.push(d));
    p.stderr.on('data', (d) => out.push(d));
    p.on('close', (code) => {
      clearTimeout(limit);
      running.delete(p);
      const text = Buffer.concat(out).toString() + (hung ? `\nStopped after ${FILE_LIMIT / 60_000} minutes.\n` : '');
      const n = (word) => Number(text.match(new RegExp(`^ℹ ${word} (\\d+)$`, 'm'))?.[1] ?? 0);
      done({ f, text, ok: code === 0, secs: (Date.now() - t0) / 1000, tests: n('tests'), pass: n('pass'), fail: n('fail') + n('cancelled'), skipped: n('skipped') + n('todo') });
    });
  });
}

async function runAll(list, urls) {
  const queue = [...list];
  const results = [];
  const t0 = Date.now();
  await Promise.all(urls.map(async (u) => {
    for (let f; (f = queue.shift()); ) {
      const r = await runFile(f, u);
      results.push(r);
      console.log(`${r.ok ? '✔' : '✖'} ${String(results.length).padStart(3)}/${list.length} ${f} (${r.pass}${r.fail ? ` passed, ${r.fail} failed` : ''}${r.skipped ? `, ${r.skipped} skipped` : ''}, ${r.secs.toFixed(1)} s)`);
      if (!r.ok) console.log(`\n${r.text}\n`);
    }
  }));
  return { results, ms: Date.now() - t0 };
}

function summary({ results, ms }, workers) {
  const sum = (k) => results.reduce((a, r) => a + r[k], 0);
  const bad = results.filter((r) => !r.ok);
  const lines = [
    `${bad.length ? 'FAILED' : 'All passed'}: ${results.length} files, ${sum('tests')} tests, ${sum('pass')} passed, ${sum('fail')} failed, ${sum('skipped')} skipped, ${secs(ms)} s with ${workers} at a time (${Math.round(sum('secs'))} s of tests)`,
    `Slowest: ${[...results].sort((a, b) => b.secs - a.secs).slice(0, 5).map((r) => `${r.f.replace('.test.mjs', '')} ${Math.round(r.secs)} s`).join(', ')}`,
  ];
  for (const r of bad) {
    // What the reporter repeats at the end is one line for each failed test, with the subtests under their file.
    const names = [...new Set([...r.text.matchAll(/^\s*✖ (.+?) \([\d.]+ms\)/gm)].map((m) => m[1]))].filter((n) => !n.endsWith('.test.mjs'));
    lines.push(`✖ ${r.f}: ${names.join('; ') || 'ended without a result, see above'}`);
  }
  console.log(`\n${lines.join('\n')}`);
  if (process.env.GITHUB_STEP_SUMMARY) appendFileSync(process.env.GITHUB_STEP_SUMMARY, `${lines.join('\n\n')}\n`);
  return bad.length;
}

// ---------------------------------------------------------------- main

let cleaning = false;
function cleanUp() {
  if (cleaning) return;
  cleaning = true;
  for (const p of running) p.kill('SIGKILL');
  if (own && !keep) removeBox(NAME);
  clock?.remove();
}
for (const s of ['SIGINT', 'SIGTERM']) process.on(s, () => { cleanUp(); process.exit(130); });

let status = 1;
try {
  const list = prepare ? [] : pick();
  if (!prepare && !list.length) throw new Error(`No test file has ${filters.join(' or ')} in its name.`);
  let fresh = false;
  if (own && (at || !boxRuns(NAME))) {
    await start();
    fresh = true;
  } else if (own) await openDoor(PORT);
  const m = await applyMigrations(url, {
    onlyHere: own,
    fresh: own ? `Take a fresh database: docker rm -f -v ${NAME}, then run this again.` : undefined,
    log: console.log,
  });
  console.log(`Migrations: ${m.applied} applied in ${m.secs.toFixed(0)} s, ${m.already} already there.`);
  if (own && fresh) await once(boxUrl(PORT, 'postgres', 'supabase_admin'), COUNT);
  if (own && fresh && m.applied && (prepare || m.secs > 30)) await saveBox(NAME, PORT, migrationFiles());
  if (prepare) {
    console.log(`Ready: ${url} (container ${NAME})`);
    status = 0;
  } else {
    const n = own ? Math.min(list.length, Math.max(1, Number(process.env.SHARDS) || Math.min(6, availableParallelism() - 1))) : 1;
    const run = await runAll(list, own ? await copies(n) : [url]);
    if (own && keep) await dropCopies(n);
    status = summary(run, n) ? 1 : 0;
    if (args.includes('--times') && !filters.length && !process.env.CI_SHARD) {
      const slow = run.results.filter((r) => r.secs >= 3).sort((a, b) => a.f.localeCompare(b.f)).map((r) => [r.f, Math.round(r.secs)]);
      writeFileSync(TIMES, `${JSON.stringify(Object.fromEntries(slow), null, 1)}\n`);
    }
  }
} catch (e) {
  console.error(e.message || e);
} finally {
  cleanUp();
}
process.exit(status);
