// The hero's state in the live store (src/lib/game.svelte.ts): what a new answer touches, and the clock everything reads.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { moduleOf, quiet } from './module.ts';

const T0 = Date.parse('2026-12-28T10:00:00Z');
const state = (over: Record<string, unknown> = {}) => ({
  server_time: new Date(T0).toISOString(), character: { id: 'h', gold: 10, location: 'mill', class: 'warden', level: 5 }, inventory: [], log: [], hp: 9, stats: { max_hp: 9 }, battle: null, ...over,
});
/** The store with a server that answers sync() with `answers`, one after the other. */
async function store(answers: unknown[]) {
  const m = await moduleOf(`
    import { flushSync } from 'svelte';
    export * from './game.svelte.ts';
    export { flushSync };
    export const watch = (f) => $effect.root(() => { $effect(f); });
  `, /\/(game\.svelte|share|logjoin)\.ts$/, {
    HIDDEN_CLASSES: [], net: quiet, isBusy: () => false, trData: (s: string) => s, __t: (s: string) => s,
    supabase: { rpc: async (fn: string) => (fn === 'sync' ? { data: structuredClone(answers.shift()), error: null } : { data: null, error: null }) },
  }, 'client');
  return m;
}

test('a new state that says the same wakes nobody, whatever milliseconds the way took', async () => {
  const m = await store([state(), state(), state({ character: { ...state().character, gold: 11 } })]);
  const seen = { gold: 0, place: 0, clock: 0 };
  assert.equal(await m.refresh(), true);
  m.watch(() => { void m.game.me.character.gold; seen.gold++; });
  m.watch(() => { void m.game.me.character.location; seen.place++; });
  m.flushSync();
  const me = m.game.me;
  await m.refresh();
  m.flushSync();
  assert.deepEqual([seen.gold, seen.place, m.game.me === me], [1, 1, true]);
  await m.refresh();
  m.flushSync();
  assert.deepEqual([seen.gold, seen.place, m.game.me.character.gold], [2, 1, 11]);
});

test('the clock moves its readers once a minute, and when the server\'s clock turns out to be another', async (t) => {
  t.mock.timers.enable({ apis: ['Date'], now: 1_000_000_000_000 });   // a busy machine takes a moment between the answer and its reading
  const at = (ms: number) => state({ server_time: new Date(Date.now() + ms).toISOString() });
  const m = await store([]);
  m.game.clockSkewMs = 0;
  let runs = 0;
  m.watch(() => { m.serverNow(); runs++; });
  m.flushSync();
  const minute = Math.floor(Date.now() / 60_000);
  const step = async (f: () => unknown) => { const n = runs; await f(); m.flushSync(); return runs - n; };
  await step(() => m.minuteTick(minute));
  assert.equal(await step(() => m.minuteTick(minute)), 0, 'the same minute');
  assert.equal(await step(() => m.minuteTick(minute + 1)), 1, 'the next one');
  const with_ = await store([at(40), at(-60), at(5000)]);
  let n = 0;
  with_.watch(() => { with_.serverNow(); n++; });
  with_.flushSync();
  for (const wakes of [0, 0, 1]) { const was = n; await with_.refresh(); with_.flushSync(); assert.equal(n - was, wakes); }
});

// v0.42.0: what a player waits for at the start.
test('the hero\'s screen does not wait for the chat, and what is heard before its history came stays', async () => {
  let history = (_: unknown) => {}, hear: Record<string, (m: unknown) => void> = {};
  const asked: string[] = [];
  const chat: any = new Proxy({}, { get: (_, k) => (k === 'then' ? (go: (v: unknown) => void) => { history = go; } : () => chat) });
  const m = await moduleOf(`export * from './game.svelte.ts';`, /\/(game\.svelte|share|logjoin)\.ts$/, {
    HIDDEN_CLASSES: [], emailLink: {}, otherLink: null, kept: () => null, isBusy: () => false, trData: (s: string) => s, __t: (s: string) => s,
    net: { ...quiet, on: true, onBatch() {} }, WORLD: new Proxy({}, { get: () => ({ table: 't' }) }), keptRows: async () => [], contentRevs: async () => null,
    listen: (topic: string, on: typeof hear) => { if (topic === 'tv:world') hear = on; return { state: 'joined' }; },
    supabase: {
      auth: { getSession: async () => ({ data: { session: { user: { id: 'u' }, access_token: 'x' } } }), onAuthStateChange() {} },
      from: () => chat,
      rpc: async (fn: string) => { asked.push(fn); return fn === 'my_chat_status' ? new Promise(() => {}) : { data: fn === 'sync' ? state() : {}, error: null }; },
    },
  }, 'client');
  const { document, addEventListener, setInterval, setTimeout } = globalThis;
  Object.assign(globalThis, { document: { addEventListener() {}, hidden: false }, addEventListener() {}, setInterval: () => 0, setTimeout: (f: () => void, ms = 0) => (ms > 5000 ? 0 : setTimeout(f, ms)) });
  try { await Promise.race([m.initAuth(), new Promise((_, no) => setTimeout(() => no(new Error('it waits')), 3000).unref())]); }
  finally { Object.assign(globalThis, { document, addEventListener, setInterval, setTimeout }); }
  assert.deepEqual([m.game.ready, m.game.me.character.id, asked.includes('my_chat_status')], [true, 'h', true]);
  hear.chat({ id: 12, body: 'new' });
  history({ data: [{ id: 11, body: 'b' }, { id: 10, body: 'a' }], error: null });
  await new Promise((r) => setTimeout(r, 0));
  assert.deepEqual(m.game.chat.map((l: { id: number }) => l.id), [10, 11, 12]);
});

test('an action and all that the screen shows of it leave together; one the server lists as "alone" is answered first', async () => {
  const sent: string[] = [], said: string[] = [], held = new Map<string, () => void>();
  let refuse = false;
  const rpc = (fn: string) => {
    sent.push(fn);
    const answer = new Promise((done) => {
      const r = fn === 'sync' ? { data: state(), error: null } : fn.startsWith('do_') && refuse ? { data: null, error: { message: 'no' } } : { data: null, error: null };
      if (fn.startsWith('do_')) held.set(fn, () => done(r)); else done(r);
    });
    return Object.assign(answer, { setHeader: () => answer });
  };
  const m = await moduleOf(`export * from './game.svelte.ts';`, /\/(game\.svelte|share|logjoin)\.ts$/, {
    HIDDEN_CLASSES: [], isBusy: () => false, trData: (s: string) => s, __t: (s: string) => s, errText: (e: any) => e.message, supabase: { rpc },
    toast: (t: string) => said.push(t), net: Object.setPrototypeOf({ kindOf: (fn: string) => ({ do_bundled: 'act', a_read: 'read' } as Record<string, string>)[fn] ?? null }, quiet),
  });
  const tick = () => new Promise((r) => setTimeout(r, 5));
  const load = async () => { sent.push('also'); }, also = [load, 'a_read'];
  const bundled = m.act('do_bundled', {}, true, { ok: 'Done.', also });
  await tick();
  assert.ok(sent.includes('sync') && sent.at(-1) === 'also', 'the state and the rest are asked for while the action is on its way');
  assert.ok(sent.indexOf('do_bundled') === 0);
  held.get('do_bundled')!();
  assert.equal(await bundled, true, 'it answers nothing, and it worked');
  assert.deepEqual(said, ['Done.']);

  sent.length = 0;
  const alone = m.act('do_alone', {}, true, { also });
  await tick();
  assert.deepEqual(sent, ['do_alone'], 'its result is not there before its answer');
  held.get('do_alone')!();
  await alone;
  assert.ok(sent.includes('sync') && sent.includes('also'));

  sent.length = 0;
  const beside = m.act('do_bundled', {}, true, { also: [load, 'a_read', 'a_read_of_its_own'] });
  await tick();
  assert.ok(sent.includes('sync') && !sent.includes('also'), 'a read that does not travel in the bundle waits for the answer');
  held.get('do_bundled')!();
  await beside;
  assert.equal(sent.at(-1), 'also');

  refuse = true; sent.length = 0;
  const refused = m.act('do_alone', {}, true, { ok: 'Done.', also });
  await tick();
  held.get('do_alone')!();
  assert.equal(await refused, null);
  assert.deepEqual([sent, said], [['do_alone'], ['Done.', 'no']], 'nothing changed: nothing is asked, and the reason is said');
});
