// v0.37.8: the numbers of a piece, side by side with those of another one: what you wear (ItemCompare), or what the piece is before it is reforged (ReforgeBench).
import { BONUS_INFO, type BonusKey, type InventoryEntry } from './types';

export type Numbered = Pick<InventoryEntry, 'item' | 'quality_mult' | 'bonus'>;
export interface NumRow { key: string; label: string; /** less is better (damage taken) */ low: boolean }

const PLAIN = ['atk', 'def', 'str', 'dex', 'agi', 'intellect', 'spirit', 'vit', 'resolve', 'capacity', 'res_capacity'];
const LABEL: Record<string, string> = { spell_power: 'Spell power', capacity: 'Bag slots', res_capacity: 'Resource capacity' };
const FIRST = ['atk', 'def', 'spell_power'];
const ROWS: NumRow[] = [...FIRST, ...Object.keys(BONUS_INFO).filter((k) => !FIRST.includes(k)), 'capacity', 'res_capacity']
  .map((key) => ({ key, label: LABEL[key] ?? BONUS_INFO[key as BonusKey]?.label ?? key, low: key.endsWith(':taken') }));

/** Everything a piece gives, as numbers: its own stats after quality, and every line on it (rolled, enchanted, runes, temper, heart). */
export function itemNums(e: Numbered): Record<string, number> {
  const t = e.item as unknown as Record<string, number>, q = e.quality_mult ?? 1, o: Record<string, number> = {};
  for (const k of PLAIN) if (t[k]) o[k] = Math.round(Number(t[k]) * q);
  if (t.speed) o.speed = Number(t.speed);
  if (t.spell_power) o.spell_power = Number(t.spell_power);
  for (const [k, v] of Object.entries((e.item.mods ?? {}) as Record<string, number>)) o[k] = Number(v) * q;
  if (t.spikes) o.spikes = Number(t.spikes) * q;
  for (const [k, v] of Object.entries(e.bonus ?? {})) o[k] = (o[k] ?? 0) + Number(v);
  return o;
}
/** The rows two pieces need: everything that at least one of them has. */
export const numRows = (a: Record<string, number>, b: Record<string, number>): NumRow[] => ROWS.filter((r) => Math.abs(a[r.key] ?? 0) > 1e-6 || Math.abs(b[r.key] ?? 0) > 1e-6);
export function numText(r: NumRow, v: number): string {
  if (Math.abs(v) < 1e-6) return '–';
  const info = BONUS_INFO[r.key as BonusKey];
  if (r.key === 'speed') return String(Math.round(v * 100) / 100);
  if (PLAIN.includes(r.key) || info?.int) return Math.round(v).toLocaleString();
  return `${Math.round(v * (Math.abs(v) < 0.01 ? 10000 : 1000)) / (Math.abs(v) < 0.01 ? 100 : 10)}%`;
}
