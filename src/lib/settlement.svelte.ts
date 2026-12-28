// Settlements and strategic points (v0.4.6): guilds build in the lands they hold, hire garrisons to guard
// them, and anyone else can raid them for their stash.
import { errText } from './logtext.svelte';
import { supabase } from './supabase';
import { loadInto } from './loading.svelte';
import { watchLands } from './realtime';
import { game, refresh, reloadPlaces, toast, serverNow } from './game.svelte';
import { loadGuild } from './guild.svelte';
import type { Battle } from './types';
import { trData } from './i18n/index.svelte';

export interface SettlementType {
  id: string;
  name: string;
  icon: string;
  kind: 'settlement' | 'strategic';
  blurb: string;
  cost: number;
  gold_hour: number;
  stash_cap: number;
  guard_mult: number;
  max_soldiers: number;
  garrison_pct: number;
  max_per_land: number;
  sort: number;
  /** v0.7.1 economy. */
  housing?: number;
  workers?: number;
  food_hour?: number;
  res_kind?: string | null;
  res_hour?: number;
  stability?: number;
  tower_dmg?: number;
  tracks?: Record<string, { name: string; eff: string; per: number; blurb: string }>;
}

/** v0.7.1: what one building gives (stl_numbers() in 0048). */
export interface StlNumbers {
  housing: number; workers: number; food: number; res: number; res_cap: number; granary: number;
  stability: number; tax: number; castle: number; tower: number;
}
export interface CityPolicy { toll: number; shop_tax: number; auction_tax: number; craft_tax: number; governor_share: number; open: boolean }
export interface LandEconomy {
  region: string; population: number; food: number; stability: number; housing: number; jobs: number;
  food_hour: number; eats: number; castle: number; tower: number;
  /** v0.21.9: the granary (real ingredients), its size, how the land eats and what follows from it. */
  cap?: number;
  state?: FoodState | null;
  pay?: number;
  price?: number;
  garrison?: number;
  granary?: { id: string; qty: number }[];
}
export type FoodState = 'starving' | 'hungry' | 'fed' | 'well_fed';
export const FOOD_STATE: Record<FoodState, { label: string; icon: string; blurb: string }> = {
  starving: { label: 'Starving', icon: '💀', blurb: 'The granary is empty and the fields cannot keep up: people leave, the garrison is 30% weaker and food is dear.' },
  hungry: { label: 'Hungry', icon: '🥣', blurb: 'Less than 6 hours of food left: the garrison is 15% weaker and food costs more.' },
  fed: { label: 'Fed', icon: '🍞', blurb: 'The land eats well enough.' },
  well_fed: { label: 'Well fed', icon: '🍗', blurb: 'A day of food in store and more grown than eaten: +10 stability, a 10% stronger garrison and cheaper food.' },
};

/** v0.21.9: hand food to the granary of the land you stand in (and to a supply contract on a front land). */
export async function deliverFood(item: { res?: string; dish?: number }, qty: number) {
  const r = await call<{ given: number; granary: number; food: number; gold: number; contract: { done: number; need: number } | null }>(
    'food_deliver', { p_res: item.res ?? null, p_qty: qty, p_dish: item.dish ?? null });
  if (r) {
    const parts = [`Delivered ${r.given}.`];
    if (r.granary > 0) parts.push(`The granary takes ${r.granary} (${r.food} food) and pays ${r.gold.toLocaleString()} gold.`);
    if (r.contract) parts.push(`Supply contract: ${r.contract.done}/${r.contract.need}.`);
    toast(parts.join(' '));
  }
  return r;
}

export interface Settlement {
  id: number;
  region: string;
  guild_id: string;
  guild_name: string;
  guild_tag: string;
  color: string;
  type: string;
  name: string;
  x: number;
  y: number;
  stash: number;
  soldiers: number;
  rest_until: string | null;
  raids: number;
  built_at: string;
  upkeep_at: string;
  raided_now: boolean;
  /** v0.6.1: level 1-5, the place it is, and its numbers at that level. */
  level?: number;
  zone?: string | null;
  /** v0.22.11: the resource site these works stand on (then `zone` is the site itself, not a plot). */
  site?: string | null;
  max_soldiers?: number;
  guard?: number;
  gold_hour?: number;
  /** v0.30.0: gold an hour before the population multiplier; the multiplier; people living here. */
  base_gold_hour?: number;
  pop_mult?: number;
  residents?: number;
  stash_cap?: number;
  garrison_pct?: number;
  upgrade_cost?: number | null;
  numbers?: StlNumbers;
  upgrades?: Record<string, number>;
  res_stash?: Record<string, number>;
  improve_costs?: Record<string, number>;
  policy?: CityPolicy | null;
  governor?: string | null;
  governor_name?: string | null;
}

export interface SettlementState {
  server_time: string;
  max_per_land: number;
  upkeep: number;
  soldier_power: number;
  rest_secs: number;
  level_max?: number;
  treasury: number | null;
  types: SettlementType[];
  settlements: Settlement[];
  lands?: Record<string, LandEconomy>;
  storehouse?: Record<string, number>;
  /** v0.22.11: resource sites: the numbers, and the lairs cleared a short while ago. */
  site_rules?: import('./sites.svelte').SiteRules;
  clears?: import('./sites.svelte').SiteClear[];
}

export const settle = $state({
  data: null as SettlementState | null,
  /** v0.6.1: choosing a build spot on the world map: the land, and the spot (map steps) once tapped. */
  picking: null as string | null,
  spot: null as { x: number; y: number } | null,
  /** v0.40.6: the land whose list of buildings to raise is open. */
  building: null as string | null,
  buildAt: 0,
});
/** Opens the map on a land we hold, with the list of what can be built there. */
export function buildIn(region: string) {
  settle.building = region;
  settle.buildAt = Date.now();
  game.mapLand = region;
  game.mapOpen = true;
  game.wantTab = 'adventure';
}


let takenAt = 0;
/** v0.40.6: takings and stores grow without news of their own: a panel that opens looks again when the list is over a minute old. */
export function freshSettlements() {
  if (settle.data && Date.now() - takenAt > 60_000) void loadSettlements();
}
export async function loadSettlements() {
  await loadInto<SettlementState>('settlement_state', takeSettlements);
}
function takeSettlements(s: SettlementState) {
  takenAt = Date.now();
  s.settlements = s.settlements.map((x) => ({ ...x, x: Number(x.x), y: Number(x.y) }));
  // Building names and blurbs come from the server in English.
  s.types = s.types.map((t) => ({ ...t, name: trData(t.name, 'Settlement'), blurb: trData(t.blurb) }));
  settle.data = s;
  fitPlaces(s.settlements);
}
let lookedFor = '';
/**
 * A building went up or came down: its place appears or disappears. Compared with the places the game knows (works on a resource
 * site share its place, a building may have none). Compared with the last list instead, every start of the game counted as news.
 */
function fitPlaces(list: Settlement[]) {
  if (!game.zones.length) return;   // the world is still on its way, with the places of today
  const now = new Set(list.map((x) => x.zone).filter((z): z is string => !!z)), known = new Set(game.zones.map((z) => z.id));
  const off = [...now].filter((z) => !known.has(z)).map((z) => `+${z}`).concat(game.zones.filter((z) => z.settlement != null && !now.has(z.id)).map((z) => `-${z.id}`)).sort().join();
  if (!off || off === lookedFor) return;
  void reloadPlaces().then((came) => { if (came) lookedFor = off; });
}

let stopWatch: (() => void) | null = null;
export function watchSettlements() {
  stopWatch ??= watchLands('settlements', loadSettlements);
}
export function stopSettlements() {
  stopWatch?.();
  stopWatch = null;
  settle.data = null;
}

export const typeOf = (id: string) => settle.data?.types.find((t) => t.id === id);
export const settlementsIn = (region: string | null | undefined) =>
  settle.data?.settlements.filter((s) => s.region === region) ?? [];
export const resting = (s: Settlement) => !!s.rest_until && new Date(s.rest_until).getTime() > serverNow();
/** Guards' strength, as a multiple of the land's guard. */
export const guardMult = (s: Settlement) => Number(s.guard ?? (typeOf(s.type)?.guard_mult ?? 1) + s.soldiers * (settle.data?.soldier_power ?? 0.25));
export const maxSoldiers = (s: Settlement) => s.max_soldiers ?? typeOf(s.type)?.max_soldiers ?? 0;

async function call<T>(fn: string, args: Record<string, unknown> = {}, ok?: string): Promise<T | null> {
  game.busy = true;
  try {
    const { data, error } = await supabase.rpc(fn, args);
    if (error) {
      toast(errText(error), 'error');
      return null;
    }
    if (ok) toast(ok);
    await Promise.all([loadSettlements(), refresh(), loadGuild()]);
    return (data ?? true) as T;
  } finally {
    game.busy = false;
  }
}

export const donate = (amount: number) => call<number>('guild_donate', { p_amount: amount }, `You gave ${amount.toLocaleString()} gold to the treasury.`);
export const build = (type: string, name: string | null, spot?: { x: number; y: number } | null) =>
  call<number>('settlement_build', { p_type: type, p_name: name || null, ...(spot ? { p_x: spot.x, p_y: spot.y } : {}) },
    'Built. It is a place in the land now, and shows on the World map.');
export const upgrade = (id: number) => call<number>('settlement_upgrade', { p_id: id }, 'The work is done: one level up.');
export const demolish = (id: number) => call('settlement_demolish', { p_id: id }, 'Torn down.');
export const setGarrison = (id: number, soldiers: number) =>
  call<number>('settlement_garrison', { p_id: id, p_soldiers: soldiers }, `Garrison set to ${soldiers}.`);
export async function collect(id: number) {
  const n = await call<number>('settlement_collect', { p_id: id });
  if (n !== null) toast(n ? `${Number(n).toLocaleString()} gold (and any goods) brought home.` : 'Goods brought home to the guild storehouse.');
}
export const improve = (id: number, track: string, name: string) =>
  call<number>('settlement_improve', { p_id: id, p_track: track }, `${name} improved.`);
export const setPolicy = (id: number, policy: Partial<CityPolicy>, governor?: string | null) =>
  call('city_set_policy', { p_id: id, p_policy: policy, ...(governor ? { p_governor: governor } : {}) }, 'The new laws are posted at the gate.');
export const storeGive = (res: string, qty: number, member?: string | null) =>
  call<number>('guild_res_give_member', { p_res: res, p_qty: qty, ...(member ? { p_member: member } : {}) }, 'Handed out from the storehouse.');
export const storeDonate = (res: string, qty: number) =>
  call<number>('guild_res_donate', { p_res: res, p_qty: qty }, 'Given to the guild storehouse.');
export interface CityBuild {
  paid: Record<string, number>; gold_paid: number; started_at: string; ends_at: string | null;
  /** What the builders still need: `gold` and resource ids. Empty once everything is delivered. */
  left: Record<string, number>; by: string | null;
}
export interface CityFacility {
  id: string; name: string; kind: string; npc: string | null; area: string; blurb: string; leader: boolean;
  cost: number; res: Record<string, number>; have: Record<string, number>; mine: Record<string, number>;
  inv_pop: number | null; inv_stab: number | null; built: boolean; invite_ok: boolean;
  /** v0.17.0: building time once everything is delivered, a building it needs first, and the project if one is under way. */
  build_secs: number; needs: string | null; needs_ok: boolean; build: CityBuild | null;
}
export interface CityWorks { population: number; stability: number; treasury: number; max_builds: number; facilities: CityFacility[] }
/** v0.7.8: what a guild city has and could add. */
export async function cityWorks(id: number): Promise<CityWorks | null> {
  const { data, error } = await supabase.rpc('city_works', { p_id: id });
  if (error) return null;
  return data as CityWorks;
}
export const addFacility = (id: number, fac: string, invite: boolean) =>
  call<string>('city_add_facility', { p_id: id, p_fac: fac, p_invite: invite }, invite ? 'They accepted and are on their way.' : 'Hired. They are in the city now.');
/** v0.17.0: city construction. An officer starts a project; members bring gold and materials; builders finish it. */
export const buildStart = (id: number, fac: string) =>
  call<string>('city_build_start', { p_id: id, p_fac: fac }, 'The ground is marked out. Now bring the materials.');
export const buildGive = (id: number, fac: string, what: string, qty: number, from: 'bag' | 'store') =>
  call<{ given: number; left: Record<string, number>; ends_at: string | null }>(
    'city_build_give', { p_id: id, p_fac: fac, p_what: what, p_qty: qty, p_from: from });
/** v0.25.5: Raised Overnight (woodcutting capstone): finish a project in its last quarter, once a day. */
export const buildRush = (id: number, fac: string) =>
  call('city_build_rush', { p_id: id, p_fac: fac }, 'Raised overnight: the building is open.');
export const buildCancel = (id: number, fac: string) =>
  call('city_build_cancel', { p_id: id, p_fac: fac }, 'Called off. What was delivered went to the treasury and storehouse.');
/** The city whose place this zone is. */
export const cityAt = (zone: string | null | undefined) => settle.data?.settlements.find((s) => s.type === 'city' && s.zone === zone) ?? null;
export async function raid(id: number) {
  game.busy = true;
  try {
    const { data, error } = await supabase.rpc('settlement_raid', { p_id: id });
    if (error) {
      toast(errText(error), 'error');
      return;
    }
    game.lastBattle = null;
    void (data as Battle | null);
    game.mapOpen = false;
    game.wantTab = 'adventure';
    await refresh();
  } finally {
    game.busy = false;
  }
}
