// v0.18.1: auto-dismantle rules read as sentences, and Simple mode maps to one rule and back.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { asSimple, fromSimple, rarityWords, ruleSentence } from '../../src/lib/salvagerules.ts';

test('rules as sentences', () => {
  assert.equal(rarityWords(['trash']), 'Junk');
  assert.equal(rarityWords(['trash', 'common', 'uncommon']), 'Uncommon or worse');
  assert.equal(rarityWords(['common', 'uncommon']), 'Common to Uncommon');
  assert.equal(rarityWords([]), 'any rarity');
  assert.equal(ruleSentence({ rarities: ['trash', 'common', 'uncommon'], below: 5 }), 'Dismantle Uncommon or worse that are 5+ levels below me.');
  assert.equal(ruleSentence({ rarities: ['rare'], slots: ['ring', 'chest'] }), 'Dismantle Rare rings or chests.');
  assert.equal(ruleSentence({ qualities: ['crude'] }), 'Dismantle Crude items of any rarity.');
  assert.equal(ruleSentence({ rarities: ['trash', 'common'], max_bonuses: 0, unusable: true }), "Dismantle Common or worse with no bonus lines and that I can't wear yet.");
});

test('simple mode round trip', () => {
  const base = { on: true, keep: {}, rules: [] };
  assert.deepEqual(asSimple(base), { upto: null, plain: false, low: false });
  const s = { upto: 'uncommon', plain: true, low: true };
  const c = fromSimple(base, s);
  assert.deepEqual(c.rules[0].rarities, ['trash', 'common', 'uncommon']);
  assert.deepEqual(asSimple(c), s);
  assert.equal(asSimple({ ...base, rules: [{ rarities: ['trash'], slots: ['ring'] }] }), null);
  assert.equal(asSimple({ ...base, rules: [{ rarities: ['common'] }] }), null);
});
