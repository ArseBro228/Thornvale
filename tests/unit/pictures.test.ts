import assert from 'node:assert/strict';
import { mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { registerHooks } from 'node:module';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';
// @ts-expect-error a plain script without types
import { pictures } from '../../scripts/lib/pictures.mjs';

const ROOT = fileURLToPath(new URL('../../', import.meta.url));
const read = (f: string) => readFileSync(join(ROOT, f), 'utf8');
type File = { fileName: string; source: Uint8Array };
/** What the build makes of a folder: the module the game imports, and the files that go with it. */
function built(folder: 'art' | 'stage', root = ROOT): { code: string; files: File[] } {
  const files: File[] = [], plugin = pictures(root);
  plugin.configResolved({ command: 'build' });
  return { code: plugin.load.call({ emitFile: (f: File) => files.push(f) }, plugin.resolveId(`virtual:pictures/${folder}`)), files };
}
const data = (code: string) => `data:text/javascript,${encodeURIComponent(code)}`;
const list = async (code: string): Promise<Record<string, string>> => (await import(data(code))).default;

// The modules of the game leave out the ending of a file, and art.ts asks the build for the list and the dictionary for the English name.
const STUBS: Record<string, string> = {   // stage.ts: a figure is asked for by its own name here
  './areas': 'export const mobCut = (n, has) => (has(n) ? n : null);', './dollart': 'export const figureArt = () => "", figureBox = () => "0 0 1 1";', './gearart.svelte': 'export const artHere = () => true;',
};
registerHooks({
  resolve(what, from, next) {
    if (what === 'virtual:pictures/art') return { url: data(built('art').code), shortCircuit: true };
    if (what === 'virtual:pictures/stage') return { url: data(built('stage').code), shortCircuit: true };
    if (what === './i18n/index.svelte') return { url: data('export const englishOf = (s) => s;'), shortCircuit: true };
    if (STUBS[what]) return { url: data(STUBS[what]), shortCircuit: true };
    return next(what.startsWith('./') && !/\.\w+$/.test(what) ? `${what}.ts` : what, from);
  },
});
const { artUrl, heroArt, petArt } = await import('../../src/lib/art.ts');
const { beast } = await import('../../src/lib/stage.ts');

test('every painting is in the list once, under its own name, and its file is published', async () => {
  for (const folder of ['art', 'stage'] as const) {
    const { code, files } = built(folder), got = await list(code);
    // the start page brings its own painting along (Backdrop.svelte), so that it does not have to know all the others
    const names = readdirSync(join(ROOT, 'src/assets', folder)).map((f) => f.replace('.webp', '')).filter((n) => n !== 'login').sort();
    assert.deepEqual(Object.keys(got).sort(), names);
    assert.deepEqual(Object.values(got).sort(), files.map((f) => `/${f.fileName}`).sort());
    for (const n of [names[0], names.at(-1)!]) assert.deepEqual(files.find((f) => `/${f.fileName}` === got[n])?.source, readFileSync(join(ROOT, `src/assets/${folder}/${n}.webp`)));
  }
  assert.match(read('src/components/Backdrop.svelte'), /import \w+ from '\.\.\/assets\/art\/login\.webp'/);
});

test('a picture that is painted again gets a new address, the others keep theirs', async (t) => {
  const root = mkdtempSync(join(tmpdir(), 'pictures-')), at = (n: string) => join(root, 'src/assets/art', `${n}.webp`);
  t.after(() => rmSync(root, { recursive: true, force: true }));
  mkdirSync(join(root, 'src/assets/art'), { recursive: true });
  // names with a dash at the end of their address would be cut at the wrong place, so there are many of them
  for (let i = 0; i < 300; i++) writeFileSync(at(`mob-a${i}`), `painting ${i}`);
  const before = await list(built('art', root).code);
  writeFileSync(at('mob-a7'), 'painted again');
  const after = await list(built('art', root).code);
  assert.equal(Object.keys(before).length, 300);
  assert.deepEqual(Object.keys(after).filter((n) => after[n] !== before[n]), ['mob-a7']);
});

test('what hides the face: every closed helmet and hood of the mannequin, the masks, and what goes over the eyes', () => {
  const src = read('src/lib/dollart.ts'), from = src.indexOf('const HEAD:'), table = src.slice(from, src.indexOf('\n};', from));
  const worn = [...table.matchAll(/(\w+): \{ at: \[[^\]]*\](, open: true)?(, hat: true)?/g)];
  assert.ok(worn.length > 15);
  const hides = [...read('src/lib/gearlook.ts').match(/const OVER_FACE = \[([^\]]*)/)![1].matchAll(/'(\w+)'/g)].map((m) => m[1]);
  const closed = worn.filter(([, , open, hat]) => !open && !hat).map(([, key]) => key);
  assert.deepEqual(hides.sort(), [...closed, 'band', 'mask'].sort());
});

const shown = (url: string | null) => url && url.slice('/assets/'.length, -'-12345678.webp'.length);

test('a hero has the face of race, class and look, and none while something covers it', () => {
  assert.equal(shown(heroArt('pell', 'marshal', 'f')), 'hero-pell-marshal-f');
  assert.equal(shown(heroArt('pell', 'marshal', 'f', true)), 'hero-any-marshal');
  assert.equal(shown(heroArt('pell', 'marshal', null)), 'hero-any-marshal');
  // the first classes were painted without the covered one: they keep their face
  assert.equal(shown(heroArt('hrim', 'warden', 'm', true)), 'hero-hrim-warden-m');
  assert.equal(heroArt(null, 'warden', 'm'), null);
});

test('who fights beside you has a picture: a hired companion its own, the wolf and the thornling theirs, a machine its sign', () => {
  assert.equal(petArt({ id: 'hired', merc: 'unlucky_cat' }), 'companion-unlucky_cat');
  assert.equal(petArt({ id: 'wolf' }), 'mob-wolf');
  assert.equal(petArt({ id: 'thornling', merc: null }), 'mob-thornling');
  assert.equal(petArt({ id: 'turret' }), '');
  for (const p of [{ merc: 'unlucky_cat' }, { id: 'wolf' }, { id: 'thornling' }]) assert.ok(artUrl(petArt(p)));
});

test('the sizes of the figures name figures that are there', () => {
  const src = read('src/lib/stage.ts'), there = new Set(readdirSync(join(ROOT, 'src/assets/stage')).map((f) => f.replace('.webp', '')));
  const from = src.indexOf('const TALL:'), tall = src.slice(from, src.indexOf('\n};', from)).replace(/\/\/.*/g, '');
  const named = [...tall.matchAll(/(?:'([\w-]+)'|(\w+)): [\d.]+/g)].map((m) => m[1] ?? m[2]);
  for (const set of ['FLIES', 'TURN']) named.push(...[...src.match(new RegExp(`const ${set} = new Set\\(\\[([^\\]]*)`))![1].matchAll(/'([\w-]+)'/g)].map((m) => m[1]));
  assert.ok(named.length > 100);
  assert.deepEqual(named.filter((n) => !there.has(n)), []);
});

test('the head of the tallest monster stays in the picture', () => {
  const css = read('src/components/BattleStage.svelte'), num = (re: RegExp) => Number(re.exec(css)![1]);
  const floor = num(/\.fig \{ position: absolute; bottom: ([\d.]+)%/), one = num(/var\(--tall, 0\.9\) \* ([\d.]+)\)/) * 100, hover = num(/@keyframes hover \{ 50% \{ translate: 0 -([\d.]+)%/) / 100;
  for (const f of readdirSync(join(ROOT, 'src/assets/stage')).map((x) => x.replace('.webp', '')).filter((x) => !x.startsWith('sea-')))
    for (const [size, boss] of [[null, false], ['large', false], ['huge', false], [null, true]] as const) {
      const b = beast(f, size, boss)!;
      const top = floor + b.tall * one * (b.flies ? 1 + hover : 1);
      assert.ok(top <= 100, `${f} ${size ?? ''} ${boss ? 'as a ruler' : ''}: ${top.toFixed(1)}%`);
      assert.ok(b.tall > 0.4, f);
    }
});
