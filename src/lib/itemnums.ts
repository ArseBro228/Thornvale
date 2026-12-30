// v0.37.8: the numbers of a piece, side by side with those of another one: what you wear (ItemCompare), or what the piece is before it is reforged (ReforgeBench).
import { BONUS_INFO, QUALITY_POWER, RARITY_ORDER, toolPower, type BonusKey, type InventoryEntry, type ItemTemplate, type Rarity } from './types';

export type Numbered = Pick<InventoryEntry, 'item' | 'quality_mult' | 'bonus'> & Partial<Pick<InventoryEntry, 'name' | 'rarity' | 'upgrade' | 'quality'>>;
export interface NumRow { key: string; label: string; /** less is better (damage taken) */ low: boolean }

const PLAIN = ['atk', 'def', 'str', 'dex', 'agi', 'intellect', 'spirit', 'vit', 'resolve', 'capacity', 'res_capacity'];
const BELT = ['belt_uses', 'belt_carry'];
const LABEL: Record<string, string> = { spell_power: 'Spell power', capacity: 'Bag slots', res_capacity: 'Resource capacity', tool_tier: 'Tier', tool_power: 'Tool power', belt_uses: 'Uses per fight', belt_carry: 'Carries of each', mount_speed: 'Travel speed' };
const FIRST = ['atk', 'def', 'spell_power', ...BELT, 'mount_speed', 'tool_tier', 'tool_power'];
const ROWS: NumRow[] = [...FIRST, ...Object.keys(BONUS_INFO).filter((k) => !FIRST.includes(k)), 'capacity', 'res_capacity']
  .map((key) => ({ key, label: LABEL[key] ?? BONUS_INFO[key as BonusKey]?.label ?? key, low: key.endsWith(':taken') }));

/** v0.40.7: what a belt is for, with its upgrades and its rarity. Mirrors belt_stats(). */
export function beltNums(e: Numbered): { uses: number; carry: number } {
  const t = e.item, up = e.upgrade ?? Number(e.name?.match(/ \+(\d+)(?= ·|$)/)?.[1] ?? 0);
  return {
    uses: (t.belt_uses ?? 0) + Math.floor(up / 2) + (['epic', 'legendary', 'mythical', 'secret'].includes(e.rarity ?? t.rarity) ? 1 : 0),
    carry: Math.round((t.belt_carry ?? 0) * (e.quality_mult ?? 1)) + 4 * up,
  };
}

/** Everything a piece gives, as numbers: its own stats after quality, and every line on it (rolled, enchanted, runes, temper, heart). Mirrors item_lines(). */
export function itemNums(e: Numbered): Record<string, number> {
  const t = e.item as unknown as Record<string, number>, q = e.quality_mult ?? 1, o: Record<string, number> = {};
  for (const k of PLAIN) if (t[k]) o[k] = Math.round(Number(t[k]) * q);
  if (t.speed) o.speed = Number(t.speed);
  if (t.spell_power) o.spell_power = Number(t.spell_power) * q;
  if (t.mount_speed) o.mount_speed = Number(t.mount_speed);
  if (e.item.slot === 'belt') { const b = beltNums(e); o.belt_uses = b.uses; o.belt_carry = b.carry; }
  // v0.43.1: a tool gives more than its lines: the tier it is made for and its power (make and +N). Mirrors tool_work().
  if (e.item.slot === 'tool') { o.tool_tier = e.item.tool_tier ?? 1; o.tool_power = toolPower(e.quality, e.upgrade ?? 0); }
  // The lines of a shape grow with the +N; on a tool they grow with the make, and what a shape takes away stays as it is (shape_work()).
  for (const [k, v] of Object.entries((e.item.mods ?? {}) as Record<string, number>)) {
    const f = e.item.slot !== 'tool' ? q : Number(v) > 0 ? QUALITY_POWER[e.quality ?? 'normal'] ?? 1 : 1;
    o[k] = (o[k] ?? 0) + Number(v) * f;
  }
  if (t.spikes) o.spikes = (o.spikes ?? 0) + Number(t.spikes) * q;
  for (const [k, v] of Object.entries(e.bonus ?? {})) o[k] = (o[k] ?? 0) + Number(v);
  return o;
}

// v0.43.1: what a rarity does to a piece, as numbers before and after. Mirrors roll_item(), rarity_stat_mult(), work_line_mult()
// and work_lines(). Base stats: 10% a step above the pattern's own rarity (Junk below it: 25% less). Random lines: more of them
// with rarity, and the rarest are rolled stronger.
const UPGRADE_STEP = 0.08;   // upgrade_step()
const rank = (r: string) => Math.max(0, RARITY_ORDER.indexOf(r as Rarity));
export const rarityStatMult = (rolled: string, base: string): number => (rolled === 'trash' && base !== 'trash' ? 0.75 : 1 + 0.1 * Math.max(0, rank(rolled) - rank(base)));
const GEAR_LINES: Record<string, [number, number]> = { trash: [0, 0], common: [0, 1], uncommon: [1, 1], rare: [1, 2], epic: [2, 2], legendary: [3, 3], mythical: [4, 4] };
const TOOL_LINES: Record<string, [number, number]> = { trash: [0, 0], common: [0, 0], uncommon: [1, 1], rare: [2, 2], epic: [2, 2], legendary: [3, 3], mythical: [4, 4] };
const GEAR_STRONG: Record<string, number> = { legendary: 1.25, mythical: 1.5 };
const TOOL_STRONG: Record<string, number> = { epic: 1.25, legendary: 1.4, mythical: 1.6 };
export interface Changed { key: string; before: number; after: number }
export interface RarityEffect {
  rarity: Rarity;
  /** Rarities above the pattern's own; −1 for Junk made of a better pattern. */
  steps: number;
  /** What rarity multiplies the base stats by. */
  mult: number;
  /** The base numbers it changes, or would change if rounding did not hide it. */
  base: Changed[];
  /** Random bonus lines a piece of this rarity rolls, fewest and most. */
  count: [number, number];
  /** How much stronger its random lines are rolled (1 = not at all), and those lines with and without that. */
  strong: number;
  lines: Changed[];
}
type Ranked = Numbered & { rolled?: Record<string, number> | null };
export function rarityEffect(e: Ranked): RarityEffect {
  const t = e.item, rarity = (e.rarity ?? t.rarity) as Rarity, tool = t.slot === 'tool';
  const mult = rarityStatMult(rarity, t.rarity), qm = e.quality_mult ?? 1;
  const up = e.upgrade ?? Number(e.name?.match(/ \+(\d+)(?= ·|$)/)?.[1] ?? 0);
  const plain = Math.round(((qm - UPGRADE_STEP * up) / mult + UPGRADE_STEP * up) * 1000) / 1000;   // the same make and +N, without the rarity
  const before = itemNums({ ...e, quality_mult: plain, rarity: t.rarity, bonus: {}, upgrade: up });
  const after = itemNums({ ...e, quality_mult: qm, rarity, bonus: {}, upgrade: up });
  // What rarity touches: everything that follows quality_mult, and the belt's extra use.
  const follows = tool ? [] : [...PLAIN, 'spell_power', 'spikes', 'belt_carry', ...Object.keys((t.mods ?? {}) as Record<string, number>)];
  const base = Object.keys(after).filter((k) => (mult !== 1 && follows.includes(k) && after[k]) || Math.abs((after[k] ?? 0) - (before[k] ?? 0)) > 1e-6)
    .map((key) => ({ key, before: before[key] ?? 0, after: after[key] ?? 0 }));
  const count = (tool ? TOOL_LINES : GEAR_LINES)[rarity] ?? [0, 0];
  const strong = (tool ? TOOL_STRONG : GEAR_STRONG)[rarity] ?? 1;
  // A piece whose rarity was raised after it was made has too few lines: they were not rolled stronger, so none are claimed.
  const rolled = Object.entries(e.rolled ?? {});
  const lines = strong > 1 && rolled.length >= count[0]
    ? rolled.map(([key, v]) => ({ key, after: Number(v), before: BONUS_INFO[key as BonusKey]?.int ? Math.round(Number(v) / strong) : Number(v) / strong })) : [];
  return { rarity, steps: mult < 1 ? -1 : Math.max(0, rank(rarity) - rank(t.rarity)), mult, base, count, strong, lines };
}
/** v0.43.2: a pattern as it comes out of a workshop at this rarity, before it is made: a normal make, no lines rolled yet. */
export const atRarity = (t: ItemTemplate, rarity: string): InventoryEntry =>
  ({ id: -1, equipped: false, item: t, name: t.name, quality: 'normal', quality_mult: rarityStatMult(rarity, t.rarity), rarity: rarity as Rarity, bonus: {}, durability: null, max_durability: null, enchanted: false, locked: false, value: 0, repair_cost: 0 });
export const sumNums = (all: Record<string, number>[]): Record<string, number> => all.reduce((o, n) => { for (const [k, v] of Object.entries(n)) o[k] = (o[k] ?? 0) + v; return o; }, {} as Record<string, number>);
/** The rows two pieces need: everything that at least one of them has. */
export const numRows = (a: Record<string, number>, b: Record<string, number>): NumRow[] => ROWS.filter((r) => Math.abs(a[r.key] ?? 0) > 1e-6 || Math.abs(b[r.key] ?? 0) > 1e-6);
export const numRow = (key: string): NumRow => ROWS.find((r) => r.key === key) ?? { key, label: LABEL[key] ?? key, low: key.endsWith(':taken') };
export function numText(r: NumRow, v: number): string {
  if (Math.abs(v) < 1e-6) return '–';
  const info = BONUS_INFO[r.key as BonusKey];
  if (r.key === 'speed') return String(Math.round(v * 100) / 100);
  if (r.key === 'tool_power') return v.toFixed(2);
  if (PLAIN.includes(r.key) || BELT.includes(r.key) || r.key === 'tool_tier' || info?.int) return Math.round(v).toLocaleString();
  return `${Math.round(v * (Math.abs(v) < 0.01 ? 10000 : 1000)) / (Math.abs(v) < 0.01 ? 100 : 10)}%`;
}

// v0.40.7: what a line is worth, in points of attack or armor. Mirrors line_worth() and lines_beat() of 0314, by which Auto-Dismantle
// decides what may be an upgrade; tests/db/true_worth.test.mjs compares both.
const ATTR = ['str', 'dex', 'agi', 'intellect', 'spirit', 'vit', 'resolve'];
const FLAT: Record<string, number> = { atk: 1, def: 1, mana: 0.6, spell_power: 200, capacity: 5, res_capacity: 0.01, belt_uses: 10, belt_carry: 0.2, mount_speed: 100 };
/** The best an enchantment gives of a share; any other is measured by 5%. */
const BEST: Record<string, number> = {
  regen: 0.004, mregen: 0.006, 'combo:mana': 0.008, living: 0.01, 'kill:heal': 0.012, 'broke:heal': 0.012, 'start:shield': 0.015, dodge: 0.02,
  crit: 0.03, lifesteal: 0.03, acc: 0.03, pen: 0.03, spen: 0.03, block: 0.03, thorns: 0.03, xp_pct: 0.03, loot_pct: 0.03, summon_leech: 0.03, 'state:dmg': 0.03,
  double: 0.04, tenacity: 0.04, gold_pct: 0.04, pet: 0.04, spikes: 0.06, heal_pow: 0.06, summon_taunt: 0.06, 'combo:dmg': 0.06, 'lo:dmg': 0.06, ally_hp: 0.07,
  crit_dmg: 0.08, summon_dmg: 0.08, 'broke:dmg': 0.08, 'ans:pow': 0.08, speed: 0.1, first_strike: 0.1, summon_hp: 0.1, summon_def: 0.15,
};
export function lineWorth(k: string, lvl: number): number {
  if (k in FLAT) return FLAT[k];
  if (ATTR.includes(k)) return 2;
  const l = Math.max(1, lvl), m = 2 + l / 2;
  return k.startsWith('res_') ? m / (0.03 + 0.0015 * l) : k.endsWith(':taken') ? m / -0.04 : m / (BEST[k] ?? 0.05);
}
export const linesWorth = (a: Record<string, number>, lvl: number): number => Object.entries(a).reduce((n, [k, v]) => n + v * lineWorth(k, lvl), 0);
const higher = (a: Record<string, number>, b: Record<string, number>) => Object.keys({ ...a, ...b }).some((k) => ((a[k] ?? 0) - (b[k] ?? 0)) * (k.endsWith(':taken') ? -1 : 1) > 1e-6);
/** Higher in at least one line, and lower in none: the green arrow. */
export const allBetter = (a: Record<string, number>, b: Record<string, number>): boolean => higher(a, b) && !higher(b, a);
/** Does `a` leave no doubt against `b`? No line of b is higher, or a is worth clearly more (a tenth). */
export function linesBeat(a: Record<string, number>, b: Record<string, number>, lvl: number): boolean {
  const w = linesWorth(a, lvl);
  return !higher(b, a) || linesWorth(b, lvl) < w - 0.1 * Math.abs(w);
}
