// v0.36.5: the hero's own house in a city (chest, bed, five sizes) and the workshops the hero has built. Kept apart from city.svelte.ts: everything comes in one answer, homes_state().
import { supabase } from './supabase';
import { act, game, serverNow } from './game.svelte';
import { __t, fmtDur, plural, trObj } from './i18n/index.svelte';
import type { InventoryEntry, Station } from './types';

export interface HomeSize { size: number; name: string; blurb: string; gold: number; mats: Record<string, number>; secs: number; items: number; goods: number; rested: number }
export interface Home {
  id: number; size: number; /** while the builders are at work */ ready_at: string | null; paid: number; bought_at: string;
  items: InventoryEntry[]; goods: Record<string, number>;
}
export interface ShopGrade {
  grade: number; name: string; /** the best tier it can work with */ tier: number; /** how long the builders take */ secs: number; quality: number; speed: number;
}
export interface OwnShop { station: Station; /** 0 = a building site */ grade: number; /** while the builders are at work on the next grade */ ready_at: string | null; /** materials that wait on the site for the next grade */ brought: Record<string, number> }
export interface HomesState {
  city: string; sold_here: boolean; at: 'homes' | 'plots' | null; price: number; refund: number; rested_hours: number;
  sizes: HomeSize[]; home: Home | null; homes: { city: string; size: number; items: number; goods: number }[];
  grades: ShopGrade[]; /** what each grade of each workshop takes */ shop_mats: Record<Station, Record<string, number>[]>;
  shops: OwnShop[]; elsewhere: { city: string; station: Station; grade: number; ready_at: string | null }[];
}

let raw = $state.raw<HomesState | null>(null);
export const homes = {
  get state(): HomesState | null { return raw; },
};

export async function loadHomes() {
  const { data, error } = await supabase.rpc('homes_state');
  raw = error ? null : ((data ?? null) as HomesState | null);
}

/** An action at home or in a workshop, then a fresh look at both. */
async function run<T>(fn: string, args?: Record<string, unknown>): Promise<T | null> {
  const r = await act<T>(fn, args);
  await loadHomes();
  return r;
}
export const buyHome = () => run('home_buy');
export const buildHome = () => run('home_upgrade');
export const sellHome = () => run<number>('home_sell');
export const sleepHome = () => run('home_sleep');
export const storeHome = (items: number[], goods: Record<string, number> = {}) => run<{ items: number; goods: number }>('home_store', { p_items: items, p_goods: goods });
export const takeHome = (items: number[], goods: Record<string, number> = {}) => run<{ items: number; goods: number }>('home_take', { p_items: items, p_goods: goods });
/** Brings what the hero has of the materials for the next grade; when everything is there the builders start. */
export const buildShop = (station: Station) => run<{ brought: number; missing: number; started: boolean }>('shop_build', { p_station: station });
export const unbuildShop = (station: Station) => run<number>('shop_unbuild', { p_station: station });

/** The six kinds of workshop, with the icon of the city's own (PlaceIcon). */
export const SHOP_KINDS: Record<Station, { name: string; short: string; makes: string; icon: string }> = trObj({
  melee: { name: 'Melee Workshop', short: 'Melee', makes: 'melee weapons, heavy and medium armor, shields', icon: 'melee' },
  ranged: { name: 'Ranged Workshop', short: 'Ranged', makes: 'bows, arrows, light armor', icon: 'ranged' },
  arcane: { name: 'Arcane Workshop', short: 'Arcane', makes: 'staves, wands, robes, essences', icon: 'arcane' },
  jewelry: { name: 'Jewelry Workshop', short: 'Jewelry', makes: 'rings, pendants, artifacts', icon: 'jewelry' },
  general: { name: 'General Workshop', short: 'General', makes: 'ingots, planks, leather, tools, bags', icon: 'workshop' },
  alchemy: { name: 'Alchemy Workshop', short: 'Alchemy', makes: 'salves, potions, oils, flasks', icon: 'herbs' },
});
export const SHOP_ORDER: Station[] = ['melee', 'ranged', 'arcane', 'jewelry', 'general', 'alchemy'];

/** Mirrors own_shop_grade(): the hero's own workshop of this kind, when they stand in Craftsmen's Row and it is built. */
export function ownAt(station: Station): ShopGrade | null {
  const c = game.me?.character;
  if (!raw || !c || raw.city !== c.location || !c.city_spot?.endsWith('_plots')) return null;
  return raw.grades[(raw.shops.find((x) => x.station === station)?.grade ?? 0) - 1] ?? null;
}

/** Seconds left until a moment on the server's clock. */
export const secsTo = (iso: string | null | undefined, now = serverNow()) => (iso ? Math.max(0, (new Date(iso).getTime() - now) / 1000) : 0);
/** "6 days 4h" for long times, "3h 20m" for a day or less. */
export function longTime(secs: number): string {
  if (secs < 86400) return fmtDur(secs >= 3600 ? Math.floor(secs / 60) * 60 : secs);
  const d = Math.floor(secs / 86400), h = Math.floor((secs % 86400) / 3600);
  return h ? `${plural(d, 'day', 'days')} ${fmtDur(h * 3600)}` : plural(d, 'day', 'days');
}
/** What the last sleep at home still adds to XP (0 = nothing), and for how long. */
export function rested(now = serverNow()): { pct: number; secs: number } {
  const c = game.me?.character;
  const secs = secsTo(c?.rested_until, now);
  return secs > 0 ? { pct: Number(c?.rested_pct ?? 0), secs } : { pct: 0, secs: 0 };
}
export const pct = (x: number) => `${Math.round(x * 100)}%`;
/** The chest is full: what the player reads when only a part of the materials found room. */
export const partMoved = (asked: number, moved: number) => (moved < asked ? __t('Only {0} of {1} found room.', [moved.toLocaleString(), asked.toLocaleString()]) : null);
