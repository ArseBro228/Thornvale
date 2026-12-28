// The shapes of the world map, worked out from where the lands lie and who holds them (maplay.ts): the points of the open sea, every land's
// outline, the borders of kingdoms and realms, what the tiles are painted from, and the lands' colours. This runs in the map's worker
// (maptiles.worker.ts); the page loads it only where a browser has no such workers.
import { bboxOf, cells, cellsNear, groupBorder, inside, seaPoints, wobblyEdge, wobblyPath, type Pt } from './mapgeo';
import { LANDMARK, terrainOf, type Ground } from './mapterrain';
import { terrainSymbols } from './mapplace';
import type { Shape, TileWorld } from './maptiledraw';
import { mix, worldKey, type Borders, type Laid, type Lay } from './maplay';
import { made } from './geocache';
import type { Terrain } from './types';

/** How far a border may wander from the straight line. The page draws single outlines with it, too. */
export const WOBBLE = 7;
type Cells = { all: Pt[]; polys: Pt[][]; across: (number[] | null)[]; d: string[] };
let last: { key: string; cells: Cells } | null = null;
/** Every cell of the map: the lands, then the open sea. */
function cellsOf(l: Lay): Cells {
  if (last?.key === l.key) return last.cells;
  const solid = l.lands.map((r) => [r.x, r.y] as Pt);
  const all = l.sea ? [...solid, ...seaPoints(solid, l.sea.disc, l.sea.world)] : solid;
  const at = all.map(([x, y]) => [x * l.step, y * l.step] as Pt);
  const near = l.sea ? cellsNear(at, l.outline, 4 * l.step) : cells(at, l.outline).map((poly) => ({ poly, across: null }));
  const polys = near.map((c) => c.poly);
  last = { key: l.key, cells: { all, polys, across: near.map((c) => c.across), d: polys.map((p) => wobblyPath(p, WOBBLE)) } };
  return last.cells;
}
/** The outlines of the lands, packed for the page. */
export function laidOut(l: Lay): Laid {
  const c = cellsOf(l), polys = c.polys.slice(0, l.lands.length), xy = new Float64Array(polys.reduce((a, p) => a + p.length * 2, 0));
  let o = 0;
  for (const p of polys) for (const q of p) { xy[o++] = q[0]; xy[o++] = q[1]; }
  return { n: Uint8Array.from(polys, (p) => p.length), xy, sea: Float64Array.from(c.all.slice(l.lands.length).flat()) };
}
const shape = (pts: Pt[]): Shape => ({ p: new Float32Array(pts.flat()), b: bboxOf(pts) });
/** The points of a path made only of M, L and Z, one list per M. */
function pointsOf(d: string): Pt[][] {
  return d.split('M').filter(Boolean).map((sub) => sub.replace('Z', '').split('L').map((q) => q.split(' ').map(Number) as Pt));
}
const shapesOf = (d: string): Shape[] => pointsOf(d).map(shape);

/** v0.21.4: the coastlines of the round world and the continents (edges between land and the open sea). */
function coastOf(l: Lay, c: Cells): Shape[] {
  if (!l.sea) return [];
  const n = l.lands.length;
  let d = '';
  c.polys.forEach((poly, i) => {
    const across = c.across[i];
    if (i >= n || l.lands[i].water || !across) return;
    poly.forEach((a, k) => {
      if (across[k] < n) return;
      const b = poly[(k + 1) % poly.length];
      if (Math.hypot(b[0] - a[0], b[1] - a[1]) < 0.5) return;
      d += 'M' + wobblyEdge(a, b, WOBBLE).map(([x, y]) => `${x.toFixed(1)} ${y.toFixed(1)}`).join('L');
    });
  });
  return shapesOf(d);
}

/** The borders of kingdoms and realms, and where the realms' names go. */
export function bordersOf(l: Lay): Borders {
  const { all, polys } = cellsOf(l), n = l.lands.length;
  const side = all.map((_, i) => (i < n ? l.lands[i].side : null)), realm = all.map((_, i) => (i >= n || l.lands[i].water ? '~' : l.lands[i].realm));
  const placed: { x: number; y: number; w: number }[] = [];
  return {
    kingdoms: [...new Set(side.filter((k): k is string => !!k))].map((key) => ({ side: key, edges: shapesOf(groupBorder(polys, side, key, WOBBLE)) })),
    realms: l.realms.map(({ key, title }) => {
      const own = l.lands.filter((r) => !r.water && r.realm === key), mine = polys.filter((_, i) => i < n && realm[i] === key);
      // The name goes inside the realm, clear of every land's node and name, and of other realm names.
      const w = title.length * 10.5 + 16;
      const free = (x: number, y: number) =>
        [[x - w / 2, y], [x + w / 2, y], [x, y]].every((pt) => mine.some((poly) => inside(pt as Pt, poly))) &&
        l.lands.every((r) => r.far || Math.abs(x - r.x * l.step) > w / 2 + 78 || y < r.y * l.step - 42 || y > r.y * l.step + 80) &&
        placed.every((o) => Math.abs(x - o.x) > (w + o.w) / 2 || Math.abs(y - o.y) > 26);
      const cx = (own.reduce((a, r) => a + r.x, 0) / own.length) * l.step, cy = (own.reduce((a, r) => a + r.y, 0) / own.length) * l.step;
      let best: Pt | null = null, bestD = Infinity;
      for (const poly of mine) {
        const [x0, y0, x1, y1] = bboxOf(poly);
        for (let y = y0; y < y1; y += 12)
          for (let x = x0; x < x1; x += 12) {
            const d = Math.hypot(x - cx, y - cy);
            if (d < bestD && free(x, y)) [best, bestD] = [[x, y], d];
          }
      }
      const [x, y] = best ?? [cx, cy];
      if (best) placed.push({ x, y, w });
      return { key, edges: shapesOf(groupBorder(polys, realm, key, WOBBLE)), x, y, shown: !!best };
    }),
  };
}

/** What the map's tiles are painted from (maptiledraw.ts): outlines, coasts and the places of the terrain's drawings. */
export function worldOf(l: Lay, kinds: string[]): TileWorld {
  const c = cellsOf(l), n = l.lands.length, at = new Map(kinds.map((k, i) => [k, i]));
  const open: Ground[] = c.all.slice(n).map(([x, y], i) => ({ id: `~sea${i}`, x, y, terrain: 'coast', water: true, parent: null }));
  const lands = [...l.lands, ...open].map((r, i) => ({ r, poly: c.polys[i] }));
  const list = terrainSymbols(lands, l.outline, l.box, l.step).filter((s) => at.has(s.k));
  const syms = new Float32Array(list.length * 5);
  list.forEach((s, i) => syms.set([at.get(s.k)!, s.x, s.y, s.f ? -s.s : s.s, s.s], i * 5));
  const ring = pointsOf(wobblyPath(l.outline, WOBBLE))[0] ?? [[0, 0]], round = [...ring, ring[0]], edge: Shape[] = [];
  for (let i = 0; i < round.length - 1; i += 24) edge.push(shape(round.slice(i, i + 25)));
  return {
    box: l.box, outline: shape(ring), edge, syms,
    lands: c.d.filter((_, i) => !lands[i].r.water).map((d) => shape(pointsOf(d)[0] ?? [[0, 0]])),
    seas: lands.filter((x) => x.r.water).map((x) => bboxOf(x.poly)),
    coast: coastOf(l, c),
    landmarks: Object.values(LANDMARK).map((k) => at.get(k!) ?? -1),
  };
}
// v0.29.8: the map is painted like the game's icons and art: ink and muted gouache on old, smoke-darkened vellum,
// with antique gold as the only bright colour. Each land's wash is a quiet earth tone, not a bright paint.
const TINT: Record<Terrain, string> = {
  meadow: '#6f7a4c', fen: '#4f6a60', highland: '#76744a', ash: '#7c5a3e', wither: '#5c4d5a', mountain: '#6e6456', fog: '#8a8780',
  fungal: '#4b5440', coast: '#4b6670', volcano: '#6a2e1e', desert: '#9c8250', ice: '#93a3a6', cavern: '#5d5246', storm: '#4c5062', crystal: '#655a78',
};
/** Open water under the tiles' own water (seen only where a coast's edge is soft). */
const SEA = '#24373b';

/** The lands' colours as SVG. Like a hand-coloured atlas: each land's colour is laid on thin and gathers along its border. */
export function washOf(l: Lay): string {
  const { d } = cellsOf(l), n = l.lands.length;
  // v0.38.6: there is no sun on the Sunless Coast, so its colours lie under a night-blue shade (and a second one is washed over them).
  const tint = (i: number) => (i >= n || l.lands[i].water ? SEA : l.lands[i].sunless ? mix(TINT[terrainOf(l.lands[i])], 0.6, '#141a3c') : TINT[terrainOf(l.lands[i])]);
  const dry = l.lands.map((_, i) => i).filter((i) => !l.lands[i].water);
  return (
    `<defs><filter id="w"><feGaussianBlur stdDeviation="8"/></filter><filter id="v"><feGaussianBlur stdDeviation="13"/></filter><clipPath id="c"><path d="${wobblyPath(l.outline, WOBBLE)}"/></clipPath></defs><g clip-path="url(#c)">` +
    `<g filter="url(#w)" opacity="0.52">${d.map((p, i) => `<path d="${p}" fill="${tint(i)}"/>`).join('')}</g>` +
    `<g filter="url(#w)" opacity="0.46" fill="#0b1236">${dry.filter((i) => l.lands[i].sunless).map((i) => `<path d="${d[i]}"/>`).join('')}</g>` +
    `<g filter="url(#v)" opacity="0.5" fill="none" stroke-width="30" stroke-linejoin="round">${dry.map((i) => `<path d="${d[i]}" stroke="${mix(tint(i), 0.72, '#1a120a')}"/>`).join('')}</g></g>`
  );
}

/** What the page can ask for. */
export type Wish = { shapes: Lay } | { world: Lay; kinds: string[] } | { wash: Lay };
/** Answers it, from the device where it is kept there. The tiles' world goes to `tiler`, who alone needs it. */
export async function answer(w: Wish, tiler: { setWorld: (w: TileWorld) => void }): Promise<unknown> {
  if ('shapes' in w) {
    const l = w.shapes;
    return { laid: await made('lands', l.key, () => laidOut(l)), borders: await made('borders', l.borders, () => bordersOf(l)) } satisfies { laid: Laid; borders: Borders };
  }
  if ('wash' in w) return new Blob([washOf(w.wash)]);
  tiler.setWorld(await made('world', worldKey(w.world, w.kinds), () => worldOf(w.world, w.kinds)));
  return true;
}
