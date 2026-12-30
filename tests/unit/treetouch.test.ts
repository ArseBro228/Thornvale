// The skill tree is one painting (v0.45.2): which node the mouse or a finger means is worked out, and so is what the Tab key goes through.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { moduleOf } from './module.ts';

const { mapTree, sceneOf, nodeAt, namedIn, rimsOf } = await moduleOf(`export * from './treedraw'; export { mapTree } from './treeart';`,
  /src\/lib\/(treedraw|treeart|treespace|crowns|crests|whenfx|classinfo|types)\.ts$/);

const node = (id: string, kind: string, x: number, y: number, links: string[] = [], more = {}) =>
  ({ id, kind, x, y, links, name: id, class: 'web', effects: {}, tags: [], sort: 0, req_level: 1, ...more });
/** A crest, the way out from it, a fork, a small node, and a circle far out behind the fog. */
const nodes = [
  node('start', 'start', 0, -1300, [], { start_class: 'warden' }), node('bead', 'travel', 0, -1450, ['start']), node('named', 'notable', 0, -1600, ['bead']),
  node('left', 'fork', 300, -1600, ['named'], { fork: 'f' }), node('right', 'fork', 352, -1600, ['named'], { fork: 'f', sort: 1 }), node('gem', 'minor', -300, -1600, ['named']),
  ...Array.from({ length: 6 }, (_, i) => node(`out${i}`, 'notable', 0, -1900 - i * 300, [i ? `out${i - 1}` : 'named'])), node('edge', 'keystone', 0, -4000, ['out5']),
];
const map = mapTree('web', nodes, [], 'warden'), scene = sceneOf(map, { cls: 'warden', specs: [], name: (p: any) => p.name, closed: () => false });
const all = new Set<number>(map.fog), shut = new Set<number>();

test('the middle of a node is that node, from close by and from far away', () => {
  for (const z of [0.05, 0.12, 0.3, 0.42, 1.3]) for (const id of ['start', 'named', 'gem', 'out3', 'edge']) {
    const { x, y } = map.at[id];
    assert.equal(nodeAt(scene, { x, y, z }, all, 0, 0), id, `${id} at ${z}`);
    assert.equal(nodeAt(scene, { x: x - 200 / z, y: y + 90 / z, z }, all, 200, -90), id, `${id} at ${z}, beside the middle of the window`);
  }
});

test('nothing is touched where nothing is, and a finger reaches a little further than the mouse', () => {
  const { x, y } = map.at.gem, eye = { x, y, z: 1 };   // a small node: 19 units and 12 around them
  assert.equal(nodeAt(scene, eye, all, 0, 34), null);
  assert.equal(nodeAt(scene, eye, all, 0, 34, 6), 'gem');
  assert.equal(nodeAt(scene, { x: 2500, y: 0, z: 0.42 }, all, 0, 0), null);
});

test('the halves of a fork move apart when they are drawn bigger, and are touched where they are drawn', () => {
  const a = map.at.left, b = map.at.right, mid = { x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 }, z = 0.28;
  for (const [id, side] of [['left', -1], ['right', 1]] as const) assert.equal(nodeAt(scene, { ...mid, z }, all, side * (Math.abs(b.x - a.x) / 2) * 1.07 * z, 0), id);
});

test('what lies in the fog can be neither touched nor reached with the Tab key', () => {
  assert.ok(map.sec.edge >= 0, 'the edge lies in the fog');
  const { x, y } = map.at.edge, eye = { x, y, z: 0.42 };
  assert.equal(nodeAt(scene, eye, shut, 0, 0), null);
  assert.deepEqual(namedIn(scene, eye, shut, 400, 300), []);
  assert.deepEqual(namedIn(scene, eye, all, 400, 300).map((q: any) => q.id), ['edge']);
});

test('the Tab key goes through the named nodes in sight, from the middle on', () => {
  const { x, y } = map.at.named, l = namedIn(scene, { x, y, z: 0.42 }, all, 1000, 700).map((q: any) => q.id);
  assert.equal(l[0], 'named');
  assert.ok(l.includes('left') && l.includes('start'), l.join());
  assert.ok(!l.includes('gem') && !l.includes('bead'), 'small nodes have no name');
});

test('what can be learned now has a rim, unless it already wears another', () => {
  const eye = { ...map.at.named, z: 0.42, dpr: 1, wide: 1000, rough: false }, now = { open: new Set(['left', 'right', 'gem', 'named']), route: new Set(['right']), selected: 'gem', lit: null, fog: all };
  assert.equal(rimsOf(scene, eye, now).length, 2);
  assert.equal(rimsOf(scene, { ...eye, z: 0.1 }, now).length, 0, 'from far away nothing breathes');
  const [rim] = rimsOf(scene, eye, { ...now, open: new Set(['named']) });
  assert.deepEqual([Math.round(rim.x), Math.round(rim.y), Math.round(rim.r)], [0, 0, Math.round(48 * 0.42)]);
});
