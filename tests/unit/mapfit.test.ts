import { test } from 'node:test';
import assert from 'node:assert/strict';
import { roomForNames, spanOf, tierFor, tilesIn, TIERS } from '../../src/lib/mapfit.ts';

const box = { x0: -1000, y0: -500, w: 5000, h: 3000 };

test('a map tile is never enlarged by more than a third, until the finest step', () => {
  for (let z = 0.03; z <= TIERS[TIERS.length - 1]; z *= 1.07) assert.ok(z / TIERS[tierFor(z)] <= 1.35, `at ${z}`);
  assert.equal(tierFor(50), TIERS.length - 1);
});

test('the tiles of a view cover it, stay on the map and start in the middle', () => {
  const v = { x0: 100, y0: 100, x1: 1700, y1: 1300 };
  for (let t = 0; t < TIERS.length; t++) {
    const s = spanOf(t), list = tilesIn(v, box, t);
    const has = (x: number, y: number) => list.some((a) => a.i === Math.floor((x - box.x0) / s) && a.j === Math.floor((y - box.y0) / s));
    for (const [x, y] of [[v.x0, v.y0], [v.x1, v.y0], [v.x0, v.y1], [v.x1, v.y1], [900, 700]]) assert.ok(has(x, y), `step ${t}`);
    const far = (a: { i: number; j: number }) => Math.hypot(box.x0 + (a.i + 0.5) * s - 900, box.y0 + (a.j + 0.5) * s - 700);
    assert.ok(far(list[0]) <= far(list[list.length - 1]));
  }
  assert.deepEqual(tilesIn({ x0: 9000, y0: 9000, x1: 9900, y1: 9900 }, box, 2), []);
  assert.equal(tilesIn({ x0: -1e6, y0: -1e6, x1: 1e6, y1: 1e6 }, box, 0).length, Math.ceil(box.w / spanOf(0)) * Math.ceil(box.h / spanOf(0)));
});

test('names never overlap, and the important ones win', () => {
  const at = (v: string, rank: number, x: number) => ({ v, rank, box: { x0: x, x1: x + 200, y0: 0, y1: 20 } });
  assert.deepEqual([...roomForNames([at('town', 1, 0), at('capital', 9, 150), at('far', 1, 400)])].sort(), ['capital', 'far']);
  // Boxes in different squares of the grid still see each other where they meet.
  const many = Array.from({ length: 200 }, (_, i) => ({ v: i, rank: i % 7, box: { x0: (i * 53) % 900, x1: ((i * 53) % 900) + 130, y0: (i * 29) % 600, y1: ((i * 29) % 600) + 25 } }));
  const kept = many.filter((m) => roomForNames(many).has(m.v)).map((m) => m.box);
  for (const a of kept) for (const b of kept) assert.ok(a === b || a.x0 >= b.x1 || b.x0 >= a.x1 || a.y0 >= b.y1 || b.y0 >= a.y1);
});
