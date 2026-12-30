// v0.43.6: what a weapon shoots. Every kind of ammunition is an item of the slot 'arrows' and lies in the hero's ammunition slot
// (character_arrows), never in the bag. The server has the same in weapon_types.ammo_kind and plain_ammo_atk(); a test compares both.
export type AmmoKind = 'arrow' | 'bolt' | 'shot';
export const AMMO_KINDS: readonly AmmoKind[] = ['arrow', 'bolt', 'shot'];

export const WEAPON_AMMO: Record<string, AmmoKind> = { bow: 'arrow', crossbow: 'bolt', pistol: 'shot', musket: 'shot', blunderbuss: 'shot' };
/** The kind a weapon of this type shoots; null for one that shoots nothing from the ammunition slot. */
export const ammoOf = (wtype?: string | null): AmmoKind | null => WEAPON_AMMO[wtype ?? ''] ?? null;
/** The kind of a piece of ammunition, which its id says (bolts_x, shot_x; everything else is an arrow). */
export const ammoKind = (id: string): AmmoKind => (id.startsWith('bolts_') ? 'bolt' : id.startsWith('shot_') ? 'shot' : 'arrow');

/** The attack of the plain ammunition by the level of its pattern. */
const LADDER: [number, number][] = [[1, 1], [8, 4], [16, 9], [24, 14], [32, 20], [35, 23], [40, 26], [45, 29], [50, 32], [55, 35], [60, 38], [65, 41], [70, 44], [75, 47], [80, 50], [90, 56]];
/** What the plain ammunition of a level adds to a shot. */
export const plainAmmoAtk = (level: number): number => LADDER.reduce((best, [lv, atk]) => (lv <= level ? Math.max(best, atk) : best), 0);

/** A quiver, bolt pouch or shot bag (slot 'holder', worn in the one place 'holder') raises how much of its kind a hero can carry;
 *  without it a kind is NO_HOLDER. The server has the same in ammo_holds() and ammo_room_check(). */
export const NO_HOLDER = 500;
/** A holder by its id (quiver_3, boltpouch_1, shotbag_18). */
export const isHolderId = (id: string): boolean => /^(quiver|boltpouch|shotbag)_/.test(id);
/** How many more bundles go in; the last one may go over, a bundle is not split. */
export const bundlesThatFit = (holds: number, carried: number, inBundle: number): number => Math.max(0, Math.ceil((holds - carried) / Math.max(1, inBundle)));

/** The patterns the forge shows as one line: one piece in its tiers, one recipe a tier. The list of bodies is keyed by the tier,
 *  so two recipes of one line and tier break the screen. Ammunition goes by its kind and element, the rest by the recipe's id. */
export const forgeLine = (kind: string, r: { id: string; out_id: string }, atkType?: string | null): string =>
  kind === 'ammo' && !isHolderId(r.out_id) ? `${ammoKind(r.out_id)}:${atkType ?? 'plain'}` : r.id.replace(/_\d+$/, '');

/** v0.45.1: a lot of ammunition on the auction house, and the unit its price is for. */
export const AMMO_LOT = 100;
/** What the Junk Dealer pays for n pieces before rounding: half of what they are worth. The server has the same in ammo_pay(). */
export const junkAmmoWorth = (n: number, t?: { value: number; ammo?: number } | null): number => (t ? (n * t.value) / Math.max(1, t.ammo ?? 1) / 2 : 0);
/** What a sale of these pays: rounded down over the whole sale, as the server does (the tiny addend undoes the rounding of fractions). */
export const junkAmmoGold = (picked: Record<string, number>, types: Record<string, { value: number; ammo?: number }>): number =>
  Math.floor(Object.entries(picked).reduce((a, [id, n]) => a + junkAmmoWorth(n, types[id]), 0) + 1e-6);
/** What one bundle gives back when it is taken apart, as ammo_yield() on the server does: logs from arrows and bolts, ore from
 *  shot, of its own tier, worth about a quarter of what making the bundle takes. Null when no workshop makes it. */
export function ammoBundleYield(id: string, recipes: { id: string; out_id: string; out_qty: number; inputs: Record<string, number> }[], resources: Record<string, { value: number }>): { id: string; qty: number } | null {
  const r = recipes.filter((x) => x.out_id === id).sort((a, b) => (a.id < b.id ? -1 : 1))[0];
  if (!r) return null;
  const tiers = Object.keys(r.inputs).map((k) => Number(/^(?:ore|wood|ingot|plank)_(\d+)$/.exec(k)?.[1] ?? 0));
  const raw = `${ammoKind(id) === 'shot' ? 'ore' : 'wood'}_${Math.max(0, ...tiers)}`;
  const value = resources[raw]?.value;
  if (!value) return null;
  const worth = Object.entries(r.inputs).reduce((a, [k, n]) => a + (resources[k]?.value ?? 0) * n, 0) / Math.max(1, r.out_qty);
  return { id: raw, qty: Math.max(1, Math.floor(worth / (4 * value))) };
}
