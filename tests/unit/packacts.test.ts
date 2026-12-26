// v0.41.4: which monsters at the flank leap at the hero in the fight's picture (packacts.ts).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { flankStrikes } from '../../src/lib/packacts.ts';

const line = (t: number, k: string, ...p: unknown[]) => ({ t, w: 'monster' as const, x: '', k, p });

test('only those who struck in the round that has just ended', () => {
  const log = [line(2, 'l_flanks_for', 'The Rat', 5), line(3, 'l_for', 'The Wolf', 'hits', 9), line(3, 'l_flanks_for', 'The Crow', 4), line(4, 'l_lv_answers_call_circles', 'The Bat', 3)];
  assert.deepEqual(flankStrikes(log, ['Rat', 'Crow', 'Bat'], 3), [0, 3, 0]);
  assert.deepEqual(flankStrikes(log, ['Rat', 'Crow'], 2), [2, 0]);
  assert.deepEqual(flankStrikes([], ['Rat'], 0), [0]);
});

test('two of a kind take the lines in turn, a dodged blow counts, and "The" in a name does no harm', () => {
  const log = [line(5, 'l_flanks_for', 'The Rat', 5), line(5, 'l_lunges_from_flank_dodge', 'The Rat'), line(5, 'l_ghost_through', 'The Pale One')];
  assert.deepEqual(flankStrikes(log, ['Rat', 'Rat', 'Rat', 'The Pale One'], 5), [5, 5, 0, 5]);
});
