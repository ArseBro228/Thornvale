// The trade window (src/lib/trade.svelte.ts): "Accept" says which offer the player saw, rests for two seconds when the other side has
// changed theirs, and a refusal stays readable. A mistake here gives a player's best piece away.
import { mock, test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { build, transform, type Plugin } from 'esbuild';
import { compileModule } from 'svelte/compiler';

const lib = fileURLToPath(new URL('../../src/lib/', import.meta.url));
const world = globalThis as unknown as { __t: any };
const stand: Plugin = { name: 'stand', setup(b) {
  b.onResolve({ filter: /^\.\/(supabase|logtext\.svelte|textcodes|game\.svelte)$/ }, (a) => ({ path: a.path, namespace: 'stand' }));
  b.onLoad({ filter: /.*/, namespace: 'stand' }, () => ({ contents: 'module.exports = globalThis.__t;', loader: 'js' }));
  b.onLoad({ filter: /\.svelte\.ts$/ }, async (a) => {
    const js = await transform(readFileSync(a.path, 'utf8'), { loader: 'ts' });
    return { contents: compileModule(js.code, { filename: a.path, generate: 'server' }).js.code, loader: 'js', resolveDir: fileURLToPath(new URL('../../', import.meta.url)) };
  });
} };
let code: Promise<string> | null = null, n = 0;
type Answer = { data?: unknown; error?: { message: string; code?: string } };
const offer = (over: Record<string, unknown> = {}) => ({ id: 7, status: 'open', mine_is_a: true, joined: true, other: { id: 'x', name: 'Mira', level: 9, class: null }, my_gold: 100, their_gold: 0,
  my_ok: false, their_ok: true, my_items: [], their_items: [{ id: 5, name: 'Old Sword' }], my_goods: [], their_goods: [], stamp: 's1', updated_at: '1', expires_at: '9', ...over });

async function open(answer: Record<string, (a: any) => Answer>) {
  code ??= build({ entryPoints: [`${lib}trade.svelte.ts`], bundle: true, write: false, format: 'esm', platform: 'node', plugins: [stand], logLevel: 'silent' }).then((r) => r.outputFiles[0].text);
  const asked: [string, any][] = [], said: string[] = []; let fresh = 0;
  world.__t = {
    supabase: { rpc: async (fn: string, a: any) => { asked.push([fn, a]); return { data: null, error: null, ...answer[fn]?.(a) }; } },
    errText: (e: any) => e.message, errorCode: (e: any) => { try { return JSON.parse(e.details).k; } catch { return e.code; } },
    game: { me: { id: 'me' }, busy: false }, toast: (t: string) => said.push(t), refresh: async () => { fresh++; },
  };
  mock.timers.reset(); mock.timers.enable({ apis: ['Date'], now: 1_000_000 });
  const m = await import(`data:text/javascript;base64,${Buffer.from(`${await code}\n// ${n++}`).toString('base64')}`);
  return { m, asked, said, fresh: () => fresh, accepts: () => asked.filter((x) => x[0] === 'trade_accept'), wait: (ms: number) => mock.timers.tick(ms) };
}

test('Accept names the offer that is on the screen', async () => {
  const w = await open({ trade_state: () => ({ data: { trade: offer(), offers: [] } }), trade_accept: () => ({ data: offer({ status: 'done' }) }) });
  await w.m.loadTrade(); w.wait(2500); await w.m.acceptTrade();
  assert.deepEqual(w.accepts(), [['trade_accept', { p_trade: 7, p_seen: 's1' }]]);
  assert.deepEqual([w.m.trade.current, w.m.trade.open, w.said, w.fresh()], [null, false, ['Trade with Mira done.'], 1]);
});

test('when the other side changes the offer, a tap that was already on its way does not accept it', async () => {
  let now = offer(); const w = await open({ trade_state: () => ({ data: { trade: now, offers: [] } }), trade_accept: () => ({ data: offer({ my_ok: true }) }) });
  await w.m.loadTrade(); w.wait(2500);
  now = offer({ their_items: [], stamp: 's2', updated_at: '2' }); await w.m.loadTrade();
  await w.m.acceptTrade(); w.wait(1500); await w.m.acceptTrade(); assert.equal(w.accepts().length, 0);
  w.wait(600); await w.m.acceptTrade(); assert.deepEqual(w.accepts().map((x) => x[1].p_seen), ['s2']);
});

test('gold or goods that change are a changed offer too; the own side is not', async () => {
  for (const [change, rests] of [[{ their_gold: 5 }, true], [{ their_goods: [{ key: 'ore_1', qty: 1 }] }, true], [{ my_gold: 5 }, false], [{ their_ok: false }, false]] as const) {
    let now = offer(); const w = await open({ trade_state: () => ({ data: { trade: now, offers: [] } }), trade_accept: () => ({ data: offer({ my_ok: true }) }) });
    await w.m.loadTrade(); w.wait(2500); now = offer({ ...change, updated_at: '2' }); await w.m.loadTrade(); await w.m.acceptTrade();
    assert.equal(w.accepts().length, rests ? 0 : 1, JSON.stringify(change));
  }
});

test('a refused Accept says why, keeps the window open, and the reason stays until the offer changes', async () => {
  let now = offer(); const refused = { message: 'The offer has just changed.', details: '{"k":"e_trade_changed"}' };
  const w = await open({ trade_state: () => ({ data: { trade: now, offers: [] } }), trade_accept: () => ({ data: { ...offer({ stamp: 's3' }), refused } }) });
  await w.m.loadTrade(); w.wait(2500); await w.m.acceptTrade();
  assert.deepEqual([w.m.trade.error, w.m.trade.open, w.fresh()], ['The offer has just changed.', true, 0]);
  await w.m.loadTrade(); assert.equal(w.m.trade.error, 'The offer has just changed.');
  now = offer({ updated_at: '2' }); await w.m.loadTrade(); assert.equal(w.m.trade.error, null);
});

test('a full bag is named as such, and the state is asked for again', async () => {
  const w = await open({ trade_state: () => ({ data: { trade: offer(), offers: [] } }), trade_accept: () => ({ error: { message: "Mira's bag is too full", details: '{"k":"e_bag_too_full"}' } as any }) });
  await w.m.loadTrade(); w.wait(2500); await w.m.acceptTrade();
  assert.deepEqual([w.m.trade.error, w.m.trade.bagFull, w.m.trade.open], ["Mira's bag is too full", true, true]);
  assert.equal(w.asked.filter((x) => x[0] === 'trade_state').length, 2);
});

test('an old server without stamps gets the call it knows', async () => {
  const w = await open({ trade_state: () => ({ data: { trade: offer({ stamp: undefined }), offers: [] } }), trade_accept: () => ({ data: offer({ my_ok: true }) }) });
  await w.m.loadTrade(); w.wait(2500); await w.m.acceptTrade(); assert.deepEqual(w.accepts(), [['trade_accept', { p_trade: 7 }]]);
});

test('no offer of minus gold or half a coin leaves the window; a trade that ended is told once', async () => {
  let now: unknown = offer(), recent: unknown = null;
  const w = await open({ trade_state: () => ({ data: { trade: now, offers: [], recent } }), trade_set: (a) => ({ data: offer({ my_gold: a.p_gold }) }) });
  await w.m.loadTrade(); for (const g of [-5, 12.9, NaN]) await w.m.setOffer([], g);
  assert.deepEqual(w.asked.filter((x) => x[0] === 'trade_set').map((x) => x[1].p_gold), [0, 12, 0]);
  now = null; recent = { id: 7, status: 'done', other: 'Mira' }; await w.m.loadTrade(); await w.m.loadTrade();
  assert.deepEqual([w.said, w.fresh(), w.m.trade.current], [['Trade with Mira done.'], 1, null]);
});
