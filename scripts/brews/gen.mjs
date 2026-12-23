#!/usr/bin/env node
// v0.38.7: writes the forms and herbs of data.mjs into supabase/migrations/0295_brews.sql, between ">>> brews" and "<<< brews", and into src/lib/brewsdata.ts.
//   node scripts/brews/gen.mjs
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { forms, herbs, NUM, STEMS } from './data.mjs';

const ROOT = fileURLToPath(new URL('../../', import.meta.url));
const q = (s) => (s === null ? 'null' : `'${String(s).replace(/'/g, "''")}'`);
const F = forms(), H = herbs();
const sql = `insert into public.brew_forms (id, family, no, name, need, k, heal, mana, atk, ward, crit, turns, out, cost, blurb) values
${F.map((f) => `  (${[q(f.id), q(f.family), f.no, q(f.name), f.need, f.k, ...NUM.map((n) => f[n]), f.out, f.cost, q(f.blurb)].join(', ')})`).join(',\n')}
on conflict (id) do update set family = excluded.family, no = excluded.no, name = excluded.name, need = excluded.need, k = excluded.k, heal = excluded.heal, mana = excluded.mana, atk = excluded.atk,
  ward = excluded.ward, crit = excluded.crit, turns = excluded.turns, out = excluded.out, cost = excluded.cost, blurb = excluded.blurb;
insert into public.herbs (id, tier, heal, mana, atk, ward, crit, turns, blast, virtue) values
${H.map((h) => `  (${[q(h.id), h.tier, ...NUM.map((n) => h[n]), q(h.blast), q(h.virtue)].join(', ')})`).join(',\n')}
on conflict (id) do update set tier = excluded.tier, heal = excluded.heal, mana = excluded.mana, atk = excluded.atk, ward = excluded.ward, crit = excluded.crit, turns = excluded.turns, blast = excluded.blast,
  virtue = excluded.virtue;
update public.consumables c set stem = x.stem from (values
${Object.entries(STEMS).map(([id, [en]]) => `  (${q(id)}, ${q(en.replace(' {0}', ''))})`).join(',\n')}
) x(id, stem) where c.id = x.id and c.stem is distinct from x.stem;`;
const out = ROOT + 'supabase/migrations/0295_brews.sql', src = readFileSync(out, 'utf8');
const A = '-- >>> brews (written by scripts/brews/gen.mjs)\n', B = '\n-- <<< brews', a = src.indexOf(A), b = src.indexOf('-- <<< brews');
if (a < 0 || b < 0) throw new Error('no place for the brews in ' + out);
writeFileSync(out, src.slice(0, a + A.length) + sql + B + src.slice(b + B.length - 1));

const num = (x) => NUM.filter((n) => x[n]).map((n) => `, ${n}: ${x[n]}`).join('');
writeFileSync(ROOT + 'src/lib/brewsdata.ts', `// Written by scripts/brews/gen.mjs from scripts/brews/data.mjs. Do not change it by hand. lib/brews.ts explains it.
// i18n:skip (the names are game content: lib/i18n puts them together)
import type { BrewForm, Herb } from './brews';
/** The word a brew lends to its forms: "Healing" Cordial. */
export const STEMS: Record<string, string> = {
${Object.entries(STEMS).map(([id, [en]]) => `  ${id}: ${JSON.stringify(en.replace(' {0}', ''))},`).join('\n')}
};
export const FORMS: BrewForm[] = [
${F.map((f) => `  { id: ${q(f.id)}, family: ${q(f.family)}, no: ${f.no}, name: ${JSON.stringify(f.name)}, need: ${f.need}, k: ${f.k}${num(f)}${f.out > 1 ? `, out: ${f.out}` : ''}${f.cost > 1 ? `, cost: ${f.cost}` : ''}, blurb: ${JSON.stringify(f.blurb)} },`).join('\n')}
];
export const HERBS: Herb[] = [
${H.map((h) => `  { id: ${q(h.id)}, name: ${JSON.stringify(h.name)}, tier: ${h.tier}${num(h)}${h.blast ? `, blast: ${q(h.blast)}` : ''}, virtue: ${q(h.virtue)} },`).join('\n')}
];
`);
console.log(`${F.length} forms, ${H.length} herbs, ${Object.keys(STEMS).length} brews`);
