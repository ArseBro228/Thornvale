// v0.27.3: every table the client reads straight from the database API (supabase.from('...')) must be readable by
// players. Live, combat_tune had its "content is public" policy but no SELECT grant, so every login failed to read
// the turn clock ("permission denied for table combat_tune"). New tables on Supabase no longer get that grant on
// their own: a migration that adds a table the client reads must grant it.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync, statSync } from 'node:fs';
import { join } from 'node:path';
import { useDb, sql } from './helpers.mjs';

useDb();

function files(dir) {
  return readdirSync(dir).flatMap((f) => {
    const p = join(dir, f);
    return statSync(p).isDirectory() ? files(p) : /\.(svelte|ts)$/.test(f) ? [p] : [];
  });
}
const ROOT = new URL('../../', import.meta.url).pathname;
const tables = new Set();
// v0.39.1: content<KinSpoil>('kin_spoils') and fetchRows('zones') read a table too, v0.39.8: get<Hide>('hides', ...) in loadContent().
for (const f of files(join(ROOT, 'src'))) for (const m of readFileSync(f, 'utf8').matchAll(/(?:\.from|\b(?:content|allRows|all|fetchRows|get)(?:<[^>()]*>)?)\('([a-z_]+)'/g)) tables.add(m[1]);

test('tables the client reads are granted to players', async () => {
  for (const t of ['combat_tune', 'kin_spoils', 'sea_waters', 'zones']) assert.ok(tables.has(t), t);
  const bad = [];
  for (const t of tables) {
    const [r] = await sql(`select to_regclass('public.' || $1) is not null as ok, has_table_privilege('authenticated', 'public.' || $1, 'select') as granted
                            where to_regclass('public.' || $1) is not null`, [t]);
    if (r && !r.granted) bad.push(t);
  }
  assert.deepEqual(bad, []);
});

test('v0.42.6: every page the client asks for is a plain question to one table', () => {
  // asked_plain() (0352) answers those only. The shelves of the shops come with their pieces: the one join, and it knows that one.
  const asked = [], bad = [];
  for (const f of files(join(ROOT, 'src'))) {
    const src = readFileSync(f, 'utf8');
    for (const m of src.matchAll(/\.select\(\s*(['"`])(.*?)\1/gs)) { asked.push(m[2]); if (/[(!]/.test(m[2]) || m[2].length > 500) bad.push(m[2]); }
    if (/\.(?:textSearch|regexI?Match)\(|['"](?:i?match|fts)['"]/.test(src)) bad.push(f);
  }
  assert.ok(asked.length > 25, `${asked.length} questions found`);   // (the search still finds them; v0.42.9 asks seven of them no longer)
  assert.deepEqual(bad, ['*, item:item_templates(*)']);
});

test('the migrations grant SELECT on combat_tune', () => {
  const dir = join(ROOT, 'supabase/migrations');
  const all = readdirSync(dir).filter((f) => f.endsWith('.sql')).map((f) => readFileSync(join(dir, f), 'utf8')).join('\n');
  assert.match(all, /grant select on public\.combat_tune to anon, authenticated/);
});
