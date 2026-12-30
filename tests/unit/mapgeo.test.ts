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

test('the shapes of a world of all kinds of country are the ones kept on the devices', async () => {
  const { layOf, laidOut, bordersOf, worldOf, washOf, polysOf, SHAPES, SYM_KINDS } = await moduleOf(
    `export { layOf, polysOf, SHAPES } from './maplay'; export { laidOut, bordersOf, worldOf, washOf } from './mapshapes'; export { SYM_KINDS } from './mapterrain';`,
    /\/(maplay|mapshapes|mapplace|mapterrain|mapgeo)\.ts$/, { hashOf: (s: string) => s },
  );
  const kinds = ['meadow', 'fen', 'highland', 'ash', 'wither', 'mountain', 'fog', 'fungal', 'coast', 'volcano', 'desert', 'ice', 'cavern', 'storm', 'crystal'];
  const step = 120, world = 12, e = (world + 0.5) * step;
  const lands = sitesOf(110, 8, 1, 21).map(([x, y], i) => ({
    id: `land${i}`, x, y, terrain: kinds[i % kinds.length], water: i % 37 === 36, parent: i % 5 ? null : 'land0', side: x > 3 ? 'east' : null, realm: y > 2 ? 'guild:1' : y < -5 ? 'hero:2' : null, far: i === 7, sunless: x < -5,
  }));
  const lay = layOf({ step, box: { x0: -e, y0: -e, w: 2 * e, h: 2 * e }, outline: circleOutline(0, 0, world * step), sea: { disc: 6, world }, lands, realms: [{ key: 'guild:1', title: 'Lands of Dawn' }, { key: 'hero:2', title: 'Realm of the Moth' }] });
  const laid = laidOut(lay), borders = bordersOf(lay), tiles = worldOf(lay, SYM_KINDS);
  assert.equal(polysOf(laid).length, lands.length);
  // Something of everything: sea, coasts, drawings, a named realm, a kingdom.
  const some = { sea: laid.sea.length, coast: tiles.coast.length, drawings: tiles.syms.length / 5, named: borders.realms.filter((r: { shown: boolean }) => r.shown).length, border: borders.kingdoms[0].edges.length };
  assert.ok(Object.values(some).every((n) => n > 0) && some.drawings > 500 && some.coast > 10, JSON.stringify(some));
  const flat = (v: unknown): string => (typeof v === 'number' ? v.toFixed(1) : Array.isArray(v) || ArrayBuffer.isView(v) ? Array.from(v as unknown as unknown[], flat).join() : v && typeof v === 'object' ? Object.values(v).map(flat).join(';') : String(v));
  const print = createHash('md5').update([flat(laid), flat(borders), flat(tiles), washOf(lay)].join('|')).digest('hex').slice(0, 12);
  // Changed on purpose? Then raise SHAPES in maplay.ts, so that no device goes on with its old map, and write both here.
  assert.equal(`${SHAPES} ${print}`, '2 4e6c2a870395');
  // What is kept is found again under the same names, and only then.
  assert.equal(layOf({ ...lay }).key, lay.key);
  assert.notEqual(layOf({ ...lay, lands: lands.map((l, i) => (i ? l : { ...l, x: l.x + 0.1 })) }).key, lay.key);
  const taken = layOf({ ...lay, lands: lands.map((l, i) => (i ? l : { ...l, realm: 'guild:9' })) });
  assert.equal(taken.key, lay.key);
  assert.notEqual(taken.borders, lay.borders);
});
