// Settlements and strategic points (v0.4.6): guilds build in the lands they hold, hire garrisons to guard
// them, and anyone else can raid them for their stash.
import type { RealtimeChannel } from '@supabase/supabase-js';
import { supabase } from './supabase';
import { game, refresh, toast } from './game.svelte';
import { loadGuild } from './guild.svelte';
import type { Battle } from './types';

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
}

export interface SettlementState {
  server_time: string;
  max_per_land: number;
  upkeep: number;
  soldier_power: number;
  rest_secs: number;
  treasury: number | null;
  types: SettlementType[];
  settlements: Settlement[];
}

export const settle = $state({
  data: null as SettlementState | null,
  missing: false,
});

function errText(e: unknown): string {
  if (e && typeof e === 'object' && 'message' in e) return String((e as { message: string }).message);
  return String(e);
}

export async function loadSettlements() {
  const { data, error } = await supabase.rpc('settlement_state');
  if (error) {
    settle.missing = true;
    return;
  }
  settle.missing = false;
  const s = data as SettlementState;
  s.settlements = s.settlements.map((x) => ({ ...x, x: Number(x.x), y: Number(x.y) }));
  settle.data = s;
}

let channel: RealtimeChannel | null = null;
let pending: ReturnType<typeof setTimeout> | null = null;
export function watchSettlements() {
  if (channel) return;
  channel = supabase
    .channel('settlements')
    .on('postgres_changes', { event: '*', schema: 'public', table: 'settlements' }, () => {
      if (pending) return;
      pending = setTimeout(() => {
        pending = null;
        void loadSettlements();
      }, 1000);
    })
    .subscribe();
}
export function stopSettlements() {
  if (channel) void supabase.removeChannel(channel);
  channel = null;
  settle.data = null;
}

export const typeOf = (id: string) => settle.data?.types.find((t) => t.id === id);
export const settlementsIn = (region: string | null | undefined) =>
  settle.data?.settlements.filter((s) => s.region === region) ?? [];
export const resting = (s: Settlement) => !!s.rest_until && new Date(s.rest_until).getTime() > Date.now();
/** Guards' strength, as a multiple of the land's guard. */
export const guardMult = (s: Settlement) => (typeOf(s.type)?.guard_mult ?? 1) + s.soldiers * (settle.data?.soldier_power ?? 0.25);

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
export const build = (type: string, name: string | null) =>
  call<number>('settlement_build', { p_type: type, p_name: name || null }, 'Built. It shows on the World map.');
export const demolish = (id: number) => call('settlement_demolish', { p_id: id }, 'Torn down.');
export const setGarrison = (id: number, soldiers: number) =>
  call<number>('settlement_garrison', { p_id: id, p_soldiers: soldiers }, `Garrison set to ${soldiers}.`);
export async function collect(id: number) {
  const n = await call<number>('settlement_collect', { p_id: id });
  if (n) toast(`${n.toLocaleString()} gold brought home to the treasury.`);
}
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
