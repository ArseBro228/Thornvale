// v0.32.8: diplomacy between guilds (alliances, pacts, Standing). Stage 1 of the war and diplomacy design.
import { __t } from './i18n/index.svelte';
import { supabase } from './supabase';
import { act, toast } from './game.svelte';

export type Relation = 'self' | 'allied' | 'pact' | 'neutral' | 'war' | 'truce';

export interface DiploGuild {
  id: string;
  name: string;
  tag: string;
  color: string;
  side: string | null;
  independent: boolean;
  standing: number;
  members: number;
  lands: number;
  alliance: string | null;
  relation: Relation;
  front_clash: boolean;
  same_crown?: boolean;   // v0.33.7: both serve one kingdom, so no war
  stars?: number;
}

export interface DiploOffer {
  id: number;
  kind: 'alliance' | 'pact';
  days: number | null;
  guild: string;
  name: string;
  tag: string;
  color: string;
  standing?: number;
  created_at: string;
  expires_at: string;
}

export interface Alliance {
  id: number;
  name: string;
  color: string;
  founder: string | null;
  ends_at: string;
  members: { id: string; name: string; tag: string; color: string; side: string | null; independent: boolean; standing: number; joined_at: string; leaving_at: string | null }[];
}

export interface DiploState {
  guild: string | null;
  rank?: 'leader' | 'officer' | 'member';
  standing?: number;
  glory?: number;
  stars?: number;
  alliance_max?: number;
  leave_hours?: number;
  alliance?: Alliance | null;
  pacts?: { guild: string; name: string; tag: string; color: string; made_at: string; ends_at: string }[];
  offers_in?: DiploOffer[];
  offers_out?: DiploOffer[];
  guilds?: DiploGuild[];
}

export const diplo = $state({ data: null as DiploState | null, missing: false });

export async function loadDiplo() {
  const { data, error } = await supabase.rpc('diplo_state');
  if (error) {
    diplo.missing = true;
    return;
  }
  diplo.missing = false;
  diplo.data = (data ?? null) as DiploState | null;
}

async function run(fn: string, args: Record<string, unknown>, done?: string) {
  const r = await act(fn, args, false);
  await loadDiplo();
  if (r !== null && done) toast(done, 'ok');
  return r;
}

export const offer = (guild: DiploGuild, kind: 'alliance' | 'pact', days: number) =>
  run('diplo_offer', { p_guild: guild.id, p_kind: kind, p_days: days }, kind === 'alliance' ? `Alliance offered to ${guild.name}.` : `Pact offered to ${guild.name}.`);
export const answer = (o: DiploOffer, accept: boolean) => run('diplo_answer', { p_offer: o.id, p_accept: accept }, accept ? 'Accepted.' : 'Turned down.');
export const cancelOffer = (o: DiploOffer) => run('diplo_cancel', { p_offer: o.id }, 'Offer withdrawn.');
export const leaveAlliance = (stay = false) => run('alliance_leave', { p_stay: stay });
export const renameAlliance = (name: string, color: string) => run('alliance_rename', { p_name: name, p_color: color }, 'Alliance renamed.');

/** "3 d 4 h", "5 h 10 min" or "12 min" until the time given. */
export function left(iso: string): string {
  const s = Math.max(0, Math.floor((new Date(iso).getTime() - Date.now()) / 1000));
  const d = Math.floor(s / 86400), h = Math.floor((s % 86400) / 3600), m = Math.floor((s % 3600) / 60);
  if (d) return `${d} d ${h} h`;
  if (h) return __t('{0} h {1} min', [h, m]);
  return __t('{0} min', [m]);
}
