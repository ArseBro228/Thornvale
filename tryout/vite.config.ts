// The try-out page of the big skill tree: the game's own tree screen on top of a small stand-in for the server (hero.svelte.ts).
// Only for previews: package.json builds it after the game, into /tree/ of the site. It goes before the tree is released.
import { createHash } from 'node:crypto';
import { readdirSync, readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { defineConfig, type Plugin } from 'vite';
import { svelte } from '@sveltejs/vite-plugin-svelte';
const at = (p: string) => fileURLToPath(new URL(p, import.meta.url));
/** Whatever asks for the game's state gets the stand-in. */
const standIn: Plugin = { name: 'stand-in', enforce: 'pre', resolveId: (id) => (/(^|\/)game\.svelte(\.ts)?$/.test(id) ? at('./hero.svelte.ts') : id.startsWith('/src/') ? at(`..${id}`) : null) };
/** The paintings behind the trees lie on the same site already (scripts/lib/pictures.mjs): only their addresses are needed. */
const paintings: Plugin = {
  name: 'paintings', resolveId: (id) => (id.startsWith('virtual:pictures/') ? `\0${id}` : null),
  load(id) {
    if (!id.startsWith('\0virtual:pictures/')) return null;
    const dir = at('../src/assets/art/'), url = (f: string) => `/assets/${f.slice(0, -5)}-${createHash('sha256').update(readFileSync(dir + f)).digest('base64url').slice(0, 8)}.webp`;
    return `export default ${JSON.stringify(id.endsWith('/art') ? Object.fromEntries(readdirSync(dir).filter((f) => /^tree-.*\.webp$/.test(f)).map((f) => [f.slice(0, -5), url(f)])) : {})}`;
  },
};
export default defineConfig({
  root: at('.'), base: '/tree/',
  plugins: [standIn, paintings, svelte({ configFile: at('../svelte.config.js') })],
  build: { outDir: at('../dist/tree'), emptyOutDir: true, target: 'es2022' },
});
