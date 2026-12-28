// v0.43.0: the addresses of the painted pictures, by name: virtual:pictures/art and virtual:pictures/stage (the folders of src/assets).
// The game has to know which pictures there are, and import.meta.glob writes every name three times into the scripts: 561 pictures were
// 15 kB of the first load. The build writes them here as one text ("mob-bat-leCVHZjI mob-bear-g_tEPmNg …"), which is half of that.
import { createHash } from 'node:crypto';
import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';

const FOLDER = /^virtual:pictures\/(art|stage)$/;
/** The painting of the start page is imported by itself (src/components/Backdrop.svelte), so nobody looks for it in the list. */
const APART = ['login'];

/** @param {string} root the folder with src/ @returns {import('vite').Plugin} */
export function pictures(root) {
  let build = false;
  return {
    name: 'thornvale-pictures',
    configResolved(c) { build = c.command === 'build'; },
    resolveId: (id) => (FOLDER.test(id) ? `\0${id}` : undefined),
    load(id) {
      const folder = id[0] === '\0' ? FOLDER.exec(id.slice(1))?.[1] : undefined;
      if (!folder) return undefined;
      // While you work on it, Vite finds the files, new ones too.
      if (!build) return `const files = import.meta.glob('/src/assets/${folder}/*.webp', { eager: true, query: '?url', import: 'default' });
        export default Object.fromEntries(Object.entries(files).map(([f, url]) => [f.slice(f.lastIndexOf('/') + 1, -5), url]));`;
      const dir = join(root, 'src/assets', folder);
      const names = readdirSync(dir).filter((f) => f.endsWith('.webp')).map((f) => f.slice(0, -5)).filter((n) => !APART.includes(n)).sort();
      const files = names.map((n) => {
        const source = readFileSync(join(dir, `${n}.webp`)), file = `${n}-${createHash('sha256').update(source).digest('base64url').slice(0, 8)}`;
        this.emitFile({ type: 'asset', fileName: `assets/${file}.webp`, source });
        return file;
      });
      return `export default Object.fromEntries(${JSON.stringify(files.join(' '))}.split(' ').map((f) => [f.slice(0, -9), \`/assets/\${f}.webp\`]));`;
    },
  };
}
