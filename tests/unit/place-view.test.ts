// v0.42.1: which monster has the gold button, and how the map keeps your place out from under the chat (src/lib/placeview.ts).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { clearOf, goldFight } from '../../src/lib/placeview.ts';

const m = (id: string, level: number, kind = 'normal') => ({ id, level, kind }) as any;
const strongest = (l: any[]) => [...l].sort((a, b) => b.level - a.level)[0];
const on = (o: object = {}) => ({ ready: () => true, asked: () => false, best: strongest, ...o });
const ground = [m('wolf', 42), m('bear', 44), m('lurker', 45, 'aggressive'), m('king', 48, 'boss')];

test('one gold button: the monster a quest asks for comes before the fair one', () => {
  assert.equal(goldFight(ground, 45, on()), 'bear');
  assert.equal(goldFight(ground, 45, on({ asked: (x: any) => x.id === 'wolf' })), 'wolf');
  assert.equal(goldFight(ground, 45, on({ asked: (x: any) => x.id === 'king' })), 'king', 'a boss too, when a quest wants it');
});

test('never one that cannot be fought, nobody hunts an ambusher, and none is gold where all are far too strong', () => {
  assert.equal(goldFight(ground, 45, on({ asked: (x: any) => x.id === 'king', ready: (x: any) => x.id !== 'king' })), 'bear', 'the boss is not back yet');
  assert.equal(goldFight(ground, 45, on({ asked: (x: any) => x.id === 'lurker' })), 'bear');
  assert.equal(goldFight(ground, 41, on()), 'wolf', 'up to two levels above');
  assert.equal(goldFight(ground, 20, on()), null);
  assert.equal(goldFight([], 45, on()), null);
});

const map = { w: 840, h: 760 }, dock = { w: 350, h: 300 };
/** Where a point of the map stands on the screen. */
const seen = (c: any, p: number[]) => [(p[0] - c.x) * c.z + map.w / 2, (p[1] - c.y) * c.z + map.h / 2];

test('a place under the chat is brought out of it, along the shorter way, and the zoom stays', () => {
  const to = { x: 1000, y: 1000, z: 2 };
  // near the right edge of the chat: a little to the right
  let p = [1000 + (330 - 420) / 2, 1000 + (700 - 380) / 2], c = clearOf(to, p, map, dock);
  assert.deepEqual([c.y, c.z], [to.y, to.z]);
  assert.ok(seen(c, p)[0] >= dock.w + 40, String(seen(c, p)));
  // near its upper edge: a little up
  p = [1000 + (60 - 420) / 2, 1000 + (480 - 380) / 2]; c = clearOf(to, p, map, dock);
  assert.deepEqual([c.x, c.z], [to.x, to.z]);
  assert.ok(seen(c, p)[1] <= map.h - dock.h - 60, String(seen(c, p)));
});

test('a place in the open does not move the map, and without a chat nothing does', () => {
  const to = { x: 1000, y: 1000, z: 2 }, under = [1000 + (100 - 420) / 2, 1000 + (700 - 380) / 2];
  assert.equal(clearOf(to, [1000, 1000], map, dock), to);
  assert.equal(clearOf(to, [1100, 1150], map, dock), to, 'beside the chat');
  assert.equal(clearOf(to, under, map, { w: 0, h: 0 }), to);
});
