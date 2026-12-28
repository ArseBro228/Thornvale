// The heartbeat (src/lib/pulse.ts): what is loaded, when, and that nothing is asked twice or forgotten. The server is a stand-in and the
// clock is a stand-in, so ten minutes of heartbeats take a moment.
import { mock, test } from 'node:test';
import assert from 'node:assert/strict';
import { fileURLToPath } from 'node:url';
import { build, type Plugin } from 'esbuild';

const lib = fileURLToPath(new URL('../../src/lib/', import.meta.url));
const world = globalThis as unknown as { __p: any; document: any };
const stand: Plugin = { name: 'stand', setup(b) {
  b.onResolve({ filter: /^\.\/(supabase|net)$/ }, (a) => ({ path: a.path, namespace: 'stand' }));
  b.onLoad({ filter: /.*/, namespace: 'stand' }, () => ({ contents: 'module.exports = globalThis.__p;', loader: 'js' }));
} };
let code: Promise<string> | null = null, n = 0;
const settle = async () => { for (let i = 0; i < 4; i++) await new Promise((r) => setImmediate(r)); };

/** A fresh heartbeat. `stamps` is what pulse() answers; `asked` counts the questions; `go(s)` lets s seconds pass. */
async function heart({ merged = true } = {}) {
  code ??= build({ entryPoints: [`${lib}pulse.ts`], bundle: true, write: false, format: 'esm', platform: 'node', plugins: [stand], logLevel: 'silent' }).then((r) => r.outputFiles[0].text);
  const s = { stamps: { party: 1, trade: 1, mail: 1, friends: 1 } as Record<string, unknown> | null, asked: 0, seen: 'visible', up: true, m: null as any, go: async (_: number) => {}, look: (_: string) => {} };
  const heard: (() => void)[] = [];
  world.document = { get visibilityState() { return s.seen; }, addEventListener: (_: string, f: () => void) => heard.push(f), removeEventListener() {} };
  world.__p = {
    net: { on: merged, serverNow: () => Date.now() },
    supabase: { rpc: (fn: string) => {
      if (fn !== 'pulse') return Promise.resolve({ data: null, error: { message: fn } });
      s.asked++;
      return Promise.resolve(s.stamps ? { data: { ...s.stamps }, error: null } : { data: null, error: { message: 'Failed to fetch' } });
    } },
  };
  mock.timers.reset(); mock.timers.enable({ apis: ['setTimeout', 'setInterval', 'Date'], now: Date.parse('2026-12-27T10:00:00Z') });
  s.m = await import(`data:text/javascript;base64,${Buffer.from(`${await code}\n// ${n++}`).toString('base64')}`);
  s.go = async (secs) => { for (let i = 0; i < secs * 10; i++) { mock.timers.tick(100); if (i % 10 === 9) await settle(); } await settle(); };
  s.look = (v) => { s.seen = v; for (const f of heard) f(); };
  return s;
}
const counter = (answer: () => unknown = () => undefined) => { const f = Object.assign(() => { f.n++; return answer(); }, { n: 0 }); return f; };

test('the first answer loads every feature, later ones only what has changed', async () => {
  const h = await heart(), party = counter(), mail = counter();
  h.m.onPulse('party', party); h.m.onPulse('mail', mail);
  await h.m.askPulse(); await settle(); assert.deepEqual([party.n, mail.n], [1, 1]);
  await h.m.askPulse(); await settle(); assert.deepEqual([party.n, mail.n], [1, 1], 'the same stamps: nothing to load');
  h.stamps!.mail = 2; await h.m.askPulse(); await settle(); assert.deepEqual([party.n, mail.n], [1, 2]);
});

test('a listener that comes late loads once, and one that has left loads no more', async () => {
  const h = await heart(), late = counter();
  await h.m.askPulse(); await settle();
  const stop = h.m.onPulse('mail', late); await settle(); assert.equal(late.n, 1);
  stop(); h.stamps!.mail = 2; await h.m.askPulse(); await settle(); assert.equal(late.n, 1);
});

test('details that did not come are asked for again with the next heartbeat', async () => {
  for (const fail of [() => false, () => Promise.reject(new Error('offline'))]) {
    let ok = false; const h = await heart(), mail = counter(() => (ok ? true : fail()));
    h.m.onPulse('mail', mail);
    await h.m.askPulse(); await settle(); assert.equal(mail.n, 1);
    ok = true; await h.m.askPulse(); await settle(); assert.equal(mail.n, 2, 'the same stamp, but its details never came');
    await h.m.askPulse(); await settle(); assert.equal(mail.n, 2);
  }
});

test('several nudges at once are one question, and their details are not loaded a second time by its answer', async () => {
  const h = await heart(), trade = counter(), mail = counter();
  h.m.onPulse('trade', trade); h.m.onPulse('mail', mail); await h.m.askPulse(); await settle();
  const before = h.asked; h.stamps = { ...h.stamps, trade: 2 };
  h.m.pokePulse('trade'); h.m.pokePulse('trade'); h.m.pokePulse('no such thing'); await h.go(1);
  assert.deepEqual([h.asked - before, trade.n, mail.n], [1, 2, 1]);
  h.stamps = { ...h.stamps, trade: 3 }; await h.m.askPulse(); await settle(); assert.equal(trade.n, 3, 'the next change counts again');
});

test('a nudge whose question fails does not hide the next change', async () => {
  const h = await heart(), trade = counter();
  h.m.onPulse('trade', trade); await h.m.askPulse(); await settle();
  h.stamps = null; h.m.pokePulse('trade'); await h.go(1); assert.equal(trade.n, 2);
  h.stamps = { party: 1, trade: 2, mail: 1, friends: 1 }; await h.m.askPulse(); await settle(); assert.equal(trade.n, 3);
});

test('without merged requests a nudge loads again when the stamps come: the details may be older than they are', async () => {
  const h = await heart({ merged: false }), trade = counter();
  h.m.onPulse('trade', trade); await h.m.askPulse(); await settle();
  h.stamps = { ...h.stamps, trade: 2 }; h.m.pokePulse('trade'); await h.go(1); assert.equal(trade.n, 3);
});

test('the pace: 30 seconds when calm, faster in a party, three times as fast without nudges, never under 4 seconds', async () => {
  const h = await heart(); let up = true; h.m.startPulse(() => up);
  assert.equal(h.m.cadence(), 30); h.m.setHot('party', 10); h.m.setHot('night', 20); assert.equal(h.m.cadence(), 10);
  up = false; assert.equal(h.m.cadence(), 4); h.m.setHot('party', 0); assert.equal(h.m.cadence(), 7); h.m.setHot('night', 0); assert.equal(h.m.cadence(), 10);
  up = true; const a = h.asked; await h.go(600); const calm = h.asked - a; assert.ok(calm >= 16 && calm <= 24, `${calm} questions in ten calm minutes`);
  h.m.setHot('party', 10); const b = h.asked; await h.go(600); const busy = h.asked - b; assert.ok(busy >= 48 && busy <= 72, `${busy} questions in ten minutes with a party`);
});

test('a hidden tab asks nothing; back on it, it looks at once', async () => {
  const h = await heart(); h.m.startPulse(() => true); await h.go(60); assert.ok(h.asked > 0);
  h.look('hidden'); const a = h.asked; await h.go(300); assert.equal(h.asked, a);
  h.look('visible'); await settle(); assert.equal(h.asked, a + 1);
  h.look('visible'); await settle(); assert.equal(h.asked, a + 1, 'and not twice');
});

test('what rides along with the heartbeat leaves once per beat, also when other questions bring the stamps', async () => {
  const h = await heart(), online = counter(); h.m.onBeat(online); h.m.startPulse(() => true);
  // Auto-Battle: a sync brings the stamps every 15 seconds, so that no heartbeat of its own is ever due.
  for (let i = 0; i < 40; i++) { await h.go(15); void h.m.askPulse(); }
  assert.ok(online.n >= 14 && online.n <= 30, `${online.n} rides in ten minutes`);
});
