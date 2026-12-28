#!/usr/bin/env node
// v0.19.3: English sentences the server still builds as plain text (PvP and party fight lines, siege and guild
// news, the journal, busy messages, notices...). Most fight lines and errors carry a code (textcodes.json); the
// rest are listed here as templates so admins can translate them, and the client matches incoming text against
// the translated templates (see matchServer in src/lib/i18n/index.svelte.ts).
//
//   node scripts/serverphrases.mjs     rebuild src/lib/serverphrases.json from the database's functions
//
// Reads TEST_DB_URL (default: the `npm run test:db` container, run with KEEP_DB=1). tests/db/serverphrases.test.mjs
// checks the file is current.
import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import pg from 'pg';
import { codeMask } from './sqlscan.mjs';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
export const PHRASES = join(root, 'src', 'lib', 'serverphrases.json');

// Functions whose literals are not shown to players as sentences.
// minute_tick, rng_*, play*: internal warnings and JSON only, nothing a player reads (v0.31.1)
// monster_kin*: word patterns and monster names it compares with (v0.36.4)
// rt_can_listen, poke_trg: names of topics (v0.39.9)
// name_out, order_parcel: patterns they compare with (v0.40.2)
// while_away: a pattern it compares with (v0.40.9)
// party_fights_late: a note for the admins (v0.40.8)
// lab_*: the staff test lab, English only, test servers only (v0.31.4)
const SKIP_FNS = /^(monster_kin|admin_tr_content|tr_content_rows|log_ev|err_ev|log_entry|tc_|pg_temp|minute_tick|rt_can_listen$|poke_trg$|name_out$|while_away$|order_parcel$|party_fights_late$|rng_|lab_|play(_|$))/;

/** Prose a player reads: has two letters in a row and a space, or is a capitalised word or more. v0.42.5: or a whole sentence whose words all
 *  have a value between them ('Bought {0} {1} for {2} gold.'). */
const prose = (s) => !/^[a-z_]+:[a-z_]+$/.test(s) && /[A-Za-z]{2,}/.test(s.replace(/\{\d+\}/g, '')) && (/[A-Za-z]{2,}[ ,.!?:;'’][ A-Za-z]/.test(s) || /^[A-Z][a-z]+[.!]?$/.test(s)
  || /^[A-Z][a-z]+ \{\d+\}.* [a-z]{2,}[.!]$/.test(s));
// SQL / identifier-like strings that slip through.
// SQL keywords are lowercase here: 'With {0} gone, ...' is a sentence.
const NOT_SQL = /^(select|insert|update|delete|create|drop|alter|with|begin|grant|revoke)\b/;
const NOT_TEXT = /^\$\[|[a-z]+_[a-z_]+\(|^[a-z_]+(\.[a-z_]+)+$|^[A-Z_]{3,}$|https?:|^\{[\w",]*\}$|^[a-z]+:[a-z]+(@[\w{}]+)?$/i; // v0.22.14: '{hearthmoor,gull_wreck}' is a text[] literal; v0.34.7: 'night:dmg' is an effect key; v0.38.4: '$[{0} to last]' is a path into a log

/** format() template -> {0}, {1}...; null if it has positional placeholders. */
function fmt(t) {
  let i = 0; let bad = false;
  const out = t.replace(/%(%|[sLI]|\d+\$[sLI])/g, (m, c) => (c === '%' ? '%' : /\$/.test(c) ? ((bad = true), m) : `{${i++}}`));
  return bad ? null : out;
}
/** RAISE template: % -> {n}, %% -> %. */
const rfmt = (t) => { let i = 0; return t.replace(/%(%?)/g, (m, pc) => (pc ? '%' : `{${i++}}`)); };

const KEYWORDS = /^(then|else|end|when|into|from|as|and|or|loop|using|is|not|in|on|where|order|group|limit)\b/i;

/** End index of one operand of a || chain starting at i (exclusive). */
function operandEnd(src, mask, i) {
  let depth = 0;
  for (let j = i; j < src.length; j++) {
    if (mask[j]) continue;
    const c = src[j];
    if (c === '(' || c === '[') depth++;
    else if (c === ')' || c === ']') { if (depth === 0) return j; depth--; }
    else if (depth === 0) {
      if (c === ',' || c === ';') return j;
      if (c === '|' && src[j + 1] === '|') return j;
      if (/\s/.test(c) && KEYWORDS.test(src.slice(j + 1, j + 8))) return j;
    }
  }
  return src.length;
}
/** Start index of one operand of a || chain ending at i (exclusive). */
function operandStart(src, mask, i) {
  let depth = 0;
  for (let j = i - 1; j >= 0; j--) {
    if (mask[j]) continue;
    const c = src[j];
    if (c === ')' || c === ']') depth++;
    else if (c === '(' || c === '[') { if (depth === 0) return j + 1; depth--; }
    else if (depth === 0) {
      if (c === ',' || c === ';' || c === '=') return j + 1;
      if (c === '|' && src[j - 1] === '|') return j + 1;
      const w = /\b(then|else|when|return|select|raise|exception|notice|values|\:=)\s*$/i.exec(src.slice(Math.max(0, j - 12), j + 1));
      if (w && /\s/.test(c)) return j + 1;
    }
  }
  return 0;
}

/** Every string literal outside comments and $$ bodies: {index, 0: raw text with quotes, 1: inner}. */
function literalSpans(src) {
  const out = [];
  let i = 0;
  while (i < src.length) {
    const c = src[i];
    if (c === '-' && src[i + 1] === '-') { const e = src.indexOf('\n', i); i = e < 0 ? src.length : e; continue; }
    if (c === '/' && src[i + 1] === '*') { const e = src.indexOf('*/', i + 2); i = e < 0 ? src.length : e + 2; continue; }
    if (c === '$') {
      const t = /^\$[A-Za-z_]*\$/.exec(src.slice(i, i + 40));
      if (t && !/[A-Za-z0-9_]/.test(src[i - 1] ?? '')) { const e = src.indexOf(t[0], i + t[0].length); i = e < 0 ? src.length : e + t[0].length; continue; }
    }
    if (c === "'") {
      let j = i + 1;
      while (j < src.length) {
        if (src[j] === "'" && src[j + 1] === "'") { j += 2; continue; }
        if (src[j] === "'") break;
        j++;
      }
      // E'...' strings: skip the E prefix check, they are rare in this codebase
      out.push({ index: i, 0: src.slice(i, j + 1), 1: src.slice(i + 1, j) });
      i = j + 1; continue;
    }
    i++;
  }
  return out;
}

const lit = (s) => { const m = /^\s*'((?:[^']|'')*)'\s*$/s.exec(s); return m ? m[1].replace(/''/g, "'") : null; };

/** [start, end) of the argument of every system_chat(...) call: the System channel's announcements. */
function chatSpans(src, mask) {
  const out = [];
  for (const m of src.matchAll(/system_chat\s*\(/g)) {
    if (mask[m.index]) continue;
    let depth = 0; const a = m.index + m[0].length;
    for (let j = a; j < src.length; j++) {
      if (mask[j]) continue;
      if (src[j] === '(') depth++;
      else if (src[j] === ')') { if (depth === 0) { out.push([a, j]); break; } depth--; }
    }
  }
  return out;
}

/** Templates of every string a function can show. Templates of System channel announcements also go into
 *  `chat` when it is given (v0.22.14). */
export function phrasesOf(src, chat = null, ring = false) {
  const mask = codeMask(src);
  const found = new Set();
  const done = new Set(); // literal starts already used in a chain
  const announce = new Set();
  const lines = new Set(); // v0.36.0: format() templates of the ring, sentences however short ('{0} defends.')
  const spans = chatSpans(src, mask);
  const inChat = (i) => spans.some(([a, b]) => i >= a && i < b);
  const add = (t, i) => { found.add(t); if (inChat(i)) announce.add(t.replace(/\s+/g, ' ').trim()); };
  for (const m of literalSpans(src)) {
    if (done.has(m.index)) continue;
    const s = m[1].replace(/''/g, "'");
    if (!/[A-Za-z]{2,}/.test(s)) continue;
    const before = src.slice(Math.max(0, m.index - 40), m.index);
    // format('tpl', ...)
    if (/format\s*\(\s*$/i.test(before)) {
      const t = fmt(s);
      if (t) { add(t, m.index); if (ring && /\{\d+\}/.test(t)) lines.add(t.replace(/\s+/g, ' ').trim()); }
      continue;
    }
    // raise exception 'tpl', args  (only uncoded ones reach players as plain text)
    if (/raise\s+(exception|notice)\s*$/i.test(before)) { found.add(rfmt(s)); continue; }
    // || chains
    let a = m.index, b = m.index + m[0].length;
    const isChainRight = (k) => /^\s*\|\|/.test(src.slice(k, k + 10));
    const isChainLeft = (k) => /\|\|\s*$/.test(src.slice(Math.max(0, k - 10), k));
    if (isChainRight(b) || isChainLeft(a)) {
      const parts = [];
      // walk left
      let left = a;
      const leftParts = [];
      while (isChainLeft(left)) {
        const opEnd = src.slice(0, left).replace(/\|\|\s*$/, '').length;
        const opStart = operandStart(src, mask, opEnd);
        leftParts.unshift(src.slice(opStart, opEnd));
        left = opStart;
        if (leftParts.length > 12) break;
      }
      parts.push(...leftParts, m[0]);
      let right = b;
      while (isChainRight(right)) {
        const opStart = right + /^\s*\|\|\s*/.exec(src.slice(right))[0].length;
        const opEnd = operandEnd(src, mask, opStart);
        parts.push(src.slice(opStart, opEnd));
        right = opEnd;
        if (parts.length > 25) break;
      }
      let tpl = ''; let n = 0;
      for (const p of parts) {
        const l = lit(p);
        if (l != null) tpl += l;
        else tpl += `{${n++}}`;
      }
      // mark literal parts as used
      for (const mm of src.slice(left, right).matchAll(/'((?:[^']|'')*)'/g)) done.add(left + mm.index);
      tpl = tpl.replace(/\{(\d+)\}\{(\d+)\}/g, '{$1}');
      // v0.36.0: note || ' (unbreakable: the rest is blunted)': the remark itself is the text.
      const remark = /^\{\d+\} (\([^{}]+\))$/.exec(tpl);
      if (remark) tpl = remark[1];
      // renumber
      let k = 0; tpl = tpl.replace(/\{\d+\}/g, () => `{${k++}}`);
      add(tpl, m.index);
      continue;
    }
    // format(case when ... then '%s waits.' end, ...): the template is not right behind format(
    add(/%s/.test(s) ? (fmt(s) ?? s) : s, m.index);
  }
  // Every announcement is a sentence, even '{0} plundered {1} in {2}.' (no two words in a row).
  const out = [...found].map((t) => t.replace(/\s+/g, ' ').trim()).filter((t) => ((announce.has(t) && /\{\d+\}/.test(t) && t.includes(' ')) || lines.has(t) || /^\+\{\d+\}% [a-z ]+$/.test(t) || (prose(t) && !NOT_SQL.test(t) && !NOT_TEXT.test(t))) && t.length < 400);
  if (chat) for (const t of announce) if (/\{\d+\}/.test(t) && out.includes(t)) chat.add(t);
  // Verbs of monster blows ('crushes', 'shrieks at') go into fight lines as values: verb := 'rakes'.
  for (const m of src.matchAll(/\bverb\s+(?:text\s*)?:=\s*'([a-z][a-z ]+)'/g)) out.push(m[1]);
  // v0.36.0: so do the two forms in summon_verb(name, 'advances', 'advance') and the reason of a lost turn ('why', 'charmed').
  for (const m of src.matchAll(/\bsummon_verb\((?:[^,()]|\([^()]*\))+,\s*'([a-z ]+)',\s*'([a-z ]+)'\)/g)) out.push(m[1], m[2]);
  for (const m of src.matchAll(/'stun'[^;]{0,200}'why',\s*'([a-z]+)'/g)) out.push(m[1]);
  return out;
}

/** A line about a fighter's class as the others in the ring read it: they_say() in the database (v0.36.0). */
export const theySay = (t) => t.replace(/\b(staggers|follows|past|to|for|at|on|with) you\b/g, '$1 them').replace(/\byourself\b/g, 'themselves')
  .replace(/\b[Yy]our\b/g, 'their').replace(/\b[Yy]ou\b/g, 'they');
const RING_CLASS_LINES = /^cm_(pre_skill|after|hurt|tick)$/;

/** [template, function] pairs from rows of pg_proc (proname, prosrc), sorted; [template, function, 'chat'] for a
 *  System channel announcement (the admin Localization tab lists the template instead of each message). */
export function collect(rows) {
  const codes = JSON.parse(readFileSync(join(root, 'src', 'lib', 'textcodes.json'), 'utf8')).codes;
  const coded = new Set(Object.values(codes).map((c) => c.text));
  const all = new Map();
  const chat = new Set();
  for (const { proname, prosrc } of [...rows].sort((a, b) => a.proname.localeCompare(b.proname))) {
    if (SKIP_FNS.test(proname)) continue;
    for (const t of phrasesOf(prosrc, chat, prosrc.includes('pvp_say('))) {
      if (!coded.has(t) && !all.has(t)) all.set(t, proname);
      if (RING_CLASS_LINES.test(proname) && theySay(t) !== t && !all.has(theySay(t))) all.set(theySay(t), proname);
    }
  }
  return [...all].sort((a, b) => a[0].localeCompare(b[0])).map(([text, fn]) => (chat.has(text) ? [text, fn, 'chat'] : [text, fn]));
}
export const FN_QUERY = `select p.proname, p.prosrc from pg_proc p
    where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.prolang <> 13
    union all select 'mercenaries', string_agg(format('verb := %L', verb), '; ' order by verb) from (select distinct verb from public.mercenaries) v
    order by 1`;

async function main() {
  const url = process.env.TEST_DB_URL ?? 'postgres://postgres:postgres@127.0.0.1:54329/postgres';
  const db = new pg.Client({ connectionString: url });
  await db.connect();
  const { rows } = await db.query(FN_QUERY);
  await db.end();
  const list = collect(rows);
  writeFileSync(PHRASES, JSON.stringify({ '//': 'Generated by scripts/serverphrases.mjs: [English template, function].', phrases: list }, null, 1) + '\n');
  console.log(`${list.length} server phrases -> src/lib/serverphrases.json`);
}

if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) await main();
