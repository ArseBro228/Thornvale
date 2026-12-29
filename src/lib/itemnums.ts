// v0.37.8: the numbers of a piece, side by side with those of another one: what you wear (ItemCompare), or what the piece is before it is reforged (ReforgeBench).
import { BONUS_INFO, QUALITY_POWER, toolPower, type BonusKey, type InventoryEntry } from './types';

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
    uses: (t.belt_uses ?? 0) + Math.floor(up / 2) + (['epic', 'legendary', 'mythical'].includes(e.rarity ?? t.rarity) ? 1 : 0),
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
export const sumNums = (all: Record<string, number>[]): Record<string, number> => all.reduce((o, n) => { for (const [k, v] of Object.entries(n)) o[k] = (o[k] ?? 0) + v; return o; }, {} as Record<string, number>);
/** The rows two pieces need: everything that at least one of them has. */
export const numRows = (a: Record<string, number>, b: Record<string, number>): NumRow[] => ROWS.filter((r) => Math.abs(a[r.key] ?? 0) > 1e-6 || Math.abs(b[r.key] ?? 0) > 1e-6);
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
