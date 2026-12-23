// v0.36.0: the lines of a party fight about another hero (partylines.ts). No database needed.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const read = (f: string) => readFileSync(new URL('../../src/lib/' + f, import.meta.url), 'utf8');
const codes = Object.values(JSON.parse(read('textcodes.json')) as Record<string, Record<string, { text: string }>>).reduce((a, b) => ({ ...a, ...b }), {});
const table = (name: string) => {
  const body = new RegExp(`export const ${name}[^=]*= trObj\\((\\{[\\s\\S]*?\\n\\})\\);`).exec(read('partylines.ts'))![1];
  return new Function(`return ${body}`)() as Record<string, string>;
};

test('every line about another hero belongs to a code, and uses only the values it has and the name after them', () => {
  const about = table('ABOUT');
  assert.ok(Object.keys(about).length > 70);
  for (const [k, text] of Object.entries(about)) {
    assert.ok(codes[k], `${k} is a code`);
    const slots = [...codes[k].text.matchAll(/\{(\d+)\}/g)].map((m) => Number(m[1]) + 1), n = Math.max(0, ...slots);
    const used = [...text.matchAll(/\{(\d+)\}/g)].map((m) => Number(m[1]));
    assert.ok(used.includes(n), `${k} names the hero as {${n}}: ${text}`);
    assert.ok(used.every((i) => i <= n), `${k}: ${text}`);
    assert.doesNotMatch(text, /\b[Yy]ou(r|rself)?\b/, k);
  }
});

test('the names of a blow say who strikes', () => {
  for (const [k, text] of Object.entries(table('ABOUT_BLOW'))) assert.ok(text.includes('{0}') && !/\b[Yy]our?\b/.test(text), `${k}: ${text}`);
});
