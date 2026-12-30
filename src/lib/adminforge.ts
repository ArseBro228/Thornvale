// v0.44.3: the Free Forge of the admin panel (0378): a design, the form it is made with, and how it will look.
import { describeBonus, BONUS_INFO, type BonusKey, type InventoryEntry, type ItemTemplate, type Rarity } from './types';
import { lookKey } from './gearlook';

export interface ForgeDesign {
  id: number; base_id: string; base_name: string; item: ItemTemplate; bonus: Record<string, number>;
  unbreakable: boolean; max_copies: number | null; retired: boolean; created_by: string; updated_at: string;
  /** Copies made (less those taken back), and heroes who hold one. */
  made: number; holders: number;
}
export interface ForgeHolder { id: string; name: string; level: number; copies: number; worn: number; /** in a bank, a house, the post, the auction or on the ground */ away: number; online: boolean }

const SLOTS = new Set(['weapon', 'shield', 'head', 'shoulders', 'chest', 'hands', 'legs', 'feet', 'ring', 'necklace', 'artifact', 'belt', 'backpack', 'mount', 'tool', 'holder']);
export const canBase = (t: ItemTemplate) => SLOTS.has(t.slot) && !t.base_id && !t.id.includes('~');
const WORN = ['weapon', 'shield', 'head', 'shoulders', 'chest', 'hands', 'legs', 'feet'];
/** Only weapons and armor wear down. */
export const wears = (slot: string) => WORN.includes(slot);

/** The lines a design may carry (the camp's own lines are not read on a piece). */
export const FORGE_KEYS = (Object.keys(BONUS_INFO) as BonusKey[]).filter((k) => !k.startsWith('c_'));
/** Shown and typed as percent; the rest are whole numbers or plain decimals. */
export const isShare = (k: string) => { const i = BONUS_INFO[k as BonusKey]; return !!i && !i.int && !i.flat; };
export const lineMax = (k: string) => (isShare(k) ? 10_000_000 : k === 'speed' ? 1000 : 10_000_000);
export const lineText = (k: string, v: number) => describeBonus(k as BonusKey, v);

/** The plain numbers of a design; the server takes these by name. Shares (spell power, travel speed, the storage's bonus) are typed as percent. */
export const STATS = ['atk', 'def', 'str', 'dex', 'agi', 'intellect', 'spirit', 'vit', 'resolve'] as const;
export const STAT_LABEL: Record<string, string> = { atk: 'Attack', def: 'Armor', str: 'Strength', dex: 'Dexterity', agi: 'Agility', intellect: 'Intellect', spirit: 'Spirit', vit: 'Vitality', resolve: 'Resolve' };
const SHARES = ['spell_power', 'mount_speed', 'perk'];
/** Which further numbers a place has. */
export function extraStats(slot: string): { key: string; label: string; unit?: string }[] {
  if (slot === 'weapon') return [{ key: 'spell_power', label: 'Spell damage', unit: '%' }, { key: 'speed', label: 'Attack speed' }];
  if (slot === 'belt') return [{ key: 'belt_uses', label: 'Uses per fight' }, { key: 'belt_carry', label: 'Carries of each' }];
  if (slot === 'backpack') return [{ key: 'capacity', label: 'Bag slots' }, { key: 'res_capacity', label: 'Resource capacity' }];
  if (slot === 'mount') return [{ key: 'mount_speed', label: 'Travel speed', unit: '%' }, { key: 'capacity', label: 'Bag slots' }, { key: 'res_capacity', label: 'Resource capacity' }];
  if (slot === 'tool') return [{ key: 'tool_tier', label: 'Tool tier' }];
  if (slot === 'holder') return [{ key: 'holds', label: 'Holds' }, { key: 'perk', label: 'Bonus while shot', unit: '%' }];
  return [];
}
const EXTRA = ['spell_power', 'speed', 'capacity', 'res_capacity', 'belt_uses', 'belt_carry', 'mount_speed', 'tool_tier', 'holds', 'perk'];
const REQS = ['req_str', 'req_agi', 'req_int', 'req_dex', 'prof_level'] as const;

export interface Draft {
  name: string; flavor: string; rarity: Rarity; min_level: number; value: number;
  nums: Record<string, number>;
  bonus: Record<string, number>;
  bound: boolean; unbreakable: boolean; max_copies: number | null;
  look: string; color: string; trim: string; glow: string;
}

const numsOf = (t: ItemTemplate) => {
  const o: Record<string, number> = {}, r = t as unknown as Record<string, number | null | undefined>;
  for (const k of [...STATS, ...EXTRA]) o[k] = SHARES.includes(k) ? Math.round(Number(r[k] ?? 0) * 1000) / 10 : Number(r[k] ?? (k === 'tool_tier' ? 1 : 0));
  return o;
};

/** A new design starts as the piece it is built on: its numbers and fixed lines, mythical, bound and unbreakable. */
export function draftFromBase(t: ItemTemplate): Draft {
  const nums = numsOf(t);
  for (const k of REQS) nums[k] = 0;
  const bonus = Object.fromEntries(Object.entries(t.mods ?? {}).filter(([k, v]) => Number(v) && (FORGE_KEYS as string[]).includes(k)).map(([k, v]) => [k, Number(v)]));
  return { name: t.name, flavor: t.flavor ?? '', rarity: 'mythical', min_level: t.min_level, value: t.value, nums, bonus,
    bound: true, unbreakable: true, max_copies: null, look: lookKey(t), color: '', trim: '', glow: '' };
}
export function draftFromDesign(d: ForgeDesign): Draft {
  const t = d.item, r = t as unknown as Record<string, number | undefined>, nums = numsOf(t);
  for (const k of REQS) nums[k] = Number(r[k] ?? 0);
  return { name: t.name, flavor: t.flavor ?? '', rarity: t.rarity, min_level: t.min_level, value: t.value, nums, bonus: { ...d.bonus },
    bound: t.forge?.bound ?? true, unbreakable: d.unbreakable, max_copies: d.max_copies, look: t.forge?.look ?? '', color: t.forge?.color ?? '', trim: t.forge?.trim ?? '', glow: t.forge?.glow ?? '' };
}

const whole = (v: unknown) => (typeof v === 'number' && Number.isFinite(v) ? v : 0);
/** p_design of admin_forge_save. */
export function payload(f: Draft, base: ItemTemplate): Record<string, unknown> {
  const o: Record<string, unknown> = { base: base.id, name: f.name.trim(), flavor: f.flavor.trim(), rarity: f.rarity, min_level: f.min_level, value: whole(f.value),
    bonus: f.bonus, bound: f.bound, unbreakable: f.unbreakable, max_copies: f.max_copies || null, look: f.look, color: f.color, trim: f.trim, glow: f.glow };
  for (const k of STATS) o[k] = Math.round(whole(f.nums[k]));
  for (const { key } of extraStats(base.slot)) o[key] = SHARES.includes(key) ? Math.round(whole(f.nums[key]) * 10) / 1000 : whole(f.nums[key]);
  for (const k of REQS) o[k] = Math.round(whole(f.nums[k]));
  return o;
}

/** A saved design as a copy in a bag, so the card of the game shows it. */
export function entryOf(d: Pick<ForgeDesign, 'item' | 'bonus' | 'unbreakable'>, id = -1): InventoryEntry {
  const t = d.item, worn = wears(t.slot) && !d.unbreakable;
  return { id, equipped: false, item: t, name: t.name, quality: 'normal', quality_mult: 1, rarity: t.rarity, bonus: d.bonus, durability: worn ? 60 : null, max_durability: worn ? 60 : null,
    enchanted: false, locked: t.forge?.bound ?? true, value: t.value, repair_cost: 0 };
}

/** The design as a piece in a bag, so the card of the game shows it. */
export function preview(f: Draft, base: ItemTemplate): InventoryEntry {
  const p = payload(f, base), over = Object.fromEntries([...STATS, ...extraStats(base.slot).map((x) => x.key), ...REQS].map((k) => [k, p[k]]));
  const item = { ...base, ...over, id: 'forge~preview', base_id: base.id, shape: null, made_value: 0, mods: {}, name: f.name.trim() || base.name, flavor: f.flavor.trim() || null,
    rarity: f.rarity, min_level: f.min_level, value: whole(f.value), forge: { bound: f.bound, look: f.look || undefined, color: f.color || undefined, trim: f.trim || undefined, glow: f.glow || undefined } } as ItemTemplate;
  return entryOf({ item, bonus: f.bonus, unbreakable: f.unbreakable });
}
