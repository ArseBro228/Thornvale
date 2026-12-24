// v0.41.0: plural(n, 'quest', 'quests') already says "3 quests". Printing the number beside it gave "3 3 quests" in five places.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';

/** {n} {plural(n, …)}, also with a word between them, with a separator helper around the first, or in a template. */
const TWICE = /\{\s*(?:num\()?([^{}]+?)\)?(?:\.toLocaleString\(\))?\s*\}[^{}<]{0,12}\$?\{\s*plural\(([^,]+),/g;
const find = (src: string) => [...src.matchAll(TWICE)].filter((m) => m[1].trim() === m[2].trim()).map((m) => m[0]);

test('the pattern is known when it is seen', () => {
  assert.equal(find("<p>{toc.length} {plural(toc.length, 'section', 'sections')}</p>").length, 1);
  assert.equal(find("{a.b} long {plural(a.b, 'road', 'roads')}").length, 1);
  assert.equal(find("`${n.toLocaleString()} ${plural(n, 'drop', 'drops')}`").length, 1);
  assert.equal(find("{num(n)} {plural(n, 'drop', 'drops')}").length, 1);
  assert.equal(find("{m.gold} gold · {plural(m.items, 'drop', 'drops')}").length, 0);
});

test('no screen prints a counted word with its number twice', () => {
  const bad: string[] = []; let seen = 0;
  for (const f of ['src/App.svelte', ...readdirSync('src/components').filter((x) => x.endsWith('.svelte')).map((x) => `src/components/${x}`)]) {
    const src = readFileSync(f, 'utf8');
    if (src.includes('plural(')) seen++;
    for (const m of find(src)) bad.push(`${f}: ${m}`);
  }
  assert.ok(seen > 20, `only ${seen} files use plural(): the test looks in the wrong place`);
  assert.deepEqual(bad, []);
});
