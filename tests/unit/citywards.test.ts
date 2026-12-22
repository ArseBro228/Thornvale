import { test } from 'node:test';
import assert from 'node:assert/strict';
import { fileURLToPath } from 'node:url';
import { build } from 'esbuild';

// plots.ts imports its neighbours without an extension, as Vite wants it: bundle it for Node.
const out = await build({ entryPoints: [fileURLToPath(new URL('../../src/lib/plots.ts', import.meta.url))], bundle: true, write: false, format: 'esm' });
const { cityWards, plotOutline, plotPolys } = (await import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].contents).toString('base64')}`)) as typeof import('../../src/lib/plots.ts');

type P = [number, number];
const inside = (p: P, poly: P[]) => {
  let c = false;
  for (let i = 0, j = poly.length - 1; i < poly.length; j = i++)
    if (poly[i][1] > p[1] !== poly[j][1] > p[1] && p[0] < ((poly[j][0] - poly[i][0]) * (p[1] - poly[i][1])) / (poly[j][1] - poly[i][1]) + poly[i][0]) c = !c;
  return c;
};

test('every city has four wards, in the same places, each big enough to hit', () => {
  for (let id = 1; id <= 200; id++) {
    const R = 25, wards = cityWards(plotOutline('city', R, id * 7919 + 17), R, id);
    assert.equal(wards.length, 4);
    wards.forEach((w, i) => {
      // South-east, south-west, north-west, north-east.
      assert.equal(w.c[0] > 0, i === 0 || i === 3, `city ${id}, ward ${i}`);
      assert.equal(w.c[1] > 0, i < 2, `city ${id}, ward ${i}`);
      assert.ok(w.r > R * 0.27, `city ${id}, ward ${i}: room for its sign (${w.r})`);
      assert.ok(inside(w.c, w.block) && inside(w.c, w.hit));
      for (let a = 0; a < 6.28; a += 0.4) assert.ok(inside([w.c[0] + Math.cos(a) * w.r * 0.9, w.c[1] + Math.sin(a) * w.r * 0.9], w.hit), `city ${id}, ward ${i}: the sign stands on its own ground`);
    });
    // No spot belongs to two wards, and the square in the middle to none.
    for (let x = -R; x <= R; x += 2.3) for (let y = -R; y <= R; y += 2.3) {
      const n = wards.filter((w) => inside([x, y], w.hit)).length;
      assert.ok(n <= 1, `city ${id}: ${x},${y}`);
      if (Math.hypot(x, y) < R * 0.18) assert.equal(n, 0);
    }
  }
});

test('a city squeezed between neighbours keeps four wards inside its own ground', () => {
  const sites = [{ id: 5, type: 'city', level: 8, x: 0, y: 0 }, { id: 6, type: 'city', level: 8, x: 42, y: 0 }, { id: 7, type: 'castle', level: 3, x: 0, y: 36 }];
  const poly = plotPolys(sites, []).get(5)!;
  for (const w of cityWards(poly, 31, 5)) {
    assert.ok(w.r > 3);
    assert.ok(inside(w.c, poly) && inside(w.c, w.block));
  }
});
