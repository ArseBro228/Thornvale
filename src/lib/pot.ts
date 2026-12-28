// v0.43.0: what a pot needs before it can be cooked, said before anybody asks the server. Mirrors pot_dish(); tests/db/kitchen_words.test.mjs compares them.
export const POT_MIN = 2, POT_MAX = 6, EACH_MAX = 5;
/** One of these families has to be in the pot for that way of cooking. */
export const NEEDS: Partial<Record<string, string[]>> = { boil: ['water', 'dairy'], stew: ['water', 'dairy'], bake: ['grain'], brew: ['water', 'dairy', 'sap', 'honey'] };

/** Can this way of cooking do something with what is in the pot? */
export const fitsMethod = (method: string, families: string[]): boolean => !NEEDS[method] || NEEDS[method]!.some((f) => families.includes(f));

/** What is still missing for `times` pots: [ingredient, how many]. */
export function lacking(pot: Record<string, number>, have: Record<string, number>, times: number): [string, number][] {
  return Object.entries(pot).map(([id, q]): [string, number] => [id, q * times - (have[id] ?? 0)]).filter(([, n]) => n > 0);
}
