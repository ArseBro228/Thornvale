#!/usr/bin/env -S npx tsx
// v0.29.9: lays out every place that has no saved spot yet and prints a migration that saves them.
//
//   TEST_DB_URL=postgres://... npx tsx scripts/placegen.ts > supabase/migrations/NNNN_place_spots.sql
//   ... --rows prints only the rows (for a generator that puts them into its own migration)
//
// The database must hold every migration before the new one. The layout is the client's own (src/lib/layout.ts),
// on the land outlines the client draws today (same points, same sea, same Voronoi cells as WorldMap.svelte), so
// the places land where players already see them before the spots are saved. Spots that are saved are kept
// (insert ... on conflict do nothing): a later run only adds the places that are new.
import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import pg from 'pg';
import { farPoints } from '../src/lib/farlands.ts';
import { inside, type Pt } from '../src/lib/mapgeo.ts';
import { fitSpot, landShapes, landUnit, layoutLand, shrink, spotOf, STEP, TOWN_R, type SpotItem } from '../src/lib/layout.ts';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const url = process.env.TEST_DB_URL;
if (!url) throw new Error('Set TEST_DB_URL to a database with every earlier migration');
const db = new pg.Client({ connectionString: url });
await db.connect();
const q = async <T>(s: string) => (await db.query(s)).rows as T[];

type R = { id: string; x: number; y: number; open: boolean; water: boolean; continent: string | null; side: string | null };
const regions = (await q<R>('select id, x::float8 x, y::float8 y, open, coalesce(water, false) water, continent, side from public.regions')).map((r) => r);
const zones = await q<{ id: string; region: string | null; settlement: number | null; city: boolean | null; trade: string | null; water: string | null; gather: string | null; dungeon: string | null; floor: number | null }>(
  'select id, region, settlement, city, trade, water, gather, dungeon, floor from public.zones');
const bosses = new Set((await q<{ zone_id: string }>("select distinct zone_id from public.monsters where kind = 'boss'")).map((m) => m.zone_id));
const entry = new Map((await q<{ id: string; entry: string }>('select id, entry from public.dungeons')).map((d) => [d.id, d.entry]));
const have = await q<{ key: string; dx: number; dy: number }>(
  "select key, dx::float8 dx, dy::float8 dy from public.place_spots").catch(() => [] as { key: string; dx: number; dy: number }[]);
await db.end();

// The land outlines, as WorldMap.svelte draws them (the round world and its continents across the sea).
if (!regions.some((r) => r.side)) throw new Error('Only the round world is supported');
const shapes = landShapes(regions);

// The places of each land, by the same rules as areasOf() in src/lib/areas.ts.
const byLand = new Map<string, SpotItem[]>();
const add = (land: string, it: SpotItem) => byLand.set(land, [...(byLand.get(land) ?? []), it]);
for (const z of [...zones].sort((a, b) => (a.id < b.id ? -1 : 1))) {
  if (!z.region || z.settlement) continue;
  if (z.dungeon) {
    if ((z.floor ?? 1) !== 1) continue;
    add(z.region, { key: `dungeon:${z.dungeon}`, type: 'dungeon', parent: entry.get(z.dungeon) ?? null });
  } else if (z.city) add(z.region, { key: z.id, type: 'city' });
  else if (z.trade) add(z.region, { key: z.id, type: 'village' });
  else if (z.gather) add(z.region, { key: z.id, type: 'gather' });
  else {
    add(z.region, { key: z.id, type: 'hunt' });
    if (bosses.has(z.id)) add(z.region, { key: `${z.id}:lair`, type: 'lair', parent: z.id });
  }
}

// --shore (v0.36.6): fishing places in the sea, harbour cities and harbour villages are new places that belong at the water's edge.
// They are placed first, as near to the sea as the places already there allow; the rest is laid out around them as always.
const shore = process.argv.includes('--shore');
const wet = new Map(zones.map((z) => [z.id, z.water]));
const landPoints: Pt[] = [...regions.map((r) => [r.x, r.y] as Pt), ...farPoints(regions).map((f) => [f.x, f.y] as Pt)].map(([x, y]) => [x * STEP, y * STEP]);
/** The sides of a land that lie on the sea: beyond them (mirrored) stands no other land. */
function seaSides(anchor: Pt, poly: Pt[]): [Pt, Pt][] {
  return poly.map((a, i) => [a, poly[(i + 1) % poly.length]] as [Pt, Pt]).filter(([a, b]) => {
    const dx = b[0] - a[0], dy = b[1] - a[1], n = dx * dx + dy * dy;
    if (n < 4) return false;
    const t = ((anchor[0] - a[0]) * dx + (anchor[1] - a[1]) * dy) / n, m: Pt = [2 * (a[0] + dx * t) - anchor[0], 2 * (a[1] + dy * t) - anchor[1]];
    return !landPoints.some((p) => Math.hypot(p[0] - m[0], p[1] - m[1]) < 1);
  });
}
function byTheSea(land: string, anchor: Pt, poly: Pt[], items: SpotItem[]) {
  const sides = seaSides(anchor, poly);
  if (!sides.length) return;
  const u = landUnit(poly), keep = shrink(poly, 0.86), xs = poly.map((p) => p[0]), ys = poly.map((p) => p[1]);
  const toSea = (p: Pt) => Math.min(...sides.map(([a, b]) => {
    const dx = b[0] - a[0], dy = b[1] - a[1], t = Math.max(0, Math.min(1, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / (dx * dx + dy * dy)));
    return Math.hypot(p[0] - a[0] - dx * t, p[1] - a[1] - dy * t);
  }));
  const isPort = (it: SpotItem) => it.type === 'city' || (it.type === 'village' && land.startsWith('il_'));
  for (const it of [...items].sort((a, b) => +isPort(b) - +isPort(a))) {
    if (saved.has(it.key) || !(isPort(it) || wet.get(it.key) === 'sea')) continue;
    const room = it.type === 'city' ? TOWN_R + 1.7 : 2.6, harbour = items.find((o) => isPort(o) && o !== it && saved.has(o.key));
    let best: Pt | null = null, score = -Infinity;
    for (let x = Math.min(...xs); x <= Math.max(...xs); x += u / 3)
      for (let y = Math.min(...ys); y <= Math.max(...ys); y += u / 3) {
        if (!inside([x, y], keep)) continue;
        let tight = 0, near = 0;
        for (const o of items) {
          const d = saved.get(o.key);
          if (!d) continue;
          const q = fitSpot(anchor, poly, d), far = Math.hypot(q[0] - x, q[1] - y) / u;
          tight = Math.max(tight, (o.type === 'city' ? TOWN_R + 0.9 : room) - far);
          if (o === harbour) near = far;
        }
        const s = -Math.max(0, tight) * 3 - (toSea([x, y]) / u) * (isPort(it) ? 1 : 2) - near * 0.25;
        if (s > score) [score, best] = [s, [x, y]];
      }
    if (!best) continue;
    const d = spotOf(anchor, best);
    saved.set(it.key, d);
    rows.push(`(${lit(it.key)}, ${lit(land)}, ${d[0]}, ${d[1]})`);
  }
}

const saved = new Map<string, [number, number]>(have.map((h) => [h.key, [h.dx, h.dy]]));
const rows: string[] = [];
const lit = (s: string) => `'${s.replace(/'/g, "''")}'`;
regions.forEach((r) => {
  const items = byLand.get(r.id);
  if (!items || r.water || !r.open) return;
  const anchor: Pt = [r.x * STEP, r.y * STEP];
  if (shore) byTheSea(r.id, anchor, shapes.get(r.id)!, items);
  const at = layoutLand(anchor, shapes.get(r.id)!, items, saved);
  for (const it of items) {
    if (saved.has(it.key)) continue;
    const [dx, dy] = spotOf(anchor, at.get(it.key)!);
    rows.push(`(${lit(it.key)}, ${lit(r.id)}, ${dx}, ${dy})`);
  }
});

if (process.argv.includes('--rows')) {
  process.stdout.write(rows.join(',\n') + '\n');
  process.exit(0);
}
const body = readFileSync(join(root, 'scripts/placegen-body.sql'), 'utf8');
const out: string[] = [
  '-- v0.29.9: every place inside a land gets a saved spot, so a change to the world map no longer reshuffles them.',
  '-- Generated by scripts/placegen.ts (hand-written part: scripts/placegen-body.sql); do not edit by hand.',
  '-- Re-runnable: saved spots are never moved (on conflict do nothing).',
  '',
  body.trim(),
  '',
  `-- ${rows.length} places laid out by src/lib/layout.ts on the world map of today.`,
];
for (let i = 0; i < rows.length; i += 500)
  out.push(`insert into public.place_spots (key, region, dx, dy) values\n  ${rows.slice(i, i + 500).join(',\n  ')}\non conflict (key) do nothing;`);
process.stdout.write(out.join('\n') + '\n');
