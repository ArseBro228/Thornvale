// The class card as one line in the dock of a phone (src/lib/classline.ts): the meter, and only what can be done now, each deed on its own side.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { moduleOf } from './module.ts';

const say = (t: string, v: unknown[] = []) => t.replace(/\{(\d)\}/g, (_, i) => String(v[i]));
const { classLine } = await moduleOf(`export { classLine } from './classline.ts';`, /src\/lib\/[a-z]+\.ts$/, {
  __t: say, trObj: (o: unknown) => o, plural: (n: number, one: string, many: string) => `${n} ${n === 1 ? one : many}`,
});
const ask = (cm: object, more: object = {}) => ({
  cm, turn: 5, level: 40, mana: 200, hp: 900, max: 1000, healPow: 0, kit: [], why: () => '', cd: () => 0, known: [], oaths: [], mine: [], ready: () => true, cs: null, banner: null, bannerMine: false, pets: null, allies: 0, omen: null, ...more,
});
const acts = (l: { acts: { side: number; go: string }[] }) => Object.fromEntries(l.acts.map((a) => [a.side, a.go]));

test('a class without a card has no line', () => { assert.equal(classLine(ask({ k: 'grit', n: 3 })), null); });

test('the boiler offers its valve from 3 Pressure and warns before it bursts', () => {
  const kit = [{ id: 'vent', name: 'Vent the Boiler', mult: 0.5, fx: { vent: 1 } }];
  assert.deepEqual(acts(classLine(ask({ k: 'steam', c: 'artificer', n: 2 }, { kit }))), {});
  const l = classLine(ask({ k: 'steam', c: 'artificer', n: 8 }, { kit }));
  assert.deepEqual([l.count, l.late, l.acts[0].hot, acts(l)], ['8/10', true, true, { 0: 'skill:vent' }]);
});

test('a Marshal strikes when nothing is announced and raises the shields when a blow is coming; one order a turn', () => {
  const cm = { k: 'plan', c: 'marshal', n: 3, pl: 'sga', ps: 1 };
  assert.deepEqual(acts(classLine(ask(cm))), { 0: 'order:strike@me' });
  assert.deepEqual(acts(classLine(ask(cm, { pets: 'Wolf' }))), { 0: 'order:strike@pet' });
  assert.deepEqual(acts(classLine(ask(cm, { omen: 'Crushing blow' }))), { 0: 'order:shields' });
  const given = classLine(ask({ ...cm, og: 5 }));
  assert.deepEqual([acts(given), Object.keys(given.keys)], [{}, []]);
});

test('an Hourkeeper is offered the turn that is worth its Sand, and the keys take back any that can be', () => {
  const cm = { k: 'past', c: 'hourkeeper', n: 4, hh: [] as unknown[] };
  assert.deepEqual(acts(classLine(ask(cm))), {});
  assert.match(classLine(ask(cm)).count, /^4\/6$/);
});

test('an Augur foretells from the whole card: the button opens it', () => {
  const hand = [{ id: 'a', name: 'A', mult: 1, mana: 10, fx: {} }];
  const l = classLine(ask({ k: 'doom', c: 'augur', n: 1, hd: ['a'], aw: [] }, { mine: hand }));
  assert.deepEqual([acts(l), l.keys.C], [{ 1: 'open' }, 'open']);
});

test('no line ever offers two things on one side', () => {
  const kit = [{ id: 'step', name: 'Tear Loose', fx: { tear: 1 } }, { id: 'side', name: 'Side by Side', fx: { side: 1 } }, { id: 'shoal', name: 'The Sea Steps Back', fx: { shoal: 1 } }];
  for (const cm of [{ c: 'deathless', k: 'breath', wk: 2 }, { k: 'souls', a: 'd', oh: 500, n: 3 }, { c: 'tidecaller', k: 'beach', wa: 'l', n: 5, bc: ['bell', 'net'], bt: 2 }]) {
    const l = classLine(ask(cm, { kit })), sides = l.acts.map((a: { side: number }) => a.side);
    assert.equal(new Set(sides).size, sides.length);
    assert.ok(sides.length <= 2);
  }
});
