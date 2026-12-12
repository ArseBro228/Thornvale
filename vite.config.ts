import { defineConfig, type Plugin } from 'vite';
import { svelte } from '@sveltejs/vite-plugin-svelte';
import { i18nVite } from './scripts/i18n-preprocess.js';
import { buildCatalog } from './scripts/i18n-catalog.mjs';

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

// v0.19.2: /i18n-catalog.json lists every interface text and text code, for the admin Localization tab.
function i18nCatalog(): Plugin {
  const root = process.cwd();
  return {
    name: 'thornvale-i18n-catalog',
    generateBundle() {
      this.emitFile({ type: 'asset', fileName: 'i18n-catalog.json', source: JSON.stringify(buildCatalog(root)) });
    },
    configureServer(server) {
      server.middlewares.use('/i18n-catalog.json', (_req, res) => {
        res.setHeader('content-type', 'application/json');
        res.end(JSON.stringify(buildCatalog(root)));
      });
    },
  };
}

export default defineConfig({
  plugins: [i18nVite(), svelte(), versionFile(), i18nCatalog()],
  define: {
    __APP_VERSION__: JSON.stringify(version),
  },
});
