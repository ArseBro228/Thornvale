// v0.39.8: one way to load what a screen shows (loadInto, wired up in loading.svelte.ts). One lost answer used to empty a
// screen that was fine, and leave its "Loading…" line standing for good. Now:
//   - what is on screen stays until a newer answer is here; an answer overtaken by a newer one is dropped;
//   - no answer: asked again after 2 and after 6 seconds, then the screen says so and offers "Try again" (LoadLine);
//   - the game itself said no (not here, not yet): its reason is shown and nothing is asked again.
// Free of Svelte so tests can import it.
import { errorCode, noFunction } from './textcodes.ts';

/** 'late': no answer after all tries. 'no': the server refused, with a reason. 'old': the server does not have this yet. */
export type Why = 'late' | 'no' | 'old';
export type LoadOptions = { args?: Record<string, unknown>; /** Several loads of one function are told apart by a key of their own. */ key?: string; /** Runs when the server refused: what is on screen is no longer true. */ refused?: () => void;
  /** Another question than a call of `fn` (a table, page by page): `fn` is then only its name. */ from?: () => PromiseLike<{ data: unknown; error: unknown }> };
type Ask = (fn: string, args?: Record<string, unknown>) => PromiseLike<{ data: unknown; error: unknown }>;

export function makeLoader(ask: Ask, note: (key: string, why: Why | null, error?: unknown) => void, waits = [2000, 6000], sleep = (ms: number) => new Promise<void>((r) => setTimeout(r, ms))) {
  const asked = new Map<string, number>(), shown = new Map<string, number>();
  /** Asks `fn` and hands the answer to `set`. False when no answer came at the first try (the next ones run on their own). */
  return async function loadInto<T>(fn: string, set: (data: T) => void | Promise<void>, o: LoadOptions = {}): Promise<boolean> {
    const key = o.key ?? fn, my = (asked.get(key) ?? 0) + 1;
    asked.set(key, my);
    /** True when there is nothing more to ask for. */
    const once = async (): Promise<boolean | null> => {
      const { data, error } = await (o.from ? o.from() : ask(fn, o.args));
      if (my < (shown.get(key) ?? 0)) return null;
      if (!error) {
        shown.set(key, my);
        note(key, null);
        await set(data as T);
        return true;
      }
      const e = error as { code?: string };
      if (noFunction(error)) note(key, 'old');
      else if (errorCode(error) || e.code === 'P0001') { shown.set(key, my); note(key, 'no', error); o.refused?.(); }
      else return false;
      return null;
    };
    const first = await once();
    if (first === false) void (async () => {
      for (const ms of waits) {
        await sleep(ms);
        if (asked.get(key) !== my) return;      // somebody asked again meanwhile, with tries of their own
        if ((await once()) !== false) return;
      }
      if (asked.get(key) === my) note(key, 'late');
    })();
    return first !== false;
  };
}
