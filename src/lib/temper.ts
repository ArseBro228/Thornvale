// v0.36.4: the temper of a piece. Its body says how strong it is (the tier), the temper what it is like: a metal, a wood or a leather of any tier,
// each with a nature of its own. Mirrors the table tempers and the functions temper_*() of 0273_temper.sql; tests/db/temper.test.mjs compares them.
import { __t, trObj } from './i18n/index.svelte';
import { describeBonus, itemTier, METAL_COLOR, tierName, type BonusKey, type InventoryEntry, type ItemTemplate, type WeaponType } from './types';

export type TemperFamily = 'ingot' | 'plank' | 'leather';
type Line = [BonusKey, number, number];
/** w: what it gives a weapon, a: armor, s: a shield (when it is not what armor gets). From a piece of the first tier to one of the last. */
export interface Temper { id: string; family: TemperFamily; tier: number; word: string; w: Line; a?: Line; s?: Line }

export const TEMPERS: Temper[] = [
  { id: 'ingot_1', family: 'ingot', tier: 1, word: 'Lively', w: ['speed', 0.04, 0.10], a: ['mregen', 0.0024, 0.006] },
  { id: 'ingot_2', family: 'ingot', tier: 2, word: 'Honest', w: ['acc', 0.03, 0.08], a: ['def_pct', 0.02, 0.048] },
  { id: 'ingot_3', family: 'ingot', tier: 3, word: 'Pure', w: ['undead:dmg', 0.08, 0.20], a: ['tenacity', 0.03, 0.075] },
  { id: 'ingot_4', family: 'ingot', tier: 4, word: 'Heavy', w: ['combo:crack', 0.15, 0.40], a: ['res_physical', 0.009, 0.022], s: ['block', 0.015, 0.04] },
  { id: 'ingot_5', family: 'ingot', tier: 5, word: 'True', w: ['crit', 0.02, 0.06], a: ['dodge', 0.009, 0.022] },
  { id: 'ingot_6', family: 'ingot', tier: 6, word: 'Angry', w: ['first_strike', 0.08, 0.20], a: ['hurt:dmg', 0.03, 0.075] },
  { id: 'ingot_7', family: 'ingot', tier: 7, word: 'Barbed', w: ['pen', 0.03, 0.08], a: ['thorns', 0.012, 0.03] },
  { id: 'ingot_8', family: 'ingot', tier: 8, word: 'Hungry', w: ['lifesteal', 0.02, 0.05], a: ['regen', 0.001, 0.0025] },
  { id: 'ingot_9', family: 'ingot', tier: 9, word: 'Swift', w: ['double', 0.03, 0.08], a: ['speed', 0.012, 0.03] },
  { id: 'ingot_10', family: 'ingot', tier: 10, word: 'Living', w: ['living', 0.006, 0.014], a: ['hp_pct', 0.016, 0.04] },
  { id: 'plank_1', family: 'plank', tier: 1, word: 'Light', w: ['speed', 0.04, 0.10] },
  { id: 'plank_2', family: 'plank', tier: 2, word: 'Stout', w: ['acc', 0.03, 0.08] },
  { id: 'plank_3', family: 'plank', tier: 3, word: 'Springy', w: ['first_strike', 0.08, 0.20] },
  { id: 'plank_4', family: 'plank', tier: 4, word: 'Patient', w: ['crit_dmg', 0.06, 0.18] },
  { id: 'plank_5', family: 'plank', tier: 5, word: 'Stubborn', w: ['pen', 0.03, 0.08] },
  { id: 'plank_6', family: 'plank', tier: 6, word: 'Warm', w: ['regen', 0.003, 0.008] },
  { id: 'plank_7', family: 'plank', tier: 7, word: 'Wild', w: ['ally_dmg', 0.05, 0.14] },
  { id: 'plank_8', family: 'plank', tier: 8, word: 'Pale', w: ['spen', 0.03, 0.08] },
  { id: 'plank_9', family: 'plank', tier: 9, word: 'Deep', w: ['mana_pct', 0.05, 0.12] },
  { id: 'plank_10', family: 'plank', tier: 10, word: 'Kind', w: ['heal_pow', 0.04, 0.12] },
  { id: 'leather_1', family: 'leather', tier: 1, word: 'Patched', w: ['gold_pct', 0.03, 0.08], a: ['gold_pct', 0.016, 0.04] },
  { id: 'leather_2', family: 'leather', tier: 2, word: 'Nimble', w: ['speed', 0.04, 0.10], a: ['dodge', 0.009, 0.022] },
  { id: 'leather_3', family: 'leather', tier: 3, word: 'Weathered', w: ['mregen', 0.004, 0.012], a: ['tenacity', 0.03, 0.075] },
  { id: 'leather_4', family: 'leather', tier: 4, word: 'Padded', w: ['hp_pct', 0.02, 0.05], a: ['hp_pct', 0.016, 0.04] },
  { id: 'leather_5', family: 'leather', tier: 5, word: 'Scaly', w: ['crit', 0.02, 0.06], a: ['first:taken', -0.03, -0.075] },
  { id: 'leather_6', family: 'leather', tier: 6, word: 'Hot', w: ['hurt:dmg', 0.06, 0.16], a: ['hurt:dmg', 0.03, 0.075] },
  { id: 'leather_7', family: 'leather', tier: 7, word: 'Bristly', w: ['spen', 0.03, 0.08], a: ['thorns', 0.012, 0.03] },
  { id: 'leather_8', family: 'leather', tier: 8, word: 'Sated', w: ['kill:heal', 0.02, 0.06], a: ['kill:heal', 0.009, 0.022] },
  { id: 'leather_9', family: 'leather', tier: 9, word: 'Towering', w: ['mana_pct', 0.05, 0.12], a: ['start:shield', 0.012, 0.03] },
  { id: 'leather_10', family: 'leather', tier: 10, word: 'Faithful', w: ['heal_pow', 0.04, 0.12], a: ['ally_dmg', 0.018, 0.045] },
];
const BY_ID = Object.fromEntries(TEMPERS.map((t) => [t.id, t]));
export const temperOf = (id: string | null | undefined): Temper | null => (id ? BY_ID[id] ?? null : null);

/** A nature as a noun, because in many languages the bare word needs to know what it stands beside. */
const NATURE: Record<string, string> = trObj({
  Lively: 'Lively temper', Honest: 'Honest temper', Pure: 'Pure temper', Heavy: 'Heavy temper', True: 'True temper', Angry: 'Angry temper', Barbed: 'Barbed temper', Hungry: 'Hungry temper', Swift: 'Swift temper', Living: 'Living temper',
  Light: 'Light temper', Stout: 'Stout temper', Springy: 'Springy temper', Patient: 'Patient temper', Stubborn: 'Stubborn temper', Warm: 'Warm temper', Wild: 'Wild temper', Pale: 'Pale temper', Deep: 'Deep temper', Kind: 'Kind temper',
  Patched: 'Patched temper', Nimble: 'Nimble temper', Weathered: 'Weathered temper', Padded: 'Padded temper', Scaly: 'Scaly temper', Hot: 'Hot temper', Bristly: 'Bristly temper', Sated: 'Sated temper', Towering: 'Towering temper', Faithful: 'Faithful temper',
});
export const natureName = (word: string): string => NATURE[word] ?? word;

/** The short names of the materials, for swatches: metals carry the names of the tiers. */
const WOOD: Record<number, string> = trObj({ 1: 'Birch', 2: 'Oak', 3: 'Ash', 4: 'Yew', 5: 'Ironwood', 6: 'Emberpine', 7: 'Elderthorn', 8: 'Ghostbark', 9: 'Skyroot', 10: 'Heartwood' });
const HIDE: Record<number, string> = trObj({ 1: 'Scrap Leather', 2: 'Light Leather', 3: 'Tough Leather', 4: 'Heavy Leather', 5: 'Scaled Leather', 6: 'Drake Leather', 7: 'Thornbeast Leather', 8: 'Wyrm Leather', 9: 'Titan Leather', 10: 'Heartbeast Leather' });
export const WOOD_COLOR = ['#dccca8', '#a8743c', '#c4aa79', '#b7632f', '#7a736b', '#c6552d', '#71803f', '#cdd2cf', '#5e94aa', '#ab3c4b'];
export const LEATHER_COLOR = ['#b39872', '#cf9f63', '#8d6440', '#5f4634', '#5b8a78', '#b8472f', '#69793b', '#59509a', '#8fa3ab', '#b1405c'];
export type BodyFamily = TemperFamily | 'herb';
export const matColor = (family: BodyFamily, tier: number): string => (family === 'plank' ? WOOD_COLOR : family === 'leather' ? LEATHER_COLOR : METAL_COLOR)[Math.min(10, Math.max(1, tier)) - 1];
export const matName = (family: BodyFamily, tier: number): string => (family === 'plank' ? WOOD[tier] : family === 'leather' ? HIDE[tier] : tierName(tier));
export const familyName = (f: TemperFamily) => (f === 'ingot' ? __t('metal') : f === 'plank' ? __t('wood') : __t('leather'));

const WOODEN = ['bow', 'crossbow', 'deck', 'lute', 'qstaff', 'quill', 'staff', 'totem', 'wand'];
const BODY = ['head', 'shoulders', 'chest', 'hands', 'legs', 'feet'];
type Piece = Pick<ItemTemplate, 'slot' | 'wtype' | 'armor_type' | 'min_level'>;
/** What a piece takes its temper from; null when it takes none (robes, jewelry, tools). */
export function temperFamily(t: Pick<ItemTemplate, 'slot' | 'wtype' | 'armor_type'>): TemperFamily | null {
  if (t.slot === 'weapon') return !t.wtype ? null : WOODEN.includes(t.wtype) ? 'plank' : t.wtype === 'grimoire' ? 'leather' : 'ingot';
  if (t.slot === 'shield') return 'ingot';
  if (BODY.includes(t.slot)) return t.armor_type === 'heavy' ? 'ingot' : t.armor_type === 'light' || t.armor_type === 'medium' ? 'leather' : null;
  return null;
}
const big = (slot: string) => ['weapon', 'shield', 'chest', 'legs'].includes(slot);
export const temperUnits = (t: Piece): number => itemTier(t as ItemTemplate) * (big(t.slot) ? 2 : 1);
const FEE = [4, 21, 52, 84, 117, 150, 186, 243, 310, 382];
export const temperFee = (t: Piece): number => Math.ceil(FEE[itemTier(t as ItemTemplate) - 1] * (big(t.slot) ? 1 : 0.5));
/** The line a temper gives this piece, and how much. */
export function temperLine(m: Temper | null, t: Piece, types: Record<string, WeaponType>): [BonusKey, number] | null {
  if (!m || m.family !== temperFamily(t)) return null;
  const line = t.slot === 'weapon' ? m.w : t.slot === 'shield' ? m.s ?? m.a : m.a;
  if (!line) return null;
  const x = t.slot === 'weapon' ? (types[t.wtype ?? '']?.hands === 2 ? 1 : 0.6) : big(t.slot) ? 1 : 0.5;
  return [line[0], Math.round((line[1] + ((line[2] - line[1]) * (itemTier(t as ItemTemplate) - 1)) / 9) * x * 10000) / 10000];
}
export const temperText = (m: Temper | null, t: Piece, types: Record<string, WeaponType>): string => {
  const l = temperLine(m, t, types);
  return l ? describeBonus(l[0], l[1]).replace(/\s*\([^()]*\)$/, '') : ''; // without the explanation in brackets
};
/** Of an item the hero (or somebody else) has: its temper and what it gives, for the item cards. */
export function temperOn(e: Pick<InventoryEntry, 'temper' | 'temper_bonus'>): { m: Temper; name: string; color: string; text: string } | null {
  const m = temperOf(e.temper);
  if (!m) return null;
  return { m, name: natureName(m.word), color: matColor(m.family, m.tier), text: Object.entries(e.temper_bonus ?? {}).map(([k, v]) => describeBonus(k as BonusKey, Number(v))).join(', ') };
}
/** Tempered gear at a glance. */
export const temperTip = (m: Temper): string => __t('{0} ({1})', [natureName(m.word), matName(m.family, m.tier)]);
