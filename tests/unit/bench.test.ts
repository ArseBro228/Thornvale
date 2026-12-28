// v0.43.0: the workbenches: words on the coloured tiles can be read, a choice leads to the next one, what can be made stands first, and a pot says what stands in its way.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { moduleOf } from './module.ts';
import { stepAfter, type BenchStep } from '../../src/lib/benchsteps.ts';
import { splitRecipes } from '../../src/lib/recipelist.ts';
import { fitsMethod, lacking, potTrouble } from '../../src/lib/pot.ts';

const src = (f: string) => readFileSync(new URL(`../../src/${f}`, import.meta.url), 'utf8');
type Rgb = [number, number, number];
const hex = (v: string): Rgb => [1, 3, 5].map((i) => parseInt(v.slice(i, i + 2), 16)) as Rgb;
/** color-mix(in srgb, a share%, b) */
const mix = (a: Rgb, share: number, b: Rgb) => a.map((x, i) => (x * share + b[i] * (100 - share)) / 100) as Rgb;
const light = (c: Rgb) => c.map((x) => x / 255).map((x) => (x <= 0.04045 ? x / 12.92 : ((x + 0.055) / 1.055) ** 2.4)).reduce((a, x, i) => a + x * [0.2126, 0.7152, 0.0722][i], 0);
const contrast = (a: Rgb, b: Rgb) => { const [hi, lo] = [light(a), light(b)].sort((x, y) => y - x); return (hi + 0.05) / (lo + 0.05); };

test('every word on a tile of any material can be read, chosen or not', async () => {
  const { colors } = await moduleOf(`
    import { matColor } from './temper'; import { HEARTS } from './hearts';
    export const colors = [...['ingot', 'plank', 'leather', 'cloth', 'cutgem'].flatMap((f) => Array.from({ length: 18 }, (_, i) => matColor(f, i + 1))), ...HEARTS.map((h) => h.color)];
  `, /\/(temper|hearts|types|artkit)\.ts$/, { trObj: (x: unknown) => x, __t: (x: unknown) => x });
  assert.ok(colors.length > 90 && colors.every((c: string) => /^#[0-9a-f]{6}$/i.test(c)), 'the colours of 18 tiers of five materials, and of the hearts');
  const app = src('app.css'), phone = app.slice(app.indexOf('@media (max-width: 860px) {\n  :root')), css = src('components/Swatches.svelte');
  const token = (name: string, from = app) => hex(new RegExp(`--${name}: (#[0-9a-f]{6});`).exec(from)![1]);
  const share = (re: RegExp) => { const m = re.exec(css); assert.ok(m, String(re)); return Number(m[1]); };
  const grounds = [share(/\n    background: color-mix\(in srgb, var\(--c\) (\d+)%, var\(--panel-2\)\)/), share(/button\.on \{ background: color-mix\(in srgb, var\(--c\) (\d+)%, var\(--panel-2\)\)/)];
  const quiet = share(/--quiet: color-mix\(in srgb, var\(--muted\) (\d+)%, var\(--text\)\)/), ok = share(/--ok: color-mix\(in srgb, var\(--good\) (\d+)%, #fff\)/), no = share(/--no: color-mix\(in srgb, var\(--bad-text\) (\d+)%, #fff\)/);
  const white: Rgb = [255, 255, 255], words: Record<string, Rgb> = { text: token('text'), quiet: mix(token('muted'), quiet, token('text')), 'quiet on a phone': mix(token('muted', phone), quiet, token('text')), ok: mix(token('good'), ok, white), no: mix(token('bad-text'), no, white) };
  for (const c of colors) for (const g of grounds) for (const [w, v] of Object.entries(words)) {
    const x = contrast(v, mix(hex(c), g, token('panel-2')));
    assert.ok(x >= 4.5, `${w} on ${g}% of ${c}: ${x.toFixed(2)}`);
  }
});

const step = (id: string, done = false, quiet = false): BenchStep => ({ id, label: id, value: '', done, quiet });

test('the first time through a bench a choice leads to the next one nobody has made', () => {
  assert.equal(stepAfter([step('piece'), step('shape'), step('body')], 'piece', false), 'shape');
  assert.equal(stepAfter([step('piece'), step('shape', true), step('body')], 'piece', false), 'body', 'what was chosen before is passed over');
  assert.equal(stepAfter([step('piece', true), step('body', true), step('heart'), step('details', false, true)], 'heart', false), 'heart', 'nothing leads to what is only to read');
});

test('a choice that was made before stays open: whoever changes it wants to compare', () => {
  assert.equal(stepAfter([step('piece', true), step('body', true), step('temper')], 'body', true), 'body');
});

test('recipes: what can be made now comes first, the highest tier on top; the rest in the order of a book', () => {
  const r = (id: string, kind: number, tier: number) => ({ id, kind, tier, sort: tier });
  const list = [r('copper', 0, 1), r('iron', 0, 2), r('oak', 1, 2), r('pine', 1, 1), r('steel', 0, 3)];
  const can: Record<string, number> = { copper: 12, oak: 1, iron: 3 };
  const s = splitRecipes(list, (x) => can[x.id] ?? 0, (x) => x.kind);
  assert.deepEqual(s.now.map((x) => [x.r.id, x.n]), [['iron', 3], ['oak', 1], ['copper', 12]]);
  assert.deepEqual(s.missing.map((x) => x.r.id), ['steel', 'pine']);
  // making some of them changes the numbers, not the places
  assert.deepEqual(splitRecipes(list, (x) => ({ copper: 11, oak: 1, iron: 1 } as Record<string, number>)[x.id] ?? 0, (x) => x.kind).now.map((x) => x.r.id), ['iron', 'oak', 'copper']);
});

test('a pot says the first thing that stands in its way', () => {
  const ready = { cooking: false, busy: false, kinds: 3, refused: false, short: false };
  assert.equal(potTrouble(ready), null);
  assert.equal(potTrouble({ ...ready, kinds: 0 }), 'empty');
  assert.equal(potTrouble({ ...ready, kinds: 1 }), 'one');
  assert.equal(potTrouble({ ...ready, refused: true, short: true }), 'server');
  assert.equal(potTrouble({ ...ready, short: true }), 'short');
  assert.equal(potTrouble({ ...ready, busy: true, kinds: 0 }), 'busy');
  assert.equal(potTrouble({ ...ready, cooking: true, busy: true }), 'cooking');
});

test('what is missing for several pots is counted, and what a method needs is known', () => {
  assert.deepEqual(lacking({ barley: 2, salt: 1 }, { barley: 9, salt: 5 }, 5), [['barley', 1]]);
  assert.deepEqual(lacking({ barley: 2, salt: 1 }, { barley: 2 }, 1), [['salt', 1]]);
  assert.ok(!fitsMethod('stew', ['veg', 'grain']) && fitsMethod('stew', ['veg', 'water']) && fitsMethod('roast', ['veg']));
});
