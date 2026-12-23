// v0.36.5: the hero's own house in a city (chest, bed, five sizes) and the workshops the hero has built. Kept apart from city.svelte.ts: everything comes in one answer, homes_state().
import { supabase } from './supabase';
import { act, game, serverNow } from './game.svelte';
import { __t, fmtDur, plural, trObj } from './i18n/index.svelte';
import type { InventoryEntry, Station } from './types';

export interface HomeSize { size: number; name: string; blurb: string; gold: number; mats: Record<string, number>; secs: number; items: number; goods: number; rested: number; /** how many rooms fit in */ rooms: number }
export interface Home {
  id: number; size: number; /** while the builders are at work */ ready_at: string | null; paid: number; bought_at: string;
  items: InventoryEntry[]; goods: Record<string, number>;
  more: {
    rooms: { kind: RoomKind; /** 0 = being built */ level: number; ready_at: string | null; paid: number }[];
    /** what the chest holds, with the Cellar */ space: { items: number; goods: number };
    beds: { bed: number; id: string; qty: number; planted_at: string; ready_at: string }[];
    trophies: Boss[]; /** what can grow in a garden: how long it takes, and the Herbalism it needs */ plants: { id: string; secs: number; need: number }[] | null;
  };
}
/** v0.36.9: the rooms of a house. */
export type RoomKind = 'cellar' | 'kitchen' | 'garden' | 'study' | 'trophies';
export interface RoomLevel { level: number; /** the size of the house it needs */ size: number; gold: number; mats: Record<string, number>; secs: number; fx: Record<string, number> }
export interface RoomInfo { kind: RoomKind; name: string; blurb: string; levels: RoomLevel[] }
export interface Boss { id: string; name: string; level: number; kills: number }
export interface ShopGrade {
  grade: number; name: string; /** the best tier it can work with */ tier: number; /** how long the builders take */ secs: number; quality: number; speed: number;
}
export interface OwnShop { station: Station; /** 0 = a building site */ grade: number; /** while the builders are at work on the next grade */ ready_at: string | null; /** materials that wait on the site for the next grade */ brought: Record<string, number> }
export interface HomesState {
  city: string; sold_here: boolean; at: 'homes' | 'plots' | null; price: number; refund: number; rested_hours: number;
  sizes: HomeSize[]; home: Home | null; homes: { city: string; size: number; items: number; goods: number }[];
  /** the kinds of room, and the XP from fights that one trophy adds while Rested */ rooms: RoomInfo[]; trophy_xp: number;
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
export const buildRoom = (kind: RoomKind) => run<number>('home_room_build', { p_kind: kind });
export const removeRoom = (kind: RoomKind) => run<number>('home_room_remove', { p_kind: kind });
export const plantBeds = (plant: string, beds: number) => run<number>('home_plant', { p_plant: plant, p_beds: beds });
export const harvest = (again: boolean) => run<{ got: Record<string, number>; total: number; again: number; left: number }>('home_harvest', { p_again: again });
export const hangTrophies = (ids: string[] | null) => run<number>('home_hang', { p_monsters: ids });
export const unhangTrophy = (id: string) => run('home_unhang', { p_monster: id });
/** The bosses this hero has beaten, the strongest first. */
export async function loadBosses(): Promise<Boss[]> {
  const { data } = await supabase.rpc('home_bosses');
  return (data ?? []) as Boss[];
}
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
export function rested(now = serverNow()): { pct: number; /** with the Study and with the trophies */ work: number; fight: number; secs: number } {
  const c = game.me?.character;
  const secs = secsTo(c?.rested_until, now);
  if (secs <= 0) return { pct: 0, work: 0, fight: 0, secs: 0 };
  const pct = Number(c?.rested_pct ?? 0);
  return { pct, work: pct + Number(c?.rested_work ?? 0), fight: pct + Number(c?.rested_fight ?? 0), secs };
}
/** "+14% XP", or "+17% XP from fights, +34% from work" with trophies or a Study. */
export const restText = (r: { pct: number; work: number; fight: number }): string =>
  r.work === r.pct && r.fight === r.pct ? __t('+{0} XP', [pct(r.pct)]) : __t('+{0} XP from fights, +{1} from work', [pct(r.fight), pct(r.work)]);
export const pct = (x: number) => `${Math.round(x * 100)}%`;
/** The chest is full: what the player reads when only a part of the materials found room. */
export const partMoved = (asked: number, moved: number) => (moved < asked ? __t('Only {0} of {1} found room.', [moved.toLocaleString(), asked.toLocaleString()]) : null);
