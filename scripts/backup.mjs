#!/usr/bin/env node
// A backup of the game's database, made on your own computer: heroes, items, guilds, accounts (schemas public and auth).
//
//   node scripts/backup.mjs           the live database
//   node scripts/backup.mjs --test    the test database
//
// Needs Docker (it runs pg_dump of the image postgres:17), or pg_dump and psql 17 installed here. It asks for the
// database password each time and keeps it nowhere: not in a file, not in the command line, not in the shell's history.
// The first time it also asks for the host of the "Session pooler" (Supabase: Connect -> Session pooler, it looks like
// aws-0-eu-central-1.pooler.supabase.com) and remembers only that.
//
// The files: ThornvaleBackups in your home folder, tv-20261224-1830.dump; the newest 14 stay. They hold e-mail addresses
// and password hashes of the players: never put one into the repository, a chat or a shared folder.
// How to put one back: scripts/restore.mjs, and docs/RELEASES.md, "Backups".
// (The TV_* settings in scripts/lib/pgtools.mjs are only for trying it on a local database.)
import { spawn, spawnSync } from 'node:child_process';
import { chmodSync, closeSync, createWriteStream, existsSync, openSync, readSync, readdirSync, renameSync, rmSync, statSync } from 'node:fs';
import { join } from 'node:path';
import { pipeline } from 'node:stream/promises';
import { database, PROJECTS, stop } from './lib/pgtools.mjs';

const KEEP = 14;
const which = process.argv.includes('--test') ? 'test' : 'live';
const { dir, env, to, cmd } = await database({ name: which, ref: PROJECTS[which], program: 'pg_dump' });

const d = new Date(), two = (n) => String(n).padStart(2, '0');
const name = `tv-${which === 'test' ? 'test-' : ''}${d.getFullYear()}${two(d.getMonth() + 1)}${two(d.getDate())}-${two(d.getHours())}${two(d.getMinutes())}.dump`;
const file = join(dir, name), part = `${file}.part`;

console.log(`Saving the ${which} database...`);
const [q, qArgs] = cmd('psql', [...to, '-XAtc', 'select count(*) from public.characters']);
const count = spawnSync(q, qArgs, { env, encoding: 'utf8' });
if (count.status !== 0) stop(`The database did not let us in:\n${count.stderr.trim()}`);

const [p, pArgs] = cmd('pg_dump', [...to, '-Fc', '-n', 'public', '-n', 'auth']);
const dump = spawn(p, pArgs, { env, stdio: ['ignore', 'pipe', 'inherit'] });
const done = new Promise((resolve) => { dump.on('close', resolve); dump.on('error', () => resolve(-1)); });
try {
  await pipeline(dump.stdout, createWriteStream(part, { mode: 0o600 }));
} catch (e) { dump.kill(); rmSync(part, { force: true }); stop(`The file could not be written: ${e.message}`); }
const code = await done;
// a dump that broke off is no backup: it must have ended well, and it must be readable
let head = '';
if (existsSync(part)) { const f = openSync(part, 'r'), b = Buffer.alloc(5); readSync(f, b, 0, 5, 0); closeSync(f); head = b.toString('latin1'); }
if (code !== 0 || head !== 'PGDMP') { rmSync(part, { force: true }); stop('NO BACKUP WAS MADE. The lines above say why.'); }
renameSync(part, file);
try { chmodSync(file, 0o600); } catch { /* Windows has no such rights */ }

const mine = new RegExp(`^tv-${which === 'test' ? 'test-' : ''}\\d{8}-\\d{4}\\.dump$`);
const all = readdirSync(dir).filter((f) => mine.test(f)).sort();
for (const f of all.slice(0, -KEEP)) rmSync(join(dir, f));
console.log(`\nDone: ${file}\n${Number(count.stdout).toLocaleString('en')} heroes, ${(statSync(file).size / 1048576).toFixed(1)} MB. ${Math.min(all.length, KEEP)} backups are kept (the newest ${KEEP}).`);
