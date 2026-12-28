// v0338: the Hall of Names (Ladders.svelte): the fifty first of this week, by level, by duels, and of the guilds. The server works a list out
// when somebody looks and it is older than ten minutes; the page asks when a view is opened, for the same one after a minute at the earliest.
import { game } from './game.svelte';
import { errText } from './logtext.svelte';
import { supabase } from './supabase';
import type { ClassId } from './types';

export type LadderKind = 'week' | 'level' | 'duels' | 'guilds';
/** `v` is what the ladder counts: wins, the level, the rating, Glory. `x`, `y`: percent of the way through the level (past the last one over 100); duels won, lost; members, lands. */
export interface LadderRow {
  hero_name?: string; class?: ClassId; level?: number; side?: string;
  guild_name?: string; tag?: string; color?: string; stars?: number;
  v?: number; x?: number; y?: number;
  /** In the own line (none for whoever stands on no list) and in the three first of last week. */
  place?: number;
}
export interface Ladder {
  kind: LadderKind; at: string | null; n: number; rows: LadderRow[]; me: LadderRow | null;
  /** The week: when it ends, and the three first of the last one. */
  ends_at?: string; last?: LadderRow[];
}
export const ladders = $state<{ open: LadderKind | null; got: Partial<Record<LadderKind, Ladder>>; no: string | null }>({ open: null, got: {}, no: null });

let whose = '';
let asked: Partial<Record<LadderKind, number>> = {};
export async function showLadder(kind: LadderKind): Promise<void> {
  const me = game.me?.character.id ?? '';
  if (whose !== me) { whose = me; asked = {}; ladders.got = {}; }
  ladders.open = kind;
  ladders.no = null;
  if (ladders.got[kind] && Date.now() - (asked[kind] ?? 0) < 60_000) return;
  asked[kind] = Date.now();
  const { data, error } = await supabase.rpc('ladder', { p_kind: kind });
  if (whose !== me) return;
  if (data) ladders.got[kind] = data as Ladder;
  else if (ladders.open === kind) ladders.no = errText(error);
}
