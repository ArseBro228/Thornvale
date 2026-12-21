// v0.33.5: founding a kingdom: the road to a crown, the proclamation, the 7 day coronation and the crowning.
import { supabase } from './supabase';
import { act, toast } from './game.svelte';

export interface KingdomReqs {
  independent: boolean;
  charter: boolean;
  capital: number | null;
  capital_name: string | null;
  capital_region: string | null;
  realm: number;
  realm_lands: string[];
  lands_min: number;
  gold: number;
  treasury: number;
  regalia: { id: string; name: string; qty: number; have: number }[];
  crowns: number;
  crowns_max: number;
  royal: boolean;
  busy: boolean;
}
export interface Founding {
  id: number;
  name: string;
  capital: number;
  capital_name: string | null;
  capital_region: string;
  edict: string;
  gold: number;
  started_at: string;
  ends_at: string;
  status: 'coronation' | 'crowned' | 'failed' | 'abandoned';
  ended_at: string | null;
  reason: string | null;
  side_id: string | null;
  realm: number;
}
export interface KingdomState {
  guild: string | null;
  rank: string | null;
  days: number;
  refund: number;
  reqs: KingdomReqs | null;
  cities: { id: number; name: string; region: string; region_name: string; realm: number }[];
  edicts: { id: string; name: string; advantage: string; drawback: string }[];
  mine: Founding | null;
  coronations: { id: number; name: string; guild: string; guild_name: string; tag: string; ends_at: string; capital_region: string }[];
  kingdoms: { id: string; name: string; capital: string; founded_at: string; guild: string | null; guild_name: string | null; tag: string | null; advantage: string; drawback: string }[];
}

export const kingdom = $state({ data: null as KingdomState | null, missing: false });

export async function loadKingdom() {
  const { data, error } = await supabase.rpc('kingdom_state');
  if (error) {
    kingdom.missing = true;
    return;
  }
  kingdom.missing = false;
  kingdom.data = (data ?? null) as KingdomState | null;
}

export async function proclaim(name: string, capital: number, edict: string) {
  const r = await act<KingdomState>('kingdom_proclaim', { p_name: name, p_capital: capital, p_edict: edict }, false);
  if (r) {
    kingdom.data = r;
    toast(`The Kingdom of ${name} is proclaimed. Hold the realm for ${r.days} days.`, 'ok');
  }
}

export async function abandonCrown() {
  const r = await act<KingdomState>('kingdom_abandon', {}, false);
  if (r) kingdom.data = r;
}
