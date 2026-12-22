// v0.34.5: the hero's Combo book, loaded once and kept: the book page shows it at once, and a fight adds the book's
// share (mastery) to what a combo is said to win.
import { supabase } from './supabase';
import { errText } from './logtext.svelte';
import type { ComboState } from './combos';
import type { DmgType } from './types';

export interface ComboPage { id: string; state: ComboState; by: DmgType; name: string; at: string; first?: string | null }
export interface GrandFx { heal?: number; shield?: number; mana?: number; weak?: [number, number]; splash?: number; cds?: number; swings?: number; crack?: number }
export interface GrandPage {
  n: number; riddle: string; steps: number; first?: string; first_at?: string;
  /** Only once this hero has landed it: */
  id?: string; name?: string; blurb?: string; recipe?: ComboState[]; dtype?: DmgType; m?: number; fx?: GrandFx;
}
export interface Book { combos: ComboPage[]; total: number; grand: GrandPage[]; mastery: number }

export const comboBook = $state<{ book: Book | null; hero: string | null; err: string }>({ book: null, hero: null, err: '' });
let busy = false;

/** Loads the book of this hero. Without `again` a book that is already here is kept. */
export async function loadComboBook(hero: string, again = false) {
  if (busy || (!again && comboBook.hero === hero)) return;
  busy = true;
  try {
    if (comboBook.hero !== hero) comboBook.book = null;
    comboBook.hero = hero;
    const { data, error } = await supabase.rpc('combo_book');
    comboBook.err = error ? errText(error) : '';
    if (data) comboBook.book = data as Book;
  } finally { busy = false; }
}
