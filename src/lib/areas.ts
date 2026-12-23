// v0.12.6: the region layer of the unified map. Every land is split into areas, built only from what
// the land already has: each hunting place, a lair for its bosses, each gathering place and the city.
// An area is a place on the server (a zone); a lair is the boss corner of its hunting place, so walking
// between a hunting place and its lair is free.
import { artSlug, artUrl } from './art';
import { englishOf } from './i18n/index.svelte';
import { END_ART } from './endart';
import { SUN_ART } from './sunart';
import { WHALE_ART } from './whaleart';
import { cells, rng, seedOf, wobblyPath, type Pt } from './mapgeo';
import type { Monster, Zone, ZonePath } from './types';
import { DISTRICTS, districtOf, type CitySpot, type District } from './city.svelte';
import { cityWards, plotPolys, plotRadius, wardSeats } from './plots';
import { clearing, clearingPath, clearingR, landUnit, layoutLand, STEP, TOWN_R, type SpotItem } from './layout';

export type AreaType = 'hunt' | 'lair' | 'gather' | 'city' | 'settlement' | 'dungeon' | 'village' | /** v0.37.2: a water, in no land */ 'sea';
export interface Area {
  /** Unique key: the zone id, or `<zone>:lair` for a boss lair. */
  key: string;
  zone: Zone;
  land: string;
  name: string;
  type: AreaType;
  level: number;
  monsters: Monster[];
  /** v0.12.7: a city is split into its districts. */
  district?: District;
  /** v0.16.6: a guild building (its id); the area is the building's own plot. */
  settlement?: number;
  /** v0.22.10: a dungeon (its id). One area for the whole stair: `zone` is its first floor, `floors` all of them. */
  dungeon?: string;
  floors?: Zone[];
}
export interface AreaCell {
  area: Area;
  poly: Pt[];
  d: string;
  /** Where the area's marker sits (the middle of its cell). */
  c: Pt;
}

// v0.21.0: with 900+ places and 1,600+ monsters, scanning every list for every land took seconds on phones.
// The lists are indexed once per array (the arrays are replaced, never changed in place, when they reload).
const byKey = new WeakMap<object, Map<string, unknown[]>>();
function groupBy<T>(list: T[], key: (x: T) => string | null | undefined): Map<string, T[]> {
  let m = byKey.get(list) as Map<string, T[]> | undefined;
  if (!m) {
    m = new Map();
    for (const x of list) {
      const k = key(x);
      if (k == null) continue;
      const a = m.get(k);
      if (a) a.push(x);
      else m.set(k, [x]);
    }
    byKey.set(list, m as Map<string, unknown[]>);
  }
  return m;
}
export const zonesByRegion = (zones: Zone[]) => groupBy(zones, (z) => z.region);
export const monstersByZone = (monsters: Monster[]) => groupBy(monsters, (m) => m.zone_id);

export function areasOf(landId: string, zones: Zone[], monsters: Monster[], spots: CitySpot[] = []): Area[] {
  const out: Area[] = [];
  for (const z of zonesByRegion(zones).get(landId) ?? []) {
    if (z.region !== landId || z.settlement) continue;
    if (z.dungeon) {
      // v0.22.10: every floor is a place of its own, but the map shows the dungeon once, at its way in.
      if ((z.floor ?? 1) !== 1) continue;
      const floors = (zonesByRegion(zones).get(landId) ?? []).filter((f) => f.dungeon === z.dungeon).sort((a, b) => (a.floor ?? 0) - (b.floor ?? 0));
      const ms = (monstersByZone(monsters).get(z.id) ?? []).filter((m) => m.kind === 'normal' || m.kind === 'boss');
      out.push({ key: `dungeon:${z.dungeon}`, zone: z, land: landId, name: z.name.split(': ')[0], type: 'dungeon', level: z.min_level, monsters: ms, dungeon: z.dungeon, floors });
    } else if (z.city) {
      const here = groupBy(spots, (sp) => sp.city).get(z.id) ?? [];
      const ds = DISTRICTS.filter((d) => here.some((sp) => districtOf(sp) === d.id));
      if (!ds.length) out.push({ key: z.id, zone: z, land: landId, name: z.name, type: 'city', level: z.min_level, monsters: [] });
      for (const d of ds)
        out.push({ key: `${z.id}:${d.id}`, zone: z, land: landId, name: d.name, type: 'city', level: z.min_level, monsters: [], district: d.id });
    } else if (z.trade) {
      // v0.26.6: a village with a trade post.
      out.push({ key: z.id, zone: z, land: landId, name: z.name, type: 'village', level: z.min_level, monsters: [] });
    } else if (z.gather) {
      // v0.22.11: the land's ordinary monsters roam a wild site (the panel hides them while the lair is cleared).
      const roam = z.site === 'wild' && z.roam ? (monstersByZone(monsters).get(z.roam) ?? []).filter((m) => m.kind === 'normal' || m.kind === 'aggressive') : [];
      out.push({ key: z.id, zone: z, land: landId, name: z.name, type: 'gather', level: z.min_level, monsters: roam });
    } else {
      // Garrison guards (kind 'guard') are fought through settlement raids, not hunted here.
      const ms = (monstersByZone(monsters).get(z.id) ?? []).filter((m) => m.kind === 'normal' || m.kind === 'aggressive' || m.kind === 'boss');
      const boss = ms.filter((m) => m.kind === 'boss');
      out.push({ key: z.id, zone: z, land: landId, name: z.name, type: 'hunt', level: z.min_level, monsters: ms.filter((m) => m.kind !== 'boss') });
      if (boss.length)
        out.push({
          key: `${z.id}:lair`, zone: z, land: landId, type: 'lair', monsters: boss, level: Math.min(...boss.map((b) => b.level)),
          name: boss.length === 1 ? `${boss[0].name.replace(/^The /, '')}'s Lair` : `${z.name}: Lairs`,
        });
    }
  }
  return out;
}

/**
 * v0.16.6: the plots of a land's guild buildings as areas. Each stands on the spot its guild chose and
 * has its own outline (lib/plots.ts), drawn over the land's other areas.
 */
export function plotCells(
  landId: string, landPoly: Pt[], zones: Zone[],
  buildings: { id: number; region: string; type: string; level?: number; name: string; zone?: string | null; site?: string | null; x: number; y: number }[], step: number,
  avoid: Pt[] = [],
): AreaCell[] {
  // v0.22.11: works founded on a resource site stand on the site itself, not on a plot.
  const mine = buildings.filter((b) => b.region === landId && b.zone && !b.site && zones.some((z) => z.id === b.zone));
  if (!mine.length) return [];
  // A plot that would sit on top of an area's marker is drawn a little to the side of it.
  const sites = mine.map((b) => {
    let x = b.x * step, y = b.y * step;
    const R = plotRadius(b.type, b.level ?? 1);
    for (let pass = 0; pass < 3; pass++)
      for (const q of avoid) {
        const d = Math.hypot(x - q[0], y - q[1]), need = R + 17;
        if (d >= need) continue;
        const ux = d > 0.01 ? (x - q[0]) / d : 1, uy = d > 0.01 ? (y - q[1]) / d : 0;
        const nx = q[0] + ux * need, ny = q[1] + uy * need;
        if (insidePoly([nx, ny], landPoly)) { x = nx; y = ny; }
      }
    return { id: b.id, type: b.type, level: b.level ?? 1, x, y };
  });
  const polys = plotPolys(sites, landPoly);
  return mine.map((b) => {
    const zone = zones.find((z) => z.id === b.zone)!;
    return {
      area: { key: zone.id, zone, land: landId, name: b.name, type: 'settlement' as const, level: zone.min_level, monsters: [], settlement: b.id },
      poly: polys.get(b.id) ?? [], d: '', c: [sites.find((q) => q.id === b.id)!.x, sites.find((q) => q.id === b.id)!.y] as Pt,
    };
  }).filter((x) => x.poly.length >= 3);
}

/** v0.34.3: the sections of a guild city in their order around the square (plots.ts, wardSeats). */
const WARD_RING: District[] = ['market', 'hall', 'masters', 'homes', 'crafts', 'port'];
export interface CityWard { d: (typeof DISTRICTS)[number]; seat: number; spots: CitySpot[] }
/** The sections a guild city has (any number of them), each with its ward and its buildings. */
export function wardsOf(zone: string | null | undefined, spots: CitySpot[]): { n: number; list: CityWard[] } {
  const own = new Map<District, CitySpot[]>();
  for (const sp of spots) {
    if (sp.city !== zone) continue;
    const d = districtOf(sp);
    if (d !== 'square') own.set(d, [...(own.get(d) ?? []), sp]);
  }
  const ds = DISTRICTS.filter((d) => own.has(d.id));
  const { n, seat } = wardSeats(ds.map((d) => d.id), WARD_RING);
  return { n, list: ds.map((d) => ({ d, seat: seat.get(d.id)!, spots: own.get(d.id)! })) };
}
/** What the drawing of a city needs to know about its wards. */
export const wardInfo = (zone: string | null | undefined, spots: CitySpot[]) => {
  const w = wardsOf(zone, spots);
  return { n: w.n, used: w.list.map((x) => x.seat) };
};

/**
 * v0.17.0: the quarters of a guild city. Its plot is the Central Square (the gate and whatever stands
 * around it); every other district is a ward between two main streets, once a building of it is built.
 */
export function cityQuarters(plot: AreaCell, spots: CitySpot[], R: number): AreaCell[] {
  const z = plot.area.zone, { n, list } = wardsOf(z.id, spots);
  const wards = cityWards(plot.poly.map((p) => [p[0] - plot.c[0], p[1] - plot.c[1]] as Pt), R, plot.area.settlement ?? 0, n);
  return list.map(({ d, seat }) => ({
    area: { key: `${z.id}:${d.id}`, zone: z, land: plot.area.land, name: d.name, type: 'city' as const, level: z.min_level, monsters: [], district: d.id, settlement: plot.area.settlement },
    poly: wards[seat].hit.map((p) => [p[0] + plot.c[0], p[1] + plot.c[1]] as Pt), d: '', c: [plot.c[0] + wards[seat].c[0], plot.c[1] + wards[seat].c[1]] as Pt,
  }));
}

/** Is this place part of the area? A dungeon's area stands for all of its floors. */
export const inArea = (a: Area, zid: string) => a.zone.id === zid || (!!a.floors && a.floors.some((f) => f.id === zid));

export function centroid(p: Pt[]): Pt {
  let x = 0, y = 0;
  for (const q of p) { x += q[0]; y += q[1]; }
  return [x / p.length, y / p.length];
}

export function insidePoly(p: Pt, poly: Pt[]): boolean {
  let c = false;
  for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    const [xi, yi] = poly[i], [xj, yj] = poly[j];
    if (yi > p[1] !== yj > p[1] && p[0] < ((xj - xi) * (p[1] - yi)) / (yj - yi) + xi) c = !c;
  }
  return c;
}

function seed(s: string) {
  let h = 2166136261;
  for (let i = 0; i < s.length; i++) h = Math.imul(h ^ s.charCodeAt(i), 16777619);
  return h >>> 0;
}

/**
 * Splits a land's (convex) cell into one cell per area: start on a ring around the middle, then a few
 * rounds of Lloyd relaxation so the areas come out even. Fixed by the land id, so it never moves.
 */
export function splitLand(landId: string, poly: Pt[], areas: Area[]): AreaCell[] {
  if (!areas.length || poly.length < 3) return [];
  const c = centroid(poly);
  if (areas.length === 1) return [{ area: areas[0], poly, d: '', c }];
  const sites: Pt[] = areas.map((_, i) => {
    const ang = (seed(landId) % 628) / 100 + (i * Math.PI * 2) / areas.length;
    let rr = 4;
    while (rr < 400 && insidePoly([c[0] + Math.cos(ang) * rr, c[1] + Math.sin(ang) * rr], poly)) rr += 3;
    return [c[0] + Math.cos(ang) * rr * 0.55, c[1] + Math.sin(ang) * rr * 0.55];
  });
  let sub = cells(sites, poly);
  for (let it = 0; it < 12; it++) {
    sub.forEach((q, i) => { if (q.length > 2) sites[i] = centroid(q); });
    sub = cells(sites, poly);
  }
  return areas.map((a, i) => ({ area: a, poly: sub[i], d: sub[i].length > 2 ? wobblyPath(sub[i], 2.2, 7) : '', c: sub[i].length > 2 ? centroid(sub[i]) : sites[i] }));
}

/** v0.29.9: the saved spot a place uses: a city's districts all share the city's own spot. */
export const spotKey = (a: Area) => (a.district ? a.zone.id : a.key);

/** v0.29.9: the places of a land to lay out: one per saved spot (a city once, with its districts inside). */
export function spotItemsOf(areas: Area[], entryOf: (dungeon: string) => string | undefined): SpotItem[] {
  const items = new Map<string, SpotItem>();
  for (const a of areas) {
    const key = spotKey(a);
    if (items.has(key)) continue;
    const parent = a.type === 'lair' ? a.zone.id : a.dungeon ? (entryOf(a.dungeon) ?? null) : null;
    items.set(key, { key, type: a.type, parent });
  }
  return [...items.values()];
}

/**
 * v0.29.9: a land's areas as places on their saved spots (lib/layout.ts), each in a clearing of its own, instead of
 * slices of the land. A city is one walled town around its spot, cut into its districts.
 * `entryOf` gives the place a dungeon's way in opens from, so the dungeon is drawn beside it.
 */
export function placeLand(
  land: { id: string; x: number; y: number }, poly: Pt[], areas: Area[],
  saved: Map<string, [number, number]>, entryOf: (dungeon: string) => string | undefined,
): AreaCell[] {
  if (!areas.length || poly.length < 3) return [];
  const at = layoutLand([land.x * STEP, land.y * STEP], poly, spotItemsOf(areas, entryOf), saved);
  const out: AreaCell[] = [];
  const towns = new Map<string, Area[]>();
  const u = landUnit(poly);
  for (const a of areas) {
    if (a.district) {
      towns.set(a.zone.id, [...(towns.get(a.zone.id) ?? []), a]);
      continue;
    }
    const c = at.get(a.key)!;
    const poly2 = clearing(a.key, c, clearingR(a.type) * u);
    out.push({ area: a, poly: poly2, d: clearingPath(poly2), c });
  }
  for (const [zid, ds] of towns) {
    const c = at.get(zid)!;
    // An even, almost round town (convex, so it can be cut into districts like a land was).
    const R = TOWN_R * u;
    const r = rng(seedOf(`${zid}#town`));
    const wall: Pt[] = Array.from({ length: 14 }, (_, i) => {
      const ang = (i / 14) * Math.PI * 2, rr = R * (0.95 + r() * 0.1);
      return [c[0] + Math.cos(ang) * rr, c[1] + Math.sin(ang) * rr] as Pt;
    });
    const parts = splitLand(zid, wall, ds);
    out.push(...parts);
  }
  return out;
}

/** Walking links between the areas of one land, from the place paths (plus lair to its hunting place). */
export function areaLinks(cellsOf: AreaCell[], paths: ZonePath[]): { a: AreaCell; b: AreaCell; s: number }[] {
  const at = (zid: string) => cellsOf.find((x) => inArea(x.area, zid) && x.area.type !== 'lair' && (!x.area.district || x.area.district === 'square'));
  const out: { a: AreaCell; b: AreaCell; s: number }[] = [];
  for (const p of paths) {
    const A = at(p.a), B = at(p.b);
    if (A && B && A !== B) out.push({ a: A, b: B, s: p.seconds });
  }
  // City districts: a short walk inside the walls, all from the square.
  const square = cellsOf.find((x) => x.area.district === 'square');
  for (const x of cellsOf) if (x.area.district && x !== square && square) out.push({ a: square, b: x, s: 0 });
  for (const x of cellsOf)
    if (x.area.type === 'lair') {
      const h = at(x.area.zone.id);
      if (h) out.push({ a: h, b: x, s: 0 });
    }
  return out;
}

/** The first step on the shortest walk from one place to another inside the same land, or null. */
export function firstStep(from: string, to: string, paths: ZonePath[], allowed: (zid: string) => boolean): { zone: string; total: number } | null {
  if (from === to) return null;
  const dist = new Map<string, number>([[from, 0]]), first = new Map<string, string>(), done = new Set<string>();
  while (true) {
    let u: string | null = null, best = Infinity;
    for (const [k, d] of dist) if (!done.has(k) && d < best) [u, best] = [k, d];
    if (u === null) return null;
    if (u === to) return { zone: first.get(to)!, total: best };
    done.add(u);
    for (const p of paths) {
      const v = p.a === u ? p.b : p.b === u ? p.a : null;
      if (!v || done.has(v) || !allowed(v)) continue;
      if (best + p.seconds < (dist.get(v) ?? Infinity)) {
        dist.set(v, best + p.seconds);
        first.set(v, u === from ? v : first.get(u)!);
      }
    }
  }
}

/** v0.17.0: the whole shortest walk from one place to another inside a land: the places after `from`, and the seconds. */
export function shortestPath(from: string, to: string, paths: ZonePath[], allowed: (zid: string) => boolean): { zones: string[]; total: number } | null {
  if (from === to) return { zones: [], total: 0 };
  const dist = new Map<string, number>([[from, 0]]), prev = new Map<string, string>(), done = new Set<string>();
  while (true) {
    let u: string | null = null, best = Infinity;
    for (const [k, d] of dist) if (!done.has(k) && d < best) [u, best] = [k, d];
    if (u === null) return null;
    if (u === to) {
      const zones: string[] = [];
      for (let v: string | undefined = to; v && v !== from; v = prev.get(v)) zones.unshift(v);
      return { zones, total: best };
    }
    done.add(u);
    for (const p of paths) {
      const v = p.a === u ? p.b : p.b === u ? p.a : null;
      if (!v || done.has(v) || !allowed(v)) continue;
      if (best + p.seconds < (dist.get(v) ?? Infinity)) {
        dist.set(v, best + p.seconds);
        prev.set(v, u);
      }
    }
  }
}

/** v0.17.0: a walk through chosen stops in order, each leg the shortest one. Null if a stop can't be reached. */
export function routeThrough(from: string, stops: string[], paths: ZonePath[], allowed: (zid: string) => boolean): { zones: string[]; total: number } | null {
  const zones: string[] = [];
  let total = 0, cur = from;
  for (const s of stops) {
    const leg = shortestPath(cur, s, paths, allowed);
    if (!leg) return null;
    zones.push(...leg.zones);
    total += leg.total;
    cur = s;
  }
  return { zones, total };
}

const ICONS: [RegExp, string][] = [
  [/wolf|hound|jackal/i, '🐺'], [/spider|weaver|web/i, '🕷'], [/bandit|brigand|captain|highway|smuggler|cutthroat|raider|bruiser|wrecker/i, '🗡'],
  [/ghost|shade|wisp|wraith|spirit|ghast|phantom/i, '👻'], [/boar/i, '🐗'], [/beetle|crawler|tick|scarab/i, '🪲'], [/bear/i, '🐻'],
  [/stag|elk|deer/i, '🦌'], [/lynx|cat|panther/i, '🐈'], [/serpent|wyrm|snake|eel|drake|dragon/i, '🐍'], [/troll|ogre|giant|colossus|golem/i, '🗿'],
  [/bat\b/i, '🦇'], [/rat\b|rats/i, '🐀'], [/crab/i, '🦀'], [/imp\b|demon|fiend/i, '😈'], [/sprite|pixie|fae/i, '🧚'],
  [/hag|witch|acolyte|cultist|priest|monk|mage/i, '🧙'], [/\bcrow\b|raven|harpy|gull|bird|vulture/i, '🐦'], [/mushroom|fung|spore|mycel/i, '🍄'],
  [/skeleton|bone|dead|ghoul|zombie|drowned|corpse|knight/i, '💀'], [/leech|swarm|fly|wasp/i, '🦟'], [/thorn|briar|bramble|vine|root|reed/i, '🌿'],
  [/ember|flame|fire|ash|cinder|magma/i, '🔥'], [/ice|frost|snow|rime/i, '❄️'], [/crystal|glass|shard/i, '💎'], [/storm|thunder/i, '⚡'],
  [/scorpion/i, '🦂'], [/fish|shark/i, '🦈'],
];
export const monsterIcon = (m: Monster) => ICONS.find(([re]) => re.test(englishOf(m.name)))?.[1] ?? (m.kind === 'boss' ? '👑' : '⚔');

/** v0.13.0: how a walled town is drawn on the region map: wall segments, towers and houses. */
export interface TownLook {
  walls: [Pt, Pt][];
  towers: Pt[];
  gates: Pt[];
  houses: { x: number; y: number; w: number; h: number; r: number; roof: string }[];
}

/** The outer edges of the city's cells (edges not shared with another city cell), plus houses inside them. */
export function townLook(all: AreaCell[], links: { a: AreaCell; b: AreaCell }[] = []): TownLook | null {
  const town = all.filter((x) => x.area.type === 'city' && x.poly.length >= 3);
  if (!town.length) return null;
  const walls: [Pt, Pt][] = [];
  for (const x of town) {
    const c = centroid(x.poly);
    for (let k = 0; k < x.poly.length; k++) {
      const a = x.poly[k], b = x.poly[(k + 1) % x.poly.length];
      const len = Math.hypot(b[0] - a[0], b[1] - a[1]);
      if (len < 0.5) continue;
      const mx = (a[0] + b[0]) / 2, my = (a[1] + b[1]) / 2;
      let nx = -(b[1] - a[1]) / len, ny = (b[0] - a[0]) / len;
      if ((mx - c[0]) * nx + (my - c[1]) * ny < 0) [nx, ny] = [-nx, -ny];
      const probe: Pt = [mx + nx * 2, my + ny * 2];
      if (town.some((o) => o !== x && insidePoly(probe, o.poly))) continue;
      walls.push([a, b]);
    }
  }
  // Towers on the corners (merged when close), gates where a walk leaves the town.
  const towers: Pt[] = [];
  for (const [a, b] of walls) for (const p of [a, b]) if (!towers.some((t) => Math.hypot(t[0] - p[0], t[1] - p[1]) < 3)) towers.push(p);
  const gates: Pt[] = [];
  for (const l of links) {
    const inA = l.a.area.type === 'city', inB = l.b.area.type === 'city';
    if (inA === inB) continue;
    const p = inA ? l.a.c : l.b.c, q = inA ? l.b.c : l.a.c;
    for (const [a, b] of walls) {
      const hit = segHit(p, q, a, b);
      if (hit) { gates.push(hit); break; }
    }
  }
  const houses: TownLook['houses'] = [];
  for (const x of town) {
    const r = rng(seedOf(x.area.key));
    const xs = x.poly.map((p) => p[0]), ys = x.poly.map((p) => p[1]);
    const [x0, x1, y0, y1] = [Math.min(...xs), Math.max(...xs), Math.min(...ys), Math.max(...ys)];
    const size = Math.min(x1 - x0, y1 - y0);
    const want = Math.round(Math.max(14, Math.min(60, size / 1.1)));
    for (let tries = 0; houses.length < 400 && tries < want * 20; tries++) {
      const p: Pt = [x0 + r() * (x1 - x0), y0 + r() * (y1 - y0)];
      if (!insidePoly(p, x.poly)) continue;
      if (Math.hypot(p[0] - x.c[0], p[1] - x.c[1]) < 13) continue; // keep the square around the marker open
      if (!insidePoly([p[0] + 3, p[1]], x.poly) || !insidePoly([p[0] - 3, p[1]], x.poly) ||
          !insidePoly([p[0], p[1] + 3], x.poly) || !insidePoly([p[0], p[1] - 3], x.poly)) continue;
      if (houses.some((h) => Math.hypot(h.x - p[0], h.y - p[1]) < 4.2)) continue;
      const w = 2.6 + r() * 2.4, h = 2 + r() * 1.8;
      houses.push({ x: p[0], y: p[1], w, h, r: Math.round((r() - 0.5) * 40), roof: ['#8b4a2b', '#7a3f24', '#6b5a48', '#94603a', '#5e4b3b'][Math.floor(r() * 5)] });
      if (houses.filter((hh) => insidePoly([hh.x, hh.y], x.poly)).length >= want) break;
    }
  }
  return { walls, towers, gates, houses };
}

function segHit(p: Pt, q: Pt, a: Pt, b: Pt): Pt | null {
  const d = (q[0] - p[0]) * (b[1] - a[1]) - (q[1] - p[1]) * (b[0] - a[0]);
  if (Math.abs(d) < 1e-9) return null;
  const t = ((a[0] - p[0]) * (b[1] - a[1]) - (a[1] - p[1]) * (b[0] - a[0])) / d;
  const u = ((a[0] - p[0]) * (q[1] - p[1]) - (a[1] - p[1]) * (q[0] - p[0])) / d;
  return t >= 0 && t <= 1 && u >= 0 && u <= 1 ? [p[0] + t * (q[0] - p[0]), p[1] + t * (q[1] - p[1])] : null;
}

// v0.29.1: painted monster portraits (src/assets/art/mob-*.webp). A monster shows its own picture
// (mob-<name slug>) if one exists, else its family's (mob-<family>), else the emoji above.
const FAMILIES: [string, RegExp][] = [
  ['scarecrow', /scarecrow/i],
  ['wolf', /wolf|hound|jackal|howler/i], ['spider', /spider|weaver|\bweb|widow|threads/i],
  ['ghost', /ghost|shade|wisp|wraith|spirit|ghast|phantom|mourner|banshee/i],
  ['undead', /skeleton|bone|dead|ghoul|ghul|zombie|drowned|corpse|knight|wight|mummy|revenant|husk|barrow|draugr/i],
  ['bandit', /bandit|brigand|captain|highway|smuggler|cutthroat|raider|bruiser|wrecker|footpad|reaver|thief|robber/i],
  ['soldier', /guard|sentry|huskarl|warden|keeper|miner|delver|master|\bboss\b|soldier|marauder|templar|nomad|champion/i],
  ['boar', /boar/i], ['beetle', /beetle|crawler|creeper|\btick|scarab|grub/i], ['bear', /\bbear|owlbear|yeti/i],
  ['stag', /stag\b|\belk\b|deer/i], ['cat', /lynx|\bcat\b|panther|sphinx/i],
  ['beast', /mammoth|walrus|\bseal\b|\bbull\b|\bmole\b|burrower|\bbeast|\bape\b|brute|\bram\b/i],
  ['serpent', /serpent|wyrm|wurm|snake|\beel\b|drake|dragon|viper|wyvern|leviathan|\basp\b/i],
  ['reptile', /toad|turtle|tortoise|snapper|crocodile|skink|salamander|lizard|\bfrog/i],
  ['giant', /troll|ogre|giant|colossus|titan/i],
  ['construct', /golem|construct|sentinel|gargoyle|guardian|automaton|walking stone/i],
  ['elemental', /elemental|djinn|devil|whirlwind|spawn/i],
  ['bat', /\bbat\b/i], ['rat', /rat\b|rats/i], ['crab', /crab|shell|barnacle/i], ['demon', /\bimp\b|demon|fiend/i],
  ['fae', /sprite|pixie|\bfae|bogle|siren|selkie/i],
  ['caster', /\bhag\b|witch|acolyte|cultist|priest|monk|mage|shaman|caller|granny|abbot|cantor|choir/i],
  ['bird', /\bcrow\b|raven|harpy|gull|bird|hawk|gryphon|\broc\b|\bowl\b|petrel|magpie|harrier/i],
  ['fungus', /mushroom|fung|spore|mycel|myconid|\bcap\b|puffball|puffcap|shambler/i],
  ['swarm', /leech|swarm|\bfly\b|wasp|hive|drone|gnat/i], ['moth', /\bmoth\b/i],
  ['ooze', /ooze|slime|slug|bloat|spitter/i], ['horror', /horror|lurker|stalker|hunter|\bmaw\b/i],
  ['plant', /thorn|briar|bramble|vine|\broot|reed|treant|dryad|bloom|bark/i],
  ['fire', /ember|flame|fire|\bash\b|cinder|magma|lava|scorched|charred|molten|burnt/i],
  ['ice', /\bice\b|frost|frozen|snow|rime|white silence/i],
  ['crystal', /crystal|glass|shard|prism|quartz|\bgem|geode|mirror|reflection|refractor/i],
  ['storm', /storm|thunder|lightning|spark|gale/i], ['scorpion', /scorpion|venomtail/i], ['fish', /\bfish|shark|\bpike\b|kelp|reef/i],
];
// v0.34.4: the outer lands. Asked only when nothing above fits, so no monster that already had a picture changes it.
const OUTER: [string, RegExp][] = [
  ['soldier', /garrison|legion|squire|crossbow|archer|shield|berserker|harpoon|rider|mercenary|sellsword|tribune|legate|proctor|oathless|unbowed|standard|bloodaxe|stonebelly|last charge|winter jarl|sea-king|quaestor|oath unbroken/i],
  ['bandit', /corsair|poacher|deserter|scavenger|outcast|assassin|hookhand|blackflag|blackmane|greenhood|admiral|huntsman|coiner|redcap|pretender|hoarder|gallows pick/i],
  ['cat', /lion|clawmother/i], ['wolf', /hyena|mastiff|alpha|pack(mother|lord)|litter/i], ['stag', /\bhart\b/i], ['bird', /griffon|vulture|crowmother|cloudclaw|old wing/i],
  ['beast', /behemoth|\bhulk\b|mauler|greyhide|ore-eater|gnaw/i], ['rat', /kobold|burrow/i],
  ['giant', /jotun|goldscale|stone-stacker|mountain|earthshaker|ravager|stonejaw/i],
  ['construct', /saint\b|thrall|vault|brass|watcher|colonnade|crucible|hoist|unquenched|slagfather|bellows/i],
  ['crystal', /heartstone|facets|resonance|seam|lode|red vein|heart shard/i],
  ['plant', /seedling|seedbearer|oakfather|thistle|nettle|undying|glade/i], ['fungus', /rot-mother|plague/i],
  ['spider', /brood|venom-mother|hatch|crawling|moults/i], ['reptile', /marsh-king|mire-mother/i],
  ['horror', /deep one|the deep\b|lure|lanternjaw|thing in|pearl eater|sleeper|pool dweller|lowtide|lightless|unseen|larder|tide/i],
  ['crab', /scuttler|saltmaw/i], ['fae', /trickster|mist-(walker|queen)|fog-?(mother|walker)|\bveil\b/i],
  ['caster', /warlock|whisperer|archivist|heresiarch|embalmer|satrap|clerk|starborn|flagellant|pilgrim|sun-eyed|magistrate|sheikh/i],
  ['fire', /khan of ashes|ever-burning|candle|tallow/i], ['serpent', /skyrender|sand-king|\bsinks\b/i],
  ['ghost', /weeping|lost soul|\bsoul\b|shadow|vigil|lamplighter|sunken bell|^pale /i],
  ['undead', /unburied|buried|grave|court|mound|sexton|pallbearer|\bking\b|\blord\b|\bqueen\b|last (mayor|shift)|bell ringer|long sleep|tomb/i],
  ['soldier', /dwarf|foreman|knocker|goldtail|goldblind|exile|unchained|mother|marta|idwal|octavian|shift/i],
];
// v0.29.3: named bosses and odd ones out that no word above catches, picked from their lore.
const NAMED: Record<string, string> = {
  // v0.34.4: under and inside Ashcross
  'Cellar Bravo': 'bandit', 'Cellar Hexer': 'caster', 'Under-Gardener': 'plant', 'Returned Miner': 'undead',
  'Nan Threepence': 'bandit', 'The Head Gardener': 'plant', 'The Last Lamplighter': 'ghost',
  'Ashen Vulture': 'bird', 'Fenrik the White': 'wolf', 'Iceworm': 'serpent', 'The Great Iceworm': 'serpent',
  'Old Blackjaw': 'fish', 'Old Hob Hollin': 'scarecrow', 'One-Eyed Morrow': 'bandit',
  'Skyrender': 'serpent', 'The Bellringer': 'undead', 'The Brood Queen': 'serpent', 'The Brood Tyrant': 'scorpion',
  'The Crag Tyrant': 'giant', 'The False Sun': 'fire', 'The Grey Mayor': 'undead', 'The Grotto Mother': 'swarm',
  'The Hanging Judge': 'undead', 'The Hangman': 'undead', 'The Mine Lord': 'soldier', 'The Mirage Queen': 'fire',
  'The Moss Mother': 'plant', 'The Pale Bride': 'ghost', 'The Plague Mother': 'fungus', 'The Rot Sovereign': 'horror',
  'The Rotfather': 'plant', 'The Salt King': 'crystal', 'The Steppe Burner': 'fire', 'The Sun-Eaten Prince': 'undead',
  'The Tide Mother': 'serpent', 'The Unlit': 'horror', 'The Withered Matron': 'plant',
};
/** Dungeon kin carry their home in front of the name; the picture goes by the creature itself. */
const HOME = /^(Brass-Bound|Burrow|Vault|Lode-Mad|Heart-Brood|Brood|Larder|Tunnel) /;
export const monsterFamily = (name: string): string | null => {
  const bare = name.replace(HOME, '');
  return NAMED[name] ?? WHALE_ART[name] ?? SUN_ART[name] ?? END_ART[name] ?? FAMILIES.find(([, re]) => re.test(name))?.[0] ?? OUTER.find(([, re]) => re.test(bare))?.[0] ?? null;
};
export const mobArt = (shown: string): string | null => {
  const name = englishOf(shown);
  const f = monsterFamily(name);
  return [`mob-${artSlug(name)}`, f ? `mob-${f}` : ''].find((k) => k && artUrl(k)) ?? null;
};
