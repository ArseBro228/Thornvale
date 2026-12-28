// v0.42.1: the list of recipes at a workshop: what can be made now stands first, the rest under it.
export interface RecipeRow<R> { r: R; /** how many can be made with what the hero has */ n: number }
export interface Listed { tier: number; sort: number }

/**
 * Two lists out of one. "Now": the highest tier first, because that is what the hero brought from the last trip; the order does not change while the numbers go down.
 * "Missing": by kind and tier, as in a book. `kindOf` is the place of a recipe's kind (ingots, planks, ...).
 */
export function splitRecipes<R extends Listed>(list: R[], can: (r: R) => number, kindOf: (r: R) => number): { now: RecipeRow<R>[]; missing: RecipeRow<R>[] } {
  const rows = list.map((r) => ({ r, n: can(r) }));
  return {
    now: rows.filter((x) => x.n > 0).sort((a, b) => b.r.tier - a.r.tier || kindOf(a.r) - kindOf(b.r) || a.r.sort - b.r.sort),
    missing: rows.filter((x) => x.n <= 0).sort((a, b) => kindOf(a.r) - kindOf(b.r) || a.r.tier - b.r.tier || a.r.sort - b.r.sort),
  };
}
