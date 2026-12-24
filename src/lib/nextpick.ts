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
