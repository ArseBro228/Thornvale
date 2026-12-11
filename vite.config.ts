import { defineConfig, type Plugin } from 'vite';
import { svelte } from '@sveltejs/vite-plugin-svelte';
import { i18nVite } from './scripts/i18n-preprocess.js';

const version = process.env.npm_package_version ?? '0.0.0';

// v0.15.2: the build writes /version.json, which open tabs read to notice a newer release.
function versionFile(): Plugin {
  return {
    name: 'thornvale-version-file',
    generateBundle() {
      this.emitFile({ type: 'asset', fileName: 'version.json', source: JSON.stringify({ version }) });
    },
  };
}

export default defineConfig({
  plugins: [i18nVite(), svelte(), versionFile()],
  define: {
    __APP_VERSION__: JSON.stringify(version),
  },
});
