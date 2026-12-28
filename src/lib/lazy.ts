// v0.39.8: a screen or window whose code is a file of its own, fetched when it is first opened.
//
//   const Guide = lazy('Guide');                         a name on the list in screens.ts
//   {#if open}<Guide onclose={close} />{/if}
//
// No text here is for players (LazyHost.svelte has those): i18n:skip
//
// It is used like the component itself; once the file is here it draws in the same tick. While the file is on its way, or
// when it does not come, LazyHost shows that (as a window with `window: true`, with ✕ calling the component's onclose).
// `Guide.load()` fetches the file ahead. bind: does not reach through; pass a function instead.
// v0.40.1: the files are named in one list (screens.ts), not where a screen is used: see there why.
import type { Component, ComponentProps } from 'svelte';
import LazyHost from '../components/LazyHost.svelte';
import { screens, type Screen } from './screenlist';
import type { ScreenName, Screens } from './screens';

type Any = Component<any>;
export interface Entry {
  /** The component, once its file is here. */
  now: Any | null;
  get: () => Promise<Any>;
  /** English, for the report about a crash. */
  name: string;
  window: boolean;
  /** It opens by itself (a trade offer, a duel): nothing is shown while its file is on the way. */
  quiet: boolean;
}
/** Every screen may get an onclose, also one that does not ask for it: LazyHost calls it when the screen cannot be shown. */
type Shut = { onclose?: () => void };
type Lazy<C extends Any> = Component<ComponentProps<C> extends Record<string, never> ? Shut : ComponentProps<C> & Shut> & { load: () => Promise<unknown> };

const pause = (ms: number) => new Promise<void>((go) => setTimeout(go, ms));
const isPage = (r: Response) => !r.ok || (r.headers.get('content-type') ?? '').includes('text/html');

/**
 * Styles that did not come. One that came back as a page is dropped by the browser without a word: it is there, and empty.
 * v0.40.1: one without any sheet is most likely still on its way, for another screen: it only counts when the error names it.
 */
const bare = (error?: unknown) => [...document.querySelectorAll<HTMLLinkElement>('link[rel=stylesheet][href*="/assets/"]')].filter((l) => {
  try { return l.sheet ? !l.sheet.cssRules.length : String((error as Error)?.message ?? '').includes(new URL(l.href).pathname); } catch { return false; }
});

/** The files a file needs, all the way down: the error names only the first one, whichever of them was wrong. */
async function whole(url: string, seen: Set<string>, error: unknown) {
  if (seen.has(url)) return;
  seen.add(url);
  let r = await fetch(url);
  if (isPage(r)) r = await fetch(url, { cache: 'reload' });
  if (isPage(r)) throw error;
  const needs = [...(await r.text()).matchAll(/\b(?:from|import)\s*["']\.\/([\w.-]+\.js)["']/g)];
  await Promise.all(needs.map((m) => whole(new URL(m[1], url).href, seen, error)));
}

/**
 * Before a second try. While a release spreads over the servers the start page can come back under a file's name, and the
 * browser keeps that answer for a year (public/_headers): so the file is asked for once more past the browser's memory.
 * A style that failed stays in the page as a dead link, and nobody would ask for it again: it gets a new link.
 */
async function mend(error: unknown) {
  const file = /(?:https?:\/\/[^\s'"]+)?\/assets\/[\w.-]+\.js/.exec(String((error as Error)?.message ?? error))?.[0];
  if (file) await fetch(file, { cache: 'reload' });
  if (file) await whole(new URL(file, location.href).href, new Set(), error);
  for (const l of bare(error)) {
    if (isPage(await fetch(l.href, { cache: 'reload' }))) throw error;
    const again = l.cloneNode() as HTMLLinkElement;
    await new Promise((ok, no) => { again.onload = ok; again.onerror = no; l.replaceWith(again); });
  }
}

/** One of each: a screen that is opened again, or from another place, is there in the same tick. */
const made = new Map<string, unknown>();

/** The screen `name` of the list in screens.ts. */
export function lazy<K extends ScreenName>(name: K): Lazy<Awaited<ReturnType<Screens[K]['get']>>['default']> {
  let one = made.get(name);
  if (!one) made.set(name, (one = host(() => screens.list![name])));
  return one as never;
}

function host(it: () => Screen) {
  let going: Promise<Any> | null = null;
  let failed: unknown = null;
  const entry: Entry = {
    now: null,
    get name() { return it().name; },
    get window() { return !!it().window; },
    get quiet() { return !!it().quiet; },
    get: () => (going ??= (async () => {
      const one = async () => {
        const c = (await it().get()).default as Any, l = bare()[0];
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
  const draw = (anchor: unknown, props: Record<string, unknown>) => (LazyHost as unknown as (a: unknown, p: unknown) => unknown)(anchor, { entry, rest: props ?? {} });
  return Object.assign(draw, { load: () => entry.get().catch(() => null) });
}

/**
 * Fetches screens nobody has opened yet, one after another, each when the browser has nothing better to do: the first tap on Hero
 * should not wait for a file. Not for somebody who asked their browser to save data. `more` is what these screens share.
 */
export function ahead(names: ScreenName[], more?: () => Promise<unknown>) {
  if ((navigator as { connection?: { saveData?: boolean } }).connection?.saveData) return;
  const idle = (go: () => void) => (typeof requestIdleCallback === 'function' ? requestIdleCallback(go, { timeout: 8000 }) : setTimeout(go, 1500));
  const next = () => { const n = names.shift(); if (n) idle(() => void lazy(n).load().then(next)); };
  if (more) idle(() => void more().then(next)); else next();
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
