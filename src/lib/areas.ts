// v0.12.6: the region layer of the unified map. Every land is split into areas, built only from what
// the land already has: each hunting place, a lair for its bosses, each gathering place and the city.
// An area is a place on the server (a zone); a lair is the boss corner of its hunting place, so walking
// between a hunting place and its lair is free.
import { cells, wobblyPath, type Pt } from './mapgeo';
import type { Monster, Zone, ZonePath } from './types';
import { DISTRICTS, districtOf, type CitySpot, type District } from './city.svelte';

export type AreaType = 'hunt' | 'lair' | 'gather' | 'city';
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
}
export interface AreaCell {
  area: Area;
  poly: Pt[];
  d: string;
  /** Where the area's marker sits (the middle of its cell). */
  c: Pt;
}

export function areasOf(landId: string, zones: Zone[], monsters: Monster[], spots: CitySpot[] = []): Area[] {
  const out: Area[] = [];
  for (const z of zones) {
    if (z.region !== landId || z.settlement) continue;
    if (z.city) {
      const here = spots.filter((sp) => sp.city === z.id);
      const ds = DISTRICTS.filter((d) => here.some((sp) => districtOf(sp) === d.id));
      if (!ds.length) out.push({ key: z.id, zone: z, land: landId, name: z.name, type: 'city', level: z.min_level, monsters: [] });
      for (const d of ds)
        out.push({ key: `${z.id}:${d.id}`, zone: z, land: landId, name: d.name, type: 'city', level: z.min_level, monsters: [], district: d.id });
    } else if (z.gather) {
      out.push({ key: z.id, zone: z, land: landId, name: z.name, type: 'gather', level: z.min_level, monsters: [] });
    } else {
      // Garrison guards (kind 'guard') are fought through settlement raids, not hunted here.
      const ms = monsters.filter((m) => m.zone_id === z.id && (m.kind === 'normal' || m.kind === 'aggressive' || m.kind === 'boss'));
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

/** Walking links between the areas of one land, from the place paths (plus lair to its hunting place). */
export function areaLinks(cellsOf: AreaCell[], paths: ZonePath[]): { a: AreaCell; b: AreaCell; s: number }[] {
  const at = (zid: string) => cellsOf.find((x) => x.area.zone.id === zid && x.area.type !== 'lair' && (!x.area.district || x.area.district === 'square'));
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

const ICONS: [RegExp, string][] = [
  [/wolf|hound|jackal/i, '🐺'], [/spider|weaver|web/i, '🕷'], [/bandit|brigand|captain|highway|smuggler|cutthroat|raider|bruiser|wrecker/i, '🗡'],
  [/ghost|shade|wisp|wraith|spirit|ghast|phantom/i, '👻'], [/boar/i, '🐗'], [/beetle|crawler|tick|scarab/i, '🪲'], [/bear/i, '🐻'],
  [/stag|elk|deer/i, '🦌'], [/lynx|cat|panther/i, '🐈'], [/serpent|wyrm|snake|eel|drake|dragon/i, '🐍'], [/troll|ogre|giant|colossus|golem/i, '🗿'],
  [/bat\b/i, '🦇'], [/rat\b|rats/i, '🐀'], [/crab/i, '🦀'], [/imp\b|demon|fiend/i, '😈'], [/sprite|pixie|fae/i, '🧚'],
  [/hag|witch|acolyte|cultist|priest|monk|mage/i, '🧙'], [/crow|raven|harpy|gull|bird/i, '🐦'], [/mushroom|fung|spore|mycel/i, '🍄'],
  [/skeleton|bone|dead|ghoul|zombie|drowned|corpse|knight/i, '💀'], [/leech|swarm|fly|wasp/i, '🦟'], [/thorn|briar|bramble|vine|root|reed/i, '🌿'],
  [/ember|flame|fire|ash|cinder|magma/i, '🔥'], [/ice|frost|snow|rime/i, '❄️'], [/crystal|glass|shard/i, '💎'], [/storm|thunder/i, '⚡'],
  [/scorpion/i, '🦂'], [/fish|shark/i, '🦈'],
];
export const monsterIcon = (m: Monster) => ICONS.find(([re]) => re.test(m.name))?.[1] ?? (m.kind === 'boss' ? '👑' : '⚔');
