// v0.39.0: which piece goes where on the hero, what fits a place, and what the mannequin wears (also while you only try a piece on).
import type { Outfit } from './dollart';
import { game } from './game.svelte';
import { dressed, isDrawn } from './gearlook';
import { trObj } from './i18n/index.svelte';
import { allBetter, itemNums, linesWorth } from './itemnums';
import { equipPlaces, handGrip, missingReqs, TOOL_INFO, TOOL_KINDS, wearLevel, type EquipSlot, type InventoryEntry } from './types';

export const PLACE_LABEL: Record<EquipSlot, string> = trObj({
  head: 'Head', shoulders: 'Shoulders', chest: 'Chest', hands: 'Hands', belt: 'Belt', legs: 'Legs', feet: 'Feet',
  ring1: 'Ring', ring2: 'Ring', necklace: 'Necklace', artifact: 'Artifact', hand1: 'Main hand', hand2: 'Off hand', backpack: 'Backpack', mount: 'Mount',
  ...Object.fromEntries(TOOL_KINDS.map((k) => [`tool_${k}`, TOOL_INFO[k].name])),
} as Record<EquipSlot, string>);
export const TOOL_PLACES = TOOL_KINDS.map((k) => `tool_${k}` as EquipSlot);
const HANDS: EquipSlot[] = ['hand1', 'hand2'];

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
/**
 * v0.40.7: the worn piece a new one is measured with, wherever the game compares them (bag, item card, auction house): of the same
 * kind, and with two weapons or two rings the weaker one. `null`: nothing of that kind is worn.
 */
export function against(w: Worn, e: InventoryEntry): { at: EquipSlot; on: InventoryEntry } | null {
  const lvl = game.me!.character.level;
  const all = placesOf(e).flatMap((at) => { const on = w[at]; return on && on.item.slot === e.item.slot ? [{ at, on, n: linesWorth(itemNums(on), lvl) }] : []; });
  return all.sort((a, b) => a.n - b.n)[0] ?? null;
}
/** Better than the piece it is measured with in at least one number, and worse in none. An empty place counts too. */
export function isBetter(w: Worn, e: InventoryEntry): boolean {
  const at = placesOf(e), hand = HANDS.includes(at[0]);
  if (!at.length || !canWear(e) || (e.durability !== null && e.durability <= 0)) return false;
  const o = against(w, e);
  // An empty place: the hand it belongs in (the other one may hold a shield or a weapon), or either ring finger.
  if (hand ? !o : at.some((s) => !w[s])) return !hand || (!w[at[0]] && !heldBy(w, at[0]));
  if (!o || (hand && both(e) !== both(o.on))) return false;
  return allBetter(itemNums(e), itemNums(o.on));
}

/** What the mannequin wears; with `tried`, as it would look with that piece on. */
export function outfit(w: Worn, tried?: { e: InventoryEntry; at: EquipSlot } | null): Outfit {
  const now: Worn = { ...w };
  if (tried) { const off = alsoOff(w, tried.e, tried.at); if (off) delete now[other(tried.at)]; now[tried.at] = tried.e; }
  return Object.fromEntries((Object.entries(now) as [EquipSlot, InventoryEntry][]).filter(([s, e]) => !s.startsWith('tool_') && !s.startsWith('camp_') && isDrawn(e.item)).map(([s, e]) => [s, dressed(e)])) as Outfit;
}
