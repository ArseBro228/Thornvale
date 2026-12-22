// v0.34.1: the world map's sums: which tiles a view needs, and which names have room (tests/unit/mapfit.test.ts).

/** Pixels per map unit of each step of tiles. */
export const TIERS = [0.0625, 0.125, 0.25, 0.5, 1, 2, 4] as const;
export const TILE = 512;
/** Map units one tile covers. */
export const spanOf = (t: number) => TILE / TIERS[t];

/** The step to show at `scale` pixels per map unit: a tile is enlarged by at most a third. */
export function tierFor(scale: number): number {
  for (let t = 0; t < TIERS.length; t++) if (TIERS[t] * 1.34 >= scale) return t;
  return TIERS.length - 1;
}

export type View = { x0: number; y0: number; x1: number; y1: number };
export type TileAt = { t: number; i: number; j: number };

/** The tiles of step `t` that a view touches, those nearest its middle first. */
export function tilesIn(v: View, box: { x0: number; y0: number; w: number; h: number }, t: number): TileAt[] {
  const s = spanOf(t);
  const i0 = Math.max(0, Math.floor((v.x0 - box.x0) / s)), i1 = Math.min(Math.ceil(box.w / s) - 1, Math.floor((v.x1 - box.x0) / s));
  const j0 = Math.max(0, Math.floor((v.y0 - box.y0) / s)), j1 = Math.min(Math.ceil(box.h / s) - 1, Math.floor((v.y1 - box.y0) / s));
  const cx = ((v.x0 + v.x1) / 2 - box.x0) / s - 0.5, cy = ((v.y0 + v.y1) / 2 - box.y0) / s - 0.5;
  const out: TileAt[] = [];
  for (let j = j0; j <= j1; j++) for (let i = i0; i <= i1; i++) out.push({ t, i, j });
  return out.sort((a, b) => Math.hypot(a.i - cx, a.j - cy) - Math.hypot(b.i - cx, b.j - cy));
}

export type Room = { x0: number; y0: number; x1: number; y1: number };
/** Which names are shown at a zoom: the important ones first, each only where it runs into none before it. */
export function roomForNames<T>(list: { v: T; rank: number; box: Room }[]): Set<T> {
  const cell = 120, grid = new Map<string, Room[]>(), out = new Set<T>();
  for (const { v, box: b } of [...list].sort((p, q) => q.rank - p.rank)) {
    const cells: string[] = [];
    for (let i = Math.floor(b.x0 / cell); i <= Math.floor(b.x1 / cell); i++) for (let j = Math.floor(b.y0 / cell); j <= Math.floor(b.y1 / cell); j++) cells.push(`${i},${j}`);
    if (cells.some((k) => grid.get(k)?.some((o) => o.x0 < b.x1 && o.x1 > b.x0 && o.y0 < b.y1 && o.y1 > b.y0))) continue;
    for (const k of cells) {
      const g = grid.get(k);
      if (g) g.push(b);
      else grid.set(k, [b]);
    }
    out.add(v);
  }
  return out;
}
