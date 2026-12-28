// v0.26.4: the world map's shapes (maplay.ts) are a lot of geometry, and the same world always gives the same ones. So they are kept on the
// device (IndexedDB, see localstore.ts) together with a fingerprint of what they were made from: the next start reads them back instead of
// working them out again. The page reads the outlines and borders; what the tiles are painted from stays with the map's worker.
import { keep, kept } from './localstore';

type Entry = { key: string; value: unknown };
/** The page's shapes, read once at its start. */
const OURS = ['lands', 'borders'] as const;
type Name = (typeof OURS)[number] | 'world';
const mem = new Map<Name, Entry>();
let loading: Promise<void> | null = null;

/** Reads the kept shapes into memory. Called once, early, so they are there by the time the map is built. */
export function preloadGeo(): Promise<void> {
  return (loading ??= Promise.all(
    OURS.map(async (n) => {
      const v = await kept<Entry>('data', 'geo:' + n);
      if (v && typeof v.key === 'string' && !mem.has(n)) mem.set(n, v);
    }),
  ).then(() => {}, () => {}));
}

/** The shape in memory under this name, if it was made from the same things (`key`: a fingerprint of all it depends on). */
export function shapeAt<T>(name: Name, key: string): T | null {
  const hit = mem.get(name);
  return hit?.key === key ? (hit.value as T) : null;
}
export function putShape(name: Name, key: string, value: unknown) {
  mem.set(name, { key, value });
}

/** The shape kept on the device, or a new one, which is then kept. */
export async function made<T>(name: Name, key: string, make: () => T): Promise<T> {
  const old = await kept<Entry>('data', 'geo:' + name).catch(() => null);
  if (old?.key === key) return old.value as T;
  const value = make();
  void keep('data', 'geo:' + name, { key, value } satisfies Entry);
  return value;
}
