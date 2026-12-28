// v0.39.4: how the other heroes in a fight look. hero_look() answers for one name at a time, so an answer is kept.
import { SvelteMap } from 'svelte/reactivity';
import { loadArt } from './gearart.svelte';
import { outfit } from './gearslots';
import { wornBy, type HeroSeen } from './herolook.svelte';
import { heroUrl } from './stage';
import { supabase } from './supabase';

const KEEP = 10 * 60_000;
const asked = new Map<string, number>();
const urls = new SvelteMap<string, string>();

/** The dressed figure of another hero, once it is known. */
export const figureOf = (name: string): string | null => urls.get(name) ?? null;
/** Ask for the looks of these heroes. A hero nobody can look at simply is not drawn. */
export async function loadFigures(names: string[]): Promise<void> {
  const now = Date.now();
  for (const name of names) {
    if (now - (asked.get(name) ?? -KEEP) < KEEP) continue;
    asked.set(name, now);
    const { data } = await supabase.rpc('hero_look', { p_name: name });
    if (!data) continue;
    const h = data as HeroSeen;
    await loadArt();
    urls.set(name, heroUrl({ race: h.race, look: h.portrait }, outfit(wornBy(h))));
  }
}
