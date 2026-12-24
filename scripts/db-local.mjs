#!/usr/bin/env node
// The whole backend on your own machine: Supabase's local stack (database, accounts, API, Realtime) with every migration.
//
//   npm run db:local            start it, apply the migrations it does not have yet, write .env.local if there is none
//   npx supabase stop           stop it; heroes and progress stay for next time
//   npx supabase stop --no-backup   stop it and forget everything (needed after a migration was edited)
//
// Needs Docker. The first start downloads the images and applies every migration: some minutes. `npx supabase start` alone
// gives an empty database (see "migrations" in supabase/config.jsonc for the reason).
// SUPABASE_CLI=path uses a CLI you have instead of npx; SUPABASE_WORKDIR=folder one with another supabase/config.jsonc.
import { spawnSync } from 'node:child_process';
import { existsSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { applyMigrations, CLOSED_BY_DEFAULT, once, root } from './lib/migrate.mjs';

// Parts the game does not use.
const WITHOUT = 'studio,imgproxy,storage-api,edge-runtime,logflare,vector,supavisor,postgres-meta';
const cli = process.env.SUPABASE_CLI ? [process.env.SUPABASE_CLI] : ['npx', '-y', 'supabase'];
const where = ['--workdir', process.env.SUPABASE_WORKDIR || root];
const supabase = (args, stdio) => spawnSync(cli[0], [...cli.slice(1), ...args, ...where], { encoding: 'utf8', stdio });
const fail = (text) => { console.error(text); process.exit(1); };

// `start` prints the keys as well; they are asked for below, where only the ones the browser needs are shown.
const up = supabase(['start', '-x', WITHOUT], ['ignore', 'ignore', 'inherit']);
if (up.error || up.status) fail(up.error?.message ?? 'The local stack did not start. Is Docker running?');
const status = supabase(['status', '-o', 'json'], ['ignore', 'pipe', 'ignore']);
let s;
try { s = JSON.parse(status.stdout.slice(status.stdout.indexOf('{'))); } catch { fail(`supabase status gave no answer: ${status.stdout}`); }
if (!['127.0.0.1', 'localhost'].includes(new URL(s.DB_URL).hostname)) fail(`${new URL(s.DB_URL).hostname} is not this machine.`);

try {
  await once(s.DB_URL, CLOSED_BY_DEFAULT);
  const m = await applyMigrations(s.DB_URL, { fresh: 'Forget this database with `npx supabase stop --no-backup` and run this again.', log: console.log });
  console.log(`Migrations: ${m.applied} applied in ${m.secs.toFixed(0)} s, ${m.already} already there.`);
} catch (e) {
  fail(e.message);
}

const env = `VITE_SUPABASE_URL=${s.API_URL}\nVITE_SUPABASE_ANON_KEY=${s.ANON_KEY ?? s.PUBLISHABLE_KEY}\n`;
const file = join(root, '.env.local');
if (existsSync(file)) console.log(`\n.env.local is left as it is. For the local backend it needs:\n${env}`);
else { writeFileSync(file, env); console.log('\nWrote .env.local for the local backend.'); }
console.log(`Ready: npm run dev, then http://localhost:5173\nDatabase: ${s.DB_URL}`);
