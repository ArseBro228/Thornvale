// What asks the server by the clock: only while somebody looks at the page (src/lib/seen.ts, src/lib/pulse.ts).
import { test, mock } from 'node:test';
import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { onceSeen, whileSeen } from '../../src/lib/seen.ts';
import { moduleOf } from './module.ts';

/** A page that can go behind another tab, and a line that can come back. */
function page() {
  const on = new Map<string, Set<() => void>>();
  const add = (k: string, f: () => void) => { on.set(k, (on.get(k) ?? new Set()).add(f)); }, off = (k: string, f: () => void) => { on.get(k)?.delete(f); };
  const fire = (k: string) => { for (const f of [...on.get(k) ?? []]) f(); };
  const doc = { hidden: false, get visibilityState() { return this.hidden ? 'hidden' : 'visible'; }, addEventListener: add, removeEventListener: off };
  (globalThis as any).document = doc;
  (globalThis as any).addEventListener = add;
  return { show(yes: boolean) { doc.hidden = !yes; fire('visibilitychange'); }, online: () => fire('online'), get listeners() { return on.get('visibilitychange')?.size ?? 0; } };
}
test.beforeEach(() => mock.timers.enable({ apis: ['setInterval', 'setTimeout', 'Date'], now: 1_000_000_000_000 }));
test.afterEach(() => { mock.timers.reset(); delete (globalThis as any).document; delete (globalThis as any).addEventListener; });

test('asked every so often while the page is in view, not behind another tab, and at once on coming back', () => {
  const p = page();
  let n = 0;
  const stop = whileSeen(() => { n++; }, 5000);
  mock.timers.tick(5000); mock.timers.tick(5000);
  assert.equal(n, 2);
  p.show(false);
  for (let i = 0; i < 100; i++) mock.timers.tick(5000);
  assert.equal(n, 2, 'nobody looks');
  p.show(true);
  assert.equal(n, 3, 'its turn was missed');
  mock.timers.tick(2000); p.show(false); p.show(true);
  assert.equal(n, 3, 'a short look elsewhere brings no question of its own');
  mock.timers.tick(3000);
  assert.equal(n, 4, 'and the clock goes on');
  stop();
  for (let i = 0; i < 10; i++) mock.timers.tick(5000);
  assert.equal(n, 4);
  assert.equal(p.listeners, 0);
});

test('called off while the page is behind another tab: nothing is left', () => {
  const p = page();
  let n = 0;
  const stop = onceSeen(() => { n++; }, 2000), other = whileSeen(() => { n++; }, 2000);
  p.show(false);
  mock.timers.tick(9000);
  stop(); other();
  p.show(true);
  assert.equal(n, 0);
  assert.equal(p.listeners, 0);
});

test('the heartbeat looks at once when the page or the line is back', async () => {
  const p = page();
  const asked: string[] = [];
  const m = await moduleOf("export * from './pulse.ts';", /\/pulse\.ts$/, { supabase: { rpc: (fn: string) => { asked.push(fn); return Promise.resolve({ data: {}, error: null }); } },
    net: { on: true, serverNow: () => Date.now(), onWent: () => () => {} }, cosmetic: () => 0.5, seedsDue: () => false });
  m.startPulse(() => true);
  mock.timers.tick(31_000);
  assert.equal(asked.splice(0).length, 1);
  p.online();
  assert.equal(asked.splice(0).length, 1, 'the line is back: the last question may not have got through');
  p.show(false); p.online();
  mock.timers.tick(200_000);
  assert.equal(asked.splice(0).length, 0, 'nobody looks');
  p.show(true);
  assert.equal(asked.splice(0).length, 1);
});

test('nothing asks the server with a bare timer: a component\'s clock only moves a time, everything else goes through whileSeen or the heartbeat', () => {
  // These look at the page's visibility themselves: the heartbeat, the game's clock, a duel, a login that is out of reach; and a replay.
  const own = /^(lib\/(pulse|ticker\.svelte|pvp\.svelte|game\.svelte)\.ts|components\/SiegeBattle\.svelte)$/;
  const src = new URL('../../src/', import.meta.url), bad: string[] = [];
  for (const dir of ['lib', 'components', 'components/story', 'components/icons']) {
    let names: string[] = [];
    try { names = readdirSync(new URL(`${dir}/`, src)); } catch { continue; }
    for (const f of names) {
      if (!/\.(ts|svelte)$/.test(f) || own.test(`${dir}/${f}`)) continue;
      for (const m of readFileSync(new URL(`${dir}/${f}`, src), 'utf8').matchAll(/setInterval\((.{0,60})/g)) {
        if (!/^\(\) => (\(\w+ = (serverNow|serverMs|Date\.now)\(\)\)|\{ \w+ = serverNow\(\); \})/.test(m[1])) bad.push(`${dir}/${f}: ${m[0]}`);
      }
    }
  }
  assert.deepEqual(bad, []);
});

test('a bar that runs with the clock moves by itself (RunBar): a width that grows every second lays the whole page out again and again', () => {
  const dir = new URL('../../src/components/', import.meta.url), bad: string[] = [];
  for (const f of readdirSync(dir)) {
    if (!f.endsWith('.svelte')) continue;
    for (const m of readFileSync(new URL(f, dir), 'utf8').matchAll(/class="bar[^>]*><\w+ [^>]*style="width:\{([^}]*)\}/g)) if (/\bnow\b|\b\w*[lL]eft\b|serverNow/.test(m[1])) bad.push(`${f}: ${m[1]}`);
  }
  assert.deepEqual(bad, []);
});
