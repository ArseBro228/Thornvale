// v0.31.1: the request-merging transport (src/lib/net.ts), against a small stand-in for the server's play().
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { makeNet, CHAIN_HEADER, chainHeader } from '../../src/lib/net.ts';

const URL0 = 'https://db.example/rest/v1/rpc/';
const tick = (ms = 0) => new Promise((r) => setTimeout(r, ms));

type Sent = { url: string; body: any; headers: Headers };
type Handler = (args: any) => unknown;

/** A stand-in server: answers /rpc/play like the database does, and single calls like the Data API does. */
function server(fns: Record<string, Handler>, opts: { noPlay?: boolean; denied?: string[] } = {}) {
  const sent: Sent[] = [];
  const done = new Map<string, any[]>();
  let rev = 100;
  const s = {
    sent,
    /** Hooks a test can set: run before answering request number n (0-based). Throw = the network failed. */
    before: null as null | ((n: number, req: Sent) => void | Response | Promise<void | Response>),
    plays: () => sent.filter((x) => x.url.endsWith('/play')),
    singles: () => sent.filter((x) => !x.url.endsWith('/play')),
    async fetch(input: RequestInfo | URL, init?: RequestInit): Promise<Response> {
      const url = String(input);
      const req = { url, body: JSON.parse(String(init?.body ?? '{}')), headers: new Headers(init?.headers) };
      const n = sent.push(req) - 1;
      const early = await s.before?.(n, req);
      if (early) return early;
      const fn = url.split('/').pop()!;
      const one = (f: string, a: any): any => {
        if (!fns[f]) return { e: ['No such call', JSON.stringify({ k: 'e_play_args', p: [f] }), null, 'P0001'] };
        try { return { d: fns[f](a ?? {}) }; } catch (e: any) { return { e: [e.message, e.details ?? null, null, 'P0001'] }; }
      };
      if (fn !== 'play') {
        const r = one(fn, req.body);
        return r.e ? Response.json({ message: r.e[0], details: r.e[1], hint: null, code: r.e[3] }, { status: 400 }) : Response.json(r.d ?? null);
      }
      if (opts.noPlay) return Response.json({ code: 'PGRST202', message: 'Could not find the function public.play(p) in the schema cache' }, { status: 404 });
      const p = req.body.p;
      const stored = p.k ? done.get(p.k) : undefined;
      const failed = new Set<string>();
      const r = p.c.map((c: any, i: number) => {
        if (opts.denied?.includes(c.f)) return { e: ['This call cannot be part of a batch', JSON.stringify({ k: 'e_play_direct', p: [c.f] }), null, 'P0001'] };
        if (stored && stored[i]) return stored[i];
        if (c.g && failed.has(c.g)) return { s: 1 };
        const x = one(c.f, c.a);
        if (x.e && c.g) failed.add(c.g);
        if ('h' in c && !x.e) { const h = 'h' + JSON.stringify(x.d).length + JSON.stringify(x.d).slice(0, 40); return h === c.h ? { u: 1 } : { ...x, h }; }
        return x;
      });
      if (p.k && !stored) done.set(p.k, r.map((x: any, i: number) => (p.c[i].f.startsWith('do_') ? x : null)));
      return Response.json({ v: 1, rev: ++rev, t: Date.now(), hs: 'stamp' + rev, dup: !!stored, r });
    },
  };
  return s;
}

function client(srv: ReturnType<typeof server>, rules = { read: ['sync', 'peek', 'poll', 'get_town'], act: ['do_spend', 'do_fail', 'do_big'] }) {
  const net = makeNet({ fetch: (i, n) => srv.fetch(i, n), window: 10, retries: [5, 5], sleep: () => tick(1), hidden: () => false });
  net.setRules(rules);
  const rpc = async (fn: string, args: object = {}, chain?: string) => {
    const headers: Record<string, string> = { authorization: 'Bearer t', 'content-type': 'application/json' };
    if (chain) headers[CHAIN_HEADER] = chain;
    const res = await net.fetch(URL0 + fn, { method: 'POST', headers, body: JSON.stringify(args) });
    const body = await res.json();
    return res.ok ? { data: body, error: null, status: res.status } : { data: null, error: body, status: res.status };
  };
  return { net, rpc };
}

const game = () => {
  let points = 5;
  let syncs = 0;
  return {
    sync: () => ({ points, n: ++syncs }),
    peek: (a: any) => ({ saw: a.x ?? null }),
    poll: () => 'same',
    get_town: () => ({ town: 'Hearthmoor' }),
    do_spend: (a: any) => { if (points < (a.n ?? 1)) throw new Error('Not enough points'); points -= a.n ?? 1; return points; },
    do_fail: () => { throw Object.assign(new Error('Refused'), { details: JSON.stringify({ k: 'e_refused', p: [] }) }); },
    fight_action: (a: any) => ({ hit: a.p_action }),
  };
};

test('without rules (older server) every call goes out on its own, untouched', async () => {
  const srv = server(game());
  const { net, rpc } = client(srv);
  net.setRules(null);
  const [a, b] = await Promise.all([rpc('sync'), rpc('peek', { x: 1 })]);
  assert.equal(a.data.points, 5);
  assert.equal(b.data.saw, 1);
  assert.equal(srv.plays().length, 0);
  assert.equal(srv.singles().length, 2);
});

test('reads made close together travel as one request, in order, each with its own answer', async () => {
  const srv = server(game());
  const { net, rpc } = client(srv);
  const all = await Promise.all([rpc('sync'), rpc('peek', { x: 1 }), rpc('peek', { x: 2 }), rpc('poll')]);
  assert.equal(srv.sent.length, 1);
  const p = srv.plays()[0].body.p;
  assert.deepEqual(p.c.map((c: any) => c.f), ['sync', 'peek', 'peek', 'poll']);
  assert.equal(p.k, undefined);                       // reads need no key
  assert.deepEqual(all.map((r) => r.data), [{ points: 5, n: 1, _rev: 101 }, { saw: 1 }, { saw: 2 }, 'same']);
  assert.equal(srv.plays()[0].headers.get('authorization'), 'Bearer t');
  assert.equal(net.stats.batches, 1);
  assert.equal(net.rev, 101);
});

test('calls that are not on the list are never held back or merged', async () => {
  const srv = server(game());
  const { rpc } = client(srv);
  // a read asked for just before it is still waiting for company when the direct call leaves (the order says so, not a stopwatch)
  const read = rpc('peek', { x: 1 });
  const hit = await rpc('fight_action', { p_action: 'attack' });
  assert.deepEqual(hit.data, { hit: 'attack' });
  assert.equal(srv.sent[0].url, URL0 + 'fight_action', 'a direct call waited for the read window');
  assert.deepEqual((await read).data, { saw: 1 });
  assert.deepEqual(srv.plays().map((p) => p.body.p.c.map((c: any) => c.f)), [['peek']], 'the read went on its own, the direct call with nobody');
  srv.sent.length = 0;
  // special shapes (one row, a count) are left to the Data API as well
  const net2 = client(srv).net;
  await net2.fetch(URL0 + 'sync', { method: 'POST', headers: { accept: 'application/vnd.pgrst.object+json' }, body: '{}' });
  await net2.fetch(URL0 + 'sync', { method: 'POST', headers: { prefer: 'count=exact' }, body: '{}' });
  await net2.fetch(URL0.replace('/rpc/', '/battles?select=*'), { method: 'GET' }).catch(() => null);
  assert.equal(srv.plays().length, 0);
});

test('an action leaves at once and takes the reads of the same tick with it; a chain keeps its order', async () => {
  const srv = server(game());
  const { rpc } = client(srv);
  // asked for in the "wrong" order on purpose: positions in the chain decide
  const state = rpc('sync', {}, chainHeader('a1', 1));
  const other = rpc('peek', { x: 9 });
  const spend = rpc('do_spend', { n: 2 }, chainHeader('a1', 0));
  const [s, o, d] = await Promise.all([state, other, spend]);
  assert.equal(srv.sent.length, 1);
  const p = srv.plays()[0].body.p;
  assert.deepEqual(p.c.map((c: any) => [c.f, c.g ?? null]), [['do_spend', 'a1'], ['sync', 'a1'], ['peek', null]]);
  assert.ok(typeof p.k === 'string' && p.k.length >= 8);
  assert.equal(p.n, 1);
  assert.ok(Math.abs(p.t - Date.now()) < 5000);
  assert.equal(d.data, 3);
  assert.equal(s.data.points, 3);                     // the state was read after the action
  assert.equal(o.data.saw, 9);
  // our own header never reaches the server
  assert.equal(srv.plays()[0].headers.get(CHAIN_HEADER), null);
});

test('a refused action: its own error, the rest of its chain skipped, other calls answered', async () => {
  const srv = server(game());
  const { rpc } = client(srv);
  const [bad, state, other] = await Promise.all([rpc('do_fail', {}, 'c.0'), rpc('sync', {}, 'c.1'), rpc('peek', { x: 1 })]);
  assert.equal(bad.status, 400);
  assert.deepEqual(bad.error, { message: 'Refused', details: '{"k":"e_refused","p":[]}', hint: null, code: 'P0001' });
  assert.equal(state.status, 409);
  assert.equal(state.error.code, 'TV_SKIP');
  assert.equal(other.data.saw, 1);
});

test('a lost answer: the same batch is sent again with the same key, and nothing happens twice', async () => {
  const fns = game();
  const srv = server(fns);
  const { net, rpc } = client(srv);
  // the server gets the first request and acts on it, but the answer never arrives
  srv.before = async (n) => { if (n === 0) { await srv.fetch(srv.sent[0].url, { body: JSON.stringify(srv.sent[0].body) }); srv.sent.pop(); throw new TypeError('Failed to fetch'); } };
  const [d, s] = await Promise.all([rpc('do_spend', { n: 1 }, 'r.0'), rpc('sync', {}, 'r.1')]);
  assert.equal(srv.plays().length, 2);
  assert.equal(srv.plays()[0].body.p.k, srv.plays()[1].body.p.k);
  assert.equal(srv.plays()[0].body.p.n, srv.plays()[1].body.p.n);
  assert.equal(d.data, 4);
  assert.equal(s.data.points, 4);                     // spent once, not twice
  assert.equal(fns.sync().points, 4);
  assert.equal(net.stats.retries, 1);
});

test('the network stays down: after the retries every caller gets the failure', async () => {
  const srv = server(game());
  const { rpc } = client(srv);
  srv.before = () => { throw new TypeError('Failed to fetch'); };
  const r = await Promise.allSettled([rpc('do_spend', { n: 1 }), rpc('sync')]);
  assert.deepEqual(r.map((x) => x.status), ['rejected', 'rejected']);
  assert.equal(srv.plays().length, 3);                // the first try and two more
  assert.equal(new Set(srv.plays().map((x) => x.body.p.k)).size, 1);
});

test('a gateway error is retried too; a refusal of the whole batch reaches every caller as it is', async () => {
  const srv = server(game());
  const { rpc } = client(srv);
  srv.before = (n) => (n === 0 ? new Response('bad gateway', { status: 502 }) : undefined);
  assert.equal((await rpc('sync')).data.points, 5);
  assert.equal(srv.plays().length, 2);
  srv.before = () => Response.json({ message: 'Too many requests. Wait a moment.', details: JSON.stringify({ k: 'e_play_rate', p: [] }), code: 'P0001' }, { status: 400 });
  const [a, b] = await Promise.all([rpc('sync'), rpc('peek')]);
  assert.equal(a.error.message, 'Too many requests. Wait a moment.');
  assert.equal(b.error.message, 'Too many requests. Wait a moment.');
});

test('a database without play(): the calls are sent directly, now and from then on', async () => {
  const srv = server(game(), { noPlay: true });
  const { net, rpc } = client(srv);
  const [d, s] = await Promise.all([rpc('do_spend', { n: 1 }, 'x.0'), rpc('sync', {}, 'x.1')]);
  assert.equal(d.data, 4);
  assert.ok(s.data.points === 4 || s.data.points === 5);
  assert.equal(net.on, false);
  assert.equal(srv.plays().length, 1);
  assert.equal(srv.singles().length, 2);
  await rpc('sync');
  assert.equal(srv.plays().length, 1);
  for (const x of srv.singles()) assert.equal(x.headers.get(CHAIN_HEADER), null);
});

test('a call the server no longer lets into a batch goes out on its own, now and from then on', async () => {
  const srv = server(game(), { denied: ['peek'] });
  const { net, rpc } = client(srv);
  const [s, p] = await Promise.all([rpc('sync'), rpc('peek', { x: 4 })]);
  assert.equal(s.data.points, 5);
  assert.equal(p.data.saw, 4);
  assert.equal(net.kindOf('peek'), null);
  await rpc('peek', { x: 5 });
  assert.equal(srv.singles().length, 2);
  assert.equal(srv.plays().length, 1);
});

test('an unchanged answer is not downloaded again', async () => {
  const srv = server(game());
  const { net, rpc } = client(srv);
  const a = await rpc('get_town');
  assert.equal(srv.plays()[0].body.p.c[0].h, '');
  const b = await rpc('get_town');
  assert.ok(srv.plays()[1].body.p.c[0].h.length > 0);
  assert.deepEqual(b.data, a.data);
  assert.equal(net.stats.unchanged, 1);
  // other arguments are another question: the answer held is not used for it
  const c = await rpc('get_town', { p_zone: 'x' });
  assert.equal(srv.plays()[2].body.p.c[0].h, '');
  assert.deepEqual(c.data, a.data);
});

test('every read says what the client holds, but for those whose answers are tiny or always new; an action never does', async () => {
  const srv = server({ ...game(), a_new_book: () => ({ pages: 9 }), pulse: () => ({ mail: 0 }) });
  const { net, rpc } = client(srv, { read: ['a_new_book', 'pulse'], act: ['do_spend'] });
  for (let i = 0; i < 2; i++) { assert.deepEqual((await rpc('a_new_book')).data, { pages: 9 }); await rpc('pulse'); await rpc('do_spend', { n: 1 }); }
  const said = srv.plays().map((p) => [p.body.p.c[0].f, 'h' in p.body.p.c[0]]);
  assert.deepEqual(said.slice(0, 3), [['a_new_book', true], ['pulse', false], ['do_spend', false]]);
  assert.equal(net.stats.unchanged, 1);
});

test('the same question asked twice at once is sent once', async () => {
  const srv = server(game());
  const { net, rpc } = client(srv);
  const [a, b, c] = await Promise.all([rpc('peek', { x: 1 }), rpc('peek', { x: 1 }), rpc('peek', { x: 2 })]);
  assert.equal(srv.plays()[0].body.p.c.length, 2);
  assert.deepEqual([a.data, b.data, c.data], [{ saw: 1 }, { saw: 1 }, { saw: 2 }]);
  assert.equal(net.stats.shared, 1);
  // actions are never merged, however alike they look
  await Promise.all([rpc('do_spend', { n: 1 }), rpc('do_spend', { n: 1 })]);
  assert.equal(srv.plays()[1].body.p.c.length, 2);
});

test('a question asked after an action is answered as things stand after it, also when the same one waits already', async () => {
  const srv = server(game());
  const { net, rpc } = client(srv);
  await Promise.all([rpc('peek', { x: 1 }), rpc('do_spend', { n: 1 }), rpc('peek', { x: 1 }), rpc('peek', { x: 1 })]);
  assert.deepEqual(srv.plays()[0].body.p.c.map((x: any) => x.f), ['peek', 'do_spend', 'peek']);
  assert.equal(net.stats.shared, 1, 'the two that ask after the action still share one place');
});

test('one batch at a time: what is asked meanwhile waits and leaves together, in order', async () => {
  const srv = server(game());
  const { rpc } = client(srv);
  let release!: () => void;
  const gate = new Promise<void>((r) => (release = r));
  srv.before = async (n) => { if (n === 0) await gate; };
  const first = rpc('do_spend', { n: 1 });
  await tick(5);
  const later = [rpc('peek', { x: 1 }), rpc('do_spend', { n: 1 }), rpc('sync')];
  await tick(30);
  assert.equal(srv.sent.length, 1);                   // nothing overtakes the batch on its way
  release();
  const [a, , c, d] = await Promise.all([first, ...later]);
  assert.equal(srv.plays().length, 2);
  assert.deepEqual(srv.plays()[1].body.p.c.map((x: any) => x.f), ['peek', 'do_spend', 'sync']);
  assert.deepEqual([srv.plays()[0].body.p.n, srv.plays()[1].body.p.n], [1, 2]);
  assert.equal(a.data, 4);
  assert.equal(c.data, 3);
  assert.equal(d.data.points, 3);
});

test('more calls than a batch may hold are split, chains stay whole', async () => {
  const srv = server(game());
  const { net, rpc } = client(srv, { read: ['peek', 'sync'], act: ['do_spend'] });
  net.setRules({ read: ['peek', 'sync'], act: ['do_spend'], max: 4 });
  const calls = [rpc('peek', { x: 1 }), rpc('peek', { x: 2 }), rpc('peek', { x: 3 }), rpc('peek', { x: 4 }, 'k.0'), rpc('peek', { x: 5 }, 'k.1'), rpc('peek', { x: 6 })];
  const all = await Promise.all(calls);
  assert.deepEqual(all.map((r) => r.data.saw), [1, 2, 3, 4, 5, 6]);
  assert.deepEqual(srv.plays().map((p) => p.body.p.c.map((c: any) => c.a.x)), [[1, 2, 3], [4, 5, 6]]);
});

test('a clock that is off: the server says so once, the client takes the server\'s time and sends again', async () => {
  const srv = server(game());
  const { net, rpc } = client(srv);
  const serverTime = Date.now() + 3_600_000;
  srv.before = (n) => (n === 0 ? Response.json({ message: 'This request is too old. Send it again.', details: JSON.stringify({ k: 'e_play_stale', p: [serverTime] }), code: 'P0001' }, { status: 400 }) : undefined);
  const r = await rpc('do_spend', { n: 1 });
  assert.equal(r.data, 4);
  assert.equal(srv.plays().length, 2);
  assert.ok(Math.abs(srv.plays()[1].body.p.t - serverTime) < 2000);
  assert.equal(srv.plays()[0].body.p.k, srv.plays()[1].body.p.k);
  assert.ok(Math.abs(net.serverNow() - Date.now()) < 5000);   // and the next answer sets the clock right again
});

test('a call the server had no time for is asked again, first in line', async () => {
  const srv = server(game());
  const { rpc } = client(srv);
  srv.before = (n, req) => (n === 0 ? Response.json({ v: 1, rev: 7, t: Date.now(), hs: 'x', dup: false, r: [{ d: { points: 5, n: 1 } }, { s: 2 }] }) : undefined);
  const [s, p] = await Promise.all([rpc('sync'), rpc('peek', { x: 3 })]);
  assert.equal(s.data._rev, 7);
  assert.equal(p.data.saw, 3);
  assert.equal(srv.plays().length, 2);
  assert.deepEqual(srv.plays()[1].body.p.c.map((c: any) => c.f), ['peek']);
});

test('every answered batch reports the revision and the hero\'s stamp', async () => {
  const srv = server(game());
  const { net, rpc } = client(srv);
  const seen: any[] = [];
  const off = net.onBatch((b) => seen.push(b));
  await rpc('peek');
  await rpc('sync');
  off();
  await rpc('peek');
  assert.equal(seen.length, 2);
  assert.deepEqual(seen.map((b) => [b.rev, b.hs, b.hadState, b.calls]), [[101, 'stamp101', false, 1], [102, 'stamp102', true, 1]]);
});

const busy = (code = 'P0001') => Response.json({ message: 'Another request of yours is still running. Try again.', details: code === 'P0001' ? JSON.stringify({ k: 'e_play_busy', p: [] }) : null, hint: null, code }, { status: code === 'P0001' ? 400 : 500 });

test('a single call that the server did not begin is asked again quietly', async () => {
  const srv = server({ ...game(), sell: (a) => `sold ${a.id}` });
  const { rpc, net } = client(srv);
  srv.before = (n) => (n === 0 ? busy() : n === 1 ? busy('40P01') : undefined);
  const r = await rpc('sell', { id: 7 });
  assert.equal(r.data, 'sold 7');
  assert.equal(srv.singles().length, 3);
  assert.deepEqual(srv.singles().map((s) => s.body), [{ id: 7 }, { id: 7 }, { id: 7 }]);
  assert.equal(net.stats.retries, 2);
});

test('it gives up after three more tries, and then the player hears why', async () => {
  const srv = server(game());
  const { rpc } = client(srv);
  srv.before = () => busy();
  const r = await rpc('sell', { id: 7 });
  assert.match(r.error.message, /still running/);
  assert.equal(srv.singles().length, 4);
});

test('any other refusal of a single call is passed on at once, body and all', async () => {
  const srv = server({ sell: () => { throw Object.assign(new Error('Item not found'), { details: JSON.stringify({ k: 'e_item_not_found', p: [] }) }); } });
  const { rpc } = client(srv);
  const r = await rpc('sell', { id: 7 });
  assert.equal(r.error.message, 'Item not found');
  assert.equal(srv.singles().length, 1);
  srv.before = () => new Response('bad gateway', { status: 500 });
  await assert.rejects(rpc('sell', { id: 7 }));
  assert.equal(srv.singles().length, 2, 'no answer from the game is no reason to ask twice');
});

// ---- v0.39.8: answers that stop on the way, and a login that ran out ----

/** An answer whose headers come and whose body stops after its first piece. */
const stalled = () => new Response(new ReadableStream({ start(c) { c.enqueue(new TextEncoder().encode('{"v":1,')); } }), { headers: { 'content-type': 'application/json' } });
const RULES = { read: ['sync'], act: ['do_spend'] };

test('an answer that stops in the middle counts as none: the same batch goes out again, and the calls behind it are not held up', async () => {
  const srv = server(game());
  srv.before = (n) => (n === 0 ? stalled() : undefined);
  const net = makeNet({ fetch: (i, n) => srv.fetch(i, n), window: 5, retries: [5, 5], timeout: 60, hidden: () => false });
  net.setRules(RULES);
  const ask = (f: string, b = '{}') => net.fetch(URL0 + f, { method: 'POST', body: b, headers: {} }).then((r) => r.json());
  const a = ask('do_spend', '{"n":5}');
  await tick(10);
  const b = ask('sync');
  await Promise.all([a, b]);
  assert.ok(srv.plays().length >= 2);
  assert.equal(srv.plays()[0].body.p.k, srv.plays()[1].body.p.k, 'the same key');
});

test('a call on its own is given up after a silence, but not while the answer is still coming', async () => {
  let slow = false;
  const net = makeNet({ directTimeout: 60, fetch: async () => slow
    ? new Response(new ReadableStream({ async start(c) { for (const x of ['[1', ',2', ',3', ',4]']) { await tick(30); c.enqueue(new TextEncoder().encode(x)); } c.close(); } }))
    : stalled() });
  const seen: boolean[] = [];
  net.onLine((u) => seen.push(u));
  await assert.rejects(net.fetch(URL0 + 'fight_action', { method: 'POST', body: '{}' }), /no-answer-in-time/);
  slow = true;
  assert.deepEqual(await (await net.fetch(URL0 + 'fight_action', { method: 'POST', body: '{}' })).json(), [1, 2, 3, 4]);
  assert.deepEqual(seen, [false, true]);
});

test('an expired login is renewed once and the request sent again; other refusals are left alone', async () => {
  const sent: string[] = [];
  const net = makeNet({ fetch: async (_i, n) => {
    const t = new Headers(n?.headers).get('authorization')!;
    sent.push(t);
    return t === 'Bearer new' ? Response.json({ ok: 1 }) : t === 'Bearer old' ? Response.json({ code: 'PGRST303', message: 'JWT expired' }, { status: 401 }) : Response.json({ code: '42501', message: 'permission denied' }, { status: 401 });
  } });
  let asked = 0;
  net.setRenew(async () => { asked++; return 'new'; });
  const call = (t: string) => net.fetch(URL0 + 'x', { method: 'POST', body: '{}', headers: { authorization: `Bearer ${t}` } });
  assert.deepEqual(await (await call('old')).json(), { ok: 1 });
  assert.deepEqual(sent, ['Bearer old', 'Bearer new']);
  assert.equal((await call('anon')).status, 401);
  assert.equal(asked, 1);
});

/** A server that answers only when told to: `open` holds the requests on their way, in the order they came. */
function gate() {
  const open: { url: string; answer: () => void }[] = [];
  const fetch = (i: RequestInfo | URL, n?: RequestInit) => new Promise<Response>((ok, no) => {
    open.push({ url: String(i).replace('https://db.example/rest/v1/', ''), answer: () => ok(Response.json([])) });
    n?.signal?.addEventListener('abort', () => no(new DOMException('aborted', 'AbortError')));
  });
  return { open, fetch };
}
const table = (net: ReturnType<typeof makeNet>, name: string) => net.fetch(`https://db.example/rest/v1/${name}`);

test('only a few requests are on their way at once, and a call goes before a table', async () => {
  const srv = gate();
  const net = makeNet({ fetch: srv.fetch });
  const all = ['zones', 'perks', 'skills', 'regions', 'recipes', 'sigils'].map((t) => table(net, t));
  all.push(net.fetch(URL0 + 'admin_hero', { method: 'POST', body: '{}' }));
  await tick();
  assert.deepEqual(srv.open.map((r) => r.url), ['zones', 'perks', 'skills', 'regions']);
  srv.open[1].answer();
  await tick(5);
  assert.deepEqual(srv.open.slice(4).map((r) => r.url), ['rpc/admin_hero']);
  for (let i = 0; i < 7; i++) { srv.open[i].answer(); await tick(5); }
  assert.deepEqual(srv.open.slice(5).map((r) => r.url), ['recipes', 'sigils']);
  assert.equal((await Promise.all(all)).length, 7);
});

test('what the hero does and the login never wait behind the tables', async () => {
  const srv = gate();
  const net = makeNet({ fetch: srv.fetch, lanes: 1, window: 0, hidden: () => false });
  net.setRules({ read: ['sync'], act: ['fight_action'] });
  const all = [table(net, 'zones'), table(net, 'perks')];
  void net.fetch(URL0 + 'fight_action', { method: 'POST', body: '{}' }).catch(() => {});
  all.push(net.fetch('https://db.example/auth/v1/health'));
  await tick(20);
  assert.deepEqual(srv.open.map((r) => r.url).sort(), ['https://db.example/auth/v1/health', 'rpc/play', 'zones']);
  for (let i = 0; i < 4; i++) { srv.open[i]?.answer(); await tick(5); }
  await Promise.all(all);
});

test('a silent server does not make the waiting ones wait one after another, and a refusal does not stop them', async () => {
  let sent = 0;
  const silent = makeNet({ lanes: 1, directTimeout: 40, fetch: async () => { sent++; return stalled(); } });
  const t0 = Date.now();
  const r = await Promise.allSettled(['a', 'b', 'c', 'd', 'e'].map((t) => table(silent, t)));
  assert.ok(r.every((x) => x.status === 'rejected' && /no-answer-in-time/.test(String(x.reason))));
  assert.ok(sent === 1 && Date.now() - t0 < 150, `${sent} sent`);
  const cut = makeNet({ lanes: 1, fetch: async (i) => { if (String(i).endsWith('/a')) throw new TypeError('Failed to fetch'); return Response.json([]); } });
  assert.deepEqual((await Promise.allSettled(['a', 'b', 'c'].map((t) => table(cut, t)))).map((x) => x.status), ['rejected', 'fulfilled', 'fulfilled']);
});

const single = (net: ReturnType<typeof makeNet>, fn: string) => net.fetch(URL0 + fn, { method: 'POST', body: '{}' });

test('the admin panel and the Test lab ask one thing at a time, and nobody else waits for them', async () => {
  const srv = gate();
  const net = makeNet({ fetch: srv.fetch });
  const all = ['admin_tr_content_page', 'admin_tr_rows_page', 'lab_list', 'nearby'].map((f) => single(net, f));
  all.push(table(net, 'zones'));
  await tick();
  assert.deepEqual(srv.open.map((r) => r.url), ['rpc/admin_tr_content_page', 'rpc/nearby', 'zones']);
  srv.open[0].answer();
  await tick(5);
  assert.deepEqual(srv.open.slice(3).map((r) => r.url), ['rpc/admin_tr_rows_page']);
  srv.open[3].answer();
  await tick(5);
  assert.deepEqual(srv.open.slice(4).map((r) => r.url), ['rpc/lab_list']);
  for (const r of srv.open) r.answer();
  assert.equal((await Promise.all(all)).length, 5);
});

test('a silent server drops the admin calls that wait their turn, and a refusal does not stop them', async () => {
  let sent = 0;
  const silent = makeNet({ directTimeout: 40, fetch: async () => { sent++; return stalled(); } });
  const r = await Promise.allSettled(['admin_a', 'admin_b', 'admin_c'].map((f) => single(silent, f)));
  assert.ok(r.every((x) => x.status === 'rejected' && /no-answer-in-time/.test(String(x.reason))));
  assert.equal(sent, 1);
  const cut = makeNet({ fetch: async (i) => { if (String(i).endsWith('admin_a')) throw new TypeError('Failed to fetch'); return Response.json([]); } });
  assert.deepEqual((await Promise.allSettled(['admin_a', 'admin_b', 'admin_c'].map((f) => single(cut, f)))).map((x) => x.status), ['rejected', 'fulfilled', 'fulfilled']);
});

// ---- v0.41.6: answers in parts ---------------------------------------------------------------------------------

const h7 = (v: unknown) => { let h = 7; for (const c of JSON.stringify(v)) h = (h * 31 + c.charCodeAt(0)) >>> 0; return ('0000000' + h.toString(36)).slice(-7); };
/** What play_parts() does with whole things (the pieces are tested in parts.test.ts and in the database tests). */
function inParts(d: any, p: any) {
  const c: Record<string, unknown> = {}, all = Array.isArray(d) ? { '': d } : d;
  for (const [k, v] of Object.entries(all)) {
    const plain = v === null || typeof v !== 'object';
    if (plain ? JSON.stringify(p[k]) !== JSON.stringify([v]) : String(p[k] ?? '').slice(0, 7) !== h7(v)) c[k] = plain ? v : [h7(v), v];
  }
  const x = Object.keys(p).filter((k) => !(k in all));
  return !Object.keys(c).length && !x.length ? { u: 1 } : { c, ...(x.length ? { x } : {}) };
}
/** A server that knows parts; `spoil` may change an entry on its way out. */
function partServer(fns: Record<string, Handler>, spoil: (e: any, n: number, fn: string) => any = (e) => e) {
  let n = 0;
  const srv = server(fns), whole = srv.fetch;
  srv.fetch = async (i, init) => {
    const asked = JSON.parse(String(init?.body ?? '{}')), fn = String(i).split('/').pop()!;
    const r = await whole(i, init);
    if (!r.ok) return r;
    if (fn !== 'play') {
      if (!('p_held' in asked)) return r;
      return Response.json(spoil(inParts(await r.json(), asked.p_held), n++, fn));
    }
    const out = await r.json();
    out.r = out.r.map((e: any, k: number) => ('d' in e && 'p' in asked.p.c[k] ? spoil(inParts(e.d, asked.p.c[k].p), n++, asked.p.c[k].f) : e));
    return Response.json(out);
  };
  return srv;
}

test('the hero\'s state: the client says what it holds, gets what changed, and hands on the whole', async () => {
  let gold = 5;
  const srv = partServer({ sync: () => ({ gold, name: 'Zed', bag: [{ id: 1 }], ...(gold > 6 ? {} : { battle: { id: 3 } }) }) });
  const { rpc } = client(srv);
  const one = await rpc('sync');
  assert.deepEqual(srv.sent[0].body.p.c[0].p, {}, 'it holds nothing yet');
  assert.deepEqual({ ...one.data, _rev: 0 }, { gold: 5, name: 'Zed', bag: [{ id: 1 }], battle: { id: 3 }, _rev: 0 });
  gold = 6;
  const two = await rpc('sync');
  assert.deepEqual(srv.sent[1].body.p.c[0].p, { gold: [5], name: ['Zed'], bag: h7([{ id: 1 }]), battle: h7({ id: 3 }) });
  assert.deepEqual([two.data.gold, two.data.name, two.data.bag], [6, 'Zed', [{ id: 1 }]]);
  gold = 7;
  const three = await rpc('sync');
  assert.ok(!('battle' in three.data), 'what is gone is gone');
  const four = await rpc('sync');
  assert.deepEqual([four.data.gold, four.data.name], [7, 'Zed'], 'nothing changed: the kept one');
  assert.ok(four.data._rev > three.data._rev);
});

test('a batch that asks for the state twice: both answers are read against what was held when it left', async () => {
  let points = 5;
  const srv = partServer({ sync: () => ({ points, name: 'Zed' }), do_spend: () => --points });
  const { rpc } = client(srv);
  await rpc('sync');
  const [a, , b] = await Promise.all([rpc('sync', {}, 'x.0'), rpc('do_spend', {}, 'x.1'), rpc('sync', {}, 'x.2')]);
  assert.equal(srv.plays().length, 2);
  assert.deepEqual([a.data.points, b.data.points, b.data.name], [5, 4, 'Zed']);
  assert.equal((await rpc('sync')).data.points, 4);
});

test('pieces that do not add up: the same is asked once more by somebody who holds nothing', async () => {
  let bag = 1;
  const srv = partServer({ sync: () => ({ gold: 5, bag: { a: bag } }) }, (e, n) => (n === 1 ? { c: { bag: ['zzzzzzz', [['.a', '1111111', 2]], [0], 9] } } : e));
  const { rpc } = client(srv);
  await rpc('sync');
  bag = 2;
  const r = await rpc('sync');
  assert.deepEqual([r.data.gold, r.data.bag], [5, { a: 2 }]);
  assert.deepEqual(srv.sent.map((s) => Object.keys(s.body.p.c[0].p).length), [0, 2, 0]);
});

test('a server before v0.41.6 answers in one piece, and nothing is lost', async () => {
  const srv = server(game());
  const { rpc } = client(srv);
  assert.equal((await rpc('sync')).data.points, 5);
  assert.equal((await rpc('sync')).data.n, 2);
  assert.deepEqual((await rpc('get_town')).data, { town: 'Hearthmoor' });
  assert.deepEqual((await rpc('get_town')).data, { town: 'Hearthmoor' });
});

const blow = (n = 0) => ({ p_action: 'attack', p_since: n, p_battle: 7 });
test('a turn of a fight goes on its own, and its answer comes in parts too', async () => {
  let hp = 40;
  const srv = partServer({ fight_action: () => ({ id: 7, status: 'active', hp: (hp -= 5), log: [{ t: 40 - hp }], hero: { name: 'Zed' } }) });
  const { rpc } = client(srv);
  const one = await rpc('fight_action', blow());
  assert.deepEqual(srv.sent[0].body, { ...blow(), p_held: {} });
  assert.deepEqual(one.data, { id: 7, status: 'active', hp: 35, log: [{ t: 5 }], hero: { name: 'Zed' } });
  const two = await rpc('fight_action', blow(1));
  assert.deepEqual(srv.sent[1].body.p_held, { id: [7], status: ['active'], hp: [35], log: h7([{ t: 5 }]), hero: h7({ name: 'Zed' }) });
  assert.deepEqual(two.data, { id: 7, status: 'active', hp: 30, log: [{ t: 10 }], hero: { name: 'Zed' } });
  assert.equal(srv.plays().length, 0);
});

test('a turn whose pieces do not add up is not made twice: the caller hears that the answer was lost', async () => {
  let turns = 0;
  const srv = partServer({ fight_action: () => ({ id: 7, turn: ++turns }) }, (e, n) => (n === 1 ? { c: { turn: ['zzzzzzz', [], [], 4] } } : e));
  const { rpc } = client(srv);
  await rpc('fight_action', blow());
  const lost = await rpc('fight_action', blow());
  assert.deepEqual([lost.status, lost.error.code, turns], [500, 'TV_LOST', 2]);
  const next = await rpc('fight_action', blow());
  assert.deepEqual(srv.sent[2].body.p_held, {}, 'from here on it holds nothing');
  assert.equal(next.data.turn, 3);
});

test('a refused turn and an older server: the refusal is passed on, and the old way is taken for good', async () => {
  const srv = partServer({ fight_action: () => { throw new Error('Not your turn'); } });
  const { rpc } = client(srv);
  assert.equal((await rpc('fight_action', blow())).error.message, 'Not your turn');
  let made = 0;
  const old = server({ fight_action: () => ({ id: 7, turn: ++made }) }), answer = old.fetch;
  old.fetch = async (i, init) => {
    if (!String(init?.body).includes('p_held')) return answer(i, init);
    old.sent.push({ url: String(i), body: JSON.parse(String(init!.body)), headers: new Headers() });
    return Response.json({ code: 'PGRST202', message: 'Could not find the function' }, { status: 404 });
  };
  const c = client(old);
  assert.equal((await c.rpc('fight_action', blow())).data.turn, 1);
  assert.equal((await c.rpc('fight_action', blow())).data.turn, 2);
  assert.deepEqual(old.sent.map((s) => 'p_held' in s.body), [true, false, false]);
});

test('the state brought by another function is the same state', async () => {
  const state = { gold: 5, name: 'Zed' };
  const srv = partServer({ sync: () => state, get_my_state: () => state });
  const { rpc } = client(srv, { read: ['sync', 'get_my_state'], act: [] });
  await rpc('sync');
  const r = await rpc('get_my_state');
  assert.deepEqual(srv.sent[1].body.p.c[0].p, { gold: [5], name: ['Zed'] });
  assert.equal(r.data.name, 'Zed');
});

// ---- v0.42.6: a call on its own is done once, however often it is sent ----

const NOW_DONE = { message: 'That went through the first time, only the answer was lost.', details: '{"k": "e_call_done", "p": []}', hint: null, code: 'P0001' };
/** A server that remembers the keys of single calls. `line` says what becomes of request n: 'ok', 'lost' (done, no answer), 'down' (never arrived), or an answer of a gateway. */
function keeper(line: (n: number) => 'ok' | 'lost' | 'down' | Response, rules: object = { once: true }, now?: () => number) {
  const s = { done: [] as string[], keys: [] as (string | null)[], went: 0 }, known = new Set<string>();
  const net = makeNet({
    retries: [5, 5], sleep: () => tick(1), hidden: () => false, now,
    fetch: async (input, init) => {
      const key = / tv\/([0-9a-f]{16})$/.exec(new Headers(init?.headers).get('x-client-info') ?? '')?.[1] ?? null;
      const what = line(s.keys.push(key) - 1);
      if (what === 'down') throw new TypeError('Failed to fetch');
      if (what instanceof Response) return what;
      const again = key !== null && known.has(key);
      if (!again) { s.done.push(String(input).split('/').pop()! + (init?.body as string)); if (key) known.add(key); }
      if (what === 'lost') throw new TypeError('Failed to fetch');
      return again ? Response.json(NOW_DONE, { status: 400 }) : Response.json(s.done.length);
    },
  });
  net.setRules({ read: ['peek'], act: ['do_spend'], ...rules } as any);
  net.onWent(() => { s.went++; });
  const call = async (fn: string, args: object = {}) => {
    const res = await net.fetch(URL0 + fn, { method: 'POST', headers: { 'content-type': 'application/json', 'x-client-info': 'supabase-js-web/2.0' }, body: JSON.stringify(args) });
    return res.ok ? await res.json() : (await res.json()).message;
  };
  return { ...s, s, net, call };
}

test('a single call whose answer is lost goes out again with its key, and is done once', async () => {
  const { s, call } = keeper((n) => (n === 0 ? 'lost' : 'ok'));
  assert.equal(await call('give', { gold: 100 }), NOW_DONE.message);
  assert.deepEqual([s.done, s.went], [['give{"gold":100}'], 1]);
  assert.ok(s.keys[0] && s.keys[0] === s.keys[1] && s.keys.length === 2);
  assert.equal(await call('give', { gold: 100 }), 2, 'the player gives once more, and means it');
  assert.notEqual(s.keys[2], s.keys[0]);
  // It never arrived: the second try does it.
  const down = keeper((n) => (n === 0 ? 'down' : 'ok'));
  assert.equal(await down.call('give', { gold: 100 }), 1);
  assert.deepEqual([down.s.done.length, down.s.went], [1, 0]);
});

test('the line stays away: the player\'s own next try carries the same key, for two minutes', async () => {
  let t = 1000;
  const { s, call } = keeper((n) => (n === 0 ? 'lost' : n < 3 || n === 5 || n === 6 || n === 7 ? 'down' : 'ok'), undefined, () => t);
  await assert.rejects(call('give', { gold: 100 }), /Failed to fetch/);
  assert.equal(await call('give', { gold: 50 }), 2, 'something else is something else');
  assert.equal(await call('give', { gold: 100 }), NOW_DONE.message);
  assert.deepEqual(s.done, ['give{"gold":100}', 'give{"gold":50}']);
  assert.equal(new Set([0, 1, 2, 4].map((n) => s.keys[n])).size, 1);
  await assert.rejects(call('give', { gold: 100 }), /Failed to fetch/);
  t += 121_000;
  assert.equal(await call('give', { gold: 100 }), 3);
  assert.notEqual(s.keys[8], s.keys[5]);
});

test('after a long silence nothing is sent again without the player', async () => {
  let t = 0;
  const { s, call } = keeper((n) => { t += 25_000; return n === 0 ? 'lost' : 'ok'; }, undefined, () => t);
  await assert.rejects(call('give'), /Failed to fetch/);
  assert.equal(s.keys.length, 1);
  assert.equal(await call('give'), NOW_DONE.message);
});

test('what the server says is passed on at once; a page of the gateway says nothing, so the call goes out again', async () => {
  const says = (body: object | string, status: number) => new Response(typeof body === 'string' ? body : JSON.stringify(body), { status });
  const own = keeper(() => says({ code: '57014', message: 'canceling statement due to statement timeout', details: null }, 500));
  assert.match(await own.call('give'), /statement timeout/);
  assert.equal(own.s.keys.length, 1);
  const gate = keeper((n) => (n === 0 ? says('<html>502 Bad Gateway</html>', 502) : 'ok'));
  assert.equal(await gate.call('give'), 1);
  assert.equal(gate.s.keys[0], gate.s.keys[1]);
});

test('no key for questions, the login and the tools of the admins, and none for a server that does not keep them', async () => {
  const { s, call } = keeper(() => 'ok');
  for (const fn of ['login_email', 'admin_give_gold', 'lab_step']) await call(fn);
  assert.deepEqual(s.keys, [null, null, null]);
  const old = keeper(() => 'lost', {});
  await assert.rejects(old.call('give'), /Failed to fetch/);
  assert.deepEqual(old.s.keys, [null], 'and it is not sent again');
});

test('a batch for which the server ran out of time is not sent again', async () => {
  const srv = server(game());
  srv.before = () => new Response(JSON.stringify({ code: '57014', message: 'canceling statement due to statement timeout', details: null }), { status: 500 });
  const { rpc } = client(srv);
  const [a, b] = await Promise.all([rpc('do_spend'), rpc('sync')]);
  assert.deepEqual([a.error.code, b.error.code, srv.plays().length], ['57014', '57014', 1]);
});
