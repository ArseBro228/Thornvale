// Applying the migrations to a throwaway database: used by scripts/test-db.mjs and scripts/db-local.mjs.
// Never point it at a hosted database: those get their migrations through the SQL editor (docs/RELEASES.md).
import { createHash } from 'node:crypto';
import { readdirSync, readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import pg from 'pg';

export const root = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
export const migrationsDir = join(root, 'supabase', 'migrations');

export const md5 = (s) => createHash('md5').update(s).digest('hex');
export const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

/** Every migration in order: [{ name, md5, path }]. */
export function migrationFiles(dir = migrationsDir) {
  return readdirSync(dir).filter((f) => f.endsWith('.sql')).sort()
    .map((name) => ({ name, md5: md5(readFileSync(join(dir, name))), path: join(dir, name) }));
}

/** A connection, waiting up to `tries` seconds for the server to come up. */
export async function connect(url, tries = 60) {
  for (let i = 0; ; i++) {
    const c = new pg.Client({ connectionString: url });
    c.on('error', () => {}); // a server that goes down under an idle connection must not end the script
    try {
      await c.connect();
      await c.query('select 1');
      return c;
    } catch (e) {
      await c.end().catch(() => {});
      if (i >= tries) throw e;
      await sleep(1000);
    }
  }
}

/** Runs one text on its own connection and returns the result. */
export async function once(url, text, params = []) {
  const c = await connect(url, 5);
  try {
    return await c.query(text, params);
  } finally {
    await c.end();
  }
}

// v0.39.1: the hosted projects no longer open new tables, sequences and functions to players by themselves, but the
// local images still do. Without this a forgotten "grant select" (0278, 0282) is only noticed on the real server.
export const CLOSED_BY_DEFAULT = `
  alter default privileges for role postgres in schema public revoke select, insert, update, delete on tables from anon, authenticated, service_role;
  alter default privileges for role postgres in schema public revoke all on sequences from anon, authenticated, service_role;
  alter default privileges for role postgres in schema public revoke all on functions from anon, authenticated, service_role;`;
// What Postgres itself opens to everybody (PUBLIC may call any new function) is closed by migration 0307, here as on the hosted
// databases. Not before: the older migrations count on it, and 0307 writes down by name what was open until then.

/**
 * Applies every migration of `files` (all of this repository) the database does not have yet. What ran is remembered in public._test_migrations with the
 * md5 of its text, so an edited file is noticed instead of the old version being tested (QA-09).
 * Returns { applied, already, secs }. Throws with a readable message.
 */
export async function applyMigrations(url, { files = migrationFiles(), fresh = 'Start again with a fresh database.', onlyHere = true, log = () => {} } = {}) {
  await once(url, `create table if not exists public._test_migrations (name text primary key);
    alter table public._test_migrations add column if not exists md5 text`);
  const done = new Map((await once(url, 'select name, md5 from public._test_migrations')).rows.map((r) => [r.name, r.md5]));
  const edited = files.filter((f) => done.get(f.name) && done.get(f.name) !== f.md5).map((f) => f.name);
  if (edited.length) throw new Error(`Changed since this database got them: ${edited.join(', ')}. ${fresh}`);
  const gone = [...done.keys()].filter((n) => !files.some((f) => f.name === n));
  if (gone.length) {
    const say = `This database has migrations that are not in the folder: ${gone.join(', ')}.`;
    if (onlyHere) throw new Error(`${say} ${fresh}`);
    log(say);
  }
  const t0 = Date.now();
  let applied = 0;
  for (const f of files) {
    if (done.has(f.name)) continue;
    // Each file gets its own connection, like a fresh SQL Editor tab on the live database: some
    // migrations make pg_temp helpers that would clash with the next file's.
    const c = await connect(url, 5);
    try {
      await c.query('begin');
      await c.query(readFileSync(f.path, 'utf8'));
      await c.query('insert into public._test_migrations (name, md5) values ($1, $2)', [f.name, f.md5]);
      // The list a hosted database keeps (since 0307), written by scripts/release-bundle.mjs there.
      if ((await c.query(`select to_regclass('public.migration_log') is not null as ok`)).rows[0].ok) {
        await c.query('insert into public.migration_log (name, md5) values ($1, $2) on conflict (name) do update set md5 = excluded.md5', [f.name, f.md5]);
      }
      await c.query('commit');
      if (++applied % 50 === 0) log(`  ${f.name} (${applied} so far)`);
    } catch (e) {
      await c.query('rollback').catch(() => {});
      throw new Error(`Migration ${f.name} failed: ${e.message}${e.where ? `\n${e.where}` : ''}`);
    } finally {
      await c.end().catch(() => {});
    }
  }
  return { applied, already: files.length - applied, secs: (Date.now() - t0) / 1000 };
}
