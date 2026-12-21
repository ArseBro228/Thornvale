// v0.33.4: Guild Hall upgrades. Stars open tiers; the leader buys them at the Guild Hall of a kingdom capital.
import { supabase } from './supabase';
import { act, toast } from './game.svelte';
import { loadKingdom } from './kingdom.svelte';

export interface HallMat { id: string; name: string | null; qty: number; store: number; bag: number }
export interface HallUpgrade {
  id: string;
  tier: number;
  name: string;
  blurb: string;
  gold: number;
  mats: HallMat[];
  owned: boolean;
  bought_at: string | null;
  on: boolean;
}
export interface HallState {
  guild: string | null;
  rank: string | null;
  stars: number;
  glory: number;
  treasury: number | null;
  hall: string | null;
  capitals: string[];
  upgrades: HallUpgrade[];
}

export const hall = $state({ data: null as HallState | null, missing: false });

export async function loadHall() {
  const { data, error } = await supabase.rpc('guild_hall_state');
  if (error) {
    hall.missing = true;
    return;
  }
  hall.missing = false;
  hall.data = (data ?? null) as HallState | null;
}

export async function buyUpgrade(u: HallUpgrade) {
  const r = await act<HallState>('guild_upgrade_buy', { p_upgrade: u.id }, false);
  if (r) {
    hall.data = r;
    toast(`Your guild now has the ${u.name}.`, 'ok');
    if (u.id === 'royal_charter') void loadKingdom(); // the road to a crown appears below at once
  }
}

/** Guilds flying a War banner: id -> colour, tag, and whether they hold a Royal charter. */
export type Banners = Record<string, { color: string; tag: string; charter: boolean }>;
export async function loadBanners(): Promise<Banners> {
  const { data, error } = await supabase.rpc('guild_banners');
  if (error) return {};
  return (data ?? {}) as Banners;
}
