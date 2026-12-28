import assert from 'node:assert/strict';
import { existsSync, readdirSync } from 'node:fs';
import { test } from 'node:test';
import { END_ART } from '../../src/lib/endart.ts';
import { SUN_ART } from '../../src/lib/sunart.ts';
import { STAND_IN } from '../../src/lib/mobfamily.ts';
import { WHALE_ART } from '../../src/lib/whaleart.ts';
// @ts-expect-error a plain script without types
import { DISTRICTS, FAMS } from '../../scripts/whalefall/fauna.mjs';
// @ts-expect-error a plain script without types
import * as sun from '../../scripts/sunless/fauna.mjs';
// @ts-expect-error a plain script without types
import * as end from '../../scripts/worldsend/fauna.mjs';

const lands: [string, Record<string, string>, unknown, unknown][] = [['Whalefall', WHALE_ART, FAMS, DISTRICTS], ['the Sunless Coast', SUN_ART, sun.FAMS, sun.DISTRICTS], ['Worldsend', END_ART, end.FAMS, end.DISTRICTS]];
for (const [where, art, fams, districts] of lands)
  test(`every beast and every lord of ${where} has a picture, and no name is misspelled`, () => {
    const names = new Set<string>();
    for (const f of Object.values(fams as object) as { giants: [string][]; vermin: [string] }[]) for (const b of [...f.giants, f.vermin]) names.add(b[0]);
    for (const d of districts as { lands: string[][] }[]) for (const l of d.lands) names.add(l[6]);
    assert.deepEqual([...names].filter((n) => !art[n]), []);
    assert.deepEqual(Object.keys(art).filter((n) => !names.has(n)), []);
    // a family that is not painted yet needs a stand-in that is
    for (const a of new Set(Object.values(art))) assert.ok([a, ...(STAND_IN[a] ?? [])].some((k) => existsSync(new URL(`../../src/assets/art/mob-${k}.webp`, import.meta.url))), a);
  });

// v0.41.3: a portrait goes before the family's picture, so a monster that gets one and no cutout would vanish from its fight.
test('every painted monster has its figure for the fight', () => {
  const files = (dir: string) => readdirSync(new URL(`../../src/assets/${dir}/`, import.meta.url));
  const stage = new Set(files('stage'));
  assert.deepEqual(files('art').filter((f) => f.startsWith('mob-') && !stage.has(f.slice(4))), []);
});
