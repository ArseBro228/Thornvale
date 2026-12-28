// A line of the fight log in another language: the server puts "A " before a monster's name, and only English has articles.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { lineText, lineWord, plainTr } from '../../src/lib/textcodes.ts';

test('the article before a monster and the ending of a plural are said in English only', () => {
  const line = { x: '', k: 'l_lv_blocks_path', p: ['A ', 'Thorn Rat', 1] };
  const uk = (s: string) => (s === 'Thorn Rat' ? 'Тернощур' : s);
  assert.equal(lineText(line, plainTr, (s) => lineWord(s, 'ua', uk)), 'Тернощур (lv 1) blocks your path.');
  assert.equal(lineText(line, plainTr, (s) => lineWord(s, 'en', (x) => x)), 'A Thorn Rat (lv 1) blocks your path.');
  assert.deepEqual(['a ', 'An ', 's'].map((s) => lineWord(s, 'ua', uk)), ['', '', '']);
  assert.deepEqual(['a ', 's'].map((s) => lineWord(s, 'en', (x) => x)), ['a ', 's']);
  assert.equal(lineWord('', 'ua', uk), '');   // a monster with a name of its own ("The Briar King") has no article
});
