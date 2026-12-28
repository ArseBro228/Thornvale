// v0.40.9: what the "Next step" card picks (src/lib/nextpick.ts), and the story it follows (src/lib/storyline.ts).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { careFor, courtLeads, huntOrder, lightestFirst, medicineFor, nearestPlace, offered, villageTab } from '../../src/lib/nextpick.ts';

test('a quest that can be taken now goes before one that waits for a level', () => {
  const four = { id: 'first_sunreach_4', min_level: 10 }, two = { id: 'first_sunreach_2', min_level: 6 };
  assert.equal(offered([four, two], 6), two);
  assert.equal(offered([four, two], 10), four, 'in the order of the story when both are open');
  assert.equal(offered([four], 6), four, 'nothing open: the next one, with its level');
  assert.equal(offered([], 6), undefined);
});

test('rest is advised only where wounds close', () => {
  const body = { hp: 36, max: 331, regen: 1, tick: 0 };
  assert.deepEqual(careFor(body), { kind: 'rest', secs: 95 });
  assert.equal(careFor({ ...body, hp: 220 }), null, 'fit enough');
  assert.deepEqual(careFor({ ...body, regen: 0, tick: 0.02 }), { kind: 'dark' }, 'night beyond the hearth-light');
  assert.deepEqual(careFor({ ...body, regen: 0.4, tick: 0.02 }), { kind: 'dark' }, 'the dark takes more than comes back');
  assert.equal(careFor({ ...body, regen: 0.5, tick: 0.002 })?.kind, 'rest', 'by day out there: slower');
  assert.deepEqual(careFor({ ...body, regen: 0, tick: 0 }), { kind: 'dark' }, 'a ward holds the dark off, but heals nothing');
});

test('the court leads in its own city; a finished task also from the field at the gate', () => {
  assert.equal(courtLeads(true, false, 8), true);
  assert.equal(courtLeads(false, false, 50), false, 'whoever has gone hunting is not called back for a new task');
  assert.equal(courtLeads(false, true, 50), true);
  assert.equal(courtLeads(false, true, 2280), false);
  assert.equal(courtLeads(false, true, null), false);
});

test('the nearest board: a village on the way goes before the city, own lands before a crown\'s, and the last steps count', () => {
  type Place = { id: string; road: number | null; own: boolean; in: number };
  const city: Place = { id: 'city', road: 2400, own: true, in: 60 }, village: Place = { id: 'village', road: 900, own: true, in: 200 };
  const foreign: Place = { id: 'foreign', road: 300, own: false, in: 0 }, isle: Place = { id: 'isle', road: null, own: true, in: 0 };
  const asked: string[] = [];
  const pick = (...list: Place[]) => nearestPlace(list, (x) => x.road, (x) => x.own, (x) => { asked.push(x.id); return x.road! + x.in; })?.id;
  assert.equal(pick(city, village, foreign, isle), 'village');
  assert.deepEqual(asked, ['village'], 'the paths inside a land are asked for where the roads do not decide');
  assert.equal(pick(foreign, isle), 'foreign', 'better a foreign one than none');
  assert.equal(pick(isle), undefined);
  assert.equal(pick(), undefined);
  assert.equal(pick(village, { id: 'gate', road: 1000, own: true, in: 10 }), 'gate', 'a little further by road, but nearer in all');
});

test('a village opens with its board while there is something to do at it, and with the post for whoever brings goods', () => {
  assert.equal(villageTab({ ready: false, goods: false, open: true }), 'board');
  assert.equal(villageTab({ ready: false, goods: false, open: false }), 'main');
  assert.equal(villageTab({ ready: false, goods: true, open: true }), 'main');
  assert.equal(villageTab({ ready: true, goods: true, open: false }), 'board', 'a bounty that is done comes first');
});

test('tending wounds: the smallest medicine that closes the wound, else the strongest', () => {
  const bag = [{ id: 'salve', heal_pct: 0.5 }, { id: 'oil', heal_pct: 0 }, { id: 'bandage', heal_pct: 0.3 }];
  assert.equal(medicineFor(bag, 0.25)?.id, 'bandage');
  assert.equal(medicineFor(bag, 0.45)?.id, 'salve');
  assert.equal(medicineFor(bag, 0.9)?.id, 'salve');
  assert.equal(medicineFor([bag[1]], 0.9), undefined, 'what does not heal is no medicine');
});

test('Auto-Battle is a part of the story, right after Millbrook', () => {
  const src = readFileSync('src/lib/storyline.ts', 'utf8');
  const main = [...src.matchAll(/^ {2}(story_\w+): \{ chapter: \d, main: true/gm)].map((m) => m[1]);
  assert.equal(main[main.indexOf('story_mill') + 1], 'story_auto');
  assert.equal(main[main.indexOf('story_auto') + 1], 'story_teller');
});

test('the classes for a first hero are on the list of all classes', () => {
  const src = readFileSync('src/lib/classinfo.ts', 'utf8');
  const list = (name: string) => [...src.match(new RegExp(`export const ${name}: ClassId\\[\\] = \\[(.*?)\\]`))![1].matchAll(/'(\w+)'/g)].map((m) => m[1]);
  const first = list('FIRST_CLASSES'), all = list('CLASS_ORDER');
  assert.equal(first.length, 4);
  for (const c of first) assert.ok(all.includes(c), c);
  assert.equal(all.length, 15);
});

test('a hunting place at the gate goes before one hours away, not before one next door that pays in full', () => {
  const gate = 120, hour = 3600;
  assert.ok(huntOrder(gate, 1) < huntOrder(gate, 2), 'equally near: the one closer to the hero\'s level');
  assert.ok(huntOrder(gate, 3) < huntOrder(hour, 0) && huntOrder(gate, 4) < huntOrder(hour, 0));
  assert.ok(huntOrder(900, 0) < huntOrder(gate, 3), 'a quarter of an hour for full pay');
  assert.ok(huntOrder(2400, 0) < huntOrder(gate, 4), 'forty minutes instead of little more than half the pay');
});

test('a board of notices: the one that suits best first, between equals the lower level, and each is weighed once', () => {
  const board = Array.from({ length: 60 }, (_, i) => ({ id: i, far: (i * 37) % 20, min_level: (i * 7) % 11 }));
  let asked = 0;
  const first = lightestFirst(board, (q) => { asked++; return q.far; }, (a, b) => a.min_level - b.min_level);
  assert.equal(asked, board.length, 'a weight looks at every road there is: once for a notice, not once for a comparison');
  assert.deepEqual(first.map((q) => q.id), [...board].sort((a, b) => a.far - b.far || a.min_level - b.min_level).map((q) => q.id));
  assert.equal(board[1].id, 1, 'the board itself stays as it is');
});
