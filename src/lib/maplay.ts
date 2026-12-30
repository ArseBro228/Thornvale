// The world map as plain data: where the lands lie and who holds them (Lay), and the shapes that follow from it: every land's outline and
// the borders of kingdoms and realms. Working them out (mapshapes.ts) is the longest piece of work in the game, seconds on a slow phone, so
// the map's worker does it and the result is kept on the device (geocache.ts). This file is the page's half: what it sends and what it gets.
import type { Pt } from './mapgeo';
import type { Shape, TileWorld } from './maptiledraw';
import { terrainOf, type Ground } from './mapterrain';
import { hashOf } from './bake';

/** Raise this when a shape comes out differently (tests/unit/mapgeo.test.ts sees it): what the devices have kept is then made anew. */
export const SHAPES = 1;

/** The relief and the grain of the ground are baked at one pixel per unit of a square this many units wide, whose edges fit together. */
export const GRAIN = 1024;

/** What the shapes are made from: plain data, so it can be sent to the worker. */
export type Lay = {
  /** Map units per step. */
  step: number;
  box: TileWorld['box'];
  /** The rim of the world. */
  outline: Pt[];
  /** Open sea around the lands: the radius of the world and of the disc in its middle, in steps. */
  sea: { disc: number; world: number } | null;
  /** The lands, then the far lands. `realm`: whose land it is, for lands that share a border. */
  lands: (Ground & { side: string | null; realm: string | null; far: boolean; sunless: boolean; /** Which side of the rivers it lies on (v0.45.4). */ bank?: string | null })[];
  /** v0.45.4: the roads that cross a river, as places in `lands`, and how: by the main bridge of the border, or at a ford. */
  over?: { a: number; b: number; kind: 'bridge' | 'ford' }[];
  /** The realms to draw, in the order their names are placed. */
  realms: { key: string; title: string }[];
  /** What the outlines and the borders are kept under. */
  key: string;
  borders: string;
};
/** The outlines as the page gets them: corners per land, all corners in one row, and the points of the open sea in steps. */
export type Laid = { n: Uint8Array; xy: Float64Array; sea: Float64Array; /** x, y for each of `over`: where its road meets the river (NaN where the two lands share no border). */ over: Float64Array };
export type Borders = { kingdoms: { side: string; edges: Shape[] }[]; realms: { key: string; edges: Shape[]; x: number; y: number; shown: boolean }[] };

/** Everything the shapes depend on, with the names they are kept under. */
export function layOf(l: Omit<Lay, 'key' | 'borders'>): Lay {
  const key = hashOf(`${SHAPES}|${l.step}|${l.sea ? `${l.sea.disc},${l.sea.world}` : ''}|${l.lands.map((r) => `${r.id}:${r.x}:${r.y}`).join(';')}|${l.outline.map((q) => `${q[0].toFixed(1)},${q[1].toFixed(1)}`).join(';')}${l.over?.length ? `|${l.lands.map((r) => r.bank ?? '').join()}|${l.over.map((o) => `${o.a}-${o.b}${o.kind[0]}`).join()}` : ''}`);
  return { ...l, key, borders: hashOf(`${key}|${l.lands.map((r) => `${r.side ?? ''}/${r.water ? '~' : (r.realm ?? '')}`).join()}|${l.realms.map((x) => x.key + x.title).join()}`) };
}
/** What the tiles' world is kept under; `kinds`: the drawings there are, in the order of the symbol sheet. */
export const worldKey = (l: Lay, kinds: string[]) =>
  hashOf(`${l.key}|${kinds.join()}|${Object.values(l.box).join()}|${l.lands.map((r) => `${terrainOf(r)}:${r.water ? 1 : 0}:${r.parent ?? ''}`).join()}`);
/** What the colour washes are kept under. */
export const washKey = (l: Lay) => hashOf(`${l.key}|${l.lands.map((r) => `${r.water ? '~' : terrainOf(r)}${r.sunless ? '*' : ''}`).join()}`);

/** The outlines of the lands as lists of corners. */
export function polysOf(l: Laid): Pt[][] {
  let o = 0;
  return Array.from(l.n, (n) => Array.from({ length: n }, () => [l.xy[o++], l.xy[o++]] as Pt));
}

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
