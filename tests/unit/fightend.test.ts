// The end of a fight (src/lib/fightend.ts): what came of it is read out of the journal the client has already, and one button leads.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { gatheredIn, isReady, leadOf, linesOf, tooHurt } from '../../src/lib/fightend.ts';

const NAMES = [['r1', 'Iron'], ['r2', 'Iron Ore'], ['r3', 'Wyrm Hide'], ['r4', 'Ash']] as const;

test('the lines of the journal that belong to a fight are those of its last moment, in their order', () => {
  const at = '2026-12-28T09:24:07.390123+00:00';
  const log = [
    { id: 9, kind: 'loot', body: 'c', created_at: '2026-12-28T09:24:07.39Z' }, { id: 7, kind: 'win', body: 'a', created_at: at }, { id: 8, kind: 'loot', body: 'b', created_at: at },
    { id: 6, kind: 'loot', body: 'the fight before', created_at: '2026-12-28T09:23:55.1Z' },
  ];
  assert.deepEqual(linesOf(log, at).map((l) => l.id), [7, 8, 9]);
  assert.deepEqual(linesOf(log, null), []);
});

test('a material is found behind its number, in either language, and the longer of two names wins', () => {
  assert.deepEqual(gatheredIn('You gather 3 Wyrm Hide from the Grey Hulk.', NAMES), { id: 'r3', n: 3 });
  assert.deepEqual(gatheredIn('You gather 12 Iron Ore from the Ash Rider.', NAMES), { id: 'r2', n: 12 });
  assert.deepEqual(gatheredIn('Ти збираєш 4 Зміїна шкура. Джерело: Сірий громило.', [['r3', 'Зміїна шкура']]), { id: 'r3', n: 4 });
  // The name of the monster is no material, and a line of another kind stays a line.
  assert.equal(gatheredIn('Skinning rises to 2.', NAMES), null);
  assert.equal(gatheredIn('Your bag is full, so the Iron Sword stays on the ground here for 30 minutes.', NAMES), null);
});

test('a hero is too hurt for the same fight again when it would cost more than is left', () => {
  assert.equal(tooHurt(900, 1000, 5000, false), false);    // more than 60% left: fit
  assert.equal(tooHurt(500, 1000, 400, false), false);     // hurt, and another one like this still leaves something
  assert.equal(tooHurt(500, 1000, 500.5, false), true);
  assert.equal(tooHurt(100, 1000, 0, true), true);         // beaten: always
  assert.equal(tooHurt(0, 0, 10, true), false);            // nothing known yet
});

test('one button leads: the way that was interrupted, wounds, a quest that is done, the next fight, the next step, the map', () => {
  const no = { trail: false, hurt: false, ready: false, again: false, step: false };
  assert.equal(leadOf({ trail: true, hurt: true, ready: true, again: true, step: true }), 'trail');
  assert.equal(leadOf({ ...no, hurt: true, ready: true, again: true, step: true }), 'tend');
  assert.equal(leadOf({ ...no, ready: true, again: true, step: true }), 'step');
  assert.equal(leadOf({ ...no, again: true, step: true }), 'again');   // a step far away does not take the gold from the next fight
  assert.equal(leadOf({ ...no, step: true }), 'step');
  assert.equal(leadOf(no), 'back');
});

test('ready to hand in: quests, letters and tasks of the court, not a task that waits to be taken', () => {
  for (const k of ['in:q1', 'letter:q2', 'court:wolves']) assert.equal(isReady(k), true, k);
  for (const k of ['do:q1', 'new:q3', 'court:take', 'points', 'king', undefined]) assert.equal(isReady(k), false, String(k));
});
