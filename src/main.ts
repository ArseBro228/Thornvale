import './app.css';
import { mount, unmount, type Component } from 'svelte';
// v0.39.8: first of all, so a crash while the rest loads is told too.
import { report, watchErrors } from './lib/report';
import { initLang } from './lib/i18n/index.svelte';
import { configured, emailLink, kept, otherLink } from './lib/supabase';
// v0.25.9: first, so the browser's one early install offer is not missed (see pwa.svelte.ts).
import { startServiceWorker } from './lib/pwa.svelte';
// v0.26.4: the world map's shapes kept on the device are read while the rest loads (see geocache.ts).
import { preloadGeo } from './lib/geocache';
// v0.40.1: the screens that are files of their own (only the list: each is fetched when it is opened).
import { screens } from './lib/screenlist';
import { SCREENS } from './lib/screens';

watchErrors();
screens.list = SCREENS;
void preloadGeo();

const el = document.getElementById('app')!;
const page = window as { tvFiles?: (soon?: boolean) => void; tvMend?: () => void; tvSorry?: () => void };   // index.html
let off: (() => unknown) | null = null;
function show(what: Component<any>, props: Record<string, unknown> = {}) {
  void off?.();
  el.textContent = '';
  const at = mount(what, { target: el, props });
  off = () => unmount(at);
  el.dataset.up = '1';   // from here on a missing file is the business of LazyHost, not of the repair in index.html
}

async function game() {
  show((await import('./App.svelte')).default);
  // v0.39.1: the game is there, so the repair in index.html may start counting afresh next time.
  setTimeout(() => { try { sessionStorage.removeItem('tv-mend'); } catch { /* no storage */ } }, 10_000);
}

/** v0.42.0: whoever has no login on this device sees the start page first, and needs a quarter of the files for it. The others come behind it. */
async function gate() {
  show((await import('./Gate.svelte')).default, { enter: () => void game().catch((e) => {
    // The start page stood open while a new release came out, or the line is gone: as with a start that fails. (The login is on the device by now.)
    report('start', e);
    void off?.();
    off = null;
    el.textContent = '';
    delete el.dataset.up;
    (page.tvMend ?? page.tvSorry)?.();
  }) });
  page.tvFiles?.(true);
}
/** A login, or a link from a letter: the game has to deal with it. */
const known = !configured || !!kept() || !!otherLink || !!emailLink.type || !!emailLink.errorCode || emailLink.half;

// v0.19.2: the chosen language's words come from the server (cached after the first start).
// v0.19.3: the game's modules are loaded only after that, because many of them build their labels once, as they
// load (city districts, NPCs, chat channels...): loaded earlier, those labels would stay in English.
void initLang().finally(known ? game : gate).catch((e) => {
  report('start', e);
  page.tvSorry?.();   // "The game did not load" with a button, instead of a blank page
});

// v0.39.8: the hero on the screen starts it sooner (App.svelte).
setTimeout(startServiceWorker, 20_000);
