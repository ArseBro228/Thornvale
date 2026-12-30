#!/usr/bin/env node
// The nodes of the try-out page (tryout/): what the migrations of this branch make of public.perks, without empty fields.
//   node scripts/tryout-data.mjs perks.json subclasses.json roles.json > tryout/public/nodes.json
import { readFileSync } from 'node:fs';
const [perks, subclasses, roles] = process.argv.slice(2).map((f) => JSON.parse(readFileSync(f, 'utf8')));
const lean = (o) => Object.fromEntries(Object.entries(o).filter(([k, v]) => v !== null && !(k === 'req_level' && v === 1) && !['tier', 'effect', 'per_rank', 'max_rank', 'sort'].includes(k) && !(Array.isArray(v) && !v.length)));
const seen = perks.filter((p) => !['deathless', 'tidecaller', 'unwritten'].includes(p.start_class ?? p.req_start));
console.log(JSON.stringify({ perks: seen.map((p) => lean({ ...p, x: Number(p.x), y: Number(p.y) })), subclasses, roles }));
