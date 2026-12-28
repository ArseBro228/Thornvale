// v0.42.0: the drawings of gear are a file of their own (src/lib/gearart.svelte.ts).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { moduleOf } from './module.ts';
import { plainKey } from '../../src/lib/plainkey.ts';

const REAL = /\/(gearlook|gearart\.svelte|plainkey|forgeart|shapeart|shapefit|toolart|armorart|jewelart|artkit|shapesdata|dollart)\.ts$/;
const stand = { itemTier: () => 4, temperOf: () => null, artColors: () => ({ body: '#808080', trim: '#404040', wood: '#604020' }), heartOf: () => null, bodyFamily: () => 'ingot', isJewel: () => false, matColor: () => '#808080', GEM_COLOR: ['#ffffff'] };

test('until the drawings are here a piece has no picture and nothing is kept; then everybody who asked draws it', async () => {
  const m = await moduleOf(`
    import { dressed, gearUrl } from './gearlook'; import { loadArt, pictureOf } from './gearart.svelte'; import { figureArt } from './dollart'; import { flushSync } from 'svelte';
    const sword = { id: 'craft_sword_3', slot: 'weapon', wtype: 'slash1', name: 'Iron Sword' }, worn = { hand1: dressed({ item: sword }) };
    export const seen = [];
    export const begin = () => { $effect.root(() => { $effect(() => { seen.push([gearUrl(dressed({ item: sword }), true), pictureOf(sword).shapes.length, figureArt({ race: 'human' }, worn, 'u').length]); }); }); flushSync(); };
    export const come = async () => { await loadArt(); flushSync(); };
  `, REAL, stand, 'client');
  m.begin();
  assert.equal(m.seen.length, 1);
  assert.deepEqual(m.seen[0].slice(0, 2), ['', 0]);
  await m.come();
  assert.equal(m.seen.length, 2);
  const [url, shapes, hero] = m.seen[1];
  assert.match(url, /^data:image\/svg\+xml,/);
  assert.ok(shapes > 3 && hero > m.seen[0][2] + 500, 'the hero holds the sword now');
});

test('the plain drawing of a kind of gear is found without the drawings, and it is there', async () => {
  const { PICTURES, drawing } = await moduleOf("export { PICTURES, drawing } from './forgeart';", REAL);
  const slots = ['head', 'shoulders', 'chest', 'hands', 'legs', 'feet'], weights = ['light', 'medium', 'heavy', 'robe'];
  for (const slot of slots) for (const armor_type of weights) assert.ok(plainKey({ id: `shop_x_1`, slot, armor_type }) in PICTURES, `${slot} ${armor_type}`);
  // a place whose heavy pieces have a drawing of their own is known by it
  for (const key of Object.keys(PICTURES).filter((k) => /_heavy$/.test(k))) assert.equal(plainKey({ id: 'x', slot: key.replace('_heavy', ''), armor_type: 'heavy' }), key);
  for (const [slot, id] of [['ring', 'found_ring'], ['necklace', 'x'], ['artifact', 'y'], ['belt', 'b'], ['backpack', 'p'], ['arrows', 'arrows_iron']]) assert.notDeepEqual(drawing(plainKey({ id, slot })), PICTURES.piece(), slot);
});
