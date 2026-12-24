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
import { execFileSync, spawn, spawnSync } from 'node:child_process';
import { appendFileSync, createReadStream, createWriteStream, existsSync, mkdirSync, readdirSync, readFileSync, renameSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { availableParallelism } from 'node:os';
import { join, resolve } from 'node:path';
import { pipeline } from 'node:stream/promises';
import { constants, createGunzip, createGzip } from 'node:zlib';
import { applyMigrations, CLOSED_BY_DEFAULT, connect, md5, migrationFiles, once, root, sleep } from './lib/migrate.mjs';

const IMAGE = 'supabase/postgres:15.8.1.060';
const NAME = process.env.TEST_DB_NAME || 'thornvale-test-db';
const PORT = Number(process.env.TEST_DB_PORT || 54329);
const TIMES = join(root, 'tests', 'db', 'times.json');
const FILE_LIMIT = 15 * 60_000; // a test file that takes longer hangs
const args = process.argv.slice(2);
const prepare = args.includes('--prepare');
const filters = args.filter((a) => !a.startsWith('--'));
const own = !process.env.TEST_DB_URL; // our own container, or a database somebody else looks after
const keep = !!process.env.KEEP_DB || prepare;
const cacheDir = process.env.TEST_DB_CACHE === 'off' ? null : resolve(process.env.TEST_DB_CACHE || join(root, 'node_modules', '.cache', 'thornvale-test-db'));
const url = process.env.TEST_DB_URL ?? `postgres://postgres:postgres@127.0.0.1:${PORT}/postgres`;
const superUrl = `postgres://supabase_admin:postgres@127.0.0.1:${PORT}/`; // the image's superuser

// What a new database needs before the first migration to be like the hosted ones: GoTrue's own migrations have not run
// in this image, and these are the columns of theirs the game reads.
const SETUP = `alter table auth.users add column if not exists is_anonymous boolean not null default false,
  add column if not exists banned_until timestamptz, add column if not exists deleted_at timestamptz;`;

const docker = (...a) => execFileSync('docker', a, { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] }).trim();
const secs = (ms) => (ms / 1000).toFixed(ms < 10_000 ? 1 : 0);
const removeContainer = () => spawnSync('docker', ['rm', '-f', '-v', NAME], { stdio: 'ignore' });

// ---------------------------------------------------------------- the saved data folder

// A saved folder is good for a new database when everything in it is still the beginning of today's list.
const base = md5([IMAGE, SETUP, CLOSED_BY_DEFAULT].join('\n')).slice(0, 8);
const files = migrationFiles();

function findSaved() {
  if (!cacheDir || !existsSync(cacheDir)) return null;
  return readdirSync(cacheDir).filter((f) => f.startsWith(`${base}-`) && f.endsWith('.json')).map((f) => {
    const list = JSON.parse(readFileSync(join(cacheDir, f), 'utf8'));
    return { tgz: join(cacheDir, f.replace(/json$/, 'tgz')), list };
  }).filter((s) => existsSync(s.tgz) && s.list.length && s.list.every((m, i) => m.name === files[i]?.name && m.md5 === files[i]?.md5))
    .sort((a, b) => b.list.length - a.list.length)[0] ?? null;
}

async function save() {
  mkdirSync(cacheDir, { recursive: true });
  const t0 = Date.now();
  const id = `${base}-${md5(JSON.stringify(files)).slice(0, 12)}`;
  const part = join(cacheDir, `${id}.${process.pid}.part`);
  // Only a stopped server has a data folder that can be copied.
  docker('stop', '-t', '60', NAME);
  try {
    const cp = spawn('docker', ['cp', `${NAME}:/var/lib/postgresql/data`, '-'], { stdio: ['ignore', 'pipe', 'inherit'] });
    const ended = new Promise((ok, no) => cp.on('close', (code) => (code ? no(new Error(`docker cp ended with ${code}`)) : ok())));
    await Promise.all([ended, pipeline(cp.stdout, createGzip({ level: constants.Z_BEST_SPEED }), createWriteStream(part))]);
    renameSync(part, join(cacheDir, `${id}.tgz`));
    writeFileSync(join(cacheDir, `${id}.json`), JSON.stringify(files));
    // Older ones only take up room: another branch may want one, so the last three stay (in CI, where they travel, one).
    const old = readdirSync(cacheDir).filter((f) => f.endsWith('.tgz')).map((f) => [f, statSync(join(cacheDir, f)).mtimeMs]).sort((a, b) => b[1] - a[1]).slice(process.env.CI ? 1 : 3);
    for (const [f] of old) for (const g of [f, f.replace(/tgz$/, 'json')]) rmSync(join(cacheDir, g), { force: true });
    console.log(`Saved the migrated database for next time (${Math.round(statSync(join(cacheDir, `${id}.tgz`)).size / 1e6)} MB, ${secs(Date.now() - t0)} s).`);
  } catch (e) {
    rmSync(part, { force: true });
    console.log(`Could not save the migrated database (${e.message}); the tests go on without it.`);
  }
  docker('start', NAME);
  await (await connect(url)).end();
}

async function start(saved) {
  removeContainer();
  console.log(`Starting ${IMAGE} on port ${PORT}${saved ? `, from a saved database at ${saved.list.at(-1).name}` : ''}...`);
  // A throwaway database needs no safety against power cuts, and nothing may run in the background while tests look at it.
  docker('create', '--name', NAME, '-e', 'POSTGRES_PASSWORD=postgres', '-p', `127.0.0.1:${PORT}:5432`, IMAGE,
    'postgres', '-D', '/etc/postgresql', '-c', 'fsync=off', '-c', 'full_page_writes=off', '-c', 'synchronous_commit=off', '-c', 'cron.launch_active_jobs=off');
  if (saved) {
    const cp = spawn('docker', ['cp', '-', `${NAME}:/var/lib/postgresql/`], { stdio: ['pipe', 'ignore', 'inherit'] });
    const ended = new Promise((ok, no) => cp.on('close', (code) => (code ? no(new Error(`docker cp ended with ${code}`)) : ok())));
    await Promise.all([ended, pipeline(createReadStream(saved.tgz), createGunzip(), cp.stdin)]);
  }
  docker('start', NAME);
  if (saved) return (await connect(url)).end();
  // The image restarts Postgres once during first boot; wait until it stays up.
  await (await connect(url)).end();
  await sleep(4000);
  await (await connect(url)).end();
  await once(`${superUrl}postgres`, SETUP);
  await once(url, CLOSED_BY_DEFAULT);
}

// ---------------------------------------------------------------- one copy of the database for each worker

// The migrated database is `postgres` (pg_cron can only live there). pg_cron and pg_net hold connections to it, and a
// database with connections cannot be copied: shut the door, send them out, copy, open it again. Without `owner postgres`
// the tests could not create their helper functions in the copy.
async function copies(n) {
  const admin = await connect(`${superUrl}template1`, 5);
  try {
    await admin.query(`update pg_database set datistemplate = false where datname = 'tv_template'`);
    await admin.query('drop database if exists tv_template with (force)');
    await admin.query('alter database postgres allow_connections false');
    try {
      for (let i = 0; ; i++) {
        await admin.query(`select pg_terminate_backend(pid) from pg_stat_activity where datname = 'postgres'`);
        try {
          await admin.query('create database tv_template template postgres owner postgres');
          break;
        } catch (e) {
          if (i >= 20) throw e; // "is being accessed by other users": the one we sent out has not left yet
          await sleep(250);
        }
      }
    } finally {
      await admin.query('alter database postgres allow_connections true');
    }
    await admin.query('alter database tv_template with allow_connections false'); // no background worker may hold it either
    for (let i = 1; i <= n; i++) {
      await admin.query(`drop database if exists tv_t${i} with (force)`);
      await admin.query(`create database tv_t${i} template tv_template owner postgres`);
    }
  } finally {
    await admin.end();
  }
  return Array.from({ length: n }, (_, i) => `postgres://postgres:postgres@127.0.0.1:${PORT}/tv_t${i + 1}`);
}

async function dropCopies(n) {
  const admin = await connect(`${superUrl}template1`, 5);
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
    const p = spawn(process.execPath, ['--test', '--test-reporter=spec', join(root, 'tests', 'db', f)], { cwd: root, env: { ...process.env, TEST_DB_URL: dbUrl } });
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
  if (own && !keep) removeContainer();
}
for (const s of ['SIGINT', 'SIGTERM']) process.on(s, () => { cleanUp(); process.exit(130); });

let status = 1;
try {
  const list = prepare ? [] : pick();
  if (!prepare && !list.length) throw new Error(`No test file has ${filters.join(' or ')} in its name.`);
  let fresh = false;
  if (own && !docker('ps', '-q', '-f', `name=^${NAME}$`)) {
    await start(findSaved());
    fresh = true;
  }
  const m = await applyMigrations(url, {
    onlyHere: own,
    fresh: own ? `Take a fresh database: docker rm -f -v ${NAME}, then run this again.` : undefined,
    log: console.log,
  });
  console.log(`Migrations: ${m.applied} applied in ${m.secs.toFixed(0)} s, ${m.already} already there.`);
  if (own && cacheDir && fresh && m.applied && (prepare || m.secs > 30)) await save();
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
  console.error(e.message);
} finally {
  cleanUp();
}
process.exit(status);
