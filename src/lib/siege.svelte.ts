import { U } from './i18n/index.svelte';
// Sieges (v0.4.5): guilds declare a siege on a land, the holders get 12 hours of warning, then a
// 2 hour assault where attackers wear down the garrison and defenders repair it.
import type { RealtimeChannel } from '@supabase/supabase-js';
import { supabase } from './supabase';
import { game, refresh, toast } from './game.svelte';
import { loadGuild } from './guild.svelte';
import type { Region } from './types';

export interface SiegeHand {
  name: string;
  amount: number;
  times: number;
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
}

export interface SiegeState {
  server_time: string;
  cost: number;
  min_members: number;
  warning_secs: number;
  window_secs: number;
  truce_secs: number;
  cooldown_secs: number;
  my_guild: string | null;
  my_rank: 'leader' | 'officer' | 'member' | null;
  my_last: string | null;
  truces: Record<string, string>;
  sieges: Siege[];
}

export const siege = $state({
  data: null as SiegeState | null,
  missing: false,
  /** Local ms when data was fetched, to line up countdowns with the server clock. */
  skew: 0,
});

function errText(e: unknown): string {
  if (e && typeof e === 'object' && 'message' in e) return String((e as { message: string }).message);
  return String(e);
}

let lastStatus = new Map<number, string>();

export async function loadSieges() {
  const { data, error } = await supabase.rpc('siege_state');
  if (error) {
    siege.missing = true;
    return;
  }
  siege.missing = false;
  const s = data as SiegeState;
  siege.skew = new Date(s.server_time).getTime() - Date.now();
  // A land changed hands (or a siege ended): reload who holds what.
  const changed = s.sieges.some((x) => lastStatus.has(x.id) && lastStatus.get(x.id) !== x.status);
  lastStatus = new Map(s.sieges.map((x) => [x.id, x.status]));
  siege.data = s;
  if (changed) await reloadLands();
}

export async function reloadLands() {
  const { data } = await supabase.from('regions').select('*').order('sort');
  if (data) game.regions = (data as Region[]).map((r) => ({ ...r, x: Number(r.x), y: Number(r.y) }));
  void loadGuild();
}

let channel: RealtimeChannel | null = null;
let pending: ReturnType<typeof setTimeout> | null = null;
export function watchSieges() {
  if (channel) return;
  channel = supabase
    .channel('sieges')
    .on('postgres_changes', { event: '*', schema: 'public', table: 'sieges' }, () => {
      // Many strikes can land at once: reload at most once a second.
      if (pending) return;
      pending = setTimeout(() => {
        pending = null;
        void loadSieges();
      }, 1000);
    })
    .subscribe();
}
export function stopSieges() {
  if (channel) void supabase.removeChannel(channel);
  channel = null;
  siege.data = null;
}

/** The siege under way (warning or assault) in a land, if any. */
export const activeSiege = (region: string | null | undefined) =>
  siege.data?.sieges.find((s) => s.region === region && s.status === 'pending');
/** The last siege of a land that ended in the past day. */
export const recentSiege = (region: string | null | undefined) =>
  siege.data?.sieges.find((s) => s.region === region && s.status !== 'pending' && s.status !== 'cancelled');

export const serverMs = () => Date.now() + siege.skew;

export function phase(s: Siege, now = serverMs()): 'warning' | 'assault' | 'over' {
  if (s.status !== 'pending') return 'over';
  if (now < new Date(s.starts_at).getTime()) return 'warning';
  if (now < new Date(s.ends_at).getTime()) return 'assault';
  return 'over';
}

export function countdown(iso: string, now = serverMs()): string {
  const ms = Math.max(0, new Date(iso).getTime() - now);
  const h = Math.floor(ms / 3600000), m = Math.floor((ms % 3600000) / 60000), s = Math.floor((ms % 60000) / 1000);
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
  if (await call('siege_declare', { p_region: r.id })) toast(`Siege declared on ${r.name}. The assault opens in 12 hours.`);
}
export async function cancelSiege() {
  if (await call('siege_cancel')) toast('The siege is called off.');
}
export async function strike() {
  const r = await call<{ side: 'attack' | 'defend'; amount: number; crit: boolean; taken: number; won: boolean }>('siege_strike');
  if (!r) return;
  if (r.won) {
    toast('The garrison breaks! The land is yours.');
    await reloadLands();
  } else if (r.side === 'attack') {
    toast(`You hit the garrison for ${r.amount.toLocaleString()}${r.crit ? ' (critical!)' : ''}.${r.taken ? ` The walls hit back: -${r.taken} HP.` : ''}`);
  } else {
    toast(`You shore up the walls: +${r.amount.toLocaleString()} garrison.`);
  }
}
