// v0.43.0: "last here" of members and guilds (src/lib/lastseen.ts).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { daysSince, quietFor } from '../../src/lib/lastseen.ts';

const now = Date.parse('2026-12-28T00:30:00Z');

test('days are counted as the server counts them, and never below today', () => {
  assert.deepEqual(['2026-12-28', '2026-12-27', '2026-11-28', '2026-12-29'].map((d) => daysSince(d, now)), [0, 1, 30, 0]);
  assert.deepEqual([null, undefined, '', 'soon'].map((d) => daysSince(d, now)), [null, null, null, null]);
});

test('a guild is alive for a week, then quiet for weeks, then for months', () => {
  assert.deepEqual([0, 1, 6].map((d) => quietFor(d).is), ['today', 'week', 'week']);
  assert.deepEqual([7, 20, 59].map(quietFor), [{ is: 'weeks', n: 1 }, { is: 'weeks', n: 2 }, { is: 'weeks', n: 8 }]);
  assert.deepEqual([60, 400].map(quietFor), [{ is: 'months', n: 2 }, { is: 'months', n: 13 }]);
  assert.deepEqual(quietFor(null), { is: 'never' });
});
