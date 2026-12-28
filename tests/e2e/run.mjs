#!/usr/bin/env node
// Opens the real game in a browser: builds the client against the local backend, serves it and runs smoke.spec.cjs.
//
//   npm run db:local            once: the backend on this machine
//   npm run test:e2e            everything, on a PC screen and a phone
//   npm run test:e2e -- --project=pc -g fight    any option of `playwright test`
//   E2E_URL=http://...  npm run test:e2e         a site that is already served (local ones only)
//   E2E_DB=postgres://... npm run test:e2e       its database, if it is not the one of `npm run db:local`: some journeys begin with things
//                                                a new hero does not have yet
//
// Playwright is not a dependency of the game (its browsers are 500 MB). It is taken from PLAYWRIGHT=<folder of the package>,
// from node_modules, or from the packages installed globally:
//   npm install -g playwright && npx playwright install chromium
// Every run leaves a few guest heroes in the database, so it only runs against a backend on this machine.
import { execFileSync, spawnSync } from 'node:child_process';
import { existsSync, readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const root = join(here, '..', '..');
const fail = (text) => { console.error(text); process.exit(1); };
const local = (u) => ['127.0.0.1', 'localhost'].includes(new URL(u).hostname);

const npm = process.platform === 'win32' ? 'npm.cmd' : 'npm';
const places = [process.env.PLAYWRIGHT, join(root, 'node_modules', 'playwright'), join(execFileSync(npm, ['root', '-g'], { encoding: 'utf8', shell: process.platform === 'win32' }).trim(), 'playwright')];
const playwright = places.find((p) => p && existsSync(join(p, 'cli.js')));
if (!playwright) fail('Playwright was not found. Install it once: npm install -g playwright && npx playwright install chromium\nor name its folder: PLAYWRIGHT=/path/to/node_modules/playwright npm run test:e2e');

const env = { ...process.env, PLAYWRIGHT: playwright };
env.E2E_DB ??= 'postgres://postgres:postgres@127.0.0.1:54322/postgres';
if (!local(env.E2E_DB)) fail(`The database ${new URL(env.E2E_DB).hostname} is not on this machine: these tests write in it.`);
if (process.env.E2E_URL) {
  if (!local(process.env.E2E_URL)) fail(`${process.env.E2E_URL} is not on this machine: these tests make heroes and write in the chat.`);
} else {
  const file = join(root, '.env.local');
  const saved = existsSync(file) ? Object.fromEntries([...readFileSync(file, 'utf8').matchAll(/^\s*(VITE_\w+)\s*=\s*(.*?)\s*$/gm)].map((m) => [m[1], m[2]])) : {};
  for (const k of ['VITE_SUPABASE_URL', 'VITE_SUPABASE_ANON_KEY']) env[k] ??= saved[k];
  if (!env.VITE_SUPABASE_URL || !local(env.VITE_SUPABASE_URL)) fail(`VITE_SUPABASE_URL is ${env.VITE_SUPABASE_URL ?? 'not set'}. Start the backend on this machine (npm run db:local) and point .env.local, or the environment, at it.`);
  const vite = join(root, 'node_modules', 'vite', 'bin', 'vite.js');
  const built = spawnSync(process.execPath, [vite, 'build', '--outDir', '.cache/e2e', '--emptyOutDir', '--logLevel', 'warn'], { cwd: root, env, stdio: 'inherit' });
  if (built.status) process.exit(built.status ?? 1);
}
const run = spawnSync(process.execPath, [join(playwright, 'cli.js'), 'test', '-c', join(here, 'playwright.config.cjs'), ...process.argv.slice(2)], { cwd: root, env, stdio: 'inherit' });
process.exit(run.status ?? 1);
