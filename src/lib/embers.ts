// The Day's Embers: what the sign on the "Next step" card, the dot on the Quests tab and the panel say. The server counts (migration
// 0327); this reads its answer for the moment somebody looks. Free of Svelte so tests can import it. What only the panel needs is in deeds.ts.

/** `embers` in get_my_state(): null for a hero without a banner, missing on an older server. */
export interface Embers {
  /** The deeds of today, one bit each (DEEDS). */
  done: number;
  /** So many light the ember. */
  need: number;
  /** The days of this week whose ember is lit: Monday 1, Tuesday 2, Wednesday 4 ... */
  days: number;
  /** So many fill the hearth chest. */
  week: number;
  /** Monday is 1. Day and week are those of the royal courts. */
  today: number;
  /** A full chest that nobody opened yet, this week's or an older one. */
  waits: boolean;
  /** This week's was opened. */
  opened: boolean;
  /** Gold and XP of an ember and of the chest. */
  pay: [number, number];
  chest: [number, number];
  day_ends: string;
  week_ends: string;
}
export type EmberDay = 'lit' | 'missed' | 'today' | 'ahead';
export interface EmberView { done: number; /** deeds that count for the ember */ n: number; need: number; lit: boolean; days: EmberDay[]; /** embers of this week */ burning: number; week: number; waits: boolean; opened: boolean }

const bits = (n: number) => { let c = 0; for (let x = n; x; x &= x - 1) c++; return c; };

export function emberView(e: Embers, now: number): EmberView {
  // An answer from before midnight, and nothing has been asked since: the new day has no deeds yet, a new week no embers.
  const newDay = now >= Date.parse(e.day_ends), newWeek = now >= Date.parse(e.week_ends);
  const done = newDay ? 0 : e.done, days = newWeek ? 0 : e.days, today = newDay ? (e.today % 7) + 1 : e.today;
  const lit = !!(days & (1 << (today - 1)));
  return {
    done, need: e.need, lit, n: lit ? e.need : Math.min(e.need, bits(done)), burning: bits(days), week: e.week, waits: e.waits, opened: e.opened && !newWeek,
    days: Array.from({ length: 7 }, (_, i): EmberDay => (days & (1 << i) ? 'lit' : i + 1 === today ? 'today' : i + 1 < today ? 'missed' : 'ahead')),
  };
}
