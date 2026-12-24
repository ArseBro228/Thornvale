// v0.20.0: the six kingdoms and the Free City of Ashcross. A hero picks a side once; changing later costs gold.
import { supabase } from './supabase';
import { contentRevs, keptQuery } from './contentcache';
import { act } from './game.svelte';
import { englishOf, trData } from './i18n/index.svelte';

export interface Side {
  id: string;
  name: string;
  kind: 'kingdom' | 'neutral' | 'crown' | 'fallen';   // v0.33.5 crown: a player kingdom; v0.33.6 fallen: one that ended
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
  // v0.25.9: kept on the device while unchanged (see contentcache.ts).
  const data = await keptQuery<Side>('sides', 'sides', () => supabase.from('sides')
    .select('id, name, kind, dir, capital, towns, home_race, color, crest, blurb, lore, advantage, drawback, later, suits, sort, fx').order('sort'));
  if (!data) return;
  sides.list = data;
  sides.loaded = true;
}

/** v0.33.6: a kingdom was crowned or fell since the list was read. */
export async function reloadSides() {
  await contentRevs(true);
  sides.loaded = false;
  await loadSides();
}
/** The sides a hero can belong to today. */
export const openSides = (): Side[] => sides.list.filter((s) => s.kind !== 'fallen');

export const sideOf = (id: string | null | undefined): Side | null => (id ? sides.list.find((s) => s.id === id) ?? null : null);
/** v0.40.3: the id of a kingdom's capital (a zone). Its name is in the player's language, so the name is no id. */
export const capitalId = (side: Side | null | undefined): string | undefined => (side ? englishOf(side.capital).toLowerCase() : undefined);
export function sideName(id: string | null | undefined): string {
  const s = sideOf(id);
  return s ? trData(s.name) : id ?? '';
}

export const sideChangeCost = (level: number) => 500 * Math.max(1, level);
export const SIDE_CHANGE_DAYS = 7;

export const chooseSide = (id: string) => act<null>('choose_side', { p_side: id });
export const changeSide = (id: string) => act<null>('change_side', { p_side: id });
