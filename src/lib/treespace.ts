// v0.36.3: the space of the shared skill tree: where its nodes are drawn, and where their names go.
import type { Perk } from './types';

export type Places = Record<string, { x: number; y: number }>;

// The shared tree is drawn wider than the server's coordinates say. The middle of every circle moves out by WIDE, a circle grows
// by ROOM, and the nodes keep their size: that is where the free space comes from. Rules (what is linked, the fog) keep the server's numbers.
export const WIDE = 1.65, ROOM = 1.42;

/** How many places the ring has: fifteen classes and Wild Hollow. */
export const PLACES = 16;
/**
 * The fog over the far land of the shared tree. `sec`: the place a far node lies behind (-1 = never in the fog); `opens`: the places
 * whose fog opens for a hero who owns this node. `edge`: how far the tree reaches from its middle.
 */
export function fogOver(nodes: Perk[], edge: number) {
  const placeOf = (x: number, y: number) => ((Math.round(((Math.atan2(y, x) * 180) / Math.PI + 90) / 22.5) % PLACES) + PLACES) % PLACES;
  // v0.45.0: the tree has grown; the web before that ends at 2,351.
  const big = edge > 3000, from = big ? edge - 620 : 1850, sight = big ? edge * 0.163 : 720;
  const lands = Array.from({ length: PLACES }, (_, i) => { const a = ((i * 22.5 - 90) * Math.PI) / 180; return { x: Math.cos(a) * (edge - 341), y: Math.sin(a) * (edge - 341) }; });
  const sec: Record<string, number> = {}, open: Record<string, Set<number>> = {}, opens: Record<string, number[]> = {};
  for (const p of nodes) {
    const r = Math.hypot(p.x, p.y), i = placeOf(p.x, p.y);
    sec[p.id] = r > from ? i : -1;
    // It opens for a node near the land, and for the crest that lies before it.
    open[p.id] = new Set(lands.flatMap((l, j) => (Math.hypot(p.x - l.x, p.y - l.y) < sight || (p.kind === 'start' && r > 900 && i === j) ? [j] : [])));
  }
  // And always for a node that stands in it, and for the one before that: what you own and what you can take next is never hidden.
  const tie = (a: string, b: string) => { if (sec[b] >= 0) open[a]?.add(sec[b]); };
  for (const p of nodes) { tie(p.id, p.id); for (const l of p.links) { tie(p.id, l); tie(l, p.id); } }
  for (const p of nodes) opens[p.id] = [...open[p.id]];
  return { sec, opens };
}

/** Where the nodes of the shared tree are drawn. */
export function spread(nodes: Perk[]): Places {
  const by = new Map(nodes.map((p) => [p.id, p])), at: Places = {}, near = new Map<string, Perk[]>();
  const tie = (a: Perk, b: Perk) => { const l = near.get(a.id); if (l) l.push(b); else near.set(a.id, [b]); };
  for (const p of nodes) for (const l of p.links) { const q = by.get(l); if (q) { tie(p, q); tie(q, p); } }
  const halves = new Map<string, Perk[]>();
  for (const p of nodes) if (p.fork) halves.set(p.fork, [...(halves.get(p.fork) ?? []), p]);
  for (const p of nodes) {
    const m = p.ring ? by.get(p.ring) : null, two = p.fork ? halves.get(p.fork)! : null;
    // The two halves of a fork stay side by side.
    const c = m ?? (two ? { x: two.reduce((s, q) => s + q.x, 0) / two.length, y: two.reduce((s, q) => s + q.y, 0) / two.length } : p), k = m ? ROOM : 1;
    at[p.id] = { x: c.x * WIDE + (p.x - c.x) * k, y: c.y * WIDE + (p.y - c.y) * k };
  }
  // The Wanderer's own perks round the middle stand an eighth of a turn further on and a little closer: that is where nothing else is,
  // not even the crest of a hidden class.
  for (const p of nodes) {
    const l = near.get(p.id), hub = l?.length === 1 && p.kind === 'notable' && l[0].start_class === 'wanderer' ? l[0] : null, k = 1.35 * Math.SQRT1_2;
    if (hub) at[p.id] = { x: at[hub.id].x + (p.x - hub.x - p.y + hub.y) * k, y: at[hub.id].y + (p.x - hub.x + p.y - hub.y) * k };
  }
  // The beads of a road follow its two ends: the same bow, turned and stretched to the new places.
  const bead = (p: Perk) => p.kind === 'travel' && near.get(p.id)?.length === 2, done = new Set<string>();
  for (const p of nodes) {
    if (!bead(p) || done.has(p.id)) continue;
    const walk = (from: Perk, q: Perk) => { const way = [q]; while (bead(q) && !way.includes(near.get(q.id)!.find((x) => x !== from)!)) { const n = near.get(q.id)!.find((x) => x !== from)!; from = q; way.push((q = n)); } return way; };
    const [l, r] = near.get(p.id)!, way = [...walk(p, l).reverse(), p, ...walk(p, r)], a = way[0], b = way[way.length - 1];
    const dx = b.x - a.x, dy = b.y - a.y, d2 = dx * dx + dy * dy;
    for (const q of way.slice(1, -1)) {
      done.add(q.id);
      if (!d2) continue;
      const u = ((q.x - a.x) * dx + (q.y - a.y) * dy) / d2, v = ((q.y - a.y) * dx - (q.x - a.x) * dy) / d2, A = at[a.id], B = at[b.id];
      at[q.id] = { x: A.x + (B.x - A.x) * u - (B.y - A.y) * v, y: A.y + (B.y - A.y) * u + (B.x - A.x) * v };
    }
  }
  return at;
}

/** v0.45.0: things by where they are, so that whoever looks for its neighbours does not have to ask all 4,000 nodes. */
function cells<T extends { x: number; y: number }>(list: T[], size = 360) {
  const g = new Map<number, T[]>(), key = (i: number, j: number) => i * 8192 + j;
  for (const q of list) { const k = key(Math.floor(q.x / size), Math.floor(q.y / size)), c = g.get(k); if (c) c.push(q); else g.set(k, [q]); }
  return (x: number, y: number, wide: number, high: number): T[] => {
    const out: T[] = [];
    for (let i = Math.floor((x - wide) / size); i <= Math.floor((x + wide) / size); i++)
      for (let j = Math.floor((y - high) / size); j <= Math.floor((y + high) / size); j++)
        for (const q of g.get(key(i, j)) ?? []) if (Math.abs(q.x - x) < wide && Math.abs(q.y - y) < high) out.push(q);
    return out;
  };
}

export type Spot = { x: number; y: number; anchor: 'start' | 'middle' | 'end'; dy: number };
type Box = [left: number, top: number, right: number, bottom: number];
/** The size names are placed for, in tree units (they grow while you zoom out): most of them, and those that still show from further away. */
const LETTER = 36, LETTER_FAR = 52;
const letter = (p: Perk) => (p.kind === 'notable' || p.kind === 'sigil' || p.fork ? LETTER : LETTER_FAR);
/**
 * v0.36.3: every name of the shared tree looks for a free place around its node: under it when nothing is there, else the side that
 * covers the fewest nodes, names and vines. A few rounds, so the first ones can make room for the last ones.
 */
export function placeNames(nodes: Perk[], at: Places, name: (p: Perk) => string, reach: (p: Perk) => number): Record<string, Spot> {
  const spots: Record<string, Spot> = {}, by = new Map(nodes.map((p) => [p.id, p]));
  const width = (p: Perk) => name(p).length * letter(p) * (p.kind === 'keystone' || p.kind === 'gate' ? 0.6 : 0.56);
  const boxOf = (s: Spot, w: number, h: number): Box => {
    const l = s.anchor === 'start' ? s.x : s.anchor === 'end' ? s.x - w : s.x - w / 2, b = s.y + s.dy * h;
    return [l - 6, b - h * 0.85, l + w + 6, b + h * 0.28];
  };
  // What is in the way: nodes as circles, the names of the crests as boxes, vines as points.
  const discs = nodes.map((p) => ({ id: p.id, ...at[p.id], r: reach(p) + 3, w: p.kind === 'travel' ? 12 : p.kind === 'minor' ? 60 : p.kind === 'start' ? 160 : 100 }));
  const crests = nodes.filter((p) => p.kind === 'start').map((p): Box => { const { x, y } = at[p.id], w = name(p).length * 18, t = y + reach(p) * 1.17; return [x - w / 2, t, x + w / 2, t + 34]; });
  const dots: { x: number; y: number }[] = [];
  for (const p of nodes) for (const l of p.links) {
    const q = by.get(l);
    if (!q || p.gate === l || (p.ring && p.ring === q.ring) || (p.fork && p.fork === q.fork)) continue;
    const a = at[p.id], b = at[l], n = Math.ceil(Math.hypot(b.x - a.x, b.y - a.y) / 40);
    for (let i = 1; i < n; i++) dots.push({ x: a.x + ((b.x - a.x) * i) / n, y: a.y + ((b.y - a.y) * i) / n });
  }

  type Label = { p: Perk; w: number; ways: { s: Spot; b: Box; cost: number }[]; at: Box | null };
  const labels: Label[] = [], halves = new Map<string, Perk[]>(), small = new Map<string, Perk>();
  for (const p of nodes) {
    if (p.fork) halves.set(p.fork, [...(halves.get(p.fork) ?? []), p]);
    if (p.ring && p.kind === 'minor' && !small.has(p.ring)) small.set(p.ring, p);
  }
  for (const p of nodes) {
    if (p.kind === 'travel' || p.kind === 'minor' || p.kind === 'start') continue;
    const { x, y } = at[p.id], w = width(p), ways: { s: Spot; cost: number }[] = [];
    const twin = p.fork ? halves.get(p.fork)!.find((q) => q.id !== p.id) : null;
    if (twin) {
      // A fork: the left half has its name on the left, the right half on the right, or both under each other.
      const o = at[twin.id], right = o.x < x || (o.x === x && o.y < y), cx = (x + o.x) / 2, cy = (y + o.y) / 2;
      ways.push({ s: { x: cx + (right ? 74 : -74), y: cy, anchor: right ? 'start' : 'end', dy: 0.35 }, cost: 0 },
        { s: { x: cx, y: cy + 44, anchor: 'middle', dy: right ? 2.05 : 0.75 }, cost: 9 }, { s: { x: cx, y: cy - 44, anchor: 'middle', dy: right ? 0 : -1.3 }, cost: 12 });
    } else {
      const c = p.ring ? at[p.ring] : null, one = p.ring_n ? small.get(p.id) : null;
      const r = one ? Math.hypot(at[one.id].x - x, at[one.id].y - y) + reach(one) + 9 : reach(p) + 9;
      const away = c ? Math.atan2(y - c.y, x - c.x) : Math.PI / 2;
      for (let i = 0; i < 16; i++) {
        const a = (i * Math.PI) / 8, dx = Math.cos(a), dy = Math.sin(a), turn = Math.abs(Math.atan2(Math.sin(a - away), Math.cos(a - away)));
        const side = Math.abs(dx) > 0.5;
        // Right beside the node, or one step further away.
        for (const step of [0, 14]) ways.push({ s: { x: x + dx * (r + step), y: y + dy * (r + step), anchor: side ? (dx > 0 ? 'start' : 'end') : 'middle', dy: Math.abs(dy) < 0.5 ? 0.35 : dy > 0 ? 0.8 : -0.05 },
          cost: turn * (c ? 8 : 6) + (i % 4 ? 12 : 0) + step });
      }
    }
    labels.push({ p, w, ways: ways.map((v) => ({ ...v, b: boxOf(v.s, w, letter(p)) })), at: null });
  }
  const meet = (a: Box, b: Box) => a[0] < b[2] && b[0] < a[2] && a[1] < b[3] && b[1] < a[3];
  const order = labels.slice().sort((a, b) => a.ways.length - b.ways.length || b.w - a.w);
  const discsNear = cells(discs), dotsNear = cells(dots), widest = Math.max(0, ...labels.map((l) => l.w)) + 200, labelsNear = cells(labels.map((l) => ({ l, ...at[l.p.id] })));
  for (const l of order) {   // what never changes is counted once
    const { x, y } = at[l.p.id], wide = Math.max(...l.ways.map((v) => Math.max(v.b[2] - x, x - v.b[0]))) + 110, high = Math.max(...l.ways.map((v) => Math.max(v.b[3] - y, y - v.b[1]))) + 110;
    const nd = discsNear(x, y, wide, high).filter((q) => q.id !== l.p.id), ds = dotsNear(x, y, wide, high);
    for (const v of l.ways) {
      const [x0, y0, x1, y1] = v.b;
      for (const q of nd) { const dx = q.x - Math.max(x0, Math.min(q.x, x1)), dy = q.y - Math.max(y0, Math.min(q.y, y1)); if (dx * dx + dy * dy < q.r * q.r) v.cost += q.w; }
      for (const b of crests) if (meet(v.b, b)) v.cost += 140;
      for (const q of ds) if (q.x > x0 && q.x < x1 && q.y > y0 && q.y < y1) v.cost += 4;
    }
  }
  const mates = new Map(order.map((l) => [l, labelsNear(at[l.p.id].x, at[l.p.id].y, l.w + widest, 420).map((o) => o.l).filter((o) => o !== l)]));
  for (let round = 0; round < 3; round++)
    for (const l of order) {
      const others = mates.get(l)!.filter((o) => o.at);
      let best = l.ways[0], low = Infinity;
      for (const v of l.ways) {
        let c = v.cost;
        for (const o of others) if (meet(v.b, o.at!)) c += 130;
        if (c < low) { low = c; best = v; }
      }
      l.at = best.b; spots[l.p.id] = best.s;
    }
  return spots;
}
