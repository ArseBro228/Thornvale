// v0.21.8: Cooking: the Larder (your dishes, what is active, the world's discoveries) and the pot.
import { supabase } from './supabase';
import { errText } from './errtext';
import { act, game } from './game.svelte';
import { __t, herbed, i18n, trData, trObj } from './i18n/index.svelte';

/** v0.38.7: herb = the name of the extra herb. */
export interface DishParts { adj: string; ing: string; noun: string; herb?: string }
export interface Dish {
  id: number; name: string; name_parts?: DishParts; method: string; drink: boolean; tier: number; strength: number;
  main: string; side: string | null; harmony: number; minutes: number; bonus: Record<string, number>; ingredients?: Record<string, number>;
  qty?: number; made?: number; discovered_name?: string | null; first?: boolean;
  /** v0.31.9: 0 Plain, 1 Good, 2 Fine, 3 Masterwork; base_id is the Plain (discovered) dish. */
  quality?: number; base_id?: number; /** v0.38.7: the extra herb. Its base_id is the plain dish. */ herb?: string | null;
}
export interface Larder {
  dishes: Dish[];
  active: { slot: 'meal' | 'drink'; id: number; name: string; name_parts?: Dish['name_parts']; until: string; bonus: Record<string, number>; quality?: number }[];
  world: (Dish & { discovered_at: string })[];
  world_count: number; burn_base: number; skill: number;
  /** v0.32.0: the meters (0-100) and the Master Cook's tips; hint_at = when the next tip can be asked. */
  hunger?: number; thirst?: number; hints?: CookHint[]; hint_at?: string | null;
}
export interface CookHint { virtue: string; method: Method; a: string; b: string; at: string }
/** v0.32.0: a meter at or above this gives its bonus. */
export const FED_LINE = 50;
export interface PotPreview extends Omit<Dish, 'id' | 'quality' | 'herb'> {
  /** v0.38.7: what the extra herb gives (already in `bonus`). */ herb?: Record<string, number> | null;
  burn: number; portions: number; known: boolean; mine: boolean;
  /** v0.31.9: chance of Plain, Good, Fine, Masterwork for this cook here; seconds a pot takes; cooking in a city Kitchen. */
  quality?: number[]; secs?: number; kitchen?: boolean; /** v0.36.9: at home, in the hero's own Kitchen */ home?: boolean; /** v0.32.6: the camp station that helps this pot */ station?: string | null;
  /** v0.32.0: nobody has cooked this pot yet: only main, drink and a strength range are told. */
  hidden?: boolean; strength_lo?: number; strength_hi?: number;
}

// v0.31.9: dish quality.
export const QUALITY: string[] = trObj({ q: ['Plain', 'Good', 'Fine', 'Masterwork'] }).q;
export const QUALITY_MULT = [1, 1.15, 1.3, 1.5];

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
export function dishName(d: { name: string; name_parts?: DishParts | null }): string {
  const p = d.name_parts;
  if (i18n.lang === 'en' || !p) return d.name;
  const kind = DISH_KIND[`${p.adj}_${p.noun}`];
  if (!kind) return d.name;
  const name = __t('{0} ({1})', [kind, trData(p.ing)]);
  return p.herb ? herbed(name, p.herb) : name;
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
  brew: { name: 'Brew', icon: '🫖', does: 'A drink for work and travel: Bright and Lucky up. Needs water, milk, sap or honey.' },
});
export const VIRTUE: Record<string, string> = trObj({
  hearty: 'Hearty', vigor: 'Vigor', bright: 'Bright', fiery: 'Fiery', stony: 'Stony', keen: 'Keen', swift: 'Swift', lucky: 'Lucky',
});
export const TASTE: Record<string, string> = trObj({
  savory: 'savory', sweet: 'sweet', sour: 'sour', bitter: 'bitter', spicy: 'spicy', salty: 'salty',
});
const BONUS_TEXT: Record<string, string> = trObj({
  hp_pct: 'max health', atk_pct: 'attack', def_pct: 'armor', crit: 'crit chance', dodge: 'dodge', mana_pct: 'max mana', regen: 'health regeneration a turn', gold_pct: 'gold',
  // v0.31.9: what drinks do
  gloom_res: 'less gloom damage at night', craft_speed: 'crafting speed', ambush_res: 'fewer ambushes', gather_pct: 'gathering yield',
  road_pct: 'travel time', prof_xp: 'profession XP', field_regen: 'healing outside fights', gather_extra: 'chance of an extra find while gathering',
});
export const bonusText = (b: Record<string, number>) =>
  Object.entries(b).map(([k, v]) => `${v < 0 ? '−' : '+'}${Math.round(Math.abs(v) * 1000) / 10}% ${BONUS_TEXT[k] ?? k}`).join(', ');
/** v0.31.9: what each virtue does in a meal and in a drink, for the Guide and the window. */
export const VIRTUE_DOES: Record<string, { meal: string; drink: string }> = trObj({
  hearty: { meal: 'max health', drink: 'less gloom damage at night' },
  fiery: { meal: 'attack', drink: 'crafting speed' },
  stony: { meal: 'armor', drink: 'fewer ambushes on roads and while gathering' },
  keen: { meal: 'crit chance', drink: 'gathering yield' },
  swift: { meal: 'dodge', drink: 'shorter journeys' },
  bright: { meal: 'max mana', drink: 'profession XP' },
  vigor: { meal: 'health regeneration a turn', drink: 'healing outside fights' },
  lucky: { meal: 'gold', drink: 'extra finds while gathering' },
});

export const cooking = $state({ larder: null as Larder | null });

export async function loadLarder() {
  const { data } = await supabase.rpc('larder');
  cooking.larder = (data as Larder) ?? null;
}
export async function previewPot(items: Record<string, number>, method: Method): Promise<{ dish?: PotPreview; error?: string }> {
  const { data, error } = await supabase.rpc('cook_preview', { p_items: items, p_method: method });
  if (error) return { error: errText(error) };
  return { dish: data as PotPreview };
}
// v0.31.9: cooking is a job that takes a little time; the pots are cooked when it ends.
export async function cookPot(items: Record<string, number>, method: Method, times = 1) {
  const r = await act<{ started: boolean; name: string; name_parts?: Dish['name_parts']; n: number; secs: number }>('cook', { p_items: items, p_method: method, p_times: times });
  if (r?.started) {
    const name = dishName(r);
    const total = Math.round(r.n * r.secs);
    const dur = total >= 120 ? __t('{0} min', [Math.round(total / 60)]) : __t('{0} s', [total]);
    game.toast = { text: r.n === 1 ? `Cooking ${name}: ${dur}.` : `Cooking ${r.n} pots of ${name}: ${dur}.`, kind: 'ok' };
  }
  return r;
}
/** v0.31.9: the line a finished cooking job leaves (craft_last.cook). */
export interface CookResult { dish_id: number; name: string; made: number; burnt: number; new: boolean; kept?: number; best?: number;
  quality?: { plain: number; good: number; fine: number; masterwork: number } }
export function cookResultText(name: string, r: CookResult): string {
  if (!r.made) return `${name}: every pot burnt. Nothing to eat.`;
  const q = r.quality;
  const kinds = q ? ([[q.masterwork, 3], [q.fine, 2], [q.good, 1], [q.plain, 0]] as const).filter(([n]) => n > 0).map(([n, i]) => `${n} ${QUALITY[i]}`).join(', ') : '';
  const out = [kinds ? `${name}: ${r.made} portions (${kinds}).` : `${name}: ${r.made} portions.`];
  if (r.new) out.push(`A new dish: you discovered it.`);
  if (r.burnt) out.push(`Pots burnt: ${r.burnt}.`);
  if (r.kept) out.push(`Ingredients left over: ${r.kept}.`);
  return out.join(' ');
}
export async function eatDish(id: number) {
  const r = await act('eat_dish', { p_dish: id });
  if (r) await loadLarder();
}
// v0.32.0: a sip of water, and the Master Cook's tip.
export async function drinkWater(id: string) {
  const r = await act<{ hunger: number; thirst: number }>('drink_water', { p_res: id });
  if (r) await loadLarder();
  return r;
}
/** v0.32.3: a feast at a burning camp or in a Kitchen: three times the ingredients, served to everyone at the fire. */
export async function cookFeast(items: Record<string, number>, method: Method) {
  const r = await act<{ served: number; dish?: string; name_parts?: Dish['name_parts']; quality?: number }>('cook_feast', { p_items: items, p_method: method });
  if (r) await loadLarder();
  return r;
}
export async function askHint() {
  const r = await act<CookHint>('cook_hint', {});
  if (r) await loadLarder();
  return r;
}
