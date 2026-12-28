// v0.41.6: when the city is fetched again (src/lib/citykey.ts).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { cityKey, followHero } from '../../src/lib/citykey.ts';
import { moduleOf } from './module.ts';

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

// v0.42.0: a tap in a city asked for the city twice: with the tap, and three seconds later because the hero had changed.
test('a city that is asked for behind the hero\'s new state is not asked for again because of that state', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout', 'Date'], now: 1_000_000 });
  const load = async (on: boolean) => {
    const asked: string[] = [], waiting: (() => void)[] = [];
    const m = await moduleOf(`export { loadCity, refreshQuests } from './city.svelte.ts';`, /\/city\.svelte\.ts$/, {
      __t: (s: string) => s, trData: (s: string) => s, trObj: (o: unknown) => o, store: { get: () => null }, net: { on, kindOf: () => 'read' }, game: { me: null }, worldRows: async () => [],
      loadInto: (fn: string) => { asked.push(fn); return new Promise<boolean>((done) => waiting.push(() => done(true))); },
    });
    return { ...m, cities: () => asked.filter((f) => f === 'get_city_state').length, answer: async () => { for (let i = 0; i < 5; i++) { waiting.splice(0).forEach((f) => f()); await new Promise((r) => setImmediate(r)); } } };
  };
  const m = await load(true);
  void m.loadCity(true);
  m.refreshQuests(true);
  t.mock.timers.tick(5000);
  assert.equal(m.cities(), 1, 'its answer has the change already');
  m.refreshQuests();
  t.mock.timers.tick(5000);
  assert.equal(m.cities(), 2, 'whoever asks for another reason is heard');
  await m.answer();
  m.refreshQuests(true);
  t.mock.timers.tick(5000);
  assert.equal(m.cities(), 3, 'and so is the next state');
  // A server without bundles answers side by side: the city may have been read before the state.
  const old = await load(false);
  void old.loadCity(true);
  old.refreshQuests(true);
  t.mock.timers.tick(5000);
  assert.equal(old.cities(), 2);
});
