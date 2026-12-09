import { vitePreprocess } from '@sveltejs/vite-plugin-svelte';
import { i18nPreprocess } from './scripts/i18n-preprocess.js';
export default { preprocess: [i18nPreprocess(), vitePreprocess()] };
