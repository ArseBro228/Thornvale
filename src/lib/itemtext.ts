// Shared wording for an item's stats (City smith/auction, Auction house cards).
import { __t } from './i18n/index.svelte';
import { beltNums } from './itemnums';
import { isMagic } from './magic';
import { num } from './num';
import { STAT_NAMES, describeBonus, describeEffect, type BonusKey, type InventoryEntry, type PerkEffect, type StatId } from './types';

/** For a question before many things go at once: the three that are worth the most. A paragraph of its own; one thing alone stands in the question itself. */
export const dearest = (all: { name: string; gold: number }[]): string => (all.length < 2 ? '' : `\n\n${__t('Worth the most: {0}.', [[...all].sort((a, b) => b.gold - a.gold).slice(0, 3).map((x) => __t('{0} ({1} gold)', [x.name, num(x.gold)])).join(', ')])}`);

const statIds: StatId[] = ['str', 'dex', 'agi', 'intellect', 'spirit', 'vit', 'resolve'];
const sg = (n: number) => (n < 0 ? `−${Math.abs(n)}` : `+${n}`);

/** Base stats of an item after quality, as a list of short phrases. */
export function baseStatList(e: InventoryEntry): string[] {
  const t = e.item, q = e.quality_mult ?? 1;
  const parts: string[] = [];
  if (t.atk) parts.push(`${sg(Math.round(t.atk * q))} attack`);
  if (t.def) parts.push(`${sg(Math.round(t.def * q))} armor`);
  for (const s of statIds) if (t[s]) parts.push(`${sg(Math.round(t[s] * q))} ${STAT_NAMES[s]}`);
  if (t.spikes) parts.push(`Spikes ${Math.round(Number(t.spikes) * (e.quality_mult ?? 1) * 1000) / 10}%`);
  if (t.speed) parts.push(`${sg(Number(t.speed))} attack speed`);
  if (t.capacity) parts.push(`+${Math.round(t.capacity * q)} bag slots`);
  if (t.res_capacity) parts.push(`+${Math.round(t.res_capacity * q).toLocaleString()} resource capacity`);
  if (t.mount_speed) parts.push(`+${Math.round(Number(t.mount_speed) * 100)}% travel speed`);
  if (t.slot === 'belt') {
    const b = beltNums(e);
    parts.push(`${b.uses} uses per fight`);
    parts.push(`carries ${b.carry} of each consumable`);
  }
  return parts;
}
export const baseStats = (e: InventoryEntry) => baseStatList(e).join(', ');
/** v0.36.4: the bonuses without what the temper and the heart (v0.37.6) give; those have a line of their own (TemperMark). */
function ownBonus(e: InventoryEntry): Record<string, number> {
  const all = (e.bonus ?? {}) as Record<string, number>, t: Record<string, number> = {};
  for (const x of [e.temper ? e.temper_bonus : null, e.heart ? e.heart_bonus : null]) for (const [k, v] of Object.entries(x ?? {})) t[k] = (t[k] ?? 0) + Number(v);
  if (!Object.keys(t).length) return all;
  return Object.fromEntries(Object.entries(all).map(([k, v]) => [k, Math.round((Number(v) - Number(t[k] ?? 0)) * 10000) / 10000] as const).filter(([, v]) => v !== 0));
}
/** The magic with a name of its own (v0.34.8) comes last. */
export const bonusList = (e: InventoryEntry) =>
  Object.entries(ownBonus(e)).sort((a, b) => Number(isMagic(a[0])) - Number(isMagic(b[0]))).map(([k, v]) => describeBonus(k as BonusKey, Number(v)));
/** Is this line a grand enchantment or a rune word? They get a look of their own. */
export const grandLine = (line: string) => line.startsWith('★') || line.startsWith('ᛟ');

/** v0.10.0: what a known curse does, e.g. ['−3 Vitality', '−8% max HP']. */
export function curseList(e: InventoryEntry): string[] {
  if (!e.curse) return [];
  const st = Object.entries(e.curse.stats ?? {}).map(([k, v]) => describeBonus(k as BonusKey, Number(v)).replace('+-', '−'));
  const fx = Object.entries(e.curse.fx ?? {}).map(([k, v]) => describeEffect(k as PerkEffect, Number(v)));
  return [...st, ...fx];
}
