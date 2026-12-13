// v0.20.0: the six kingdoms and the Free City of Ashcross. A hero picks a side once; changing later costs gold.
import { supabase } from './supabase';
import { act } from './game.svelte';
import { trData } from './i18n/index.svelte';

export interface Side {
  id: string;
  name: string;
  kind: 'kingdom' | 'neutral';
  dir: string;
  capital: string;
  towns: string;
  home_race: string | null;
  color: string;
  crest: string;
  blurb: string;
  lore: string;
  advantage: string;
  drawback: string;
  later: string;
  suits: string;
  sort: number;
  /** Perk numbers, e.g. auction_fee_mult. */
  fx?: Record<string, number>;
}

export const sides = $state<{ list: Side[]; loaded: boolean }>({ list: [], loaded: false });

export async function loadSides() {
  if (sides.loaded) return;
  const { data, error } = await supabase.from('sides')
    .select('id, name, kind, dir, capital, towns, home_race, color, crest, blurb, lore, advantage, drawback, later, suits, sort, fx').order('sort');
  if (error) return;
  sides.list = (data ?? []) as Side[];
  sides.loaded = true;
}

export const sideOf = (id: string | null | undefined): Side | null => (id ? sides.list.find((s) => s.id === id) ?? null : null);
export function sideName(id: string | null | undefined): string {
  const s = sideOf(id);
  return s ? trData(s.name) : id ?? '';
}

export const sideChangeCost = (level: number) => 500 * Math.max(1, level);
export const SIDE_CHANGE_DAYS = 7;

export const chooseSide = (id: string) => act<null>('choose_side', { p_side: id });
export const changeSide = (id: string) => act<null>('change_side', { p_side: id });
