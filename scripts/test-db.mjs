#!/usr/bin/env node
// Server tests without the UI: starts a throwaway Postgres (Supabase's image) in Docker, applies every
// migration in order, then runs the tests in tests/db with Node's built-in test runner.
//
//   npm run test:db                 fresh database, all tests
//   npm run test:db -- fight        only test files whose name contains "fight"
//   TEST_DB_URL=postgres://... npm run test:db   use a database you already migrated (no Docker)
//   KEEP_DB=1 npm run test:db       leave the container running afterwards (faster re-runs: the next
//                                   run reuses it and skips migrations that are already applied)
//
// Needs Docker (unless TEST_DB_URL is set) and Node 20+.
import { execFileSync, spawnSync } from 'node:child_process';
import { readdirSync, readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import pg from 'pg';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const IMAGE = 'supabase/postgres:15.8.1.060';
const NAME = 'thornvale-test-db';
const PORT = Number(process.env.TEST_DB_PORT ?? 54329);
const filter = process.argv[2] ?? '';

function docker(...args) {
  return execFileSync('docker', args, { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] }).trim();
}

async function connect(url, tries = 60) {
  for (let i = 0; ; i++) {
    const c = new pg.Client({ connectionString: url });
    try {
      await c.connect();
      await c.query('select 1');
      return c;
    } catch (e) {
      await c.end().catch(() => {});
      if (i >= tries) throw e;
      await new Promise((r) => setTimeout(r, 1000));
    }
  }
}

let url = process.env.TEST_DB_URL;
let started = false;
if (!url) {
  url = `postgres://postgres:postgres@127.0.0.1:${PORT}/postgres`;
  const running = docker('ps', '-q', '-f', `name=^${NAME}$`);
  if (!running) {
    spawnSync('docker', ['rm', '-f', NAME], { stdio: 'ignore' });
    console.log(`Starting ${IMAGE} on port ${PORT}...`);
    docker('run', '-d', '--name', NAME, '-e', 'POSTGRES_PASSWORD=postgres', '-p', `${PORT}:5432`, IMAGE);
    started = true;
  }
}

const db = await connect(url);
// The image restarts Postgres once during first boot; wait until it stays up.
if (started) {
  await db.end();
  await new Promise((r) => setTimeout(r, 4000));
}
const admin = started ? await connect(url) : db;

// v0.39.1: the hosted projects no longer open new tables, sequences and functions to players by themselves, but this
// image still does. Without this a forgotten "grant select" (0278, 0282) is only noticed on the real server.
if (started) {
  await admin.query(`alter default privileges for role postgres in schema public revoke select, insert, update, delete on tables from anon, authenticated, service_role;
    alter default privileges for role postgres in schema public revoke all on sequences from anon, authenticated, service_role;
    alter default privileges for role postgres in schema public revoke all on functions from anon, authenticated, service_role;`);
}

// Applied migrations are remembered so a kept database only gets the new ones.
await admin.query('create table if not exists public._test_migrations (name text primary key)');
const done = new Set((await admin.query('select name from public._test_migrations')).rows.map((r) => r.name));
const dir = join(root, 'supabase', 'migrations');
const files = readdirSync(dir).filter((f) => f.endsWith('.sql')).sort();
let applied = 0;
for (const f of files) {
  if (done.has(f)) continue;
  // Each file gets its own connection, like a fresh SQL Editor tab on the live database: some
  // migrations make pg_temp helpers that would clash with the next file's.
  const c = await connect(url, 5);
  try {
    await c.query('begin');
    await c.query(readFileSync(join(dir, f), 'utf8'));
    await c.query('insert into public._test_migrations values ($1)', [f]);
    await c.query('commit');
    applied++;
  } catch (e) {
    await c.query('rollback').catch(() => {});
    console.error(`Migration ${f} failed: ${e.message}`);
    process.exit(1);
  } finally {
    await c.end();
  }
}
console.log(`Migrations: ${applied} applied, ${files.length - applied} already there.`);
await admin.end();

const testDir = join(root, 'tests', 'db');
const tests = readdirSync(testDir)
  .filter((f) => f.endsWith('.test.mjs') && f.includes(filter))
  .map((f) => join(testDir, f));
const run = spawnSync(process.execPath, ['--test', '--test-reporter=spec', '--test-concurrency=1', ...tests], {
  stdio: 'inherit',
  env: { ...process.env, TEST_DB_URL: url },
});

if (!process.env.TEST_DB_URL && !process.env.KEEP_DB) spawnSync('docker', ['rm', '-f', NAME], { stdio: 'ignore' });
process.exit(run.status ?? 1);
