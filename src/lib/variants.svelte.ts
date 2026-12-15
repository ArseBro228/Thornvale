// v0.22.20: monster sizes and rarities. The numbers live in the database (monster_variants, combat_tune)
// and are fetched once; a fight carries its own roll in battle.variant.
import { __t } from './i18n/index.svelte';
import { supabase } from './supabase';

export interface VariantRow {
  id: string;
  axis: 'size' | 'rarity';
  weight: number;
  min_level: number;
  hp: number;
  dmg: number;
  pay: number;
  loot: number;
}
export interface VariantInfo {
  hp_spread: number;
  dmg_spread: number;
  rows: VariantRow[];
}
/** What one fight's monster rolled: multipliers of health, damage, XP and gold, and the gear drop chance. */
export interface BattleVariant {
  size: string;
  rar: string;
  hp: number;
  dmg: number;
  pay: number;
  loot: number;
}

export const variants = $state<{ info: VariantInfo | null }>({ info: null });
let asked = false;
export async function loadVariants() {
  if (asked) return;
  asked = true;
  const { data, error } = await supabase.rpc('monster_variants_info');
  if (error || !data) {
    asked = false;   // an older server, or a hiccup: ask again next time
    return;
  }
  variants.info = data as VariantInfo;
}

export function sizeName(id: string): string {
  return id === 'small' ? __t('Small') : id === 'large' ? __t('Large') : id === 'huge' ? __t('Huge') : __t('Usual size');
}
/** ×1.25, ×0.8... with no trailing zeros. */
export const times = (n: number) => `×${Math.round(Number(n) * 100) / 100}`;

/** "health ×1.6 · damage ×1.2 · XP and gold ×1.35", plus the gear drop chance when it differs. */
export function variantLine(v: { hp: number; dmg: number; pay: number; loot: number }): string {
  const s = __t('health {0} · damage {1} · XP and gold {2}', [times(v.hp), times(v.dmg), times(v.pay)]);
  return Number(v.loot) !== 1 ? `${s} · ${__t('gear drops {0}', [times(v.loot)])}` : s;
}

/** The rows a monster of this level can roll, each with its chance in percent. */
export function variantOdds(info: VariantInfo, level: number, axis: 'size' | 'rarity'): (VariantRow & { pct: number })[] {
  const rows = info.rows.filter((r) => r.axis === axis && r.min_level <= level);
  const total = rows.reduce((a, r) => a + Number(r.weight), 0) || 1;
  return rows.map((r) => ({ ...r, pct: (Number(r.weight) / total) * 100 }));
}
