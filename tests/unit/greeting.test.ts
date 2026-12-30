// v0.40.4: the windows that open by themselves never cover a fight.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fighting, mustWait, type Fights } from '../../src/lib/greeting.ts';

const calm: Fights = { battle: null, last: null, duel: null, sea: false };
const over = { ended_at: '2026-12-24T10:00:00Z' }, on = { ended_at: null };

test('every kind of fight counts, and a result that nobody has closed', () => {
  assert.equal(fighting(calm), false);
  assert.equal(fighting({ ...calm, last: { mode: 'auto' } }), false);
  const fights: Partial<Fights>[] = [{ battle: {} as Fights['battle'] }, { last: { mode: 'manual' } }, { duel: {} }, { sea: true }];
  for (const f of fights) assert.equal(fighting({ ...calm, ...f }), true, JSON.stringify(f));
});
test('the news of the time away wait for a fight, and open at once without one', () => {
  for (const run of [null, over]) { assert.equal(mustWait(false, run, false), false); assert.equal(mustWait(false, run, true), true); }
});
test('the patch notes go first', () => assert.equal(mustWait(true, null, false), true));
test('the summary of a run that still goes on was asked for: it opens', () => assert.equal(mustWait(false, on, true), false));

test('the shell asks before it opens one of them', () => {
  const app = readFileSync('src/App.svelte', 'utf8');
  assert.match(app, /const inFight = \$derived\(fighting\(\{ battle: game\.me\?\.battle, last: game\.lastBattle, duel: pvp\.fight, sea: seaOn \}\)\);/);
  assert.match(app, /autoS\.hold = mustWait\(notesOpen, autoS\.showing, inFight\)/);
  assert.match(app, /\{#if \(autoS\.showing \|\| autoS\.away\) && !autoS\.hold\}<AutoSummary \/>/);
  assert.match(app, /notesNow = \$derived\(notesOpen && !story\.night && \(allNotes \|\| \(game\.ready && !inFight\)\)\)/);
  assert.match(app, /\{#if notesNow\}\s*<WhatsNew/);
});
