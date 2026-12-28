// v0.42.1: what a pot needs before it can be cooked, said before anybody asks the server. Mirrors pot_dish(); tests/db/kitchen_words.test.mjs compares them.
export const POT_MIN = 2, POT_MAX = 6, EACH_MAX = 5;
/** One of these families has to be in the pot for that way of cooking. */
export const NEEDS: Partial<Record<string, string[]>> = { boil: ['water', 'dairy'], stew: ['water', 'dairy'], bake: ['grain'], brew: ['water', 'dairy', 'sap', 'honey'] };

/** Can this way of cooking do something with what is in the pot? */
export const fitsMethod = (method: string, families: string[]): boolean => !NEEDS[method] || NEEDS[method]!.some((f) => families.includes(f));

/** What is still missing for `times` pots: [ingredient, how many]. */
export function lacking(pot: Record<string, number>, have: Record<string, number>, times: number): [string, number][] {
  return Object.entries(pot).map(([id, q]): [string, number] => [id, q * times - (have[id] ?? 0)]).filter(([, n]) => n > 0);
}

/** Why the button is off: the first thing that stands in the way. 'server': the words the server found for this pot. */
export type PotTrouble = 'cooking' | 'busy' | 'empty' | 'one' | 'server' | 'short';
export function potTrouble(s: { /** a pot is on the fire */ cooking: boolean; /** the hero does something else */ busy: boolean; /** different ingredients in the pot */ kinds: number; refused: boolean; short: boolean }): PotTrouble | null {
  return s.cooking ? 'cooking' : s.busy ? 'busy' : !s.kinds ? 'empty' : s.kinds < POT_MIN ? 'one' : s.refused ? 'server' : s.short ? 'short' : null;
}
