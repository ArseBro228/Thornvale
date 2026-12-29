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

/** v0.44.1: a place for each kind. A worn quiver, bolt pouch or shot bag (slot 'holder', in holder_<kind>) raises how much of
 *  its kind a hero can carry; without one it is NO_HOLDER. The server has the same in ammo_holds() and ammo_room_check(). */
export const NO_HOLDER = 500;
export type HolderPlace = `holder_${AmmoKind}`;
export const holderPlace = (kind: AmmoKind): HolderPlace => `holder_${kind}`;
/** A holder by its id (quiver_3, boltpouch_1, shotbag_18). */
export const isHolderId = (id: string): boolean => /^(quiver|boltpouch|shotbag)_/.test(id);
/** How many more bundles go in; the last one may go over, a bundle is not split. */
export const bundlesThatFit = (holds: number, carried: number, inBundle: number): number => Math.max(0, Math.ceil((holds - carried) / Math.max(1, inBundle)));

/** The patterns the forge shows as one line: one piece in its tiers, one recipe a tier. The list of bodies is keyed by the tier,
 *  so two recipes of one line and tier break the screen. Ammunition goes by its kind and element, the rest by the recipe's id. */
export const forgeLine = (kind: string, r: { id: string; out_id: string }, atkType?: string | null): string =>
  kind === 'ammo' && !isHolderId(r.out_id) ? `${ammoKind(r.out_id)}:${atkType ?? 'plain'}` : r.id.replace(/_\d+$/, '');
