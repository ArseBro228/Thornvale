// v0.15.0: live PvP. One fight at a time: the server keeps the whole state, we poll it while the
// ring is open (and the server tells the other side at once, so they do not wait for the poll).
import type { RealtimeChannel } from '@supabase/supabase-js';
import { errText } from './logtext.svelte';
import { supabase } from './supabase';
import { listen, unlisten } from './realtime';
import { onPulse, setHot } from './pulse';
import { game, refresh, toast } from './game.svelte';
import type { ClassId } from './types';
import type { PvpFight } from './social.svelte';

export interface LiveFighter {
  i: number;
  id?: string;
  name: string;
  side: 'a' | 'b';
  class: ClassId | null;
  level: number;
  hp: number;
  max: number;
  mana: number;
  mmax: number;
  shield: number;
  guard: boolean;
  stun: number;
  steady: number;
  weak: { p: number; t: number } | null;
  dots: { name: string; d: number; t: number }[];
  buffs: { k: 'atk' | 'crit' | 'ward'; name: string; t: number }[];
  pets: { name: string; turns?: number; part?: number | null }[];
  out: 'ko' | 'yield' | null;
  swings: number;
  swings_total?: number;
  reach: number;
  dealt: number;
  grip?: string | null;
  /** v0.17.1 subclass signature mechanic state. */
  cm?: import('./classmech').ClassMech | null;
  role?: string | null;
  /** v0.34.5: combo states open on them, and their Poise. */
  cs?: import('./combos').OpenStates | null;
  po?: import('./combos').Poise | null;
  /** v0.35.0: the last skill used: what kind of move it was, in which round, and the last attack skill (Borrowed Face repeats it); how open they are to damage. */
  lmv?: { id: string; mv?: string; r: number; a?: string } | null;
  mk?: { p: number; u: number } | null;
  /** v0.35.2: skills are forbidden: what one costs (times the attack of whoever forbade it), and until which round. */
  fbn?: { by: number; x: number; u: number } | null;
  /** v0.35.4: the mark of Focus!. */
  fo?: import('./command').Focus | null;
  /** v0.16.8 battle for the land: played by the server (a garrison company, or a hero on instinct). */
  ai?: boolean;
  /** A hero who was away when the battle began or missed three turns. */
  away?: boolean;
  /** A garrison company: its building, soldiers at the start and HP per soldier. */
  company?: number | null;
  icon?: string | null;
  men?: number | null;
  shp?: number | null;
}

export interface LiveKitItem {
  id: string;
  name: string;
  category: string;
  qty: number;
  pool: 'heal' | 'mana' | 'other';
  left: number;
  heal_pct: number;
  mana_pct: number;
  atk_pct: number;
  ward_pct: number;
  crit_pct: number;
  buff_turns: number;
  bomb_mult: number;
  bomb_type: string | null;
}

export interface LiveLogLine {
  r: number;
  s: 'a' | 'b' | 'info';
  x: string;
  /** v0.36.0: a line about one fighter's class: its name, and the sentence as that fighter reads it (see ringtext.ts). */
  n?: string; y?: string;
}

export interface LiveFight {
  id: number;
  live: true;
  status: 'active' | 'done';
  kind: PvpFight['kind'];
  stake: number;
  /** v0.40.7: the two heroes whose gold is at stake (ids); in a fight that began earlier, everybody. */
  stakers?: string[] | null;
  winner: 'a' | 'b' | 'draw' | null;
  round: number;
  max_rounds: number;
  duel: boolean;
  dist: number;
  actor: number | null;
  turn_ends_at: string | null;
  turn_secs: number;
  heal_scale: number;
  now: string;
  seq: number;
  rating: { a: number; b: number; a_now: number; b_now: number } | null;
  side_a: string;
  side_b: string;
  fighters: LiveFighter[];
  /** v0.35.4: the banner each side stands by. */
  ba?: Partial<Record<'a' | 'b', import('./command').Banner>> | null;
  /** Missing when you are only watching. */
  me: {
    i: number;
    skills: { id: string; cd: number; reach: boolean; mana_ok: boolean }[];
    kit: LiveKitItem[];
    fb: number;
    move: number;
    noatk: boolean;
    afk: number;
    /** v0.34.6: your own answer. What a rival has ready is never sent. */
    an?: import('./types').AnswerState | null;
  } | null;
  log: LiveLogLine[];
  log_from: number;
  /** v0.37.9: a fight between two crews on a deck at sea. */
  sea?: boolean;
  /** v0.16.8: set when this is the battle for a land after a siege. Side a = besiegers, b = defenders. */
  siege?: { id: number; region: string; land: string; attacker: string; attacker_tag: string; defender: string | null } | null;
}

export interface Ladder {
  top: { name: string; level: number; class: ClassId | null; rating: number; wins: number; losses: number }[];
  me: { rating: number; wins: number; losses: number } | null;
}

export const pvp = $state({
  /** The fight on screen: mine, or one I am watching. Stays after it ends until closed. */
  fight: null as LiveFight | null,
  /** Challenges waiting: mine and those sent to me. */
  challenges: [] as PvpFight[],
  /** Local ms when `fight` was fetched and the server's clock then, for the turn timer. */
  fetchedAt: 0,
  acting: false,
  ladder: null as Ladder | null,
  ladderOpen: false,
});


let channel: RealtimeChannel | null = null;
let channelId = 0;
/** v0.39.9: the server tells of every move, on a topic of its own that only those hear who may see the fight. (Tabs from before
 *  told each other; they still hear from the server through their hero's own topic.) */
function follow(id: number) {
  if (channelId === id) return;
  hangUp();
  channelId = id;
  const look = () => void loadFight(id);
  channel = listen(`tv:pvp:${id}`, { move: (m) => { if (!(Number(m.seq) <= (pvp.fight?.seq ?? -1))) look(); } }, look);
}
function hangUp() {
  unlisten(channel);
  channel = null;
  channelId = 0;
}

function take(f: LiveFight | null) {
  if (!f) return;
  // Never step back to an older picture (a slow poll answered after our own move).
  if (pvp.fight && pvp.fight.id === f.id && f.seq < pvp.fight.seq) return;
  const ended = pvp.fight?.id === f.id && pvp.fight.status === 'active' && f.status === 'done';
  pvp.fight = f;
  pvp.fetchedAt = Date.now();
  if (f.status === 'active') follow(f.id);
  else hangUp();
  if (ended || (f.status === 'done' && f.me)) void refresh();
}

let loading = false;
export async function loadFight(id: number) {
  if (loading) return;
  loading = true;
  try {
    const { data, error } = await supabase.rpc('pvp_state', { p_id: id });
    if (!error && data) take(data as LiveFight);
  } finally {
    loading = false;
  }
}

/** Seconds left of the current turn, by the server's clock. */
export function turnLeft(now = Date.now()): number {
  const f = pvp.fight;
  if (!f || f.status !== 'active' || !f.turn_ends_at) return 0;
  const serverNow = new Date(f.now).getTime() + (now - pvp.fetchedAt);
  return Math.max(0, Math.ceil((new Date(f.turn_ends_at).getTime() - serverNow) / 1000));
}

/** v0.22.24: milliseconds since the current turn began, by the server's clock. */
export function turnElapsed(now = Date.now()): number {
  const f = pvp.fight;
  if (!f || f.status !== 'active' || !f.turn_ends_at) return 0;
  const serverNow = new Date(f.now).getTime() + (now - pvp.fetchedAt);
  return serverNow - (new Date(f.turn_ends_at).getTime() - (f.turn_secs ?? 30) * 1000);
}

export async function pvpAct(action: string, target: number | null = null) {
  const f = pvp.fight;
  if (!f || pvp.acting) return;
  pvp.acting = true;
  try {
    const { data, error } = await supabase.rpc('pvp_act', { p_id: f.id, p_action: action, p_target: target });
    if (error) {
      toast(errText(error), 'error');
      void loadFight(f.id);
      return;
    }
    take(data as LiveFight);
  } finally {
    pvp.acting = false;
  }
}

export function watchFight(id: number) {
  void loadFight(id);
}

export function closeFight() {
  if (pvp.fight?.status === 'active' && pvp.fight.me) return; // your own fight stays open
  pvp.fight = null;
  hangUp();
}

let pollBusy = false;
async function poll() {
  if (!game.me || pollBusy) return;
  pollBusy = true;
  try {
    const f = pvp.fight;
    if (f && f.status === 'active') {
      await loadFight(f.id);
      return;
    }
    const { data, error } = await supabase.rpc('pvp_poll');
    if (error || !data) return;
    const d = data as { fight: number | null; challenges: PvpFight[] };
    pvp.challenges = d.challenges ?? [];
    // While a challenge waits for its answer the heartbeat comes every 10 s (a safety net for a lost nudge).
    setHot('pvp', pvp.challenges.length > 0 ? 10 : 0);
    if (d.fight && (!pvp.fight || pvp.fight.id !== d.fight)) await loadFight(d.fight);
  } finally {
    pollBusy = false;
  }
}

let timer: ReturnType<typeof setInterval> | null = null;
let tick = 0;
/**
 * Starts the background watch (once, from App). In a fight it looks every 1.5 s, as before. Outside a fight
 * it no longer asks every 6 s (v0.31.1): the heartbeat's duel stamp and the server's nudge say when a
 * challenge or a fight appeared, and only then the details are fetched.
 */
export function startPvpWatch(): () => void {
  if (timer) return () => {};
  // In a fight every move also nudges the fighters' own topic (for tabs from before v0.39.9): it was just loaded then.
  const off = onPulse('pvp', () => { if (pvp.fight?.status !== 'active' || Date.now() - pvp.fetchedAt > 1000) void poll(); });
  timer = setInterval(() => {
    tick++;
    if (document.visibilityState !== 'visible') return;
    const inFight = pvp.fight?.status === 'active';
    const waiting = pvp.challenges.length > 0;
    if (inFight || (waiting && tick % 4 === 0)) void poll();
  }, 1500);
  return () => {
    if (timer) clearInterval(timer);
    timer = null;
    off();
    setHot('pvp', 0);
    hangUp();
  };
}

/** After sending, accepting or refusing a challenge elsewhere in the client. */
export const pvpPollNow = () => poll();

export async function acceptLive(id: number) {
  if (pvp.acting) return;
  pvp.acting = true;
  try {
    const { data, error } = await supabase.rpc('pvp_accept', { p_id: id });
    if (error) {
      toast(errText(error), 'error');
      void poll();
      return;
    }
    pvp.challenges = pvp.challenges.filter((c) => c.id !== id);
    take(data as LiveFight);
    void refresh();
  } finally {
    pvp.acting = false;
  }
}

/** v0.20.5: attack a hero in the open world. The fight starts at once, no answer needed. */
export async function attackLive(target: string, rpc: 'pvp_attack' | 'pvp_rob' = 'pvp_attack') {
  if (pvp.acting) return false;
  pvp.acting = true;
  try {
    const { data, error } = await supabase.rpc(rpc, { p_target: target });
    if (error) {
      toast(errText(error), 'error');
      return false;
    }
    take(data as LiveFight);
    void refresh();
    return true;
  } finally {
    pvp.acting = false;
  }
}

/** v0.15.2: ask the hero you just fought for another round, with the same stake. */
export async function rematch(f: LiveFight) {
  const foe = f.fighters.find((x) => x.i !== f.me?.i);
  if (!foe?.id || pvp.acting) return;
  pvp.acting = true;
  try {
    const { error } = await supabase.rpc('pvp_challenge', { p_target: foe.id, p_stake: f.stake });
    if (error) toast(errText(error), 'error');
    else {
      toast(`Challenge sent to ${foe.name}. They have 3 minutes to answer.`, 'ok');
      closeFight();
    }
    void poll();
  } finally {
    pvp.acting = false;
  }
}

export async function refuseLive(id: number, mine: boolean) {
  const { error } = await supabase.rpc(mine ? 'pvp_cancel' : 'pvp_decline', { p_id: id });
  if (error) toast(errText(error), 'error');
  pvp.challenges = pvp.challenges.filter((c) => c.id !== id);
  void poll();
}

export async function openLadder() {
  pvp.ladderOpen = true;
  const { data, error } = await supabase.rpc('pvp_ladder');
  if (!error && data) pvp.ladder = data as Ladder;
}
