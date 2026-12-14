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

// v0.22.14: a System channel announcement with a hero's name in it is translated once, through its template; the
// admin Localization tab hides the messages that a 'chat' template covers.
test('System channel announcements are templates marked for chat', () => {
  const file = JSON.parse(readFileSync(PHRASES, 'utf8')).phrases;
  const chat = new Set(file.filter((x) => x[2] === 'chat').map((x) => x[0]));
  for (const t of ['{0} reached level {1}!', '{0} has arrived in Thornvale.', '{0} plundered {1} in {2}.',
    '{0} found {1} ({2}) in {3}!', 'With {0} gone, {1} returns to {2}.']) assert.ok(chat.has(t), t);
  const arrays = file.filter((x) => /^\{[\w",]*\}$/.test(x[0])).map((x) => x[0]);
  assert.deepEqual(arrays, [], 'array literals are not sentences');
});

test('every system_chat(format(...)) template is in the list', async () => {
  const file = new Set(JSON.parse(readFileSync(PHRASES, 'utf8')).phrases.map((x) => x[0]));
  const rows = await sql(`select proname, prosrc from pg_proc where pronamespace = 'public'::regnamespace and prosrc like '%system_chat(format(%'`);
  const miss = [];
  for (const r of rows) for (const m of r.prosrc.matchAll(/system_chat\(format\('((?:[^']|'')*)'/g)) {
    let i = 0;
    const t = m[1].replace(/''/g, "'").replace(/%s/g, () => `{${i++}}`).replace(/\s+/g, ' ').trim();
    if (!file.has(t)) miss.push(`${r.proname}: ${t}`);
  }
  assert.deepEqual(miss, []);
});
