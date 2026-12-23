// v0.37.2: the sea chart: the waters, drawn over the world map while the hero is at sea or plans a voyage. The canvas of the map gets the waters and the route;
// what can be tapped or changes every second (times, storms, the ship) is SeaMarks.svelte.
import type { Cam, Pt2 } from './mapdraw';
import type { Water } from './ships';

export interface SeaChart {
  /** all waters, their outlines in map pixels */ cells: Map<number, Path2D>;
  waters: Map<number, Water>;
  /** where the ship lies */ here: number | null; /** the waters it can enter next */ near: Set<number>; pick: number | null; /** the roughest kind the ship can take */ max: number;
  /** the planned route, and the one the ship follows (from where it is) */ plan: Pt2[] | null; way: Pt2[] | null;
}

export function seaCells(waters: Iterable<Water>, step: number): Map<number, Path2D> {
  const out = new Map<number, Path2D>();
  for (const w of waters) {
    const p = new Path2D();
    for (let i = 0; i < w.poly.length; i += 2) p[i ? 'lineTo' : 'moveTo'](w.poly[i] * step, w.poly[i + 1] * step);
    p.closePath();
    out.set(w.id, p);
  }
  return out;
}

/** The farther out, the darker the water. */
const DEEP = ['', '', 'rgba(8,20,34,0.12)', 'rgba(8,12,32,0.26)', 'rgba(24,6,32,0.36)'];

export function drawSea(g: CanvasRenderingContext2D, s: SeaChart, cam: Cam, w: number, h: number, q: number, step: number) {
  const { z } = cam, far = 8 * step;
  const [x0, x1, y0, y1] = [cam.x - w / 2 / z - far, cam.x + w / 2 / z + far, cam.y - h / 2 / z - far, cam.y + h / 2 / z + far];
  g.setTransform(z * q, 0, 0, z * q, (w / 2 - cam.x * z) * q, (h / 2 - cam.y * z) * q);
  g.lineJoin = g.lineCap = 'round';
  g.lineWidth = 1.1 / z;
  g.strokeStyle = 'rgba(214,236,230,0.2)';
  for (const v of s.waters.values()) {
    const x = v.x * step, y = v.y * step;
    if (x < x0 || x > x1 || y < y0 || y > y1) continue;
    const p = s.cells.get(v.id)!;
    if (DEEP[v.kind]) { g.fillStyle = DEEP[v.kind]; g.fill(p); }
    if (v.kind > s.max) { g.fillStyle = 'rgba(120,34,20,0.2)'; g.fill(p); }
    g.stroke(p);
  }
  const ring = (id: number, fill: string, line: string, wide: number) => {
    const p = s.cells.get(id);
    if (!p) return;
    g.fillStyle = fill; g.fill(p);
    g.strokeStyle = line; g.lineWidth = wide / z; g.stroke(p);
  };
  for (const id of s.near) if ((s.waters.get(id)?.kind ?? 9) <= s.max) ring(id, 'rgba(255,240,190,0.09)', 'rgba(255,236,180,0.6)', 1.6);
  if (s.here != null) ring(s.here, 'rgba(255,240,190,0.05)', 'rgba(255,236,180,0.35)', 1.2);
  if (s.pick != null) ring(s.pick, 'rgba(255,211,107,0.16)', '#ffd36b', 2.6);
  const line = (pts: Pt2[] | null, color: string) => {
    if (!pts || pts.length < 2) return;
    g.beginPath();
    pts.forEach(([x, y], i) => g[i ? 'lineTo' : 'moveTo'](x, y));
    g.setLineDash([]);
    g.strokeStyle = 'rgba(18,14,8,0.6)'; g.lineWidth = 5 / z; g.stroke();
    g.setLineDash([9 / z, 8 / z]);
    g.strokeStyle = color; g.lineWidth = 2.6 / z; g.stroke();
    g.setLineDash([]);
  };
  line(s.way, '#f3ead2');
  line(s.plan, '#ffd36b');
  g.setTransform(1, 0, 0, 1, 0, 0);
}
