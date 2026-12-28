// v0.42.1: what the other side of a trade changed since you last looked, so that an acceptance is always for the offer you saw.
import { test, before } from 'node:test';
import assert from 'node:assert/strict';
import { fileURLToPath } from 'node:url';
import { build } from 'esbuild';

let C: any;
before(async () => {
  const r = await build({ entryPoints: [fileURLToPath(new URL('../../src/lib/tradechange.ts', import.meta.url))], bundle: true, format: 'esm', write: false, logLevel: 'error' });
  C = await import('data:text/javascript;base64,' + Buffer.from(r.outputFiles[0].text).toString('base64'));
});
const offer = (over: object = {}) => ({ id: 7, gold: 0, items: [], goods: [], ...over });

test('a piece taken back and less gold are told, an unchanged offer is not', () => {
  const was = offer({ gold: 45000, items: [[1, 'Moonsteel Sword'], [2, 'Oak Cudgel']], goods: [['herb_5', 'Frostleaf', 20]] });
  assert.deepEqual(C.offerChanges(was, { ...was }), []);
  assert.deepEqual(C.offerChanges(was, { ...was, gold: 30000, items: [[2, 'Oak Cudgel']] }), [{ k: 'out', name: 'Moonsteel Sword' }, { k: 'gold', from: 45000, to: 30000 }]);
  assert.deepEqual(C.offerChanges(was, { ...was, items: [...was.items, [3, 'Ring']] }), [{ k: 'in', name: 'Ring' }]);
});

test('goods are told by the stack: less, gone, new', () => {
  const was = offer({ goods: [['herb_5', 'Frostleaf', 20], ['dish:3', 'Stew', 2]] });
  assert.deepEqual(C.offerChanges(was, offer({ goods: [['herb_5', 'Frostleaf', 5], ['ore_2', 'Iron Ore', 9]] })),
    [{ k: 'qty', name: 'Frostleaf', from: 20, to: 5 }, { k: 'qty', name: 'Stew', from: 2, to: 0 }, { k: 'qty', name: 'Iron Ore', from: 0, to: 9 }]);
});

test('another trade starts afresh, and an empty offer is known as empty', () => {
  assert.deepEqual(C.offerChanges(offer({ id: 6, gold: 9 }), offer({ gold: 1 })), []);
  assert.equal(C.emptyOffer(offer()), true);
  assert.equal(C.emptyOffer(offer({ goods: [['herb_5', 'Frostleaf', 1]] })), false);
});
