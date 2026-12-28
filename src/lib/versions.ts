// v0.39.8: comparing the game's version numbers ("0.39.8"). Free of Svelte so tests can import it.
const parts = (v: string) => v.replace(/^v/, '').split('.').map((x) => parseInt(x, 10) || 0);
/** True when version `a` came before version `b`. */
export function older(a: string, b: string): boolean {
  const x = parts(a), y = parts(b);
  for (let i = 0; i < Math.max(x.length, y.length); i++) if ((x[i] ?? 0) !== (y[i] ?? 0)) return (x[i] ?? 0) < (y[i] ?? 0);
  return false;
}
/** v0.42.0: does "What's new" open by itself? Only when this device last saw an older version. After a step back (the site went
    back to the version before) there is nothing new to tell, and the window would be empty. */
export const hasNews = (seen: string | null, now: string) => !!seen && older(seen, now);
