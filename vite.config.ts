import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { defineConfig, type Plugin, type ResolvedConfig } from 'vite';
import { svelte } from '@sveltejs/vite-plugin-svelte';
import { i18nVite } from './scripts/i18n-preprocess.js';
import { buildCatalog } from './scripts/i18n-catalog.mjs';
import { fill, forEveryPage } from './scripts/headers.mjs';

// v0.21.0: read from package.json itself, so `npx vite build` and the dev server know the version too.
const version: string = JSON.parse(readFileSync(new URL('./package.json', import.meta.url), 'utf8')).version;

// v0.15.2: the build writes /version.json, which open tabs read to notice a newer release.
function versionFile(): Plugin {
  return {
    name: 'thornvale-version-file',
    generateBundle() {
      this.emitFile({ type: 'asset', fileName: 'version.json', source: JSON.stringify({ version }) });
    },
  };
}

// v0.25.9: /sw.js is the service worker of this release: pwa/sw.js with the version and the list of every
// fingerprinted file filled in. A new release is a new worker, which downloads the new files ahead (see pwa/sw.js).
function serviceWorker(): Plugin {
  return {
    name: 'thornvale-service-worker',
    apply: 'build',
    generateBundle(_opts, bundle) {
      // Admin screens (admins only), the old Russian guide and painted pictures (.webp, v0.28.1) are fetched when
      // opened, not ahead for everyone.
      const all = Object.keys(bundle).filter((f) => f.startsWith('assets/') && !f.endsWith('.map')).sort();
      const ahead = all.filter((f) => !/^assets\/(Admin|GuideRu|watch)/.test(f) && !f.endsWith('.webp'));
      const list = (fs: string[]) => JSON.stringify(fs.map((f) => `/${f}`));
      const source = readFileSync(new URL('./pwa/sw.js', import.meta.url), 'utf8')
        .replace("'__VERSION__'", JSON.stringify(version))
        .replace('__FILES__', list(ahead))
        .replace('__LATER__', list(all.filter((f) => !ahead.includes(f))));   // v0.39.8: not fetched ahead, but kept once loaded
      this.emitFile({ type: 'asset', fileName: 'sw.js', source });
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

// v0.39.9: writes the content security policy into dist/_headers (see scripts/headers.mjs). `vite preview` sends those headers
// too, with the policy enforced and not only reported, so the browser tests meet it first.
function headers(): Plugin {
  let cfg: ResolvedConfig;
  const file = () => join(resolve(cfg.root, cfg.build.outDir), '_headers');
  return {
    name: 'thornvale-headers',
    configResolved(c) { cfg = c; },
    writeBundle: { order: 'post', handler(_opts, bundle) {
      const pages = Object.values(bundle).flatMap((f) => (f.type === 'asset' && f.fileName.endsWith('.html') ? [String(f.source)] : []));
      writeFileSync(file(), fill(readFileSync(join(cfg.publicDir, '_headers'), 'utf8'), pages, process.env.VITE_SUPABASE_URL ?? cfg.env.VITE_SUPABASE_URL));
    } },
    configurePreviewServer(server) {
      const all = existsSync(file()) ? forEveryPage(readFileSync(file(), 'utf8')) : {};
      server.middlewares.use((_req, res, next) => {
        for (const [k, v] of Object.entries(all)) res.setHeader(k.replace(/-Report-Only$/, ''), v);
        next();
      });
    },
  };
}

export default defineConfig({
  plugins: [i18nVite(), svelte(), versionFile(), i18nCatalog(), serviceWorker(), headers()],
  define: {
    __APP_VERSION__: JSON.stringify(version),
  },
  // v0.30.9: /watch (watch.html) is a second, tiny page that alerts on new players (src/watch).
  build: { rollupOptions: { input: { main: 'index.html', watch: 'watch.html' } } },
});
