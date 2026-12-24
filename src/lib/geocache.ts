// v0.26.4: the world map's shapes (each land's outline, the ~28,000 terrain symbols' places) are worked out from the
// world data with a lot of geometry: on a slow phone that was a second or more each time the game opened. The same
// world gives the same shapes, so the results are kept on the device (IndexedDB, see localstore.ts) together with a
// fingerprint of what they were made from: the next start reads them back instead of working them out again.
// v0.40.1: also the borders of realms and kingdoms, the points of the open sea and the whole world as the tiles are painted
// from it. Their fingerprints hold the game's version, so changed drawing code never meets an old shape.

import { keep, kept } from './localstore';

type Entry = { key: string; value: unknown };
const NAMES = ['territories', 'terrain', 'sea', 'realms', 'kingdoms', 'world'] as const;
export type GeoName = (typeof NAMES)[number];
const mem = new Map<string, Entry>();
let loading: Promise<void> | null = null;

/** Reads the kept shapes into memory. Called once, early, so they are there by the time the map is built. */
export function preloadGeo(): Promise<void> {
  return (loading ??= Promise.all(
    NAMES.map(async (n) => {
      const v = await kept<Entry>('data', 'geo:' + n);
      if (v && typeof v.key === 'string' && !mem.has(n)) mem.set(n, v);
    }),
  ).then(
    () => {},
    () => {},
  ));
}

/**
 * The result of `compute`, or the kept one if it was made from the same inputs (`key`: a fingerprint of everything
 * the result depends on). `pack` turns a result into something storable, `unpack` turns it back.
 */
export function geoCached<T>(name: GeoName, key: string, compute: () => T, pack: (v: T) => unknown, unpack: (s: unknown) => T | null): T {
  const hit = mem.get(name);
  if (hit && hit.key === key) {
    try {
      const v = unpack(hit.value);
      if (v) return v;
    } catch {
      /* worked out again below */
    }
  }
  const v = compute();
  try {
    const stored = pack(v);
    mem.set(name, { key, value: stored });
    void keep('data', 'geo:' + name, { key, value: stored });
  } catch {
    /* only a cache */
  }
  return v;
}
