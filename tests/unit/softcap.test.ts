import { test } from 'node:test';
import assert from 'node:assert/strict';
import { softUp, softLog, softHalf } from '../../src/lib/softcap.ts';

test('soft curves match the server', () => {
  assert.equal(softUp(0.3, 0.35), 0.3);
  assert.ok(Math.abs(softUp(1, 0.35) - 0.675) < 0.001);
  assert.ok(softUp(1e9, 0.75) < 1);
  assert.equal(softLog(0.1, 0.15), 0.1);
  assert.ok(Math.abs(softLog(1, 0.15) - 0.435) < 0.01);
  assert.equal(softHalf(1.5, 0.5), 1);
});
