// v0.45.7: what the maker of an exclusive piece allows (0393). Without a word there is no reforging, and the smith upgrades it like any piece.
import { __t } from './i18n/index.svelte';
import type { ItemTemplate } from './types';

/** What a workshop can take a tier up. */
export const reforges = (slot: string) => ['weapon', 'shield', 'head', 'shoulders', 'chest', 'hands', 'legs', 'feet', 'ring', 'necklace', 'artifact', 'tool'].includes(slot);
/** What the smith works on. */
export const smiths = (slot: string) => !['tome', 'mount', 'holder'].includes(slot);
export const noReforge = (t: ItemTemplate) => !!t.forge && !t.forge.reforge;
export const noUpgrade = (t: ItemTemplate) => t.forge?.upgrade === false;
/** The line on an exclusive piece's card; '' where neither could ever be done. */
export function forgeRules(t: ItemTemplate): string {
  const r = reforges(t.slot) && !noReforge(t), u = smiths(t.slot) && !noUpgrade(t);
  if (reforges(t.slot)) return r ? (u ? __t('It can be reforged and upgraded.') : __t('It can be reforged, not upgraded.')) : u ? __t('It can be upgraded, not reforged.') : __t('It cannot be reforged or upgraded.');
  return smiths(t.slot) && !u ? __t('It cannot be upgraded.') : '';
}
