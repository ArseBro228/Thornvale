// v0.40.1: which part of the client goes into which file (vite.config.ts). Two things depend on it:
//
//   - how much a first visit downloads: the start page needs only what Gate.svelte imports (`gate`), the game what App.svelte imports;
//     each screen of src/lib/screens.ts is a file of its own;
//   - how much a release downloads again: a file changes only when something in it does, so what changes together stands
//     together, and what hardly ever changes (libraries, drawings) stands apart. (Files that only name a changed file
//     are put together again on the device, see parts.mjs.)
//
// The files form layers: each may import from those above it on this list, never from one below. Otherwise two files would wait for
// each other. `boot` must stay apart from the rest: main.ts loads the game only after the player's language is there,
// because many modules build their labels while they load. scripts/size.mjs checks both.

/** From the bottom up. `main` is the entry. */
export const LAYERS = ['vendor', 'codes', 'phrases', 'words', 'boot', 'pics', 'gate', 'draw', 'types', 'facts', 'state0', 'game', 'state', 'ui', 'map', 'App'];

const LIB = /\/src\/lib\//, RUNES = /\.svelte(\.ts)?$/;
const MAP = /\/(WorldMap|AreaPanel|MapSymbols|SeaMarks|CityWards|SettlementArt|Adventure)\.svelte$/;
const bare = (id) => id.replace(/\?.*$/, '');

/**
 * @param {string[]} ids every module of the build
 * @param {(id: string) => readonly string[]} importsOf what a module imports (not its import() calls)
 * @returns {(id: string) => string | undefined} the file a module goes into; undefined: Rollup decides (a screen by itself)
 */
export function chunkNames(ids, importsOf) {
  const memo = new Map();
  /** Everything a module needs, itself included. */
  const needs = (root) => {
    let all = memo.get(root);
    if (all) return all;
    all = new Set();
    const queue = [root];
    while (queue.length) {
      const x = queue.pop();
      if (all.has(x)) continue;
      all.add(x);
      queue.push(...importsOf(x));
    }
    memo.set(root, all);
    return all;
  };
  const find = (end) => ids.find((x) => x.endsWith(end));
  const none = new Set();
  const main = find('/src/main.ts'), app = find('/src/App.svelte'), page = find('/src/Gate.svelte'), game = find('/src/lib/game.svelte.ts'), types = find('/src/lib/types.ts');
  const boot = main ? needs(main) : none, gate = page ? needs(page) : none, start = new Set([...gate, ...(app ? needs(app) : none)]);
  const some = (set, test) => { for (const x of set) if (test(x)) return true; return false; };

  return (raw) => {
    // The styles of a component go where the component goes.
    const id = ids.includes(bare(raw)) ? bare(raw) : raw;
    // (The tiny page /watch must not load the libraries of the game for this.)
    if (id.includes('modulepreload-polyfill')) return undefined;
    if (id.endsWith('virtual:patchnotes-older')) return 'older-notes';
    if (id.startsWith('\0virtual:pictures/')) return start.has(id) ? 'pics' : undefined;   // scripts/lib/pictures.mjs
    if (/\/node_modules\//.test(id) || id.startsWith('\0')) return boot.has(id) || start.has(id) ? 'vendor' : undefined;
    if (id === main || id.endsWith('/src/lib/screens.ts') || (id.endsWith('.css') && !raw.includes('?'))) return undefined;
    if (id.endsWith('/textcodes.json')) return 'codes';
    if (id.endsWith('/serverphrases.json')) return 'phrases';
    if (/\/(shapesdata|brewsdata)\.ts$/.test(id)) return 'words';
    if (boot.has(id)) return 'boot';
    if (!start.has(id)) return undefined;
    if (gate.has(id)) return 'gate';
    if (id === app) return 'App';
    if (LIB.test(id) && !id.endsWith('/lazy.ts')) {
      const all = needs(id);
      if (!some(all, (x) => x === types || (RUNES.test(x) && LIB.test(x)))) return 'draw';
      if (types && needs(types).has(id)) return 'types';
      if (!all.has(game)) return some(all, (x) => RUNES.test(x) && !boot.has(x)) ? 'state0' : 'facts';
      return needs(game).has(id) ? 'game' : 'state';
    }
    return MAP.test(id) ? 'map' : 'ui';
  };
}
