// v0.42.0: which texts of a dictionary the game needs when. The build cuts every dictionary by this and lays the pieces on the shelf (shelf.mjs);
// the game takes them one after the other (src/lib/i18n/words.ts, PIECES). The Ukrainian one weighs 1.8 MB on the way: the start page can do with
// 10 kB of it, and the screens with a tenth.
//
//   start    what the start page says (src/Gate.svelte and what it imports): these few lie in the shelf's index itself
//   ui       every other text of the interface: the game's files read many of them while they start
//   names    what the server says: names and descriptions of the game's data, its sentences and lines by code. Its answers wait for them
//   books    long texts behind a window of their own: the Guide, What's new, the admin panel, and whatever this version of the game does not know
import { existsSync, readFileSync } from 'node:fs';
import { join, posix } from 'node:path';
import { codeCatalog, serverCatalog, uiFiles } from '../i18n-catalog.mjs';

const BOOK = /\/(Admin\w*|Guide(Ru)?|WhatsNew)\.svelte$|\/(patchnotes|labcommands|guidedata\.svelte)\.ts$/;

/** The files `from` cannot start without: its plain imports, all the way down. */
export function neededBy(root, from) {
  const seen = new Set(), queue = [from];
  while (queue.length) {
    const f = queue.pop();
    if (seen.has(f)) continue;
    seen.add(f);
    for (const m of readFileSync(join(root, f), 'utf8').matchAll(/^\s*(?:import|export) (?!type\b)(?:[^;'"]*from )?'(\.[^']+)'/gm)) {
      const at = posix.join(posix.dirname(f), m[1]), hit = [at, `${at}.ts`].find((x) => /\.(ts|svelte)$/.test(x) && existsSync(join(root, x)));
      if (hit) queue.push(hit);
    }
  }
  return seen;
}

/** Tells for every interface text which piece it belongs to. */
export function pieceOf(root) {
  const files = uiFiles(root), gate = neededBy(root, 'src/Gate.svelte');
  const server = new Set([...serverCatalog(root).map((x) => x[0]), ...codeCatalog(root).map((x) => x[2])]);
  return (key) => {
    const at = [...(files.get(key) ?? [])];
    if (at.some((f) => gate.has(f))) return 'start';
    return at.some((f) => !BOOK.test(f)) ? 'ui' : server.has(key) ? 'names' : 'books';
  };
}
