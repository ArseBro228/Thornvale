// Where the world map's little terrain drawings stand (trees, reeds, hills, dead trees, peaks, landmarks). Everything
// comes from the land shapes with a fixed seed, so it looks the same for everyone and follows any new land.
// v0.34.1: moved here from MapPaint.svelte; the drawings themselves are in MapSymbols.svelte.
import type { Region, Terrain } from './types';
import { bboxOf, inside, insideOf, rng, seedOf, type Pt } from './mapgeo';
import { geoCached } from './geocache';
import { hashOf } from './bake';

export type Land = { r: Region; poly: Pt[]; d: string };
export type Sym = { k: string; x: number; y: number; s: number; f: boolean };
export const terrainOf = (r: Region): Terrain => r.terrain ?? 'meadow';

const KINDS: Record<Terrain, [string, number][]> = {
  meadow: [['trees', 7], ['field', 2], ['tree', 4]],
  fen: [['reeds', 5], ['pool', 3], ['tree', 1]],
  highland: [['hill', 5], ['thorn', 3], ['trees', 1]],
  ash: [['dune', 5], ['stump', 3]],
  wither: [['dead', 6], ['crack', 2]],
  mountain: [['peak', 8], ['snowpeak', 3]],
  fog: [['fog', 6], ['peak', 1]],
  fungal: [['mushroom', 5], ['darktree', 5], ['web', 1]],
  coast: [['wave', 8], ['rock', 2], ['ship', 1]],
  volcano: [['vent', 3], ['lavacrack', 4], ['smoke', 2], ['blackrock', 3]],
  desert: [['sanddune', 7], ['pillar', 1], ['bones', 1], ['palm', 1]],
  ice: [['icepeak', 4], ['snowpine', 4], ['icecrack', 2]],
  cavern: [['cave', 2], ['boulder', 5], ['stalag', 3]],
  storm: [['darkpeak', 5], ['stormcloud', 3]],
  crystal: [['crystal', 7], ['shard', 3]],
};
// One big landmark per land, so each one reads at a glance.
export const LANDMARK: Partial<Record<Terrain, string>> = {
  volcano: 'volcano', desert: 'temple', ice: 'glacier', cavern: 'cavemouth', storm: 'thunderpeak', crystal: 'spire',
  fungal: 'bigshroom', coast: 'lighthouse',
};
/** Every kind of drawing that can appear on the map. */
export const SYM_KINDS = [...new Set(['peak', 'snowpeak', ...Object.values(KINDS).flatMap((l) => l.map(([k]) => k)), ...Object.values(LANDMARK)])] as string[];

function pick(r: () => number, list: [string, number][]): string {
  const total = list.reduce((a, [, w]) => a + w, 0);
  let x = r() * total;
  for (const [k, w] of list) if ((x -= w) < 0) return k;
  return list[0][0];
}

type Bounds = { x0: number; y0: number; w: number; h: number };
const GRID = 100;
/** Things bucketed in a grid, so each candidate spot checks the few near it, not all 500+. Asks `test` about them until one says yes. */
function gridOf<T>(list: T[], at: (v: T) => Pt, test: (v: T, x: number, y: number) => boolean) {
  const m = new Map<number, T[]>(), key = (i: number, j: number) => (i + 5000) * 10000 + j + 5000;
  for (const v of list) {
    const [x, y] = at(v), k = key(Math.floor(x / GRID), Math.floor(y / GRID)), a = m.get(k);
    if (a) a.push(v);
    else m.set(k, [v]);
  }
  return (x: number, y: number): boolean => {
    const gx = Math.floor(x / GRID), gy = Math.floor(y / GRID);
    for (let i = gx - 1; i <= gx + 1; i++)
      for (let j = gy - 1; j <= gy + 1; j++) {
        const near = m.get(key(i, j));
        if (near) for (const v of near) if (test(v, x, y)) return true;
      }
    return false;
  };
}

/** Smooth random hills between 0 and 1, the same for everyone. */
function noise(x: number, y: number): number {
  const at = (i: number, j: number) => {
    let h = Math.imul(i, 374761393) ^ Math.imul(j, 668265263);
    h = Math.imul(h ^ (h >>> 13), 1274126177);
    return ((h ^ (h >>> 16)) >>> 0) / 4294967296;
  };
  const i = Math.floor(x), j = Math.floor(y), ease = (t: number) => t * t * (3 - 2 * t), u = ease(x - i), v = ease(y - j);
  return (at(i, j) * (1 - u) + at(i + 1, j) * u) * (1 - v) + (at(i, j + 1) * (1 - u) + at(i + 1, j + 1) * u) * v;
}

function place(lands: Land[], outline: Pt[], box: Bounds, step: number): Sym[] {
  /** True where a drawing would sit on a land's marker or its name. */
  const blocked = gridOf(lands.filter((l) => !l.r.water).map((l) => [l.r.x * step, l.r.y * step] as Pt), (n) => n, ([nx, ny], x, y) => {
    const dx = x - nx, dy = y - ny;
    return Math.hypot(dx, dy) < 50 || (Math.abs(dx) < 92 && dy > 20 && dy < 74);
  });
  const symbols = (() => {
    const out: Sym[] = [];
    for (const l of lands) {
      const t = terrainOf(l.r);
      const r = rng(seedOf(l.r.id + t));
      const [x0, y0, x1, y1] = bboxOf(l.poly), within = insideOf(l.poly);
      // Jittered grid, so symbols spread evenly but not in rows.
      // v0.21.4: the open sea (ids starting with ~) gets only a few waves: it is most of the map.
      const gap = l.r.id.startsWith('~') ? 150 : t === 'fog' || t === 'storm' ? 40 : t === 'meadow' || t === 'fen' || t === 'fungal' || t === 'coast' ? 27 : 31;
      const margin = 13;
      for (let y = y0 + gap / 2; y < y1; y += gap)
        for (let x = x0 + gap / 2; x < x1; x += gap) {
          const px = x + (r() - 0.5) * gap * 0.8, py = y + (r() - 0.5) * gap * 0.8;
          // v0.34.1: they grow in groves and ranges with open ground between, not evenly everywhere.
          if (r() < 0.95 - 1.15 * noise(px / 78, py / 78)) continue;
          if (px + margin > x1 || px - margin < x0 || py + margin > y1 || py - margin < y0) continue;   // most of those outside
          if (!within(px, py) || !within(px + margin, py) || !within(px - margin, py) || !within(px, py + margin) || !within(px, py - margin)) continue;
          if (blocked(px, py)) continue;
          out.push({ k: pick(r, KINDS[t]), x: px, y: py, s: 0.75 + r() * 0.5, f: r() < 0.5 });
        }
    }
    // Draw the ones further down last, so they overlap the ones behind them like on a painted map.
    return out.sort((a, b) => a.y - b.y);
  })();

  const landmarks = (() => {
    const out: Sym[] = [];
    for (const l of lands) {
      const k = LANDMARK[terrainOf(l.r)];
      if (!k || l.r.parent || l.r.water) continue; // provinces (v0.4.9) share their land's landmark
      // Try spots around the land's node, furthest first, and take the first one that is clear and inside.
      const r = rng(seedOf(l.r.id + 'landmark'));
      const [nx, ny] = [l.r.x * step, l.r.y * step];
      let best: Pt | null = null;
      for (let i = 0; i < 40 && !best; i++) {
        const a = r() * Math.PI * 2, d = 95 + r() * 60;
        const p: Pt = [nx + Math.cos(a) * d, ny + Math.sin(a) * d];
        const pad = 34;
        if ([p, [p[0] + pad, p[1]], [p[0] - pad, p[1]], [p[0], p[1] + pad * 0.6], [p[0], p[1] - pad]].every((q) => inside(q as Pt, l.poly)) && !blocked(p[0], p[1]))
          best = p;
      }
      if (best) out.push({ k, x: best[0], y: best[1], s: 1, f: false });
    }
    return out;
  })();
  /** True inside open water (v0.5.2): no mountains along the map's edge there, so the sea runs off the map. */
  const water = lands.filter((l) => l.r.water).map((l) => ({ b: bboxOf(l.poly), poly: l.poly }));
  const wet = (x: number, y: number) => water.some(({ b, poly }) => x >= b[0] && x <= b[2] && y >= b[1] && y <= b[3] && inside([x, y], poly));
  const nearLandmark = gridOf(landmarks, (m) => [m.x, m.y], (m, x, y) => Math.hypot(m.x - x, m.y - y) < 46);

  // A ring of mountains just inside the edge of the valley.
  const ring = (() => {
    const out: Sym[] = [];
    const r = rng(1234);
    for (let i = 0; i < outline.length; i++) {
      const a = outline[i], b = outline[(i + 1) % outline.length];
      const len = Math.hypot(b[0] - a[0], b[1] - a[1]);
      const n = Math.floor(len / 30);
      for (let k = 0; k < n; k++) {
        const t = (k + r() * 0.6) / n;
        // Step inward, toward the centre of the map.
        const cx = box.x0 + box.w / 2, cy = box.y0 + box.h / 2;
        let x = a[0] + (b[0] - a[0]) * t, y = a[1] + (b[1] - a[1]) * t;
        const d = Math.hypot(cx - x, cy - y) || 1;
        const inward = 16 + r() * 10;
        x += ((cx - x) / d) * inward;
        y += ((cy - y) / d) * inward;
        if (blocked(x, y) || wet(x, y)) continue;
        out.push({ k: r() < 0.35 ? 'snowpeak' : 'peak', x, y, s: 0.75 + r() * 0.35, f: r() < 0.5 });
      }
    }
    return out.sort((p, q) => p.y - q.y);
  })();
  // Drawing order: the mountain ring, the terrain, then the landmarks on top.
  return [...ring, ...symbols.filter((s) => !nearLandmark(s.x, s.y)), ...landmarks];
}

/** Every drawing of the map in drawing order. The same world always gives the same places, so they are kept on the device. */
export function terrainSymbols(lands: Land[], outline: Pt[], box: Bounds, step: number): Sym[] {
  const key = hashOf(
    `v2|${step}|${box.x0},${box.y0},${box.w},${box.h}|${outline.map((q) => `${q[0].toFixed(1)},${q[1].toFixed(1)}`).join(';')}|` +
      lands.map((l) => `${l.r.id}:${terrainOf(l.r)}:${l.r.water ? 1 : 0}:${l.r.parent ?? ''}:${l.r.x}:${l.r.y}:${l.poly.length}`).join(';'),
  );
  return geoCached<Sym[]>(
    'terrain',
    key,
    () => place(lands, outline, box, step),
    (v) => {
      const kinds = [...new Set(v.map((s) => s.k))];
      const at = new Map(kinds.map((k, i) => [k, i]));
      const nums = new Float32Array(v.length * 5);
      v.forEach((s, i) => nums.set([at.get(s.k)!, s.x, s.y, s.s, s.f ? 1 : 0], i * 5));
      return { kinds, nums };
    },
    (raw) => {
      const { kinds, nums } = raw as { kinds: string[]; nums: Float32Array };
      if (!Array.isArray(kinds) || !(nums instanceof Float32Array)) return null;
      const out: Sym[] = new Array(nums.length / 5);
      for (let i = 0; i < out.length; i++) {
        const o = i * 5;
        out[i] = { k: kinds[nums[o]], x: nums[o + 1], y: nums[o + 2], s: nums[o + 3], f: nums[o + 4] === 1 };
      }
      return out;
    },
  );
}
