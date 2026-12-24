// v0.40.8: the others of a party in a fight (src/lib/mates.ts): who is shown first, what sign stands for what, where they stand in the picture.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { SHOWN, columns, doing, hpPart, isLow, isReady, nameStep, ranks, shortList, wideColumns, worstFirst } from '../../src/lib/mates.ts';

const hero = (id: string, hp: number, more: object = {}) => ({ character_id: id, hp, max_hp: 100, status: 'active' as const, done: false, guarding: false, ...more });

test('the ones worst off come first, the fallen last, equals in their own order', () => {
  const all = [hero('a', 100), hero('b', 20), hero('c', 0, { status: 'lost' }), hero('d', 60), hero('e', 100), hero('f', 5)];
  assert.deepEqual(worstFirst(all), ['f', 'b', 'd', 'a', 'e', 'c']);
});

test('inside a turn a tile keeps its place, only the aimed hero is pinned first', () => {
  const all = Array.from({ length: 9 }, (_, i) => hero(`h${i}`, 10 + i * 10));
  const order = worstFirst(all);
  all[8].hp = 1;                                    // wounded in the middle of the turn: the order asked for at its start stays
  assert.deepEqual(shortList(all, order, null).map((h) => h.character_id), ['h0', 'h1', 'h2', 'h3', 'h4']);
  assert.deepEqual(shortList(all, order, 'h8').map((h) => h.character_id), ['h8', 'h0', 'h1', 'h2', 'h3']);
  assert.deepEqual(shortList(all, worstFirst(all), null).map((h) => h.character_id)[0], 'h8', 'the next turn sorts anew');
  assert.equal(shortList(all, order, null).length, SHOWN - 1);
  assert.equal(shortList([...all, hero('new', 1)], order, null).some((h) => h.character_id === 'new'), false, 'a newcomer waits for the next turn');
});

test('one sign for each: the fallen and those who left before anything else, then who is away', () => {
  assert.equal(doing(hero('a', 0, { status: 'lost', done: true })), 'fallen');
  assert.equal(doing(hero('a', 9, { status: 'fled' })), 'left');
  assert.equal(doing(hero('a', 9, { away: true, done: true, guarding: true })), 'away');
  assert.equal(doing(hero('a', 9, { gh: true, done: true })), 'ghost');
  assert.equal(doing(hero('a', 9, { guarding: true, done: true })), 'guard');
  assert.equal(doing(hero('a', 9, { done: true })), 'ready');
  assert.equal(doing(hero('a', 9)), 'thinking');
});

test('health: low from 35% down, never for the fallen; no division by nothing', () => {
  assert.equal(isLow(hero('a', 35)), true);
  assert.equal(isLow(hero('a', 36)), false);
  assert.equal(isLow(hero('a', 0, { status: 'lost' })), false);
  assert.equal(hpPart(hero('a', 5, { max_hp: 0 })), 1);
  assert.equal(hpPart(hero('a', 150)), 1);
  assert.equal(isReady(hero('a', 5, { status: 'lost', done: true })), false);
});

test('columns: never more than three on a phone; one to seven on a wide screen, and no more than three rows for nineteen', () => {
  assert.deepEqual([1, 2, 3, 4, 5, 6].map(columns), [1, 2, 3, 2, 3, 3]);
  for (let n = 1; n <= 19; n++) assert.ok(Math.ceil(n / wideColumns(n)) <= 3, `${n}`);
  assert.deepEqual(['Bo', 'Fgtcorwinna', 'Maximilianusrex'].map(nameStep), [0, 1, 2]);
});

test('the ranks behind: nobody twice in one place, all left of the foe, the further back the smaller', () => {
  const r = ranks(16, 27);
  assert.equal(r.length, 16);
  assert.equal(new Set(r.map((x) => `${x.left}|${x.bottom}`)).size, 16);
  assert.ok(r.every((x) => x.left >= 3 && x.left <= 58));
  assert.ok(r[8].bottom > r[0].bottom && r[8].tall < r[0].tall);
  assert.deepEqual(ranks(0, 27), []);
});
