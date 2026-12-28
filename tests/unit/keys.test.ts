// v0.42.0: a row of tabs by keyboard, the switch for single letters as shortcuts, and words on a colour somebody chose.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { tabAt } from '../../src/lib/tabkeys.ts';
import { inkOn } from '../../src/lib/ink.ts';
import { moduleOf } from './module.ts';

const dir = new URL('../../src/components/', import.meta.url);
const files = [...readdirSync(dir).filter((f) => f.endsWith('.svelte')).map((f) => [f, readFileSync(new URL(f, dir), 'utf8')]), ['App.svelte', readFileSync(new URL('../App.svelte', dir), 'utf8')]];

test('the arrows walk round a row of tabs, Home and End go to its ends, and any other key is not for it', () => {
  assert.deepEqual([tabAt('ArrowRight', 0, 3), tabAt('ArrowRight', 2, 3), tabAt('ArrowLeft', 0, 3), tabAt('ArrowLeft', 2, 3)], [1, 0, 2, 1]);
  assert.deepEqual([tabAt('Home', 2, 3), tabAt('End', 0, 3), tabAt('ArrowRight', 0, 1)], [0, 2, 0]);
  assert.deepEqual([tabAt('ArrowDown', 0, 3), tabAt('a', 0, 3), tabAt('End', 0, 0)], [null, null, null]);
});

test('every row of tabs listens to these keys and has a name', () => {
  const bad: string[] = [];
  for (const [f, src] of files) for (const m of src.matchAll(/<\w+[^<]*role="tablist"[^\n]*/g)) if (!/<(HScroll|Tabs)\b/.test(m[0]) && !(/use:tabKeys/.test(m[0]) && /aria-label=/.test(m[0]))) bad.push(`${f}: ${m[0].slice(0, 80)}`);
  assert.deepEqual(bad, []);
});

test('a single letter is a shortcut only while Settings allow it, nobody types and no other key is held', async () => {
  const { shortcut, prefs } = await moduleOf(`export { shortcut } from './shortcuts'; export { prefs } from './prefs.svelte';`, /\/(shortcuts|prefs\.svelte)\.ts$/, { store: { json: (_: string, d: unknown) => d, setJson: () => {} } });
  const key = (tagName: string, more = {}) => ({ key: 'p', target: { tagName }, ctrlKey: false, metaKey: false, altKey: false, ...more });
  assert.equal(shortcut(key('BUTTON')), true);
  assert.deepEqual(['INPUT', 'TEXTAREA', 'SELECT'].map((t) => shortcut(key(t))), [false, false, false]);
  assert.deepEqual([shortcut(key('BUTTON', { ctrlKey: true })), shortcut(key('BUTTON', { metaKey: true })), shortcut(key('BUTTON', { altKey: true })), shortcut({ ...key('DIV'), target: { tagName: 'DIV', isContentEditable: true } })], [false, false, false, false]);
  prefs.keys = false;
  assert.equal(shortcut(key('BUTTON')), false);
});

test('whoever reads single letters from the keyboard asks the switch first', () => {
  assert.deepEqual(files.filter(([, src]) => /e\.key\.to(Lower|Upper)Case\(\)/.test(src) && !/shortcut\(e\)/.test(src)).map(([f]) => f), []);
});

test('words on the colour of a guild can be read, whatever colour it chose', () => {
  const lin = (v: number) => { const c = v / 255; return c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4; };
  const hex = (n: number) => n.toString(16).padStart(2, '0'), steps = [0, 40, 80, 120, 160, 200, 255];
  for (const r of steps) for (const g of steps) for (const b of steps) {
    const l = 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b), ink = inkOn(`#${hex(r)}${hex(g)}${hex(b)}`);
    assert.ok((ink === '#fff' ? 1.05 / (l + 0.05) : (l + 0.05) / 0.05) >= 4.5, `${ink} on ${r} ${g} ${b}`);
  }
  assert.equal(inkOn(null), '#000');
});
