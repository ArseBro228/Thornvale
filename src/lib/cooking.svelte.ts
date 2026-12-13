// v0.21.8: Cooking: the Larder (your dishes, what is active, the world's discoveries) and the pot.
import { supabase } from './supabase';
import { act, game } from './game.svelte';
import { trObj } from './i18n/index.svelte';

export interface Dish {
  id: number; name: string; name_parts?: { adj: string; ing: string; noun: string }; method: string; drink: boolean; tier: number; strength: number;
  main: string; side: string | null; harmony: number; minutes: number; bonus: Record<string, number>; ingredients?: Record<string, number>;
  qty?: number; made?: number; discovered_name?: string | null; first?: boolean;
}
export interface Larder {
  dishes: Dish[];
  active: { slot: 'meal' | 'drink'; id: number; name: string; until: string; bonus: Record<string, number> }[];
  world: (Dish & { discovered_at: string })[];
  world_count: number; burn_base: number; skill: number;
}
export interface PotPreview extends Omit<Dish, 'id'> { burn: number; portions: number; known: boolean; mine: boolean }

export const METHODS = ['boil', 'stew', 'roast', 'fry', 'bake', 'raw', 'brew'] as const;
export type Method = (typeof METHODS)[number];
export const METHOD_INFO: Record<Method, { name: string; icon: string; does: string }> = trObj({
  boil: { name: 'Boil', icon: '♨', does: 'Vigor and Bright up. Needs water or milk.' },
  stew: { name: 'Stew', icon: '🍲', does: 'Hearty and Vigor up. Needs water or milk.' },
  roast: { name: 'Roast', icon: '🔥', does: 'Fiery and Hearty up.' },
  fry: { name: 'Fry', icon: '🍳', does: 'Swift and Fiery up.' },
  bake: { name: 'Bake', icon: '🥧', does: 'Stony and Hearty up. Needs grain.' },
  raw: { name: 'Raw', icon: '🥗', does: 'Keen and Swift up. Raw food keeps its toxins.' },
  brew: { name: 'Brew', icon: '🫖', does: 'A drink: Bright and Lucky up. Needs water, milk, sap or honey.' },
});
export const VIRTUE: Record<string, string> = trObj({
  hearty: 'Hearty', vigor: 'Vigor', bright: 'Bright', fiery: 'Fiery', stony: 'Stony', keen: 'Keen', swift: 'Swift', lucky: 'Lucky',
});
export const TASTE: Record<string, string> = trObj({
  savory: 'savory', sweet: 'sweet', sour: 'sour', bitter: 'bitter', spicy: 'spicy', salty: 'salty',
});
const BONUS_TEXT: Record<string, string> = trObj({
  hp_pct: 'max health', atk_pct: 'attack', def_pct: 'armor', crit: 'crit chance', dodge: 'dodge', mana_pct: 'max mana', regen: 'health regeneration a turn', gold_pct: 'gold',
});
export const bonusText = (b: Record<string, number>) =>
  Object.entries(b).map(([k, v]) => `+${Math.round(v * 1000) / 10}% ${BONUS_TEXT[k] ?? k}`).join(', ');

export const cooking = $state({ larder: null as Larder | null });

export async function loadLarder() {
  const { data } = await supabase.rpc('larder');
  cooking.larder = (data as Larder) ?? null;
}
export async function previewPot(items: Record<string, number>, method: Method): Promise<{ dish?: PotPreview; error?: string }> {
  const { data, error } = await supabase.rpc('cook_preview', { p_items: items, p_method: method });
  if (error) return { error: error.message };
  return { dish: data as PotPreview };
}
export async function cookPot(items: Record<string, number>, method: Method, times = 1) {
  const r = await act<{ dish_id: number; name: string; made: number; burnt: number; new: boolean }>('cook', { p_items: items, p_method: method, p_times: times });
  if (r) {
    game.toast = {
      text: r.made ? `You cook ${r.made} × ${r.name}${r.new ? '. A new dish: you discovered it' : ''}.${r.burnt ? ` ${r.burnt} burnt.` : ''}` : `It burnt. Nothing to eat.`,
      kind: r.made ? 'ok' : 'error',
    };
    await loadLarder();
  }
  return r;
}
export async function eatDish(id: number) {
  const r = await act('eat_dish', { p_dish: id });
  if (r) await loadLarder();
}
