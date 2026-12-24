// v0.39.8: the one place that touches the browser's localStorage. Some browsers refuse it (all cookies blocked, some private
// windows): even reading the name throws, and the game was a blank page there. Here nothing throws: without a storage the
// values last for the visit. tests/unit/store.test.ts sees to it that nobody goes past this file.

/** What could not be written down (or everything, where there is no storage). `null`: removed. */
const memory = new Map<string, string | null>();

function real(): Storage | null {
  try {
    return globalThis.localStorage ?? null;
  } catch {
    return null;
  }
}

export const store = {
  /** The text kept under `key`, or null. */
  get(key: string): string | null {
    if (memory.has(key)) return memory.get(key)!;
    try {
      return real()?.getItem(key) ?? null;
    } catch {
      return null;
    }
  },
  /** Keeps a text (until the page closes, when the browser does not take it). */
  set(key: string, value: string): void {
    try {
      const s = real();
      if (s) {
        s.setItem(key, value);
        memory.delete(key);
        return;
      }
    } catch { /* full, or refused */ }
    memory.set(key, value);
  },
  del(key: string) {
    try {
      real()?.removeItem(key);
      memory.delete(key);
    } catch {
      memory.set(key, null);
    }
  },
  /** Something kept with setJson, or `fallback` when there is nothing (or only half a text) under `key`. */
  json<T>(key: string, fallback: T): T {
    try {
      const s = store.get(key);
      return s === null ? fallback : ((JSON.parse(s) as T | null) ?? fallback);
    } catch {
      return fallback;
    }
  },
  setJson(key: string, value: unknown): void {
    store.set(key, JSON.stringify(value));
  },
};

/** v0.40.3: the same for one visit: this browser tab, until it is closed. A reload keeps it. */
export const visit = {
  get(key: string): string | null {
    try { return globalThis.sessionStorage?.getItem(key) ?? null; } catch { return null; }
  },
  set(key: string, value: string) {
    try { globalThis.sessionStorage?.setItem(key, value); } catch { /* refused: a reload starts at the map */ }
  },
};
