import { test } from 'node:test';
import assert from 'node:assert/strict';
import { precious } from '../../src/lib/precious.ts';

const plain = { name: 'Iron Sword', enchanted: false, rarity: 'uncommon' as const };
test('selling asks for rare pieces and for pieces with work in them, not for plain ones', () => {
  assert.equal(precious(plain), false);
  assert.equal(precious({ ...plain, upgrade: 0, temper: null, heart: null }), false);
  for (const rarity of ['rare', 'epic', 'legendary', 'mythical'] as const) assert.equal(precious({ ...plain, rarity }), true);
  assert.equal(precious({ ...plain, enchanted: true }), true);
  assert.equal(precious({ ...plain, upgrade: 2 }), true);
  assert.equal(precious({ ...plain, name: 'Iron Sword +3' }), true);
  assert.equal(precious({ ...plain, name: 'Залізний меч +3 · добротна якість' }), true, 'in a language that says the make behind the name');
  assert.equal(precious({ ...plain, name: 'Залізний меч · добротна якість' }), false);
  assert.equal(precious({ ...plain, temper: 'gem_1' }), true);
  assert.equal(precious({ ...plain, heart: 'x' }), true);
});
