// v0.19.3: plain English the server still builds is listed in src/lib/serverphrases.json, so admins can translate it.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { useDb, sql } from './helpers.mjs';
import { collect, FN_QUERY, PHRASES } from '../../scripts/serverphrases.mjs';

useDb();

test('src/lib/serverphrases.json is current (run node scripts/serverphrases.mjs)', async () => {
  const now = collect(await sql(FN_QUERY)).map((x) => x[0]);
  const file = JSON.parse(readFileSync(PHRASES, 'utf8')).phrases.map((x) => x[0]);
  const missing = now.filter((t) => !file.includes(t));
  assert.deepEqual(missing.slice(0, 20), [], `${missing.length} new server phrases`);
});

test('server phrases cover PvP, siege and busy messages', () => {
  const file = JSON.parse(readFileSync(PHRASES, 'utf8')).phrases;
  const fns = new Set(file.map((x) => x[1]));
  assert.ok(file.length > 300, `${file.length}`);
  for (const f of ['busy_why']) assert.ok(fns.has(f), f);
  assert.ok([...fns].some((f) => f.startsWith('pvp')), 'pvp');
  assert.ok([...fns].some((f) => f.includes('siege')), 'siege');
});

// v0.19.5: a journal line is one whole template, so a translator sees the whole sentence. No 'item%s' + 's'
// plural endings, no '%s%s' with an optional English tail, no 'You' / 'Your party' or 'a ' passed in as values.
test('journal lines (write_log) are whole sentences', async () => {
  const rows = await sql(`select proname, prosrc from pg_proc where pronamespace = 'public'::regnamespace and prosrc like '%write_log(%'`);
  const bad = [];
  for (const { proname, prosrc } of rows) {
    for (const m of prosrc.matchAll(/write_log\(/g)) {
      // the call's text, up to its closing parenthesis (quotes respected)
      let d = 1, j = m.index + 10;
      for (; j < prosrc.length && d; j++) {
        const ch = prosrc[j];
        if (ch === "'") { j++; while (j < prosrc.length && !(prosrc[j] === "'" && prosrc[j + 1] !== "'")) j += prosrc[j] === "'" ? 2 : 1; }
        else if (ch === '(') d++;
        else if (ch === ')') d--;
      }
      const call = prosrc.slice(m.index, j);
      for (const f of call.matchAll(/format\(\s*'((?:[^']|'')*)'/g)) {
        if (/%s%s|[A-Za-z]%s|%s[a-z]/.test(f[1])) bad.push(`${proname}: ${f[1]}`);
      }
      if (/then '(You|Your party|a |an |fight|fights|item|items)'/.test(call)) bad.push(`${proname}: ${call.slice(0, 120)}`);
    }
  }
  assert.deepEqual(bad, []);
});
