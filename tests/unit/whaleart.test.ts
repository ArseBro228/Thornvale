import assert from 'node:assert/strict';
import { existsSync } from 'node:fs';
import { test } from 'node:test';
import { WHALE_ART } from '../../src/lib/whaleart.ts';
// @ts-expect-error a plain script without types
import { DISTRICTS, FAMS } from '../../scripts/whalefall/fauna.mjs';

test('every beast and every lord of Whalefall has a picture, and no name is misspelled', () => {
  const names = new Set<string>();
  for (const f of Object.values(FAMS) as { giants: [string][]; vermin: [string] }[]) for (const b of [...f.giants, f.vermin]) names.add(b[0]);
  for (const d of DISTRICTS as { lands: string[][] }[]) for (const l of d.lands) names.add(l[6]);
  assert.deepEqual([...names].filter((n) => !WHALE_ART[n]), []);
  assert.deepEqual(Object.keys(WHALE_ART).filter((n) => !names.has(n)), []);
  for (const a of new Set(Object.values(WHALE_ART))) assert.ok(existsSync(new URL(`../../src/assets/art/mob-${a}.webp`, import.meta.url)), a);
});
