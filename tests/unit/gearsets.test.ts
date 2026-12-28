// v0342: saved sets (src/lib/gearsets.svelte.ts) and feats (src/lib/feats.svelte.ts): what the pages say of the numbers the server sends.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { moduleOf } from './module.ts';

const words = { __t: Object.assign((k: string, v: unknown[] = []) => k.replace(/\{(\d)\}/g, (_, i) => String(v[+i])), { w: (n: number, a: string, b: string) => (n === 1 ? a : b) }),
  trObj: (o: unknown) => o, plural: (n: number, a: string, b: string) => `${n} ${n === 1 ? a : b}` };
const sets = await moduleOf(`export * from './gearsets.svelte.ts';`, /gearsets\.svelte\.ts$/, words);
const feats = await moduleOf(`export * from './feats.svelte.ts';`, /feats\.svelte\.ts$/, words);

const hunt = { no: 1, tag: null, gear: { head: { id: 1, name: 'Cap' }, ring1: { id: 2, name: 'Band' }, ring2: { id: 3, name: 'Band' } }, skills: [{ id: 'bash', name: 'Bash', s: ['swift'] }], belt: {} };
const on = (id: number, equip_slot: string) => ({ id, equip_slot, equipped: true }), off = (id: number) => ({ id, equip_slot: null, equipped: false });
const worn = [on(1, 'head'), on(2, 'ring1'), on(3, 'ring2')], skills = { bash: true, rally: false }, sigils = { bash: ['swift'] };

test('a set is "worn now" only when every piece, skill and Sigil is the same', () => {
  const is = (inv: unknown[], k: unknown = skills, g: unknown = sigils) => sets.isOn(hunt, inv, k, g);
  assert.ok(is(worn));
  assert.ok(is([...worn, on(9, 'tool_axe'), on(8, 'mount'), on(7, 'backpack'), on(6, 'camp_tent'), off(5)]), 'tools, mount and backpack stay on when a set has none');
  assert.ok(!is([on(1, 'head'), on(3, 'ring1'), on(2, 'ring2')]), 'the rings the other way round');
  assert.ok(!is([...worn, on(9, 'belt')]), 'something in a place the set leaves empty');
  assert.ok(!is([on(1, 'head'), on(2, 'ring1'), off(3)]), 'a piece in the bag');
  assert.ok(!is(worn, { bash: true, rally: true }), 'one skill more');
  assert.ok(!is(worn, skills, {}), 'without its Sigil');
});

test('what a set has lost, what it is called, and when two are the same', () => {
  assert.deepEqual(sets.lost(hunt, [on(1, 'head'), off(2)]), ['Band']);
  assert.equal(sets.setName(hunt), 'Hunt');
  assert.equal(sets.setName({ no: 1, tag: 'Bandit night' }), 'Bandit night');
  assert.equal(sets.setName({ no: 0, tag: null }), 'Before');
  assert.ok(sets.same(hunt, { ...hunt, no: 0, tag: 'x', gear: { ring2: hunt.gear.ring2, head: hunt.gear.head, ring1: hunt.gear.ring1 } }));
  assert.ok(!sets.same(hunt, { ...hunt, skills: [] }));
});

test('every reason why a piece is not on has its words', () => {
  const why = ['none', 'sigil', 'skill', 'gather', 'need', 'auction', 'home', 'bank', 'gone'];   // as they come: the lost piece is still named first
  const text = sets.missWords(why.map((w) => ({ name: 'Iron Band', w })));
  assert.equal(text.split(', ').length, 9);
  assert.ok(text.startsWith('Iron Band (no longer yours), ') && !/undefined/.test(text));
});

test('a feat: the way to its next step, seals that wait, and the title at the right step', () => {
  const d = (o: object) => ({ id: 'x', grp: 'hunt', name: '', title: '', at: 1, steps: [50, 250, 1000], n: 0, got: 0, sealed: 0, ...o });
  assert.equal(feats.wayTo(d({ n: 25 })), 0.5);
  assert.equal(feats.wayTo(d({ n: 150, got: 1 })), 0.5);
  assert.equal(feats.wayTo(d({ n: 5000, got: 3 })), 1);
  assert.equal(feats.wayTo(d({ n: 10, got: 2, sealed: 2 })), 0, 'the number fell, the seals stay');
  const list = [d({ got: 2, sealed: 1 }), d({ got: 3, sealed: 3 }), d({})];
  assert.deepEqual([feats.waiting(list), feats.sealed(list)], [1, 4]);
  assert.deepEqual([feats.hasTitle(d({ got: 1 })), feats.hasTitle(d({ got: 1, sealed: 1 })), feats.hasTitle(d({ sealed: 2, at: 3 }))], [false, true, false]);
});
