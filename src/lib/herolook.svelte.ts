// v0.39.0: looking at another hero: who they are and what they wear (hero_look). The window is HeroLook.svelte.
import { game, toast } from './game.svelte';
import { wornOf, type Worn } from './gearslots';
import { errText } from './logtext.svelte';
import { supabase } from './supabase';
import type { InventoryEntry } from './types';

export interface HeroSeen {
  id: string; name: string; /** v0342: worn under the name, and how many of its three seals are earned */ title?: string | null; title_step?: number | null; level: number; race: string | null; class: string | null; subclass: string | null; side: string | null; portrait: 'm' | 'f' | null;
  guild: { tag: string; name: string; color: string | null } | null;
  gear: InventoryEntry[];
}
export const seen = $state<{ hero: HeroSeen | null; busy: string | null }>({ hero: null, busy: null });

export async function lookAt(name: string): Promise<void> {
  if (!game.me || seen.busy) return;
  seen.busy = name;
  try {
    const { data, error } = await supabase.rpc('hero_look', { p_name: name });
    if (error || !data) toast(errText(error), 'error');
    else seen.hero = { ...(data as HeroSeen), gear: (data as HeroSeen).gear ?? [] };
  } finally { seen.busy = null; }
}
export const wornBy = (h: HeroSeen): Worn => wornOf(h.gear.map((e) => ({ ...e, equipped: true })));
