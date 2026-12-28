// A list keyed by a shown text breaks as soon as two of its texts are the same in some language: Svelte stops drawing the whole screen.
// So a list is keyed by an id or by its index (or not at all, which is the same as the index), never by a title, a label or a line that is printed.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { parse } from 'svelte/compiler';

type Node = { type?: string; start: number; end: number; [k: string]: any };
const SHOWN = new Set(['title', 'label', 'text', 'name', 'note', 'blurb', 'hint', 'tip']);
/** Names that people choose: the same in every language, and there is only one of each. */
const CHOSEN = new Set(['PvpLadder.svelte (h.name)', 'AdminLab.svelte (s.name)']);

function walk(n: unknown, see: (n: Node) => void) {
  if (!n || typeof n !== 'object') return;
  if (Array.isArray(n)) { for (const x of n) walk(x, see); return; }
  const node = n as Node;
  if (node.type) see(node);
  for (const [k, v] of Object.entries(node)) if (k !== 'metadata' && v && typeof v === 'object') walk(v, see);
}

/** Every list of a component whose key is a text that is shown. */
function badKeys(src: string, file = 'x.svelte'): string[] {
  const bad: string[] = [];
  walk(parse(src, { modern: true }).fragment, (n) => {
    if (n.type !== 'EachBlock' || !n.key) return;
    const key = src.slice(n.key.start, n.key.end), list = n.expression as Node;
    let shown = false;
    walk(n.key, (k) => { if (k.type === 'MemberExpression' && !k.computed && SHOWN.has(k.property.name)) shown = true; });
    // {#each lines(x) as line (line)}{line}{/each}: whole texts. Fixed numbers ([1, 5, 10]) and lists of ids (IN_CAPITALS) are fine.
    if (n.key.type === 'Identifier' && !/^Admin/.test(file) && list.type !== 'ArrayExpression' && !(list.type === 'Identifier' && /^[A-Z][A-Z_]*$/.test(list.name)))
      walk(n.body, (m) => { if (m.type === 'Fragment' && m.nodes.some((t: Node) => t.type === 'ExpressionTag' && t.expression.type === 'Identifier' && t.expression.name === n.key.name)) shown = true; });
    if (shown && !CHOSEN.has(`${file} (${key})`)) bad.push(`${file}:${src.slice(0, n.start).split('\n').length} (${key})`);
  });
  return bad;
}

test('a shown text as a key is known when it is seen', () => {
  assert.equal(badKeys('{#each groups as g (g.title)}<h3>{g.title}</h3>{/each}').length, 1);
  assert.equal(badKeys('{#each items as it (it.name + it.rarity)}<p>x</p>{/each}').length, 1);
  assert.equal(badKeys('{#each lines(e) as s (s)}<p>{s}</p>{/each}').length, 1);
  assert.equal(badKeys('{#each groups as g, i (g.cat + i)}<h3>{g.title}</h3>{/each}').length, 0);
  assert.equal(badKeys('{#each lines(e) as s}<p>{s}</p>{/each}').length, 0);
  assert.equal(badKeys('{#each [1, 5, 10] as o (o)}<p>{o}</p>{/each}').length, 0);
  assert.equal(badKeys('{#each LEVELS as l (l)}<p>{l}</p>{/each}').length, 0);
  assert.equal(badKeys('{#each kinds as k (k)}<option value={k}>{LABEL[k]}</option>{/each}').length, 0);
});

test('no list is keyed by a text that the player reads', () => {
  const files = [...readdirSync('src').map((f) => ['src', f]), ...readdirSync('src/components').map((f) => ['src/components', f])].filter(([, f]) => f.endsWith('.svelte'));
  assert.ok(files.length > 200, `only ${files.length} components: the test looks in the wrong place`);
  assert.deepEqual(files.flatMap(([d, f]) => badKeys(readFileSync(`${d}/${f}`, 'utf8'), f)), []);
});
