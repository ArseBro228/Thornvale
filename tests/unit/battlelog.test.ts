// The layout of the fight log (v0.44.8): the number in a line, the name left out under its heading, the sums of a turn.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { FIGURES, MARK, cutAt, lineStyle, marked, sideOf, sums, turns, withoutName } from '../../src/lib/battlelog.ts';
import { CODES, lineText } from '../../src/lib/textcodes.ts';
import type { BattleLine } from '../../src/lib/types.ts';

const line = (k: string, p: unknown[], w: BattleLine['w'] = 'hero', t = 1, n?: string): BattleLine => ({ t, w, x: lineText({ x: '', k, p }), k, p, n });

test('every code with a number exists, and its template takes the number where the table says', () => {
  for (const [k, fig] of Object.entries(FIGURES)) {
    if (k === 'l_hit') continue;   // worded by the client itself (CUSTOM in textcodes.ts)
    assert.ok(CODES[k], `${k} is not a fight line`);
    assert.match(CODES[k].text, new RegExp(`\\{${fig.i}\\}`), `${k}: ${CODES[k].text}`);
  }
});

test('the number of a line is cut out of its words', () => {
  for (const l of [line('l_hit', ['Battering Ram hits', 47, 'physical', false, 0, '', 0]), line('l_for', ['The Cave Rat', 'claws', 8, '', '', '', '', ''], 'monster')]) {
    const value = Number(l.p![FIGURES[l.k!].i]);
    const [before, after] = cutAt(lineText(marked(l)!), l.x, value)!;
    assert.equal(before + value + after, l.x);
  }
  // Wording that does not use the values (the server's own English in a party): the number itself is looked for, whole.
  assert.deepEqual(cutAt('Orek is hit for 4.', 'Orek is hit for 4.', 4), ['Orek is hit for ', '.']);
  assert.deepEqual(cutAt('(x4%) 40 then 4.', '(x4%) 40 then 4.', 4), ['(x4%) 40 then ', '.']);
  assert.equal(cutAt('Nothing here.', 'Nothing here.', 4), null);
  assert.equal(marked(line('l_defend', [])), null);
  assert.ok(lineText(marked(line('l_bleed_for', [3], 'monster'))!).includes(String(MARK)));
});

test('the foe is not named again under its own heading', () => {
  const x = 'The Heart-Brood Highwayman rakes you for 25.';
  assert.equal(withoutName('l_for', x, 'Heart-Brood Highwayman'), 'Rakes you for 25.');
  assert.equal(withoutName('l_w_pierce', 'Дорожній розбійник готує удар.', 'Дорожній розбійник'), 'Готує удар.');
  // A newcomer of the same kind is another one: the line stays whole. So does a line about somebody else.
  assert.equal(withoutName('l_aid_hears_fight', 'Cave Rat (lv 8) hears the fight.', 'Cave Rat'), null);
  assert.equal(withoutName('l_for', 'Cave Rat Matron bites you.', 'Cave Bat'), null);
  assert.equal(withoutName('l_bleed_for', 'You bleed for 3.', 'Cave Rat'), null);
  assert.equal(withoutName('l_for', x, ''), null);
});

test('the sums of a turn: what your side dealt, what you lost and got back', () => {
  const log = [
    line('l_hit', ['You strike', 30, 'physical', false, 0, '', 6]),
    line('l_for_2', ['Brann', 'cuts', 8, '', ''], 'pet'),
    line('l_for', ['The Rat', 'claws', 12, '', '', '', '', ''], 'monster'),
    line('l_turns_on_hits_for', ['The Rat', 'Brann', 61, ''], 'monster'),
    line('l_recover_hp', [5]),
    line('l_regrows_hp', ['The Rat', 9], 'monster'),
  ];
  assert.deepEqual(sums(log), { dealt: 38, taken: 12, healed: 11 });
  // In a party the foe's blow at somebody else is not your loss, while everybody's blows count as dealt.
  const party = [
    line('l_hit', ['You strike', 30, 'physical', false, 0, '', 0], 'hero', 1, 'me'),
    line('l_hit', ['You strike', 20, 'physical', false, 0, '', 0], 'hero', 1, 'friend'),
    line('l_for', ['The Rat', 'claws', 12, '', '', '', '', ''], 'monster', 1, 'friend'),
  ];
  assert.deepEqual(sums(party, 'me'), { dealt: 50, taken: 0, healed: 0 });
});

test('turns, sides and the lines that stand out', () => {
  const log = [line('l_defend', [], 'hero', 1), line('l_wait', [], 'hero', 1), line('l_wait', [], 'hero', 2)];
  assert.deepEqual(turns(log).map((t) => [t.t, t.from, t.lines.length]), [[1, 0, 2], [2, 2, 1]]);
  assert.equal(sideOf(line('l_suffers_from_lingering_spell', [3, ' fire', ''], 'pet')), 'hero');
  assert.equal(sideOf(line('l_for_2', ['Brann', 'cuts', 8, '', ''], 'pet')), 'pet');
  assert.equal(sideOf(line('l_wait', [], 'monster')), 'foe');
  assert.equal(lineStyle('l_combo'), 'combo');
  assert.equal(lineStyle('l_combo_splash'), '');
  assert.equal(lineStyle('l_w_pierce'), 'warn');
  assert.equal(lineStyle('l_falls_lv'), 'fall');
  assert.equal(lineStyle(undefined), '');
});
