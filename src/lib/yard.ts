// v0.43.0: which materials the shipyard shows first: those you have. The rest stand behind "Show all".
export function shownFirst<T extends { id: string }>(all: T[], have: (id: string) => number, picked: string): T[] {
  return all.filter((x) => have(x.id) > 0 || x.id === picked);
}
/** What the choice begins with: the best tier there is enough of, else `now`, else the first. */
export function bestOwned<T extends { id: string; tier: number }>(all: T[], have: (id: string) => number, need: number, now?: string): string {
  const enough = all.filter((x) => have(x.id) >= need).sort((a, b) => b.tier - a.tier);
  return now ?? enough[0]?.id ?? all[0]?.id ?? '';
}
