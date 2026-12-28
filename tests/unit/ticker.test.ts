// What the clock of the game asks for when something on the way is over (src/lib/ticker.svelte.ts).
import { test, mock } from 'node:test';
import assert from 'node:assert/strict';
import { moduleOf } from './module.ts';

const settle = async () => { for (let i = 0; i < 20; i++) await Promise.resolve(); };
/** The ticker with a hero in `c`; `answer` is what the next state brings, written into the same live object as in the game. */
async function hero(c: Record<string, unknown>, more: Record<string, unknown> = {}, answer: Record<string, unknown> = {}) {
  mock.timers.enable({ apis: ['setInterval', 'Date'], now: 1_000_000_000_000 });
  const asked: string[] = [], page = { visibilityState: 'visible', addEventListener() {} };
  (globalThis as any).document = page;
  const game: any = { me: { character: { location: 'mill', action: null, auto_monster: null, action_ends_at: null, ...c }, ...more }, busy: false };
  let open: () => void = () => {};
  const m = await moduleOf("export * from './ticker.svelte.ts';", /\/ticker\.svelte\.ts$/, {
    game, serverNow: () => Date.now(), heroHp: () => ({ hp: 9, max: 9 }), minuteTick: () => { asked.push('minute'); },
    catchUp: () => { asked.push('state'); game.busy = true; return new Promise<void>((r) => { open = () => { Object.assign(game.me.character, answer); game.busy = false; r(); }; }); },
    loadCity: async () => { asked.push('city'); }, junk: { stock: [] }, trade: { current: null }, pulseLive: () => true,
  });
  m.startTicker();
  const at = async (ms: number) => { mock.timers.tick(ms); await settle(); return asked.splice(0).filter((x) => x !== 'minute'); };
  return { at, asked, page, answered: async () => { open(); await settle(); return asked.splice(0); } };
}
const soon = () => new Date(1_000_000_002_000).toISOString();
test.afterEach(() => mock.timers.reset());

test('at the end of a walk the town is asked for together with the state, behind it', async () => {
  const h = await hero({ action: 'walk', action_ends_at: soon() }, {}, { action: null });
  assert.deepEqual(await h.at(1000), []);
  assert.deepEqual(await h.at(2000), ['state', 'city'], 'both before any answer came');
  assert.deepEqual(await h.answered(), [], 'and not once more');
});

test('at the end of a road the town is asked for when the hero stands somewhere else', async () => {
  const h = await hero({ action: 'travel', action_ends_at: soon() }, {}, { location: 'keep', action: null });
  assert.deepEqual(await h.at(3000), ['state']);
  assert.deepEqual(await h.answered(), ['city']);
  mock.timers.reset();
  const rest = await hero({ action: 'hunt', auto_monster: 'rat', action_ends_at: soon() });
  assert.deepEqual(await rest.at(3000), ['state']);
  assert.deepEqual(await rest.answered(), [], 'the next fight on the same ground needs no town');
});

test('the state is asked for once a minute while something runs, but not during a fight of one\'s own', async () => {
  const runs = { auto_monster: 'rat', action: null };
  const h = await hero(runs);
  assert.deepEqual(await h.at(61_000), ['state']);
  mock.timers.reset();
  const f = await hero(runs, { battle: { status: 'active' } });
  assert.deepEqual(await f.at(61_000), [], 'every turn tells everything');
});

test('nothing moves while nobody looks', async () => {
  const h = await hero({ auto_monster: 'rat' });
  h.page.visibilityState = 'hidden';
  mock.timers.tick(120_000);
  await settle();
  assert.deepEqual(h.asked, []);
});

test('the building the hero stands at is what their own state says; the town\'s answer comes a moment later', async () => {
  const game: any = { me: { character: { city_spot: 'mill_tools' } } };
  const m = await moduleOf("export { standsAt, city } from './city.svelte.ts';", /\/city\.svelte\.ts$/, { game, store: { get: () => null } });
  m.city.town = { spot: 'mill_auction' };
  assert.equal(m.standsAt(), 'mill_tools', 'not the old building once more');
  game.me.character.city_spot = null;
  assert.equal(m.standsAt(), 'mill_auction');
  m.city.town = null;
  assert.equal(m.standsAt(), null);
});
