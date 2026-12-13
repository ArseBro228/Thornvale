// v0.19.3: a text the preprocessor translates must never also be compared as a literal in the same file
// (the comparison would fail in every other language). Compare the id or state behind the text instead.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';
// @ts-expect-error plain JS module
import { transform, transformTs } from '../../scripts/i18n-preprocess.js';

const files: string[] = [];
const walk = (d: string) => {
  for (const f of readdirSync(d, { withFileTypes: true })) {
    const p = join(d, f.name);
    if (f.isDirectory()) walk(p);
    else if (/\.(svelte|ts)$/.test(f.name)) files.push(p);
  }
};
walk('src');

test('no translated text is compared in code', () => {
  const bad: string[] = [];
  for (const f of files) {
    const src = readFileSync(f, 'utf8');
    const o = f.endsWith('.svelte') ? transform(src, f) : transformTs(src, f);
    const out: string = typeof o === 'string' ? o : (o?.code ?? '');
    const wrapped = new Set([...out.matchAll(/__tH?\(\s*(['"`])((?:\\.|(?!\1).)*)\1/g)].map((m) => m[2]));
    for (const re of [/[!=]==?\s*(['"])((?:\\.|(?!\1).)*)\1/g, /(['"])((?:\\.|(?!\1).)*)\1\s*[!=]==?/g, /case\s+(['"])((?:\\.|(?!\1).)*)\1\s*:/g]) {
      for (const m of src.matchAll(re)) if (/[A-Z ]/.test(m[2]) && /[A-Za-z]{2}/.test(m[2]) && wrapped.has(m[2])) bad.push(`${f}: '${m[2]}'`);
    }
  }
  assert.deepEqual(bad, []);
});
