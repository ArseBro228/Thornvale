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
function clip(poly: Pt[], m: Pt, n: Pt): Pt[] {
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

/** Middle of a polygon (average of its corners), for placing a label. */
export function centroid(poly: Pt[]): Pt {
  const n = poly.length || 1;
  return [poly.reduce((a, p) => a + p[0], 0) / n, poly.reduce((a, p) => a + p[1], 0) / n];
}
