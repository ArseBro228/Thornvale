// v0.29.9: where the places of a land stand on its map, kept for good.
//
// Before, every land was cut into slices each time the map was drawn, from the land's outline, and that outline
// comes from where every land sits. So any change to the world map reshuffled every place in every land.
//
// Now each place has a saved spot (table place_spots): an offset from its land's own point on the world map,
// in map steps. A spot moves with its land and never depends on the land's neighbours. If a land's outline
// changes so that a spot falls outside it (or too near its edge), the spot is pulled in towards the middle
// for drawing; the saved spot itself stays as it is.
//
// Places without a saved spot yet (new content before its spots are saved) are laid out here, around the saved
// ones: the town in the middle, the other main places spread out evenly, a lair beside its hunting ground and a
// dungeon near the place its way in opens from. The same code lays out the spots that a migration then saves
// (scripts/placegen.ts), so what players see before and after saving is the same.
//
// This file has no Svelte or browser imports, so scripts can run it.
import { FAR_RIM, farPoints, wideSea } from './farlands';
import { cells, cellsNear, circleOutline, inside, rng, seaPoints, seedOf, wobblyPath, type Pt } from './mapgeo';

/** Map units per map step (a land's x, y are in steps). Must match WorldMap's STEP. */
export const STEP = 120;

/** One place to lay out: `parent` is the place it stands beside (a lair's hunting ground, a dungeon's way in). */
export interface SpotItem {
  key: string;
  type: 'hunt' | 'lair' | 'gather' | 'city' | 'village' | 'dungeon' | string;
  parent?: string | null;
}
/** A saved spot: offset from the land's point, in map steps. */
export interface SavedSpot {
  key: string;
  region: string;
  dx: number;
  dy: number;
  locked?: boolean;
}

/** The middle of a polygon by its area (the average of its corners leans towards where corners crowd). */
export function centroid(poly: Pt[]): Pt {
  let a = 0, x = 0, y = 0;
  for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    const f = poly[j][0] * poly[i][1] - poly[i][0] * poly[j][1];
    a += f; x += (poly[j][0] + poly[i][0]) * f; y += (poly[j][1] + poly[i][1]) * f;
  }
  if (Math.abs(a) < 1e-9) {
    const n = poly.length || 1;
    return [poly.reduce((s, p) => s + p[0], 0) / n, poly.reduce((s, p) => s + p[1], 0) / n];
  }
  return [x / (3 * a), y / (3 * a)];
}

export function shrink(poly: Pt[], k: number): Pt[] {
  const c = centroid(poly);
  return poly.map(([x, y]) => [c[0] + (x - c[0]) * k, c[1] + (y - c[1]) * k]);
}

/** How far in from the land's edge a place's marker must stand (share of the way from the middle). */
const KEEP_IN = 0.86;
/** Main places are spread inside this share of the land. */
const SPREAD = 0.78;

/** A saved spot as a point on today's map, pulled inside the land if the land's outline no longer holds it. */
export function fitSpot(anchor: Pt, poly: Pt[], d: [number, number]): Pt {
  let p: Pt = [anchor[0] + d[0] * STEP, anchor[1] + d[1] * STEP];
  if (poly.length < 3) return p;
  const inner = shrink(poly, KEEP_IN), c = centroid(poly);
  for (let i = 0; i < 60 && !inside(p, inner); i++) p = [p[0] + (c[0] - p[0]) * 0.08, p[1] + (c[1] - p[1]) * 0.08];
  return p;
}

/**
 * The size unit of a land's own map: a twelfth of its span. The region map zooms each land to fit the screen, so
 * clearings, gaps and towns are sized in this unit to look the same in a small land and a large one.
 */
export function landUnit(poly: Pt[]): number {
  let a = 0;
  for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) a += (poly[j][0] + poly[i][0]) * (poly[j][1] - poly[i][1]);
  return Math.sqrt(Math.abs(a) / 2) / 12;
}

const isMain = (it: SpotItem, keys: Set<string>) => !it.parent || !keys.has(it.parent);

/**
 * Points (map units) for every item of one land: saved ones fitted into the outline, the rest laid out around them.
 * `anchor` is the land's point (x, y times STEP) and `poly` its outline today.
 */
export function layoutLand(anchor: Pt, poly: Pt[], items: SpotItem[], saved: Map<string, [number, number]>): Map<string, Pt> {
  const out = new Map<string, Pt>();
  if (!items.length || poly.length < 3) return out;
  for (const it of items) {
    const d = saved.get(it.key);
    if (d) out.set(it.key, fitSpot(anchor, poly, d));
  }
  const keys = new Set(items.map((i) => i.key));
  const missing = items.filter((i) => !out.has(i.key));
  if (!missing.length) return out;
  const c = centroid(poly), inner = shrink(poly, SPREAD), u = landUnit(poly);

  // Main places: one fixed site per placed place, one free site per new one; a few rounds of relaxation move only
  // the free ones (a city or village is held in the middle when it is new and there is no other town).
  const newMain = missing.filter((i) => isMain(i, keys)).sort((a, b) => (a.key < b.key ? -1 : 1));
  if (newMain.length) {
    const fixed = [...out.values()];
    const hasTown = items.some((i) => (i.type === 'city' || i.type === 'village') && out.has(i.key));
    const townIdx = hasTown ? -1 : newMain.findIndex((i) => i.type === 'city' || i.type === 'village');
    const xs = poly.map((q) => q[0]), ys = poly.map((q) => q[1]);
    const w = Math.max(...xs) - Math.min(...xs), h = Math.max(...ys) - Math.min(...ys);
    let free: Pt[] = newMain.map((it, i) => {
      if (i === townIdx) return c;
      const r = rng(seedOf(it.key));
      for (let t = 0; t < 200; t++) {
        const q: Pt = [c[0] + (r() - 0.5) * w, c[1] + (r() - 0.5) * h];
        if (inside(q, inner)) return q;
      }
      return c;
    });
    if (fixed.length + free.length > 1) {
      for (let it = 0; it < 30; it++) {
        const sub = cells([...fixed, ...free], inner);
        free = free.map((q, i) => (i === townIdx ? c : sub[fixed.length + i].length > 2 ? centroid(sub[fixed.length + i]) : q));
      }
    }
    newMain.forEach((it, i) => out.set(it.key, free[i]));
  }

  // Nothing new may stand inside a walled town: such a place moves out to just past the walls, on the town's
  // far side from the middle if it can (else the nearest way round that stays in the land).
  const keep = shrink(poly, KEEP_IN);
  const towns = items.filter((i) => i.type === 'city').map((i) => out.get(i.key)!).filter(Boolean);
  const clear = (TOWN_R + 1.7) * u;
  const outOfTown = (p: Pt) => towns.every((t) => Math.hypot(p[0] - t[0], p[1] - t[1]) >= clear - 0.01);
  for (const it of newMain) {
    if (it.type === 'city') continue;
    const p = out.get(it.key)!;
    if (outOfTown(p)) continue;
    const t = towns.find((q) => Math.hypot(p[0] - q[0], p[1] - q[1]) < clear)!;
    const a0 = Math.hypot(p[0] - t[0], p[1] - t[1]) > 0.01 ? Math.atan2(p[1] - t[1], p[0] - t[0]) : rng(seedOf(it.key))() * Math.PI * 2;
    let best: Pt | null = null, score = -Infinity;
    for (let da = 0; da <= Math.PI; da += Math.PI / 18)
      for (const sgn of [1, -1])
        for (const r of [clear, clear + u, clear + 2 * u]) {
          const a = a0 + sgn * da, q: Pt = [t[0] + Math.cos(a) * r, t[1] + Math.sin(a) * r];
          if (!inside(q, keep) || !outOfTown(q)) continue;
          let m = Infinity;
          for (const [k2, o] of out) if (k2 !== it.key) m = Math.min(m, Math.hypot(q[0] - o[0], q[1] - o[1]));
          const sc = Math.min(m, 4 * u) - da * u - (r - clear) * 0.3;
          if (sc > score) [score, best] = [sc, q];
        }
    if (best) out.set(it.key, best);
  }

  // Satellites: beside their parent, turned away from the middle, as far from everything else as they can be.
  const edge = keep;
  const nearest = (p: Pt) => {
    let m = Infinity;
    for (const q of out.values()) m = Math.min(m, Math.hypot(p[0] - q[0], p[1] - q[1]));
    return m;
  };
  for (const it of missing.filter((i) => !isMain(i, keys)).sort((a, b) => (a.key < b.key ? -1 : 1))) {
    const h = out.get(it.parent!) ?? c;
    const r = rng(seedOf(it.key));
    const away = Math.atan2(h[1] - c[1], h[0] - c[0]) + (r() - 0.5);
    const dists = (it.type === 'lair' ? [3, 3.4, 3.8] : [3.8, 4.4, 5]).map((d) => d * u);
    let best: Pt | null = null, score = -Infinity;
    for (let t = -2.4; t <= 2.4001; t += 0.2)
      for (const dist of dists) {
        const p: Pt = [h[0] + Math.cos(away + t) * dist, h[1] + Math.sin(away + t) * dist];
        if (!inside(p, edge) || !outOfTown(p)) continue;
        const s = Math.min(nearest(p), 4.5 * u) - Math.abs(t) * 0.2 * u;
        if (s > score) [score, best] = [s, p];
      }
    out.set(it.key, best ?? [h[0] + (c[0] - h[0]) * 0.3, h[1] + (c[1] - h[1]) * 0.3]);
  }
  return out;
}

/** The offset to save for a point on today's map. Rounded to a thousandth of a step (0.12 map units). */
export const spotOf = (anchor: Pt, p: Pt): [number, number] => [
  Math.round(((p[0] - anchor[0]) / STEP) * 1000) / 1000,
  Math.round(((p[1] - anchor[1]) / STEP) * 1000) / 1000,
];

/** Radius of a walled town (a city and its districts), in land units. */
export const TOWN_R = 3.4;

/** Clearing radius of a place on the region map, in land units (landUnit). */
export const clearingR = (type: string) => (type === 'lair' || type === 'dungeon' ? 0.85 : type === 'village' ? 1.2 : 1.0);

/** A ragged round clearing around a place: the same shape every time for the same key. */
export function clearing(key: string, p: Pt, r0: number, n = 11): Pt[] {
  const r = rng(seedOf(`${key}#clearing`));
  const pts: Pt[] = [];
  for (let i = 0; i < n; i++) {
    const a = (i / n) * Math.PI * 2, rr = r0 * (0.82 + r() * 0.36);
    pts.push([p[0] + Math.cos(a) * rr, p[1] + Math.sin(a) * rr]);
  }
  return pts;
}
export const clearingPath = (pts: Pt[]) => wobblyPath(pts, 1.2, 5);

/**
 * A walking trail between two places: a gentle bend (the same each time for the same pair), as an SVG path,
 * with the point halfway along it for the walking time.
 */
export function trail(a: Pt, b: Pt, key: string, r0a = 0, r0b = 0): { d: string; mid: Pt } {
  const len = Math.hypot(b[0] - a[0], b[1] - a[1]) || 1;
  const ux = (b[0] - a[0]) / len, uy = (b[1] - a[1]) / len;
  // Start and end at the clearing's rim, not under the marker.
  const A: Pt = [a[0] + ux * Math.min(r0a, len * 0.3), a[1] + uy * Math.min(r0a, len * 0.3)];
  const B: Pt = [b[0] - ux * Math.min(r0b, len * 0.3), b[1] - uy * Math.min(r0b, len * 0.3)];
  const r = rng(seedOf(key));
  const bend = (r() - 0.5) * 0.4 * len;
  const cx = (A[0] + B[0]) / 2 - uy * bend, cy = (A[1] + B[1]) / 2 + ux * bend;
  const mid: Pt = [0.25 * A[0] + 0.5 * cx + 0.25 * B[0], 0.25 * A[1] + 0.5 * cy + 0.25 * B[1]];
  return { d: `M${A[0].toFixed(1)} ${A[1].toFixed(1)}Q${cx.toFixed(1)} ${cy.toFixed(1)} ${B[0].toFixed(1)} ${B[1].toFixed(1)}`, mid };
}

/**
 * Every land's outline on the round world with its continents, worked out the way WorldMap.svelte draws them (the
 * same points, the same open-sea points, the same cells). For scripts and the admin panel; the map keeps its own
 * cached copy. Keep the two in step if either changes.
 */
export function landShapes(regions: { id: string; x: number; y: number; continent?: string | null }[]): Map<string, Pt[]> {
  const out = new Map<string, Pt[]>();
  if (!regions.length) return out;
  const wide = wideSea(regions), far = wide ? farPoints(regions) : [];
  const WORLD_R = wide ? FAR_RIM : Math.ceil(Math.max(20, ...regions.map((r) => Math.hypot(r.x, r.y) + 0.9)));
  const hasSea = regions.some((r) => r.continent);
  const DISC_R = Math.max(20, ...regions.filter((r) => !r.continent).map((r) => Math.hypot(r.x, r.y) + 0.9));
  const outline = circleOutline(0, 0, WORLD_R * STEP);
  const lands: Pt[] = [...regions.map((r) => [r.x, r.y] as Pt), ...far.map((f) => [f.x, f.y] as Pt)];
  const sea = hasSea ? seaPoints(lands, DISC_R, WORLD_R) : [];
  const pts = [...lands, ...sea].map(([x, y]) => [x * STEP, y * STEP] as Pt);
  const cs = hasSea ? cellsNear(pts, outline, 4 * STEP).map((c) => c.poly) : cells(pts, outline);
  regions.forEach((r, i) => out.set(r.id, cs[i]));
  return out;
}
