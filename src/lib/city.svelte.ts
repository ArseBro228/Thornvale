// Cities (Hearthmoor first): belt and apothecary, smith upgrades, quests, auction house, class trainers.
// Since v0.3.5 a city is a place on the travel map and you walk between its spots before using them.
// Kept apart from game.svelte.ts so it can grow without touching the core store.
import { supabase } from './supabase';
import { game, refresh, toast } from './game.svelte';
import type { InventoryEntry } from './types';

export interface Consumable {
  id: string;
  name: string;
  heal_pct: number;
  mana_pct: number;
  price: number;
  min_level: number;
  flavor: string | null;
}

export type QuestNpc = 'captain' | 'mag' | 'wren' | 'board';
export type TrainerNpc = 'warden' | 'arcanist' | 'ranger';

export interface CitySpot {
  id: string;
  city: string;
  name: string;
  kind: 'gate' | 'quests' | 'apothecary' | 'smith' | 'auction' | 'trainer';
  npc: QuestNpc | TrainerNpc | null;
  area: 'town' | 'class_hall';
  x: number;
  y: number;
  blurb: string | null;
  sort: number;
}

export interface Initiation {
  id: string;
  npc: TrainerNpc;
  title: string;
  intro: string;
  kind: 'kill' | 'zone';
  target: string;
  need: number;
  reward_gold: number;
  reward_xp: number;
  reward_class: TrainerNpc;
  status: 'active' | 'ready' | null;
  progress: number;
}

export interface TownState {
  spot: string | null;
  walk_to: string | null;
  reset_stats_cost: number;
  reset_tree_cost: number;
  class_switch_cost: number;
  /** Stat points spent above the class base (what a stat reset gives back). */
  stats_spent: number;
  /** Passive points in the skill tree. */
  tree_spent: number;
  initiations: Initiation[];
}

export interface Quest {
  id: string;
  npc: QuestNpc;
  title: string;
  intro: string;
  min_level: number;
  kind: 'kill' | 'zone';
  target: string;
  need: number;
  repeatable: boolean;
  reward_gold: number;
  reward_xp: number;
  reward_item: string | null;
  reward_consumable: string | null;
  reward_qty: number;
  status: 'active' | 'ready' | 'claimed' | null;
  progress: number;
  times_done: number;
  available_at: string | null;
}

export interface Listing {
  id: number;
  price: number;
  seller: string;
  status: 'open' | 'sold' | 'returned';
  buyer: string | null;
  created_at: string;
  expires_at: string;
  closed_at: string | null;
  expired: boolean;
  entry: InventoryEntry & { upgrade?: number };
}

export interface CityState {
  belt: string | null;
  belt_per_fight: number;
  /** Name of the belt you wear, or null. */
  belt_item: string | null;
  pouch_max: number;
  pouch: Record<string, number>;
  shop: Consumable[];
  upgrade_max: number;
  upgrade_step: number;
  upgrades: Record<string, { upgrade: number; cost: number }>;
  quests: Quest[];
  quest_max_active: number;
  auction_level: number;
  auction_max_listings: number;
  my_listings: Listing[];
}

export const NPCS: Record<QuestNpc, { name: string; role: string; blurb: string }> = {
  captain: { name: 'Captain Brannoc', role: 'The Watch', blurb: 'A scarred old soldier who keeps the gates and the peace, in that order.' },
  mag: { name: 'Old Mag', role: 'Herbalist', blurb: 'Knows every root in the valley and most of the gossip.' },
  wren: { name: 'Sister Wren', role: 'Chapel of the Drowned', blurb: 'Lays the restless dead to rest, one way or another.' },
  board: { name: 'Bounty board', role: 'Repeatable', blurb: 'Fresh bounties every 20 hours. Only ones near your level are posted.' },
};

export const TRAINERS: Record<TrainerNpc, { name: string; blurb: string }> = {
  warden: { name: 'Marshal Hedda Strand', blurb: 'Broad as a door and about as easy to move. She teaches you to stand where others run.' },
  arcanist: { name: 'Ember-reader Osk', blurb: 'Keeps a coal in his palm that never goes out. He says it is the same one he started with.' },
  ranger: { name: 'Fenna Longstride', blurb: 'Speaks little, sees everything, and never seems to have walked in through the door.' },
};

/** Seconds to walk between two spots; same formula as the server's walk_seconds(). */
export function walkSeconds(a: CitySpot | undefined, b: CitySpot): number {
  if (!a) return 3;
  return Math.max(3, Math.round(Math.hypot(a.x - b.x, a.y - b.y)));
}

export const city = $state({
  state: null as CityState | null,
  /** null on databases older than v0.3.5 (then the City tab works from anywhere, like before). */
  town: null as TownState | null,
  spots: [] as CitySpot[],
  listings: [] as Listing[],
  browsing: false,
});

function errText(e: unknown): string {
  if (e && typeof e === 'object' && 'message' in e) return String((e as { message: string }).message);
  return String(e);
}

export async function loadCity() {
  const [{ data, error }] = await Promise.all([supabase.rpc('get_city_state'), loadTown()]);
  if (error) {
    // Database not updated yet: the City tab explains instead of breaking.
    city.state = null;
    return;
  }
  city.state = data as CityState;
}

let spotsLoaded = false;
export async function loadTown() {
  if (!spotsLoaded) {
    const { data, error } = await supabase.from('city_spots').select('*').order('sort');
    if (!error) {
      city.spots = (data ?? []) as CitySpot[];
      spotsLoaded = true;
    }
  }
  const { data, error } = await supabase.rpc('get_town');
  city.town = error ? null : (data as TownState);
}

async function call<T>(fn: string, args: Record<string, unknown>, ok?: string): Promise<T | null> {
  game.busy = true;
  try {
    const { data, error } = await supabase.rpc(fn, args);
    if (error) {
      toast(errText(error), 'error');
      return null;
    }
    if (ok) toast(ok);
    await Promise.all([refresh(), loadCity()]);
    return (data ?? true) as T;
  } finally {
    game.busy = false;
  }
}

export const buyConsumable = (id: string, qty: number, name: string) =>
  call('buy_consumable', { p_id: id, p_qty: qty }, `Bought ${qty} ${name}.`);
export const equipBelt = (id: string | null) => call('equip_belt', { p_id: id });
export const upgradeItem = (id: number) => call<number>('upgrade_item', { p_inventory_id: id });
export async function walkTo(spot: CitySpot) {
  game.busy = true;
  try {
    const { error } = await supabase.rpc('city_walk', { p_spot: spot.id });
    if (error) toast(errText(error), 'error');
    await Promise.all([refresh(), loadTown()]);
  } finally {
    game.busy = false;
  }
}
export const resetStats = () => call<number>('trainer_reset_stats', {}, 'Stats reset. Spend your points on the Hero tab.');
export const resetTree = () => call<number>('trainer_reset_tree', {}, 'Skill tree and specialization reset.');
export const acceptQuest = (id: string) => call('accept_quest', { p_id: id }, 'Quest accepted.');
export const abandonQuest = (id: string) => call('abandon_quest', { p_id: id });
export const claimQuest = (id: string) => call('claim_quest', { p_id: id }, 'Quest done. Reward collected.');
export const listItem = (id: number, price: number) =>
  call('auction_list', { p_inventory_id: id, p_price: price }, 'Listed on the auction house.');
export const cancelListing = (id: number) => call('auction_cancel', { p_listing: id }, 'Back in your bag.');

export async function buyListing(id: number) {
  const ok = await call('auction_buy', { p_listing: id }, 'Bought. It is in your bag.');
  await browse(lastQuery);
  return ok;
}

let lastQuery = { search: '', slot: '', sort: 'new', page: 0 };
export async function browse(q = lastQuery) {
  lastQuery = q;
  city.browsing = true;
  try {
    const { data, error } = await supabase.rpc('auction_browse', {
      p_search: q.search || null,
      p_slot: q.slot || null,
      p_sort: q.sort,
      p_page: q.page,
    });
    if (error) toast(errText(error), 'error');
    else city.listings = (data ?? []) as Listing[];
  } finally {
    city.browsing = false;
  }
}

/** Auction listing fee and cut, same as the server. */
export const auctionFee = (price: number) => Math.max(1, Math.ceil(price * 0.02));
export const auctionCut = (price: number) => Math.ceil(price * 0.05);
