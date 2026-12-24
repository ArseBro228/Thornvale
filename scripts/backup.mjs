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
// How to put one back: docs/RELEASES.md, "Backups".
// (The TV_* settings below are only for trying the script on a local database.)
import { spawn, spawnSync } from 'node:child_process';
import { chmodSync, closeSync, createWriteStream, existsSync, mkdirSync, openSync, readFileSync, readSync, readdirSync, renameSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { join } from 'node:path';
import { createInterface } from 'node:readline';
import { pipeline } from 'node:stream/promises';

const PROJECTS = { live: 'xziudquvqhtipdupznku', test: 'lbtgkxpsjhgdwwnicthx' };   // public anyway: they are in the site's address of the server
const IMAGE = 'postgres:17', KEEP = 14;
const which = process.argv.includes('--test') ? 'test' : 'live';
const dir = process.env.TV_BACKUP_DIR ?? join(homedir(), 'ThornvaleBackups');
const remembered = join(dir, 'host.json');

const stop = (text) => { console.error(`\n${text}`); process.exit(1); };

function ask(question, { hidden = false } = {}) {
  return new Promise((resolve) => {
    const rl = createInterface({ input: process.stdin, output: process.stdout, terminal: process.stdin.isTTY });
    if (hidden && process.stdin.isTTY) rl._writeToOutput = (s) => { if (s.includes(question)) process.stdout.write(question); };   // nothing of what is typed
    rl.question(question, (answer) => { rl.close(); if (hidden) process.stdout.write('\n'); resolve(answer.trim()); });
  });
}

/** Docker, or the programs of this computer when they are new enough. */
function tool() {
  if (spawnSync('docker', ['info'], { stdio: 'ignore' }).status === 0) return 'docker';
  const v = Number(/(\d+)\./.exec(spawnSync('pg_dump', ['--version'], { encoding: 'utf8' }).stdout ?? '')?.[1] ?? 0);
  const min = Number(process.env.TV_PG_MIN ?? 17);
  if (v >= min && spawnSync('psql', ['--version'], { stdio: 'ignore' }).status === 0) return 'local';
  return stop(`Start Docker Desktop first, or install the PostgreSQL ${min} programs (pg_dump, psql)${v ? `: the pg_dump here is version ${v}, too old` : ''}.`);
}

const how = tool();
mkdirSync(dir, { recursive: true, mode: 0o700 });
const hosts = existsSync(remembered) ? JSON.parse(readFileSync(remembered, 'utf8')) : {};
let host = process.env.TV_BACKUP_HOST ?? hosts[which];
if (!host) {
  // a whole address may be pasted: only the name of the host is taken from it
  host = /([a-z0-9.-]+\.[a-z]{2,})/i.exec((await ask(`Host of the session pooler of the ${which} database: `)).replace(/^.*@/, ''))?.[1];
  if (!host) stop('That is not a host. Supabase: Connect -> Session pooler.');
  writeFileSync(remembered, JSON.stringify({ ...hosts, [which]: host }, null, 2), { mode: 0o600 });
}
const password = await ask(`Password of the ${which} database (it is not shown and not kept): `, { hidden: true });
if (!password) stop('No password, no backup.');

const env = { ...process.env, PGPASSWORD: password, PGSSLMODE: process.env.PGSSLMODE ?? 'require', PGCONNECT_TIMEOUT: '20' };
const to = ['-h', host, '-p', process.env.TV_BACKUP_PORT ?? '5432', '-U', process.env.TV_BACKUP_USER ?? `postgres.${PROJECTS[which]}`, '-d', process.env.TV_BACKUP_DB ?? 'postgres'];
/** The password travels in the environment: "-e NAME" without a value hands it on without writing it anywhere. */
const cmd = (program, args) => how === 'local' ? [program, args]
  : ['docker', ['run', '--rm', '-i', '-e', 'PGPASSWORD', '-e', 'PGSSLMODE', '-e', 'PGCONNECT_TIMEOUT', ...(process.env.TV_BACKUP_DOCKER_ARGS?.split(' ') ?? []), IMAGE, program, ...args]];

const d = new Date(), two = (n) => String(n).padStart(2, '0');
const name = `tv-${which === 'test' ? 'test-' : ''}${d.getFullYear()}${two(d.getMonth() + 1)}${two(d.getDate())}-${two(d.getHours())}${two(d.getMinutes())}.dump`;
const file = join(dir, name), part = `${file}.part`;

if (how === 'docker' && spawnSync('docker', ['image', 'inspect', IMAGE], { stdio: 'ignore' }).status !== 0) {
  console.log(`Docker fetches ${IMAGE}, only this once...`);
  if (spawnSync('docker', ['pull', '-q', IMAGE], { stdio: 'inherit' }).status !== 0) stop('Docker could not fetch the image. Is the internet there?');
}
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
