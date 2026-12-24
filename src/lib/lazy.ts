// v0.39.8: a screen or window whose code is a file of its own, fetched when it is first opened.
//
//   const Guide = lazy(() => import('./components/Guide.svelte'), { name: 'Guide', window: true });
//   {#if open}<Guide onclose={close} />{/if}
//
// No text here is for players (LazyHost.svelte has those): i18n:skip
//
// It is used like the component itself; once the file is here it draws in the same tick. While the file is on its way, or
// when it does not come, LazyHost shows that (as a window with `window: true`, with ✕ calling the component's onclose).
// `Guide.load()` fetches the file ahead. bind: does not reach through; pass a function instead.
import type { Component } from 'svelte';
import LazyHost from '../components/LazyHost.svelte';

type Any = Component<any>;
export interface Entry {
  /** The component, once its file is here. */
  now: Any | null;
  get: () => Promise<Any>;
  /** English, for the report about a crash. */
  name: string;
  window: boolean;
}

const pause = (ms: number) => new Promise<void>((go) => setTimeout(go, ms));
const isPage = (r: Response) => !r.ok || (r.headers.get('content-type') ?? '').includes('text/html');

/** Styles that did not come. One that came back as a page is dropped by the browser without a word: it is there, and empty. */
const bare = () => [...document.querySelectorAll<HTMLLinkElement>('link[rel=stylesheet][href*="/assets/"]')].filter((l) => {
  try { return !l.sheet?.cssRules.length; } catch { return false; }
});

/**
 * Before a second try. While a release spreads over the servers the start page can come back under a file's name, and the
 * browser keeps that answer for a year (public/_headers): so the file is asked for once more past the browser's memory.
 * A style that failed stays in the page as a dead link, and nobody would ask for it again: it gets a new link.
 */
async function mend(error: unknown) {
  const file = /(?:https?:\/\/[^\s'"]+)?\/assets\/[\w.-]+\.js/.exec(String((error as Error)?.message ?? error))?.[0];
  if (file) await fetch(file, { cache: 'reload' });
  for (const l of bare()) {
    if (isPage(await fetch(l.href, { cache: 'reload' }))) throw error;
    const again = l.cloneNode() as HTMLLinkElement;
    await new Promise((ok, no) => { again.onload = ok; again.onerror = no; l.replaceWith(again); });
  }
}

export function lazy<C extends Any>(load: () => Promise<{ default: C }>, o: { name?: string; window?: boolean } = {}): C & { load: () => Promise<unknown> } {
  let going: Promise<Any> | null = null;
  let failed: unknown = null;
  const entry: Entry = {
    now: null,
    name: o.name ?? '',
    window: !!o.window,
    get: () => (going ??= (async () => {
      const one = async () => {
        const c = (await load()).default, l = bare()[0];
        if (l) throw new Error(`no style: ${new URL(l.href).pathname}`);
        return (entry.now = c);
      };
      try {
        if (failed) await mend(failed);
        return await one();
      } catch (e) {
        // Once more by itself: a line that was gone for a moment is no reason to bother anybody.
        await pause(700);
        await mend(e);
        return await one();
      }
    })().catch((e) => { going = null; failed = e; throw e; })),
  };
  const host = (anchor: unknown, props: Record<string, unknown>) => (LazyHost as unknown as (a: unknown, p: unknown) => unknown)(anchor, { entry, rest: props ?? {} });
  return Object.assign(host, { load: () => entry.get().catch(() => null) }) as unknown as C & { load: () => Promise<unknown> };
}

/** Why a file did not come: a newer release is out and took it away, no connection, or something else. */
export async function whyMissing(): Promise<'new' | 'offline' | 'other'> {
  try {
    const r = await fetch(`/version.json?t=${Date.now()}`, { cache: 'no-store' });
    if (isPage(r)) return 'other';
    const v = ((await r.json()) as { version?: string }).version;
    return v && v !== __APP_VERSION__ ? 'new' : 'other';
  } catch {
    return 'offline';
  }
}
