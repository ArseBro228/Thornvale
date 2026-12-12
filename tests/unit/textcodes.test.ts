// Client text from codes (v0.17.8). No database needed.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { errorCode, errorText, lineText, renderCode } from '../../src/lib/textcodes.ts';

test('a line without a code shows the server text', () => {
  assert.equal(lineText({ x: 'Hello.' }), 'Hello.');
});

test('an unknown code (newer server, older client) falls back to the server text', () => {
  assert.equal(lineText({ x: 'Something new.', k: 'l_from_the_future', p: [1] }), 'Something new.');
});

test('values fill the template, and a translator can swap the template', () => {
  assert.equal(renderCode('l_hit', ['You strike', 14, 'fire', true, -0.2, '', 3], ''), 'You strike for 14 fire (critical!) (weak spot!). You drain 3 HP.');
  const fake = (s: string, a: unknown[]) => `[${s}]` + a.join('|');
  assert.equal(renderCode('l_skill_used', ['Second Wind'], '', fake, (s) => s.toUpperCase()), '[{0}!]SECOND WIND');
});

test('errors: text and code from details, message when there is none', () => {
  const e = { message: 'You already have a hero', details: '{"k": "e_already_have_hero", "p": []}' };
  assert.equal(errorText(e), 'You already have a hero');
  assert.equal(errorCode(e), 'e_already_have_hero');
  assert.equal(errorText({ message: 'Plain', details: null }), 'Plain');
  assert.equal(errorText({ message: 'Odd', details: '{broken' }), 'Odd');
  assert.equal(errorCode({ message: 'Plain' }), null);
});
