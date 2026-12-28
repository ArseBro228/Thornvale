// v0.25.9: Thornvale as an installed app (a Progressive Web App): the install button, whether the game runs as an
// app, the phone's Back button, and the service worker that keeps the game's files on the device (pwa/sw.js).
// Loaded first thing by main.ts, because the browser offers the install only once, early, and never again.
import { tick } from 'svelte';
import { closable, guarded, onWindows, topWindow, windows } from './modal';
import { store } from './store';

interface InstallEvent extends Event {
  prompt(): Promise<void>;
  userChoice: Promise<{ outcome: 'accepted' | 'dismissed' }>;
}

const nav = typeof navigator !== 'undefined' ? navigator : null;
const ua = nav?.userAgent ?? '';
/** iPhone and iPad (iPadOS says it is a Mac, but has a touch screen). */
const ios = /iphone|ipad|ipod/i.test(ua) || (/macintosh/i.test(ua) && (nav?.maxTouchPoints ?? 0) > 1);
const standaloneNow = () =>
  typeof window !== 'undefined' &&
  (window.matchMedia('(display-mode: standalone)').matches ||
    window.matchMedia('(display-mode: fullscreen)').matches ||
    window.matchMedia('(display-mode: minimal-ui)').matches ||
    (nav as Navigator & { standalone?: boolean } | null)?.standalone === true);

export const app = $state({
  /** The game runs as an installed app (its own window or home-screen icon), not in a browser tab. */
  standalone: standaloneNow(),
  /** The browser offers to install it: the Install button can show the browser's own install window. */
  canInstall: false,
  /** iPhone/iPad Safari: no install window there; the player adds it from the Share menu. */
  iosHint: false,
  /** Installed in this visit. */
  installed: false,
});
app.iosHint = ios && !app.standalone && /safari/i.test(ua) && !/crios|fxios|edgios/i.test(ua);

let offer: InstallEvent | null = null;

if (typeof window !== 'undefined') {
  window.addEventListener('beforeinstallprompt', (e) => {
    // The browser's own small banner is held back: the game offers it in its own words (Settings, More, a hint).
    e.preventDefault();
    offer = e as InstallEvent;
    app.canInstall = true;
  });
  window.addEventListener('appinstalled', () => {
    offer = null;
    app.canInstall = false;
    app.installed = true;
  });
  window.matchMedia('(display-mode: standalone)').addEventListener?.('change', () => (app.standalone = standaloneNow()));
}

/** Shows the browser's install window. True when the player said yes. */
export async function installApp(): Promise<boolean> {
  const o = offer;
  if (!o) return false;
  offer = null;
  app.canInstall = false;
  try {
    await o.prompt();
    const { outcome } = await o.userChoice;
    if (outcome === 'accepted') app.installed = true;
    return outcome === 'accepted';
  } catch {
    return false;
  }
}

/** Whether there is anything to offer: an install window, or the iPhone's Share-menu steps. */
export const installable = () => !app.standalone && !app.installed && (app.canInstall || app.iosHint);

const HINT_KEY = 'tv-install-hint';
/** The one-time "install the app" hint was closed (or used) on this device. */
export const hintDismissed = () => store.get(HINT_KEY) === '1';
export const dismissHint = () => store.set(HINT_KEY, '1');

// ---- The service worker ----

let workerStarted = false;
/**
 * Starts the service worker (built releases only: in development the files change all the time).
 * v0.39.8: it downloads the whole game, so it waits until the hero is on the screen (App.svelte) and the browser has
 * nothing better to do; it used to take the line away from the very start. On the log-in page it comes after 20 s.
 */
export function startServiceWorker() {
  if (workerStarted || !nav || !('serviceWorker' in nav) || !import.meta.env.PROD) return;
  workerStarted = true;
  const go = () =>
    void nav.serviceWorker.register('/sw.js', { updateViaCache: 'none' }).catch(() => {
      // no worker (private window, old browser): the game works as a plain web page
    });
  if (typeof requestIdleCallback === 'function') requestIdleCallback(go, { timeout: 10_000 });
  else setTimeout(go, 2000);
}

/**
 * A newer release is out (the new-version bar saw it): the worker of that release starts downloading its files now,
 * so the reload that follows is quick.
 */
export function fetchNewRelease() {
  if (!nav || !('serviceWorker' in nav)) return;
  void nav.serviceWorker.getRegistration().then((r) => r?.update()).catch(() => {});
}

// ---- The phone's Back button ----
// In the app there is no page before, so Back closed the game at once, in the middle of a fight. Now Back closes the open window
// or sheet; with nothing open it asks for a second press within 2 seconds before the app closes.
// v0.40.3: in a browser tab Back closes the open window too, one after the other, and leaves the page only when nothing is open:
// each open window has an entry of its own in the browser's history, and the entry goes when the window is closed another way.

let backArmed = false;
let backTimer: ReturnType<typeof setTimeout> | undefined;
const GUARD = { thornvale: 'back-guard' };
const isGuard = (s: unknown) => !!s && (s as { thornvale?: string }).thornvale === 'back-guard';
/** A window closes on Back the way it closes on Escape. */
const escape = (w: HTMLElement) => w.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true, cancelable: true }));
/** Closes what Back would close, the window on top first, down to the page: for a way that leads to something under them. */
export async function closeWindows() {
  for (let w = closable().at(-1), was: HTMLElement | undefined; w && w !== was; was = w, w = closable().at(-1)) { escape(w); await tick(); }
}

/** `say` shows a short message (the game's toast). */
export function handleBackButton(say: (text: string) => void) {
  if (typeof window === 'undefined') return;
  if (!app.standalone) return inTab();
  if (!isGuard(history.state)) history.pushState(GUARD, '');
  window.addEventListener('popstate', () => {
    if (isGuard(history.state)) return; // forward again onto our own entry: nothing to do
    if (windows().length) {
      history.pushState(GUARD, '');
      const top = closable().at(-1);
      if (top) escape(top);
      return;
    }
    // Nothing open. The first press only says how to leave; we stay on the first entry, so a second press within
    // 2 seconds closes the app the phone's own way. After that, Back is guarded again.
    if (backArmed) return;
    backArmed = true;
    say('Press Back again to close Thornvale.');
    clearTimeout(backTimer);
    backTimer = setTimeout(() => {
      backArmed = false;
      if (!isGuard(history.state)) history.pushState(GUARD, '');
    }, 2000);
  });
}

function inTab() {
  /** How many of our own entries lie under this one in the history. */
  const depth = () => (isGuard(history.state) ? ((history.state as { n?: number }).n ?? 1) : 0);
  let was = depth(), leaving = false, timer: ReturnType<typeof setTimeout> | undefined;
  function match() {
    const open = guarded().length, have = depth();
    if (leaving) return;
    for (let n = have + 1; n <= open; n++) history.pushState({ ...GUARD, n }, '');
    if (have > open) { leaving = true; history.go(open - have); setTimeout(() => (leaving = false), 1500); } else was = Math.max(have, open);
  }
  // Windows come and go in pairs (More, then Pouch): only what is left after a moment counts.
  const soon = (ms: number) => { clearTimeout(timer); timer = setTimeout(match, ms); };
  onWindows(() => soon(guarded().length > depth() ? 30 : 400));
  window.addEventListener('popstate', () => {
    const now = depth(), back = now < was;
    was = now;
    if (leaving) { leaving = false; soon(30); return; }
    if (!back) return;
    const list = guarded(), top = list.at(-1);
    if (top && list.length > now) { if (top.dataset.stays === undefined) escape(top); soon(60); }
    else if (!list.length) history.back();   // an entry left over from before a reload: the press was meant for the page
  });
}

/**
 * v0.26.2: Escape closes the window on top even when the keyboard focus is not inside it. Several windows (monster
 * info, item details...) listen for Escape on themselves only, so Escape did nothing until you clicked into them.
 * The key goes to the top window the way the phone's Back button sends it, unless that window already closed.
 */
export function escapeClosesTopWindow() {
  if (typeof window === 'undefined') return;
  window.addEventListener('keydown', (e) => {
    if (e.key !== 'Escape' || !e.isTrusted || e.defaultPrevented) return;   // prevented: this press closed a window already
    const t = e.target as HTMLElement | null;
    if (t?.closest?.('[role="dialog"], [aria-modal="true"]')) return;
    const top = topWindow();
    if (!top) return;
    setTimeout(() => { if (top.isConnected && topWindow() === top) escape(top); }, 0);
  });
}
