// v0.44.3: the Free Forge of the admin panel (0378): a design, the form it is made with, and how it will look.
import { describeBonus, BONUS_INFO, type BonusKey, type InventoryEntry, type ItemTemplate, type Quality, type Rarity, type WeaponType } from './types';
import { lookKey } from './gearlook';
import { heartLines, heartOf } from './hearts';
import { temperLines, temperOf } from './temper';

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

/** The plain numbers of a design; the server takes these by name. Shares (spell power, travel speed, spikes, the storage's bonus) are typed as percent. */
export const STATS = ['atk', 'def', 'str', 'dex', 'agi', 'intellect', 'spirit', 'vit', 'resolve'] as const;
export const STAT_LABEL: Record<string, string> = { atk: 'Attack', def: 'Armor', str: 'Strength', dex: 'Dexterity', agi: 'Agility', intellect: 'Intellect', spirit: 'Spirit', vit: 'Vitality', resolve: 'Resolve' };
const SHARES = ['spell_power', 'mount_speed', 'perk', 'spikes'];
/** Which further numbers a place has. */
export function extraStats(slot: string): { key: string; label: string; unit?: string }[] {
  if (slot === 'weapon') return [{ key: 'spell_power', label: 'Spell damage', unit: '%' }, { key: 'speed', label: 'Attack speed' }];
  if (slot === 'belt') return [{ key: 'belt_uses', label: 'Uses per fight' }, { key: 'belt_carry', label: 'Carries of each' }];
  if (slot === 'backpack') return [{ key: 'capacity', label: 'Bag slots' }, { key: 'res_capacity', label: 'Resource capacity' }];
  if (slot === 'mount') return [{ key: 'mount_speed', label: 'Travel speed', unit: '%' }, { key: 'capacity', label: 'Bag slots' }, { key: 'res_capacity', label: 'Resource capacity' }];
  if (slot === 'tool') return [{ key: 'tool_tier', label: 'Tool tier' }];
  if (slot === 'holder') return [{ key: 'holds', label: 'Holds' }, { key: 'perk', label: 'Bonus while shot', unit: '%' }];
  if (slot === 'shield') return [{ key: 'spikes', label: 'Spikes', unit: '%' }];
  return [];
}
/** The further numbers of one design: those of its place, and any other the piece it is built on happens to have. */
export function fields(slot: string, nums: Record<string, number>): { key: string; label: string; unit?: string }[] {
  const own = extraStats(slot);
  const more = ['weapon', 'backpack', 'shield'].flatMap(extraStats).filter((x) => !!nums[x.key] && !own.some((o) => o.key === x.key));
  return [...own, ...more.filter((x, i) => more.findIndex((y) => y.key === x.key) === i)];
}
const EXTRA = ['spell_power', 'speed', 'capacity', 'res_capacity', 'belt_uses', 'belt_carry', 'mount_speed', 'tool_tier', 'holds', 'perk', 'spikes'];
const REQS = ['req_str', 'req_agi', 'req_int', 'req_dex', 'prof_level'] as const;

export interface Draft {
  name: string; /** the name the game gave: while it stands, it follows the level */ given: string;
  flavor: string; rarity: Rarity; quality: Quality; min_level: number; value: number;
  nums: Record<string, number>;
  bonus: Record<string, number>;
  /** Numbers typed by hand: a change of rarity, level or quality leaves them. */
  typed: string[];
  /** Lines the game's rules gave: they are rolled anew with rarity or level, the admin's own stay. */
  rolled: string[];
  bound: boolean; unbreakable: boolean; max_copies: number | null;
  /** v0.45.7: may it be reforged at a workshop, upgraded at the smith. */
  reforge: boolean; upgrade: boolean;
  /** v0.44.5: the workshop's choices; '' is the plain shape, no temper, no heart. */
  shape: string; temper: string; heart: string;
  look: string; color: string; trim: string; glow: string;
}

const numsOf = (t: ItemTemplate) => {
  const o: Record<string, number> = {}, r = t as unknown as Record<string, number | null | undefined>;
  for (const k of [...STATS, ...EXTRA, ...REQS]) o[k] = SHARES.includes(k) ? Math.round(Number(r[k] ?? 0) * 1000) / 10 : Number(r[k] ?? (k === 'tool_tier' ? 1 : 0));
  return o;
};

/** v0.44.4: what admin_forge_defaults answers: what the game would make of the base at this rarity, level and quality. */
export interface ForgeDefaults { name: string; rarity: Rarity; level: number; quality: Quality; nums: Record<string, number>; fixed: Record<string, number>; lines: Record<string, number> }

/** The design with the game's numbers where none was typed. `lines`: with the newly rolled ones in place of the old. */
export function applyDefaults(f: Draft, d: ForgeDefaults, lines: boolean): Draft {
  const typed = new Set(f.typed), game = numsOf(d.nums as unknown as ItemTemplate), nums = { ...f.nums };
  for (const k of Object.keys(game)) if (!typed.has(k)) nums[k] = game[k];
  const value = typed.has('value') ? f.value : d.nums.value;
  if (f.name === f.given) f = { ...f, name: d.name, given: d.name };
  if (!lines) {
    // Only the lines of the base's shape grow with the quality.
    const bonus = { ...f.bonus };
    for (const [k, v] of Object.entries(d.fixed)) if (f.rolled.includes(k)) bonus[k] = v;
    return { ...f, nums, value, bonus };
  }
  const bonus = Object.fromEntries(Object.entries(f.bonus).filter(([k]) => !f.rolled.includes(k))), mine = new Set(Object.keys(bonus)), rolled = new Set<string>();
  for (const [k, v] of [...Object.entries(d.fixed), ...Object.entries(d.lines)]) {
    if (mine.has(k) || !(FORGE_KEYS as string[]).includes(k)) continue;
    bonus[k] = Math.round(((rolled.has(k) ? bonus[k] : 0) + v) * 10000) / 10000;
    rolled.add(k);
  }
  return { ...f, nums, value, bonus, rolled: [...rolled] };
}

/** A new design starts as the game makes the piece it is built on: its own rarity and numbers, bound and unbreakable. */
export function draftFromBase(t: ItemTemplate): Draft {
  const bonus = Object.fromEntries(Object.entries(t.mods ?? {}).filter(([k, v]) => Number(v) && (FORGE_KEYS as string[]).includes(k)).map(([k, v]) => [k, Number(v)]));
  return { name: t.name, given: t.name, flavor: t.flavor ?? '', rarity: t.rarity, quality: 'normal', min_level: t.min_level, value: t.value, nums: numsOf(t), bonus,
    typed: [], rolled: Object.keys(bonus), bound: true, reforge: false, upgrade: true, unbreakable: true, max_copies: null, shape: '', temper: '', heart: '', look: lookKey(t), color: '', trim: '', glow: '' };
}
export function draftFromDesign(d: ForgeDesign, base: ItemTemplate): Draft {
  const t = d.item, nums = numsOf(t), was = numsOf(base);
  // A design saved before v0.44.4 does not say what was typed: whatever differs from its base was chosen.
  const typed = t.forge?.typed ?? [...Object.keys(nums).filter((k) => nums[k] !== was[k]), ...(t.value !== base.value ? ['value'] : [])];
  return { name: t.name, given: '', flavor: t.flavor ?? '', rarity: t.rarity, quality: t.forge?.quality ?? 'normal', min_level: t.min_level, value: t.value, nums, bonus: { ...d.bonus },
    typed: [...typed], rolled: [...(t.forge?.rolled ?? [])],
    bound: t.forge?.bound ?? true, reforge: !!t.forge?.reforge, upgrade: t.forge?.upgrade !== false, unbreakable: d.unbreakable, max_copies: d.max_copies, shape: t.forge?.shape ?? '', temper: t.forge?.temper ?? '', heart: t.forge?.heart ?? '', look: t.forge?.look ?? '', color: t.forge?.color ?? '', trim: t.forge?.trim ?? '', glow: t.forge?.glow ?? '' };
}

const whole = (v: unknown) => (typeof v === 'number' && Number.isFinite(v) ? v : 0);
/** p_design of admin_forge_save. */
export function payload(f: Draft, base: ItemTemplate): Record<string, unknown> {
  const o: Record<string, unknown> = { base: base.id, name: f.name.trim(), flavor: f.flavor.trim(), rarity: f.rarity, quality: f.quality, min_level: f.min_level, value: whole(f.value),
    bonus: f.bonus, typed: f.typed, rolled: f.rolled.filter((k) => k in f.bonus), bound: f.bound, reforge: f.reforge, upgrade: f.upgrade, unbreakable: f.unbreakable, max_copies: f.max_copies || null, shape: f.shape, temper: f.temper, heart: f.heart, look: f.look, color: f.color, trim: f.trim, glow: f.glow };
  for (const k of STATS) o[k] = Math.round(whole(f.nums[k]));
  for (const { key } of fields(base.slot, f.nums)) o[key] = SHARES.includes(key) ? Math.round(whole(f.nums[key]) * 10) / 1000 : whole(f.nums[key]);
  for (const k of REQS) o[k] = Math.round(whole(f.nums[k]));
  return o;
}

/** A saved design as a copy in a bag, so the card of the game shows it: a temper and a heart lie on the copy, as the server puts them there. */
export function entryOf(d: Pick<ForgeDesign, 'item' | 'bonus' | 'unbreakable'>, types: Record<string, WeaponType>, id = -1): InventoryEntry {
  const t = d.item, worn = wears(t.slot) && !d.unbreakable;
  const temper = t.forge?.temper ?? null, heart = t.forge?.heart ?? null;
  const tl = Object.fromEntries(temperLines(temperOf(temper), t, types)), hl = Object.fromEntries(heartLines(heartOf(heart), t, types));
  const bonus: Record<string, number> = { ...d.bonus };
  for (const [k, v] of [...Object.entries(tl), ...Object.entries(hl)]) bonus[k] = Math.round(((bonus[k] ?? 0) + Number(v)) * 10000) / 10000;
  return { id, equipped: false, item: t, name: t.name, quality: t.forge?.quality ?? 'normal', quality_mult: 1, rarity: t.rarity, bonus, durability: worn ? 60 : null, max_durability: worn ? 60 : null,
    temper, temper_bonus: temper ? tl : null, heart, heart_bonus: heart ? hl : null, enchanted: false, locked: t.forge?.bound ?? true, value: t.value, repair_cost: 0 };
}

/** The design as a piece in a bag, so the card of the game shows it. */
export function preview(f: Draft, base: ItemTemplate, types: Record<string, WeaponType>): InventoryEntry {
  const p = payload(f, base), over = Object.fromEntries([...STATS, ...fields(base.slot, f.nums).map((x) => x.key), ...REQS].map((k) => [k, p[k]]));
  const item = { ...base, ...over, id: 'forge~preview', base_id: base.id, shape: null, made_value: 0, mods: {}, name: f.name.trim() || base.name, flavor: f.flavor.trim() || null,
    rarity: f.rarity, min_level: f.min_level, value: whole(f.value), forge: { quality: f.quality, bound: f.bound, reforge: f.reforge, upgrade: f.upgrade, temper: f.temper || undefined, heart: f.heart || undefined,
      look: f.look || undefined, color: f.color || undefined, trim: f.trim || undefined, glow: f.glow || undefined } } as ItemTemplate;
  return entryOf({ item, bonus: f.bonus, unbreakable: f.unbreakable }, types);
}
