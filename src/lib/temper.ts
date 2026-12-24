// v0.36.4: the temper of a piece. Its body says how strong it is (the tier), the temper what it is like: a metal, a wood, a leather or (v0.37.4) a cloth of any tier,
// each with a nature of its own. For jewelry (v0.38.3) it is a second stone, a cut gem, for a tool (v0.38.5) the wood of its handle, for a belt or a backpack its lining. Mirrors the
// table tempers and the functions temper_*() of 0273_temper.sql, 0277, 0282, 0291 and 0293; tests/db/temper.test.mjs compares them.
import { mixed } from './artkit';
import { __t, trObj } from './i18n/index.svelte';
import { BONUS_INFO, describeBonus, itemTier, METAL_COLOR, tierName, tierPow, type BonusKey, type InventoryEntry, type ItemTemplate, type WeaponType, type WORK_KEYS } from './types';

type WorkKey = (typeof WORK_KEYS)[number];

export type TemperFamily = 'ingot' | 'plank' | 'leather' | 'cloth' | 'cutgem';
type Line = [BonusKey, number, number];
/** w: what it gives a weapon (cloth goes into none), a: armor or jewelry, s: a shield (when it is not what armor gets). From a piece of the first tier to one of Heartstone (tier 13); the last tier gets a third more than that. */
export interface Temper { id: string; family: TemperFamily; tier: number; word: string; w?: Line; a?: Line; s?: Line; /** v0.38.5: a handle: how much of a rolled work line of that tier it gives. */ work?: Partial<Record<WorkKey, number>> }

export const TEMPERS: Temper[] = [
  { id: 'ingot_1', family: 'ingot', tier: 1, word: 'Lively', w: ['speed', 0.04, 0.10], a: ['mregen', 0.0024, 0.006] },
  { id: 'ingot_2', family: 'ingot', tier: 2, word: 'Honest', w: ['acc', 0.03, 0.08], a: ['def_pct', 0.02, 0.048] },
  { id: 'ingot_3', family: 'ingot', tier: 3, word: 'Pure', w: ['undead:dmg', 0.08, 0.20], a: ['tenacity', 0.03, 0.075] },
  { id: 'ingot_4', family: 'ingot', tier: 4, word: 'Heavy', w: ['combo:crack', 0.15, 0.40], a: ['res_physical', 0.009, 0.022], s: ['block', 0.015, 0.04] },
  { id: 'ingot_5', family: 'ingot', tier: 5, word: 'True', w: ['crit', 0.02, 0.06], a: ['dodge', 0.009, 0.022] },
  { id: 'ingot_6', family: 'ingot', tier: 6, word: 'Angry', w: ['first_strike', 0.08, 0.20], a: ['hurt:dmg', 0.03, 0.075] },
  { id: 'ingot_7', family: 'ingot', tier: 7, word: 'Barbed', w: ['pen', 0.03, 0.08], a: ['thorns', 0.012, 0.03] },
  { id: 'ingot_11', family: 'ingot', tier: 8, word: 'Merciless', w: ['lo:dmg', 0.08, 0.2], a: ['lo:taken', -0.03, -0.075] },
  { id: 'ingot_8', family: 'ingot', tier: 9, word: 'Hungry', w: ['lifesteal', 0.02, 0.05], a: ['regen', 0.001, 0.0025] },
  { id: 'ingot_12', family: 'ingot', tier: 10, word: 'Moonlit', w: ['night:dmg', 0.06, 0.15], a: ['night:taken', -0.02, -0.05] },
  { id: 'ingot_9', family: 'ingot', tier: 11, word: 'Swift', w: ['double', 0.03, 0.08], a: ['speed', 0.012, 0.03] },
  { id: 'ingot_13', family: 'ingot', tier: 12, word: 'Radiant', w: ['hi:dmg', 0.05, 0.13], a: ['full:taken', -0.03, -0.075] },
  { id: 'ingot_10', family: 'ingot', tier: 13, word: 'Living', w: ['living', 0.006, 0.014], a: ['hp_pct', 0.016, 0.04] },
  { id: 'ingot_14', family: 'ingot', tier: 14, word: 'Proud', w: ['broke:dmg', 0.08, 0.2], a: ['gold_pct', 0.016, 0.04], s: ['block', 0.015, 0.04] },
  { id: 'ingot_15', family: 'ingot', tier: 15, word: 'Steadfast', w: ['late:dmg', 0.06, 0.16], a: ['late:taken', -0.02, -0.05] },
  { id: 'ingot_16', family: 'ingot', tier: 16, word: 'Primal', w: ['crit_dmg', 0.08, 0.2], a: ['hp_pct', 0.016, 0.04] },
  { id: 'ingot_17', family: 'ingot', tier: 17, word: 'Shrouded', w: ['stun:dmg', 0.1, 0.25], a: ['dodge', 0.009, 0.022] },
  { id: 'ingot_18', family: 'ingot', tier: 18, word: 'Titanic', w: ['ramp:dmg', 0.008, 0.02], a: ['near:taken', -0.018, -0.042] },
  { id: 'plank_1', family: 'plank', tier: 1, word: 'Light', w: ['speed', 0.04, 0.10], work: { w_speed: 0.8 } },
  { id: 'plank_2', family: 'plank', tier: 2, word: 'Stout', w: ['acc', 0.03, 0.08], work: { w_steady: 0.8 } },
  { id: 'plank_3', family: 'plank', tier: 3, word: 'Springy', w: ['first_strike', 0.08, 0.20], work: { w_speed: 0.5, w_steady: 0.5 } },
  { id: 'plank_4', family: 'plank', tier: 4, word: 'Patient', w: ['crit_dmg', 0.06, 0.18], work: { w_finesse: 0.8 } },
  { id: 'plank_5', family: 'plank', tier: 5, word: 'Stubborn', w: ['pen', 0.03, 0.08], work: { w_yield: 0.8 } },
  { id: 'plank_6', family: 'plank', tier: 6, word: 'Warm', w: ['regen', 0.003, 0.008], work: { w_learn: 0.8 } },
  { id: 'plank_7', family: 'plank', tier: 7, word: 'Wild', w: ['ally_dmg', 0.05, 0.14], work: { w_speed: 0.5, w_yield: 0.5 } },
  { id: 'plank_11', family: 'plank', tier: 8, word: 'Crisp', w: ['crit', 0.02, 0.06], work: { w_speed: 0.5, w_finesse: 0.5 } },
  { id: 'plank_8', family: 'plank', tier: 9, word: 'Pale', w: ['spen', 0.03, 0.08], work: { w_learn: 0.5, w_finesse: 0.5 } },
  { id: 'plank_12', family: 'plank', tier: 10, word: 'Dreaming', w: ['mregen', 0.004, 0.012], work: { w_learn: 0.5, w_speed: 0.5 } },
  { id: 'plank_9', family: 'plank', tier: 11, word: 'Deep', w: ['mana_pct', 0.05, 0.12], work: { w_yield: 0.5, w_finesse: 0.5 } },
  { id: 'plank_13', family: 'plank', tier: 12, word: 'Bright', w: ['hi:dmg', 0.05, 0.13], work: { w_learn: 0.5, w_yield: 0.5 } },
  { id: 'plank_10', family: 'plank', tier: 13, word: 'Kind', w: ['heal_pow', 0.04, 0.12], work: { w_learn: 0.5, w_steady: 0.5 } },
  { id: 'plank_14', family: 'plank', tier: 14, word: 'Noble', w: ['combo:dmg', 0.04, 0.12], work: { w_steady: 0.5, w_finesse: 0.5 } },
  { id: 'plank_15', family: 'plank', tier: 15, word: 'Thorny', w: ['broke:dmg', 0.08, 0.2], work: { w_yield: 0.5, w_steady: 0.5 } },
  { id: 'plank_16', family: 'plank', tier: 16, word: 'Hollow', w: ['lifesteal', 0.02, 0.05], work: { w_speed: 0.37, w_yield: 0.37, w_finesse: 0.37 } },
  { id: 'plank_17', family: 'plank', tier: 17, word: 'Glowing', w: ['night:dmg', 0.06, 0.15], work: { w_learn: 0.37, w_steady: 0.37, w_finesse: 0.37 } },
  { id: 'plank_18', family: 'plank', tier: 18, word: 'Final', w: ['lo:dmg', 0.08, 0.2], work: { w_speed: 0.37, w_yield: 0.37, w_steady: 0.37 } },
  { id: 'leather_1', family: 'leather', tier: 1, word: 'Patched', w: ['gold_pct', 0.03, 0.08], a: ['gold_pct', 0.016, 0.04] },
  { id: 'leather_2', family: 'leather', tier: 2, word: 'Nimble', w: ['speed', 0.04, 0.10], a: ['dodge', 0.009, 0.022] },
  { id: 'leather_3', family: 'leather', tier: 3, word: 'Weathered', w: ['mregen', 0.004, 0.012], a: ['tenacity', 0.03, 0.075] },
  { id: 'leather_4', family: 'leather', tier: 4, word: 'Padded', w: ['hp_pct', 0.02, 0.05], a: ['hp_pct', 0.016, 0.04] },
  { id: 'leather_5', family: 'leather', tier: 5, word: 'Scaly', w: ['crit', 0.02, 0.06], a: ['first:taken', -0.03, -0.075] },
  { id: 'leather_6', family: 'leather', tier: 6, word: 'Hot', w: ['hurt:dmg', 0.06, 0.16], a: ['hurt:dmg', 0.03, 0.075] },
  { id: 'leather_7', family: 'leather', tier: 7, word: 'Bristly', w: ['spen', 0.03, 0.08], a: ['thorns', 0.012, 0.03] },
  { id: 'leather_11', family: 'leather', tier: 8, word: 'Shaggy', w: ['state:dmg', 0.05, 0.13], a: ['full:taken', -0.03, -0.075] },
  { id: 'leather_8', family: 'leather', tier: 9, word: 'Sated', w: ['kill:heal', 0.02, 0.06], a: ['kill:heal', 0.009, 0.022] },
  { id: 'leather_12', family: 'leather', tier: 10, word: 'Stealthy', w: ['crit_dmg', 0.06, 0.18], a: ['first_strike', 0.03, 0.075] },
  { id: 'leather_9', family: 'leather', tier: 11, word: 'Towering', w: ['mana_pct', 0.05, 0.12], a: ['start:shield', 0.012, 0.03] },
  { id: 'leather_13', family: 'leather', tier: 12, word: 'Soaring', w: ['far:dmg', 0.05, 0.12], a: ['far:taken', -0.02, -0.05] },
  { id: 'leather_10', family: 'leather', tier: 13, word: 'Faithful', w: ['heal_pow', 0.04, 0.12], a: ['ally_dmg', 0.018, 0.045] },
  { id: 'leather_14', family: 'leather', tier: 14, word: 'Massive', w: ['hp_pct', 0.02, 0.05], a: ['def_pct', 0.02, 0.048] },
  { id: 'leather_15', family: 'leather', tier: 15, word: 'Fiery', w: ['combo:dmg', 0.04, 0.12], a: ['combo:dmg', 0.015, 0.035] },
  { id: 'leather_16', family: 'leather', tier: 16, word: 'Tidal', w: ['regen', 0.003, 0.008], a: ['regen', 0.001, 0.0025] },
  { id: 'leather_17', family: 'leather', tier: 17, word: 'Ghostly', w: ['spen', 0.03, 0.08], a: ['dodge', 0.009, 0.022] },
  { id: 'leather_18', family: 'leather', tier: 18, word: 'Unbroken', w: ['tenacity', 0.08, 0.2], a: ['near:taken', -0.018, -0.042] },
  { id: 'cloth_1', family: 'cloth', tier: 1, word: 'Homely', a: ['mregen', 0.0024, 0.006] },
  { id: 'cloth_2', family: 'cloth', tier: 2, word: 'Airy', a: ['speed', 0.012, 0.03] },
  { id: 'cloth_3', family: 'cloth', tier: 3, word: 'Snug', a: ['hp_pct', 0.016, 0.04] },
  { id: 'cloth_4', family: 'cloth', tier: 4, word: 'Smooth', a: ['dodge', 0.009, 0.022] },
  { id: 'cloth_5', family: 'cloth', tier: 5, word: 'Restful', a: ['mana_pct', 0.02, 0.048] },
  { id: 'cloth_6', family: 'cloth', tier: 6, word: 'Starry', a: ['night:dmg', 0.024, 0.06] },
  { id: 'cloth_7', family: 'cloth', tier: 7, word: 'Stately', a: ['start:shield', 0.012, 0.03] },
  { id: 'cloth_11', family: 'cloth', tier: 8, word: 'Chilly', a: ['state:dmg', 0.02, 0.05] },
  { id: 'cloth_8', family: 'cloth', tier: 9, word: 'Dusky', a: ['spen', 0.012, 0.03] },
  { id: 'cloth_12', family: 'cloth', tier: 10, word: 'Silent', a: ['first_strike', 0.03, 0.075] },
  { id: 'cloth_9', family: 'cloth', tier: 11, word: 'Lofty', a: ['far:taken', -0.02, -0.05] },
  { id: 'cloth_13', family: 'cloth', tier: 12, word: 'Sunny', a: ['hi:dmg', 0.02, 0.05] },
  { id: 'cloth_10', family: 'cloth', tier: 13, word: 'Devoted', a: ['heal_pow', 0.016, 0.045] },
  { id: 'cloth_14', family: 'cloth', tier: 14, word: 'Kingly', a: ['ally_dmg', 0.018, 0.045] },
  { id: 'cloth_15', family: 'cloth', tier: 15, word: 'Ancient', a: ['combo:dmg', 0.015, 0.035] },
  { id: 'cloth_16', family: 'cloth', tier: 16, word: 'Flowing', a: ['ramp:dmg', 0.003, 0.0075] },
  { id: 'cloth_17', family: 'cloth', tier: 17, word: 'Shaded', a: ['lo:taken', -0.03, -0.075] },
  { id: 'cloth_18', family: 'cloth', tier: 18, word: 'Endless', a: ['late:dmg', 0.024, 0.06] },
  { id: 'cutgem_1', family: 'cutgem', tier: 1, word: 'Clear', a: ['mregen', 0.0024, 0.006] },
  { id: 'cutgem_2', family: 'cutgem', tier: 2, word: 'Golden', a: ['regen', 0.001, 0.0025] },
  { id: 'cutgem_3', family: 'cutgem', tier: 3, word: 'Lucky', a: ['gold_pct', 0.02, 0.05] },
  { id: 'cutgem_4', family: 'cutgem', tier: 4, word: 'Crimson', a: ['kill:heal', 0.009, 0.022] },
  { id: 'cutgem_5', family: 'cutgem', tier: 5, word: 'Calm', a: ['mana_pct', 0.02, 0.048] },
  { id: 'cutgem_6', family: 'cutgem', tier: 6, word: 'Dreamy', a: ['night:dmg', 0.024, 0.06] },
  { id: 'cutgem_7', family: 'cutgem', tier: 7, word: 'Keen', a: ['crit', 0.008, 0.02] },
  { id: 'cutgem_11', family: 'cutgem', tier: 8, word: 'Icy', a: ['state:dmg', 0.02, 0.05] },
  { id: 'cutgem_8', family: 'cutgem', tier: 9, word: 'Bottomless', a: ['spen', 0.012, 0.03] },
  { id: 'cutgem_12', family: 'cutgem', tier: 10, word: 'Twilit', a: ['double', 0.01, 0.026] },
  { id: 'cutgem_9', family: 'cutgem', tier: 11, word: 'Stormy', a: ['crit_dmg', 0.024, 0.06] },
  { id: 'cutgem_13', family: 'cutgem', tier: 12, word: 'Blazing', a: ['hi:dmg', 0.02, 0.05] },
  { id: 'cutgem_10', family: 'cutgem', tier: 13, word: 'Beating', a: ['hp_pct', 0.016, 0.04] },
  { id: 'cutgem_14', family: 'cutgem', tier: 14, word: 'Regal', a: ['ally_dmg', 0.018, 0.045] },
  { id: 'cutgem_15', family: 'cutgem', tier: 15, word: 'Flawless', a: ['tenacity', 0.03, 0.075] },
  { id: 'cutgem_16', family: 'cutgem', tier: 16, word: 'Soothing', a: ['heal_pow', 0.016, 0.045] },
  { id: 'cutgem_17', family: 'cutgem', tier: 17, word: 'Eclipsed', a: ['lo:dmg', 0.03, 0.075] },
  { id: 'cutgem_18', family: 'cutgem', tier: 18, word: 'Everlasting', a: ['late:dmg', 0.024, 0.06] },
];
const BY_ID = Object.fromEntries(TEMPERS.map((t) => [t.id, t]));
export const temperOf = (id: string | null | undefined): Temper | null => (id ? BY_ID[id] ?? null : null);

/** A nature as a noun, because in many languages the bare word needs to know what it stands beside. */
const NATURE: Record<string, string> = trObj({
  Lively: 'Lively temper', Honest: 'Honest temper', Pure: 'Pure temper', Heavy: 'Heavy temper', True: 'True temper', Angry: 'Angry temper', Barbed: 'Barbed temper', Hungry: 'Hungry temper', Swift: 'Swift temper', Living: 'Living temper',
  Light: 'Light temper', Stout: 'Stout temper', Springy: 'Springy temper', Patient: 'Patient temper', Stubborn: 'Stubborn temper', Warm: 'Warm temper', Wild: 'Wild temper', Pale: 'Pale temper', Deep: 'Deep temper', Kind: 'Kind temper',
  Patched: 'Patched temper', Nimble: 'Nimble temper', Weathered: 'Weathered temper', Padded: 'Padded temper', Scaly: 'Scaly temper', Hot: 'Hot temper', Bristly: 'Bristly temper', Sated: 'Sated temper', Towering: 'Towering temper', Faithful: 'Faithful temper',
  Merciless: 'Merciless temper', Moonlit: 'Moonlit temper', Radiant: 'Radiant temper', Proud: 'Proud temper', Steadfast: 'Steadfast temper', Primal: 'Primal temper', Shrouded: 'Shrouded temper', Titanic: 'Titanic temper',
  Crisp: 'Crisp temper', Dreaming: 'Dreaming temper', Bright: 'Bright temper', Noble: 'Noble temper', Thorny: 'Thorny temper', Hollow: 'Hollow temper', Glowing: 'Glowing temper', Final: 'Final temper',
  Shaggy: 'Shaggy temper', Stealthy: 'Stealthy temper', Soaring: 'Soaring temper', Massive: 'Massive temper', Fiery: 'Fiery temper', Tidal: 'Tidal temper', Ghostly: 'Ghostly temper', Unbroken: 'Unbroken temper',
  Homely: 'Homely temper', Airy: 'Airy temper', Snug: 'Snug temper', Smooth: 'Smooth temper', Restful: 'Restful temper', Starry: 'Starry temper', Stately: 'Stately temper', Chilly: 'Chilly temper', Dusky: 'Dusky temper', Silent: 'Silent temper', Lofty: 'Lofty temper', Sunny: 'Sunny temper', Devoted: 'Devoted temper', Kingly: 'Kingly temper', Ancient: 'Ancient temper', Flowing: 'Flowing temper', Shaded: 'Shaded temper', Endless: 'Endless temper',
  Clear: 'Clear stone', Golden: 'Golden stone', Lucky: 'Lucky stone', Crimson: 'Crimson stone', Calm: 'Calm stone', Dreamy: 'Dreamy stone', Keen: 'Keen stone', Icy: 'Icy stone', Bottomless: 'Bottomless stone', Twilit: 'Twilit stone', Stormy: 'Stormy stone', Blazing: 'Blazing stone', Beating: 'Beating stone', Regal: 'Regal stone', Flawless: 'Flawless stone', Soothing: 'Soothing stone', Eclipsed: 'Eclipsed stone', Everlasting: 'Everlasting stone',
});
export const natureName = (word: string): string => NATURE[word] ?? word;

/** The short names of the materials, for swatches: metals carry the names of the tiers. */
const WOOD: Record<number, string> = trObj({
  1: 'Birch', 2: 'Oak', 3: 'Ash', 4: 'Yew', 5: 'Ironwood', 6: 'Emberpine', 7: 'Elderthorn', 8: 'Silverfir', 9: 'Ghostbark', 10: 'Moonwillow', 11: 'Skyroot', 12: 'Sunoak', 13: 'Heartwood',
  14: 'Royal Cedar', 15: 'Worldthorn', 16: 'Bonewood', 17: 'Lanternwood', 18: 'Lastwood',
});
const HIDE: Record<number, string> = trObj({
  1: 'Scrap Leather', 2: 'Light Leather', 3: 'Tough Leather', 4: 'Heavy Leather', 5: 'Scaled Leather', 6: 'Drake Leather', 7: 'Thornbeast Leather', 8: 'Frostmane Leather', 9: 'Wyrm Leather', 10: 'Nightstalker Leather',
  11: 'Titan Leather', 12: 'Griffin Leather', 13: 'Heartbeast Leather', 14: 'Mammoth Leather', 15: 'Elder Dragon Leather', 16: 'Leviathan Leather', 17: 'Gloamwing Leather', 18: 'Chainbeast Leather',
});
const CLOTH: Record<number, string> = trObj({
  1: 'Homespun Cloth', 2: 'Linen Cloth', 3: 'Woolen Cloth', 4: 'Silk Cloth', 5: 'Moonweave Cloth', 6: 'Starlit Cloth', 7: 'Thronewoven Cloth', 8: 'Rimewoven Cloth', 9: 'Duskwoven Cloth', 10: 'Nightwoven Cloth',
  11: 'Skywoven Cloth', 12: 'Sunwoven Cloth', 13: 'Heartwoven Cloth', 14: 'Kingswoven Cloth', 15: 'Vaelwoven Cloth', 16: 'Tidewoven Cloth', 17: 'Gloomwoven Cloth', 18: 'Worldwoven Cloth',
});
const GEM: Record<number, string> = trObj({
  1: 'Quartz', 2: 'Amber', 3: 'Jade', 4: 'Garnet', 5: 'Sapphire', 6: 'Moonstone', 7: 'Briar Diamond', 8: 'Ice Topaz', 9: 'Abyssal Opal', 10: 'Tanzanite', 11: 'Stormheart Ruby', 12: 'Sunstone', 13: 'Heartstone',
  14: 'Royal Amethyst', 15: 'Black Diamond', 16: 'Leviathan Pearl', 17: 'Eclipse Stone', 18: 'Worldshard',
});
export const WOOD_COLOR = ['#dccca8', '#a8743c', '#c4aa79', '#b7632f', '#7a736b', '#c6552d', '#71803f', '#a5bcae', '#cdd2cf', '#8f98c0', '#5e94aa', '#d8993a', '#ab3c4b', '#8c3f2c', '#4c7d5e', '#e4d6b4', '#59658c', '#834a99'];
export const LEATHER_COLOR = ['#b39872', '#cf9f63', '#8d6440', '#5f4634', '#5b8a78', '#b8472f', '#69793b', '#bcd3da', '#59509a', '#444a70', '#8fa3ab', '#d3a94f', '#b1405c', '#7b5b46', '#3c806b', '#4b909c', '#4c5779', '#8c5a9e'];
export const CLOTH_COLOR = ['#b8a88c', '#ddd6c0', '#8f7f72', '#e6c9d2', '#9fb2e2', '#5c62b4', '#8b3d5e', '#b4d9e6', '#5d4a7c', '#343c68', '#7dbde4', '#eec15a', '#cf5570', '#7a3fa8', '#3f9b86', '#4c8fb0', '#4a4a5e', '#a86fd0'];
export const GEM_COLOR = ['#e6e2f0', '#eba32f', '#3fae74', '#b32c42', '#2f64d8', '#c9d4f2', '#8fd6a0', '#7fdcf5', '#3f3f9c', '#6a5ae0', '#ef2f4f', '#ff9d42', '#f05a80', '#9a4be0', '#4b4f5c', '#f3e6da', '#7a5a86', '#d65cf0'];
export const matColor = (family: TemperFamily, tier: number): string => (family === 'cutgem' ? GEM_COLOR : family === 'plank' ? WOOD_COLOR : family === 'leather' ? LEATHER_COLOR : family === 'cloth' ? CLOTH_COLOR : METAL_COLOR)[Math.min(18, Math.max(1, tier)) - 1];
export const matName = (family: TemperFamily, tier: number): string => (family === 'cutgem' ? GEM[tier] : family === 'plank' ? WOOD[tier] : family === 'leather' ? HIDE[tier] : family === 'cloth' ? CLOTH[tier] : tierName(tier));
export const familyName = (f: TemperFamily) => (f === 'ingot' ? __t('metal') : f === 'plank' ? __t('wood') : f === 'cloth' ? __t('cloth') : f === 'cutgem' ? __t('stone') : __t('leather'));
/** Whose skill works it. Mirrors temper_trade(). */
export const TEMPER_TRADE: Record<TemperFamily, string> = { ingot: 'smithing', plank: 'woodworking', leather: 'leatherworking', cloth: 'tailoring', cutgem: 'gemcutting' };

const WOODEN = ['bow', 'crossbow', 'deck', 'lute', 'qstaff', 'quill', 'staff', 'totem', 'wand'];
const BODY = ['head', 'shoulders', 'chest', 'hands', 'legs', 'feet'];
export const JEWELS = ['ring', 'necklace', 'artifact'];
export const isJewel = (t: Pick<ItemTemplate, 'slot'>): boolean => JEWELS.includes(t.slot);
type Piece = Pick<ItemTemplate, 'slot' | 'wtype' | 'armor_type' | 'min_level'> & { tool_tier?: number | null };
/** v0.38.5: tools, belts and backpacks: a handle or a lining, no heart. The General Workshop does it. */
export const isKit = (t: Pick<ItemTemplate, 'slot'>): boolean => ['tool', 'belt', 'backpack'].includes(t.slot);
/** What a piece takes its temper from; null when it takes none (camp gear, arrows, mounts). */
export function temperFamily(t: Pick<ItemTemplate, 'slot'> & Partial<Pick<ItemTemplate, 'wtype' | 'armor_type'>>): TemperFamily | null {
  if (t.slot === 'weapon') return !t.wtype ? null : WOODEN.includes(t.wtype) ? 'plank' : t.wtype === 'grimoire' ? 'leather' : 'ingot';
  if (t.slot === 'shield') return 'ingot';
  if (t.slot === 'tool') return 'plank';
  if (t.slot === 'belt' || t.slot === 'backpack') return 'leather';
  if (BODY.includes(t.slot)) return t.armor_type === 'heavy' ? 'ingot' : t.armor_type === 'light' || t.armor_type === 'medium' ? 'leather' : t.armor_type === 'robe' ? 'cloth' : null;
  return isJewel(t) ? 'cutgem' : null;
}
/** What the body of a piece is made of. An idol is carved from wood, a fishing rod, an enchanter's rod and the stakes of a camp too; a circlet is set with a cut gem.
 *  v0.39.2: names say the same (scripts/names/data.mjs); tests/db/names.test.mjs compares both with what the recipe takes. */
export function bodyFamily(t: Pick<ItemTemplate, 'id' | 'slot'> & Partial<Pick<ItemTemplate, 'wtype' | 'armor_type' | 'tool_kind' | 'camp_kind'>>): TemperFamily {
  if (t.id.startsWith('craft_idol')) return 'plank';
  if (t.id.startsWith('shop_bonecirclet')) return 'cutgem';
  if (t.slot === 'tool') return t.tool_kind === 'fishrod' || t.tool_kind === 'rod' ? 'plank' : 'ingot';
  if (t.slot === 'camp') return t.camp_kind === 'wards' ? 'plank' : t.camp_kind === 'bedroll' || t.camp_kind === 'tent' ? 'leather' : 'ingot';
  if (t.slot === 'arrows') return 'ingot';
  return temperFamily(t) ?? 'cloth';
}
/** Made in a workshop (or bought as such), so that its look and its name follow its material. Finds and the gear of monsters have names of their own. */
export const isMade = (t: Pick<ItemTemplate, 'id'>): boolean => /^(craft|shop|camp|arrows|tool)_/.test(t.id);
const FLETCHING: Record<string, string> = { fire: '#e0662e', frost: '#7fc4e8', lightning: '#e8d04a' };
/** The colors of a drawing (ForgeArt): the body, what the rest is made of (the shaft of an axe, the metal of a ring) and the trim, which shows the temper. */
export function artColors(t: Pick<ItemTemplate, 'id' | 'slot' | 'wtype' | 'armor_type' | 'tool_kind' | 'camp_kind' | 'atk_type'>, tier: number, m: Temper | null = null): { body: string; wood: string; trim: string | null } {
  const body = matColor(bodyFamily(t), tier), trim = m ? matColor(m.family, m.tier) : null, wood = matColor('plank', tier);
  if (isJewel(t)) return { body, wood: matColor('ingot', tier), trim };
  // Of a tool the temper is the handle itself; its bands are brass with a touch of it, because some tools have no wooden part.
  if (t.slot === 'tool') return { body, wood: trim ?? matColor('plank', 2), trim: trim ? mixed(trim, '#ffd27a', 0.55) : '#cf9b48' };
  if (t.slot === 'camp') return { body, wood: matColor('plank', 2), trim: '#e0833a' };   // the fire of a camp
  if (t.slot === 'arrows') return { body, wood, trim: FLETCHING[t.atk_type ?? ''] ?? '#c25b45' };
  if (isKit(t)) return { body, wood, trim: trim ?? '#d2a856' };
  return { body, wood, trim };
}
const big = (slot: string) => ['weapon', 'shield', 'chest', 'legs'].includes(slot);
export const temperUnits = (t: Piece): number => Math.ceil(tierPow(itemTier(t as ItemTemplate)) * (big(t.slot) ? 2 : isJewel(t) || t.slot === 'tool' ? 0.5 : 1));
const FEE = [4, 21, 52, 84, 117, 150, 186, 210, 243, 279, 310, 348, 382, 427, 464, 628, 797, 1115];
export const temperFee = (t: Piece): number => Math.ceil(FEE[itemTier(t as ItemTemplate) - 1] * (big(t.slot) ? 1 : 0.5));
/** A rolled work line of a tool. Mirrors work_base() of 0227. */
const WORK_BASE: Record<WorkKey, [number, number]> = { w_speed: [0.03, 0.007], w_yield: [0.02, 0.005], w_finesse: [0.02, 0.004], w_steady: [0.04, 0.006], w_thrift: [0.02, 0.004], w_learn: [0.03, 0.006] };
/** The lines a temper gives this piece, and how much: one, or up to three for the handle of a tool. */
export function temperLines(m: Temper | null, t: Piece, types: Record<string, WeaponType>): [BonusKey, number][] {
  if (!m || m.family !== temperFamily(t)) return [];
  const pow = tierPow(itemTier(t as ItemTemplate));
  if (t.slot === 'tool') return Object.entries(m.work ?? {}).map(([k, part]) => { const [a, b] = WORK_BASE[k as WorkKey]; return [k as BonusKey, Math.round((a + b * pow) * part * 1000 + 1e-6) / 1000]; });
  const line = t.slot === 'weapon' ? m.w : t.slot === 'shield' ? m.s ?? m.a : m.a;
  if (!line) return [];
  const x = t.slot === 'weapon' ? (types[t.wtype ?? '']?.hands === 2 ? 1 : 0.6) : big(t.slot) ? 1 : t.slot === 'ring' ? 0.4 : isJewel(t) ? 0.6 : isKit(t) ? 0.35 : 0.5;
  return [[line[0], Math.round((line[1] + ((line[2] - line[1]) * (pow - 1)) / 9) * x * 10000) / 10000]];
}
/** Work lines in few words, because a handle gives up to three of them: "Work speed +3.4%". */
export const workLine = (k: BonusKey, v: number): string => `${BONUS_INFO[k]?.label ?? k} ${v < 0 ? '−' : '+'}${Math.round(Math.abs(v) * 1000) / 10}%`;
export const temperText = (m: Temper | null, t: Piece, types: Record<string, WeaponType>): string =>
  temperLines(m, t, types).map(([k, v]) => (t.slot === 'tool' ? workLine(k, v) : describeBonus(k, v).replace(/\s*\([^()]*\)$/, ''))).join(', ');   // without the explanation in brackets
/** Of an item the hero (or somebody else) has: its temper and what it gives, for the item cards. */
export function temperOn(e: Pick<InventoryEntry, 'temper' | 'temper_bonus'>): { m: Temper; name: string; color: string; text: string } | null {
  const m = temperOf(e.temper);
  if (!m) return null;
  return { m, name: natureName(m.word), color: matColor(m.family, m.tier), text: Object.entries(e.temper_bonus ?? {}).map(([k, v]) => describeBonus(k as BonusKey, Number(v))).join(', ') };
}
/** Tempered gear at a glance. */
export const temperTip = (m: Temper): string => __t('{0} ({1})', [natureName(m.word), matName(m.family, m.tier)]);
