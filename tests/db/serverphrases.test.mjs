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
