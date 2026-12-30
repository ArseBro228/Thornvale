#!/usr/bin/env node
// v0.40.1: how much a player downloads, checked against a budget. Part of the checks of every pull request.
//
//   npm run build && npm run size          (npm run size -- <folder> for another build)
//
// It reads the finished build: the page names every file that the start page and the game start with (vite.config.ts, startPage).
// Over budget? Something big is imported by the start page (src/Gate.svelte) or by the first screen of the game (src/App.svelte): give it a line
// in src/lib/screens.ts, or load it when it is needed. If it is really needed at once, raise the number here, in the same change, so
// that somebody has looked at it.
import { existsSync, readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';
import { gzipSync } from 'node:zlib';
import { LAYERS } from './lib/chunks.mjs';
import { sum } from './lib/parts.mjs';

/** Thousands of bytes, compressed (gzip). */
const BUDGET = {
  gate: 170,      // what somebody without a login needs before the start page is there: scripts and styles (v0.42.0; before: all of the next line)
  start: 560,     // what the game needs before the hero is there (v0.39.8: 1265, v0.40.1: 553, v0.42.0: 521, the drawings of gear come behind it)
  ahead: 1740,    // what the service worker brings afterwards, so that every screen opens at once and offline (v0.44.6: 1720; v0.45.4: the rivers on the map and their places took the last 8 kB)
  screen: 60,     // one screen with its own file (the Guide is a book, and has its own number)
  Guide: 230,
};

const dir = process.argv[2] ?? 'dist';
if (!existsSync(join(dir, 'index.html'))) { console.error(`No build in ${dir}. Run npm run build first.`); process.exit(1); }
const read = (f) => readFileSync(join(dir, f), 'utf8');
const files = readdirSync(join(dir, 'assets')).filter((f) => /\.(js|css)$/.test(f));
const gz = new Map(files.map((f) => [f, gzipSync(readFileSync(join(dir, 'assets', f))).length / 1000]));
const total = (list) => list.reduce((a, f) => a + (gz.get(f) ?? 0), 0);
const name = (f) => f.replace(/-[\w-]{8}\.\w+$/, '');
const needs = (f) => [...read(`assets/${f}`).matchAll(/\b(?:from|import)\s*["']\.\/([\w.-]+\.js)["']/g)].map((m) => m[1]);

const bad = [];
const check = (what, value, most) => {
  const ok = value <= most;
  console.log(`${ok ? '✓' : '✗'} ${what.padEnd(34)} ${value.toFixed(0).padStart(5)} kB of ${most}`);
  if (!ok) bad.push(`${what}: ${value.toFixed(0)} kB is over the budget of ${most} kB (scripts/size.mjs)`);
};

const page = read('index.html');
const gate = [...new Set([...page.matchAll(/(?:src|href)="\/assets\/([\w.-]+\.(?:js|css))"/g)].map((m) => m[1]))];
const start = [...new Set([...gate, ...[...(/var files = (\[.*?\]),/.exec(page)?.[1] ?? '').matchAll(/"\/assets\/([\w.-]+)"/g)].map((m) => m[1])])];
if (start.length === gate.length) { console.error('✗ index.html does not name the files of the game (vite.config.ts, startPage)'); process.exit(1); }
check('the start page', total(gate), BUDGET.gate);
check('a hero on the screen', total(start), BUDGET.start);
console.log(`  ${start.map((f) => [name(f) + (f.endsWith('.css') ? '.css' : ''), gz.get(f)]).sort((a, b) => b[1] - a[1]).map(([n, k]) => `${n} ${k.toFixed(0)}`).join(', ')}`);

const ahead = JSON.parse(/const FILES = (\[.*?\]);/.exec(read('sw.js'))[1]).map((f) => f.replace('/assets/', ''));
check(`fetched ahead (${ahead.length} files)`, total(ahead), BUDGET.ahead);

const screens = files.filter((f) => f.endsWith('.js') && ahead.includes(f) && !start.includes(f) && /^[A-Z]/.test(f)).sort((a, b) => gz.get(b) - gz.get(a));
const big = screens.find((f) => !(name(f) in BUDGET));
if (big) check(`largest screen (${name(big)})`, gz.get(big), BUDGET.screen);
for (const f of screens) if (name(f) in BUDGET) check(name(f), gz.get(f), BUDGET[name(f)]);

// Whatever the game starts with must be on the page, or it is found one file after the other, and the repair script misses it.
for (const [what, list] of [['the start page', gate], ['the game', start]]) for (const f of list.filter((x) => x.endsWith('.js'))) for (const n of needs(f)) if (!list.includes(n)) bad.push(`${name(f)} needs ${name(n)}, which index.html does not name for ${what}`);
// The layers of scripts/lib/chunks.mjs: only downwards, and the game never before the language.
const level = (f) => LAYERS.indexOf(name(f));
for (const f of files.filter((x) => x.endsWith('.js') && level(x) >= 0)) for (const n of needs(f)) if (level(n) >= level(f) || level(n) < 0) bad.push(`${name(f)} imports ${name(n)}, which stands above it (scripts/lib/chunks.mjs)`);
const main = start.find((f) => name(f) === 'main' && f.endsWith('.js'));
if (!main) bad.push('the start page has no main script');
else for (const n of needs(main)) if (level(n) > LAYERS.indexOf('boot')) bad.push(`main.ts imports ${name(n)}, so it loads before the player's language does`);
// The service worker checks what it makes against these sums.
const { names, parts } = JSON.parse(read('parts.json'));
for (const [i, , right] of parts) if (sum(read(`assets/${names[i]}`)) !== right) bad.push(`parts.json has another checksum for ${names[i]}`);

for (const b of bad) console.error(`✗ ${b}`);
process.exit(bad.length ? 1 : 0);
