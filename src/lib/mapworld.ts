// v0.34.1: turns the world's lands into what the map's tiles are drawn from (maptiledraw.ts): outlines, coasts, the
// places of the terrain symbols, and the baked paper, colour washes and grain.
import type { Terrain } from './types';
import { bakeSvg, hashOf } from './bake';
import { bboxOf, type Pt } from './mapgeo';
import { LANDMARK, terrainOf, terrainSymbols, type Land } from './mapterrain';
import { GRAIN, type Shape, type TileAssets, type TileWorld } from './maptiledraw';
import { tileAssets } from './maptiles';

export type Territory = Land;
type Bounds = TileWorld['box'];

// v0.29.8: the map is painted like the game's icons and art: ink and muted gouache on old, smoke-darkened vellum,
// with antique gold as the only bright colour. Each land's wash is a quiet earth tone, not a bright paint.
const TINT: Record<Terrain, string> = {
  meadow: '#6f7a4c', fen: '#4f6a60', highland: '#76744a', ash: '#7c5a3e', wither: '#5c4d5a', mountain: '#6e6456', fog: '#8a8780',
  fungal: '#4b5440', coast: '#4b6670', volcano: '#6a2e1e', desert: '#9c8250', ice: '#93a3a6', cavern: '#5d5246', storm: '#4c5062', crystal: '#655a78',
};
/** The colour of a land. v0.38.6: there is no sun on the Sunless Coast, so its colours lie under a night-blue shade (and a second one is washed over them below). */
const tintOf = (r: Land['r']) => (r.continent === 'sunless' ? mix(TINT[terrainOf(r)], 0.6, '#141a3c') : TINT[terrainOf(r)]);
/** The vellum, a warm umber-grey: darker than fresh parchment so the gold and the painted icons stand out on it. */
const PAPER = '#a8916a';
/** Open water under the tiles' own water (seen only where a coast's edge is soft). */
const SEA = '#24373b';

const SOFT = '<filter id="tv-soft" x="-1" y="-2" width="3" height="5"><feGaussianBlur stdDeviation="5"/></filter>';

/** `share` of colour `a` (#rrggbb or #rgb) mixed with `b`. */
export function mix(a: string, share: number, b: string): string {
  const rgb = (h: string) => {
    const s = h.replace('#', ''), f = s.length === 3 ? [...s].map((x) => x + x).join('') : s.slice(0, 6), n = parseInt(f, 16);
    return Number.isNaN(n) || f.length !== 6 ? null : [n >> 16, (n >> 8) & 255, n & 255];
  };
  const p = rgb(a), q = rgb(b);
  if (!p || !q) return a;
  return '#' + p.map((v, i) => Math.round(v * share + q[i] * (1 - share)).toString(16).padStart(2, '0')).join('');
}

const shape = (pts: Pt[]): Shape => ({ p: new Float32Array(pts.flat()), b: bboxOf(pts) });
/** The points of a path made only of M, L and Z, one list per M. */
function pointsOf(d: string): Pt[][] {
  return d.split('M').filter(Boolean).map((sub) => sub.replace('Z', '').split('L').map((q) => q.split(' ').map(Number) as Pt));
}
export const groupShapes = (d: string): Shape[] => pointsOf(d).map(shape);
export const pathOf = (d: string): Shape => shape(pointsOf(d)[0] ?? [[0, 0]]);

export function tileWorld(shapes: Map<string, string>, lands: Land[], outline: Pt[], outlinePath: string, coast: string, box: Bounds, step: number): TileWorld {
  const at = new Map([...shapes.keys()].map((k, i) => [k, i]));
  const list = terrainSymbols(lands, outline, box, step).filter((s) => at.has(s.k));
  const syms = new Float32Array(list.length * 5);
  list.forEach((s, i) => syms.set([at.get(s.k)!, s.x, s.y, s.f ? -s.s : s.s, s.s], i * 5));
  const round = pathOf(outlinePath);
  const ring = pointsOf(outlinePath)[0] ?? [];
  ring.push(ring[0]);
  const edge: Shape[] = [];
  for (let i = 0; i < ring.length - 1; i += 24) edge.push(shape(ring.slice(i, i + 25)));
  return {
    box, outline: round, edge, syms,
    lands: lands.filter((l) => !l.r.water).map((l) => pathOf(l.d)),
    seas: lands.filter((l) => l.r.water).map((l) => bboxOf(l.poly)),
    coast: groupShapes(coast),
    landmarks: Object.values(LANDMARK).map((k) => at.get(k!) ?? -1),
  };
}

/** The soft layers under everything, baked into small bitmaps once and kept on the device. */
export function bakedAssets(shapes: Map<string, string>, lands: Land[], outlinePath: string, box: Bounds): Promise<TileAssets | null> {
  const b = { ...box };
  /** Pixels per map unit: these layers are soft, so a coarse bitmap looks the same. */
  const sc = Math.min(0.32, 2400 / Math.max(b.w, b.h));
  const clip = `<clipPath id="c"><path d="${outlinePath}"/></clipPath>`;
  const paper =
    `<defs><filter id="p" x="0" y="0" width="100%" height="100%"><feTurbulence type="fractalNoise" baseFrequency="0.011" numOctaves="4" seed="7"/>` +
    `<feColorMatrix values="0 0 0 0 0.22  0 0 0 0 0.15  0 0 0 0 0.07  0 0 0 0.85 -0.18"/></filter>${clip}</defs>` +
    `<path d="${outlinePath}" fill="${PAPER}"/><g clip-path="url(#c)"><rect x="${b.x0}" y="${b.y0}" width="${b.w}" height="${b.h}" filter="url(#p)"/></g>`;
  // Like a hand-coloured atlas: each land's colour is laid on thin and gathers along its border.
  const dry = lands.filter((l) => !l.r.water);
  const wash =
    `<defs><filter id="w"><feGaussianBlur stdDeviation="8"/></filter><filter id="v"><feGaussianBlur stdDeviation="13"/></filter>${clip}</defs><g clip-path="url(#c)">` +
    `<g filter="url(#w)" opacity="0.52">${lands.map((l) => `<path d="${l.d}" fill="${l.r.water ? SEA : tintOf(l.r)}"/>`).join('')}</g>` +
    `<g filter="url(#w)" opacity="0.46" fill="#0b1236">${dry.filter((l) => l.r.continent === 'sunless').map((l) => `<path d="${l.d}"/>`).join('')}</g>` +
    `<g filter="url(#v)" opacity="0.5" fill="none" stroke-width="30" stroke-linejoin="round">${dry.map((l) => `<path d="${l.d}" stroke="${mix(tintOf(l.r), 0.72, '#1a120a')}"/>`).join('')}</g></g>`;
  const grain =
    `<filter id="g" x="0" y="0" width="100%" height="100%"><feTurbulence type="fractalNoise" baseFrequency="0.85" numOctaves="2" seed="3" stitchTiles="stitch"/>` +
    `<feColorMatrix values="0 0 0 0 0.16  0 0 0 0 0.11  0 0 0 0 0.06  0 0 0 0.3 0"/></filter><rect width="${GRAIN}" height="${GRAIN}" filter="url(#g)"/>`;
  return tileAssets(shapes, SOFT, () => Promise.all([
    bakeSvg('paper3:' + hashOf(paper) + sc, b, paper, sc, 'image/webp'),
    bakeSvg('wash4:' + hashOf(wash) + sc, b, wash, sc, 'image/webp'),
    bakeSvg('grain:2', { x0: 0, y0: 0, w: GRAIN, h: GRAIN }, grain, 2),
  ]), typeof createImageBitmap !== 'undefined');
}
