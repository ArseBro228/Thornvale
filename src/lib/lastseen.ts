// v0.42.2: how long ago somebody was here, from the day the server names. It never names an hour, so nothing here is finer than a day.
const DAY = 86_400_000;

/** Whole days between that day ("2026-12-28", as the server counts them) and now; null when nobody was ever seen. */
export function daysSince(day: string | null | undefined, now: number): number | null {
  const at = day ? Date.parse(`${day}T00:00:00Z`) : NaN;
  return Number.isFinite(at) ? Math.max(0, Math.floor(now / DAY) - Math.floor(at / DAY)) : null;
}

export type Quiet = { is: 'today' | 'week' | 'never' } | { is: 'weeks' | 'months'; n: number };
/** How a guild sounds from outside: somebody was here today or in the last seven days, or it has been quiet for so long. */
export function quietFor(days: number | null): Quiet {
  if (days === null) return { is: 'never' };
  if (days < 1) return { is: 'today' };
  if (days < 7) return { is: 'week' };
  return days < 60 ? { is: 'weeks', n: Math.floor(days / 7) } : { is: 'months', n: Math.floor(days / 30) };
}
