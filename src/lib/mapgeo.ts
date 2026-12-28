// Geometry for the world map (v0.4.2): every land gets a territory around its point on the map.
// Territories are Voronoi cells of the land points, clipped to a rounded valley outline, with
// hand-drawn looking (wobbly) borders. Shared borders wobble the same way on both sides, so
// neighbouring lands meet without gaps.

export type Pt = [number, number];

/** A rounded-rectangle outline (convex), so half-plane clipping stays simple. */
export function valleyOutline(x0: number, y0: number, x1: number, y1: number, r: number, steps = 6): Pt[] {
  const out: Pt[] = [];
  const corners: [number, number, number][] = [
    [x1 - r, y0 + r, -Math.PI / 2],
    [x1 - r, y1 - r, 0],
    [x0 + r, y1 - r, Math.PI / 2],
    [x0 + r, y0 + r, Math.PI],
  ];
  for (const [cx, cy, a0] of corners)
    for (let i = 0; i <= steps; i++) {
      const a = a0 + (i / steps) * (Math.PI / 2);
      out.push([cx + r * Math.cos(a), cy + r * Math.sin(a)]);
    }
  return out;
}

/** Keeps the part of a convex polygon on the side of the line where (p - m)·n <= 0. */
export function clip(poly: Pt[], m: Pt, n: Pt): Pt[] {
  const side = (p: Pt) => (p[0] - m[0]) * n[0] + (p[1] - m[1]) * n[1];
  const out: Pt[] = [];
  for (let i = 0; i < poly.length; i++) {
    const a = poly[i], b = poly[(i + 1) % poly.length];
    const sa = side(a), sb = side(b);
    if (sa <= 0) out.push(a);
    if ((sa < 0 && sb > 0) || (sa > 0 && sb < 0)) {
      const t = sa / (sa - sb);
      out.push([a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t]);
    }
  }
  return out;
}

/**
 * v0.21.4: Voronoi cells for many sites (the world with its continents and the sea between them: ~1,200 sites).
 * Each cell starts as a square of half-size `reach` around its site and is clipped only by the sites near it
 * (found through a grid) and, near the edge, by the outline, so the work grows with the number of sites, not its
 * square. Every cell also says, for each of its edges, which site lies across it (-1: the outline or nothing),
 * so coastlines can be drawn without searching. Cells must be smaller than `reach` (the sea fills the gaps).
 */
export function cellsNear(sites: Pt[], outline: Pt[], reach: number): { poly: Pt[]; across: number[] }[] {
  const G = reach;
  const grid = new Map<string, number[]>();
  sites.forEach((s, i) => {
    const k = `${Math.floor(s[0] / G)},${Math.floor(s[1] / G)}`;
    const a = grid.get(k);
    if (a) a.push(i);
    else grid.set(k, [i]);
  });
  // The outline's corners, to know which cells come close to it.
  const ox = outline.map((p) => p[0]), oy = outline.map((p) => p[1]);
  const oc: Pt = [(Math.min(...ox) + Math.max(...ox)) / 2, (Math.min(...oy) + Math.max(...oy)) / 2];
  const inR = outline.length ? Math.min(...outline.map((p) => Math.hypot(p[0] - oc[0], p[1] - oc[1]))) : Infinity;
  return sites.map((s, i) => {
    let poly: Pt[] = [[s[0] - reach, s[1] - reach], [s[0] + reach, s[1] - reach], [s[0] + reach, s[1] + reach], [s[0] - reach, s[1] + reach]];
    let across: number[] = [-1, -1, -1, -1];
    const cut = (m: Pt, n: Pt, tag: number) => {
      const side = (p: Pt) => (p[0] - m[0]) * n[0] + (p[1] - m[1]) * n[1];
      const np: Pt[] = [], na: number[] = [];
      for (let k = 0; k < poly.length; k++) {
        const a = poly[k], b = poly[(k + 1) % poly.length], sa = side(a), sb = side(b);
        const at = (): Pt => { const t = sa / (sa - sb); return [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t]; };
        if (sa <= 0) {
          np.push(a); na.push(across[k]);
          if (sb > 0) { np.push(at()); na.push(tag); }
        } else if (sb < 0) {
          np.push(at()); na.push(across[k]);
        }
      }
      poly = np;
      across = na;
    };
    // Near the edge, the outline (convex) cuts too.
    if (Math.hypot(s[0] - oc[0], s[1] - oc[1]) + reach * 1.5 > inR)
      for (let k = 0; k < outline.length; k++) {
        const a = outline[k], b = outline[(k + 1) % outline.length];
        // Outward normal of a clockwise or counter-clockwise ring: pick the one pointing away from the middle.
        let n: Pt = [b[1] - a[1], a[0] - b[0]];
        if ((a[0] - oc[0]) * n[0] + (a[1] - oc[1]) * n[1] < 0) n = [-n[0], -n[1]];
        cut(a, n, -1);
      }
    const gx = Math.floor(s[0] / G), gy = Math.floor(s[1] / G);
    const near: [number, number][] = [];
    for (let x = gx - 2; x <= gx + 2; x++)
      for (let y = gy - 2; y <= gy + 2; y++)
        for (const j of grid.get(`${x},${y}`) ?? []) if (j !== i) near.push([j, Math.hypot(sites[j][0] - s[0], sites[j][1] - s[1])]);
    // Nearest first: the cell shrinks fast and later cuts touch fewer corners. A site more than twice as far as the cell's farthest
    // corner cannot touch it any more, and nor can those behind it.
    near.sort((p, q) => p[1] - q[1]);
    const far = () => 2.001 * Math.max(0, ...poly.map((p) => Math.hypot(p[0] - s[0], p[1] - s[1])));
    let most = far();
    for (const [j, d] of near) {
      if (d > most) break;
      const o = sites[j], was = poly.length, first = poly[0];
      cut([(s[0] + o[0]) / 2, (s[1] + o[1]) / 2], [o[0] - s[0], o[1] - s[1]], j);
      if (poly.length !== was || poly[0] !== first || across.includes(j)) most = far();
    }
    return { poly, across };
  });
}

/**
 * v0.21.4: points of open sea around the round world and its continents, in map steps. The sea is not a land
 * and has no rows in the database: these points only give the coasts their shape and the water its cells.
 * Nothing is placed inside the round world (radius `disc`); outside it, the sea keeps `gap` steps from land,
 * close together near the coasts and further apart in open water.
 */
export function seaPoints(lands: Pt[], disc: number, world: number, gap = 1.45): Pt[] {
  const G = 2;
  const grid = new Map<string, Pt[]>();
  for (const p of lands) {
    const k = `${Math.floor(p[0] / G)},${Math.floor(p[1] / G)}`;
    const a = grid.get(k);
    if (a) a.push(p);
    else grid.set(k, [p]);
  }
  const nearest = (x: number, y: number, max: number) => {
    let best = Infinity;
    const r = Math.ceil(max / G);
    const gx = Math.floor(x / G), gy = Math.floor(y / G);
    for (let i = gx - r; i <= gx + r; i++)
      for (let j = gy - r; j <= gy + r; j++)
        for (const p of grid.get(`${i},${j}`) ?? []) best = Math.min(best, Math.hypot(p[0] - x, p[1] - y));
    return best;
  };
  const out: Pt[] = [];
  const S = 1.8, n = Math.ceil(world / S) + 1;
  for (let row = -n; row <= n; row++)
    for (let col = -n; col <= n; col++) {
      const x = (col + (row & 1 ? 0.5 : 0)) * S, y = row * S * 0.866;
      const r = Math.hypot(x, y);
      if (r <= disc || r > world + S) continue;
      const d = nearest(x, y, 4.5);
      if (d < gap) continue;
      // Open water: one point in four is enough (v0.36.6: from 3.4 steps off the nearest land, the sea is much wider now).
      if (d > 3.4 && ((row & 1) || (col & 1))) continue;
      out.push([x, y]);
    }
  return out;
}

/** One Voronoi cell per site, inside the outline. */
export function cells(sites: Pt[], outline: Pt[]): Pt[][] {
  return sites.map((s, i) => {
    let poly = outline;
    sites.forEach((o, j) => {
      if (i === j) return;
      const m: Pt = [(s[0] + o[0]) / 2, (s[1] + o[1]) / 2];
      poly = clip(poly, m, [o[0] - s[0], o[1] - s[1]]);
    });
    return poly;
  });
}

const r2 = (v: number) => Math.round(v * 10) / 10;
function hash(s: string): number {
  let h = 2166136261;
  for (let i = 0; i < s.length; i++) h = Math.imul(h ^ s.charCodeAt(i), 16777619);
  return h >>> 0;
}

/**
 * Turns a polygon into an SVG path with wobbly edges. Each edge's wobble depends only on its two
 * end points (in sorted order), so the same border drawn from either side comes out identical.
 */
export function wobblyPath(poly: Pt[], amp: number, seg = 18): string {
  if (poly.length < 3) return '';
  const pts: Pt[] = poly.map(([x, y]) => [r2(x), r2(y)]);
  const out: Pt[] = [];
  for (let i = 0; i < pts.length; i++) {
    const a = pts[i], b = pts[(i + 1) % pts.length];
    const len = Math.hypot(b[0] - a[0], b[1] - a[1]);
    if (len < 0.5) continue;
    const flip = a[0] > b[0] || (a[0] === b[0] && a[1] > b[1]);
    const [p, q] = flip ? [b, a] : [a, b];
    const h = hash(`${p}|${q}`);
    const n = Math.max(2, Math.round(len / seg));
    const nx = -(q[1] - p[1]) / len, ny = (q[0] - p[0]) / len;
    const ph1 = (h % 628) / 100, ph2 = ((h >>> 10) % 628) / 100;
    const edge: Pt[] = [];
    for (let k = 0; k < n; k++) {
      const t = k / n;
      const w = Math.sin(Math.PI * t) * amp * (0.6 * Math.sin(t * 7 + ph1) + 0.4 * Math.sin(t * 17 + ph2));
      edge.push([p[0] + (q[0] - p[0]) * t + nx * w, p[1] + (q[1] - p[1]) * t + ny * w]);
    }
    edge.push(q);
    if (flip) edge.reverse();
    // The edge's first point is this corner, already added by the previous edge's last point.
    out.push(...(out.length ? edge.slice(1) : edge));
  }
  return 'M' + out.map(([x, y]) => `${x.toFixed(1)} ${y.toFixed(1)}`).join('L') + 'Z';
}

/** The same wobbly line as one edge of wobblyPath, from a to b, as a list of points. */
export function wobblyEdge(a: Pt, b: Pt, amp: number, seg = 18): Pt[] {
  a = [r2(a[0]), r2(a[1])];
  b = [r2(b[0]), r2(b[1])];
  const len = Math.hypot(b[0] - a[0], b[1] - a[1]);
  const flip = a[0] > b[0] || (a[0] === b[0] && a[1] > b[1]);
  const [p, q] = flip ? [b, a] : [a, b];
  const h = hash(`${p}|${q}`);
  const n = Math.max(2, Math.round(len / seg));
  const nx = -(q[1] - p[1]) / len, ny = (q[0] - p[0]) / len;
  const ph1 = (h % 628) / 100, ph2 = ((h >>> 10) % 628) / 100;
  const edge: Pt[] = [];
  for (let k = 0; k <= n; k++) {
    const t = k / n;
    const w = Math.sin(Math.PI * t) * amp * (0.6 * Math.sin(t * 7 + ph1) + 0.4 * Math.sin(t * 17 + ph2));
    edge.push([p[0] + (q[0] - p[0]) * t + nx * w, p[1] + (q[1] - p[1]) * t + ny * w]);
  }
  return flip ? edge.reverse() : edge;
}

/**
 * v0.4.9: the outer border of a group of cells (a realm: lands with the same ruler). An edge is inside
 * the realm when the cell just across it belongs to the same group; the rest are drawn, with the same
 * wobble as the land borders so the lines sit exactly on top of them.
 */
export function groupBorder(polys: Pt[][], group: (string | null)[], key: string, amp: number): string {
  let d = '';
  // v0.26.4: each cell's bounding box, so the "which cell is this point in" test skips the hundreds that are far away.
  const boxes = polys.map(bboxOf);
  polys.forEach((poly, i) => {
    if (group[i] !== key || poly.length < 3) return;
    const c = centroid(poly);
    for (let k = 0; k < poly.length; k++) {
      const a = poly[k], b = poly[(k + 1) % poly.length];
      const len = Math.hypot(b[0] - a[0], b[1] - a[1]);
      if (len < 0.5) continue;
      // A point just outside the middle of the edge: which cell is it in?
      const mx = (a[0] + b[0]) / 2, my = (a[1] + b[1]) / 2;
      let nx = -(b[1] - a[1]) / len, ny = (b[0] - a[0]) / len;
      if ((mx - c[0]) * nx + (my - c[1]) * ny < 0) [nx, ny] = [-nx, -ny];
      const probe: Pt = [mx + nx * 4, my + ny * 4];
      const j = polys.findIndex((p, jj) => {
        const bb = boxes[jj];
        return jj !== i && probe[0] >= bb[0] && probe[0] <= bb[2] && probe[1] >= bb[1] && probe[1] <= bb[3] && inside(probe, p);
      });
      // '~' marks open water: a realm on the coast has no border line against the sea.
      if (j !== -1 && (group[j] === key || group[j] === '~')) continue;
      const pts = wobblyEdge(a, b, amp);
      d += 'M' + pts.map(([x, y]) => `${x.toFixed(1)} ${y.toFixed(1)}`).join('L');
    }
  });
  return d;
}

/** The box around a polygon: [x0, y0, x1, y1]. */
export function bboxOf(poly: Pt[]): [number, number, number, number] {
  let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity;
  for (const [x, y] of poly) {
    if (x < x0) x0 = x;
    if (x > x1) x1 = x;
    if (y < y0) y0 = y;
    if (y > y1) y1 = y;
  }
  return [x0, y0, x1, y1];
}

/** Middle of a polygon (average of its corners), for placing a label. */
export function centroid(poly: Pt[]): Pt {
  const n = poly.length || 1;
  return [poly.reduce((a, p) => a + p[0], 0) / n, poly.reduce((a, p) => a + p[1], 0) / n];
}

/** Small seeded random generator (mulberry32), so the painted map looks the same every time. */
export function rng(seed: number) {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

export function seedOf(s: string): number {
  return hash(s);
}

/** Ray-casting point-in-polygon test. */
export function inside(p: Pt, poly: Pt[]): boolean {
  let c = false;
  for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    const [xi, yi] = poly[i], [xj, yj] = poly[j];
    if (yi > p[1] !== yj > p[1] && p[0] < ((xj - xi) * (p[1] - yi)) / (yj - yi) + xi) c = !c;
  }
  return c;
}

/** inside() for many points in one polygon. */
export function insideOf(poly: Pt[]): (x: number, y: number) => boolean {
  const n = poly.length, xs = Float64Array.from(poly, (p) => p[0]), ys = Float64Array.from(poly, (p) => p[1]);
  return (x, y) => {
    let c = false;
    for (let i = 0, j = n - 1; i < n; j = i++) {
      const xi = xs[i], yi = ys[i], yj = ys[j];
      if (yi > y !== yj > y && x < ((xs[j] - xi) * (y - yi)) / (yj - yi) + xi) c = !c;
    }
    return c;
  };
}

/** v0.20.3: the round world. A circle of radius r around (cx, cy) as a polygon. */
export function circleOutline(cx: number, cy: number, r: number, steps = 96): Pt[] {
  return Array.from({ length: steps }, (_, k) => {
    const a = (k / steps) * Math.PI * 2;
    return [cx + r * Math.cos(a), cy + r * Math.sin(a)] as Pt;
  });
}
