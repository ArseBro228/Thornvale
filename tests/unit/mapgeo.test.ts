// The world map's geometry is the longest piece of work of a first visit, so it is written to be fast. These tests hold it to what the
// plain way gives: the same cells, and every tree and hill on the spot where players know it.
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { test } from 'node:test';
import { cells, cellsNear, circleOutline, inside, insideOf, rng, type Pt } from '../../src/lib/mapgeo.ts';
import { moduleOf } from './module.ts';

/** `n` places at least `gap` apart in a round world of radius `r`. */
function sitesOf(n: number, r: number, gap: number, seed: number): Pt[] {
  const roll = rng(seed), out: Pt[] = [];
  for (let k = 0; out.length < n && k < n * 200; k++) {
    const p: Pt = [(roll() * 2 - 1) * r, (roll() * 2 - 1) * r];
    if (Math.hypot(...p) < r * 0.98 && out.every((q) => Math.hypot(q[0] - p[0], q[1] - p[1]) >= gap)) out.push(p);
  }
  return out;
}
/** The corners of a polygon without those that sit on top of each other, from the top left one on. */
const corners = (poly: Pt[]) => {
  const own = poly.filter((p, i) => i === poly.findIndex((q) => Math.hypot(p[0] - q[0], p[1] - q[1]) < 1e-3));
  return own.map((p) => p.map((v) => Math.round(v * 100) / 100)).sort((a, b) => a[0] - b[0] || a[1] - b[1]);
};

test('a cell cut by its near neighbours only is the cell cut by everybody', () => {
  for (const seed of [1, 2, 3, 4]) {
    const sites = sitesOf(140, 1000, 90, seed), outline = circleOutline(0, 0, 1000, 48);
    const plain = cells(sites, outline), near = cellsNear(sites, outline, 420);
    sites.forEach((_, i) => {
      const a = corners(near[i].poly), b = corners(plain[i]);
      assert.equal(a.length, b.length, `world ${seed}, place ${i}: ${a.length} corners instead of ${b.length}`);
      a.forEach((p, k) => assert.ok(Math.hypot(p[0] - b[k][0], p[1] - b[k][1]) < 0.05, `world ${seed}, place ${i}, corner ${k}`));
      // Each edge names the place across it: both ends are as far from it as from this one.
      near[i].across.forEach((j, k) => {
        if (j === -1) return;
        for (const p of [near[i].poly[k], near[i].poly[(k + 1) % near[i].poly.length]])
          assert.ok(Math.abs(Math.hypot(p[0] - sites[i][0], p[1] - sites[i][1]) - Math.hypot(p[0] - sites[j][0], p[1] - sites[j][1])) < 1e-6);
      });
    });
  }
});

test('one polygon asked many times answers like the plain question', () => {
  const roll = rng(9);
  for (let n = 0; n < 60; n++) {
    const poly: Pt[] = Array.from({ length: 3 + Math.floor(roll() * 9) }, () => [Math.round(roll() * 20), Math.round(roll() * 20)]);
    const within = insideOf(poly);
    // Whole numbers on purpose: points that lie exactly on a corner or an edge must answer the same too.
    for (let x = -1; x <= 21; x++) for (let y = -1; y <= 21; y++) assert.equal(within(x, y), inside([x, y], poly), `${JSON.stringify(poly)} at ${x},${y}`);
  }
});

test('trees, hills and landmarks stand where they stood', async () => {
  const { place } = await moduleOf(
    `import { terrainSymbols } from './mapterrain';
     import { cellsNear, circleOutline, wobblyPath } from './mapgeo';
     export const place = (sites: [number, number][], kinds: string[], step: number, reach: number) => {
       const outline = circleOutline(0, 0, reach * step);
       const cs = cellsNear(sites.map(([x, y]) => [x * step, y * step] as [number, number]), outline, 4 * step);
       const lands = sites.map(([x, y], i) => ({
         r: { id: kinds[i] === 'sea' ? '~sea' + i : 'land' + i, x, y, terrain: kinds[i] === 'sea' ? 'coast' : kinds[i], water: kinds[i] === 'sea' } as any,
         poly: cs[i].poly, d: wobblyPath(cs[i].poly, 7),
       }));
       const b = reach * step;
       return { d: lands.map((l) => l.d), syms: terrainSymbols(lands, outline, { x0: -b, y0: -b, w: 2 * b, h: 2 * b }, step) };
     };`,
    /\/(mapterrain|mapgeo)\.ts$/,
    { geoCached: (_n: string, _k: string, compute: () => unknown) => compute(), hashOf: () => 'x' },
  );
  const kinds = ['meadow', 'fen', 'highland', 'ash', 'wither', 'mountain', 'fog', 'fungal', 'coast', 'volcano', 'desert', 'ice', 'cavern', 'storm', 'crystal', 'sea', 'sea', 'sea'];
  const sites = sitesOf(150, 9, 1, 21), got = place(sites, sites.map((_, i) => kinds[i % kinds.length]), 150, 10);
  const at = got.syms.map((s: { k: string; x: number; y: number; s: number; f: boolean }) => `${s.k} ${s.x.toFixed(1)} ${s.y.toFixed(1)} ${s.s.toFixed(2)} ${s.f}`);
  const print = createHash('md5').update([...got.d, ...at].join('\n')).digest('hex').slice(0, 12);
  // The fingerprint of 150 lands of all kinds. Changing it moves drawings on everybody's map: do it on purpose, then write the new one here.
  assert.equal(`${got.syms.length} ${print}`, '2036 e9b34ca2e89e');
});
