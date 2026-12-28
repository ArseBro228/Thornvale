// v0.42.2: the order of the quest log and the keys that walk along it (src/lib/questrows.ts).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { inStory, questOrder, stepRow, type QuestOrder } from '../../src/lib/questrows.ts';

const q = (id: string, o: Partial<QuestOrder>) => ({ id, o: { ready: false, story: false, secs: null, level: 1, ...o } });
const order = (...all: ReturnType<typeof q>[]) => questOrder(all, (x) => x.o).map((x) => x.id);

test('what can be handed in stands first, and of that what can be handed in right here', () => {
  assert.deepEqual(order(q('near', { secs: 5 }), q('far-ready', { ready: true, secs: 900 }), q('here-ready', { ready: true, secs: 0 }), q('story-ready', { ready: true, story: true, secs: 300 })),
    ['here-ready', 'story-ready', 'far-ready', 'near']);
});

test('then the story, however far it is, then whatever lies nearest', () => {
  assert.deepEqual(order(q('hour', { secs: 3600 }), q('no way', { secs: null }), q('minute', { secs: 60 }), q('story', { story: true, secs: 9000 }), q('here', { secs: 0 })),
    ['story', 'here', 'minute', 'hour', 'no way']);
  assert.deepEqual(order(q('thirty', { secs: 60, level: 30 }), q('ten', { secs: 60, level: 10 })), ['ten', 'thirty'], 'as near as each other: the lighter one');
});

test('the story is the one of a banner and the thread of the isle; errands and bounties are none', () => {
  const isle = { story_wreck: { main: true }, story_fish: { main: false } };
  assert.deepEqual(['first_valdremar_16', 'story_wreck', 'story_fish', 'land_kl_starmist'].map((id) => inStory(id, isle)), [true, true, false, false]);
});

test('the arrows walk along the list and stop at both ends', () => {
  assert.deepEqual([stepRow('ArrowDown', 0, 3), stepRow('ArrowDown', 2, 3), stepRow('ArrowUp', 0, 3), stepRow('End', 0, 3), stepRow('Home', 2, 3)], [1, 2, 0, 2, 0]);
  assert.equal(stepRow('Enter', 1, 3), null);
  assert.equal(stepRow('ArrowDown', -1, 0), null);
});
