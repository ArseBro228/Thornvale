// v0.42.0: what can be read. The colours of words keep a contrast of 4.5:1 (WCAG AA) on every background of the game, and red
// words use the red that was made for words. The names of colours and sizes: src/app.css, docs/DEVELOPMENT.md "How a screen is built".
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';

const root = new URL('../../src/', import.meta.url);
const css = readFileSync(new URL('app.css', root), 'utf8');
const phone = css.slice(css.indexOf('@media (max-width: 860px) {\n  :root'));
type Rgb = [number, number, number];
const hex = (v: string): Rgb => [1, 3, 5].map((i) => parseInt(v.slice(i, i + 2), 16)) as Rgb;
const token = (name: string, from = css) => { const m = new RegExp(`--${name}: (#[0-9a-f]{6});`).exec(from); assert.ok(m, `--${name} is in app.css`); return hex(m[1]); };
const light = (c: Rgb) => c.map((x) => x / 255).map((x) => (x <= 0.04045 ? x / 12.92 : ((x + 0.055) / 1.055) ** 2.4)).reduce((a, x, i) => a + x * [0.2126, 0.7152, 0.0722][i], 0);
const contrast = (a: Rgb, b: Rgb) => { const [hi, lo] = [light(a), light(b)].sort((x, y) => y - x); return (hi + 0.05) / (lo + 0.05); };

test('words can be read on every background', () => {
  const share = Number(/--chosen: color-mix\(in srgb, var\(--accent\) (\d+)%, var\(--panel-2\)\)/.exec(css)?.[1]) / 100;
  assert.ok(share > 0, '--chosen is gold mixed into --panel-2');
  const p2 = token('panel-2'), gold = token('accent');
  const grounds: Record<string, Rgb> = { bg: token('bg'), panel: token('panel'), 'panel-2': p2, chosen: p2.map((x, i) => x + (gold[i] - x) * share) as Rgb };
  const words: Record<string, Rgb> = { text: token('text'), muted: token('muted'), accent: gold, good: token('good'), 'bad-text': token('bad-text'), 'muted on a phone': token('muted', phone) };
  for (const [w, c] of Object.entries(words)) for (const [g, b] of Object.entries(grounds)) assert.ok(contrast(c, b) >= 4.5, `--${w} on --${g}: ${contrast(c, b).toFixed(2)}`);
});

test('red words use --bad-text; --bad is for bars and borders', () => {
  const dir = new URL('components/', root), found: string[] = [];
  for (const f of [...readdirSync(dir).filter((n) => n.endsWith('.svelte')).map((n) => 'components/' + n), 'App.svelte', 'app.css']) {
    readFileSync(new URL(f, root), 'utf8').split('\n').forEach((line, i) => { if (/(?<![\w-])color:\s*(var\(--bad[,)]|#d0644f)/i.test(line)) found.push(`${f}:${i + 1}`); });
  }
  assert.deepEqual(found, []);
});

test('the scale is complete', () => {
  for (const t of ['fs-1', 'fs-2', 'fs-3', 'fs-4', 'fs-5', 'fs-6', 'fs-7', 's-1', 's-2', 's-3', 's-4', 's-5', 'r-1', 'r-2', 'r-3', 'h-1', 'h-2', 'h-3', 'h-4',
    'z-dock', 'z-card', 'z-place', 'z-fight', 'z-win', 'z-over', 'z-call', 'z-gate', 'z-toast']) assert.match(css, new RegExp(`--${t}: `), t);
});
