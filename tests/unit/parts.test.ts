// v0.41.6: answers that come in parts (src/lib/parts.ts). What the server cuts and what is put together here is compared
// with the real thing in tests/db/parts.test.mjs; here are the messages one by one.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { heldHashes, mergeParts, whole, type PartAnswer } from '../../src/lib/parts.ts';

const first: PartAnswer = { z: 1, c: {
  hp: 40, name: 'Zed', battle: null,
  character: ['aaaaaaa', { gold: 5, level: 3, note: 'x' }],
  bag: ['bbbbbbb', [{ id: 1, q: 1 }, { id: 2, q: 5 }]],
} };

test('the first answer is everything, and the client can say what it holds', () => {
  const held = mergeParts(null, first)!;
  assert.deepEqual(whole(held), { hp: 40, name: 'Zed', battle: null, character: { gold: 5, level: 3, note: 'x' }, bag: [{ id: 1, q: 1 }, { id: 2, q: 5 }] });
  assert.deepEqual(heldHashes(held), { hp: [40], name: ['Zed'], battle: [null], character: 'aaaaaaa', bag: 'bbbbbbb' });
  assert.deepEqual(heldHashes(null), {});
});

test('only what changed comes, and the rest stays', () => {
  const held = mergeParts(null, first)!;
  const next = mergeParts(held, { c: { hp: 38 }, x: ['name'] })!;
  assert.deepEqual(whole(next), { hp: 38, battle: null, character: { gold: 5, level: 3, note: 'x' }, bag: [{ id: 1, q: 1 }, { id: 2, q: 5 }] });
  assert.equal((whole(held) as { hp: number }).hp, 40, 'what was held is not changed: a batch can carry the same question twice');
});

test('a big thing in pieces: all of them the first time, then the changed ones, named by number', () => {
  let held = mergeParts(null, first)!;
  held = mergeParts(held, { c: { character: ['ccccccc', [['.gold', '1111111', 6], ['.level', '2222222', 3], ['.note', '3333333', 'x']], [], 3] } })!;
  assert.deepEqual((whole(held) as any).character, { gold: 6, level: 3, note: 'x' });
  assert.equal(heldHashes(held).character, 'ccccccc' + '1111111' + '2222222' + '3333333');
  // .gold is new, piece 2 (.note) is gone, .mount came
  held = mergeParts(held, { c: { character: ['ddddddd', [['.gold', '4444444', 7], ['.mount', '5555555', { id: 'pony' }]], [0, 2], 3] } })!;
  assert.deepEqual((whole(held) as any).character, { gold: 7, level: 3, mount: { id: 'pony' } });
  assert.equal(heldHashes(held).character, 'ddddddd' + '4444444' + '2222222' + '5555555', 'a piece that is there again keeps its place');
});

test('a list of rows: a new row, a changed one, a gone one, another order, a big field of its own', () => {
  let held = mergeParts(null, first)!;
  held = mergeParts(held, { c: { bag: ['eeeeeee', [['#', '1111111', ['1', '2']], ['#1', '2222222', { id: 1, q: 1 }], ['#2', '3333333', { id: 2, q: 5 }], ['#2 item', '4444444', { big: true }]], [], 4] } })!;
  assert.deepEqual((whole(held) as any).bag, [{ id: 1, q: 1 }, { id: 2, q: 5, item: { big: true } }]);
  held = mergeParts(held, { c: { bag: ['fffffff', [['#', '5555555', ['3', '2']], ['#3', '6666666', { id: 3, q: 9 }]], [0, 1], 4] } })!;
  assert.deepEqual((whole(held) as any).bag, [{ id: 3, q: 9 }, { id: 2, q: 5, item: { big: true } }]);
  held = mergeParts(held, { c: { bag: ['ggggggg', [['#', '7777777', []]], [0, 1, 2, 3], 1] } })!;
  assert.deepEqual((whole(held) as any).bag, []);
});

test('an answer that is a list by itself', () => {
  let held = mergeParts(null, { z: 1, c: { '': ['aaaaaaa', [{ id: 1 }]] } })!;
  assert.deepEqual(whole(held), [{ id: 1 }]);
  held = mergeParts(held, { c: { '': ['bbbbbbb', [['#', '1111111', ['2', '1']], ['#1', '2222222', { id: 1 }], ['#2', '3333333', { id: 2 }]], [], 3] } })!;
  assert.deepEqual(whole(held), [{ id: 2 }, { id: 1 }]);
  assert.deepEqual(whole(new Map()), {}, 'nothing at all is an empty object, not a list');
});

test('pieces that do not add up are not believed', () => {
  const held = mergeParts(null, first)!;
  // the server thought we hold three pieces of it
  assert.equal(mergeParts(held, { c: { character: ['ccccccc', [['.gold', '1111111', 6]], [0], 3] } }), null);
});

test('whoever is told that this is everything forgets the rest', () => {
  const held = mergeParts(null, first)!;
  assert.deepEqual(whole(mergeParts(held, { z: 1, c: { hp: 1 } })!), { hp: 1 });
});
