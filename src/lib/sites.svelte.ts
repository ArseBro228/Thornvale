// v0.22.11: resource sites. Every gathering place is a site: wild (monsters lair there), safe (kept by a town),
// cleared (a guild beat the lair's brood a short while ago) or an enterprise (a guild's works stand on it).
import { errText } from './logtext.svelte';
import { supabase } from './supabase';
import { game, refresh, toast, serverNow } from './game.svelte';
import { loadGuild } from './guild.svelte';
import { loadSettlements, settle, typeOf, type Settlement, type SettlementType } from './settlement.svelte';
import type { GatherKind, Zone } from './types';

export type SiteState = 'wild' | 'safe' | 'cleared' | 'enterprise';
export interface SiteRules { ambush_secs: number; rich: number; tithe: number; clear_hours: number; lair_hp: number; types: Record<GatherKind, string> }
export interface SiteClear { zone: string; guild_id: string; until: string; by: string | null }

/** Used until the server's numbers arrive (and on a server that has not been updated yet). */
const RULES: SiteRules = {
  ambush_secs: 600, rich: 0.25, tithe: 0.2, clear_hours: 24, lair_hp: 1.5,
  types: { mine: 'mine', forest: 'sawmill', herbs: 'garden', water: 'fishery' },
};
export const siteRules = (): SiteRules => settle.data?.site_rules ?? RULES;

/** The works a guild has founded on this site, if any. */
export const siteWorks = (z: Zone | null | undefined): Settlement | null =>
  (z?.gather && settle.data?.settlements.find((s) => s.site === z.id)) || null;
export const siteCleared = (z: Zone | null | undefined): SiteClear | null =>
  (z?.gather && (settle.data?.clears ?? []).find((k) => k.zone === z.id && new Date(k.until).getTime() > serverNow())) || null;

export function siteState(z: Zone | null | undefined): SiteState | null {
  if (!z?.gather || !z.site) return null;   // not a site, or a server from before v0.22.11
  if (siteWorks(z)) return 'enterprise';
  if (z.site === 'safe') return 'safe';
  return siteCleared(z) ? 'cleared' : 'wild';
}
/** The building that fits a site: a mine at a mine site, a sawmill in a timberwood... */
export const siteType = (z: Zone): SettlementType | undefined => (z.gather ? typeOf(siteRules().types[z.gather]) : undefined);

export const SITE_LABEL: Record<SiteState, { icon: string; name: string }> = {
  wild: { icon: '☠', name: 'Wild: a monster lair' },
  safe: { icon: '🛡', name: 'Safe: kept by the town' },
  cleared: { icon: '🚩', name: 'Lair cleared' },
  enterprise: { icon: '🏗', name: 'Guild works' },
};

async function after() {
  await Promise.all([loadSettlements(), refresh(), loadGuild()]);
}
/** Fight the brood of the lair you stand in (your guild must hold the land). */
export async function siteClear() {
  game.busy = true;
  try {
    const { error } = await supabase.rpc('site_clear');
    if (error) return toast(errText(error), 'error');
    game.lastBattle = null;
    game.mapOpen = false;
    game.wantTab = 'adventure';
    await refresh();
  } finally {
    game.busy = false;
  }
}
/** Found the works that fit the cleared site you stand in (officers; paid from the treasury). */
export async function siteFound(name: string | null) {
  game.busy = true;
  try {
    const { error } = await supabase.rpc('site_found', { p_name: name || null });
    if (error) return toast(errText(error), 'error');
    toast('Founded. The works stand on the site now: it is safe, and they fill their storage for the guild.');
    await after();
  } finally {
    game.busy = false;
  }
}
