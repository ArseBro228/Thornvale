import { __t, U } from './i18n/index.svelte';
import { errText } from './logtext.svelte';
// Sieges (v0.4.5): guilds declare a siege on a land. Since v0.33.0 a 30 minute encirclement starts at once:
// attackers wear down the walls and defenders repair them, then the battle for the land begins.
import { supabase } from './supabase';
import { loadInto } from './loading.svelte';
import { watchLands } from './realtime';
import { fetchRows, game, refresh, toast } from './game.svelte';
import { loadGuild } from './guild.svelte';
import { loadEngines } from './charters.svelte';
import type { Region } from './types';

export interface SiegeHand {
  name: string;
  amount: number;
  times: number;
}

/** v0.16.6: the battle for the land, fought after the walls fall. */
export interface FieldUnit {
  name: string; side: 'a' | 'd'; kind: 'hero' | 'company'; level: number;
  /** Soldiers in a company at the start, and how many are left (1/0 for a hero). */
  men: number; left: number; max: number; hp: number; dealt: number;
  /** The round it fell in, or 0. */
  fell: number;
  /** v0.25.6: 'ballista' or 'beast' for siege engines fighting as companies. */
  engine?: 'ballista' | 'beast' | null;
}
export interface FieldRound { r: number; a: number; d: number; hp: number[]; log: string[] }
export interface FieldBattle {
  winner: 'a' | 'd'; how: string; rounds: FieldRound[]; units: FieldUnit[]; a_max: number; d_max: number; soldiers: number; fought_at: string;
  /** v0.16.8: fought by hand in a live fight (pvp_id). While it runs only live, pvp_id and started_at are set. */
  live?: boolean; pvp_id?: number; started_at?: string; log?: string[]; round?: number;
}
export interface FieldNow {
  attackers: { name: string; level: number }[];
  defenders: { name: string; level: number }[];
  companies: { id: number; name: string; type: string; icon: string; soldiers: number }[];
  soldiers: number;
}

export interface Siege {
  id: number;
  region: string;
  attacker: string | null;
  attacker_name: string;
  attacker_tag: string;
  attacker_color: string;
  defender_kind: string;
  defender_ref: string | null;
  defender_name: string | null;
  declared_at: string;
  starts_at: string;
  ends_at: string;
  garrison_max: number;
  garrison_hp: number;
  status: 'pending' | 'won' | 'failed' | 'cancelled';
  resolved_at: string | null;
  attackers: SiegeHand[];
  defenders: SiegeHand[];
  /** v0.16.6: when the walls fell, when the battle is fought, its report, and who stands on the field now. */
  breached_at?: string | null;
  battle_at?: string | null;
  battle?: FieldBattle | null;
  field?: FieldNow | null;
  /** v0.25.6: siege effects: walls burning until (fire pot), Bastion Crystal holding until, trebuchet fired at. */
  sfx?: { burn_until?: string; bastion?: string; treb?: string } | null;
  crown_soldiers?: number;   // v0.33.2
  crown_ok?: boolean;
  /** v0.33.8: the side our guild takes: its own siege, or an ally's in a war we joined. */
  my_side?: 'attack' | 'defend' | null;
}

export interface SiegeState {
  server_time: string;
  cost: number;
  min_members: number;
  warning_secs: number;
  window_secs: number;
  truce_secs: number;
  cooldown_secs: number;
  muster_secs?: number;
  frontage?: number;
  /** Soldiers stationed in each guild land: they join the battle for it. */
  garrisons?: Record<string, { soldiers: number; buildings: number }>;
  my_guild: string | null;
  my_rank: 'leader' | 'officer' | 'member' | null;
  my_last: string | null;
  truces: Record<string, string>;
  /** v0.33.0: minutes of notice, quiet hours (Kyiv) and whether a battle declared now would fall in them. */
  notice_min?: number;
  crown_notice_min?: number;   // v0.33.8
  capitals?: string[];
  quiet_from?: number;
  quiet_to?: number;
  quiet_now?: boolean;
  crown_max?: number;   // v0.33.2: crown soldiers for kingdom guilds
  crown_price?: number;
  sieges: Siege[];
}

export const siege = $state({
  data: null as SiegeState | null,
  /** Local ms when data was fetched, to line up countdowns with the server clock. */
  skew: 0,
});


let lastStatus = new Map<number, string>();

export async function loadSieges() {
  await loadInto<SiegeState>('siege_state', takeSieges);
}
async function takeSieges(s: SiegeState) {
  siege.skew = new Date(s.server_time).getTime() - Date.now();
  // A land changed hands (or a siege ended): reload who holds what.
  const changed = s.sieges.some((x) => lastStatus.has(x.id) && lastStatus.get(x.id) !== x.status);
  lastStatus = new Map(s.sieges.map((x) => [x.id, x.status]));
  siege.data = s;
  if (changed) await reloadLands();
}

export async function reloadLands() {
  const rows = await fetchRows<Region>('regions');
  if (rows) game.regions = rows.map((r) => ({ ...r, x: Number(r.x), y: Number(r.y) }));
  void loadGuild();
}

let stopWatch: (() => void) | null = null;
export function watchSieges() {
  // v0.40.6: a strike or a repair changes only the walls: the news brings the new number, and nothing is loaded again.
  stopWatch ??= watchLands('sieges', loadSieges, { wall: (p) => {
    const s = siege.data?.sieges.find((x) => x.id === Number(p.id));
    if (!s) return;
    s.garrison_hp = Number(p.hp);
    s.sfx = (p.sfx as Siege['sfx']) ?? null;
  } });
}
export function stopSieges() {
  stopWatch?.();
  stopWatch = null;
  siege.data = null;
}

/** The siege under way (warning or assault) in a land, if any. */
export const activeSiege = (region: string | null | undefined) =>
  siege.data?.sieges.find((s) => s.region === region && s.status === 'pending');
/** The last siege of a land that ended in the past day. */
export const recentSiege = (region: string | null | undefined) =>
  siege.data?.sieges.find((s) => s.region === region && s.status !== 'pending' && s.status !== 'cancelled');

export const serverMs = () => Date.now() + siege.skew;

export function phase(s: Siege, now = serverMs()): 'warning' | 'assault' | 'muster' | 'over' {
  if (s.status !== 'pending') return 'over';
  if (s.breached_at) return s.battle_at && now < new Date(s.battle_at).getTime() ? 'muster' : 'over';
  if (now < new Date(s.starts_at).getTime()) return 'warning';
  if (now < new Date(s.ends_at).getTime()) return 'assault';
  return 'over';
}

export function countdown(iso: string, now = serverMs()): string {
  const ms = Math.max(0, new Date(iso).getTime() - now);
  const h = Math.floor(ms / 3600000), m = Math.floor((ms % 3600000) / 60000), s = Math.floor((ms % 60000) / 1000);
  if (h >= 48) return `${U(Math.floor(h / 24), 'd')} ${U(h % 24, 'h')}`;   // v0.33.6
  if (h > 0) return `${U(h, 'h')} ${U(m, 'm')}`;
  if (m > 0) return `${U(m, 'm')} ${U(s, 's')}`;
  return U(s, 's');
}

async function call<T>(fn: string, args: Record<string, unknown> = {}): Promise<T | null> {
  game.busy = true;
  try {
    const { data, error } = await supabase.rpc(fn, args);
    if (error) {
      toast(errText(error), 'error');
      return null;
    }
    await Promise.all([loadSieges(), refresh()]);
    return (data ?? true) as T;
  } finally {
    game.busy = false;
  }
}

export async function declareSiege(r: Region) {
  if (await call('siege_declare', { p_region: r.id })) {
    // v0.33.6: a kingdom's capital gets 3 hours' notice instead of 30 minutes.
    const s = siege.data?.sieges.find((x) => x.region === r.id && x.status === 'pending');
    // v0.40.6: only a guild's land has a battle; the walls of any other must fall in time.
    if (!s) toast(`Siege declared on ${r.name}.`);
    else if (s.defender_kind === 'guild') toast(`Siege declared on ${r.name}. The battle begins in ${countdown(s.ends_at)}.`);
    else toast(`Siege declared on ${r.name}. Break its walls within ${countdown(s.ends_at)}.`);
  }
}
/** v0.33.2: hires crown soldiers (up to the total given) for one siege of our land. */
export async function hireCrown(siegeId: number, soldiers: number) {
  if ((await call('siege_crown_hire', { p_siege: siegeId, p_soldiers: soldiers })) !== null) toast('Crown soldiers hired.');
}
/** v0.40.6: what a siege of a land asks for, before it is paid: its walls, your own strike and the time there is. */
export interface SiegeQuote {
  region: string;
  /** A guild holds it: a battle is fought when the time is up, walls or no walls. */
  battle: boolean;
  walls: number; hit: number;
  /** Seconds between two strikes, and from the declaration to the end. */
  every: number; secs: number;
  /** Strikes the walls take from you alone, and the most one hero has time for. */
  strikes: number; most: number;
}
export async function siegeQuote(region: string): Promise<SiegeQuote | null> {
  const { data, error } = await supabase.rpc('siege_quote', { p_region: region });
  return error ? null : (data as SiegeQuote | null);
}
/** Lands our guild took in the past day, still holds and has built nothing in: the next step is told on a card. */
export const freshLands = (guild: string | null | undefined, built: (region: string) => boolean) =>
  !guild ? [] : (siege.data?.sieges ?? []).filter((s) => s.status === 'won' && s.attacker === guild
    && game.regions.some((r) => r.id === s.region && r.owner_kind === 'guild' && r.owner_ref === guild) && !built(s.region));
type StrikeResult = { side: 'attack' | 'defend'; amount: number; crit: boolean; taken: number; won: boolean; battle?: boolean;
  engine?: 'ram' | 'fire_pot' | 'trebuchet' | null; bastion?: boolean };
async function strikeDone(r: StrikeResult | null) {
  if (!r) return;
  if (r.battle) {
    toast('The walls are down! The battle for the land begins in a few minutes. Stay in the land to fight.');
  } else if (r.won) {
    await reloadLands();
    if (!freshLands(siege.data?.my_guild, () => false).length) toast('The garrison breaks! The land is yours.');   // else the card says it (HelpCards)
  } else if (r.engine === 'trebuchet') {
    toast(`Your trebuchet strikes the garrison for ${r.amount.toLocaleString()}.`);
  } else if (r.side === 'attack') {
    toast(`You hit the garrison for ${r.amount.toLocaleString()}${r.crit ? ' (critical!)' : ''}.${r.taken ? __t(' The walls hit back: -{0} HP.', [r.taken]) : ''}`);
  } else {
    toast(`You shore up the walls: +${r.amount.toLocaleString()} garrison.`);
  }
  if (r.bastion) toast('The Bastion Crystal holds the garrison at a tenth.');
}
export async function strike() {
  await strikeDone(await call<StrikeResult>('siege_strike'));
}
/** v0.25.5: an assault strike with a ram or a fire pot from the guild armoury. */
export async function strikeWith(kind: 'ram' | 'fire_pot') {
  await strikeDone(await call<StrikeResult>('siege_strike_with', { p_with: kind }));
  await loadEngines();
}
/** v0.25.5: a trebuchet strike from a neighbouring land. */
export async function trebuchet(region: string) {
  await strikeDone(await call<StrikeResult>('siege_trebuchet', { p_region: region }));
  await loadEngines();
}
