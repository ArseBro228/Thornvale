// v0.42.3: a material is found by the name the player reads, though the server knows the English names only.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { matSearch } from '../../src/lib/matsearch.ts';

const UA: Record<string, string> = { 'Срібна руда': 'Silver Ore', 'Залізна руда': 'Iron Ore', 'Дуб': 'Oak' };
const back = (n: string) => UA[n] ?? n;

test('in English the words go as they are', () => {
  assert.equal(matSearch(' ore ', ['Silver Ore', 'Iron Ore', 'Oak'], (n) => n), 'ore');
  assert.equal(matSearch('  ', ['Silver Ore'], (n) => n), null);
});
test('in another language every name that fits goes along in English', () => {
  assert.equal(matSearch('РУДА', Object.keys(UA), back), 'РУДА|Silver Ore|Iron Ore');
  assert.equal(matSearch('дуб', Object.keys(UA), back), 'дуб|Oak');
  assert.equal(matSearch('нічого', Object.keys(UA), back), 'нічого');
});
test('a stroke in the words is no second name', () => assert.equal(matSearch('a|b', [], back), 'a b'));
