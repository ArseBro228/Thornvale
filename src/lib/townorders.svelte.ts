// v0.37.1: the orders of the towns. The craftsman of every city workshop asks the hero for a few pieces they can make; everything comes in one answer, town_orders_state().
import { supabase } from './supabase';
import { act, game, toast } from './game.svelte';
import { __t, trData, trObj } from './i18n/index.svelte';
import { rarityName, type Recipe, type Station } from './types';

export interface TownOrder {
  id: number; city: string; station: Station; /** the building to walk to */ spot: string | null;
  /** 1 plain work in numbers, 2 their best, 3 special work */ slot: 1 | 2 | 3;
  recipe: string; kind: 'item' | 'resource' | 'consumable'; what: string; qty: number;
  temper: string | null; rarity: string | null; quality: string | null;
  prof: string; tier: number; gold: number; xp: number; until: string; done: boolean;
  /** pieces in the bag that will do, and which of them would go */ have: number; take: number[];
}
export interface TownOrdersState {
  rank: number; filled: number; limit: number; today: number; city: string | null; station: Station | null; day_ends: string; orders: TownOrder[];
}

let raw = $state.raw<TownOrdersState | null>(null);
export const townOrders = {
  get state(): TownOrdersState | null { return raw; },
};

export async function loadTownOrders() {
  const { data, error } = await supabase.rpc('town_orders_state');
  if (!error) raw = (data ?? null) as TownOrdersState | null;
}

export async function fillTownOrder(o: TownOrder) {
  const s = await act<TownOrdersState & { paid: number; taught: number; up: boolean }>('town_order_fill', { p_id: o.id });
  if (!s) { await loadTownOrders(); return; }
  raw = s;
  toast(s.up ? __t('Handed in: {0} gold. The craftsmen know you better now: {1}.', [s.paid.toLocaleString(), RANKS[s.rank].name]) : __t('Handed in: {0} gold.', [s.paid.toLocaleString()]));
}

/** Mirrors town_rank(): how many orders in all a rank takes. */
export const RANKS: { name: string; at: number }[] = trObj([
  { name: 'New here', at: 0 }, { name: 'Known', at: 5 }, { name: 'Trusted', at: 20 }, { name: 'Sought after', at: 60 }, { name: 'Master of the towns', at: 150 },
]);

const LINES: Record<Station, string[]> = trObj({
  melee: [
    'The watch is taking on new people, and they cannot all share one kit.',
    'A caravan leaves at dawn. I promised them steel, and I have two hands.',
    'My apprentice burned a whole batch. Nobody needs to know.',
  ],
  ranged: [
    'The hunters go out for a week, and half of them lost their gear in the last rain.',
    'The wall wants archers, and archers want gear that does not creak.',
    'I had it all ready. Then somebody paid double and took it.',
  ],
  arcane: [
    'The students are back, and they break everything.',
    'A scholar needs it before the new moon. Do not ask what for.',
    'Three buyers and one of me. You see the problem.',
  ],
  jewelry: [
    'There is a wedding in the upper street, and the whole family wants to shine.',
    'A trader takes it to the coast. Nobody there has seen good work in years.',
    'Small work, and my eyes are not what they were.',
  ],
  general: [
    'The builders eat through my stock faster than I can fill the shelves.',
    'Everybody wants it today. Nobody asked yesterday.',
    'The road crews leave tomorrow and have nothing in the wagon.',
  ],
  alchemy: [
    'Half the street is coughing, and the other half is about to.',
    'The watch came by and emptied the shelf.',
    'A party goes down into the deep places tomorrow. They had better take this along.',
  ],
});
const SPECIAL: string[] = trObj([
  'A buyer came in who knows exactly what to ask for, and pays for it.',
  'This one is for a name you would know. It has to be right.',
  'I could do it myself. I would rather see if you can.',
]);
/** What the craftsman says about it: the same words for the same order. */
export const orderLine = (o: TownOrder): string => (o.slot === 3 ? SPECIAL : LINES[o.station])[o.id % 3];

export const recipeOf = (o: TownOrder): Recipe | undefined => game.recipes.find((r) => r.id === o.recipe);
export function orderName(o: TownOrder): string {
  const r = recipeOf(o);
  return !r ? o.what : o.kind === 'consumable' ? trData(r.name, 'Consumable') : o.kind === 'resource' ? (game.resources[o.what]?.name ?? r.name) : r.name;
}
/** Pieces that would go though they are more than was asked for: rarer than the pattern's own rarity, or tempered. */
export function toldFirst(o: TownOrder): string | null {
  if (o.kind !== 'item') return null;
  const base = o.rarity ?? game.itemBrief[o.what]?.rarity ?? 'trash';
  const rare = o.take.map((id) => game.me?.inventory.find((e) => e.id === id)).find((e) => e && ((e.rarity && e.rarity !== base) || (e.temper && !o.temper) || e.heart));
  if (!rare) return null;
  return rare.rarity && rare.rarity !== base
    ? __t('This hands in a piece that is {0}. They pay the same for a plain one. Hand it in?', [rarityName(rare.rarity)])
    : __t('This hands in a tempered piece. They pay the same for a plain one. Hand it in?');
}
