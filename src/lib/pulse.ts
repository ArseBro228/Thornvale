// The heartbeat (v0.31.1, migration 0221).
//
// Until now five timers each asked the server their own question every few seconds (duels, party, trades, who
// is here, the ground, mail, friends). Now one small question, pulse(), answers with a short stamp per feature,
// and a feature's details are loaded only when its stamp changed. The server also nudges the hero over Realtime
// ("look at your party now"), so news arrives at once and the heartbeat itself can be slow.
//
//   onPulse('party', load)   load runs when the party stamp changes (and once at the start)
//   onBeat(load)             load rides along with every heartbeat (in the same request)
//   setHot('party', 10)      while a party is formed, beat every 10 s instead of every 30
import { supabase } from './supabase';
import { net } from './net';
import { cosmetic, seedsDue, setSeeds } from './rng';

export type PulseKey = 'party' | 'trade' | 'pvp' | 'mail' | 'friends' | 'ground' | 'war' | 'ship' | 'help' | 'guild' | 'support';
const KEYS: PulseKey[] = ['party', 'trade', 'pvp', 'mail', 'friends', 'ground', 'war', 'ship', 'help', 'guild', 'support'];   // v0.33.3: war; v0.37.2: ship and v0.40.0: help (only nudges, they have no stamp); v0.40.6: guild (rank and invites); v0.41.1: support (answers not seen yet)
const CALM = 30;          // seconds between heartbeats when nothing is going on

/** A loader may answer false: its details did not come, so the stamp does not count as seen and the next heartbeat asks again. */
type Load = () => unknown;
const subs = new Map<PulseKey, Set<Load>>();
const riders = new Set<() => void>();
const hot = new Map<string, number>();
let last: Record<string, unknown> | null = null;
let lastAt = 0;
let lastRide = 0;
let wait = CALM * 1000;
let beats = 0;
let timer: ReturnType<typeof setInterval> | null = null;
let realtimeUp: () => boolean = () => false;
const justLoaded = new Set<PulseKey>();
let poked = new Set<PulseKey>();
let pokeTimer: ReturnType<typeof setTimeout> | null = null;

const run = (k: PulseKey, fn: Load) => {
  const lost = () => { if (last) delete last[k]; };
  try { void Promise.resolve(fn()).then((ok) => { if (ok === false) lost(); }, lost); } catch { /* one feature's trouble */ }
};
const fire = (k: PulseKey) => { for (const fn of subs.get(k) ?? []) run(k, fn); };

/** Runs `fn` whenever the stamp of `key` changes. Returns the way to stop. */
export function onPulse(key: PulseKey, fn: Load): () => void {
  let set = subs.get(key);
  if (!set) subs.set(key, (set = new Set()));
  set.add(fn);
  // Stamps are already known: this listener came late (a panel just opened) and loads once now.
  if (last) queueMicrotask(() => run(key, fn));
  return () => { set!.delete(fn); };
}

/** Runs `fn` with every heartbeat; what it asks the server travels in the heartbeat's own request. */
export function onBeat(fn: () => void): () => void {
  riders.add(fn);
  return () => { riders.delete(fn); };
}

/** While `seconds` > 0, the heartbeat comes at least that often (0 lets go). */
export function setHot(who: string, seconds: number) {
  if (seconds > 0) hot.set(who, seconds);
  else hot.delete(who);
}

/** Seconds between heartbeats right now. Without Realtime nudges nothing else brings news, so it is faster. */
export function cadence(): number {
  let s = CALM;
  for (const v of hot.values()) s = Math.min(s, v);
  return realtimeUp() ? s : Math.max(4, Math.round(s / 3));
}

/** Takes the answer of pulse() and reloads what changed. */
export function takePulse(p: unknown) {
  if (!p || typeof p !== 'object') return;
  const now = p as Record<string, unknown>;
  const before = last;
  last = { ...now };
  for (const k of KEYS) {
    if (before && String(before[k]) === String(now[k])) continue;
    if (justLoaded.has(k)) continue;        // its details were asked for in the same request, after the stamp
    fire(k);
  }
  justLoaded.clear();
}

/**
 * Asks the server for the stamps (and new cosmetic seeds when the old ones run out). `mark` lets the caller
 * put the question into a chain of its own (see act() in game.svelte.ts).
 */
export async function askPulse(withRiders = false, mark?: <B extends { setHeader(n: string, v: string): B }>(b: B) => B): Promise<void> {
  // A sync that happens to leave when the riders are due takes them along (otherwise they would follow alone).
  // "Due" a little early here and a little late in beat(): with a sync every 15 s or so (Auto-Battle) the riders
  // then always travel with it.
  if (!withRiders && riders.size && Date.now() - lastRide >= wait * 0.7) withRiders = true;
  lastAt = Date.now();
  if (seedsDue(net.serverNow())) void supabase.rpc('rng_seeds').then(({ data, error }) => { if (!error) setSeeds(data); });
  if (withRiders) lastRide = lastAt;
  const q = supabase.rpc('pulse');
  const asked = (mark ? mark(q) : q).then((r) => r);
  if (withRiders) ride();
  const { data, error } = await asked;
  if (error) {
    justLoaded.clear();     // v0.39.8: no stamps came, so nothing may be skipped with the next ones
    return;
  }
  takePulse(data);
}

/** The server nudged us: `key` has news. Its details and the stamps are asked for together. */
export function pokePulse(key: string) {
  if (!KEYS.includes(key as PulseKey)) return;
  poked.add(key as PulseKey);
  if (pokeTimer) return;
  // Several nudges often come at once (a trade row changes twice in one action): answer them together.
  pokeTimer = setTimeout(() => {
    pokeTimer = null;
    const keys = poked;
    poked = new Set();
    const stamps = askPulse();
    for (const k of keys) {
      fire(k);
      // In one request the details are read after the stamp, so the stamp cannot be newer than what we show.
      if (net.on) justLoaded.add(k);
    }
    void stamps;
  }, 120);
}

// v0.42.6: a call had gone through and only its answer was lost, so the screens show how things stood before it. All of it is looked at again, as soon as
// whoever made the call has heard of it.
net.onWent(() => { last = null; setTimeout(() => { if (timer) void askPulse(true); }, 300); });

const ride = () => { for (const r of riders) { try { r(); } catch { /* a rider's trouble */ } } };

function beat() {
  if (typeof document !== 'undefined' && document.visibilityState !== 'visible') return;
  const t = Date.now();
  if (t - lastAt < wait) {
    // The stamps are fresh (a sync just brought them), but the riders have not been out for a while.
    if (riders.size && t - lastRide >= wait * 1.5) { lastRide = t; ride(); }
    return;
  }
  // The next gap: the pace of the moment, give or take 15% so that players do not all ask in the same second.
  // (A cosmetic roll from the hero's public seed: see rng.ts.)
  wait = cadence() * 1000 * (0.85 + 0.3 * cosmetic('beat', beats++, net.serverNow()));
  void askPulse(true);
}

/** True while the heartbeat runs: it then also keeps the night watch. */
export const pulseLive = () => timer !== null;

/** Starts the heartbeat (once the hero is loaded). `isRealtimeUp` says whether nudges can arrive. */
export function startPulse(isRealtimeUp: () => boolean) {
  realtimeUp = isRealtimeUp;
  if (timer) return;
  wait = cadence() * 1000;
  timer = setInterval(() => {
    // A change of pace (a party formed, Realtime dropped) takes effect at once, not after the old gap.
    wait = Math.min(wait, cadence() * 1150);
    beat();
  }, 1000);
  if (typeof document === 'undefined') return;
  // Back on the tab: look at once if the last look is not fresh. Back on the line: that look did not get through.
  document.addEventListener('visibilitychange', () => { if (Date.now() - lastAt > 5000) back(); });
  globalThis.addEventListener?.('online', back);
}
const back = () => { if (document.visibilityState === 'visible') void askPulse(true); };

