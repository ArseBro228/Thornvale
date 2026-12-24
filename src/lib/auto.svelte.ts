import { serverNow } from './game.svelte';
import { store } from './store';
import { supabase } from './supabase';

/** v0.13.0: one Auto-Battle session, from turning auto-combat on until it stops. */
export interface AutoSession {
  id: number;
  monster_id: string;
  monster_name: string;
  started_at: string;
  ended_at: string | null;
  /** v0.36.1: 'dark' = the camp fire could not keep up; a group's run also ends with 'left', 'alone' or 'offline' */
  end_reason: 'stopped' | 'defeat' | 'switched' | 'dark' | 'left' | 'alone' | 'offline' | null;
  fights: number;
  /** v0.22.19: how many of the fights were worked out from the hero's latest real fights (long absences). */
  est?: number;
  won: number;
  lost: number;
  fled: number;
  ambushes: number;
  xp: number;
  gold: number;
  gold_lost: number;
  /** v0.13.2: fate = kept | dismantled | left (bag full); why = what kept it; rule = the rule that dismantled it. */
  items: { id: string; name: string; rarity: string | null; slot: string; salvaged: boolean; monster: string; fate?: 'kept' | 'dismantled' | 'left'; why?: string | null; rule?: string | null; ground?: boolean }[];
  res: Record<string, number>;
}

export const autoS = $state({
  sessions: [] as AutoSession[],
  /** The session whose summary is on screen. */
  showing: null as AutoSession | null,
});

export const autoCurrent = () => autoS.sessions.find((s) => !s.ended_at) ?? null;

export async function loadAutoSessions(): Promise<AutoSession[]> {
  const { data, error } = await supabase.rpc('auto_sessions_mine', { p_limit: 5 });
  if (error) return autoS.sessions;
  autoS.sessions = (data ?? []) as AutoSession[];
  return autoS.sessions;
}

const SEEN = 'tv-auto-summary-seen';
/** Show the newest finished session once (it may have ended while you were away). */
export function showLatestUnseen(maxAgeH = 24) {
  const done = autoS.sessions.find((s) => s.ended_at);
  if (!done || done.fights === 0) return;
  const seen = Number(store.get(SEEN) ?? 0);
  if (done.id <= seen) return;
  if (serverNow() - new Date(done.ended_at!).getTime() > maxAgeH * 3600_000) return;
  autoS.showing = done;
}
export function closeSummary() {
  if (autoS.showing?.ended_at) store.set(SEEN, String(Math.max(autoS.showing.id, Number(store.get(SEEN) ?? 0))));
  autoS.showing = null;
}
