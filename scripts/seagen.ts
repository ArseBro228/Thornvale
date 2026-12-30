#!/usr/bin/env -S npx tsx
// v0.36.7: cuts the sea into waters, the areas a ship crosses one by one: small near the coasts, wide on the open ocean.
//
//   TEST_DB_URL=postgres://postgres:postgres@127.0.0.1:54329/postgres npx tsx scripts/seagen.ts          prints the rows for the migration
//   ... npx tsx scripts/seagen.ts --check                                                                 what lies where, no rows
//
// v0.45.4: the ocean grew. A water that is already in the game keeps its number and its name (ships, wrecks and heroes at sea hold the number) and moves
// with the coast beside it: src/lib/oldworld.json has the points of the lands before they moved. Waters nobody had yet get the numbers after the last one.
// Run it on a database with every land in it at its new place and the old waters still there; --write puts the rows into scripts/rivers/waters.txt.
import { readFileSync, writeFileSync } from 'node:fs';
import pg from 'pg';
import { FAR_RIM, farPoints } from '../src/lib/farlands';
import { cellsNear, circleOutline, type Pt } from '../src/lib/mapgeo';
import { ABOUT, NOUNS, ROADS, WORDS } from './ships/seawords.mjs';

type Land = { id: string; name: string; x: number; y: number; water: boolean; continent: string | null; level: number; entry: boolean };
const db = new pg.Client({ connectionString: process.env.TEST_DB_URL ?? 'postgres://postgres:postgres@127.0.0.1:54329/postgres' });
await db.connect();
const lands: Land[] = (await db.query('select id, name, x::float8 x, y::float8 y, coalesce(water, false) water, continent, coalesce(min_level, 1) as level, open and entry is not null as entry from public.regions order by id')).rows;
type Old = { id: number; name: string; about: string; x: number; y: number; level: number; kind: number; shore: string[] };
// The old waters may stand in another database (OLD_DB_URL): the one without the migration that is being written.
const before0 = process.env.OLD_DB_URL ? new pg.Client({ connectionString: process.env.OLD_DB_URL }) : db;
if (before0 !== db) await before0.connect();
const old: Old[] = (await before0.query("select w.id, z.name, z.description about, w.x::float8 x, w.y::float8 y, w.level, w.kind, w.shore from public.sea_waters w join public.zones z on z.id = 'sea_' || w.id order by w.id")).rows;
if (before0 !== db) await before0.end();
await db.end();

const far = farPoints(lands).map((f) => ({ id: f.id, x: f.x, y: f.y }));
const dry = [...lands.filter((l) => !l.water), ...far];
const D = dry.map((l) => [l.x, l.y] as Pt), sound = lands.filter((l) => l.water).map((l) => [l.x, l.y] as Pt);
const dist = (a: Pt, b: Pt) => Math.hypot(a[0] - b[0], a[1] - b[1]);
const near = (p: Pt) => D.reduce((m, q) => Math.min(m, dist(p, q)), 9e9);
/** Inside the round world there is no sea, only the Hearth Sound around the isle, and ships have no business there. */
const inland = (p: Pt) => Math.hypot(...p) < 35.3 && !sound.some((q) => dist(q, p) < 1.5);
let sd = 9;
const rnd = () => ((sd = (Math.imul(sd ^ (sd >>> 15), sd | 1) + 0x6d2b79f5) | 0), ((sd ^ (sd >>> 14)) >>> 0) / 4294967296);

const cand: [Pt, number][] = [];
for (let y = -FAR_RIM; y <= FAR_RIM; y += 0.5)
  for (let x = -FAR_RIM; x <= FAR_RIM; x += 0.5) {
    const p: Pt = [x + (rnd() - 0.5) * 0.3, y + (rnd() - 0.5) * 0.3];
    if (Math.hypot(...p) > FAR_RIM - 1.6) continue;
    const c = near(p);
    if (c >= 1.75 && !inland(p)) cand.push([p, c]);
  }
cand.sort((a, b) => a[1] - b[1]);
const kept: [Pt, number][] = [];
for (const [p, c] of cand) {
  const s = Math.min(6.2, 2.1 + Math.max(0, c - 1.75) * 0.75);
  if (!kept.some((q) => dist(q[0], p) < Math.min(s, q[1] + 0.6))) kept.push([p, s]);
}
const P = kept.map((q) => q[0]);
const ring = circleOutline(0, 0, FAR_RIM, 160);
// Two rounds of evening out: every water moves towards the middle of its own area.
for (let k = 0; k < 2; k++) {
  const cs = cellsNear([...P, ...D], ring, 9);
  P.forEach((p, i) => {
    const g = cs[i].poly;
    if (g.length < 3) return;
    let a = 0, x = 0, y = 0;
    g.forEach(([x0, y0], j) => { const [x1, y1] = g[(j + 1) % g.length], w = x0 * y1 - x1 * y0; a += w; x += (x0 + x1) * w; y += (y0 + y1) * w; });
    const n: Pt = [p[0] + (x / (3 * a) - p[0]) * 0.6, p[1] + (y / (3 * a) - p[1]) * 0.6];
    if (near(n) > 1.6) { p[0] = n[0]; p[1] = n[1]; }
  });
}
const cs = cellsNear([...P, ...D], ring, 9);
const nb = P.map((_, i) => cs[i].across.map((j, k) => {
  if (j < 0 || j >= P.length) return -1;
  return dist(cs[i].poly[k], cs[i].poly[(k + 1) % cs[i].poly.length]) > 0.45 ? j : -1;
}).filter((j) => j >= 0));
const shore = P.map((_, i) => [...new Set(cs[i].across.map((j, k) => (j >= P.length && dist(cs[i].poly[k], cs[i].poly[(k + 1) % cs[i].poly.length]) > 0.3 ? j - P.length : -1)).filter((j) => j >= 0))]
  .map((j) => dry[j].id));
// One sea: only the biggest connected part stays.
let one = new Set<number>();
for (let i = 0; i < P.length; i++) {
  if (one.has(i)) continue;
  const t = new Set([i]), st = [i];
  while (st.length) for (const j of nb[st.pop()!]) if (!t.has(j)) { t.add(j); st.push(j); }
  if (t.size > one.size) one = t;
}
// Numbered from the middle outwards, so that a number says something.
const keep = [...one].sort((a, b) => Math.hypot(...P[a]) - Math.hypot(...P[b]));
// The old waters first: each takes the free new one nearest to where its coast has carried it, the closest pairs first.
const was = JSON.parse(readFileSync(new URL('../src/lib/oldworld.json', import.meta.url), 'utf8')) as Record<string, Pt>;
const moved = lands.filter((l) => was[l.id]).map((l) => ({ p: was[l.id], d: [l.x - was[l.id][0], l.y - was[l.id][1]] as Pt }));
const carried = (p: Pt): Pt => {
  const n = moved.map((m) => [dist(m.p, p), m.d] as const).sort((a, b) => a[0] - b[0]).slice(0, 4), sum = n.reduce((a, [q]) => a + 1 / (q * q), 0);
  return [0, 1].map((i) => p[i] + n.reduce((a, [q, d]) => a + d[i] / (q * q), 0) / sum) as Pt;
};
const at = new Map<number, number>(), done = new Set<number>();
for (const [, o, k] of old.flatMap((o) => { const c = carried([o.x, o.y]); return keep.map((k) => [dist(P[k], c) - (o.shore.some((s) => shore[k].includes(s)) ? 1 : 0), o.id, k] as const); }).sort((a, b) => a[0] - b[0])) {
  if (done.has(o) || at.has(k)) continue;
  done.add(o); at.set(k, o);
}
if (done.size < old.length) throw new Error(`only ${done.size} of ${old.length} old waters found a place`);
let next = Math.max(0, ...old.map((o) => o.id));
for (const k of keep) if (!at.has(k)) at.set(k, ++next);
keep.sort((a, b) => at.get(a)! - at.get(b)!);
/** 1 home waters, 2 the outer ocean, 3 the dark water before the Sunless Coast, 4 the edge of the world before Worldsend: as before, and a new water is like the old one nearest to it. */
const kinds = new Map(old.map((o) => [o.id, o.kind])), oldAt = keep.filter((k) => kinds.has(at.get(k)!)).map((k) => [P[k], kinds.get(at.get(k)!)!] as const);
/** ... but before Worldsend it is always the edge of the world, for the strongest ships, before the Sunless Coast the dark water, and around Whalefall never home water. */
const least = (i: number) => Math.max(...shore[i].map((s) => (s.startsWith('we_') ? 4 : s.startsWith('sl_') ? 3 : s.startsWith('wf_') ? 2 : 1)), 1);
const kindOf = (i: number) => Math.max(least(i), like(i));
const like = (i: number) => kinds.get(at.get(i)!) ?? oldAt.reduce((m, o) => (dist(o[0], P[i]) < dist(m[0], P[i]) ? o : m))[1];
/** Lands with a place where a boat can be pulled up: not the sealed ones, and not the far lands before they open. */
const landing = new Set(lands.filter((l) => l.entry).map((l) => l.id));
// On the far lands a boat goes ashore only where it always did.
const ever = new Set(old.flatMap((o) => o.shore));
for (const l of lands) if (['whalefall', 'sunless', 'worldsend'].includes(l.continent ?? '') && !ever.has(l.id)) landing.delete(l.id);
export const waters = keep.map((i) => ({ id: at.get(i)!, x: P[i][0], y: P[i][1], kind: kindOf(i), near: nb[i].map((j) => at.get(j)!).filter(Boolean).sort((a, b) => a - b), shore: shore[i].filter((s) => landing.has(s)),
  poly: cs[i].poly.flat() }));

// A land beyond the mainland where a boat could be pulled up still has its shore, however little of it the map draws now.
const some = new Set(waters.flatMap((w) => w.shore));
for (const id of new Set(old.flatMap((o) => o.shore))) {
  const l = lands.find((x) => x.id === id);
  if (!l || some.has(id) || (!l.continent && Math.hypot(l.x, l.y) < 33.5)) continue;
  const w = waters.reduce((m, x) => (dist([x.x, x.y], [l.x, l.y]) < dist([m.x, m.y], [l.x, l.y]) ? x : m));
  if (dist([w.x, w.y], [l.x, l.y]) < (l.continent ? 8 : 4.5)) w.shore.push(id);
}

// ---- Names. The waters before a port are its Roads, waters by an island carry the island's name, and the rest of the sea is divided into stretches of three or four
// waters that share a word: "Gull Reach", "Gull Bight".
const PORTS: Record<string, string> = { kl_kald_glaciers: 'Kaldhavn', kl_mournblight: 'Bellquay', kl_goldshard: 'Lionhaven', cinder_fields: 'Cindermouth', kl_bracken_old_groves: 'Mosshithe',
  kl_holy_shrines: 'Bannerhaven', varrow_landing_land: 'Varrow Landing', dustwater_land: 'Dustwater', last_wharf_land: 'Last Wharf' };
const byId = new Map(waters.map((w) => [w.id, w])), landOf = new Map(lands.map((l) => [l.id, l]));
const named = new Map<number, string>(old.map((o) => [o.id, o.name])), used = new Set<string>(old.map((o) => o.name));
const give = (id: number, word: string, kind: number, from = 0) => {
  const ns = NOUNS[kind];
  for (let i = 0; i < ns.length; i++) { const nm = `${word} ${ns[(from + i) % ns.length][0]}`; if (!used.has(nm)) { used.add(nm); named.set(id, nm); return true; } }
  return false;
};
for (const w of waters) { const p = w.shore.find((s) => PORTS[s]); if (p && !named.has(w.id) && !used.has(`${PORTS[p]} ${ROADS[0]}`)) { const nm = `${PORTS[p]} ${ROADS[0]}`; used.add(nm); named.set(w.id, nm); } }
for (const w of waters) {
  if (named.has(w.id)) continue;
  // The island with the fewest names so far.
  const isl = w.shore.map((s) => landOf.get(s)).filter((l): l is Land => !!l?.continent?.startsWith('isle_')).map((l) => l.name.replace(/^The /, ''))
    .map((nm) => [nm, [...used].filter((u) => u.startsWith(nm + ' ')).length] as const).sort((a, b) => a[1] - b[1])[0];
  if (isl && isl[1] < 3) give(w.id, isl[0], w.kind === 2 ? 2 : 1, w.id);
}
for (const k of [1, 2, 3, 4]) {
  let wi = 0;
  const free = waters.filter((w) => w.kind === k && !named.has(w.id)), size = Math.max(3, Math.ceil(free.length / WORDS[k].length) + 1);
  for (const w of free) {
    if (named.has(w.id)) continue;
    const grp = [w.id], q = [w.id];
    while (q.length && grp.length < size) for (const j of byId.get(q.shift()!)!.near) if (grp.length < size && !grp.includes(j) && !named.has(j) && byId.get(j)!.kind === k) { grp.push(j); q.push(j); }
    for (const id of grp) while (!give(id, WORDS[k][wi % WORDS[k].length][0], k, id)) wi++;
    wi++;
  }
}
/** The level of the fish: as before, or that of the two nearest lands, harder far out. */
const level = (w: (typeof waters)[number]) => {
  const o = old.find((o) => o.id === w.id);
  if (o && o.kind === w.kind) return o.level;
  const l = lands.filter((x) => !x.water).map((x) => [dist([x.x, x.y], [w.x, w.y]), x.level] as const).sort((a, b) => a[0] - b[0]).slice(0, 2);
  const m = (l[0][1] + l[1][1]) / 2;
  return Math.round(w.kind === 1 ? Math.max(5, Math.min(55, m)) : w.kind === 2 ? Math.max(35, Math.min(70, m)) : 70);
};

if (process.argv.includes('--check')) {
  const by = new Map(waters.map((w) => [w.id, w]));
  console.log(`${waters.length} waters, ${[1, 2, 3, 4].map((k) => waters.filter((w) => w.kind === k).length).join(' / ')} by kind, ${(waters.reduce((a, w) => a + w.near.length, 0) / waters.length).toFixed(1)} ways out of each`);
  // From each port: how far the islands are, and what kind of water lies on the easiest way.
  const PORTS = ['kl_kald_glaciers', 'kl_mournblight', 'kl_goldshard', 'cinder_fields', 'kl_bracken_old_groves', 'kl_holy_shrines', 'varrow_landing_land', 'dustwater_land', 'last_wharf_land'];
  const touch = (id: string) => waters.filter((w) => w.shore.includes(id)).map((w) => w.id);
  for (const p of PORTS) console.log(p, touch(p).map((i) => `${i}:${by.get(i)!.kind}`).join(' '));
  const isles = lands.filter((l) => l.continent?.startsWith('isle_'));
  for (const g of [...new Set(isles.map((l) => l.continent))]) {
    const ls = isles.filter((l) => l.continent === g), goal = new Set(ls.flatMap((l) => touch(l.id)));
    const no = ls.filter((l) => !touch(l.id).length).map((l) => l.name);
    let best = '';
    for (const max of [1, 2, 3]) {
      const dst = new Map<number, number>(); const from = new Map<number, string>();
      for (const p of PORTS) for (const i of touch(p)) if (by.get(i)!.kind <= max) { dst.set(i, 0); from.set(i, p); }
      const todo = [...dst.keys()];
      while (todo.length) { todo.sort((a, b) => dst.get(a)! - dst.get(b)!); const i = todo.shift()!; for (const j of by.get(i)!.near) { const w = by.get(j)!; if (w.kind > max) continue; const d = dst.get(i)! + dist([w.x, w.y], [by.get(i)!.x, by.get(i)!.y]); if (d < (dst.get(j) ?? 9e9)) { dst.set(j, d); from.set(j, from.get(i)!); todo.push(j); } } }
      const hit = [...goal].filter((i) => dst.has(i)).sort((a, b) => dst.get(a)! - dst.get(b)!)[0];
      if (hit) { best = `kind ${max}: ${dst.get(hit)!.toFixed(1)} miles from ${from.get(hit)}`; const all = ls.filter((l) => touch(l.id).some((i) => dst.has(i))).length; best += `, ${all}/${ls.length} islands`; if (all === ls.length - no.length) break; }
    }
    console.log(g, best, no.length ? `no shore: ${no.join(', ')}` : '');
  }
  const now = new Set(waters.flatMap((w) => w.shore)), lost = [...new Set(old.flatMap((o) => o.shore))].filter((s) => !now.has(s));
  console.log(`${lost.length} lands lost their shore: ${lost.map((s) => `${s} ${was[s]?.map((v) => v.toFixed(1))} > ${landOf.get(s)?.x},${landOf.get(s)?.y}`).join('; ')}`);
  const m = new Map<string, number>(); for (const v of named.values()) m.set(v, (m.get(v) ?? 0) + 1);
  console.log(`${named.size} names, ${[...m.values()].filter((v) => v > 1).length} twice; e.g. ${waters.filter((_, i) => i % 40 === 3).map((w) => `${named.get(w.id)} (${level(w)})`).join(', ')}`);
} else {
  const q = (s: string) => `'${s.replace(/'/g, "''")}'`, n = (v: number) => String(+v.toFixed(2));
  const before = new Map(old.map((o) => [o.id, o]));
  const rows = (waters.map((w) => `  (${w.id}, ${q(named.get(w.id)!)}, ${q(before.get(w.id)?.about ?? ABOUT[w.kind][w.id % ABOUT[w.kind].length][0])}, ${level(w)}, ${n(w.x)}, ${n(w.y)}, ${w.kind}, '{${w.near.join(',')}}', ${q(`{${w.shore.join(',')}}`)}, '{${w.poly.map(n).join(',')}}')`).join(',\n'));
  if (process.argv.includes('--write')) {
    writeFileSync(new URL('./rivers/waters.txt', import.meta.url), rows + '\n');
    console.log(`${waters.length} waters, ${old.length} of them old`);
  } else console.log(rows);
}
