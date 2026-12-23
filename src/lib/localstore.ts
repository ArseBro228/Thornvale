// v0.22.4: things kept on the player's own device between visits (IndexedDB), so they are made or downloaded once:
// the baked pictures of the world map (store `pics`) and the world's unchanging data (store `data`).
// Every call is safe where the browser has no storage (private windows, old browsers): it just finds nothing.

const DB = 'thornvale', VERSION = 1;
export type Store = 'pics' | 'data';
type Row<T> = { k: string; v: T; t: number };

let opening: Promise<IDBDatabase | null> | null = null;
function open(): Promise<IDBDatabase | null> {
  return (opening ??= new Promise((res) => {
    try {
      if (typeof indexedDB === 'undefined') return res(null);
      const rq = indexedDB.open(DB, VERSION);
      rq.onupgradeneeded = () => {
        for (const s of ['pics', 'data'] as Store[]) if (!rq.result.objectStoreNames.contains(s)) rq.result.createObjectStore(s, { keyPath: 'k' });
      };
      rq.onsuccess = () => {
        // Another tab with a newer game wants to change the stores: let it.
        rq.result.onversionchange = () => {
          rq.result.close();
          opening = null;
        };
        res(rq.result);
      };
      rq.onerror = rq.onblocked = () => res(null);
    } catch {
      res(null);
    }
  }));
}

function run<T>(store: Store, mode: IDBTransactionMode, work: (s: IDBObjectStore) => IDBRequest<T> | void): Promise<T | null> {
  return open().then(
    (db) =>
      new Promise<T | null>((res) => {
        if (!db) return res(null);
        try {
          const tx = db.transaction(store, mode);
          const rq = work(tx.objectStore(store));
          tx.oncomplete = () => res(rq ? rq.result : null);
          tx.onerror = tx.onabort = () => res(null);
        } catch {
          res(null);
        }
      }),
  );
}

const DAY = 86_400_000;

/** What was kept under `key`, or null. Marks it as used (at most once a day), so `prune` leaves it alone. */
export async function kept<T>(store: Store, key: string): Promise<T | null> {
  const row = await run<Row<T> | undefined>(store, 'readonly', (s) => s.get(key));
  if (!row) return null;
  if (Date.now() - row.t > DAY) void keep(store, key, row.v);
  return row.v;
}

/** Keeps `value` under `key` (a Blob, or anything that can be copied: plain objects, arrays, strings). Gives null when it could not. */
export function keep<T>(store: Store, key: string, value: T): Promise<unknown> {
  return run(store, 'readwrite', (s) => s.put({ k: key, v: value, t: Date.now() } satisfies Row<T>));
}

export function forget(store: Store, key: string): Promise<unknown> {
  return run(store, 'readwrite', (s) => s.delete(key));
}

/**
 * v0.36.3: for things that used to be in localStorage and outgrew it. What was kept under `key`; a copy that is still in localStorage
 * moves over, and is only deleted there once it is safe here.
 */
export async function keptAnywhere<T>(store: Store, key: string): Promise<T | null> {
  let old: T | null = null;
  try { old = JSON.parse(localStorage.getItem(key) ?? 'null') as T | null; } catch { /* no storage, or half a text */ }
  if (!old) return kept<T>(store, key);
  if (await keep(store, key, old)) localStorage.removeItem(key);
  return old;
}

/** Keeps `value` under `key`, in localStorage where the browser has no IndexedDB. When it fits nowhere, the older copy stays. */
export async function keepAnywhere<T>(store: Store, key: string, value: T): Promise<void> {
  const safe = await keep(store, key, value);
  try {
    if (safe) localStorage.removeItem(key);
    else localStorage.setItem(key, JSON.stringify(value));
  } catch { /* full, or no storage: the value is still used now */ }
}

/** Throws away what has not been used for `days` (pictures of an older world, another language's words). */
export function prune(store: Store, days: number): Promise<unknown> {
  const before = Date.now() - days * DAY;
  return run(store, 'readwrite', (s) => {
    const rq = s.openCursor();
    rq.onsuccess = () => {
      const c = rq.result;
      if (!c) return;
      if ((c.value as Row<unknown>).t < before) c.delete();
      c.continue();
    };
  });
}

/**
 * Asks the browser not to clear the game's stored data when the device runs low on space. Browsers that would
 * show the player a question for this (Firefox) are left alone: the data is only a cache and is rebuilt if lost.
 */
export function askToStay(): void {
  try {
    if (typeof navigator === 'undefined' || /firefox/i.test(navigator.userAgent)) return;
    void navigator.storage?.persisted?.().then((yes) => yes || navigator.storage.persist?.()).catch(() => {});
  } catch {
    // no storage manager: nothing to ask
  }
}
