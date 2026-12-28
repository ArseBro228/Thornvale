import { game, serverNow } from './game.svelte';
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
  /** v0.22.19: how many of the fights were worked out from the hero's latest real fights (long absences). v0.42.0: a group's too. */
  est?: number;
  /** The Group Auto-Battle it was a part of. */
  group_run?: number | null;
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

/** v0.40.0: while_away(): the journal without the fights, the guild, letters, loan and sieges since the hero was last here. */
export interface Away {
  since: string; back: string;
  news: { id: number; kind: string; body: string; created_at: string }[];
  guild: { id: number; body: string; created_at: string }[];
  letters: number;
  quests: number;
  loan: { due: string; owed: number; late: boolean } | null;
  sieges: { land: string; starts_at: string; mine: boolean }[];
}

export const autoS = $state({
  sessions: [] as AutoSession[],
  /** The session whose summary is on screen. */
  showing: null as AutoSession | null,
  /** v0.40.0: what happened while the player was away, in the same window. */
  away: null as Away | null,
  /** When the hero was last away, also when there is nothing else to tell: the run's report counts only what the server played of it. */
  gap: null as Pick<Away, 'since' | 'back'> | null,
  /** Something else goes first: the patch notes, a fight (greeting.ts). */
  hold: false,
});

/** The run that is going on. v0.41.6: it comes with the hero's state; only an older server has to be asked for it. */
export const autoCurrent = () => game.me?.tally ?? autoS.sessions.find((s) => !s.ended_at) ?? null;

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
const AWAY = 'tv-away-seen';
/** At the start: the finished Auto-Battle run and the news of the time away, together in one window. */
export async function welcomeBack() {
  const [, r] = await Promise.all([loadAutoSessions(), supabase.rpc('while_away')]);
  const a = r.error ? null : (r.data as Away | null);   // an older server does not know it
  autoS.gap = a;
  // Quests that wait are no news by themselves: they are only added to the rest.
  if (a && store.get(AWAY) !== a.back && (a.news.length || a.guild.length || a.letters || a.loan || a.sieges.length)) autoS.away = a;
  showLatestUnseen();
}
export function closeSummary() {
  if (autoS.away) store.set(AWAY, autoS.away.back);
  autoS.away = null;
  if (autoS.showing?.ended_at) store.set(SEEN, String(Math.max(autoS.showing.id, Number(store.get(SEEN) ?? 0))));
  autoS.showing = null;
}
