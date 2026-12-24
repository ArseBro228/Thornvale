#!/usr/bin/env node
// v0.38.0: writes the shapes of data.mjs and the words of their names into src/lib/shapesdata.ts and into a migration, between ">>> shapes" and "<<< shapes".
//   node scripts/shapes/gen.mjs 0300_true_names.sql
// The migrations of the first shapes (0289, 0290, 0291, 0293) have run on the players' server and are never written again: a change needs a new one, with those two marks in it.
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { rows, WORDS } from './data.mjs';

const ROOT = fileURLToPath(new URL('../../', import.meta.url));
const q = (s) => `'${String(s).replace(/'/g, "''")}'`;
const list = rows();

const file = process.argv[2];
if (file) {
  const out = ROOT + 'supabase/migrations/' + file;
  const sql = `insert into public.shape_words (mat, tier, word) values
${Object.keys(WORDS).map((m) => '  ' + WORDS[m].map(([en], i) => `(${q(m)}, ${i + 1}, ${q(en)})`).join(', ')).join(',\n')}
on conflict (mat, tier) do update set word = excluded.word where shape_words.word is distinct from excluded.word;
delete from public.shape_words where mat not in (${Object.keys(WORDS).map(q).join(', ')});
insert into public.shapes (id, family, no, name, mat, need, k, k2, speed, mods) values
${list.map((s) => `  (${[q(s.id), q(s.family), s.no, q(s.name), q(s.mat), s.need, s.k, s.k2 ?? 'null', s.speed, q(JSON.stringify(s.mods))].join(', ')})`).join(',\n')}
on conflict (id) do update set family = excluded.family, no = excluded.no, name = excluded.name, mat = excluded.mat, need = excluded.need, k = excluded.k, k2 = excluded.k2, speed = excluded.speed, mods = excluded.mods
  where (shapes.family, shapes.no, shapes.name, shapes.mat, shapes.need, shapes.k, shapes.k2, shapes.speed, shapes.mods) is distinct from (excluded.family, excluded.no, excluded.name, excluded.mat, excluded.need, excluded.k, excluded.k2, excluded.speed, excluded.mods);
`;
  const src = readFileSync(out, 'utf8'), A = '-- >>> shapes (written by scripts/shapes/gen.mjs)\n', B = '-- <<< shapes';
  const a = src.indexOf(A), b = src.indexOf(B);
  if (a < 0 || b < 0) throw new Error('no place for the shapes in ' + out);
  writeFileSync(out, src.slice(0, a + A.length) + sql + src.slice(b));
}

const line = (s) => `  { id: ${q(s.id)}, family: ${q(s.family)}, no: ${s.no}, name: ${JSON.stringify(s.name)}, mat: ${q(s.mat)}, need: ${s.need}, k: ${s.k}${s.k2 ? `, k2: ${s.k2}` : ''}${s.speed ? `, speed: ${s.speed}` : ''}, mods: { ${Object.entries(s.mods).map(([k, v]) => `${/^\w+$/.test(k) ? k : q(k)}: ${v}`).join(', ')} } },`;
writeFileSync(ROOT + 'src/lib/shapesdata.ts', `// Written by scripts/shapes/gen.mjs from scripts/shapes/data.mjs. Do not change it by hand. lib/shapes.ts explains it.\n// i18n:skip (the names are game content: lib/i18n puts them together)
import type { Shape } from './shapes';
/** The first word of a name, by material and tier: "Copper" Sabre. It says what the body is made of. */
export const WORDS: Record<string, string[]> = {
${Object.entries(WORDS).map(([m, ws]) => `  ${m}: ${JSON.stringify(ws.map((w) => w[0]))},`).join('\n')}
};
export const SHAPES: Shape[] = [
${list.map(line).join('\n').replace(/\{\s+\}/g, '{}')}
];
`);
console.log(`${list.length} shapes in ${new Set(list.map((s) => s.family)).size} families`);
