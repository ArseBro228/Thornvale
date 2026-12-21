// v0.32.9: guild wars (stage 2 of the war and diplomacy design): declaring with claims, mobilisation, calls to arms, peace.
import { supabase } from './supabase';
import { act, toast } from './game.svelte';
import { loadDiplo } from './diplomacy.svelte';

export interface WarSide {
  guild: string;
  name: string;
  tag: string;
  color: string;
  side: 'a' | 'd';
  joined: boolean;
  standing: number;
  stars?: number;
  members: number;
}

export interface WarClaim {
  id: string;
  name: string;
  min_level: number;
  tier: number;
  held: boolean;
  taken?: boolean;
  owner: string | null;
}

export interface GuildWar {
  id: number;
  status: 'mobilising' | 'open' | 'ended';
  result: 'peace' | 'time' | 'called_off' | 'unpaid' | 'enforced' | null;
  declared_at: string;
  opens_at: string;
  ends_at: string;
  ended_at: string | null;
  cost: number;
  attacker: string;
  defender: string;
  peace_from: string | null;
  peace_at: string | null;
  my_side: 'a' | 'd' | null;
  my_joined: boolean | null;
  sides: WarSide[];
  claims: WarClaim[];
  // v0.33.1: war score and peace terms
  score_a?: number;
  score_d?: number;
  winner?: 'a' | 'd' | null;
  peace_terms?: PeaceTerms | null;
  events?: WarEvent[];
}

/** Peace terms: gold the paying side gives, a claimed land it hands over, a pact after the truce. */
export interface PeaceTerms {
  gold: number;
  payer: 'a' | 'd' | null;
  land: string | null;
  pact_days: number;
}

export interface WarEvent {
  at: string;
  side: 'a' | 'd';
  kind: 'kill' | 'siege_won' | 'siege_held' | 'held' | 'terms' | 'enforced' | 'raid' | 'contract';
  pts: number;
  data: { winner?: string; loser?: string; land?: string | null; lands?: number; day?: number; gold?: number; hero?: string; place?: string; front?: string; back?: boolean };
}

export interface LadderGuild {
  id: string;
  name: string;
  tag: string;
  color: string;
  side: string | null;
  independent: boolean;
  glory: number;
  stars: number;
  standing: number;
  wars_won: number;
  wars_lost: number;
  sieges_won: number;
  sieges_held: number;
  pacts_kept: number;
  pacts_broken: number;
  banner?: boolean;   // v0.33.4 Guild Hall
  charter?: boolean;
  members: number;
  lands: number;
}
export interface Ladder {
  me: string | null;
  stars: number[];
  guilds: LadderGuild[];
}

export interface WarState {
  min_hours?: number;
  max_hours?: number;
  max_claims?: number;
  max_declared?: number;
  days?: number;
  upkeep?: number;
  truce_hours?: number;
  enforce_lead?: number;
  enforce_land_lead?: number;
  enforce_pct?: number;
  oathbreaker_until?: string | null;
  alliance_ban_until?: string | null;
  wars: GuildWar[];
  truces?: { guild: string; name: string; tag: string; until: string }[];
  sieges?: { id: number; region: string; land: string; attacking: boolean; ends_at: string; battle_at: string | null; live: boolean }[];   // v0.33.3
}

export interface WarQuote {
  blocked: { k: string | null; p?: unknown[]; x?: string } | null;
  treasury: number;
  base: number;
  pact: boolean;
  lands: { id: string; name: string; min_level: number; tier: number; cost: number }[];
  a_heroes: number;
  d_heroes: number;
  outnumber_x: number;
  standing_x: number;
  front_x: number;
  chest_x?: number;   // v0.33.4 War chest
  max_claims?: number;
  mult: number;
}

export const wars = $state({ data: null as WarState | null, missing: false });

export async function loadWars() {
  const { data, error } = await supabase.rpc('war_state');
  if (error) {
    wars.missing = true;
    return;
  }
  wars.missing = false;
  wars.data = (data ?? null) as WarState | null;
}

export async function warQuote(guild: string): Promise<WarQuote | null> {
  const r = await act<WarQuote>('war_quote', { p_guild: guild }, false);
  return r ?? null;
}

/** What the declaration costs with these claims (the server works it out the same way). */
export function warCost(q: WarQuote, claims: string[]): number {
  const lands = q.lands.filter((l) => claims.includes(l.id)).reduce((s, l) => s + l.cost, 0);
  return Math.round((q.base + lands) * q.mult);
}

async function run(fn: string, args: Record<string, unknown>, done?: string) {
  const r = await act(fn, args, false);
  await Promise.all([loadWars(), loadDiplo()]);
  if (r !== null && done) toast(done, 'ok');
  return r;
}

export const declareWar = (guild: string, claims: string[], hours: number, breakPact: boolean) =>
  run('war_declare', { p_guild: guild, p_claims: claims, p_hours: hours, p_break_pact: breakPact }, 'War declared.');
export const joinWar = (w: GuildWar, accept: boolean) => run('war_join', { p_war: w.id, p_accept: accept }, accept ? 'You joined the war.' : 'Call to arms refused.');
export const offerPeace = (w: GuildWar, terms: PeaceTerms | null = null) => run('war_peace', { p_war: w.id, p_terms: terms }, 'Peace offered.');
export const enforceTerms = (w: GuildWar, land: string | null) => run('war_enforce', { p_war: w.id, p_land: land }, 'Terms enforced.');

export async function loadLadder(): Promise<Ladder | null> {
  const { data, error } = await supabase.rpc('guild_ladder');
  if (error) return null;
  return (data ?? null) as Ladder | null;
}

/** ★★☆☆☆ for a guild's stars (0 to 5); empty for none. */
export const starText = (n: number | undefined) => (n ? '★'.repeat(n) : '');
export const answerPeace = (w: GuildWar, accept: boolean) => run('war_peace_answer', { p_war: w.id, p_accept: accept }, accept ? 'Peace made.' : 'Peace refused.');
export const callOffWar = (w: GuildWar) => run('war_call_off', { p_war: w.id }, 'War called off.');
