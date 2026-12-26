// v0.41.6: when the city is fetched again (src/lib/citykey.ts).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { cityKey, followHero } from '../../src/lib/citykey.ts';

const hero = (over: any = {}, state: any = {}) => ({
  character: { location: 'mossy_hollow', level: 4, class: null, side: null, ...over },
  quests_now: { rats: ['active', 2] }, pouch: { bandage: 3 },
  inventory: [{ id: 7, equipped: true, upgrade: 0 }, { id: 9, equipped: false }],
  log: [{ id: 50, kind: 'win' }, { id: 49, kind: 'quest' }], battle: null, ...state,
}) as any;

test('a fight that was won does not fetch the city: a step further in a quest, a bandage less, more lines in the journal', () => {
  const before = cityKey(hero());
  const after = hero({}, { quests_now: { rats: ['active', 3] }, pouch: { bandage: 2 }, log: [{ id: 52, kind: 'loot' }, { id: 51, kind: 'win' }, { id: 50, kind: 'win' }, { id: 49, kind: 'quest' }], battle: { id: 4 } });
  assert.equal(cityKey(after), before);
});

test('whatever else may change something in the city does', () => {
  const before = cityKey(hero());
  const changed: Record<string, any> = {
    'another place': hero({ location: 'hearthmoor' }), 'a level': hero({ level: 5 }), 'a class': hero({ class: 'warden' }), 'a side': hero({ side: 'sunreach' }),
    'a quest that is ready': hero({}, { quests_now: { rats: ['ready', 5] } }), 'a new quest': hero({}, { quests_now: { rats: ['active', 2], wolves: ['active', 0] } }),
    'the last bandage': hero({}, { pouch: {} }), 'a new item': hero({}, { inventory: [...hero().inventory, { id: 10, equipped: false }] }),
    'a piece put on': hero({}, { inventory: [{ id: 7, equipped: true, upgrade: 0 }, { id: 9, equipped: true }] }),
    'an upgrade': hero({}, { inventory: [{ id: 7, equipped: true, upgrade: 1 }, { id: 9, equipped: false }] }),
    'a line that is not about a fight': hero({}, { log: [{ id: 53, kind: 'craft' }, { id: 50, kind: 'win' }] }),
  };
  for (const [what, me] of Object.entries(changed)) assert.notEqual(cityKey(me), before, what);
});

test('a server before v0.41.6 says nothing of quests: as before, after every line and every fight', () => {
  const old = (log: number, battle: number | null) => cityKey(hero({}, { quests_now: undefined, pouch: undefined, log: [{ id: log, kind: 'win' }], battle: battle && { id: battle } }));
  assert.notEqual(old(1, null), old(2, null));
  assert.notEqual(old(1, null), old(1, 5));
});

test('the city on the screen follows the hero: progress, a quest that is done, the pouch', () => {
  const state = { quests: [{ id: 'rats', status: 'active', progress: 2 }, { id: 'later', status: null, progress: 0 }], pouch: { bandage: 3 } } as any;
  const town = { initiations: [{ id: 'oath', status: 'active', progress: 1 }] } as any;
  followHero(hero({}, { quests_now: { rats: ['ready', 5], oath: ['active', 4] }, pouch: { bandage: 1, tonic: 2 } }), state, town);
  assert.deepEqual(state.quests[0], { id: 'rats', status: 'ready', progress: 5 });
  assert.deepEqual(state.quests[1], { id: 'later', status: null, progress: 0 }, 'one that the hero does not have stays as it is');
  assert.deepEqual(town.initiations[0], { id: 'oath', status: 'active', progress: 4 });
  assert.deepEqual(state.pouch, { bandage: 1, tonic: 2 });
  const kept = state.pouch;
  followHero(hero({}, { quests_now: {}, pouch: { bandage: 1, tonic: 2 } }), state, town);
  assert.equal(state.pouch, kept, 'nothing new: nothing is written');
  followHero(hero({}, { quests_now: undefined }), state, null);
  followHero(hero(), null, null);
});
