// v0.45.4: "The Night the Rivers Came Back", told as one moving map: the old world, the beat of the dead Heartstone, the thorns that let go
// of the rivers, the lost lands that rise between them, the wider sea, the bridges. RiversNight.svelte shows it and puts the words under it.
//
// The lands are the real ones: where each lay before that night is in oldworld.json, where it lies now comes from the game. A land's shape is
// kept as distances from its heart in N directions (every cell of the map is convex), so a shape between two shapes is only a mean of numbers.
import { trObj } from './i18n/index.svelte';
import { landShapes } from './layout';
import { centroid, circleOutline, type Pt } from './mapgeo';
import { layOf } from './maplay';
import { riversOf, TINT } from './mapshapes';
import { discOf, FAR_RIM, ISLE_REGIONS } from './farlands';
import { terrainOf } from './mapterrain';
import { rng } from './mapgeo';
import type { Region, RegionRoad } from './types';

const N = 28, STEP = 120, TAU = Math.PI * 2;
/** When each part begins, in seconds, and what is told meanwhile. */
export const PARTS: { at: number; text: string }[] = trObj([
  { at: 0, text: 'Forty years ago the thorns drank the rivers of the empire dry. The lands behind them were lost, and one by one we crossed them out on our maps.' },
  { at: 7.5, text: 'The Heartstone under Ashcross had been dead since the Thornfall. Nobody alive expected to hear it again.' },
  { at: 13.5, text: 'Then, one night, it beat. Once.' },
  { at: 18.5, text: 'From the crater to the coast, the thorns let go. And the water remembered the way.' },
  { at: 27, text: 'It pushed the old borders apart, and out of the dark between them rose the lost lands, wet and silent, as if they had only been asleep.' },
  { at: 36, text: 'The sea drew back from every shore. Hearthmoor Isle slipped away from the coast, and the far continents are further now.' },
  { at: 43.5, text: 'By morning the masons were out. Every border has a great bridge again, and somebody has to be the first to cross it.' },
  { at: 50, text: '' },
]);
export const LENGTH = 52;
/** The moment the Heartstone beats: when the storyteller says so. */
export const BEAT = 15.4;

type Land = { a: Pt; b: Pt; ra: Float32Array | null; rb: Float32Array; tint: string; late: number; bank: boolean; isle: boolean };
type River = { a: Float32Array; b: Float32Array; len: number; /** when the water arrives, 0 to 1 */ from: number; to: number; thorns: { at: number; side: number; turn: number; size: number }[] };
export type Night = { lands: Land[]; rivers: River[]; bridges: { a: Pt; b: Pt; dir: number; when: number }[] };

const clamp = (v: number) => (v < 0 ? 0 : v > 1 ? 1 : v);
const ease = (v: number) => { const x = clamp(v); return x * x * (3 - 2 * x); };
const span = (t: number, a: number, b: number) => clamp((t - a) / (b - a));

/** How far the edge of a convex shape lies from `c` in each of the N directions. */
function rays(poly: Pt[], c: Pt): Float32Array {
  const out = new Float32Array(N);
  for (let k = 0; k < N; k++) {
    const dx = Math.cos((k / N) * TAU), dy = Math.sin((k / N) * TAU);
    let best = 0;
    for (let i = 0; i < poly.length; i++) {
      const [x0, y0] = poly[i], [x1, y1] = poly[(i + 1) % poly.length], ex = x1 - x0, ey = y1 - y0, det = dx * ey - dy * ex;
      if (Math.abs(det) < 1e-9) continue;
      const t = ((x0 - c[0]) * ey - (y0 - c[1]) * ex) / det, u = ((x0 - c[0]) * dy - (y0 - c[1]) * dx) / det;
      if (t > best && u >= -1e-6 && u <= 1 + 1e-6) best = t;
    }
    out[k] = best;
  }
  return out;
}

/** Works everything out, in a few steps with a breath between them, so that the page stays alive. */
export async function prepare(regions: Region[], roads: RegionRoad[], old: Record<string, [number, number]>): Promise<Night> {
  const breath = () => new Promise((r) => setTimeout(r, 0));
  const was = regions.filter((r) => old[r.id]).map((r) => ({ ...r, x: old[r.id][0], y: old[r.id][1] }));
  const before = landShapes(was);
  await breath();
  const now = landShapes(regions);
  await breath();
  const dry = regions.filter((r) => !r.water), max = discOf(regions);
  const lands = dry.map((r): Land => {
    const pb = now.get(r.id)!, pa = old[r.id] ? before.get(r.id)! : null, b = centroid(pb), a = pa ? centroid(pa) : null;
    return { b, a: a ?? b, ra: pa && a ? rays(pa, a) : null, rb: rays(pb, b), tint: TINT[terrainOf(r)], late: Math.hypot(r.x, r.y) / max, bank: !!r.bank || ISLE_REGIONS.has(r.id), isle: ISLE_REGIONS.has(r.id) };
  });
  // A lost land rises where its neighbours of old stand apart: there it lay all the time.
  const back = (p: Pt, isle = false): Pt => {
    const n = lands.filter((l) => l.ra && l.bank && l.isle === isle).map((l) => [Math.hypot(l.b[0] - p[0], l.b[1] - p[1]) + 1, l] as const).sort((x, y) => x[0] - y[0]).slice(0, 4), sum = n.reduce((s, [d]) => s + 1 / d, 0);
    return [0, 1].map((i) => p[i] + n.reduce((s, [d, l]) => s + (l.a[i] - l.b[i]) / d, 0) / sum) as Pt;
  };
  for (const l of lands) if (!l.ra) l.a = back(l.b, l.isle);
  await breath();
  const R = FAR_RIM * STEP, at = new Map(regions.map((r, i) => [r.id, i]));
  const lay = layOf({ step: STEP, box: { x0: -R, y0: -R, w: 2 * R, h: 2 * R }, outline: circleOutline(0, 0, R), sea: { disc: max, world: FAR_RIM }, realms: [],
    lands: regions.map((r) => ({ id: r.id, x: r.x, y: r.y, terrain: r.terrain, water: r.water, parent: null, side: null, realm: null, far: false, sunless: false, bank: r.bank ?? null })) });
  const roll = rng(7);
  const rivers = riversOf(lay).filter((r) => r.length > 2).map((r): River => {
    // The water comes out of the crater: each river runs from its inner end to its outer one.
    const line = Math.hypot(...r[0]) > Math.hypot(...r[r.length - 1]) ? [...r].reverse() : r, a = line.map((p) => back(p));
    let len = 0;
    for (let i = 1; i < line.length; i++) len += Math.hypot(line[i][0] - line[i - 1][0], line[i][1] - line[i - 1][1]);
    const from = clamp(Math.hypot(...line[0]) / (max * STEP)), to = clamp(Math.hypot(...line[line.length - 1]) / (max * STEP));
    return { a: Float32Array.from(a.flat()), b: Float32Array.from(line.flat()), len, from: from * 0.55, to: Math.min(1, Math.max(to, from + 0.3)),
      thorns: Array.from({ length: Math.round(len / 34) }, () => ({ at: roll(), side: roll() < 0.5 ? -1 : 1, turn: roll() * TAU, size: 0.6 + roll() * 0.9 })) };
  });
  const bridges = roads.filter((x) => x.crossing === 'bridge' && at.has(x.a) && at.has(x.b)).map((x) => {
    const p = regions[at.get(x.a)!], q = regions[at.get(x.b)!], mid: Pt = [((p.x + q.x) / 2) * STEP, ((p.y + q.y) / 2) * STEP];
    let best = Infinity, b = mid, dir = 0;
    for (const { b: l } of rivers) for (let i = 2; i + 3 < l.length; i += 2) { const d = Math.hypot(l[i] - mid[0], l[i + 1] - mid[1]); if (d < best) { best = d; b = [l[i], l[i + 1]]; dir = Math.atan2(l[i + 3] - l[i - 1], l[i + 2] - l[i - 2]); } }
    return { a: back(b), b, dir, when: (Math.atan2(b[1], b[0]) + Math.PI) / TAU };
  });
  return { lands, rivers, bridges };
}

/** One frame. `calm`: no shaking and no flash, for those who asked their device for less motion. */
export function paint(g: CanvasRenderingContext2D, n: Night, t: number, w: number, h: number, ground: CanvasPattern | null, calm: boolean) {
  const shift = ease(span(t, 27.5, 35.5)), sea = ease(span(t, 36, 42.5)), run = span(t, 19, 27), beat = t - BEAT, small = Math.min(w, h);
  // The camera: the mainland, down to the crater for the beat, back up for the rivers, then out until the sea is all around.
  const near = ease(span(t, 8, 13.5)) * (1 - ease(span(t, 17, 22))), base = small / (63 * STEP), wide = small / (73 * STEP), all = small / (128 * STEP);
  const close = ease(span(t, 44, 47)) * (1 - ease(span(t, 49.5, 52)));
  let z = base * Math.pow(wide / base, shift) * Math.pow(all / wide, sea) * Math.pow(3.4, calm ? near * 0.3 : near) * Math.pow(1.75, close);
  z *= 1 + 0.02 * Math.sin(t * 0.4);
  const shake = calm || beat < 0 || beat > 1.6 ? 0 : (1 - beat / 1.6) ** 2 * small * 0.012;
  const cx = w / 2 + Math.sin(t * 61) * shake, cy = h * 0.44 + Math.cos(t * 53) * shake;
  g.setTransform(1, 0, 0, 1, 0, 0);
  g.globalAlpha = 1;
  g.fillStyle = '#0b1416';
  g.fillRect(0, 0, w, h);
  g.lineJoin = g.lineCap = 'round';
  // What lies near the crater moves first; the isle and the far continents wait for the sea.
  const path = new Path2D(), coast = new Path2D(), tints = new Map<string, Path2D>(), fresh: { p: Path2D; k: number }[] = [];
  const margin = 260 * z;
  for (const l of n.lands) {
    const k = l.bank ? ease(clamp(shift * 1.5 - l.late * 0.5)) : sea;
    const born = l.ra ? 1 : ease(clamp(shift * 1.7 - 0.25 - l.late * 0.45));
    if (!born) continue;
    const x = cx + (l.a[0] + (l.b[0] - l.a[0]) * k) * z, y = cy + (l.a[1] + (l.b[1] - l.a[1]) * k) * z;
    if (x < -margin || y < -margin || x > w + margin || y > h + margin) continue;
    let p = tints.get(l.tint);
    if (!p) tints.set(l.tint, (p = new Path2D()));
    const own = new Path2D();
    for (let i = 0; i < N; i++) {
      const r = (l.ra ? l.ra[i] + (l.rb[i] - l.ra[i]) * k : l.rb[i] * born) * z, a = (i / N) * TAU, px = x + Math.cos(a) * r, py = y + Math.sin(a) * r;
      if (i) own.lineTo(px, py); else own.moveTo(px, py);
    }
    own.closePath();
    p.addPath(own);
    path.addPath(own);
    coast.addPath(own);
    if (!l.ra && born < 1) fresh.push({ p: own, k: born });
  }
  // The shallows, then black earth under the gaps, then the lands.
  g.strokeStyle = 'rgba(74,104,104,0.07)';
  for (const q of [150, 110, 74, 42]) { g.lineWidth = q * z; g.stroke(coast); }
  g.strokeStyle = g.fillStyle = '#0d0a08';
  g.lineWidth = 34 * z;
  g.stroke(path);
  for (const [tint, p] of tints) { g.fillStyle = tint; g.fill(p); }
  if (ground) {
    g.save();
    g.clip(path);
    g.globalCompositeOperation = 'overlay';
    g.globalAlpha = 0.6;
    g.translate(cx, cy);
    const s = Math.max(z * 2.2, 0.16);
    g.scale(s, s);
    g.fillStyle = ground;
    g.fillRect(-cx / s, -cy / s, w / s, h / s);
    g.restore();
  }
  g.strokeStyle = 'rgba(12,8,5,0.6)';
  g.lineWidth = Math.max(0.5, 3 * z);
  g.stroke(path);
  // A land that is just rising still shines with the light of the stone.
  for (const f of fresh) { g.fillStyle = `rgba(214,170,92,${0.8 * (1 - f.k)})`; g.fill(f.p); }

  // The thorns on the old borders, and the water that takes their place.
  const gone = (r: River, at: number) => clamp((run - (r.from + (r.to - r.from) * at) * 0.8) / 0.2);
  for (const r of n.rivers) {
    const m = r.b.length / 2, X = (i: number) => cx + (r.a[i * 2] + (r.b[i * 2] - r.a[i * 2]) * shift) * z, Y = (i: number) => cy + (r.a[i * 2 + 1] + (r.b[i * 2 + 1] - r.a[i * 2 + 1]) * shift) * z;
    const ahead = clamp((run - r.from * 0.8) / Math.max(0.05, (r.to - r.from) * 0.8));
    if (ahead < 1) {
      const from = Math.floor(ahead * (m - 1));
      g.beginPath();
      g.moveTo(X(from), Y(from));
      for (let i = from + 1; i < m; i++) g.lineTo(X(i), Y(i));
      g.strokeStyle = 'rgba(10,7,8,0.9)';
      g.lineWidth = 26 * z;
      g.stroke();
      g.strokeStyle = '#3a1c22';
      g.lineWidth = 7 * z;
      g.stroke();
    }
    g.strokeStyle = '#140c0e';
    g.lineWidth = Math.max(0.7, 5 * z);
    g.beginPath();
    for (const o of r.thorns) {
      const left = 1 - gone(r, o.at);
      if (left <= 0) continue;
      const i = Math.min(m - 1, Math.floor(o.at * m)), x = X(i), y = Y(i), s = 34 * o.size * left * z, a = o.turn + (1 - left) * 2;
      const q = (u: number, v: number): [number, number] => [x + (u * Math.cos(a) - v * Math.sin(a)) * s, y + (u * Math.sin(a) + v * Math.cos(a)) * s];
      g.moveTo(...q(-1.1, 0));
      g.quadraticCurveTo(...q(-0.2, -1.1 * o.side), ...q(1.1, -0.5 * o.side));
      g.moveTo(...q(-0.3, -0.62 * o.side)); g.lineTo(...q(-0.5, -1.2 * o.side));
      g.moveTo(...q(0.4, -0.75 * o.side)); g.lineTo(...q(0.6, -1.3 * o.side));
    }
    g.stroke();
    if (ahead > 0) {
      const f = ahead * (m - 1), to = Math.floor(f);
      g.beginPath();
      g.moveTo(X(0), Y(0));
      for (let i = 1; i <= to; i++) g.lineTo(X(i), Y(i));
      for (const [colour, q, least] of [['rgba(8,8,8,0.9)', 26, 4.6], ['#2b6a68', 17, 2.8], ['#8fd0c4', 6, 1.1]] as const) { g.strokeStyle = colour; g.lineWidth = Math.max(least * (small / 700), q * z); g.stroke(); }
      if (ahead < 1) {
        const x = X(to), y = Y(to), q = 40 * z + 5, s = g.createRadialGradient(x, y, 0, x, y, q);
        s.addColorStop(0, 'rgba(190,226,214,0.75)');
        s.addColorStop(1, 'rgba(190,226,214,0)');
        g.fillStyle = s;
        g.fillRect(x - q, y - q, q * 2, q * 2);
      }
    }
  }
  // The bridges, one after the other around the world.
  for (const b of n.bridges) {
    const k = clamp((t - 44 - b.when * 4) / 0.7);
    if (!k) continue;
    const x = cx + b.b[0] * z, y = cy + b.b[1] * z, s = Math.max(z * 1.9, small / 2900) * (1 + (1 - k) * 0.8);
    const q = small * 0.05 * (1 - Math.abs(k - 0.5) * 0.8), l = g.createRadialGradient(x, y, 0, x, y, q);
    l.addColorStop(0, `rgba(232,190,104,${0.55 * (1 - k * 0.55)})`);
    l.addColorStop(1, 'rgba(232,190,104,0)');
    g.fillStyle = l;
    g.fillRect(x - q, y - q, q * 2, q * 2);
    g.save();
    g.globalAlpha = k;
    g.translate(x, y);
    g.rotate(b.dir + Math.PI / 2);
    g.scale(s, s);
    g.fillStyle = '#b59f73';
    g.strokeStyle = '#17120c';
    g.lineWidth = 3;
    g.beginPath();
    g.rect(-30, -9, 60, 18);
    g.stroke();
    g.fill();
    for (const [u, v] of [[-32, -9], [-32, 9], [32, -9], [32, 9]]) { g.beginPath(); g.rect(u - 5, v - 5, 10, 10); g.stroke(); g.fill(); }
    g.restore();
  }

  // Night over everything but the crater, the ember in it, and the beat.
  const dusk = 0.62 * near + 0.05;
  const v = g.createRadialGradient(cx, cy, small * 0.05, cx, cy, Math.hypot(w, h) * 0.62);
  v.addColorStop(0, `rgba(6,5,8,${dusk * 0.25})`);
  v.addColorStop(1, `rgba(6,5,8,${Math.min(0.94, dusk + 0.2)})`);
  g.fillStyle = v;
  g.fillRect(0, 0, w, h);
  if (near > 0 || (beat > 0 && beat < 6)) {
    const lit = beat < 0 ? 0.16 + 0.05 * Math.sin(t * 2) : 0.16 + 0.84 * Math.exp(-beat * 0.75), r = small * (0.07 + 0.2 * lit), q = g.createRadialGradient(cx, cy, 0, cx, cy, r);
    q.addColorStop(0, `rgba(255,206,130,${lit})`);
    q.addColorStop(0.3, `rgba(206,72,36,${lit * 0.75})`);
    q.addColorStop(1, 'rgba(120,20,16,0)');
    g.fillStyle = q;
    g.fillRect(cx - r, cy - r, r * 2, r * 2);
  }
  if (beat > 0 && beat < 5) {
    if (!calm && beat < 0.5) { g.fillStyle = `rgba(255,214,150,${0.34 * (1 - beat / 0.5)})`; g.fillRect(0, 0, w, h); }
    for (const late of [0, 0.32, 0.9]) {
      const k = (beat - late) / 3.6;
      if (k <= 0 || k >= 1) continue;
      g.beginPath();
      g.arc(cx, cy, Math.hypot(w, h) * 0.75 * (1 - (1 - k) ** 2), 0, TAU);
      g.strokeStyle = `rgba(240,170,92,${0.6 * (1 - k) ** 1.5})`;
      g.lineWidth = small * 0.022 * (1 - k) + 1;
      g.stroke();
    }
  }
  const black = Math.max(1 - t / 1.8, ease(span(t, 50, 51.6)) * 0.55);
  if (black > 0) { g.fillStyle = `rgba(6,5,5,${black})`; g.fillRect(0, 0, w, h); }
}
