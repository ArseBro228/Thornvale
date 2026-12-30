// v0.45.0: the skill tree is painted on a canvas. It was a drawing of thousands of elements before, and the browser painted all of it again for every
// rim that breathes and every notch of the wheel. A canvas a little bigger than the window is painted only when something changes; between two
// paintings TreeCanvas.svelte moves it as it is. treeart.ts says where things stand and what they look like. Sizes are in units of the tree.
import type { Perk } from './types';
import { CRESTS } from './crests';
import { paintWood, type Wood } from './crowns';
import { ICON, RADIUS, crestSize, fogPuffs, gateLink, lights, lookOf, nodeColor, reach, regular, star, type Icon, type TreeMap } from './treeart';
import { WIDE, placeNames } from './treespace';

const TAU = Math.PI * 2;
/** Seen from further away than this (px per unit) the small nodes of the shared tree are dots, and the named ones grow into the space of their circles. */
export const FAR = 0.27;

type NameKind = 'crest' | 'spec' | 'small' | Perk['kind'];
interface Label { text: string; x: number; y: number; /** in heights of a letter */ dy: number; at: 'start' | 'middle' | 'end'; kind: NameKind; /** only shown from near by */ near: boolean }
interface Item {
  p: Perk; id: string; x: number; y: number;
  /** The middle between the two halves of a fork (else the node itself): they move apart when nodes are drawn bigger. */
  mx: number; my: number;
  /** Beads lie lowest, big nodes on top. */
  on: number; c: string; icon: Icon; /** the class whose sign a start wears */ crest: string; sec: number; closed: boolean; label: Label | null;
}
/** The roads of one part of the tree. */
interface Piece { sec: number; x0: number; y0: number; x1: number; y1: number; d: string; thorns: string; road?: Path2D; spikes?: Path2D }
type Finder<T> = (x0: number, y0: number, x1: number, y1: number) => T[];
/** What a tree is painted from. It stays the same until the class, the nodes or the language change. */
export interface TreeScene {
  cls: string; map: TreeMap; items: Item[]; by: Map<string, Item>; small: Finder<Item>; big: Finder<Item>; pieces: Piece[];
  /** The setting of each fork: one piece of bronze for two stones. */
  caps: { x: number; y: number; turn: number; w: number }[];
  /** The names under the crowns of a subclass tree. */
  titles: Label[];
  /** How far from the middle the fog begins. */
  mist: number;
  memo: Map<string, { of: unknown[]; v: unknown }>;
}
/** What changes while you play. */
export interface TreeNow {
  own: Set<string>; open: Set<string>; route: Set<string>; off: Set<string>; lit: Set<string> | null; grown: Record<string, number>;
  selected: string | null; startId: string | null; graft: [string, string] | null; /** places whose fog is open */ fog: Set<number>; wood: Wood | null;
}
/** Where it is seen from: the middle of the canvas, px per unit; how wide the window is (small ones show fewer names). `rough`: only for a moment, the zoom goes on. */
export interface TreeEye { x: number; y: number; z: number; dpr: number; wide: number; rough: boolean }
/** A part of the canvas, in its pixels. */
export interface Part { x: number; y: number; w: number; h: number }

/** Finds things by where they are. */
function finder<T extends { x: number; y: number }>(list: T[], size = 700): Finder<T> {
  const g = new Map<number, T[]>(), key = (i: number, j: number) => i * 8192 + j;
  for (const q of list) { const k = key(Math.floor(q.x / size), Math.floor(q.y / size)), c = g.get(k); if (c) c.push(q); else g.set(k, [q]); }
  return (x0, y0, x1, y1) => {
    const [i0, i1, j0, j1] = [x0, x1, y0, y1].map((v) => Math.floor(v / size));
    if ((i1 - i0 + 1) * (j1 - j0 + 1) > g.size) return list.filter((q) => q.x > x0 && q.x < x1 && q.y > y0 && q.y < y1);
    const out: T[] = [];
    for (let i = i0; i <= i1; i++) for (let j = j0; j <= j1; j++) for (const q of g.get(key(i, j)) ?? []) if (q.x > x0 && q.x < x1 && q.y > y0 && q.y < y1) out.push(q);
    return out;
  };
}
/** Worked out once and kept until one of the things it is made of changes. */
function kept<T>(s: TreeScene, name: string, of: unknown[], make: () => T): T {
  const had = s.memo.get(name);
  if (had && had.of.length === of.length && had.of.every((x, i) => x === of[i])) return had.v as T;
  const v = make();
  s.memo.set(name, { of, v });
  return v;
}

// ------------------------------------------------------------------ the scene

/** How far under the middle of a node its name begins (subclass trees). */
const NAME_Y: Partial<Record<Perk['kind'], number>> = { notable: 52, root: 52, keystone: 70, fork: 44, grow: 56, curse: 64, combo: 46, gate: 104, sigil: 34, graft: 50 };

/** Where the name of a node of a subclass tree goes. */
function besides(m: TreeMap, p: Perk): Omit<Label, 'text'> {
  const { x, y } = m.at[p.id], near = !!(p.ring || p.ring_n), one = { x, dy: 0.75, at: 'middle' as const, near, kind: p.kind };
  if (p.kind === 'keystone' && !p.ring_n) return { ...one, y: y - 72, dy: 0, near: false };   // the top of a crown: the name stands over it
  // The heart of a crown has its name right under it; the named node above the circle has it on its side.
  if (p.kind === 'notable' && p.subclass_id && !p.ring) return { ...one, x: x + RADIUS.notable + 12, y, dy: 0.35, at: 'start', near: true };
  if (p.fork) {
    // One name on each side of the setting, a little lower on the right so that long ones do not meet.
    const o = m.nodes.find((q) => q.fork === p.fork && q.id !== p.id), b = o ? m.at[o.id] : { x, y }, right = !!o && (b.x < x || (b.x === x && b.y < y));
    return { ...one, x: (x + b.x) / 2, y: (y + b.y) / 2 + NAME_Y.fork!, dy: right ? 2.05 : 0.75, near: true, kind: 'small' };
  }
  // Two that stand side by side, or a named node on a circle: the name goes outward, so that it never lies on the middle.
  const pair = !p.ring ? m.nodes.find((q) => q.id !== p.id && !q.fork && m.at[q.id].y === y && Math.abs(m.at[q.id].x - x) < 150) : null;
  const mid = p.ring ? m.at[p.ring] : pair ? { x: (x + m.at[pair.id].x) / 2, y } : null;
  if (mid) {
    const dx = x - mid.x, dy = y - mid.y, r = RADIUS[p.kind] + 10;
    if (Math.abs(dx) > Math.abs(dy) * 0.9) return { ...one, x: x + Math.sign(dx) * r, y, dy: 0.35, at: dx > 0 ? 'start' : 'end' };
    return { ...one, y: y + Math.sign(dy) * r, dy: dy > 0 ? 0.75 : 0 };
  }
  return { ...one, y: y + (NAME_Y[p.kind] ?? 52) };
}

export function sceneOf(m: TreeMap, o: { cls: string; specs: { id: string; name: string }[]; name: (p: Perk) => string; closed: (p: Perk) => boolean }): TreeScene {
  const web = m.view === 'web', spots = web ? placeNames(m.nodes, m.at, o.name, reach) : {}, halves = new Map<string, Perk[]>();
  for (const p of m.nodes) if (p.fork) halves.set(p.fork, [...(halves.get(p.fork) ?? []), p]);
  const items = m.nodes.map((p): Item => {
    const { x, y } = m.at[p.id], two = p.fork ? halves.get(p.fork)! : [p], spot = spots[p.id], text = o.name(p);
    const label: Label | null = p.kind === 'travel' || p.kind === 'minor' ? null
      : p.kind === 'start' ? { text, x, y, dy: 0.8, at: 'middle', kind: 'crest', near: false }
      : spot ? { text, x: spot.x, y: spot.y, dy: spot.dy, at: spot.anchor, kind: p.fork ? 'small' : p.kind, near: !!p.fork || p.kind === 'notable' || p.kind === 'sigil' }
      : { text, ...besides(m, p) };
    if (label && !web && ['notable', 'small', 'sigil'].includes(label.kind)) label.near = true;
    return { p, id: p.id, x, y, mx: two.reduce((t, q) => t + m.at[q.id].x, 0) / two.length, my: two.reduce((t, q) => t + m.at[q.id].y, 0) / two.length,
      on: p.kind === 'travel' ? 0 : p.kind === 'minor' ? 1 : 2, c: nodeColor(p, o.cls), icon: lookOf(p)[0], crest: p.kind === 'start' ? p.start_class ?? o.cls : '', sec: m.sec[p.id], closed: o.closed(p), label };
  });
  const cells = new Map<string, Piece & { ds: string[]; ts: string[] }>(), CELL = 1100;
  for (const e of m.edges) {
    const a = m.at[e.a], b = m.at[e.b], k = `${Math.floor((a.x + b.x) / 2 / CELL)}|${Math.floor((a.y + b.y) / 2 / CELL)}|${e.sec}`;
    let c = cells.get(k);
    if (!c) cells.set(k, (c = { sec: e.sec, x0: 1e9, y0: 1e9, x1: -1e9, y1: -1e9, d: '', thorns: '', ds: [], ts: [] }));
    c.x0 = Math.min(c.x0, a.x, b.x); c.x1 = Math.max(c.x1, a.x, b.x); c.y0 = Math.min(c.y0, a.y, b.y); c.y1 = Math.max(c.y1, a.y, b.y);
    c.ds.push(e.d); c.ts.push(e.thorn);
  }
  const caps = [...halves.values()].filter((l) => l.length === 2).map(([p, q]) => {
    const a = m.at[p.id], b = m.at[q.id];
    return { x: (a.x + b.x) / 2, y: (a.y + b.y) / 2, turn: Math.atan2(b.y - a.y, b.x - a.x), w: Math.hypot(b.x - a.x, b.y - a.y), sec: Math.max(m.sec[p.id], m.sec[q.id]) };
  });
  return {
    cls: o.cls, map: m, items, mist: Math.min(1e9, ...fogPuffs(m).map((q) => Math.hypot(q.x, q.y) - thick(q))), by: new Map(items.map((i) => [i.id, i])), small: finder(items.filter((i) => i.on < 2)), big: finder(items.filter((i) => i.on === 2)), caps, memo: new Map(),
    pieces: [...cells.values()].map(({ ds, ts, ...c }) => ({ ...c, d: ds.join(''), thorns: ts.join('') })),
    titles: web ? [] : o.specs.map((s, i) => ({ text: s.name, x: m.crowns[i][0], y: m.crowns[i][1] + 268, dy: 0.6, at: 'middle', kind: 'spec', near: false })),
  };
}

// ------------------------------------------------------------------ the brush

type G = CanvasRenderingContext2D;
const rgba = (c: string, a: number) => { const n = parseInt(c.slice(1, 7), 16); return `rgba(${n >> 16},${(n >> 8) & 255},${n & 255},${a})`; };
const mix = (c: string, d: string, t: number) => '#' + [1, 3, 5].map((i) => Math.round(parseInt(c.slice(i, i + 2), 16) * t + parseInt(d.slice(i, i + 2), 16) * (1 - t)).toString(16).padStart(2, '0')).join('');
const paths = new Map<string, Path2D>();
const path = (d: string) => { let p = paths.get(d); if (!p) paths.set(d, (p = new Path2D(d))); return p; };
function sheetOf(w: number, h: number): [HTMLCanvasElement, G] {
  const c = document.createElement('canvas');
  c.width = Math.max(1, Math.ceil(w)); c.height = Math.max(1, Math.ceil(h));
  const g = c.getContext('2d')!;
  g.lineCap = g.lineJoin = 'round';
  return [c, g];
}
function fill(g: G, c: string | CanvasGradient, a = 1, p?: Path2D) { const was = g.globalAlpha; g.globalAlpha = was * a; g.fillStyle = c; if (p) g.fill(p); else g.fill(); g.globalAlpha = was; }
function line(g: G, c: string | CanvasGradient, w: number, a = 1, p?: Path2D, dash?: number[]) {
  const was = g.globalAlpha;
  g.globalAlpha = was * a; g.strokeStyle = c; g.lineWidth = w;
  if (dash) g.setLineDash(dash);
  if (p) g.stroke(p); else g.stroke();
  if (dash) g.setLineDash([]);
  g.globalAlpha = was;
}
const round = (g: G, r: number, x = 0, y = 0) => { g.beginPath(); g.arc(x, y, r, 0, TAU); };
const poly = (g: G, pts: [number, number][]) => { g.beginPath(); for (const [x, y] of pts) g.lineTo(x, y); g.closePath(); };
const diamond = (r: number): [number, number][] => [[0, -r], [r, 0], [0, r], [-r, 0]];
/** A soft light around the middle. */
function soft(g: G, c: string, r: number, a = 1, stops: [number, number][] = [[0, 0.85], [0.5, 0.3], [1, 0]]) {
  const m = g.createRadialGradient(0, 0, 0, 0, 0, r);
  for (const [o, v] of stops) m.addColorStop(o, rgba(c, v));
  round(g, r); fill(g, m, a);
}
const WIDE_LIGHT: [number, number][] = [[0, 0.6], [0.5, 0.27], [1, 0]];
/** Bronze, and gold for what is yours, over a shape that reaches w to the sides and h up and down from x, 0. */
function metal(g: G, own: boolean, w: number, h = w, x = 0) {
  const m = g.createLinearGradient(x - w, -h, x + w, h);
  for (const [o, c] of (own ? [[0, '#fff1bd'], [0.5, '#e5b24a'], [1, '#96661d']] : [[0, '#cba873'], [0.45, '#7d6137'], [1, '#43321c']]) as [number, string][]) m.addColorStop(o, c);
  return m;
}

/** The lines of a crest: they are written as a drawing (crests.ts). */
const crests = new Map<string, { p: Path2D; w: number; a: number; full: number; dash?: number[] }[]>();
function crestOf(cls: string) {
  let l = crests.get(cls);
  if (!l) {
    l = [...(CRESTS[cls] ?? '').matchAll(/<(path|circle)\b([^>]*)>/g)].map(([, kind, rest]) => {
      const v = (k: string) => new RegExp(`(?:^|\\s)${k}="([^"]*)"`).exec(rest)?.[1], p = new Path2D(kind === 'path' ? v('d') ?? '' : undefined), dash = v('stroke-dasharray');
      if (kind === 'circle') p.arc(Number(v('cx')), Number(v('cy')), Number(v('r')), 0, TAU);
      return { p, w: Number(v('stroke-width') ?? 4), a: Number(v('opacity') ?? 1), full: v('fill') === 'currentColor' ? Number(v('fill-opacity') ?? 1) : 0, dash: dash && dash !== 'none' ? dash.split(/[\s,]+/).map(Number) : undefined };
    });
    crests.set(cls, l);
  }
  return l;
}

interface Look { own: boolean; open: boolean; /** seen from far away: without its fine lines */ plain: boolean }
const INK = '#120d08', PIT = '#120f0c';

/** One node around 0, 0. */
function art(g: G, it: Item, k: Look) {
  const { p, c, icon } = it, { own } = k, lines = own ? '#fffaf0' : k.open ? '#fff3d6' : '#d9c9a4', face = own ? 0.55 : 0.17;
  const sign = (n: Icon, s: number, big = false) => { if (k.plain && !big) return; g.save(); g.scale(s, s); g.translate(-12, -12); line(g, lines, 1.9, 1, path(ICON[n])); g.restore(); };
  const stone = (r: number, w: number, aura = r * 1.75) => {
    if (own) soft(g, c, aura);
    round(g, r); fill(g, PIT); fill(g, c, face); line(g, metal(g, own, r), w); round(g, r - w * 0.8); line(g, '#000000', 1.5, 0.55);
  };
  const spikes = (d: string, n: number) => { const q = path(d); for (let i = 0; i < n; i++) { fill(g, own ? '#f0c868' : it.closed ? '#5d4f38' : '#8b7148', 1, q); line(g, INK, 1.5, 1, q); g.rotate(TAU / n); } };
  switch (p.kind) {
    case 'travel': if (!k.plain) { poly(g, diamond(8.5)); fill(g, own ? '#ffdf8a' : k.open ? '#b99a63' : '#6d5a3e'); line(g, INK, 2.5); } return;
    case 'minor':
      if (own) soft(g, c, 36);
      round(g, 17); fill(g, '#0f0c09'); line(g, metal(g, own, 17), 4);
      poly(g, regular(6, 11.5, 30)); fill(g, c, own ? 1 : 0.42); line(g, own ? '#fff3c9' : c, 1.5, 0.85);
      if (!k.plain) fill(g, '#ffffff', own ? 0.75 : 0.28, path('M-5-7L4-8 0-1Z'));
      return;
    case 'sigil':
      if (own) soft(g, c, 50);
      poly(g, diamond(28)); fill(g, '#0f0c09'); line(g, metal(g, own, 28), 5);
      poly(g, diamond(19)); fill(g, c, own ? 1 : 0.42); line(g, own ? '#fff3c9' : c, 1.5, 0.85);
      return sign('rune', 0.95);
    case 'keystone':
      if (own) soft(g, c, 104);
      poly(g, star(8, 62, 47, 22.5)); fill(g, metal(g, own, 62)); line(g, INK, 3);
      round(g, 40); fill(g, PIT); fill(g, c, face); line(g, INK, 3); round(g, 34); line(g, c, 1.8, 0.8, undefined, [3, 5]);
      return sign(icon, 1.95, true);
    case 'fork': if (own) soft(g, c, 52); round(g, 27); fill(g, PIT); fill(g, c, face); line(g, metal(g, own, 27), 5); return sign(icon, 1.2);
    case 'graft': stone(34, 6); round(g, 26); line(g, c, 2, 0.55, undefined, [5, 6]); return sign('graft', 1.6);
    case 'grow': stone(33, 5); round(g, 43); line(g, INK, 9); line(g, '#3a4a30', 5); return sign('sprout', 1.55);
    case 'curse':
      soft(g, '#ff3b2a', 78, own ? 0.95 : 0.55);
      poly(g, star(11, 56, 33, 8)); fill(g, '#160807'); line(g, '#e2442f', 3);
      round(g, 29); fill(g, '#0b0404'); fill(g, '#ff3b2a', own ? 0.5 : 0.14); line(g, '#e2442f', 2.5);
      return sign(icon, 1.4);
    case 'combo':
      if (own) soft(g, c, 74);
      for (const x of [-15, 15]) { round(g, 27, x); fill(g, PIT, x < 0 ? 1 : 0.2); fill(g, c, face); }
      for (const x of [-15, 15]) { round(g, 28, x); line(g, metal(g, own, 28, 28, x), 5.5); }
      return sign(icon === 'links' ? 'bolt' : icon, 1.1);
    case 'gate': {
      soft(g, c, 170, own ? 1 : 0.45);
      round(g, 70); fill(g, '#0a0812');
      const arm = path('M0 0C10-30 42-34 46-8C49 14 60 26 66 6');
      for (let i = 0; i < 5; i++) { line(g, c, own ? 9 : 5, own ? 0.95 : 0.35, arm); g.rotate(TAU / 5); }
      round(g, own ? 20 : 9); fill(g, own ? '#ffffff' : c, own ? 0.95 : 0.5);
      for (let i = 0; i < 14; i++) { g.beginPath(); g.roundRect(-15, -91, 30, 24, 4); fill(g, i % 2 ? '#6f6a63' : '#817b72'); line(g, '#14110e', 3); g.rotate(TAU / 14); }
      return;
    }
    case 'start': {
      soft(g, c, 165, own ? 1 : 0.45);
      g.save(); spikes('M-7-86L2-116 8-85Z', 10); g.rotate(TAU / 20); spikes('M-7-86L2-108 8-85Z', 10); g.restore();
      round(g, 86); fill(g, '#15110c'); fill(g, c, face); round(g, 84); line(g, metal(g, own, 84), 12);
      round(g, 70); line(g, c, 3, it.closed ? 0.7 : 1, undefined, it.closed ? [4, 9] : undefined);
      g.save(); g.translate(-52, -52); g.scale(1.04, 1.04); g.globalAlpha *= it.closed ? 0.55 : 1;
      const ink = own ? '#fff8e6' : mix(c, '#ffffff', 0.65);
      for (const s of crestOf(it.crest)) { if (s.full) fill(g, ink, s.full * s.a, s.p); line(g, ink, s.w, s.a, s.p, s.dash); }
      g.restore();
      return;
    }
    default: spikes('M0-49L7-36H-7Z', 4); stone(34, 6); return sign(icon, 1.55);   // notable, root
  }
}
/** How far the picture of a node reaches, bare and with the light it has when it is yours. */
const SPAN: Partial<Record<Perk['kind'], [number, number]>> = { travel: [11, 11], minor: [21, 37], sigil: [36, 51], keystone: [66, 105], fork: [32, 53], graft: [40, 61], grow: [50, 59], curse: [79, 79], combo: [47, 75], gate: [171, 171], start: [166, 166] };

/** Ready pictures of nodes and names. `x`, `y`: from its corner to the point it is put on; `k`: px per unit it was made for. */
interface Stamp { c: HTMLCanvasElement; x: number; y: number; k: number }
const stamps = new Map<string, Stamp[]>();
let made = 0;
/** The picture of `key` in the size `k`. While the zoom goes on (`rough`) one that is up to two and a half times as big does as well. */
function stamp(key: string, k: number, rough: boolean, make: (k: number) => Stamp): Stamp {
  let l = stamps.get(key), best: Stamp | undefined;
  if (l) for (const s of l) if (rough ? s.k >= k * 0.95 && s.k <= k * 2.5 && (!best || s.k < best.k) : s.k === k) best = s;
  if (best) return best;
  if (made++ > 2400) { stamps.clear(); made = 0; l = undefined; }
  if (!l) stamps.set(key, (l = []));
  l.push((best = make(rough ? 2 ** Math.ceil(Math.log2(k)) : k)));
  return best;
}

export interface TreeFonts { body: string; title: string }
const INKS: Partial<Record<NameKind, [string, number]>> = { keystone: ['#f3cf77', 600], curse: ['#ff9d8c', 400], gate: ['#d9c6ff', 600], sigil: ['#9fe3da', 400], crest: ['#f0e6cf', 600], spec: ['#f0e6cf', 600] };
function word(text: string, color: string, font: string, px: number): Stamp {
  return stamp(`t|${color}|${font}|${text}`, px, false, () => {
    const halo = px * 0.15 + 1, ruler = sheetOf(1, 1)[1];
    ruler.font = font;
    const [c, g] = sheetOf(ruler.measureText(text).width + halo * 2, px * 1.35 + halo * 2);
    g.font = font; g.translate(halo, px + halo);
    g.strokeStyle = '#0d0b09'; g.lineWidth = px * 0.3; g.strokeText(text, 0, 0);
    g.fillStyle = color; g.fillText(text, 0, 0);
    return { c, x: halo, y: px + halo, k: px };
  });
}

/** How far a puff of fog reaches towards the middle of the tree, and away from it. */
const thick = (q: ReturnType<typeof fogPuffs>[number]) => Math.hypot(q.rx * Math.cos(q.turn - Math.atan2(q.y, q.x)), q.ry * Math.sin(q.turn - Math.atan2(q.y, q.x)));
/** A painting of a part of the tree, and where it lies. */
interface Sheet { c: HTMLCanvasElement; x: number; y: number; w: number; h: number }
/** The colours of the lands: soft, so a small picture of them is enough. */
function ground(s: TreeScene): Sheet {
  return kept(s, 'ground', [], () => {
    const { box } = s.map, k = 1100 / box.w, [c, g] = sheetOf(1100, box.h * k);
    for (const l of lights(s.map)) { g.setTransform(k, 0, 0, k, (l.x - box.x) * k, (l.y - box.y) * k); soft(g, l.c, l.r, l.a, WIDE_LIGHT); }
    return { ...box, c };
  });
}
function fog(s: TreeScene, open: Set<number>): Sheet | null {
  const shut = s.map.fog.filter((i) => !open.has(i));
  return !shut.length ? null : kept(s, 'fog', [shut.join()], () => {
    const puffs = fogPuffs(s.map).filter((q) => !open.has(q.sec)), far = Math.max(...puffs.map((q) => Math.hypot(q.x, q.y) + thick(q))) * 1.02;
    const box = { x: -far, y: -far, w: far * 2, h: far * 2 }, k = 1200 / box.w, [c, g] = sheetOf(1200, 1200);
    const dark = g.createRadialGradient(0, 0, 0, 0, 0, 1), pale = g.createRadialGradient(0, 0, 0, 0, 0, 1);
    dark.addColorStop(0, 'rgba(43,51,68,.95)'); dark.addColorStop(0.55, 'rgba(34,41,56,.6)'); dark.addColorStop(1, 'rgba(27,33,48,0)');
    pale.addColorStop(0, 'rgba(174,187,214,.3)'); pale.addColorStop(0.5, 'rgba(139,153,184,.14)'); pale.addColorStop(1, 'rgba(139,153,184,0)');
    for (const q of puffs) { g.setTransform(k, 0, 0, k, (q.x - box.x) * k, (q.y - box.y) * k); g.rotate(q.turn); g.scale(q.rx, q.ry); round(g, 1); fill(g, q.pale ? pale : dark); }
    return { ...box, c };
  });
}
/** The trunk, the boughs and the leaves of a subclass tree, and the same at half its size for a look from further away. */
function timber(s: TreeScene, w: Wood): Sheet[] {
  return kept(s, 'wood', [JSON.stringify(w)], () => {
    const { box } = s.map, k = matchMedia('(hover: none)').matches ? 0.5 : 0.85, [c, g] = sheetOf(box.w * k, box.h * k), [half, h] = sheetOf((box.w * k) / 2, (box.h * k) / 2);
    g.setTransform(k, 0, 0, k, -box.x * k, -box.y * k);
    paintWood(g, w);
    h.imageSmoothingQuality = 'high'; h.drawImage(c, 0, 0, half.width, half.height);
    return [{ ...box, c: half }, { ...box, c }];
  });
}

// ------------------------------------------------------------------ the painting

/** How much bigger nodes and crests are drawn from far away, so that they stay easy to see (v0.36.3). */
export function sizes(web: boolean, z: number) {
  return { node: !web ? 1 : z < FAR ? Math.min(1.7, 0.29 / z) : Math.min(1.45, Math.max(1, 0.3 / z)), crest: Math.min(web ? 2.2 * WIDE : 1.35, Math.max(1, (web ? 21 : 24) / (88 * z))) };
}
type Sizes = ReturnType<typeof sizes>;
/** How far a node can be touched, and where its middle is: the halves of a fork move apart when they are drawn bigger. */
const touch = (i: Item, b: Sizes) => ((i.crest ? RADIUS.start * crestSize(i.p) : RADIUS[i.p.kind]) + 12) * (i.crest ? b.crest : b.node);
const middle = (i: Item, b: Sizes): [number, number] => [i.mx + (i.x - i.mx) * b.node, i.my + (i.y - i.my) * b.node];

/** Paints the tree, or only a `part` of the canvas. `still`: the rims of what can be learned now belong to the picture (else see rimsOf). */
export function paintTree(g: G, s: TreeScene, e: TreeEye, n: TreeNow, fonts: TreeFonts, still: boolean, part: Part = { x: 0, y: 0, w: g.canvas.width, h: g.canvas.height }) {
  const { map } = s, web = map.view === 'web', W = g.canvas.width, H = g.canvas.height, K = e.z * e.dpr, far = e.z < FAR, big = sizes(web, e.z);
  const X = (x: number) => (x - e.x) * K + W / 2, Y = (y: number) => (y - e.y) * K + H / 2;
  const [x0, x1] = [part.x, part.x + part.w].map((x) => (x - W / 2) / K + e.x), [y0, y1] = [part.y, part.y + part.h].map((y) => (y - H / 2) / K + e.y);
  const inside = (x: number, y: number, r: number) => x + r > x0 && x - r < x1 && y + r > y0 && y - r < y1;
  const seen = (sec: number) => sec < 0 || n.fog.has(sec), has = (id: string) => n.own.has(id) || id === n.startId;
  const units = () => g.setTransform(K, 0, 0, K, W / 2 - e.x * K, H / 2 - e.y * K), dots = () => g.setTransform(1, 0, 0, 1, 0, 0);
  g.save();
  dots(); g.beginPath(); g.rect(part.x, part.y, part.w, part.h); g.clip();
  g.globalAlpha = 1; g.clearRect(0, 0, W, H);
  g.lineCap = g.lineJoin = 'round';

  // The ground. While a filter shows what it found, all of it steps back.
  const lay = (q: Sheet) => g.drawImage(q.c, X(q.x), Y(q.y), q.w * K, q.h * K);
  if (n.wood) { const [half, full] = timber(s, n.wood); g.globalAlpha = n.lit ? 0.45 : 1; lay(half.c.width >= half.w * K ? half : full); }
  g.globalAlpha = n.lit ? 0.3 : 1;
  if (web) lay(ground(s));
  units();
  if (web) {
    if (map.edge > 3000) for (const r of [690, 1540, 1970, 2830, 3290]) { round(g, (map.ring + r) * WIDE); line(g, '#c9a14a', 6, 0.09); }
    round(g, map.ring * WIDE); line(g, '#c9a14a', 5, 0.16);
    if (!far) { round(g, map.ring * WIDE + 14); line(g, '#c9a14a', 2, 0.12, undefined, [4, 16]); }
    round(g, (map.ring - 290) * 0.683 * WIDE); line(g, '#c9a14a', 3, 0.12);
  }
  for (const c of map.circles) if (seen(c.sec) && inside(c.x, c.y, c.r)) { round(g, c.r, c.x, c.y); fill(g, c.color, 0.07); }
  const roads = s.pieces.filter((q) => seen(q.sec) && q.x1 + 90 > x0 && q.x0 - 90 < x1 && q.y1 + 90 > y0 && q.y0 - 90 < y1);
  for (const q of roads) line(g, '#0c0906', 13, 1, (q.road ??= new Path2D(q.d)));
  for (const q of roads) line(g, '#6b5434', 7, 1, q.road);
  if (!far) {
    for (const q of roads) line(g, '#b18f5a', 1.8, 0.7, q.road);
    for (const q of roads) fill(g, '#7d6238', 1, (q.spikes ??= new Path2D(q.thorns)));
  }
  for (const c of s.caps) if (inside(c.x, c.y, 160)) {
    g.save(); g.translate(c.x, c.y); g.rotate(c.turn); g.scale(big.node, big.node);
    g.beginPath(); g.roundRect(-c.w / 2 - 34, -35, c.w + 68, 70, 35); fill(g, '#1b150e'); line(g, metal(g, false, c.w / 2 + 34, 35), 4); g.restore();
  }
  // Small nodes from far away: one path for each colour.
  const speck = (name: string, of: unknown[], list: () => Item[], color: ((i: Item) => string), wide: number, a: number) => {
    const groups = kept(s, name, of, () => {
      const l = new Map<string, { c: string; w: number; p: Path2D }>();
      for (const i of list()) if (i.on < 2) { const c = color(i), k = `${c}|${i.on}`; let q = l.get(k); if (!q) l.set(k, (q = { c, w: i.on ? wide : wide / 2, p: new Path2D() })); q.p.moveTo(i.x + q.w / 2, i.y); q.p.arc(i.x, i.y, q.w / 2, 0, TAU); }
      return [...l.values()];
    });
    for (const q of groups) fill(g, q.c, a, q.p);
  };
  const dotted = web && far;
  if (dotted) speck('dots', [[...n.fog].sort().join()], () => s.items.filter((i) => seen(i.sec)), (i) => i.c, 46, 0.62);

  // What is yours, and the road to the chosen node.
  const mine = kept(s, 'mine', [n.own, n.startId], () => {
    const l = map.edges.filter((q) => has(q.a) && has(q.b)), count = new Map<string, number>();
    for (const id of n.own) { const r = s.by.get(id)?.p.ring; if (r) count.set(r, (count.get(r) ?? 0) + 1); }
    return { road: l.length ? new Path2D(l.map((q) => q.d).join('')) : null, thorns: new Path2D(l.map((q) => q.thorn).join('')), full: map.circles.filter((c) => (count.get(c.id) ?? 0) >= c.need) };
  });
  for (const c of mine.full) if (inside(c.x, c.y, c.r * 1.9)) {
    round(g, c.r, c.x, c.y); fill(g, c.color, 0.26);
    g.save(); g.translate(c.x, c.y); soft(g, c.color, c.r * 1.9, 0.75);
    round(g, c.r + 31); line(g, '#ffe39a', 3); round(g, c.r + 41); g.lineCap = 'butt'; line(g, c.color, 8, 1, undefined, [3, 15]); g.restore();
  }
  for (const i of s.items) if (i.p.kind === 'gate' && i.p.gate && n.own.has(i.id) && i.id < i.p.gate) {
    const p = path(gateLink(i, s.by.get(i.p.gate)!));
    line(g, i.c, 46, 0.12, p); line(g, i.c, 16, 0.3, p); line(g, '#ffffff', 5, 0.8, p, [2, 26]);
  }
  const [ga, gb] = (n.graft ?? []).map((id) => s.by.get(id));
  if (ga && gb) { const p = path(gateLink(ga, gb)); line(g, '#9fe07f', 26, 0.16, p); line(g, '#9fe07f', 8, 0.55, p); line(g, '#f4ffe9', 3, 1, p, [3, 15]); }
  if (mine.road) {
    line(g, '#ffb63d', 30, 0.22, mine.road); line(g, '#1a0f04', 15, 1, mine.road); line(g, '#d6952f', 9.5, 1, mine.road); line(g, '#fff0b8', 3.5, 1, mine.road);
    if (!far) fill(g, '#e7b04a', 1, mine.thorns);
  }
  if (n.route.size) {
    const p = kept(s, 'route', [n.route, n.own], () => new Path2D(map.edges.filter((q) => (n.route.has(q.a) || has(q.a)) && (n.route.has(q.b) || has(q.b)) && (n.route.has(q.a) || n.route.has(q.b))).map((q) => q.d).join('')));
    line(g, '#1b2a12', 15, 1, p); line(g, '#a6dd8c', 7, 1, p, [16, 13]);
  }
  if (dotted) {
    speck('own', [n.own], () => [...n.own].flatMap((id) => s.by.get(id) ?? []), () => '#ffe39a', 52, 1);
    g.globalAlpha = 1;
    if (n.lit) speck('lit', [n.lit, [...n.fog].sort().join()], () => s.items.filter((i) => n.lit!.has(i.id) && seen(i.sec)), () => '#fff6d8', 78, 1);
  }
  g.globalAlpha = 1;

  // The nodes: ready pictures of them, each put on its place.
  dots();
  const M = 172 * Math.max(big.node, big.crest), around: [number, number, number, number] = [x0 - M, y0 - M, x1 + M, y1 + M];
  const small = dotted ? (n.selected && s.by.get(n.selected)!?.on < 2 ? [s.by.get(n.selected)!] : []) : s.small(...around), named = s.big(...around);
  for (const list of [small.filter((i) => !i.on), small.filter((i) => i.on), named]) for (const i of list) {
    if (!seen(i.sec)) continue;
    const own = has(i.id), can = n.open.has(i.id), hit = !!n.lit?.has(i.id), u = K * (i.crest ? big.crest : big.node);
    const k = Math.round((i.crest ? u * crestSize(i.p) : u) * 1000) / 1000, r = (SPAN[i.p.kind] ?? [51, 61])[own ? 1 : 0], [mx, my] = middle(i, big), x = X(mx), y = Y(my);
    if (x + r * k < part.x || x - r * k > part.x + part.w || y + r * k < part.y || y - r * k > part.y + part.h) continue;
    const q = stamp(`${i.p.kind}|${i.c}|${i.icon}|${i.crest}|${own ? 1 : can ? 2 : 0}${i.closed ? 1 : 0}${far ? 1 : 0}`, k, e.rough, (k) => {
      const size = Math.ceil(r * k) * 2 + 2, [c, b] = sheetOf(size, size);
      b.setTransform(k, 0, 0, k, size / 2, size / 2); art(b, i, { own, open: can, plain: far });
      return { c, x: size / 2, y: size / 2, k };
    });
    g.globalAlpha = n.lit && !hit ? 0.16 : n.off.has(i.id) ? 0.42 : 1;
    if (!e.rough) g.drawImage(q.c, Math.round(x - q.x), Math.round(y - q.y));
    else { const t = k / q.k; g.drawImage(q.c, x - q.x * t, y - q.y * t, q.c.width * t, q.c.height * t); }
    if (i.p.kind === 'grow' && n.grown[i.id]) { g.beginPath(); g.arc(x, y, 43 * k, -TAU / 4, -TAU / 4 + TAU * n.grown[i.id]); line(g, '#9fe07f', 5.5 * k); }
    // Its rim: chosen, on the way there, found by a filter, or free to learn.
    const rim = touch(i, big) * K;
    if (i.id === n.selected) { round(g, rim, x, y); if (hit) fill(g, i.c, 0.32); line(g, '#fff3c9', 4 * u, 1, undefined, [9 * u, 7 * u]); }
    else if (hit) { round(g, rim, x, y); fill(g, i.c, 0.32); line(g, mix(i.c, '#fff6d8', 0.4), 5 * u); }
    else if (n.route.has(i.id)) { round(g, rim, x, y); line(g, '#a6dd8c', 4 * u); }
    else if (can && (still || far)) { round(g, rim, x, y); line(g, '#fff0b8', Math.max(3 * u, 1)); }
  }
  g.globalAlpha = 1;
  const mist = web && Math.max(...[x0, x1].flatMap((x) => [y0, y1].map((y) => Math.hypot(x, y)))) > s.mist ? fog(s, n.fog) : null;
  if (mist) lay(mist);

  // The names lie over everything. The smaller the tree, the fewer.
  const mid = e.z < (web ? 0.34 : 0.42), tiny = e.z < (e.wide < 700 ? (web ? 0.105 : 0.17) : web ? 0.085 : 0), half = (v: number) => Math.max(8, Math.round(v * e.dpr * 2) / 2);
  const px = half(Math.max(17 * e.z, 12.5)), title = half(Math.max(30 * e.z, e.wide < 600 ? 12 : 15));
  const put = (l: Label, own: boolean, hit: boolean, down = 0) => {
    const head = l.kind === 'crest' || l.kind === 'spec', size = l.kind === 'spec' ? half((title / e.dpr) * 1.05) : head ? title : px;
    const [c, fat] = hit ? ['#fff6d8', 600] : own && l.kind === 'small' ? ['#ffe39a', 600] : INKS[l.kind] ?? ['#f0e6cf', 400];
    const t = word(l.text, c, `${fat} ${size}px ${head ? fonts.title : fonts.body}`, size), wide = t.c.width - t.x * 2;
    g.globalAlpha = n.lit && !hit && l.kind !== 'spec' ? 0.16 : 1;
    g.drawImage(t.c, Math.round(X(l.x) - t.x - (l.at === 'middle' ? wide / 2 : l.at === 'end' ? wide : 0)), Math.round(Y(l.y) + down + l.dy * size - t.y));
  };
  for (const i of named) {
    const l = i.label, own = has(i.id), hit = !!n.lit?.has(i.id);
    if (!l || !seen(i.sec) || (l.kind === 'crest' ? tiny && !own : !hit && (far || (mid && l.near)))) continue;
    put(l, own, hit, l.kind === 'crest' ? big.crest * K * (i.p.start_class === 'wanderer' ? 88 : 122 * crestSize(i.p)) : 0);
  }
  for (const l of s.titles) if (inside(l.x, l.y, 400)) put(l, false, false);
  g.restore();
}

/** The rims of what can be learned now, in px from the middle of the picture: with a mouse they breathe, so they lie over it. */
export function rimsOf(s: TreeScene, e: TreeEye, n: TreeNow): { x: number; y: number; r: number; w: number; dim: boolean }[] {
  const big = sizes(s.map.view === 'web', e.z);
  return e.z < FAR ? [] : [...n.open].flatMap((id) => {
    const i = s.by.get(id);
    if (!i || id === n.selected || n.lit?.has(id) || n.route.has(id) || (i.sec >= 0 && !n.fog.has(i.sec))) return [];
    const [x, y] = middle(i, big);
    return [{ x: (x - e.x) * e.z, y: (y - e.y) * e.z, r: touch(i, big) * e.z, w: Math.max(3 * big.node * e.z, 1), dim: !!n.lit }];
  });
}

// ------------------------------------------------------------------ pointing at it

/** The node at a point of the window (px from its middle): the one whose middle is nearest, for its size. `slack`: a finger is wider than the tip of a mouse. */
export function nodeAt(s: TreeScene, e: { x: number; y: number; z: number }, open: Set<number>, px: number, py: number, slack = 0): string | null {
  const web = s.map.view === 'web', big = sizes(web, e.z), dots = web && e.z < FAR, x = e.x + px / e.z, y = e.y + py / e.z, R = Math.max(110 * big.crest, 14 / e.z, 120 * big.node) + slack / e.z;
  let best = 1, id: string | null = null;
  for (const i of [...s.big(x - R, y - R, x + R, y + R), ...s.small(x - R, y - R, x + R, y + R)]) {
    if (i.sec >= 0 && !open.has(i.sec)) continue;
    const r = touch(i, big) * e.z, [mx, my] = middle(i, big), d = Math.hypot(mx - x, my - y) * e.z / (dots ? Math.max(r, 11) : r + slack);
    if (d < best) { best = d; id = i.id; }
  }
  return id;
}
/** The named nodes in the window, nearest to its middle first: the keyboard goes from one to the next. */
export function namedIn(s: TreeScene, e: { x: number; y: number; z: number }, open: Set<number>, w: number, h: number, most = 60): { id: string; text: string; x: number; y: number; r: number }[] {
  const web = s.map.view === 'web', big = sizes(web, e.z), [a, b] = [w / 2 / e.z, h / 2 / e.z];
  return s.big(e.x - a, e.y - b, e.x + a, e.y + b).filter((i) => i.sec < 0 || open.has(i.sec))
    .map((i) => { const [x, y] = middle(i, big); return { id: i.id, text: i.label?.text ?? i.p.name, x: (x - e.x) * e.z, y: (y - e.y) * e.z, r: touch(i, big) * e.z }; })
    .filter((i) => Math.abs(i.x) + i.r < w / 2 && Math.abs(i.y) + i.r < h / 2).sort((p, q) => Math.hypot(p.x, p.y) - Math.hypot(q.x, q.y)).slice(0, most);
}
/** Paints the fog in a quiet moment, before the first look at it. */
export function prepare(s: TreeScene, n: TreeNow) { const f = s.map.view === 'web' && fog(s, n.fog); if (f) sheetOf(1, 1)[1].drawImage(f.c, 0, 0, 1, 1); }
/** The screen with the tree is closed: its big pictures are not kept. */
export function forget(s: TreeScene) { stamps.clear(); made = 0; s.memo.clear(); }
