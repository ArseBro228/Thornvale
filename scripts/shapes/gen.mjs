#!/usr/bin/env node
// v0.38.0: writes the shapes of data.mjs into their migrations (weapons and shields 0289, armor 0290, jewelry 0291, tools, bags, camp gear and arrows 0293), between ">>> shapes" and "<<< shapes", and into src/lib/shapesdata.ts.
//   node scripts/shapes/gen.mjs
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { ARMOR, ARROWS, BAGS, CAMP, JEWELRY, rows, TOOLS, WEAPONS, WORDS } from './data.mjs';

const ROOT = fileURLToPath(new URL('../../', import.meta.url));
const FILES = [['0289_shapes.sql', WEAPONS, ['metal', 'wood', 'hide']], ['0290_armor_shapes.sql', ARMOR, ['plate', 'scale', 'cloth']], ['0291_jewels.sql', JEWELRY, ['gem', 'carved']], ['0293_tools.sql', { ...TOOLS, ...BAGS, ...CAMP, ...ARROWS }, ['tool', 'arrow']]];
const q = (s) => `'${String(s).replace(/'/g, "''")}'`;
const list = rows();

for (const [file, families, mats] of FILES) {
  const two = file.startsWith('0293');   // k2: the second number of belts and backpacks
  const out = ROOT + 'supabase/migrations/' + file, part = list.filter((x) => families[x.family]);
  const sql = `insert into public.shape_words (mat, tier, word) values
${mats.map((m) => '  ' + WORDS[m].map(([en], i) => `(${q(m)}, ${i + 1}, ${q(en)})`).join(', ')).join(',\n')}
on conflict (mat, tier) do update set word = excluded.word;
insert into public.shapes (id, family, no, name, mat, need, k, ${two ? 'k2, ' : ''}speed, mods) values
${part.map((s) => `  (${[q(s.id), q(s.family), s.no, q(s.name), q(s.mat), s.need, s.k, ...(two ? [s.k2 ?? 'null'] : []), s.speed, q(JSON.stringify(s.mods))].join(', ')})`).join(',\n')}
on conflict (id) do update set family = excluded.family, no = excluded.no, name = excluded.name, mat = excluded.mat, need = excluded.need, k = excluded.k, ${two ? 'k2 = excluded.k2, ' : ''}speed = excluded.speed, mods = excluded.mods;`;
  const src = readFileSync(out, 'utf8'), A = '-- >>> shapes (written by scripts/shapes/gen.mjs)\n', B = '\n-- <<< shapes';
  const a = src.indexOf(A), b = src.indexOf('-- <<< shapes');
  if (a < 0 || b < 0) throw new Error('no place for the shapes in ' + out);
  writeFileSync(out, src.slice(0, a + A.length) + sql + B + src.slice(b + B.length - 1));
}

const line = (s) => `  { id: ${q(s.id)}, family: ${q(s.family)}, no: ${s.no}, name: ${JSON.stringify(s.name)}, mat: ${q(s.mat)}, need: ${s.need}, k: ${s.k}${s.k2 ? `, k2: ${s.k2}` : ''}${s.speed ? `, speed: ${s.speed}` : ''}, mods: { ${Object.entries(s.mods).map(([k, v]) => `${/^\w+$/.test(k) ? k : q(k)}: ${v}`).join(', ')} } },`;
writeFileSync(ROOT + 'src/lib/shapesdata.ts', `// Written by scripts/shapes/gen.mjs from scripts/shapes/data.mjs. Do not change it by hand. lib/shapes.ts explains it.\n// i18n:skip (the names are game content: lib/i18n puts them together)
import type { Shape } from './shapes';
/** The first word of a name, by material and tier: "Bronze" Sabre. */
export const WORDS: Record<string, string[]> = {
${Object.entries(WORDS).map(([m, ws]) => `  ${m}: ${JSON.stringify(ws.map((w) => w[0]))},`).join('\n')}
};
export const SHAPES: Shape[] = [
${list.map(line).join('\n').replace(/\{\s+\}/g, '{}')}
];
`);
console.log(`${list.length} shapes in ${new Set(list.map((s) => s.family)).size} families`);
