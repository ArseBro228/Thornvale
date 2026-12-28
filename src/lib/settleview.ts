// v0.42.1: what waits in a building of a guild, and why one of its buttons is off. The card of the building and the list of a land say the same; the words are in SettlementActs.svelte.
export interface Waits { gold: number; goods: [string, number][]; /** something can be brought home now */ ready: boolean; /** the till is full: no more gold comes in */ full: boolean }

export function waiting(s: { stash: number; stash_cap?: number | null; res_stash?: Record<string, number> | null }, cap = s.stash_cap ?? 0): Waits {
  const gold = Math.floor(s.stash), goods = Object.entries(s.res_stash ?? {}).filter(([, n]) => n >= 1).map(([k, n]): [string, number] => [k, Math.floor(n)]);
  return { gold, goods, ready: gold >= 1 || goods.length > 0, full: cap > 0 && s.stash >= cap };
}

/** The first thing that stands in the way, in the order the server asks. null: the button works. */
export type StlOff = 'away' | 'busy' | 'attack' | 'nothing' | 'treasury' | 'full' | null;
export const collectOff = (s: { here: boolean; busy: boolean; ready: boolean }): StlOff => (!s.ready ? 'nothing' : !s.here ? 'away' : s.busy ? 'busy' : null);
/** Raising the building and improving a part of it: somebody stands there, nobody attacks, the treasury pays. */
export const workOff = (s: { here: boolean; attack: boolean; treasury: number; cost: number }): StlOff => (!s.here ? 'away' : s.attack ? 'attack' : s.treasury < s.cost ? 'treasury' : null);
/** Hiring is done from anywhere; the first day of every new soldier is paid at once. */
export const hireOff = (s: { soldiers: number; max: number; treasury: number; upkeep: number; attack: boolean }): StlOff =>
  (s.attack ? 'attack' : s.soldiers >= s.max ? 'full' : s.treasury < s.upkeep ? 'treasury' : null);
/** A share of some gold as the server takes it, a started coin counted whole. In here 100 × 0.07 comes out a hair above 7. */
export const goldUp = (n: number): number => Math.max(0, Math.ceil(n - 1e-6));
/** The most soldiers the garrison holds that the treasury can pay to hire right now. */
export const fillTo = (s: { soldiers: number; max: number; treasury: number; upkeep: number }): number =>
  Math.max(s.soldiers, Math.min(s.max, s.soldiers + Math.floor(s.treasury / Math.max(1, s.upkeep))));
