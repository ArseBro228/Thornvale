// v0.38.8: Worldsend has broken to pieces, and chains hold them together. The wind turns (or goes on) every hour and a half. Blows it across a chain, nobody can walk there: one waits,
// for three turns of the wind at most. Behind a walker it makes the way shorter, in the face longer. And while it blows in over the edge of the world, twice as much is found in the lands
// of the rim. The server works all of this out in chain_course(), chain_wait(), chain_pace() and rim_open(); tests/db/worldsend.test.mjs compares the two. Directions are 0 to 7:
// 0 = to the right of the map, 2 = down. The wind itself is the server's secret: the map gets this one and the next four (clime_map). Times are in milliseconds.
export const WIND_MS = 90 * 60 * 1000;
const TURNS = 3, BEHIND = 0.75, AGAINST = 1.25;

/** The winds that the server told: `list[0]` blows until `until`, each of the others for an hour and a half after it. */
export interface Winds { list: number[]; until: number }
export const windsOf = (map: { winds?: number[]; wind_until?: string } | null | undefined): Winds | null =>
  map?.winds?.length && map.wind_until ? { list: map.winds, until: Date.parse(map.wind_until) } : null;
const block = (w: Winds, at: number) => Math.floor((at - (w.until - WIND_MS)) / WIND_MS);
/** Where the wind blows to at that time, or null when nobody knows yet. */
export const windAt = (w: Winds | null, at: number): number | null => w?.list[block(w, at)] ?? null;
/** When the wind of that time ends. */
export const windUntil = (w: Winds, at: number) => w.until + block(w, at) * WIND_MS;

/** The way of a chain for somebody who walks it from `from`: it is stored as it leads from a to b. */
export const chainFrom = (road: { a: string; chain?: number | null }, from: string): number | null => (road.chain == null ? null : road.a === from ? road.chain : (road.chain + 4) % 8);
/** 1 = the wind is behind, -1 = in the face, 0 = it blows across and nobody can walk. */
export const chainCourse = (chain: number, wind: number): 1 | 0 | -1 => {
  const d = (chain - wind + 16) % 8;
  return d === 0 || d === 1 || d === 7 ? 1 : d === 2 || d === 6 ? 0 : -1;
};
/** Seconds that somebody waits at a chain who gets there at that time. A wind that nobody knows yet is not waited for. */
export function chainWait(chain: number | null | undefined, w: Winds | null, at: number): number {
  if (chain == null || !w) return 0;
  let t = at;
  for (let i = 0; i < TURNS; i++) {
    const wind = windAt(w, t);
    if (wind == null || chainCourse(chain, wind) !== 0) break;
    t = windUntil(w, t);
  }
  return (t - at) / 1000;
}
/** How much longer or shorter the way is for somebody who sets foot on the chain at that time. */
export function chainPace(chain: number | null | undefined, w: Winds | null, at: number): number {
  const wind = chain == null ? null : windAt(w, at);
  return wind == null ? 1 : chainCourse(chain!, wind) === 1 ? BEHIND : AGAINST;
}
/** Does the wind blow in over the edge here? `rim` = where nothing lies. */
export const rimOpen = (rim: number | null | undefined, wind: number | null) => rim != null && wind != null && [3, 4, 5].includes((wind - rim + 16) % 8);
/** The arrow of a wind. */
export const windArrow = (wind: number) => ['→', '↘', '↓', '↙', '←', '↖', '↑', '↗'][wind];
