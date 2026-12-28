// How long the long roads take, and the quickest ways over them (src/lib/roads.ts). That the seconds are the server's is asked in tests/db/mirrors.test.mjs.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { quickest, roadSeconds } from '../../src/lib/roads.ts';

const foot = { hunt: 0, ride: 1, side: 0, own: 0, isle: 1 };

test('no road takes less than a minute, and bad weather comes on top of that minute', () => {
  assert.equal(roadSeconds(2400, foot, false, 1), 2400);
  assert.equal(Math.round(roadSeconds(2400, { ...foot, ride: 1 / 21 }, false, 1)), 114);
  assert.equal(roadSeconds(600, { ...foot, ride: 1 / 21 }, false, 1), 60);
  assert.equal(roadSeconds(600, { ...foot, ride: 1 / 21 }, false, 1.35), 81);
  assert.equal(roadSeconds(1000, { ...foot, side: 0.1, own: -0.1 }, true, 1), 1000, 'own roads count between two own lands');
  assert.equal(roadSeconds(1000, { ...foot, side: 0.1, own: -0.1 }, false, 1), 1100);
});

test('the quickest way goes round a storm and never through a closed land', () => {
  const roads = [{ a: 'home', b: 'storm', seconds: 100 }, { a: 'storm', b: 'goal', seconds: 100 }, { a: 'home', b: 'dry', seconds: 110 }, { a: 'goal', b: 'dry', seconds: 110 }, { a: 'home', b: 'shut', seconds: 1 }, { a: 'shut', b: 'goal', seconds: 1 }];
  const open = (l: string) => l !== 'shut';
  const way = (t: ReturnType<typeof quickest>, to: string) => { const out = []; for (let l = to; l; l = t.get(l)!.by) out.unshift(l); return out; };
  const calm = quickest('home', roads, open, (s) => s);
  assert.deepEqual([way(calm, 'goal'), calm.get('goal')!.secs], [['home', 'storm', 'goal'], 200]);
  const wild = quickest('home', roads, open, (s, _, to) => s * (to === 'storm' ? 1.35 : 1));
  assert.deepEqual([way(wild, 'goal'), wild.get('goal')!.secs], [['home', 'dry', 'goal'], 220]);
  assert.equal(calm.get('shut'), undefined);
  assert.equal(quickest('goal', roads, open, (s) => s).get('home')!.secs, 200, 'the way back');
});
