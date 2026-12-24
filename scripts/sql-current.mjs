#!/usr/bin/env node
// Writes supabase/current/: the source of every function and the shape of every table as the migrations leave them.
//
//   npm run sql:current         on a fresh test database (Docker); run it whenever you add or change a migration
//   TEST_DB_URL=... npm run sql:current     from a database that has every migration already
//
// Functions are changed by patches in many migrations, so their present text stands nowhere else. These files are for
// reading, searching and for seeing in a pull request what a migration really changes; nothing ever runs them.
// Each function and table has its own file, so two pull requests only meet when they change the same one. Then take
// either side and run this again.
import { execFileSync, spawnSync } from 'node:child_process';
import { existsSync, mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join, relative, sep } from 'node:path';
import { currentSql } from './lib/current-sql.mjs';
import { connect, root } from './lib/migrate.mjs';

const dir = join(root, 'supabase', 'current');
const name = process.env.TEST_DB_NAME || 'thornvale-test-db';
let url = process.env.TEST_DB_URL, ours = false;
if (!url) {
  ours = !execFileSync('docker', ['ps', '-q', '-f', `name=^${name}$`], { encoding: 'utf8' }).trim() && !process.env.KEEP_DB;
  const made = spawnSync(process.execPath, [join(root, 'scripts', 'test-db.mjs'), '--prepare'], { stdio: 'inherit' });
  if (made.status) process.exit(1);
  url = `postgres://postgres:postgres@127.0.0.1:${process.env.TEST_DB_PORT || 54329}/postgres`;
}
const db = await connect(url, 5);
const files = await currentSql(async (q) => (await db.query(q)).rows);
await db.end();
if (ours) spawnSync('docker', ['rm', '-f', '-v', name], { stdio: 'ignore' });

const old = existsSync(dir) ? readdirSync(dir, { recursive: true, withFileTypes: true }).filter((f) => f.isFile() && f.name.endsWith('.sql')).map((f) => relative(dir, join(f.parentPath, f.name)).split(sep).join('/')) : [];
let written = 0, gone = 0;
for (const f of old) if (!files.has(f)) { rmSync(join(dir, f)); gone++; }
for (const [path, text] of files) {
  const to = join(dir, path);
  if (existsSync(to) && readFileSync(to, 'utf8') === text) continue;
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, text);
  written++;
}
console.log(`supabase/current: ${files.size} files, ${written} written, ${gone} removed.`);
