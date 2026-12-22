// v0.16.6: every guild building has its own plot of land on the map, and a look of its own: a farm
// has fields around it, a city has walls and streets, a mine has a pit and spoil heaps, and so on.
// The same drawing is used small on the map and large as the view from inside (with more detail).
import { clip, rng, type Pt } from './mapgeo';

export type Shape =
  | { k: 'poly'; pts: Pt[]; fill: string; stroke?: string; sw?: number; dash?: string; op?: number }
  | { k: 'rect'; x: number; y: number; w: number; h: number; rot?: number; rx?: number; fill: string; stroke?: string; sw?: number; op?: number }
  | { k: 'circle'; x: number; y: number; r: number; fill: string; stroke?: string; sw?: number; op?: number; dash?: string }
  | { k: 'line'; pts: Pt[]; stroke: string; sw: number; dash?: string; op?: number; round?: boolean };
export interface Feature { x: number; y: number; name: string; note?: string }
export interface PlotArt { shapes: Shape[]; features: Feature[] }

/** What the drawing needs to know about a building. */
export interface PlotInfo {
  id: number;
  type: string;
  level: number;
  color: string;
  soldiers?: number;
  /** Improvement levels by track id (irrigation, granary, walls, ...). */
  upgrades?: Record<string, number>;
  /** v0.34.3: how many wards a city has, and those that have something built in them: houses leave their middle free. */
  wards?: { n: number; used: number[] };
  /** Plundered or burned: recovering. */
  resting?: boolean;
}

/** Plot radius on the map (map pixels) by type; it grows a little with the building's level. */
const BASE_R: Record<string, number> = {
  city: 23, castle: 17, village: 17, farm: 19, camp: 12, mine: 13, sawmill: 13, garden: 12, watchtower: 10,
};
export const plotRadius = (type: string, level = 1) => (BASE_R[type] ?? 13) * (1 + 0.05 * Math.min(8, Math.max(0, level - 1)));

/** A roundish plot outline around the middle (0,0): regular for walled places, uneven for the rest. */
export function plotOutline(type: string, R: number, seed: number): Pt[] {
  const r = rng(seed);
  const n = type === 'castle' ? 8 : type === 'city' ? 12 : 14;
  const rough = type === 'castle' || type === 'city' ? 0.06 : type === 'garden' ? 0.1 : 0.2;
  const a0 = r() * Math.PI * 2;
  const out: Pt[] = [];
  for (let i = 0; i < n; i++) {
    const a = a0 + (i / n) * Math.PI * 2, rr = R * (1 - rough + r() * rough * 2);
    out.push([Math.cos(a) * rr, Math.sin(a) * rr]);
  }
  return out;
}

export interface PlotSite { id: number; type: string; level: number; x: number; y: number }
/**
 * The plots of one land's buildings, in map pixels: each a rough circle around its spot, cut where it
 * would run into a neighbour's plot (nearer to the bigger one's share) and at the land's border.
 */
export function plotPolys(sites: PlotSite[], landPoly: Pt[]): Map<number, Pt[]> {
  const out = new Map<number, Pt[]>();
  for (const s of sites) {
    const R = plotRadius(s.type, s.level);
    let poly: Pt[] = plotOutline(s.type, R, s.id * 7919 + 17).map(([x, y]) => [x + s.x, y + s.y]);
    for (const o of sites) {
      if (o.id === s.id) continue;
      const d = Math.hypot(o.x - s.x, o.y - s.y), Ro = plotRadius(o.type, o.level);
      if (d >= R + Ro || d < 0.01) continue;
      const t = R / (R + Ro);
      poly = clip(poly, [s.x + (o.x - s.x) * t, s.y + (o.y - s.y) * t], [o.x - s.x, o.y - s.y]);
    }
    // The land's cell is convex: keep the part inside each of its edges.
    if (landPoly.length >= 3) {
      const cx = landPoly.reduce((a, p) => a + p[0], 0) / landPoly.length, cy = landPoly.reduce((a, p) => a + p[1], 0) / landPoly.length;
      for (let i = 0; i < landPoly.length; i++) {
        const a = landPoly[i], b = landPoly[(i + 1) % landPoly.length];
        let nx = b[1] - a[1], ny = -(b[0] - a[0]);
        if ((cx - a[0]) * nx + (cy - a[1]) * ny > 0) { nx = -nx; ny = -ny; }
        poly = clip(poly, a, [nx, ny]);
      }
    }
    out.set(s.id, poly);
  }
  return out;
}

/** How far the outline is from the middle (0,0) in a direction. */
function reachOf(poly: Pt[], a: number): number {
  const dx = Math.cos(a), dy = Math.sin(a);
  let best = 0;
  for (let i = 0; i < poly.length; i++) {
    const [ax, ay] = poly[i], [bx, by] = poly[(i + 1) % poly.length];
    const ex = bx - ax, ey = by - ay, den = dx * ey - dy * ex;
    if (Math.abs(den) < 1e-9) continue;
    const t = (ax * ey - ay * ex) / den, s = (ax * dy - ay * dx) / den;
    if (t > 0 && s >= -1e-6 && s <= 1 + 1e-6) best = Math.max(best, t);
  }
  return best;
}
/**
 * The main streets of a city with `n` wards run from its square to its walls, evenly spread. The first runs south and
 * the rest follow clockwise; each city is turned a few degrees its own way.
 */
const streetAngle = (id: number, i: number, n: number) => Math.PI / 2 + (i * 2 * Math.PI) / n + ((((id * 37) % 17) - 8) * Math.PI) / 180;
const cityStreets = (poly: Pt[], id: number, n: number): Pt[] =>
  Array.from({ length: n }, (_, i) => { const a = streetAngle(id, i, n), d = reachOf(poly, a); return [Math.cos(a) * d, Math.sin(a) * d] as Pt; });

export interface Ward {
  /** The block as drawn: inside the walls, a little off the streets and the square. */
  block: Pt[];
  /** All the ground that belongs to it, up to the streets and the outside of the wall: where a tap counts. */
  hit: Pt[];
  /** The middle of the block, and the radius of the circle that fits there. */
  c: Pt;
  r: number;
}
/** A city is cut into this many wards at least; one with more sections than that gets one ward for each. */
export const MIN_WARDS = 3;
/**
 * v0.34.3: which ward each section of a city stands in, and how many wards there are. `ring` is the order of the
 * sections around the square, clockwise from the south; its last one closes the ring. Up to MIN_WARDS sections each
 * keep a seat of their own, so nothing moves when another one is built. With more, they stand in the ring's order, and
 * sections the ring does not know come just before its last one.
 */
export function wardSeats<T>(built: T[], ring: T[]): { n: number; seat: Map<T, number> } {
  const rank = (x: T) => { const i = ring.indexOf(x); return i < 0 ? ring.length - 1.5 : i; };
  const list = [...new Set(built)].sort((a, b) => rank(a) - rank(b));
  const n = Math.max(MIN_WARDS, list.length), seat = new Map<T, number>();
  if (n > MIN_WARDS) list.forEach((x, i) => seat.set(x, i));
  else {
    const last = ring[ring.length - 1], free = new Set(Array.from({ length: n }, (_, i) => i));
    const take = (x: T, i: number) => { if (free.delete(i)) seat.set(x, i); };
    if (list.includes(last)) take(last, n - 1);
    for (const x of list) if (!seat.has(x)) take(x, ring.indexOf(x));
    for (const x of list) if (!seat.has(x)) take(x, Math.min(...free));
  }
  return { n, seat };
}
/** The wards between the main streets of a city, around the middle (0,0), clockwise from the south. */
export function cityWards(poly: Pt[], R: number, id: number, n: number): Ward[] {
  const u = R / 20, half = Math.PI / n, narrow = Math.sin(Math.min(Math.PI / 2, half)), gap = Math.min(0.8, 3.2 / n) * u;
  return Array.from({ length: n }, (_, i) => {
    const a = streetAngle(id, i, n), b = a + 2 * half, m = a + half;
    const cut = (from: Pt[], off: number, core: number): Pt[] => {
      const na: Pt = [Math.sin(a), -Math.cos(a)], nb: Pt = [-Math.sin(b), Math.cos(b)], nm: Pt = [-Math.cos(m), -Math.sin(m)];
      return clip(clip(clip(from, [-na[0] * off, -na[1] * off], na), [-nb[0] * off, -nb[1] * off], nb), [Math.cos(m) * core, Math.sin(m) * core], nm);
    };
    const wall = reachOf(poly, m) * 0.9, core = 4.6 * u;
    // In a narrow ward the sign stands nearer the wall, where there is more room between the streets.
    const at = Math.max(core, (core + wall) / 2 + 0.3 * u, (wall + gap) / (1 + narrow));
    return {
      block: cut(shrink(poly, 0.89), gap, core), hit: cut(poly, 0, 4 * u),
      c: [Math.cos(m) * at, Math.sin(m) * at] as Pt, r: Math.max(1.5 * u, Math.min(wall - at, at * narrow - gap)),
    };
  });
}

const ROOFS = ['#8b4a2b', '#7a3f24', '#6b5a48', '#94603a', '#5e4b3b'];
const pathOf = (pts: Pt[]) => pts;
const inPoly = (p: Pt, poly: Pt[]) => {
  let c = false;
  for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    const [xi, yi] = poly[i], [xj, yj] = poly[j];
    if (yi > p[1] !== yj > p[1] && p[0] < ((xj - xi) * (p[1] - yi)) / (yj - yi) + xi) c = !c;
  }
  return c;
};
const shrink = (poly: Pt[], f: number): Pt[] => poly.map(([x, y]) => [x * f, y * f]);

/**
 * Draws a building on its plot. `poly` is the plot around (0,0); `R` its size. With `detail` (the view
 * from inside) there is more to see: people's tents for the garrison, stores, and named features.
 */
export function plotArt(info: PlotInfo, poly: Pt[], R: number, detail = false): PlotArt {
  const r = rng(info.id * 104729 + 7);
  const S: Shape[] = [], F: Feature[] = [];
  const u = R / 20; // one "step" of the drawing
  const lv = Math.min(12, Math.max(1, info.level));
  const up = (k: string) => Math.min(8, info.upgrades?.[k] ?? 0);
  const ink = '#3a2a16';
  const house = (x: number, y: number, w: number, h: number, rot = 0, roof = ROOFS[Math.floor(r() * ROOFS.length)]) => {
    S.push({ k: 'rect', x: x - w / 2 + 0.25 * u, y: y - h / 2 + 0.3 * u, w, h, rot, fill: '#000', op: 0.28 });
    S.push({ k: 'rect', x: x - w / 2, y: y - h / 2, w, h, rot, fill: roof, stroke: ink, sw: 0.18 * u });
    const a = (rot * Math.PI) / 180, dx = (Math.cos(a) * w) / 2, dy = (Math.sin(a) * w) / 2;
    S.push({ k: 'line', pts: [[x - dx, y - dy], [x + dx, y + dy]], stroke: '#2a1a10', sw: 0.14 * u, op: 0.55 });
  };
  const tent = (x: number, y: number, s: number, fill = '#d8c9a3') => {
    S.push({ k: 'poly', pts: [[x - s, y + s * 0.7], [x, y - s * 0.8], [x + s, y + s * 0.7]], fill, stroke: ink, sw: 0.16 * u });
    S.push({ k: 'line', pts: [[x, y - s * 0.8], [x, y + s * 0.7]], stroke: ink, sw: 0.12 * u, op: 0.6 });
  };
  const tree = (x: number, y: number, s: number, fill = '#4f7a3a') => {
    S.push({ k: 'circle', x: x + 0.2 * u, y: y + 0.25 * u, r: s, fill: '#000', op: 0.22 });
    S.push({ k: 'circle', x, y, r: s, fill, stroke: '#2f4a22', sw: 0.14 * u });
  };
  const tower = (x: number, y: number, s: number, stone = '#9a927f') => {
    S.push({ k: 'circle', x, y, r: s, fill: stone, stroke: ink, sw: 0.2 * u });
    S.push({ k: 'circle', x, y, r: s * 0.5, fill: '#6f6858' });
  };
  const flag = (x: number, y: number) => {
    S.push({ k: 'line', pts: [[x, y], [x, y - 3.4 * u]], stroke: ink, sw: 0.22 * u });
    S.push({ k: 'poly', pts: [[x, y - 3.4 * u], [x + 2.4 * u, y - 2.7 * u], [x, y - 2 * u]], fill: info.color, stroke: ink, sw: 0.14 * u });
  };
  /** Up to n free spots inside the plot, at least `gap` apart and `keep` from the middle. */
  const spots = (n: number, gap: number, keep: number, within: Pt[] = shrink(poly, 0.86), far = 1): Pt[] => {
    const got: Pt[] = [];
    for (let tries = 0; got.length < n && tries < n * 40; tries++) {
      const a = r() * Math.PI * 2, d = keep + r() * (R * far - keep);
      const p: Pt = [Math.cos(a) * d, Math.sin(a) * d];
      if (!inPoly(p, within) || got.some((q) => Math.hypot(q[0] - p[0], q[1] - p[1]) < gap)) continue;
      got.push(p);
    }
    return got;
  };
  const ground = (fill: string, stroke = '#5a4b33', dash?: string) => S.push({ k: 'poly', pts: pathOf(poly), fill, stroke, sw: 0.35 * u, dash });
  /** The garrison's tents, seen from inside. */
  const barracks = (x: number, y: number) => {
    const n = Math.min(12, info.soldiers ?? 0);
    if (!detail || !n) return;
    for (let i = 0; i < n; i++) tent(x + (i % 4) * 1.9 * u, y + Math.floor(i / 4) * 1.8 * u, 0.8 * u, '#b9a98a');
    F.push({ x: x + 2.8 * u, y: y - 1.6 * u, name: 'Garrison', note: `${info.soldiers} ${info.soldiers === 1 ? "soldier" : "soldiers"}` });
  };

  switch (info.type) {
    case 'farm': {
      ground('#b7a45e', '#6b7a3a');
      // Fields: strips across the whole plot, turned by a fixed angle; higher levels are cut into more fields.
      const ang = r() * Math.PI, ca = Math.cos(ang), sa = Math.sin(ang);
      const rows = 3 + Math.min(4, Math.floor(lv / 2)), cols = 2 + Math.min(3, Math.floor((lv + 1) / 3));
      const w = (2 * R) / rows, h = (2 * R) / cols;
      const crops = ['#d8b84c', '#8fae4f', '#8a6a43', '#c9c36a', '#a7b85a', '#e0c766'];
      for (let i = 0; i < rows; i++)
        for (let j = 0; j < cols; j++) {
          const lx = -R + i * w, ly = -R + j * h, crop = crops[Math.floor(r() * crops.length)];
          const corner = (x: number, y: number): Pt => [x * ca - y * sa, x * sa + y * ca];
          const g = 0.07 * w;
          S.push({ k: 'poly', pts: [corner(lx + g, ly + g), corner(lx + w - g, ly + g), corner(lx + w - g, ly + h - g), corner(lx + g, ly + h - g)], fill: crop, stroke: '#6b5a2a', sw: 0.12 * u });
          const furrows = detail ? 7 : 3, along = r() < 0.5;
          for (let f = 1; f <= furrows; f++) {
            const t = f / (furrows + 1);
            S.push({ k: 'line', pts: along ? [corner(lx + g, ly + h * t), corner(lx + w - g, ly + h * t)] : [corner(lx + w * t, ly + g), corner(lx + w * t, ly + h - g)], stroke: '#5a4a22', sw: 0.08 * u, op: 0.45 });
          }
        }
      if (up('irrigation')) {
        for (let i = 0; i < Math.min(3, up('irrigation')); i++) {
          const off = (i - 1) * R * 0.5;
          S.push({ k: 'line', pts: [[-R * ca - off * sa, -R * sa + off * ca], [R * ca - off * sa, R * sa + off * ca]], stroke: '#5d9bc4', sw: 0.35 * u, op: 0.9 });
        }
        if (detail) F.push({ x: -R * 0.55, y: R * 0.5, name: 'Irrigation', note: `level ${info.upgrades?.irrigation}` });
      }
      S.push({ k: 'circle', x: 0, y: 0, r: 4.6 * u, fill: '#a88a55', stroke: '#6b5a2a', sw: 0.15 * u });
      house(-1.3 * u, -0.6 * u, 3 * u, 2.2 * u, -12, '#8b4a2b');
      house(1.9 * u, 1.2 * u, 3.4 * u, 2.4 * u, 20, '#7a2f24');
      for (let i = 0; i < Math.min(4, 1 + up('granary')); i++) S.push({ k: 'circle', x: -2.6 * u + i * 1.5 * u, y: 2.9 * u, r: 0.7 * u, fill: '#d9c98f', stroke: ink, sw: 0.14 * u });
      flag(0.3 * u, -2.2 * u);
      barracks(-R * 0.62, -R * 0.55);
      if (detail) F.push({ x: -1.3 * u, y: -2.6 * u, name: 'Farmhouse' }, { x: 2.6 * u, y: 3.4 * u, name: 'Barn' }, { x: -2 * u, y: 4.6 * u, name: 'Granary', note: up('granary') ? `level ${info.upgrades?.granary}` : undefined }, { x: R * 0.5, y: -R * 0.6, name: 'Fields', note: `${rows * cols} plots` });
      break;
    }
    case 'village': {
      ground('#9db067', '#5f7a3a');
      S.push({ k: 'line', pts: [[-R * 0.9, 0.5 * u], [-2 * u, 0], [2 * u, 0], [R * 0.9, -0.8 * u]], stroke: '#b89b6a', sw: 1.3 * u, round: true });
      S.push({ k: 'line', pts: [[0, -R * 0.9], [0.3 * u, 0], [-0.4 * u, R * 0.9]], stroke: '#b89b6a', sw: 1.1 * u, round: true });
      S.push({ k: 'circle', x: 0, y: 0, r: 2.6 * u, fill: '#b89b6a' });
      for (const [x, y] of spots(6 + lv * 2 + up('houses') * 2, 3.3 * u, 3.6 * u)) house(x, y, (2.2 + r() * 1.2) * u, (1.7 + r() * 0.7) * u, Math.round(r() * 180));
      S.push({ k: 'circle', x: 0, y: 0, r: 0.9 * u, fill: '#6f8fa8', stroke: ink, sw: 0.2 * u });
      if (lv >= 2 || detail) { house(-3.4 * u, -3.2 * u, 2.2 * u, 3.4 * u, 0, '#6b5a48'); S.push({ k: 'line', pts: [[-3.4 * u, -5.6 * u], [-3.4 * u, -4.4 * u]], stroke: ink, sw: 0.2 * u }, { k: 'line', pts: [[-3.9 * u, -5.1 * u], [-2.9 * u, -5.1 * u]], stroke: ink, sw: 0.2 * u }); }
      if (up('market')) for (let i = 0; i < Math.min(4, up('market') + 1); i++) S.push({ k: 'rect', x: 1.4 * u + i * 1.5 * u, y: 1.4 * u, w: 1.2 * u, h: 0.9 * u, fill: ['#c0563a', '#d9b25a', '#5f86a8', '#7a9b56'][i % 4], stroke: ink, sw: 0.12 * u });
      flag(1.4 * u, -1 * u);
      barracks(R * 0.25, R * 0.45);
      if (detail) F.push({ x: 0, y: -1.6 * u, name: 'Well' }, { x: -3.4 * u, y: -6.2 * u, name: 'Chapel' }, { x: R * 0.55, y: -R * 0.5, name: 'Houses' }, ...(up('market') ? [{ x: 3.6 * u, y: 3 * u, name: 'Market', note: `level ${info.upgrades?.market}` }] : []));
      break;
    }
    case 'city': {
      ground('#b7ab93', '#3a2e22');
      // Streets from the middle to the gates, and a ring street.
      const n = info.wards?.n ?? MIN_WARDS, gates = cityStreets(poly, info.id, n);
      const wards = cityWards(poly, R, info.id, n), used = (info.wards?.used ?? []).map((i) => wards[i]);
      for (const g of gates) S.push({ k: 'line', pts: [[0, 0], g], stroke: '#cdc2a8', sw: 1.4 * u, round: true });
      S.push({ k: 'poly', pts: shrink(poly, 0.55), fill: 'none', stroke: '#cdc2a8', sw: 0.9 * u });
      for (const [x, y] of spots(18 + lv * 5, 2.7 * u, 4.4 * u, shrink(poly, 0.84))) {
        if (used.some((w) => Math.hypot(x - w.c[0], y - w.c[1]) < w.r * 0.95 + (n > 6 ? u : 0))) continue; // room for the ward's sign
        house(x, y, (1.9 + r() * 1.3) * u, (1.5 + r() * 0.8) * u, Math.round(r() * 180));
      }
      S.push({ k: 'circle', x: 0, y: 0, r: 3.6 * u, fill: '#cdc2a8', stroke: '#857a65', sw: 0.2 * u });
      house(0, -0.3 * u, 4.2 * u, 3 * u, 0, '#5e3b2b');
      // Walls with towers and gates; City walls improvements thicken them.
      const wsw = (0.9 + 0.12 * up('walls')) * u;
      S.push({ k: 'poly', pts: shrink(poly, 0.95), fill: 'none', stroke: '#3a2e22', sw: wsw + 0.5 * u });
      S.push({ k: 'poly', pts: shrink(poly, 0.95), fill: 'none', stroke: '#9a927f', sw: wsw });
      for (const p of shrink(poly, 0.95)) tower(p[0], p[1], 1.25 * u);
      for (const g of gates) S.push({ k: 'rect', x: g[0] * 0.95 - 1.1 * u, y: g[1] * 0.95 - 1.1 * u, w: 2.2 * u, h: 2.2 * u, rx: 0.3 * u, fill: '#5a3d22', stroke: '#2a1c10', sw: 0.2 * u });
      flag(0, -1.6 * u);
      barracks(-R * 0.6, R * 0.3);
      if (detail) F.push({ x: 0, y: 2.6 * u, name: 'Town hall', note: up('hall') ? `Guild hall ${info.upgrades?.hall}` : undefined }, { x: gates[0][0] * 0.8, y: gates[0][1] * 0.8, name: 'Gate' }, { x: 0, y: -R * 0.97, name: 'City walls', note: up('walls') ? `level ${info.upgrades?.walls}` : undefined });
      break;
    }
    case 'camp': {
      ground('#b39b6c', '#6b5a3a');
      S.push({ k: 'poly', pts: shrink(poly, 0.88), fill: '#a58c5d', stroke: '#5a3d22', sw: (0.45 + 0.12 * up('palisade')) * u, dash: `${0.7 * u} ${0.5 * u}` });
      for (const [x, y] of spots(3 + lv + up('hunters'), 3.4 * u, 3.4 * u, shrink(poly, 0.72))) tent(x, y, (1.3 + r() * 0.5) * u);
      S.push({ k: 'circle', x: 0, y: 0, r: 1.5 * u, fill: '#5a4632' }, { k: 'circle', x: 0, y: 0, r: 0.8 * u, fill: '#e2872e' }, { k: 'circle', x: 0, y: 0, r: 0.4 * u, fill: '#f6d365' });
      if (lv >= 2 || detail) { S.push({ k: 'rect', x: R * 0.42, y: -R * 0.55, w: 1.8 * u, h: 1.8 * u, fill: '#7a5a36', stroke: ink, sw: 0.18 * u }); }
      flag(1.6 * u, -1.2 * u);
      barracks(-R * 0.55, R * 0.25);
      if (detail) F.push({ x: 0, y: 2.6 * u, name: 'Fire pit' }, { x: R * 0.47, y: -R * 0.62, name: 'Lookout' }, { x: -R * 0.3, y: -R * 0.55, name: 'Hunters\' tents', note: up('hunters') ? `Hunters ${info.upgrades?.hunters}` : undefined }, { x: R * 0.2, y: R * 0.8, name: 'Palisade', note: up('palisade') ? `level ${info.upgrades?.palisade}` : undefined });
      break;
    }
    case 'mine': {
      ground('#8f8777', '#4a443a');
      for (let i = 0; i < 4; i++) S.push({ k: 'circle', x: -1 * u, y: -0.6 * u, r: (7.5 - i * 1.7) * u, fill: ['#7d7566', '#6b6457', '#575147', '#3f3a33'][i], stroke: '#2f2b25', sw: 0.14 * u });
      for (let i = 0; i < Math.min(5, 1 + Math.floor(lv / 2) + up('shafts')); i++) {
        const a = -0.4 + i * 1.25, x = -1 * u + Math.cos(a) * 3.4 * u, y = -0.6 * u + Math.sin(a) * 3.4 * u;
        S.push({ k: 'rect', x: x - 0.8 * u, y: y - 0.7 * u, w: 1.6 * u, h: 1.4 * u, rx: 0.6 * u, fill: '#15120e', stroke: '#6b4a2a', sw: 0.22 * u });
      }
      S.push({ k: 'line', pts: [[1.8 * u, 0.8 * u], [5 * u, 3.2 * u], [R * 0.82, 4.4 * u]], stroke: '#4a3220', sw: 0.5 * u, dash: `${0.5 * u} ${0.35 * u}` });
      for (let i = 0; i < Math.min(5, 1 + up('carts')); i++) S.push({ k: 'rect', x: 3 * u + i * 1.3 * u, y: 1.2 * u + i * 0.95 * u, w: 1 * u, h: 0.7 * u, rot: 35, fill: '#6b4a2a', stroke: ink, sw: 0.12 * u });
      for (const [x, y] of spots(3 + Math.floor(lv / 2), 3 * u, 8.6 * u, shrink(poly, 0.85), 1)) S.push({ k: 'circle', x, y, r: (1.1 + r() * 0.7) * u, fill: '#a39a86', stroke: '#5a5346', sw: 0.14 * u });
      house(5.4 * u, -5 * u, 2.6 * u, 1.9 * u, -20, '#6b5a48');
      flag(6.6 * u, -5.4 * u);
      barracks(-R * 0.7, R * 0.52);
      if (detail) F.push({ x: -1 * u, y: -0.6 * u, name: 'The pit' }, { x: 5.4 * u, y: -7 * u, name: 'Miners\' hut' }, { x: 5.6 * u, y: 5.4 * u, name: 'Ore carts', note: up('carts') ? `level ${info.upgrades?.carts}` : undefined }, { x: -5 * u, y: -6.4 * u, name: 'Shafts', note: up('shafts') ? `Deeper shafts ${info.upgrades?.shafts}` : undefined });
      break;
    }
    case 'sawmill': {
      ground('#8fa864', '#4f6a3a');
      const st: Pt[] = [[-R, -R * 0.2], [-R * 0.4, -R * 0.35], [R * 0.1, -R * 0.05], [R * 0.6, -R * 0.3], [R, -R * 0.15]];
      S.push({ k: 'line', pts: st, stroke: '#5d9bc4', sw: 1.5 * u, round: true }, { k: 'line', pts: st, stroke: '#8cc0df', sw: 0.5 * u, round: true, op: 0.8 });
      for (const [x, y] of spots(7 + lv, 2.6 * u, R * 0.62, poly, 0.95)) tree(x, y, (1.1 + r() * 0.6) * u);
      for (const [x, y] of spots(5 + lv, 2 * u, 3.5 * u, shrink(poly, 0.6))) S.push({ k: 'circle', x, y, r: 0.45 * u, fill: '#c9a878', stroke: '#6b4a2a', sw: 0.12 * u });
      house(0.2 * u, 1 * u, 4 * u, 2.4 * u, 8, '#7a5a36');
      S.push({ k: 'circle', x: 0.6 * u, y: -0.9 * u, r: 1.4 * u, fill: 'none', stroke: '#4a3220', sw: 0.35 * u }, { k: 'line', pts: [[-0.8 * u, -0.9 * u], [2 * u, -0.9 * u]], stroke: '#4a3220', sw: 0.2 * u }, { k: 'line', pts: [[0.6 * u, -2.3 * u], [0.6 * u, 0.5 * u]], stroke: '#4a3220', sw: 0.2 * u });
      for (let i = 0; i < Math.min(5, 1 + Math.floor(lv / 2) + up('yard')); i++)
        for (let j = 0; j < 3; j++) S.push({ k: 'rect', x: -6.4 * u + i * 2.1 * u, y: 3.8 * u + j * 0.6 * u, w: 1.8 * u, h: 0.5 * u, rx: 0.25 * u, fill: '#a9834f', stroke: '#5a3d22', sw: 0.1 * u });
      flag(2.6 * u, 0.6 * u);
      barracks(R * 0.3, R * 0.45);
      if (detail) F.push({ x: 0.6 * u, y: -3 * u, name: 'Water wheel' }, { x: 0.2 * u, y: 3 * u, name: 'Saw pit', note: up('saws') ? `Better saws ${info.upgrades?.saws}` : undefined }, { x: -4.4 * u, y: 6.2 * u, name: 'Lumber yard', note: up('yard') ? `level ${info.upgrades?.yard}` : undefined });
      break;
    }
    case 'garden': {
      ground('#86b06a', '#2f5a2a');
      S.push({ k: 'poly', pts: shrink(poly, 0.9), fill: 'none', stroke: '#3f6a34', sw: 0.8 * u });
      const petals = ['#d9577a', '#e6c84a', '#b46ad9', '#f08a4b', '#ffffff'];
      const beds = 4 + Math.min(4, lv + up('beds'));
      for (let i = 0; i < beds; i++) {
        const a = (i / beds) * Math.PI * 2 + 0.3, x = Math.cos(a) * R * 0.52, y = Math.sin(a) * R * 0.52, rot = (a * 180) / Math.PI + 90;
        S.push({ k: 'rect', x: x - 2.2 * u, y: y - 0.9 * u, w: 4.4 * u, h: 1.8 * u, rot, rx: 0.4 * u, fill: '#6b4a2a', stroke: '#3a2a16', sw: 0.12 * u });
        const col = petals[i % petals.length];
        for (let k2 = 0; k2 < 4; k2++) {
          const t = (k2 - 1.5) * 1.05 * u, ca = Math.cos((rot * Math.PI) / 180), sa = Math.sin((rot * Math.PI) / 180);
          S.push({ k: 'circle', x: x + ca * t, y: y + sa * t, r: 0.42 * u, fill: col });
        }
      }
      for (let i = 0; i <= Math.min(2, up('fountains')); i++) {
        const fx = i === 0 ? 0 : (i === 1 ? -1 : 1) * R * 0.2, fy = i === 0 ? 0 : R * 0.12;
        S.push({ k: 'circle', x: fx, y: fy, r: (i === 0 ? 1.9 : 1.1) * u, fill: '#cfd6d8', stroke: '#6f7a7d', sw: 0.2 * u }, { k: 'circle', x: fx, y: fy, r: (i === 0 ? 1.2 : 0.65) * u, fill: '#6fb4d9' });
      }
      for (const [x, y] of spots(4 + Math.floor(lv / 2), 3 * u, R * 0.74, poly, 0.9)) tree(x, y, 1 * u, '#5f9a44');
      flag(2.4 * u, -1.8 * u);
      barracks(-R * 0.2, R * 0.2);
      if (detail) F.push({ x: 0, y: -2.6 * u, name: 'Fountain', note: up('fountains') ? `level ${info.upgrades?.fountains}` : undefined }, { x: R * 0.55, y: R * 0.3, name: 'Herb beds', note: up('beds') ? `level ${info.upgrades?.beds}` : undefined }, { x: -R * 0.62, y: -R * 0.5, name: 'Fruit trees' });
      break;
    }
    case 'watchtower': {
      ground('#a89970', '#5a4b33');
      S.push({ k: 'poly', pts: shrink(poly, 0.85), fill: '#b3a47a', stroke: '#5a3d22', sw: 0.5 * u, dash: `${0.7 * u} ${0.5 * u}` });
      S.push({ k: 'rect', x: -2.4 * u, y: -2.4 * u, w: 4.8 * u, h: 4.8 * u, fill: '#8d8573', stroke: ink, sw: 0.3 * u }, { k: 'rect', x: -1.5 * u, y: -1.5 * u, w: 3 * u, h: 3 * u, fill: '#6b4a2a', stroke: ink, sw: 0.2 * u });
      for (const [x, y] of [[-2.4, -2.4], [2.4, -2.4], [-2.4, 2.4], [2.4, 2.4]]) S.push({ k: 'rect', x: x * u - 0.5 * u, y: y * u - 0.5 * u, w: 1 * u, h: 1 * u, fill: '#a39a86', stroke: ink, sw: 0.14 * u });
      for (let i = 0; i < Math.min(4, 1 + up('bows')); i++) { const a = 0.6 + i * 1.5; S.push({ k: 'circle', x: Math.cos(a) * R * 0.6, y: Math.sin(a) * R * 0.6, r: 0.9 * u, fill: '#e9dcc0', stroke: '#9b2d14', sw: 0.3 * u }, { k: 'circle', x: Math.cos(a) * R * 0.6, y: Math.sin(a) * R * 0.6, r: 0.3 * u, fill: '#9b2d14' }); }
      if (up('barracks') || detail) house(-R * 0.5, R * 0.45, 3 * u, 1.8 * u, 15, '#6b5a48');
      flag(0, -0.4 * u);
      barracks(R * 0.2, R * 0.45);
      if (detail) F.push({ x: 0, y: 3.6 * u, name: 'Archer tower' }, { x: R * 0.5, y: -R * 0.45, name: 'Archery butts', note: up('bows') ? `Longbows ${info.upgrades?.bows}` : undefined }, { x: -R * 0.5, y: R * 0.68, name: 'Barracks', note: up('barracks') ? `level ${info.upgrades?.barracks}` : undefined });
      break;
    }
    case 'castle': {
      ground('#8fa06a', '#4a5a34');
      S.push({ k: 'poly', pts: shrink(poly, 0.9), fill: '#5d9bc4', stroke: '#3f6f93', sw: 0.2 * u }, { k: 'poly', pts: shrink(poly, 0.76), fill: '#a39a86', stroke: ink, sw: 0.2 * u });
      const ring = (f: number, w: number) => {
        S.push({ k: 'poly', pts: shrink(poly, f), fill: 'none', stroke: '#2f2b25', sw: (w + 0.45) * u }, { k: 'poly', pts: shrink(poly, f), fill: 'none', stroke: '#8d8573', sw: w * u });
        for (const p of shrink(poly, f)) tower(p[0], p[1], 1.35 * u);
      };
      ring(0.72, 0.85 + 0.12 * up('walls'));
      if (lv >= 4) ring(0.46, 0.7);
      for (const [x, y] of spots(2 + lv, 2.8 * u, 5 * u, shrink(poly, 0.62))) house(x, y, 2.2 * u, 1.6 * u, Math.round(r() * 180), '#6b5a48');
      S.push({ k: 'rect', x: -2.6 * u, y: -2.6 * u, w: 5.2 * u, h: 5.2 * u, fill: '#7d7566', stroke: ink, sw: 0.3 * u }, { k: 'rect', x: -1.6 * u, y: -1.6 * u, w: 3.2 * u, h: 3.2 * u, fill: '#5e584c', stroke: ink, sw: 0.18 * u });
      for (const [x, y] of [[-2.6, -2.6], [2.6, -2.6], [-2.6, 2.6], [2.6, 2.6]]) tower(x * u, y * u, 1 * u, '#8d8573');
      // The gate and its bridge over the moat.
      const g0 = poly[0], g1 = poly[1], gx = (g0[0] + g1[0]) / 2, gy = (g0[1] + g1[1]) / 2;
      S.push({ k: 'line', pts: [[gx * 0.68, gy * 0.68], [gx * 0.98, gy * 0.98]], stroke: '#6b4a2a', sw: 1.5 * u });
      flag(0, -0.6 * u);
      barracks(-R * 0.34, R * 0.26);
      if (detail) F.push({ x: 0, y: 4 * u, name: 'Keep' }, { x: gx * 0.84, y: gy * 0.84 - 1.6 * u, name: 'Drawbridge' }, { x: -R * 0.55, y: -R * 0.62, name: 'Curtain wall', note: up('walls') ? `Thicker walls ${info.upgrades?.walls}` : undefined }, { x: R * 0.6, y: R * 0.72, name: 'Moat' });
      break;
    }
    default: {
      ground('#b39b6c');
      house(0, 0, 3 * u, 2.2 * u, 0);
      flag(1.8 * u, -1 * u);
    }
  }
  if (info.resting) {
    // Plundered or burned: smoke over the roofs.
    for (let i = 0; i < 3; i++) S.push({ k: 'circle', x: (-2 + i * 2.2) * u, y: (-3 - i * 1.3) * u, r: (1.6 + i * 0.5) * u, fill: '#2a2622', op: 0.45 });
  }
  return { shapes: S, features: F };
}

export const ptsAttr = (pts: Pt[]) => pts.map((p) => `${p[0].toFixed(1)},${p[1].toFixed(1)}`).join(' ');
