// v0.19.6: playable races. The list comes from the races table; a hero picks one once.
import { supabase } from './supabase';
import { keptQuery } from './contentcache';
import { act } from './game.svelte';
import { trData } from './i18n/index.svelte';

export interface Race {
  id: string;
  name: string;
  blurb: string;
  lore: string;
  bonus: string;
  drawback: string;
  home: string | null;
  sort: number;
}

export const races = $state<{ list: Race[]; loaded: boolean }>({ list: [], loaded: false });

export async function loadRaces() {
  if (races.loaded) return;
  // v0.25.9: kept on the device while unchanged (see contentcache.ts).
  const data = await keptQuery<Race>('races', 'races', () => supabase.from('races').select('id, name, blurb, lore, bonus, drawback, home, sort').order('sort'));
  if (!data) return;
  races.list = data;
  races.loaded = true;
}

export function raceName(id: string | null | undefined): string {
  if (!id) return '';
  const r = races.list.find((x) => x.id === id);
  return r ? trData(r.name) : id;
}

export async function chooseRace(id: string) {
  await act<null>('choose_race', { p_race: id });
}
