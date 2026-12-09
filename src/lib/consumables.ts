// v0.8.4: shared helpers for consumables (Apothecary, the pouch window, fights).
import { consumableText, type ConsumableCategory } from './types';
import { __t } from './i18n/index.svelte';

export interface PouchItem {
  id: string;
  name: string;
  slot?: 'heal' | 'mana' | 'other';
  category?: ConsumableCategory;
  heal_pct: number;
  mana_pct: number;
  bomb_mult?: number;
  flavor?: string | null;
}

const pct = (x: number) => `${Math.round(Number(x) * 100)}%`;
export const isMana = (k: { slot?: string }) => k.slot === 'mana';
export const isOther = (k: { slot?: string }) => k.slot === 'other';

/** Which pouch group a consumable belongs to. */
export const catOf = (k: { category?: ConsumableCategory; slot?: string }): ConsumableCategory =>
  k.category ?? (k.slot === 'mana' ? 'mana' : k.slot === 'other' ? 'other' : 'medical');

/** "Heals 30% HP, restores 10% mana" or the buff text. */
export function effectText(k: PouchItem): string {
  if (Number(k.heal_pct) > 0)
    return Number(k.mana_pct) > 0
      ? __t('Heals {0} HP, restores {1} mana', [pct(k.heal_pct), pct(k.mana_pct)])
      : __t('Heals {0} HP', [pct(k.heal_pct)]);
  if (Number(k.mana_pct) > 0) return __t('Restores {0} mana', [pct(k.mana_pct)]);
  return consumableText(k as Parameters<typeof consumableText>[0]);
}

const CAT_ICON: Record<string, [string, string]> = {
  medical: ['bandage', '#e07a6a'],
  potion: ['potion', '#e05a5a'],
  mana: ['potion', '#6aa8e8'],
  other: ['scroll', '#d8c870'],
};
/** [icon kind, tint] for ItemIcon. */
export const conIcon = (k: { category?: string; slot?: string; bomb_mult?: number }): [string, string] =>
  k.bomb_mult ? ['essence', '#e8814a'] : (CAT_ICON[k.category ?? (k.slot === 'mana' ? 'mana' : 'medical')] ?? CAT_ICON.medical);
