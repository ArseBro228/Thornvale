// v0.40.3: every window takes, holds and gives back the focus in one way (src/lib/modal.ts). This keeps a new one from
// forgetting it, and keeps Escape on the window itself: a listener on the whole page closes windows that lie underneath.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';

const at = (d: string) => readdirSync(d).filter((f) => f.endsWith('.svelte')).map((f) => `${d}/${f}`);
const files = ['src/App.svelte', ...at('src/components')].map((p) => ({ p, src: readFileSync(p, 'utf8').replace(/<!--[\s\S]*?-->/g, '') }));

test('every role="dialog" has the shared attachment', () => {
  let n = 0; const bad: string[] = [];
  for (const { p, src } of files) for (const m of src.matchAll(/<\w+\b(?:[^<>"'{}]|"[^"]*"|'[^']*'|\{(?:[^{}]|\{[^{}]*\})*\})*?\brole="dialog"(?:=>|[^<>])*/g)) {
    n++;
    if (!m[0].includes('{@attach holdFocus}')) bad.push(p);
  }
  assert.ok(n > 12, `found only ${n} windows: the pattern no longer fits`);
  // v0.41.0: most windows are the shared frame.
  assert.ok(files.filter((f) => /<Window\b/.test(f.src)).length > 12);
  // PhoneSheet, Window and Chooser move themselves into the page first and call it by hand.
  const own = ['/PhoneSheet.svelte', '/Window.svelte', '/Chooser.svelte'];
  assert.deepEqual(bad.filter((p) => !own.some((o) => p.endsWith(o))), []);
  for (const o of own) assert.match(files.find((f) => f.p.endsWith(o))!.src, /holdFocus\(/);
});

test('no window listens for Escape on the whole page', () => {
  // The fight and the shell do, and look first which window is on top.
  const may = ['src/App.svelte', 'src/components/Fight.svelte'];
  const bad = files.filter(({ p, src }) => !may.includes(p) && /role="dialog"/.test(src) && /<svelte:window[^>]*Escape/.test(src)).map((f) => f.p);
  assert.deepEqual(bad, []);
});
