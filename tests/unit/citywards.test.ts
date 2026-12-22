import { test } from 'node:test';
import assert from 'node:assert/strict';
import { fileURLToPath } from 'node:url';
import { build } from 'esbuild';

// plots.ts imports its neighbours without an extension, as Vite wants it: bundle it for Node.
const out = await build({ entryPoints: [fileURLToPath(new URL('../../src/lib/plots.ts', import.meta.url))], bundle: true, write: false, format: 'esm' });
const { cityWards, plotOutline, plotPolys, wardSeats } = (await import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].contents).toString('base64')}`)) as typeof import('../../src/lib/plots.ts');

type P = [number, number];
const inside = (p: P, poly: P[]) => {
  let c = false;
  for (let i = 0, j = poly.length - 1; i < poly.length; j = i++)
    if (poly[i][1] > p[1] !== poly[j][1] > p[1] && p[0] < ((poly[j][0] - poly[i][0]) * (p[1] - poly[i][1])) / (poly[j][1] - poly[i][1]) + poly[i][0]) c = !c;
  return c;
};

const RING = ['market', 'hall', 'masters', 'crafts'];
const seats = (...built: string[]) => { const w = wardSeats(built, RING); return { n: w.n, ...Object.fromEntries(w.seat) }; };

test('up to three sections keep their seats while the city grows; more sections get a ward each', () => {
  assert.deepEqual(seats(), { n: 3 });
  assert.deepEqual(seats('crafts'), { n: 3, crafts: 2 });
  assert.deepEqual(seats('crafts', 'market'), { n: 3, crafts: 2, market: 0 });
  assert.deepEqual(seats('hall', 'crafts', 'market'), { n: 3, crafts: 2, market: 0, hall: 1 });
  assert.deepEqual(seats('masters', 'crafts'), { n: 3, crafts: 2, masters: 0 });
  assert.deepEqual(seats('hall', 'crafts', 'market', 'masters'), { n: 4, market: 0, hall: 1, masters: 2, crafts: 3 });
  assert.deepEqual(seats('hall', 'crafts', 'harbour', 'market', 'temple', 'masters'), { n: 6, market: 0, hall: 1, masters: 2, harbour: 3, temple: 4, crafts: 5 });
});

test('a city has as many wards as asked for, none over another, each with room for its sign', () => {
  for (let n = 3; n <= 12; n++) for (let id = 1; id <= 40; id++) {
    const R = 25, wards = cityWards(plotOutline('city', R, id * 7919 + 17), R, id, n), at = `city ${id}, ${n} wards`;
    assert.equal(wards.length, n);
    for (const w of wards) {
      // With 12 wards a circle of 22 pixels still fits at the closest zoom (8).
      assert.ok(w.r * 8 >= 22, `${at}: ${w.r}`);
      assert.ok(inside(w.c, w.block) && inside(w.c, w.hit), at);
      for (let a = 0; a < 6.28; a += 0.4) assert.ok(inside([w.c[0] + Math.cos(a) * w.r * 0.9, w.c[1] + Math.sin(a) * w.r * 0.9], w.hit), `${at}: the sign stands on its own ground`);
    }
    // No spot belongs to two wards, and the square in the middle to none.
    for (let x = -R; x <= R; x += 2.3) for (let y = -R; y <= R; y += 2.3) {
      const hits = wards.filter((w) => inside([x, y], w.hit)).length;
      assert.ok(hits <= 1, `${at}: ${x},${y}`);
      if (Math.hypot(x, y) < R * 0.18) assert.equal(hits, 0, at);
    }
  }
});

test('a city squeezed between neighbours keeps its wards inside its own ground', () => {
  const sites = [{ id: 5, type: 'city', level: 8, x: 0, y: 0 }, { id: 6, type: 'city', level: 8, x: 42, y: 0 }, { id: 7, type: 'castle', level: 3, x: 0, y: 36 }];
  const poly = plotPolys(sites, []).get(5)!;
  for (const n of [3, 4, 6, 8]) for (const w of cityWards(poly, 31, 5, n)) {
    assert.ok(w.r > 2, `${n}: ${w.r}`);
    assert.ok(inside(w.c, poly) && inside(w.c, w.block));
  }
});
