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
function wobblyEdge(a: Pt, b: Pt, amp: number, seg = 18): Pt[] {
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
  polys.forEach((poly, i) => {
    if (group[i] !== key || poly.length < 3) return;
    for (let k = 0; k < poly.length; k++) {
      const a = poly[k], b = poly[(k + 1) % poly.length];
      const len = Math.hypot(b[0] - a[0], b[1] - a[1]);
      if (len < 0.5) continue;
      // A point just outside the middle of the edge: which cell is it in?
      const mx = (a[0] + b[0]) / 2, my = (a[1] + b[1]) / 2;
      const c = centroid(poly);
      let nx = -(b[1] - a[1]) / len, ny = (b[0] - a[0]) / len;
      if ((mx - c[0]) * nx + (my - c[1]) * ny < 0) [nx, ny] = [-nx, -ny];
      const probe: Pt = [mx + nx * 4, my + ny * 4];
      const j = polys.findIndex((p, jj) => jj !== i && inside(probe, p));
      // '~' marks open water: a realm on the coast has no border line against the sea.
      if (j !== -1 && (group[j] === key || group[j] === '~')) continue;
      const pts = wobblyEdge(a, b, amp);
      d += 'M' + pts.map(([x, y]) => `${x.toFixed(1)} ${y.toFixed(1)}`).join('L');
    }
  });
  return d;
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

/** A smooth path (Catmull-Rom turned into cubic Béziers) through the points. */
export function smoothPath(pts: Pt[]): string {
  if (pts.length < 2) return '';
  let d = `M${pts[0][0].toFixed(1)} ${pts[0][1].toFixed(1)}`;
  for (let i = 0; i < pts.length - 1; i++) {
    const p0 = pts[i - 1] ?? pts[i], p1 = pts[i], p2 = pts[i + 1], p3 = pts[i + 2] ?? p2;
    const c1: Pt = [p1[0] + (p2[0] - p0[0]) / 6, p1[1] + (p2[1] - p0[1]) / 6];
    const c2: Pt = [p2[0] - (p3[0] - p1[0]) / 6, p2[1] - (p3[1] - p1[1]) / 6];
    d += `C${c1[0].toFixed(1)} ${c1[1].toFixed(1)} ${c2[0].toFixed(1)} ${c2[1].toFixed(1)} ${p2[0].toFixed(1)} ${p2[1].toFixed(1)}`;
  }
  return d;
}

/** v0.20.3: the round world. A circle of radius r around (cx, cy) as a polygon. */
export function circleOutline(cx: number, cy: number, r: number, steps = 96): Pt[] {
  return Array.from({ length: steps }, (_, k) => {
    const a = (k / steps) * Math.PI * 2;
    return [cx + r * Math.cos(a), cy + r * Math.sin(a)] as Pt;
  });
}
