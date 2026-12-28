// A throwaway Postgres in Docker (Supabase's image), and the saved data folder of a migrated database that it starts from.
// Used by scripts/test-db.mjs and tests/golden. Never for a hosted database.
import { execFileSync, spawn, spawnSync } from 'node:child_process';
import { createReadStream, createWriteStream, existsSync, mkdirSync, readdirSync, readFileSync, renameSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { pipeline } from 'node:stream/promises';
import { constants, createGunzip, createGzip } from 'node:zlib';
import { CLOSED_BY_DEFAULT, connect, md5, once, root, sleep } from './migrate.mjs';

export const IMAGE = 'supabase/postgres:15.8.1.060';
const cacheDir = process.env.TEST_DB_CACHE === 'off' ? null : resolve(process.env.TEST_DB_CACHE || join(root, 'node_modules', '.cache', 'thornvale-test-db'));

// What a new database needs before the first migration to be like the hosted ones: GoTrue's own migrations have not run
// in this image, and these are the columns of theirs the game reads.
const SETUP = `alter table auth.users add column if not exists is_anonymous boolean not null default false,
  add column if not exists banned_until timestamptz, add column if not exists deleted_at timestamptz;`;

export const docker = (...a) => execFileSync('docker', a, { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] }).trim();
export const removeBox = (name) => spawnSync('docker', ['rm', '-f', '-v', name], { stdio: 'ignore' });
export const boxRuns = (name) => !!docker('ps', '-q', '-f', `name=^${name}$`);
export const boxUrl = (port, db = 'postgres', user = 'postgres') => `postgres://${user}:postgres@127.0.0.1:${port}/${db}`; // supabase_admin is the image's superuser

// A saved folder is good for a new database when everything in it is still the beginning of the list of migrations.
const base = md5([IMAGE, SETUP, CLOSED_BY_DEFAULT].join('\n')).slice(0, 8);

/** The saved database that has the most of these migrations ([{ name, md5 }] in order) and no other, or null. */
export function findSaved(files) {
  if (!cacheDir || !existsSync(cacheDir)) return null;
  return readdirSync(cacheDir).filter((f) => f.startsWith(`${base}-`) && f.endsWith('.json')).map((f) => {
    const list = JSON.parse(readFileSync(join(cacheDir, f), 'utf8'));
    return { tgz: join(cacheDir, f.replace(/json$/, 'tgz')), list };
  }).filter((s) => existsSync(s.tgz) && s.list.length && s.list.every((m, i) => m.name === files[i]?.name && m.md5 === files[i]?.md5))
    .sort((a, b) => b.list.length - a.list.length)[0] ?? null;
}

/** Keeps the data folder of a database that has these migrations. Says how that went; without a folder for them it does nothing. */
export async function saveBox(name, port, files, log = console.log) {
  if (!cacheDir) return;
  mkdirSync(cacheDir, { recursive: true });
  const t0 = Date.now();
  const list = JSON.stringify(files.map((f) => ({ name: f.name, md5: f.md5 })));
  const id = `${base}-${md5(list).slice(0, 12)}`;
  const part = join(cacheDir, `${id}.${process.pid}.part`);
  // Only a stopped server has a data folder that can be copied.
  docker('stop', '-t', '60', name);
  try {
    const cp = spawn('docker', ['cp', `${name}:/var/lib/postgresql/data`, '-'], { stdio: ['ignore', 'pipe', 'inherit'] });
    await Promise.all([ended(cp, 'docker cp'), pipeline(cp.stdout, createGzip({ level: constants.Z_BEST_SPEED }), createWriteStream(part))]);
    renameSync(part, join(cacheDir, `${id}.tgz`));
    writeFileSync(join(cacheDir, `${id}.json`), list);
    // Older ones only take up room: another branch may want one, so the last three stay (in CI, where they travel, one).
    const old = readdirSync(cacheDir).filter((f) => f.endsWith('.tgz')).map((f) => [f, statSync(join(cacheDir, f)).mtimeMs]).sort((a, b) => b[1] - a[1]).slice(process.env.CI ? 1 : 3);
    for (const [f] of old) for (const g of [f, f.replace(/tgz$/, 'json')]) rmSync(join(cacheDir, g), { force: true });
    log(`Saved the migrated database for next time (${Math.round(statSync(join(cacheDir, `${id}.tgz`)).size / 1e6)} MB, ${secs(Date.now() - t0)} s).`);
  } catch (e) {
    rmSync(part, { force: true });
    log(`Could not save the migrated database (${e.message}); the tests go on without it.`);
  }
  docker('start', name);
  await (await connect(boxUrl(port))).end();
}

const ended = (p, what) => new Promise((ok, no) => p.on('close', (code) => (code ? no(new Error(`${what} ended with ${code}`)) : ok())));
export const secs = (ms) => (ms / 1000).toFixed(ms < 10_000 ? 1 : 0);

/**
 * Starts a server. It begins with `saved` (from findSaved), or with `folder` (the data folder of a stopped server), or empty.
 * `box`: more options for `docker create`; `conf`: more settings of Postgres ('jit=off').
 */
export async function startBox({ name, port, saved = null, folder = null, box = [], conf = [] }) {
  removeBox(name);
  // A throwaway database needs no safety against power cuts, and nothing may run in the background while tests look at it.
  const settings = ['fsync=off', 'full_page_writes=off', 'synchronous_commit=off', 'cron.launch_active_jobs=off', ...conf];
  docker('create', '--name', name, '-e', 'POSTGRES_PASSWORD=postgres', '-p', `127.0.0.1:${port}:5432`, ...box, IMAGE,
    'postgres', '-D', '/etc/postgresql', ...settings.flatMap((s) => ['-c', s]));
  if (saved || folder) {
    const cp = spawn('docker', ['cp', '-', `${name}:/var/lib/postgresql/`], { stdio: ['pipe', 'ignore', 'inherit'] });
    // The archive has everything under data/. A server that was not stopped cleanly leaves its pid file behind.
    const tar = folder && spawn('tar', ['-c', '--numeric-owner', '--exclude=./postmaster.pid', '--transform=s,^[.],data,', '-C', folder, '.'], { stdio: ['ignore', 'pipe', 'inherit'] });
    await Promise.all([ended(cp, 'docker cp'), tar ? ended(tar, 'tar') : null, tar ? pipeline(tar.stdout, cp.stdin) : pipeline(createReadStream(saved.tgz), createGunzip(), cp.stdin)]);
  }
  docker('start', name);
  if (saved || folder) return (await connect(boxUrl(port))).end();
  // The image restarts Postgres once during first boot; wait until it stays up.
  await (await connect(boxUrl(port))).end();
  await sleep(4000);
  await (await connect(boxUrl(port))).end();
  await once(boxUrl(port, 'postgres', 'supabase_admin'), SETUP);
  await once(boxUrl(port), CLOSED_BY_DEFAULT);
}

/** Lets everybody into the migrated database again: a run that was cut off while it made a copy (copyDb) has left the door shut. */
export const openDoor = (port) => once(boxUrl(port, 'template1', 'supabase_admin'), 'alter database postgres allow_connections true');

/** `to` becomes a copy of the database `from`, made by the superuser's connection `admin` (to `template1`). */
export async function copyDb(admin, from, to) {
  await admin.query(`drop database if exists ${to} with (force)`);
  // pg_cron and pg_net hold connections to `postgres`, and a database with connections cannot be copied: shut the door, send
  // them out, copy, open it again. Without `owner postgres` the tests could not create their helper functions in the copy.
  await admin.query(`alter database ${from} allow_connections false`);
  try {
    for (let i = 0; ; i++) {
      await admin.query('select pg_terminate_backend(pid) from pg_stat_activity where datname = $1', [from]);
      try {
        await admin.query(`create database ${to} template ${from} owner postgres`);
        break;
      } catch (e) {
        if (i >= 20) throw e; // "is being accessed by other users": the one we sent out has not left yet
        await sleep(250);
      }
    }
  } finally {
    await admin.query(`alter database ${from} allow_connections true`);
  }
}
