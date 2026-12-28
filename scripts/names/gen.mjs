#!/usr/bin/env node
// v0.39.2: writes the new names of the plain patterns (data.mjs) into 0300_true_names.sql, between ">>> names" and "<<< names", and prints the English and Ukrainian ones for the word list of the release.
//   KEEP_DB=1 npm run test:db   (a database with every migration up to 0299: which number an id has in which tier)
//   node scripts/names/gen.mjs
import pg from 'pg';
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { WORDS } from '../shapes/data.mjs';
import { FAMILIES, OTHERS, SPECIAL } from './data.mjs';

const OUT = fileURLToPath(new URL('../../supabase/migrations/0300_true_names.sql', import.meta.url)), LIST = fileURLToPath(new URL('./names.json', import.meta.url));
const q = (s) => `'${String(s).replace(/'/g, "''")}'`;
const db = new pg.Client({ connectionString: process.env.TEST_DB_URL ?? 'postgres://postgres:postgres@127.0.0.1:54329/postgres' });
await db.connect();
const { rows } = await db.query(`select r.out_id id, r.tier, regexp_replace(r.out_id, '_\\d+$', '') fam from public.recipes r where r.out_kind = 'item' order by 3, 2`);
await db.end();
const names = Object.entries(OTHERS).map(([id, n]) => [id, ...n]);
for (const [fam, [mat, en, uk, tiers]] of Object.entries(FAMILIES)) {
  const list = rows.filter((r) => r.fam === fam);
  if (list.length !== 18) throw new Error(`${fam}: ${list.length} patterns`);
  for (const r of list.filter((x) => !tiers || tiers.includes(x.tier))) {
    const [w, of] = WORDS[mat][r.tier - 1], n = en.replace('#', w);
    names.push([r.id, ...(SPECIAL[n] ?? [n, uk.replace('#', of)])]);
  }
}
const A = '-- >>> names (written by scripts/names/gen.mjs)\n', B = '-- <<< names', src = readFileSync(OUT, 'utf8'), a = src.indexOf(A), b = src.indexOf(B);
if (a < 0 || b < 0) throw new Error('no place for the names');
writeFileSync(OUT, src.slice(0, a + A.length) + `insert into true_names (id, name) values\n${names.map(([id, en]) => `  (${q(id)}, ${q(en)})`).join(',\n')};\n` + src.slice(b));
writeFileSync(LIST, JSON.stringify(names.map(([, en, uk]) => [en, uk]), null, 0).replace(/\],\[/g, '],\n['));
console.log(`${names.length} names`);
