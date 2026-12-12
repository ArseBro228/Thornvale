// Client-side gluing of cut fight logs (v0.17.7). Runs with `npm test` (no database needed).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { joinLog, joinPartyFight, withFullLog } from '../../src/lib/logjoin.ts';

const L = (...xs: string[]) => xs.map((x, i) => ({ t: i, w: 'hero', x }));

test('a full answer is taken as it is', () => {
  assert.deepEqual(joinLog(null, { id: 1, log: L('a') }), L('a'));
});

test('new lines are glued after the ones we have', () => {
  const prev = { id: 1, log: L('a', 'b') };
  const next = { id: 1, log: [L('a', 'b', 'c')[2]], log_from: 2 };
  assert.deepEqual(joinLog(prev, next)?.map((l) => l.x), ['a', 'b', 'c']);
  const out = withFullLog(prev, next);
  assert.equal(out?.log_from, undefined);
});

test('a cut log for another fight, or with lines missing, cannot be glued', () => {
  assert.equal(joinLog({ id: 2, log: L('a', 'b') }, { id: 1, log: [], log_from: 2 }), null);
  assert.equal(joinLog({ id: 1, log: L('a') }, { id: 1, log: [], log_from: 2 }), null);
  assert.equal(joinLog(null, { id: 1, log: [], log_from: 0 }), null);
});

test('party fight: own battle keeps its old log while omitted, takes the fight log when shared', () => {
  const prev = { id: 7, log: L('a') } as never;
  const mine = { id: 70, log: L('old') } as never;
  const running = joinPartyFight(prev, { id: 7, log: [], log_from: 1, mine: { id: 70, log_omitted: true } } as never, mine);
  assert.deepEqual(running?.mine?.log, L('old'));
  assert.equal(running?.mine?.log_omitted, undefined);
  const ended = joinPartyFight(prev, { id: 7, log: L('a', 'b').slice(1), log_from: 1, mine: { id: 70, log_shared: true } } as never, mine);
  assert.deepEqual(ended?.mine?.log.map((l) => l.x), ['a', 'b']);
});
