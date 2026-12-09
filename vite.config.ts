import { defineConfig } from 'vite';
import { svelte } from '@sveltejs/vite-plugin-svelte';
import { i18nVite } from './scripts/i18n-preprocess.js';

export default defineConfig({
  plugins: [i18nVite(), svelte()],
  define: {
    __APP_VERSION__: JSON.stringify(process.env.npm_package_version ?? '0.0.0'),
  },
});
