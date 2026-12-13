#!/usr/bin/env node
// v0.19.3: lists English sentences in the client that the i18n preprocessor leaves unwrapped (so they never
// reach the dictionary). Run after changing text: node scripts/i18n-leftovers.mjs [--json]
// A line can opt out with a comment containing "i18n-ok" (ids, CSS, console text...).
import { readFileSync, readdirSync } from 'node:fs';
import { join, relative } from 'node:path';
import { transform, transformTs } from './i18n-preprocess.js';
import { buildCatalog } from './i18n-catalog.mjs';

const root = process.cwd();
const files = [];
const walk = (d) => { for (const f of readdirSync(d, { withFileTypes: true })) { const p = join(d, f.name); if (f.isDirectory()) walk(p); else if (/\.(svelte|ts)$/.test(f.name)) files.push(p); } };
walk(join(root, 'src'));

const PROSE = /^[A-Z][a-z']+(?: [A-Za-z0-9'’,.:;!?()%/+-]+){1,}[.!?:]?$|^[A-Z][a-z]+(?: [a-z]+)+/;
// Texts translated where they are read (trObj tables, patch notes, server phrases) are in the catalog.
const known = new Set(buildCatalog(root).ui.map((x) => x[0]));
const out = [];
for (const f of files) {
  const rel = relative(root, f);
  if (rel.includes('/i18n/') || rel.endsWith('.d.ts')) continue;
  const src = readFileSync(f, 'utf8');
  const code = f.endsWith('.svelte') ? transform(src, f).code : rel.includes('/lib/') ? transformTs(src, f).code : src;
  const lines = code.split('\n');
  lines.forEach((line, i) => {
    if (/i18n-ok|console\.|import |^\s*\/\/|^\s*\*|class=|style=|querySelector|localStorage/.test(line)) return;
    for (const m of line.matchAll(/(['"`])((?:\\.|(?!\1).)*?)\1/g)) {
      const s = m[2];
      if (s.includes('${') || !PROSE.test(s) || s.length < 6 || known.has(s.replace(/\\(['"`\\])/g, '$1'))) continue;
      const before = line.slice(0, m.index);
      if (/__tH?\(\s*$/.test(before) || /trData\(\s*$/.test(before) || /trServer\(\s*$/.test(before)) continue;
      if (/\b(rpc|from|select|order|eq|channel|on|matches|test|includes|startsWith|endsWith|replace|split)\(\s*$/.test(before)) continue;
      out.push({ file: rel, line: i + 1, text: s });
    }
  });
}
if (process.argv.includes('--json')) console.log(JSON.stringify(out, null, 1));
else {
  const by = {};
  for (const o of out) (by[o.file] ??= []).push(o);
  for (const [f, l] of Object.entries(by)) { console.log(`${f} (${l.length})`); for (const o of l.slice(0, 6)) console.log(`   ${o.line}: ${o.text.slice(0, 90)}`); }
  console.log(`${out.length} unwrapped sentences`);
}
