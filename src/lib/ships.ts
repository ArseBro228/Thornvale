// v0.37.2: what a ship can do and how it finds its way: the same sums as ship_spec(), ship_secs() and ship_leg() on the server (tests/db/ships.test.mjs compares them).
// Nothing here knows about the game's state; that is ships.svelte.ts.
import { softUp } from './softcap.ts';

export const PARTS = ['plank', 'ingot', 'leather', 'cutgem', 'herb'] as const;
export type Part = (typeof PARTS)[number];
export type Parts = Record<Part, string>;
/** What the natures of the parts do, added up (the keys are explained at ship_natures in the migration). */
export type Fx = Record<string, number>;

export interface ShipHull {
  id: string; size: number; name: string; blurb: string; /** the Sailing skill it takes to build one */ skill: number; gold: number; secs: number;
  hp: number; /** minutes for a mile */ pace: number; hold: number; heroes: number; sailors: number;
  plank: number; ingot: number; leather: number; cutgem: number; herb: number; open: boolean; /** how many guns it carries */ guns: number;
}
export interface ShipBuild { id: string; name: string; blurb: string; pace: number; hold: number; hp: number; rough: number; /** the part of a loss that the hidden hold saves */ hidden: number }
/** A kind of gun. `guns`: how many of them fit, as a part of what the hull carries; `blow`: how hard one hits; `far`: how well, side by side and one, two, three steps away. */
export interface GunKind { id: string; name: string; blurb: string; guns: number; blow: number; far: number[] }
export interface GunNature { id: string; word: string; does: string; fx: Fx; name: string; tier: number; pow: number }
export interface ShipNature { id: string; part: Part; word: string; does: string; fx: Fx; name: string; tier: number; /** tier_pow(tier) */ pow: number }
export interface ShipSpec {
  hp: number; pace: number; hold: number; rough: number; /** the roughest kind of water it can take */ water: number; heroes: number; sailors: number; fx: Fx;
}
/** One area of the sea. */
export interface Water {
  id: number; x: number; y: number; /** 1 home waters, 2 outer ocean, 3 dark water, 4 the edge of the world */ kind: number; level: number;
  near: number[]; /** the lands it touches */ shore: string[]; /** its outline, x and y in turn */ poly: number[];
}
export type Tune = Record<string, number>;

const round = (x: number, n = 0) => Math.round(x * 10 ** n + 1e-7) / 10 ** n;

export function fxOf(parts: Partial<Parts>, natures: Map<string, ShipNature>): Fx {
  const out: Fx = {};
  for (const p of PARTS) for (const [k, v] of Object.entries(natures.get(parts[p] ?? '')?.fx ?? {})) out[k] = round((out[k] ?? 0) + v, 6);
  return out;
}

/** Everything the chosen parts add up to. */
export function shipSpec(h: ShipHull, b: ShipBuild, parts: Partial<Parts>, natures: Map<string, ShipNature>): ShipSpec {
  const fx = fxOf(parts, natures), wood = natures.get(parts.plank ?? '')?.pow ?? 1, sail = natures.get(parts.leather ?? '')?.pow ?? 1;
  const rough = Math.floor(10 * h.size + 3 * wood + b.rough + (fx.rough ?? 0) + 1e-7);
  return {
    hp: round(h.hp * (0.8 + 0.08 * wood) * b.hp * (1 + (fx.hp ?? 0))),
    pace: round(h.pace / (b.pace * (0.95 + 0.015 * sail) * (1 + (fx.pace ?? 0))), 3),
    hold: round((h.hold * b.hold * (1 + (fx.hold ?? 0))) / 50) * 50,
    rough, water: rough >= 68 ? 4 : rough >= 52 ? 3 : rough >= 36 ? 2 : 1,
    heroes: h.heroes, sailors: Math.ceil(h.sailors * (1 - softUp(fx.crew ?? 0, 0.6)) - 1e-7), fx,
  };
}

/** How many guns of a kind a hull carries, and how hard all of them together hit. */
export const gunCount = (h: ShipHull, g: GunKind) => Math.max(1, round(h.guns * g.guns));
export const gunBlow = (h: ShipHull, g: GunKind, pow: number) => round(gunCount(h, g) * g.blow * (6 + 1.6 * pow));

/** 1 with the wind, -1 against it, 0 across. The wind blows to: 0 east, 1 south-east, 2 south … 7 north-east. */
export function courseOf(wind: number, dx: number, dy: number): number {
  const a = (wind * Math.PI) / 4, c = (dx * Math.cos(a) + dy * Math.sin(a)) / Math.max(0.001, Math.hypot(dx, dy));
  return c > 0.5 ? 1 : c < -0.5 ? -1 : 0;
}

export interface Sailing { spec: ShipSpec; sailors: number; /** of the captain */ level: number; night: boolean; wind: number; tune: Tune; /** waters without wind, as far as the lookout sees */ calm?: Set<number> }

/** Seconds for one stretch, with the wind of this moment. */
export function stepSecs(s: Sailing, from: { x: number; y: number }, to: Water): number {
  const { fx } = s.spec, t = s.tune, course = courseOf(s.wind, to.x - from.x, to.y - from.y);
  const secs = Math.max(60, 60 * Math.hypot(to.x - from.x, to.y - from.y) * s.spec.pace
    * (course > 0 ? t.ship_with / (1 + (fx.with ?? 0)) : course < 0 ? t.ship_against / (1 + (fx.against ?? 0)) : 1)
    * (s.night && !fx.night ? t.ship_night : 1)
    / (0.5 + 0.5 * Math.min(1, s.sailors / Math.max(1, s.spec.sailors)))
    * (1 - 0.002 * s.level));
  return secs * (!fx.drift && s.calm?.has(to.id) ? t.ship_calm : 1);
}
/** The rations the crew eats in that time. */
export const stepFood = (s: Sailing, secs: number) => Math.ceil(((s.sailors * secs) / 3600) * s.tune.ship_food * (1 - softUp(s.spec.fx.food ?? 0, 0.6)) - 1e-7);

export interface Voyage { route: number[]; secs: number; food: number; miles: number; /** when each water is reached, in seconds from now */ at: number[] }

/**
 * The quickest way over the water, with the wind of this moment, or null when no water leads there that this ship can take.
 * `first`: the waters the ship can enter from where it lies (its neighbours, or the ones before the port).
 */
export function findWay(waters: Map<number, Water>, from: { x: number; y: number }, first: number[], to: (w: Water) => boolean, s: Sailing, shun?: Set<number>): Voyage | null {
  const best = new Map<number, number>(), back = new Map<number, number | null>(), done = new Set<number>();
  const open: [number, number][] = [];
  const add = (id: number, prev: number | null, at: { x: number; y: number }, base: number) => {
    const w = waters.get(id);
    if (!w || done.has(id) || w.kind > s.spec.water) return;
    // A storm or an enemy on the way counts as an hour lost, so the route goes around it when that costs less.
    const t = base + stepSecs(s, at, w) + (shun?.has(id) && !to(w) ? 3600 : 0);
    if (t >= (best.get(id) ?? Infinity)) return;
    best.set(id, t);
    back.set(id, prev);
    let i = open.length;
    while (i > 0 && open[i - 1][0] < t) i--;
    open.splice(i, 0, [t, id]);
  };
  for (const id of first) add(id, null, from, 0);
  while (open.length) {
    const [t, id] = open.pop()!;
    if (done.has(id)) continue;
    done.add(id);
    const w = waters.get(id)!;
    if (to(w)) {
      const route: number[] = [];
      for (let q: number | null = id; q != null; q = back.get(q) ?? null) route.unshift(q);
      return voyage(waters, from, route, s);
    }
    for (const n of w.near) add(n, id, w, t);
  }
  return null;
}

/** Time, food and miles of a route. */
export function voyage(waters: Map<number, Water>, from: { x: number; y: number }, route: number[], s: Sailing): Voyage {
  let at = from, secs = 0, food = 0, miles = 0;
  const when: number[] = [];
  for (const id of route) {
    const w = waters.get(id)!, t = stepSecs(s, at, w);
    secs += t; food += stepFood(s, t); miles += Math.hypot(w.x - at.x, w.y - at.y);
    when.push(secs);
    at = w;
  }
  return { route, secs, food, miles, at: when };
}

/** The water under a point of the map (in miles), or null over land. */
export function waterAt(waters: Iterable<Water>, x: number, y: number): Water | null {
  for (const w of waters) {
    if (Math.abs(w.x - x) > 7 || Math.abs(w.y - y) > 7) continue;
    const p = w.poly;
    let inside = false;
    for (let i = 0, j = p.length - 2; i < p.length; j = i, i += 2)
      if (p[i + 1] > y !== p[j + 1] > y && x < ((p[j] - p[i]) * (y - p[i + 1])) / (p[j + 1] - p[i + 1]) + p[i]) inside = !inside;
    if (inside) return w;
  }
  return null;
}

/** The roughest water a ship can take, by its number. */
export const ROUGH_NEED = [13, 36, 52, 68];
