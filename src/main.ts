import { mount } from 'svelte';
import App from './App.svelte';
import './app.css';
import { initLang } from './lib/i18n/index.svelte';

// v0.19.2: the chosen language's words come from the server (cached after the first start).
void initLang().finally(() => mount(App, { target: document.getElementById('app')! }));

if ('serviceWorker' in navigator && import.meta.env.PROD) {
  window.addEventListener('load', () => void navigator.serviceWorker.register('/sw.js'));
}
