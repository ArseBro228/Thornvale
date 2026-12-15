// v0.22.24: the turn clock. Every turn lasts at least `min` and at most `max` seconds (solo, party, duels and
// land battles); a turn left past `max` is played on instinct with the hero's Auto-Battle settings. Auto-Battle
// fights take `auto` seconds a turn. The numbers live in the database (combat_tune) and are fetched once.
import { supabase } from './supabase';

export const clock = $state({ min: 2, max: 30, auto: 2 });

let asked = false;
export async function loadTurnClock() {
  if (asked) return;
  asked = true;
  const { data, error } = await supabase.from('combat_tune').select('key,val').in('key', ['turn_min', 'turn_max', 'auto_turn']);
  if (error || !data) {
    asked = false;
    return;
  }
  for (const r of data as { key: string; val: number }[]) {
    const v = Number(r.val);
    if (!Number.isFinite(v)) continue;
    if (r.key === 'turn_min') clock.min = v;
    else if (r.key === 'turn_max') clock.max = v;
    else if (r.key === 'auto_turn') clock.auto = v;
  }
}

/** Where a turn that began at `start` (ms) stands at `now` (ms). */
export function turnPhase(start: number, now: number) {
  const el = Math.max(0, now - start);
  const minMs = clock.min * 1000, maxMs = clock.max * 1000;
  return {
    /** The first action of the turn is allowed. */
    ready: el >= minMs - 250,
    /** Seconds until the first action is allowed. */
    wait: Math.max(0, Math.ceil((minMs - el) / 1000)),
    /** Seconds left before instinct takes over. */
    left: Math.max(0, Math.ceil((maxMs - el) / 1000)),
    /** 1 at the start of the turn, 0 when it runs out. */
    frac: Math.max(0, Math.min(1, 1 - el / maxMs)),
    over: el >= maxMs,
  };
}
