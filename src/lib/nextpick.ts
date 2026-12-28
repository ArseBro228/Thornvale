// v0.40.9: the choices behind the "Next step" card that need nothing but numbers, so that tests can import them
// (nextstep.svelte.ts reads the hero, the map and the quests and asks here).

/** The quest to offer: the first in the story's order that this hero may take now, else the first that waits for a level. */
export const offered = <Q extends { min_level: number }>(inOrder: Q[], level: number): Q | undefined => inOrder.find((q) => q.min_level <= level) ?? inOrder[0];

/** Below this share of their health a hero is told to heal before the next fight. */
export const HURT = 0.6;
export interface Body {
  hp: number;
  max: number;
  /** Natural healing, as a share of the usual (1 = empty to full in two minutes). */
  regen: number;
  /** Share of the maximum the dark takes every 5 seconds. */
  tick: number;
}
/** `rest`: wounds close here, in `secs` well enough to fight. `dark`: they do not. Null: fit. */
export type Care = { kind: 'rest'; secs: number } | { kind: 'dark' } | null;
export function careFor(b: Body): Care {
  if (b.max <= 0 || b.hp >= b.max * HURT) return null;
  const net = b.regen / 120 - b.tick / 5;   // share of the maximum a second, as in heroHp()
  if (net <= 0) return { kind: 'dark' };
  return { kind: 'rest', secs: Math.ceil((0.9 - b.hp / b.max) / net) };
}

/** Does the court lead the card, or is it a button below? It leads in its own city, and a finished task also from close by. */
export const courtLeads = (inCity: boolean, done: boolean, secs: number | null): boolean => inCity || (done && secs !== null && secs <= 300);

/**
 * The nearest of some places. `road`: seconds to its land, null when no road leads there. Places in an own land, or in one without a crown,
 * go before the others. Between places whose lands are about equally far (`even` seconds) `walk` decides: it counts the last steps too, and
 * costs more to ask.
 */
export function nearestPlace<T>(list: T[], road: (x: T) => number | null, own: (x: T) => boolean, walk: (x: T) => number | null, even = 300): T | undefined {
  const far = (x: T) => road(x) ?? Infinity;
  const reach = list.filter((x) => far(x) < Infinity), mine = reach.filter(own), pool = mine.length ? mine : reach;
  const least = Math.min(...pool.map(far));
  return pool.filter((x) => far(x) <= least + even).map((x) => [x, walk(x) ?? Infinity] as const).sort((a, b) => a[1] - b[1])[0]?.[0];
}

/** What a village shows first: a bounty that is done, else the post for whoever comes with goods, else the board while a notice can be taken. */
export const villageTab = (v: { ready: boolean; goods: boolean; open: boolean }): 'board' | 'main' => (v.ready || (v.open && !v.goods) ? 'board' : 'main');

/** The medicine for a wound that takes `missing` of the full health: the smallest that closes it, else the strongest there is. */
export function medicineFor<T extends { heal_pct: number }>(carried: T[], missing: number): T | undefined {
  const heals = carried.filter((k) => Number(k.heal_pct) > 0).sort((a, b) => Number(a.heal_pct) - Number(b.heal_pct));
  return heals.find((k) => Number(k.heal_pct) >= missing) ?? heals.at(-1);
}

/** How many levels below the hero a hunting place may still be worth its nearness. */
export const HUNT_BELOW = 4;
/**
 * Which hunting place comes first: `secs` of road, and what the wins lose there. Up to two levels below the hero they pay in full, three below a
 * quarter less, four below almost half (xp_gap() on the server). So a place at the gate goes before one that is hours away, not before one next door.
 */
export const huntOrder = (secs: number, below: number): number => secs + below * 60 + (below >= 4 ? 2700 : below === 3 ? 1200 : 0);

/** A list with the lightest first; between equals `then` decides. Everything is weighed once: a weight can cost a look at every road there is. */
export function lightestFirst<T>(list: T[], weight: (x: T) => number, then: (a: T, b: T) => number): T[] {
  const w = new Map(list.map((x) => [x, weight(x)]));
  return [...list].sort((a, b) => w.get(a)! - w.get(b)! || then(a, b));
}
