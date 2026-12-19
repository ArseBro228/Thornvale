// v0.30.0: the browser's confirm()/alert()/prompt() can be blocked by the player ("Don't let this page create
// more dialogs"); then confirm() answers No without showing anything and the button seems dead. The game uses
// its own windows (src/lib/ask.svelte.ts). This test keeps the browser's ones out.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readdirSync, readFileSync, statSync } from 'node:fs';
import { join } from 'node:path';

function files(dir: string): string[] {
  return readdirSync(dir).flatMap((f) => {
    const p = join(dir, f);
    return statSync(p).isDirectory() ? files(p) : /\.(svelte|ts)$/.test(f) ? [p] : [];
  });
}

test('no browser confirm/alert/prompt dialogs in the client', () => {
  const bad: string[] = [];
  for (const p of files('src')) {
    if (p.endsWith('ask.svelte.ts')) continue;
    const src = readFileSync(p, 'utf8');
    const lines = src.split('\n');
    // Any of the three names called without `await` is the browser's (or a missing await).
    lines.forEach((l, i) => {
      if (/(^|[^.\w])(window\.)?(confirm|alert|prompt)\(/.test(l) && !/await (confirm|alert|prompt)\(/.test(l)
          && !/function (confirm|alert|prompt)\(/.test(l) && !/^\s*(confirm|alert|prompt)\([^)]*\)\s*:/.test(l) && !/^\s*(\/\/|\*)/.test(l)) bad.push(`${p}:${i + 1}`);
    });
    if (/\b(confirm|alert|prompt)\(/.test(src) && /await (confirm|alert|prompt)\(/.test(src) && !/from '\.\.?\/(lib\/)?ask\.svelte'/.test(src))
      bad.push(`${p}: uses confirm/alert/prompt without importing them from lib/ask.svelte`);
  }
  assert.deepEqual(bad, []);
});
