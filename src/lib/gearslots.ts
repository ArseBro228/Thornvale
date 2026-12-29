// v0.39.0: which piece goes where on the hero, what fits a place, and what the mannequin wears (also while you only try a piece on).
import type { Outfit } from './dollart';
import { ammoKind, ammoOf, bundlesThatFit, NO_HOLDER, type AmmoKind } from './ammo';
import { game } from './game.svelte';
import { dressed, isDrawn, lookKey, OVER_FACE } from './gearlook';
import { __t, trObj } from './i18n/index.svelte';
import { allBetter, itemNums, linesWorth, sumNums } from './itemnums';
import { AMMO_TEXT, equipPlaces, GRIP_TEXT, pickOf, handGrip, missingReqs, TOOL_INFO, TOOL_KINDS, wearLevel, type EquipSlot, type InventoryEntry } from './types';

export const PLACE_LABEL: Record<EquipSlot, string> = trObj({
  head: 'Head', shoulders: 'Shoulders', chest: 'Chest', hands: 'Hands', belt: 'Belt', legs: 'Legs', feet: 'Feet',
  ring1: 'Ring', ring2: 'Ring', necklace: 'Necklace', artifact: 'Artifact', hand1: 'Main hand', hand2: 'Off hand', backpack: 'Backpack', mount: 'Mount',
  holder: 'Ammunition storage',
  ...Object.fromEntries(TOOL_KINDS.map((k) => [`tool_${k}`, TOOL_INFO[k].name])),
} as Record<EquipSlot, string>);
export const TOOL_PLACES = TOOL_KINDS.map((k) => `tool_${k}` as EquipSlot);
export const HANDS: EquipSlot[] = ['hand1', 'hand2'];

/** Every place a piece can be worn in. Ammunition lives in its slot, camp gear in the camp kit; quivers, bolt pouches and shot bags share one place. */
export const placesOf = (e: InventoryEntry): EquipSlot[] =>
  e.item.slot === 'tool' ? [`tool_${e.item.tool_kind}` as EquipSlot] : equipPlaces(e.item.slot);
export const placeOf = (e: InventoryEntry): EquipSlot | undefined => e.equip_slot ?? placesOf(e)[0];
export type Worn = Partial<Record<EquipSlot, InventoryEntry>>;
export const wornOf = (inv: InventoryEntry[]): Worn => Object.fromEntries(inv.filter((i) => i.equipped && placeOf(i)).map((i) => [placeOf(i), i]));

/** v0.44.1: how much of a kind of ammunition the hero carries and can carry (ammo_holds() on the server), and in what. */
export function ammoStore(kind: AmmoKind): { carried: number; holds: number; worn?: InventoryEntry } {
  const me = game.me!, worn = me.inventory.find((e) => e.equipped && e.equip_slot === 'holder' && e.item.ammo_kind === kind);
  return { carried: (me.quiver ?? []).reduce((n, a) => (ammoKind(a.id) === kind ? n + a.qty : n), 0), holds: worn?.item.holds ?? NO_HOLDER, worn };
}
/** How many more bundles of this ammunition may be bought or made; Infinity for anything else. */
export function bundleRoom(id: string): number {
  const t = game.arrowTypes[id];
  if (!t) return Infinity;
  const s = ammoStore(t.ammo_kind ?? ammoKind(id));
  return bundlesThatFit(s.holds, s.carried, t.ammo ?? 1);
}

const grip = (e?: InventoryEntry) => (e ? handGrip(e.item, game.weaponTypes, Boolean(game.me?.gear?.titan)) : null);
const both = (e?: InventoryEntry) => ['two', 'bow'].includes(grip(e) ?? '');
export const oneHanded = (e: InventoryEntry): boolean => e.item.slot === 'shield' || (e.item.slot === 'weapon' && grip(e) === 'one');
const other = (s: EquipSlot): EquipSlot => (s === 'hand1' ? 'hand2' : 'hand1');
/** A two-hander in one hand also fills the other one. */
export const heldBy = (w: Worn, s: EquipSlot): InventoryEntry | undefined => (HANDS.includes(s) && !w[s] && both(w[other(s)]) ? w[other(s)] : undefined);
/** Mirrors hands_clash(): may these two not be held together? A pistol goes with a pistol, a shield or a grimoire; two weapons that shoot take one kind of ammunition. */
function clash(a: InventoryEntry, b: InventoryEntry): boolean {
  if (both(a) || both(b)) return true;
  const pistol = (x: InventoryEntry) => x.item.wtype === 'pistol', beside = (x: InventoryEntry) => pistol(x) || x.item.slot === 'shield' || x.item.wtype === 'grimoire';
  if ((pistol(a) && !beside(b)) || (pistol(b) && !beside(a))) return true;
  const ka = ammoOf(a.item.wtype), kb = ammoOf(b.item.wtype);
  return !!ka && !!kb && ka !== kb;
}
/** An empty hand that a piece cannot take, for what the other one holds. */
const blocked = (w: Worn, e: InventoryEntry, s: EquipSlot): boolean => HANDS.includes(s) && !!w[other(s)] && clash(e, w[other(s)]!);
/** What else has to come off when a piece goes into this hand. */
export const alsoOff = (w: Worn, e: InventoryEntry, s: EquipSlot): InventoryEntry | undefined => {
  const o = HANDS.includes(s) ? w[other(s)] : undefined;
  return o && (both(e) || clash(e, o)) ? o : undefined;
};
/**
 * Where a piece goes when nothing else is said: a free place first, else the place of the one it is measured with (of two rings the weaker). A second
 * weapon takes the free hand only when that gives more than the place of the first one: both strike as one.
 */
export function bestPlace(w: Worn, e: InventoryEntry): EquipSlot | undefined {
  const s = swapOf(w, e), open = both(e) ? undefined : placesOf(e).find((p) => !w[p] && !heldBy(w, p) && !blocked(w, e, p));
  if (!open || open === s.at) return s.at;
  const worth = (x: Swap) => linesWorth(swapDiff(w, e, x), game.me!.character.level);
  return worth(swapOf(w, e, open)) < worth(s) ? s.at : open;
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
/** A grimoire lies in a hand like a weapon, but does not strike. */
const kindOf = (e: InventoryEntry) => (e.item.wtype === 'grimoire' ? 'grimoire' : e.item.slot);
/**
 * v0.40.7: the worn piece a new one is measured with, wherever the game compares them (bag, item card, auction house): of the same
 * kind, and with two weapons or two rings the weaker one. `null`: nothing of that kind is worn.
 */
export function against(w: Worn, e: InventoryEntry): { at: EquipSlot; on: InventoryEntry } | null {
  const lvl = game.me!.character.level;
  const all = placesOf(e).flatMap((at) => { const on = w[at]; return on && kindOf(on) === kindOf(e) ? [{ at, on, n: linesWorth(itemNums(on), lvl) }] : []; });
  return all.sort((a, b) => a.n - b.n)[0] ?? null;
}
/** What a new piece takes the place of, and with it what the item card and the shops measure it with. */
export interface Swap { at: EquipSlot | undefined; /** nothing comes off for it */ free: boolean; on: InventoryEntry | null; /** and what comes off the other hand */ also: InventoryEntry | null }
/**
 * v0.42.1: where a piece goes and what comes off for it. A free finger is a gain, not a trade with the ring on the other hand; a two-handed
 * weapon stands against both hands. Everything else is measured with `against()`: the weaker one of its kind. With `place` it goes just there.
 */
export function swapOf(w: Worn, e: InventoryEntry, place?: EquipSlot | null): Swap {
  const all = placesOf(e);
  if (!all.length) return { at: undefined, free: false, on: null, also: null };
  let at = place && all.includes(place) ? place : undefined;
  if (!at && both(e)) at = 'hand1';
  if (!at) {
    const o = against(w, e), open = all.find((s) => !w[s] && !heldBy(w, s) && !blocked(w, e, s));
    at = o && (HANDS.includes(all[0]) || !open) ? o.at : open ?? all.find((s) => heldBy(w, s)) ?? (kindOf(e) === 'grimoire' ? 'hand2' : all[0]);
  }
  const [on, also] = [...new Set([w[at] ?? heldBy(w, at), alsoOff(w, e, at)])].filter((x) => !!x);
  return { at, free: !on, on: on ?? null, also: also ?? null };
}
/** A place that is free, in words: "Your second ring finger is free". */
export function freeWords(w: Worn, s: Swap): string {
  if (s.at === 'ring1' || s.at === 'ring2') return w.ring1 || w.ring2 ? __t('Your second ring finger is free') : __t('Your ring fingers are free');
  return s.at === 'hand1' ? __t('Your main hand is free') : s.at === 'hand2' ? __t('Your off hand is free') : __t('You wear nothing there');
}

/** The attack of the ammunition of a kind the hero would shoot now (the pick, or the strongest usable): arrow_current() on the server. Null: none. */
function shotAtk(kind: AmmoKind): number | null {
  const me = game.me!, all = (me.quiver ?? []).filter((a) => a.qty > 0 && ammoKind(a.id) === kind && game.arrowTypes[a.id] && wearLevel(game.arrowTypes[a.id].min_level) <= me.character.level);
  const pick = pickOf(me, kind);
  if (!all.length) return null;
  return all.some((a) => a.id === pick) ? game.arrowTypes[pick!].atk : Math.max(...all.map((a) => game.arrowTypes[a.id].atk));
}
/** What the weapons of a pair of hands shoot, and which of them do. */
function shooting(held: InventoryEntry[]): { kind: AmmoKind; atk: number | null; shooters: InventoryEntry[] } | null {
  const shooters = held.filter((x) => ammoOf(x.item.wtype));
  if (!shooters.length) return null;
  const kind = ammoOf(shooters[0].item.wtype)!;
  return { kind, atk: shotAtk(kind), shooters };
}
/** Two in the hands that do not simply add up, as gear_info_v0110() knows them. */
function pairOf(held: InventoryEntry[]): 'dual' | 'titan' | 'grimoires' | null {
  if (held.length < 2) return null;
  if (held.every((x) => kindOf(x) === 'grimoire')) return 'grimoires';
  return held.every((x) => kindOf(x) === 'weapon') ? (held.every((x) => game.weaponTypes[x.item.wtype!]?.hands === 2) ? 'titan' : 'dual') : null;
}
/** v0.42.5: what pieces give together. The server adds up what is worn, except in the hands: two weapons strike as one with half of both, and a weapon that shoots with its ammunition. */
export function together(...all: (InventoryEntry | null | undefined)[]): Record<string, number> {
  const held = all.filter((x): x is InventoryEntry => !!x), o = sumNums(held.map(itemNums)), pair = pairOf(held), shot = shooting(held);
  let atk = o.atk ?? 0;
  if (shot) {
    atk += shot.atk === null
      ? -0.4 * shot.shooters.reduce((n, x) => n + (itemNums(x).atk ?? 0), 0)
      : shot.atk * shot.shooters.reduce((n, x) => n + (x.quality_mult ?? 1), 0);
  }
  if (pair === 'dual' || pair === 'titan') atk = (atk / 2) * (pair === 'titan' ? 1.35 : 1.05);
  if (shot || pair === 'dual' || pair === 'titan') o.atk = Math.round(atk * 100) / 100;
  if (pair === 'grimoires') o.spell_power = ((o.spell_power ?? 0) / 2) * 1.3;
  return o;
}
/** The hands before and after a swap; null for a piece that is worn elsewhere. */
const handsOf = (w: Worn, e: InventoryEntry, s: Swap): [InventoryEntry[], InventoryEntry[]] | null => {
  if (!HANDS.includes(s.at!)) return null;
  const now = HANDS.flatMap((h) => w[h] ?? []);
  return [now, [...now.filter((x) => x !== s.on && x !== s.also), e]];
};
/** What the pieces of a swap give together (a free place gives nothing). */
export const swapNums = (s: Swap): Record<string, number> => together(s.on, s.also);
/** What changes for the hero with a swap: what the piece gives less what comes off, and in the hands what both of them give then and now. */
export function swapDiff(w: Worn, e: InventoryEntry, s: Swap): Record<string, number> {
  const h = handsOf(w, e, s), now = h ? together(...h[0]) : swapNums(s), then = h ? together(...h[1]) : together(e);
  return Object.fromEntries(Object.keys({ ...now, ...then }).map((k) => [k, (then[k] ?? 0) - (now[k] ?? 0)]));
}
/** Why the attack changes by something else than the numbers of two weapons: how the hands of a swap strike, in the words of the Hero page. */
export const swapWords = (w: Worn, e: InventoryEntry, s: Swap): string[] => [...new Set((handsOf(w, e, s) ?? []).flatMap(handWords))];
function handWords(held: InventoryEntry[]): string[] {
  const shot = shooting(held), pair = pairOf(held);
  if (!shot) return pair ? [GRIP_TEXT[pair]] : [];
  if (shot.atk === null) return [AMMO_TEXT[shot.kind].empty];
  return [shot.kind === 'bolt' ? __t('Your bolts add {0} attack', [shot.atk]) : shot.kind === 'shot' ? __t('Your shot adds {0} attack', [shot.atk]) : __t('Your arrows add {0} attack', [shot.atk])];
}
/** Better than what it replaces in at least one number, and worse in none. An empty place counts too, unless the hands together get weaker. */
export function isBetter(w: Worn, e: InventoryEntry, place?: EquipSlot | null): boolean {
  if (!placesOf(e).length || !canWear(e) || (e.durability !== null && e.durability <= 0)) return false;
  const s = swapOf(w, e, place), diff = swapDiff(w, e, s);
  if (e.item.slot === 'holder') {
    // one place for three kinds: a bigger one of the same kind, or the kind the weapon shoots in place of another
    const used = game.me!.gear?.ammo_kind, on = s.on?.item, k = e.item.ammo_kind;
    if (on?.ammo_kind === k) return (e.item.holds ?? 0) > (on?.holds ?? 0);
    return on ? on.ammo_kind !== used && k === used : !used || k === used;
  }
  if (s.free) return linesWorth(diff, game.me!.character.level) >= 0;
  if (!s.on || (HANDS.includes(s.at!) && both(e) !== both(s.on))) return false;   // another grip is another way to fight, not simply better
  return allBetter(diff, {});
}

/** v0.42.4: is your face hidden by what you wear on your head? The portrait goes by it (heroArt). */
export const faceHidden = (inv: InventoryEntry[]): boolean => inv.some((i) => i.equipped && i.item.slot === 'head' && OVER_FACE.includes(lookKey(i.item)));

/** What the mannequin wears; with `tried`, as it would look with that piece on. */
export function outfit(w: Worn, tried?: { e: InventoryEntry; at: EquipSlot } | null): Outfit {
  const now: Worn = { ...w };
  if (tried) { const off = alsoOff(w, tried.e, tried.at); if (off) delete now[other(tried.at)]; now[tried.at] = tried.e; }
  return Object.fromEntries((Object.entries(now) as [EquipSlot, InventoryEntry][]).filter(([s, e]) => !s.startsWith('tool_') && !s.startsWith('camp_') && s !== 'holder' && isDrawn(e.item)).map(([s, e]) => [s, dressed(e)])) as Outfit;
}
