// The six hearts: rare finds of the lands, without a tier. One goes into one piece of gear and gives it an element. Mirrors the table hearts and
// the function heart_line() of 0285_hearts.sql, 0291_jewels.sql and 0381_heart_share.sql; tests/db/hearts.test.mjs compares them.
import { __t, trObj } from './i18n/index.svelte';
import { isKit, temperFamily } from './temper';
import { describeBonus, itemTier, tierPow, type BonusKey, type InventoryEntry, type ItemTemplate, type WeaponType } from './types';

export type Element = 'fire' | 'frost' | 'lightning' | 'poison' | 'shadow' | 'arcane';
/** lands: regions.terrain where it is found; weather: what doubles it. word: the last word of the piece, "Iron Sword of Rime". */
export interface Heart { id: string; element: Element; name: string; word: string; color: string; lands: string[]; weather: string[] }

export const HEARTS: Heart[] = [
  { id: 'heart_fire', element: 'fire', name: 'Live Coal', word: 'Embers', color: '#ff6a2b', lands: ['volcano', 'ash'], weather: ['heat', 'ashfall'] },
  { id: 'heart_frost', element: 'frost', name: 'Rime Shard', word: 'Rime', color: '#8fe0ff', lands: ['ice', 'mountain'], weather: ['snow', 'blizzard'] },
  { id: 'heart_lightning', element: 'lightning', name: 'Storm Glass', word: 'Thunder', color: '#ffe25a', lands: ['storm', 'highland'], weather: ['storm'] },
  { id: 'heart_poison', element: 'poison', name: 'Venom Rose', word: 'Rot', color: '#9be04a', lands: ['fungal', 'fen'], weather: ['rain'] },
  { id: 'heart_shadow', element: 'shadow', name: 'Night Pearl', word: 'Night', color: '#a06bff', lands: ['coast', 'fog', 'wither', 'cavern'], weather: ['fog'] },
  { id: 'heart_arcane', element: 'arcane', name: 'Prism Splinter', word: 'Prisms', color: '#ff8ae0', lands: ['desert', 'crystal'], weather: ['bright', 'sandstorm'] },
];
/** From a piece of the first tier to one of Heartstone (tier 13; the last tier gets a third more than that): the part of every blow a weapon deals again with its element, the resistance of armor, and what armor adds to blows of the element. */
const STRIKE = [0.04, 0.08];
const RESIST = [0.05, 0.14];
const FEED = [0.006, 0.015];
/** v0.38.3: how much of the two jewelry gets: resistance, damage. */
const JEWEL: Record<string, [number, number]> = { ring: [0, 1.4], necklace: [0.8, 0], artifact: [0.4, 0.7] };

const BY_ID = Object.fromEntries(HEARTS.map((h) => [h.id, h]));
export const heartOf = (id: string | null | undefined): Heart | null => (id ? BY_ID[id] ?? null : null);

const big = (slot: string) => ['chest', 'legs', 'shield'].includes(slot);
type Piece = Pick<ItemTemplate, 'slot' | 'wtype' | 'armor_type' | 'min_level'>;
/** Weapons, shields, armor and jewelry; not the tools, belts and backpacks (v0.38.5), which take a temper too. */
export const takesHeart = (t: Pick<ItemTemplate, 'slot' | 'wtype' | 'armor_type'>): boolean => temperFamily(t) !== null && !isKit(t);
/** The lines a heart gives this piece, and how much. */
export function heartLines(h: Heart | null, t: Piece, types: Record<string, WeaponType>): [BonusKey, number][] {
  if (!h || !takesHeart(t)) return [];
  const at = ([lo, hi]: number[], x: number) => Math.round((lo + ((hi - lo) * (tierPow(itemTier(t as ItemTemplate)) - 1)) / 9) * x * 10000) / 10000;
  if (t.slot === 'weapon') return [[`strike:${h.element}`, at(STRIKE, types[t.wtype ?? '']?.hands === 2 ? 1 : 0.6)]];
  const j = JEWEL[t.slot];
  if (j) return [...(j[0] ? [[`res_${h.element}`, at(RESIST, j[0])] as [BonusKey, number]] : []), ...(j[1] ? [[`dmg_${h.element}`, at(FEED, j[1])] as [BonusKey, number]] : [])];
  const x = big(t.slot) ? 1 : 0.5;
  return [[`res_${h.element}`, at(RESIST, x)], [`dmg_${h.element}`, at(FEED, x)]];
}
export const heartText = (h: Heart | null, t: Piece, types: Record<string, WeaponType>): string => heartLines(h, t, types).map(([k, v]) => describeBonus(k, v)).join(', ');

const NAME: Record<string, string> = trObj({
  heart_fire: 'Live Coal', heart_frost: 'Rime Shard', heart_lightning: 'Storm Glass', heart_poison: 'Venom Rose', heart_shadow: 'Night Pearl', heart_arcane: 'Prism Splinter',
});
export const heartName = (h: Heart): string => NAME[h.id] ?? h.name;
/** The last word of a name as a phrase of its own; lib/i18n puts it after a translated name. */
export const HEART_OF: Record<string, string> = trObj({
  Embers: 'Heart of Embers', Rime: 'Heart of Rime', Thunder: 'Heart of Thunder', Rot: 'Heart of Rot', Night: 'Heart of Night', Prisms: 'Heart of Prisms',
});
/** Of an item the hero (or somebody else) has: its heart and what it gives, for the item cards. */
export function heartOn(e: Pick<InventoryEntry, 'heart' | 'heart_bonus'>): { h: Heart; name: string; color: string; text: string } | null {
  const h = heartOf(e.heart);
  if (!h) return null;
  return { h, name: heartName(h), color: h.color, text: Object.entries(e.heart_bonus ?? {}).sort(([a], [b]) => (a < b ? 1 : -1)).map(([k, v]) => describeBonus(k as BonusKey, Number(v))).join(', ') };
}

/** ", and Rime Shard one time in two": what dismantling may give back. */
export const heartSaved = (e: Pick<InventoryEntry, 'heart'>): string => { const h = heartOf(e.heart); return h ? __t(', and {0} one time in two', [heartName(h)]) : ''; };

// ---- where they are found ----
/** The heart of a land, by its terrain; the open sea (no land at all) has pearls. */
export const heartOfLand = (terrain: string | null | undefined): Heart | null => HEARTS.find((h) => h.lands.includes(terrain ?? 'coast')) ?? null;
/** How often a monster carries the heart of its land. Mirrors heart_kill_chance(). */
export const heartKill = (kind: string): number => (kind === 'boss' ? 0.25 : kind === 'aggressive' ? 0.02 : 0.01);
/** The lands of a heart, in words. */
export const HEART_LANDS: Record<Element, string> = trObj({
  fire: 'volcanoes and ash lands', frost: 'ice and mountains', lightning: 'storm lands and highlands', poison: 'fungus woods and fens', shadow: 'coasts, the open sea, fog, withered lands and caverns', arcane: 'deserts and crystal lands',
});
export const HEART_WEATHER: Record<Element, string> = trObj({
  fire: 'in a heatwave or ashfall', frost: 'in snow or a blizzard', lightning: 'in a thunderstorm', poison: 'in the rain', shadow: 'in fog', arcane: 'under bright skies or in a sandstorm',
});
/** The color of a material on lists: a heart has its own. */
export const resTint = (r: { id: string; kind: string } | undefined, tints: Record<string, string>): string => heartOf(r?.id)?.color ?? tints[r?.kind ?? ''] ?? 'var(--muted)';
