import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { defineConfig, type Plugin, type ResolvedConfig } from 'vite';
import { svelte } from '@sveltejs/vite-plugin-svelte';
import { i18nVite } from './scripts/i18n-preprocess.js';
import { buildCatalog } from './scripts/i18n-catalog.mjs';
import { fill, forEveryPage } from './scripts/headers.mjs';
import { chunkNames } from './scripts/lib/chunks.mjs';
import { partsOf } from './scripts/lib/parts.mjs';
import { patchNotes } from './scripts/lib/patchnotes.mjs';
import { pictures } from './scripts/lib/pictures.mjs';
import { fillShelf } from './scripts/lib/shelf.mjs';
import { pieceOf } from './scripts/lib/wordcut.mjs';
import { createClient } from '@supabase/supabase-js';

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

// v0.40.1: the start page carries what differs from release to release, so that the files need not:
// - the version (<html data-version>): written into the code it gave every file another content with each release;
// - what the start page (Gate.svelte) and the game (App.svelte) are made of, so the browser fetches all of it at once instead of finding
//   one file after the other. The repair script in index.html reads its list of files from there, too.
function startPage(): Plugin {
  return {
    name: 'thornvale-start-page',
    transformIndexHtml: {
      order: 'post',
      handler(html, { bundle, filename }) {
        if (!filename.endsWith('index.html')) return;
        const out = html.replace('<html ', `<html data-version="${version}" `);
        if (!bundle) return out;
        const chunks = Object.values(bundle).filter((c) => c.type === 'chunk');
        /** Scripts and styles that these components cannot start without, each file once. */
        const seen = new Set<string>();
        const filesOf = (...names: string[]) => {
          const scripts: string[] = [], styles: string[] = [];
          const add = (f: string) => {
            const c = bundle[f];
            if (seen.has(f) || c?.type !== 'chunk') return;
            seen.add(f);
            scripts.push(f);
            c.viteMetadata?.importedCss.forEach((x) => { if (!seen.has(x)) { seen.add(x); styles.push(x); } });
            c.imports.forEach(add);
          };
          for (const n of names) chunks.filter((c) => Object.keys(c.modules).some((m) => m.endsWith(`/src/${n}.svelte`))).forEach((c) => add(c.fileName));
          return { scripts, styles };
        };
        // The start page's own files stand in the page. v0.42.0: the game's stand in the script of index.html, which fetches them at once only
        // where somebody is logged in; what a new hero sees next comes behind them.
        const gate = filesOf('Gate'), game = filesOf('App'), soon = filesOf('components/CreateHero', 'components/RacePicker', 'components/StoryScene');
        const link = (rest: string, f: string) => (out.includes(`/${f}"`) ? [] : [{ tag: 'link', injectTo: 'head' as const, attrs: { ...(rest === 'modulepreload' ? { rel: rest } : { rel: 'preload', as: rest }), crossorigin: true, href: `/${f}` } }]);
        const names = (x: { scripts: string[]; styles: string[] }) => JSON.stringify([...x.scripts, ...x.styles].filter((f) => !out.includes(`/${f}"`)).map((f) => `/${f}`));
        for (const mark of ["['__GAME__']", "['__SOON__']"]) if (!out.includes(mark)) this.error(`index.html has lost its mark ${mark}`);
        return { html: out.replace("['__GAME__']", names(game)).replace("['__SOON__']", names(soon)), tags: [...gate.scripts.flatMap((f) => link('modulepreload', f)), ...gate.styles.flatMap((f) => link('style', f))] };
      },
    },
  };
}

// v0.25.9: /sw.js is the service worker of this release: pwa/sw.js with the version and the list of every
// fingerprinted file filled in. A new release is a new worker, which downloads the new files ahead (see pwa/sw.js).
function serviceWorker(): Plugin {
  return {
    name: 'thornvale-service-worker',
    apply: 'build',
    generateBundle: { order: 'post', handler(_opts, bundle) {   // after Vite wrote the last names into the scripts
      // Admin screens (admins only), the old Russian guide, the older patch notes, painted pictures (.webp, v0.28.1) and voices (.mp3) are
      // fetched when opened, not ahead for everyone.
      const all = Object.keys(bundle).filter((f) => f.startsWith('assets/') && !f.endsWith('.map')).sort();
      const ahead = all.filter((f) => !/^assets\/(Admin|lab\.|GuideRu|older-notes|RiversNight|oldworld|watch)/.test(f) && !/\.(webp|mp3)$/.test(f));
      const list = (fs: string[]) => JSON.stringify(fs.map((f) => `/${f}`));
      const source = readFileSync(new URL('./pwa/sw.js', import.meta.url), 'utf8')
        .replace("'__VERSION__'", JSON.stringify(version))
        .replace('__FILES__', list(ahead))
        .replace('__LATER__', list(all.filter((f) => !ahead.includes(f))));   // v0.39.8: not fetched ahead, but kept once loaded
      this.emitFile({ type: 'asset', fileName: 'sw.js', source });
      const texts = Object.fromEntries(all.map((f) => { const c = bundle[f]; return [f.slice(7), c.type === 'chunk' ? c.code : null]; }));
      this.emitFile({ type: 'asset', fileName: 'parts.json', source: JSON.stringify(partsOf(version, texts)) });
    } },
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

// v0.41.6: /shelf.json and /shelf/*: the world's data and the dictionaries as files of the site, so that they do not have to come from the
// game's server (src/lib/shelf.ts, scripts/lib/shelf.mjs). Only in the builds of the two sites that have players (Cloudflare Pages
// names the branch), or with SHELF=1. Every other build reads nothing and works without.
const PLAYED: Record<string, string> = { release: 'https://thornvale.pages.dev', test: 'https://test.thornvale.pages.dev' };
function theShelf(): Plugin {
  let cfg: ResolvedConfig;
  return {
    name: 'thornvale-shelf',
    apply: 'build',
    configResolved(c) { cfg = c; },
    async generateBundle() {
      const from = process.env.SHELF_FROM ?? PLAYED[process.env.CF_PAGES_BRANCH ?? ''];
      if (process.env.SHELF !== '1' && !from) return;
      const server = process.env.VITE_SUPABASE_URL ?? cfg.env.VITE_SUPABASE_URL, key = process.env.VITE_SUPABASE_ANON_KEY ?? cfg.env.VITE_SUPABASE_ANON_KEY;
      if (!server || !key) return;
      const log = (s: string) => cfg.logger.info(`shelf: ${s}`), t0 = Date.now();
      try {
        const got = await fillShelf({ db: createClient(server, key, { auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false } }), server, from, log, pieceOf: pieceOf(process.cwd()) });
        if (!got) return;
        for (const f of got.files) this.emitFile({ type: 'asset', ...f });
        this.emitFile({ type: 'asset', fileName: 'shelf.json', source: JSON.stringify(got.index) });
        log(`${got.files.length} files (${got.taken} already on the site), ${(got.files.reduce((a, f) => a + f.source.length, 0) / 1e6).toFixed(1)} million letters, in ${((Date.now() - t0) / 1000).toFixed(1)} s`);
      } catch (e) {
        log(`left empty (${String(e)})`);
      }
    },
  };
}

export default defineConfig({
  plugins: [i18nVite(), svelte(), patchNotes(fileURLToPath(new URL('./src/lib/patchnotes.ts', import.meta.url))), pictures(fileURLToPath(new URL('.', import.meta.url))), versionFile(), i18nCatalog(), startPage(), serviceWorker(), headers(), theShelf()],
  define: {
    // v0.40.1: read from the start page (startPage above), in dev and in the build.
    __APP_VERSION__: 'document.documentElement.dataset.version',
  },
  // v0.30.9: /watch (watch.html) is a second, tiny page that alerts on new players (src/watch).
  build: {
    // v0.40.1: small pictures were written into the scripts as text (173 kB); as files they are fetched when they are shown.
    assetsInlineLimit: (file) => (file.endsWith('.webp') ? false : undefined),
    // Several files stand above 500 kB of text before compression no more; the check that counts is `npm run size`.
    chunkSizeWarningLimit: 700,
    rollupOptions: {
      input: { main: 'index.html', watch: 'watch.html' },
      output: {
        onlyExplicitManualChunks: true,
        // What a file gives to others keeps its name: with letters by turns, one new export renamed those after it in every file.
        minifyInternalExports: false,
        manualChunks: chunks(),
      },
    },
  },
});

/** Which file a module goes into (scripts/lib/chunks.mjs). Rollup asks when it knows them all. */
function chunks() {
  let of: ((id: string) => string | undefined) | null = null;
  return (id: string, { getModuleIds, getModuleInfo }: { getModuleIds: () => IterableIterator<string>; getModuleInfo: (id: string) => { importedIds: readonly string[] } | null }) =>
    (of ??= chunkNames([...getModuleIds()], (x) => getModuleInfo(x)?.importedIds ?? []))(id);
}
