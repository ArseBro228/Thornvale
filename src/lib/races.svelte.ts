// v0.19.6: playable races. The list comes from the races table; a hero picks one once.
import { supabase } from './supabase';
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
  const { data, error } = await supabase.from('races').select('id, name, blurb, lore, bonus, drawback, home, sort').order('sort');
  if (error) return;
  races.list = (data ?? []) as Race[];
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
