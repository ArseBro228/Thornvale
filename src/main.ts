import './app.css';
import { initLang } from './lib/i18n/index.svelte';
// v0.25.9: first, so the browser's one early install offer is not missed (see pwa.svelte.ts).
import { startServiceWorker } from './lib/pwa.svelte';
// v0.26.4: the world map's shapes kept on the device are read while the rest loads (see geocache.ts).
import { preloadGeo } from './lib/geocache';

void preloadGeo();

// v0.19.2: the chosen language's words come from the server (cached after the first start).
// v0.19.3: the game's modules are loaded only after that, because many of them build their labels once, as they
// load (city districts, NPCs, chat channels...): loaded earlier, those labels would stay in English.
void initLang().finally(async () => {
  const [{ mount }, { default: App }] = await Promise.all([import('svelte'), import('./App.svelte')]);
  document.getElementById('app')!.textContent = '';
  mount(App, { target: document.getElementById('app')! });
  // v0.39.1: the game is there, so the repair in index.html may start counting afresh next time.
  setTimeout(() => { try { sessionStorage.removeItem('tv-mend'); } catch { /* no storage */ } }, 10_000);
});

startServiceWorker();
