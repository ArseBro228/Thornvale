// v0.33.5: founding a kingdom: the road to a crown, the proclamation, the 7 day coronation and the crowning.
// v0.33.6: a living kingdom: vassals and pledges, citizens, the crown treasury, upkeep and giving up the crown.
import { supabase } from './supabase';
import { act, toast } from './game.svelte';
import { reloadSides, sides } from './sides.svelte';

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
  /** v0.33.6: a guild whose kingdom ended may found another only after this. */
  wait_until?: string | null;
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
/** v0.33.6: a crowned player kingdom as its citizens see it. */
export interface Crown {
  id: string;
  name: string;
  capital: string;
  royal: string;
  monarch: string | null;
  treasury: number;
  tax: number;
  tax_max: number;
  upkeep: number;
  upkeep_at: string;
  unpaid: number;
  unpaid_max: number;
  fronts_at: string;
  size: number;
  fall_lands: number;
  citizens: number;
  citizens_max: number;
  lands: { id: string; name: string; holder: string | null; lapsed: boolean }[];
  guilds: { id: string; name: string; tag: string; royal: boolean; leader: string | null; members: number; lands: number }[];
}
export interface CrownRef { id: string; name: string; tag: string; kingdom: string | null }
export interface PlayerKingdom {
  id: string;
  name: string;
  capital: string;
  founded_at: string;
  guild: string | null;
  guild_name: string | null;
  tag: string | null;
  advantage: string;
  drawback: string;
  size?: number;
  citizens?: number;
  citizens_max?: number;
  /** Level of the capital's land. */
  level?: number | null;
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
  kingdoms: PlayerKingdom[];
  /** v0.33.6 */
  crown?: Crown | null;
  /** The hero's kingdom fell: one free choice of a new side. */
  exile?: boolean;
  /** The crown our guild pledged itself to. */
  pledge?: CrownRef | null;
  /** Guilds pledged to us. */
  pledges?: { id: string; name: string; tag: string; members: number; lands: number }[];
  pledge_to?: CrownRef[];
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
  // A kingdom crowned or fallen since the list of sides was read.
  const now = (kingdom.data?.kingdoms ?? []).map((k) => k.id).sort().join();
  if (sides.loaded && now !== sides.list.filter((s) => s.kind === 'crown').map((s) => s.id).sort().join()) await reloadSides();
}

async function rule(fn: string, args: Record<string, unknown>, ok?: string) {
  const r = await act<KingdomState>(fn, args, false);
  if (!r) return false;
  kingdom.data = r;
  if (ok) toast(ok, 'ok');
  return true;
}
export const pledge = (guild: string) => rule('kingdom_pledge', { p_guild: guild }, 'Your guild has pledged its banners.');
export const unpledge = () => rule('kingdom_unpledge', {});
export const answerPledge = (guild: string, accept: boolean) => rule('kingdom_vassal', { p_guild: guild, p_accept: accept });
export const setTax = (pct: number) => rule('kingdom_tax', { p_pct: pct }, 'The crown tax is set.');
export const giveCrown = (gold: number, fromGuild: boolean) => rule('kingdom_deposit', { p_gold: gold, p_guild: fromGuild }, 'The gold is in the crown treasury.');
export const grantGold = (guild: string, gold: number) => rule('kingdom_grant', { p_guild: guild, p_gold: gold }, 'The gold is granted.');
export const abdicate = () => rule('kingdom_abdicate', {});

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
