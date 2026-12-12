#!/usr/bin/env node
// Text codes for fight log lines and error messages (v0.17.8).
//
// The server still writes English text (x / the error message) for older clients, but every log line
// also carries a code and its values ({k, p}), and every error carries {k, p} in its DETAIL. The client
// turns codes into text with src/lib/textcodes.json, so it can show them in any language.
//
//   node scripts/textcodes.mjs            rebuild src/lib/textcodes.json from the database's functions
//   node scripts/textcodes.mjs --migrate N  also write supabase/migrations/N_text_codes.sql converting
//                                        every log_entry(...) / RAISE EXCEPTION that has no code yet
//
// Reads functions from TEST_DB_URL (default: the `npm run test:db` container, run with KEEP_DB=1).
// New code should write codes by hand:
//   b.log := b.log || public.log_ev(b.turn, 'hero', 'hit_crit', jsonb_build_array(dmg), format('You crit for %s!', dmg));
//   raise exception 'Not enough gold (need %)', cost using detail = public.err_ev('no_gold_need', jsonb_build_array(cost));
// then run this script so the client learns the new template; tests/db/textcodes.test.mjs checks both.
import { readFileSync, writeFileSync, existsSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import pg from 'pg';
import { logCalls, raises, template, literal, splitArgs, codeMask, branches } from './sqlscan.mjs';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const CATALOG = join(root, 'src', 'lib', 'textcodes.json');
const url = process.env.TEST_DB_URL ?? 'postgres://postgres:postgres@127.0.0.1:54329/postgres';
const mi = process.argv.indexOf('--migrate');
const migName = mi > 0 ? process.argv[mi + 1] : null;

/** format() template -> client template: %s -> {0}, {1}...; %% -> %. Null if it uses other placeholders. */
export function fmtToClient(tpl) {
  let i = 0; let bad = false;
  const out = tpl.replace(/%(%|s|[A-Za-z])/g, (m, c) => (c === '%' ? '%' : c === 's' ? `{${i++}}` : ((bad = true), m)));
  return bad ? null : { text: out, n: i };
}
/** RAISE template -> client template: % -> {0}..., %% -> %. */
export function raiseToClient(tpl) {
  let i = 0;
  return { text: tpl.replace(/%(%?)/g, (m, pc) => (pc ? '%' : `{${i++}}`)), n: i };
}

function slug(text) {
  const words = text
    .replace(/\{\d+\}/g, ' ')
    .toLowerCase()
    .replace(/[^a-z0-9 ]+/g, ' ')
    .split(/\s+/)
    .filter((w) => w && !['the', 'a', 'an', 'of', 'to', 'is', 'and', 'you', 'your', 'it', 's'].includes(w));
  return words.slice(0, 4).join('_') || 'text';
}

/** Stable code for a template: reuse the catalog's, else a fresh slug. */
function codeFor(cat, kind, text, taken) {
  for (const [k, v] of Object.entries(cat)) if (v.kind === kind && v.text === text) return k;
  const base = `${kind === 'err' ? 'e' : 'l'}_${slug(text)}`;
  let k = base; let n = 2;
  while (cat[k] || taken.has(k)) k = `${base}_${n++}`;
  return k;
}

const hasSideEffects = (s) => /\b(random|nextval|clock_timestamp|gen_random_uuid)\s*\(/i.test(s);

const db = new pg.Client({ connectionString: url });
await db.connect();
const { rows: fns } = await db.query(
  `select p.oid::regprocedure::text as sig, p.prosrc as src from pg_proc p
    where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' order by 1`,
);
await db.end();

const old = existsSync(CATALOG) ? JSON.parse(readFileSync(CATALOG, 'utf8')).codes : {};
const cat = { ...old };
const used = new Set();
const patches = []; // [sig, [[old, new], ...]]
let converted = { log: 0, err: 0 }; const skipped = [];

for (const { sig, src } of fns) {
  if (['log_ev(integer,text,text,jsonb,text)', 'err_ev(text,jsonb)', 'log_entry(integer,text,text)'].includes(sig)) continue;
  const pairs = new Map();

  // Already-coded log lines: log_ev(t, who, 'code', params, text)
  const mask = codeMask(src);
  for (const m of src.matchAll(/(?:public\.)?log_ev\s*\(/g)) {
    if (mask[m.index]) continue;
    const open = m.index + m[0].length - 1;
    let d = 0, close = -1;
    for (let i = open; i < src.length; i++) { if (mask[i]) continue; if (src[i] === '(') d++; else if (src[i] === ')' && --d === 0) { close = i; break; } }
    const a = splitArgs(src.slice(open + 1, close));
    const k = literal(a[2] ?? ''); const t = template(a[4] ?? '');
    const c = t && fmtToClient(t.tpl);
    if (k && c) { cat[k] = { kind: 'log', text: c.text }; used.add(k); }
  }
  // Already-coded errors: raise exception '...' ... using detail = public.err_ev('code', ...)
  for (const r of raises(src)) {
    const em = /err_ev\s*\(\s*'([a-z0-9_]+)'/.exec(r.text);
    if (em && r.fmt != null) { cat[em[1]] = { kind: 'err', text: raiseToClient(r.fmt).text }; used.add(em[1]); }
  }
  if (!migName) continue;

  // Not yet coded log lines
  for (const c of logCalls(src)) {
    if (c.args.length !== 3) continue;
    // One template, or a CASE whose every arm is a template (each arm then gets its own code).
    const one = (expr) => {
      const t = template(expr);
      const ct = t && fmtToClient(t.tpl);
      if (!t || !ct || t.args.some(hasSideEffects)) return null;
      const k = codeFor(cat, 'log', ct.text, used);
      cat[k] = { kind: 'log', text: ct.text }; used.add(k);
      const params = t.args.length ? `jsonb_build_array(${t.args.join(', ')})` : `'[]'::jsonb`;
      return `public.log_ev(${c.args[0]}, ${c.args[1]}, '${k}', ${params}, ${expr})`;
    };
    // CASE arms may hold further CASEs; every leaf must be a template.
    const ok = (expr) => {
      const t = template(expr);
      if (t) return !!fmtToClient(t.tpl) && !t.args.some(hasSideEffects);
      const br = branches(expr);
      return !!br && br.parts.every(ok);
    };
    const conv = (expr) => (template(expr) ? one(expr) : branches(expr).build(conv));
    const repl = ok(c.args[2]) ? conv(c.args[2]) : null;
    if (!repl) { skipped.push(`${sig}: log ${c.args[2].slice(0, 60)}`); continue; }
    pairs.set(src.slice(c.start, c.end), `(${repl})`);
    converted.log++;
  }
  // Errors without a code
  for (const r of raises(src)) {
    if (r.hasUsing || r.fmt == null || /^\s*%\s*$/.test(r.fmt) || r.args.some(hasSideEffects)) {
      if (!/err_ev/.test(r.text)) skipped.push(`${sig}: raise ${r.text.slice(0, 60)}`);
      continue;
    }
    const ct = raiseToClient(r.fmt);
    const k = codeFor(cat, 'err', ct.text, used);
    cat[k] = { kind: 'err', text: ct.text }; used.add(k);
    const params = r.args.length ? `jsonb_build_array(${r.args.join(', ')})` : `'[]'::jsonb`;
    const stmt = src.slice(r.start, r.end + 1); // through the ';'
    pairs.set(stmt, `${src.slice(r.start, r.end).trimEnd()} using detail = public.err_ev('${k}', ${params});`);
    converted.err++;
  }
  if (pairs.size) patches.push([sig, [...pairs]]);
}

// Keep codes that are still used anywhere; drop the rest.
const codes = Object.fromEntries(Object.entries(cat).filter(([k]) => used.has(k)).sort(([a], [b]) => a.localeCompare(b)));
writeFileSync(CATALOG, JSON.stringify({ '//': 'Generated by scripts/textcodes.mjs. Templates use {0}, {1}... for the values in p.', codes }, null, 1) + '\n');
console.log(`Catalog: ${Object.keys(codes).length} codes (${Object.values(codes).filter((c) => c.kind === 'log').length} log, ${Object.values(codes).filter((c) => c.kind === 'err').length} error).`);

if (migName) {
  const q = (s) => `$tc$${s}$tc$`;
  let sql = readFileSync(join(root, 'scripts', 'textcodes-head.sql'), 'utf8');
  for (const [sig, pairs] of patches) {
    sql += `select pg_temp.tc_patch('public.${sig}'::regprocedure, jsonb_build_array(\n`;
    sql += pairs.map(([o, n]) => `  jsonb_build_array(${q(o)}::text, ${q(n)}::text)`).join(',\n');
    sql += `));\n`;
  }
  sql += readFileSync(join(root, 'scripts', 'textcodes-hand.sql'), 'utf8');
  sql += `\nnotify pgrst, 'reload schema';\n`;
  const out = join(root, 'supabase', 'migrations', `${migName}_text_codes.sql`);
  writeFileSync(out, sql);
  console.log(`Migration ${out}: ${converted.log} log lines and ${converted.err} errors in ${patches.length} functions.`);
  console.log(`Left as plain text (${skipped.length}):\n  ${skipped.join('\n  ')}`);
}
