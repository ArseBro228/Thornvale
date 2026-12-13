// v0.21.8: Cooking: the Larder (your dishes, what is active, the world's discoveries) and the pot.
import { supabase } from './supabase';
import { act, game } from './game.svelte';
import { __t, i18n, trData, trObj } from './i18n/index.svelte';

export interface Dish {
  id: number; name: string; name_parts?: { adj: string; ing: string; noun: string }; method: string; drink: boolean; tier: number; strength: number;
  main: string; side: string | null; harmony: number; minutes: number; bonus: Record<string, number>; ingredients?: Record<string, number>;
  qty?: number; made?: number; discovered_name?: string | null; first?: boolean;
}
export interface Larder {
  dishes: Dish[];
  active: { slot: 'meal' | 'drink'; id: number; name: string; name_parts?: Dish['name_parts']; until: string; bonus: Record<string, number> }[];
  world: (Dish & { discovered_at: string })[];
  world_count: number; burn_base: number; skill: number;
}
export interface PotPreview extends Omit<Dish, 'id'> { burn: number; portions: number; known: boolean; mine: boolean }

// v0.22.0: a dish's English name is "<Adjective> <Ingredient> <Kind>". Other languages need the adjective to agree
// with the kind of dish, so the name is rebuilt from its parts: "Ситний бульйон (Ячмінь)".
const DISH_KIND: Record<string, string> = trObj({
  hearty_broth: 'Hearty Broth', hearty_stew: 'Hearty Stew', hearty_roast: 'Hearty Roast', hearty_fry: 'Hearty Fry', hearty_pie: 'Hearty Pie', hearty_salad: 'Hearty Salad', hearty_brew: 'Hearty Brew',
  vigor_broth: 'Restoring Broth', vigor_stew: 'Restoring Stew', vigor_roast: 'Restoring Roast', vigor_fry: 'Restoring Fry', vigor_pie: 'Restoring Pie', vigor_salad: 'Restoring Salad', vigor_brew: 'Restoring Brew',
  bright_broth: 'Bright Broth', bright_stew: 'Bright Stew', bright_roast: 'Bright Roast', bright_fry: 'Bright Fry', bright_pie: 'Bright Pie', bright_salad: 'Bright Salad', bright_brew: 'Bright Brew',
  fiery_broth: 'Fiery Broth', fiery_stew: 'Fiery Stew', fiery_roast: 'Fiery Roast', fiery_fry: 'Fiery Fry', fiery_pie: 'Fiery Pie', fiery_salad: 'Fiery Salad', fiery_brew: 'Fiery Brew',
  stony_broth: 'Stout Broth', stony_stew: 'Stout Stew', stony_roast: 'Stout Roast', stony_fry: 'Stout Fry', stony_pie: 'Stout Pie', stony_salad: 'Stout Salad', stony_brew: 'Stout Brew',
  keen_broth: 'Keen Broth', keen_stew: 'Keen Stew', keen_roast: 'Keen Roast', keen_fry: 'Keen Fry', keen_pie: 'Keen Pie', keen_salad: 'Keen Salad', keen_brew: 'Keen Brew',
  swift_broth: 'Nimble Broth', swift_stew: 'Nimble Stew', swift_roast: 'Nimble Roast', swift_fry: 'Nimble Fry', swift_pie: 'Nimble Pie', swift_salad: 'Nimble Salad', swift_brew: 'Nimble Brew',
  lucky_broth: 'Lucky Broth', lucky_stew: 'Lucky Stew', lucky_roast: 'Lucky Roast', lucky_fry: 'Lucky Fry', lucky_pie: 'Lucky Pie', lucky_salad: 'Lucky Salad', lucky_brew: 'Lucky Brew',
  bland_broth: 'Bland Broth', bland_stew: 'Bland Stew', bland_roast: 'Bland Roast', bland_fry: 'Bland Fry', bland_pie: 'Bland Pie', bland_salad: 'Bland Salad', bland_brew: 'Bland Brew',
});
export function dishName(d: { name: string; name_parts?: { adj: string; ing: string; noun: string } | null }): string {
  const p = d.name_parts;
  if (i18n.lang === 'en' || !p) return d.name;
  const kind = DISH_KIND[`${p.adj}_${p.noun}`];
  return kind ? __t('{0} ({1})', [kind, trData(p.ing)]) : d.name;
}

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
    await loadLarder();
    const dish = cooking.larder?.dishes.find((x) => x.id === r.dish_id);
    const name = dish ? dishName(dish) : r.name;
    game.toast = {
      text: r.made ? `You cook ${r.made} × ${name}${r.new ? '. A new dish: you discovered it' : ''}.${r.burnt ? ` ${r.burnt} burnt.` : ''}` : `It burnt. Nothing to eat.`,
      kind: r.made ? 'ok' : 'error',
    };
  }
  return r;
}
export async function eatDish(id: number) {
  const r = await act('eat_dish', { p_dish: id });
  if (r) await loadLarder();
}
