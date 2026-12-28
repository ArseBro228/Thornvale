// v0.39.0: which piece goes where on the hero, what fits a place, and what the mannequin wears (also while you only try a piece on).
import type { Outfit } from './dollart';
import { game } from './game.svelte';
import { dressed, isDrawn, lookKey, OVER_FACE } from './gearlook';
import { __t, trObj } from './i18n/index.svelte';
import { allBetter, itemNums, linesWorth, sumNums } from './itemnums';
import { equipPlaces, handGrip, missingReqs, TOOL_INFO, TOOL_KINDS, wearLevel, type EquipSlot, type InventoryEntry } from './types';

export const PLACE_LABEL: Record<EquipSlot, string> = trObj({
  head: 'Head', shoulders: 'Shoulders', chest: 'Chest', hands: 'Hands', belt: 'Belt', legs: 'Legs', feet: 'Feet',
  ring1: 'Ring', ring2: 'Ring', necklace: 'Necklace', artifact: 'Artifact', hand1: 'Main hand', hand2: 'Off hand', backpack: 'Backpack', mount: 'Mount',
  ...Object.fromEntries(TOOL_KINDS.map((k) => [`tool_${k}`, TOOL_INFO[k].name])),
} as Record<EquipSlot, string>);
export const TOOL_PLACES = TOOL_KINDS.map((k) => `tool_${k}` as EquipSlot);
export const HANDS: EquipSlot[] = ['hand1', 'hand2'];

/** Every place a piece can be worn in. Arrows live in the quiver, camp gear in the camp kit. */
export const placesOf = (e: InventoryEntry): EquipSlot[] => (e.item.slot === 'tool' ? [`tool_${e.item.tool_kind}` as EquipSlot] : equipPlaces(e.item.slot));
export const placeOf = (e: InventoryEntry): EquipSlot | undefined => e.equip_slot ?? placesOf(e)[0];
export type Worn = Partial<Record<EquipSlot, InventoryEntry>>;
export const wornOf = (inv: InventoryEntry[]): Worn => Object.fromEntries(inv.filter((i) => i.equipped && placeOf(i)).map((i) => [placeOf(i), i]));

const grip = (e?: InventoryEntry) => (e ? handGrip(e.item, game.weaponTypes, Boolean(game.me?.gear?.titan)) : null);
const both = (e?: InventoryEntry) => ['two', 'bow'].includes(grip(e) ?? '');
export const oneHanded = (e: InventoryEntry): boolean => e.item.slot === 'shield' || (e.item.slot === 'weapon' && grip(e) === 'one');
const other = (s: EquipSlot): EquipSlot => (s === 'hand1' ? 'hand2' : 'hand1');
/** A two-hander in one hand also fills the other one. */
export const heldBy = (w: Worn, s: EquipSlot): InventoryEntry | undefined => (HANDS.includes(s) && !w[s] && both(w[other(s)]) ? w[other(s)] : undefined);
/** What else has to come off when a piece goes into this hand. */
export const alsoOff = (w: Worn, e: InventoryEntry, s: EquipSlot): InventoryEntry | undefined => (HANDS.includes(s) && (both(e) || both(w[other(s)])) ? w[other(s)] : undefined);
/** Where a piece goes when nothing else is said: a free place first. */
export function bestPlace(w: Worn, e: InventoryEntry): EquipSlot | undefined {
  const at = placesOf(e);
  return at.find((s) => !w[s] && !heldBy(w, s)) ?? at[0];
}

export const canWear = (e: InventoryEntry): boolean => {
  const me = game.me!;
  return e.item.slot !== 'tome' && wearLevel(e.item.min_level) <= me.character.level && missingReqs(e.item, me.stats, me.profs).length === 0;
};
/** Why a piece cannot be put on now, in words: what is missing. Null when nothing is. */
export function whyNot(e: InventoryEntry): string | null {
  const me = game.me!, lv = wearLevel(e.item.min_level);
  if (e.item.slot === 'tome') return null;
  const miss = [...(lv > me.character.level ? [__t('level {0}', [lv])] : []), ...missingReqs(e.item, me.stats, me.profs)];
  return miss.length ? __t('You cannot wear this yet. It needs {0}.', [miss.join(', ')]) : null;
}
/**
 * v0.40.7: the worn piece a new one is measured with, wherever the game compares them (bag, item card, auction house): of the same
 * kind, and with two weapons or two rings the weaker one. `null`: nothing of that kind is worn.
 */
export function against(w: Worn, e: InventoryEntry): { at: EquipSlot; on: InventoryEntry } | null {
  const lvl = game.me!.character.level;
  const all = placesOf(e).flatMap((at) => { const on = w[at]; return on && on.item.slot === e.item.slot ? [{ at, on, n: linesWorth(itemNums(on), lvl) }] : []; });
  return all.sort((a, b) => a.n - b.n)[0] ?? null;
}
/** What a new piece takes the place of, and with it what the item card and the shops measure it with. */
export interface Swap { at: EquipSlot | undefined; /** a place for it is empty: everything it gives is a gain */ free: boolean; on: InventoryEntry | null; /** and what comes off the other hand */ also: InventoryEntry | null }
/**
 * v0.42.1: where a piece goes and what comes off for it. A free finger is a gain, not a trade with the ring on the other hand; a two-handed
 * weapon stands against both hands. Everything else is measured with `against()`: the weaker one of its kind.
 */
export function swapOf(w: Worn, e: InventoryEntry): Swap {
  const all = placesOf(e);
  if (!all.length) return { at: undefined, free: false, on: null, also: null };
  if (HANDS.includes(all[0]) && both(e)) {
    const on = w.hand1 ?? w.hand2 ?? null, also = w.hand1 && w.hand2 ? w.hand2 : null;
    return { at: 'hand1', free: !on, on, also };
  }
  const o = against(w, e);
  const open = all.find((s) => !w[s] && !heldBy(w, s));
  if (o && (HANDS.includes(all[0]) || !open)) return { at: o.at, free: false, on: o.on, also: null };
  const at = open ?? all.find((s) => heldBy(w, s)) ?? all[0];
  const on = w[at] ?? heldBy(w, at) ?? null, also = on ? alsoOff(w, e, at) ?? null : null;
  return { at, free: !on, on, also: also === on ? null : also };
}
/** A place that is free, in words: "Your second ring finger is free". */
export function freeWords(w: Worn, s: Swap): string {
  if (s.at === 'ring1' || s.at === 'ring2') return w.ring1 || w.ring2 ? __t('Your second ring finger is free') : __t('Your ring fingers are free');
  return s.at === 'hand1' ? __t('Your main hand is free') : s.at === 'hand2' ? __t('Your off hand is free') : __t('You wear nothing there');
}
/** What the pieces of a swap give together (a free place gives nothing). */
export const swapNums = (s: Swap): Record<string, number> => sumNums([s.on, s.also].filter((x): x is InventoryEntry => !!x).map(itemNums));
/** Better than what it replaces in at least one number, and worse in none. An empty place counts too. */
export function isBetter(w: Worn, e: InventoryEntry): boolean {
  if (!placesOf(e).length || !canWear(e) || (e.durability !== null && e.durability <= 0)) return false;
  const s = swapOf(w, e);
  if (s.free) return true;
  if (!s.on || (HANDS.includes(s.at!) && both(e) !== both(s.on))) return false;   // another grip is another way to fight, not simply better
  return allBetter(itemNums(e), swapNums(s));
}

/** v0.42.4: is your face hidden by what you wear on your head? The portrait goes by it (heroArt). */
export const faceHidden = (inv: InventoryEntry[]): boolean => inv.some((i) => i.equipped && i.item.slot === 'head' && OVER_FACE.includes(lookKey(i.item)));

/** What the mannequin wears; with `tried`, as it would look with that piece on. */
export function outfit(w: Worn, tried?: { e: InventoryEntry; at: EquipSlot } | null): Outfit {
  const now: Worn = { ...w };
  if (tried) { const off = alsoOff(w, tried.e, tried.at); if (off) delete now[other(tried.at)]; now[tried.at] = tried.e; }
  return Object.fromEntries((Object.entries(now) as [EquipSlot, InventoryEntry][]).filter(([s, e]) => !s.startsWith('tool_') && !s.startsWith('camp_') && isDrawn(e.item)).map(([s, e]) => [s, dressed(e)])) as Outfit;
}
