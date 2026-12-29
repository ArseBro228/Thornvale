// One request for many calls (v0.31.1, migration 0221).
//
// The game talks to the database through supabase.rpc(fn, args), one HTTP request per call. This module sits
// underneath that (it is the client's fetch) and sends calls that are made close together as ONE request to
// play(), which runs them in order and answers each one. Nothing above has to know: every caller still gets
// its own answer or its own error, shaped exactly as the Data API shapes them.
//
// What travels together is decided by the server (play_info): 'read' calls (sync, polls) and 'act' calls that
// change only the player's own hero. Everything else (fights, PvP, trades, auctions, guilds, sieges, parties,
// chat) is not on the list and goes out at once, on its own, exactly as before.
//
//   - Order is kept. Calls marked as one chain (chainHeader) are skipped when an earlier call of the chain fails.
//   - An action is never held back: a batch with an action leaves in the same tick.
//   - A batch with actions carries a key. If the answer is lost the same batch is sent again with the same key,
//     and the server answers from its record instead of acting twice.
//   - One batch at a time per page, so answers arrive in the order the questions were asked.
//   - If the server has no play() (older database), or refuses a call for a batch, the call is sent directly.
//
// v0.39.6: the server does what one account asks for one thing at a time. A request that found the queue full or
// waited too long did nothing at all, so it is asked again quietly, whether it is a batch or a single call.
//
// v0.42.6: a call on its own carries a key, too, in a header that every request of the Supabase client has (x-client-info). When its answer is
// lost the same call goes out again with the same key, and so does the player's own next try: what went through the first time is not
// done twice, the server says so (e_call_done) and the game looks at how things stand.
import { store } from './store.ts';
import { ALONE_IN_PARTS, heldHashes, IN_PARTS, mergeParts, whole as fromParts, type Held, type PartAnswer } from './parts.ts';

export const CHAIN_HEADER = 'x-tv-chain';
/** Header value that puts a call into chain `id` at position `pos` (0 first). */
export const chainHeader = (id: string, pos: number) => `${id}.${pos}`;

export type Rules = { read: string[]; act: string[]; max?: number; /** The server remembers the keys of single calls. */ once?: boolean };
export type BatchInfo = { rev: number; hs: string | null; hadState: boolean; serverTime: number; calls: number };
type Fetch = (input: RequestInfo | URL, init?: RequestInit) => Promise<Response>;

type Call = {
  fn: string; kind: 'read' | 'act'; args: unknown; url: string; headers: Headers; body: string;
  chain: string | null; pos: number; cond: boolean;
  resolve: (r: Response) => void; reject: (e: unknown) => void;
  /** Others who asked the very same question while this one waited: they share its answer. */
  more: { resolve: (r: Response) => void; reject: (e: unknown) => void }[];
};
type Entry = PartAnswer & { d?: unknown; h?: string; e?: [string, string | null, string | null, string]; s?: 1 | 2 };
type Answer = { v: number; rev: number; t: number; hs: string | null; dup: boolean; r: Entry[] };

export type NetOptions = {
  fetch?: Fetch;
  /** How long reads wait for company, ms. */
  window?: number;
  /** Delays between tries of a batch whose answer never came, ms. */
  retries?: number[];
  /** Delays before a single call that the server did not begin (e_play_busy) is asked again, ms. */
  busy?: number[];
  /** The longest silence while a batch is on its way (no headers, or no further piece of the answer), ms. */
  timeout?: number;
  /** The same for calls that go out on their own. */
  directTimeout?: number;
  /** How many requests to the Data API may be on their way at once, beside a batch. */
  lanes?: number;
  now?: () => number;
  sleep?: (ms: number) => Promise<void>;
  hidden?: () => boolean;
};

// A read is asked with the hash of the answer the client holds, and the server sends "unchanged" instead of the same thing again.
// Not so where that saves nothing: answers of a few bytes, and the hero's state, which carries the time (it comes in parts).
const ALWAYS_WHOLE = new Set(['sync', 'get_my_state', 'pulse', 'hero_stamp', 'is_admin', 'mail_count', 'rng_seeds', 'online_now', 'while_away']);
// Answers that are the hero's whole state: they get the batch's revision written into them (_rev).
const STATE = new Set(['sync', 'get_my_state']);
/** So many answers are kept at most (an account that looks at many things). */
const KEEP = 40;

const text = (body: string, status = 200) => new Response(body, { status, headers: { 'content-type': 'application/json; charset=utf-8' } });
/** Answers a call (and everyone who shares its answer), each with a Response of their own. */
function done(c: Call, body: unknown, status = 200, raw = false) {
  const t = raw ? (body as string) : JSON.stringify(body ?? null);
  c.resolve(text(t, status));
  for (const m of c.more) m.resolve(text(t, status));
}
function fail(c: Call, e: unknown) {
  c.reject(e);
  for (const m of c.more) m.reject(e);
}

function randomId(): string {
  const b = new Uint8Array(12);
  globalThis.crypto.getRandomValues(b);
  let s = '';
  for (const x of b) s += (x < 16 ? '0' : '') + x.toString(16);
  return s;
}
const detailCode = (details: unknown): { k?: string; p?: unknown[] } => {
  try { return typeof details === 'string' ? JSON.parse(details) : {}; } catch { return {}; }
};

/** The server undid (or never began) this call: another request of the same account was running, or two calls stood in each other's way. */
export async function notBegun(r: Response): Promise<boolean> {
  if (r.status !== 400 && r.status !== 500) return false;
  try {
    const e = await r.clone().json() as { code?: string; details?: string };
    return e?.code === '40P01' || e?.code === '55P03' || detailCode(e?.details).k === 'e_play_busy';
  } catch { return false; }
}

/** The code of an error that comes from the database (which then undid everything), or null: a gateway's page, or a body that broke off. */
async function errorOf(r: Response): Promise<{ code: string; k?: string } | null> {
  try {
    const e = await r.clone().json() as { code?: unknown; details?: unknown };
    return typeof e?.code === 'string' ? { code: e.code, k: detailCode(e.details).k } : null;
  } catch { return null; }
}

const SILENT = 'no-answer-in-time';
/** So long the key of a call without an answer is kept for the player's next try, ms. */
const LOST_FOR = 120_000;

export function makeNet(opts: NetOptions = {}) {
  const once: Fetch = opts.fetch ?? ((i, n) => globalThis.fetch(i, n));
  const BUSY = opts.busy ?? [300, 900, 1800];
  /** One request; a function call that the server did not begin is asked again. */
  const base: Fetch = async (input, init) => {
    let r = await once(input, init);
    const url = typeof input === 'string' ? input : input instanceof URL ? input.href : input.url;
    if (typeof init?.body !== 'string' || !/\/rest\/v1\/rpc\/(?!play$)/.test(url)) return r;
    const until = now() + 12_000;
    for (const ms of BUSY) {
      if (now() > until || init.signal?.aborted || !(await notBegun(r))) break;
      stats.retries++;
      await sleep(ms);
      r = await once(input, init);
    }
    return r;
  };
  const WINDOW = opts.window ?? 20;
  const RETRIES = opts.retries ?? [400, 1500];
  const TIMEOUT = opts.timeout ?? 20_000;
  const DIRECT = opts.directTimeout ?? 25_000;
  const LANES = Math.max(1, opts.lanes ?? 4);
  const now = opts.now ?? (() => Date.now());
  const sleep = opts.sleep ?? ((ms: number) => new Promise<void>((r) => setTimeout(r, ms)));
  const hidden = opts.hidden ?? (() => typeof document !== 'undefined' && document.visibilityState === 'hidden');

  let read = new Set<string>();
  let act = new Set<string>();
  let max = 24;
  let on = false;
  let keyed = false;
  /** Single calls whose answer never came, by what was asked. */
  const lost = new Map<string, { key: string; at: number }>();
  const inst = randomId();
  let seq = 0;
  let queue: Call[] = [];
  let inflight = false;
  let timer: ReturnType<typeof setTimeout> | null = null;
  let soon = false;
  /** The last answer to each question, whole or in parts. */
  type Kept = { h: string; d?: unknown; parts?: Held };
  const held = new Map<string, Kept>();
  // The hero's state is one thing, whichever function brought it; party_state() is told in its arguments what we show.
  const slot = (c: Call) => (STATE.has(c.fn) ? 'state' : c.fn === 'party_state' ? c.fn : c.fn + c.body);
  function hold(at: string, k: Kept) {
    held.delete(at);
    held.set(at, k);
    if (held.size > KEEP) held.delete(held.keys().next().value!);
  }
  let aloneOk = true;      // until a server without p_held says otherwise
  const listeners = new Set<(b: BatchInfo) => void>();
  const stats = { batches: 0, calls: 0, direct: 0, retries: 0, unchanged: 0, shared: 0 };
  let skew = 0;       // server clock minus ours, ms
  let rev = 0;

  function setRules(r: Rules | null) {
    keyed = r?.once === true;
    if (!r || !Array.isArray(r.read) || !Array.isArray(r.act)) { on = false; return; }
    read = new Set(r.read);
    act = new Set(r.act);
    max = Math.max(1, Math.min(r.max ?? 24, 64));
    on = true;
  }
  /** Forget everything that belongs to one player (sign-out). */
  function reset() {
    held.clear();
    lost.clear();
    rev = 0;
  }

  let up = true;
  const lines = new Set<(up: boolean) => void>();
  const went = new Set<() => void>();
  const line = (now: boolean) => { if (now !== up) { up = now; for (const l of lines) l(up); } };
  let renew: ((sent: string) => Promise<string | null>) | null = null;

  /**
   * v0.39.8: one request with its whole answer. The clock runs until the last piece of it is here (it used to stop at the
   * headers, and an answer that broke off in the middle held up everything behind it for minutes), and starts again
   * with each piece, so a big table over a slow line is no reason to give up.
   */
  async function whole(input: RequestInfo | URL, init: RequestInit | undefined, ms: number): Promise<Response> {
    if (init?.signal) return base(input, init);     // the caller keeps the time
    const ctl = new AbortController();
    let t: ReturnType<typeof setTimeout> | undefined, giveUp = (_: unknown) => {};
    const late = new Promise<never>((_, no) => { giveUp = no; });
    const wind = () => { clearTimeout(t); t = setTimeout(() => { giveUp(new TypeError(SILENT)); ctl.abort(); }, ms); };
    const get = async () => {
      const r = await base(input, { ...init, signal: ctl.signal });
      if (!r.body) return r;
      const parts: Uint8Array<ArrayBuffer>[] = [], from = r.body.getReader();
      for (;;) {
        wind();
        const { done: end, value } = await from.read();
        if (end) break;
        parts.push(value);
      }
      const h = new Headers(r.headers);
      h.delete('content-length');
      h.delete('content-encoding');
      return new Response(parts.length ? new Blob(parts) : null, { status: r.status, statusText: r.statusText, headers: h });
    };
    wind();
    const going = get();
    going.catch(() => {});
    try {
      const r = await Promise.race([going, late]);
      line(true);
      return r;
    } catch (e) {
      line(false);
      throw e;
    } finally {
      clearTimeout(t);
    }
  }
  // v0.41.5: a page that opens asks for some thirty tables, the admin panel for ten things. Sent all at once, each takes a
  // connection of its own on the database, and every new connection there costs 25 to 45 MB: two pages opening together
  // filled the small server's memory and everybody waited. So only a few go at a time. A batch (what the hero does) never
  // waits here, and neither do logins; a function call goes before a table.
  let busyLanes = 0;
  type Waiter = { go: () => void; drop: (e: unknown) => void };
  const calls: Waiter[] = [], tables: Waiter[] = [];
  async function inLane(url: string, send: () => Promise<Response>): Promise<Response> {
    if (!url.includes('/rest/v1/') || url.endsWith('/rpc/play')) return send();
    if (busyLanes < LANES) busyLanes++;
    else await new Promise<void>((go, drop) => { (url.includes('/rest/v1/rpc/') ? calls : tables).push({ go, drop }); });
    try {
      return await send();
    } catch (e) {
      // The server is silent: whoever waits behind this one would only wait as long again, one after another.
      if (e instanceof TypeError && e.message === SILENT) for (const w of [...calls.splice(0), ...tables.splice(0)]) w.drop(e);
      throw e;
    } finally {
      const next = calls.shift() ?? tables.shift();
      if (next) next.go(); else busyLanes--;       // the lane goes over to the next one as it is
    }
  }
  // v0.42.9: the admin panel and the Test lab ask one thing at a time. The server works on only two requests at once, for
  // everybody: the panel's pages, sent side by side and one hard on the other, left the players' requests waiting until
  // they ran out of time.
  let toolBusy = false;
  const tools: Waiter[] = [];
  async function inTurn(url: string, send: () => Promise<Response>): Promise<Response> {
    if (!/\/rest\/v1\/rpc\/(admin|lab)_/.test(url)) return send();
    if (toolBusy) await new Promise<void>((go, drop) => { tools.push({ go, drop }); });
    else toolBusy = true;
    try {
      return await send();
    } catch (e) {
      if (e instanceof TypeError && e.message === SILENT) for (const w of tools.splice(0)) w.drop(e);
      throw e;
    } finally {
      const next = tools.shift();
      if (next) next.go(); else toolBusy = false;   // the turn goes over to the next one as it is
    }
  }
  const address = (input: RequestInfo | URL) => (typeof input === 'string' ? input : input instanceof URL ? input.href : input.url);
  /** v0.39.8: a login the server calls expired (a device whose clock is slow does not notice by itself) is renewed once and the request sent again: a 401 means that nothing was done. */
  const reach = (input: RequestInfo | URL, init?: RequestInit, ms = DIRECT): Promise<Response> => {
    const url = address(input);
    return inTurn(url, () => inLane(url, () => ask(input, init, ms)));
  };
  async function ask(input: RequestInfo | URL, init: RequestInit | undefined, ms: number): Promise<Response> {
    const r = await whole(input, init, ms);
    if (r.status !== 401 || !renew || !/jwt expired/i.test(await r.clone().text())) return r;
    const headers = new Headers(init?.headers), sent = headers.get('authorization')?.replace(/^Bearer /, '') ?? '';
    const token = await renew(sent).catch(() => null);
    if (!token || token === sent) return r;
    headers.set('authorization', `Bearer ${token}`);
    return whole(input, { ...init, headers }, ms);
  }

  /**
   * v0.42.6: a call on its own, done once however often it is sent. Questions can be asked again anyway, and for the login and the tools of the admins
   * and of the test lab the server keeps no keys: those go out as they are.
   */
  async function onceOnly(fn: string, input: RequestInfo | URL, init: RequestInit): Promise<Response> {
    if (!keyed || read.has(fn) || /^(admin|lab|login)_/.test(fn)) return reach(input, init);
    const what = `${fn} ${init.body as string}`, old = lost.get(what), begun = now();
    const key = old && begun - old.at < LOST_FOR ? old.key : randomId().slice(0, 16);
    const headers = new Headers(init.headers);
    headers.set('x-client-info', `${headers.get('x-client-info') ?? 'thornvale'} tv/${key}`);
    lost.delete(what);
    for (let attempt = 0; ; attempt++) {
      let failed: unknown = null, res: Response | null = null;
      try { res = await reach(input, { ...init, headers }); } catch (e) { failed = e; }
      if (res) {
        const e = res.ok ? null : await errorOf(res);
        if (e?.k === 'e_call_done') for (const f of went) { try { f(); } catch { /* a listener's problem is not the call's */ } }
        if (res.status < 500 || e) return res;
      }
      // Nobody knows whether it was done. After a long silence the player decides whether to try again, and the key is kept for that.
      if (attempt >= RETRIES.length || now() - begun > 12_000) {
        lost.set(what, { key, at: now() });
        if (lost.size > 20) lost.delete(lost.keys().next().value!);
        if (res) return res;
        throw failed;
      }
      stats.retries++;
      await sleep(RETRIES[attempt]);
    }
  }

  const direct = (c: Call) => {
    stats.direct++;
    onceOnly(c.fn, c.url, { method: 'POST', headers: c.headers, body: c.body }).then(async (r) => {
      if (!c.more.length) { c.resolve(r); return; }
      done(c, await r.text(), r.status, true);
    }, (e) => fail(c, e));
  };

  async function netFetch(input: RequestInfo | URL, init?: RequestInit): Promise<Response> {
    const headers = new Headers(init?.headers);
    // The chain mark is ours alone: it must never reach the server (it is not an allowed CORS header).
    const mark = headers.get(CHAIN_HEADER);
    if (mark !== null) { headers.delete(CHAIN_HEADER); init = { ...init, headers }; }
    if (!on || !init || (init.method ?? 'GET').toUpperCase() !== 'POST' || typeof init.body !== 'string' || init.signal) return reach(input, init);
    const url = typeof input === 'string' ? input : input instanceof URL ? input.href : input.url;
    const m = /\/rest\/v1\/rpc\/([a-z0-9_]+)$/.exec(url);
    if (!m) return reach(input, init);
    const fn = m[1];
    const kind = act.has(fn) ? 'act' : read.has(fn) ? 'read' : null;
    if (!kind && aloneOk && ALONE_IN_PARTS.has(fn)) return aloneInParts(fn, input, init);
    // Anything asked for in a special shape (one row, a count, CSV) is left to the Data API itself.
    const accept = headers.get('accept') ?? '';
    if (!kind || headers.get('prefer') || (accept && !/application\/json|\*\/\*/.test(accept)) || /vnd\.pgrst/.test(accept)) return onceOnly(fn, input, init);
    let args: unknown;
    try { args = JSON.parse(init.body || '{}'); } catch { return reach(input, init); }
    if (!args || typeof args !== 'object' || Array.isArray(args)) return reach(input, init);
    const dot = mark ? mark.lastIndexOf('.') : -1;
    return new Promise<Response>((resolve, reject) => {
      // The same question already waits (two parts of the screen asking at once): one answer serves both. Not across an action:
      // whoever asks after it wants to know how things stand then.
      const twin = kind === 'read' && !mark ? queue.slice(queue.map((c) => c.kind).lastIndexOf('act') + 1).find((c) => c.fn === fn && !c.chain && c.body === init!.body) : undefined;
      if (twin) { stats.shared++; twin.more.push({ resolve, reject }); return; }
      queue.push({
        fn, kind, args, url, headers, body: init!.body as string,
        chain: mark ? (dot > 0 ? mark.slice(0, dot) : mark) : null, pos: mark && dot > 0 ? Number(mark.slice(dot + 1)) || 0 : 0,
        cond: kind === 'read' && !ALWAYS_WHOLE.has(fn), resolve, reject, more: [],
      });
      schedule(kind === 'act');
    });
  }

  /** v0.41.6: a call on its own whose answer comes in parts. */
  async function aloneInParts(fn: string, input: RequestInfo | URL, init: RequestInit): Promise<Response> {
    const prior = held.get(fn)?.parts;
    const r = await onceOnly(fn, input, { ...init, body: JSON.stringify({ ...JSON.parse(init.body as string), p_held: heldHashes(prior) }) });
    // An older server knows no function with p_held: nothing was done, so it is asked again the old way, now and from now on.
    if (r.status === 404) { aloneOk = false; return onceOnly(fn, input, init); }
    if (!r.ok) return r;
    const e = (await r.json()) as Entry | null;
    if (!e || !(e.u || e.c || e.z)) return text(JSON.stringify(e && 'd' in e ? e.d ?? null : e));
    const parts = e.u ? prior ?? new Map() : mergeParts(prior, e);
    // The pieces do not add up. The call was made, so it is not made again: the caller looks at how things stand.
    if (!parts) { held.delete(fn); return text(JSON.stringify({ message: 'No answer for this call', details: null, hint: null, code: 'TV_LOST' }), 500); }
    hold(fn, { h: '', parts });
    return text(JSON.stringify(fromParts(parts)));
  }

  function schedule(atOnce: boolean) {
    if (inflight) return;                 // the batch on its way takes the queue with it when it returns
    if (atOnce || hidden() || WINDOW <= 0) {
      if (timer) { clearTimeout(timer); timer = null; }
      if (soon) return;
      soon = true;
      // A macrotask, not a microtask: calls started in the same tick reach us a few promise hops apart.
      setTimeout(() => { soon = false; void flush(); }, 0);
    } else if (!timer && !soon) {
      timer = setTimeout(() => { timer = null; void flush(); }, WINDOW);
    }
  }

  /** Takes the next batch off the queue: at most `max` calls, chains kept whole and in their own order. */
  function take(): Call[] {
    // Members of one chain are put side by side, in position order, where the chain's first member stands.
    const seen = new Set<string>();
    const ordered: Call[] = [];
    for (const c of queue) {
      if (!c.chain) { ordered.push(c); continue; }
      if (seen.has(c.chain)) continue;
      seen.add(c.chain);
      ordered.push(...queue.filter((x) => x.chain === c.chain).sort((a, b) => a.pos - b.pos));
    }
    let n = Math.min(max, ordered.length);
    // Do not cut a chain in two (unless it alone is longer than a batch may be).
    while (n > 0 && n < ordered.length && ordered[n].chain && ordered[n].chain === ordered[n - 1].chain) n--;
    if (n === 0) n = Math.min(max, ordered.length);
    queue = ordered.slice(n);
    return ordered.slice(0, n);
  }

  async function flush() {
    if (inflight || !queue.length) return;
    inflight = true;
    const batch = take();
    try {
      await send(batch);
    } catch (e) {
      for (const c of batch) fail(c, e);
    } finally {
      inflight = false;
      if (queue.length) schedule(queue.some((c) => c.kind === 'act'));
    }
  }

  async function send(batch: Call[]) {
    const hasAct = batch.some((c) => c.kind === 'act');
    // The answer each call holds right now, looked up before sending: a batch can carry the same question twice, and both
    // answers say what changed since this one.
    const prior = batch.map((c) => held.get(slot(c)));
    const envelope: Record<string, unknown> = {
      i: inst,
      t: now() + skew,
      c: batch.map((c, i) => {
        const one: Record<string, unknown> = { f: c.fn };
        if (c.args && Object.keys(c.args as object).length) one.a = c.args;
        if (c.chain) one.g = c.chain;
        if (c.cond) one.h = prior[i]?.h ?? '';
        if (IN_PARTS.has(c.fn)) one.p = heldHashes(prior[i]?.parts);
        return one;
      }),
    };
    if (hasAct) { envelope.k = randomId(); envelope.n = ++seq; }
    const url = batch[0].url.replace(/\/rpc\/[a-z0-9_]+$/, '/rpc/play');
    const headers = new Headers(batch[0].headers);
    let res: Response | null = null;
    let fixes = 0;
    for (let attempt = 0; ; attempt++) {
      let failed: unknown = null;
      try {
        res = await reach(url, { method: 'POST', headers, body: JSON.stringify({ p: envelope }) }, TIMEOUT);
      } catch (e) {
        failed = e;
      }
      // No answer, or the gateway gave up: the same batch again, with the same key. Whatever the first one
      // did is on record, so nothing can happen twice. (v0.42.6: not when the server ran out of time, 57014: it would again.)
      if (failed || (res && res.status >= 500 && (await errorOf(res))?.code !== '57014')) {
        if (attempt < RETRIES.length) { stats.retries++; await sleep(RETRIES[attempt]); continue; }
        if (failed) throw failed;
      }
      if (res && !res.ok && fixes < 2) {
        const body = await res.text();
        let err: { message?: string; details?: string; code?: string } = {};
        try { err = JSON.parse(body); } catch { /* not JSON */ }
        const d = detailCode(err.details);
        if (res.status === 404 || err.code === 'PGRST202') {
          // This database has no play(): work as before from now on.
          on = false;
          for (const c of batch) direct(c);
          return;
        }
        if (d.k === 'e_play_stale' && typeof d.p?.[0] === 'number') {
          skew = (d.p[0] as number) - now();      // our clock is off: take the server's
          envelope.t = now() + skew;
          fixes++; continue;
        }
        if (d.k === 'e_play_order' && typeof d.p?.[0] === 'number') {
          seq = Math.max(seq, d.p[0] as number);
          envelope.n = ++seq;
          fixes++; continue;
        }
        if (d.k === 'e_play_busy') { fixes++; await sleep(500); continue; }
        // Refused as a whole (rate limit, signed out...): every caller gets the refusal.
        for (const c of batch) done(c, body, res.status, true);
        return;
      }
      break;
    }
    if (!res) throw new Error('No answer');
    if (!res.ok) {
      const body = await res.text();
      for (const c of batch) done(c, body, res.status, true);
      return;
    }
    const out = (await res.json()) as Answer;
    stats.batches++;
    stats.calls += batch.length;
    if (typeof out.t === 'number') skew = out.t - now();
    if (typeof out.rev === 'number' && out.rev > rev) rev = out.rev;
    let hadState = false;
    const again: Call[] = [];
    batch.forEach((c, i) => {
      const e = out.r?.[i];
      if (!e) { done(c, { message: 'No answer for this call', details: null, hint: null, code: 'TV_LOST' }, 500); return; }
      if (e.e) {
        if (detailCode(e.e[1]).k === 'e_play_direct') {
          // The server no longer lets this one travel in a batch: send it on its own, now and from now on.
          read.delete(c.fn); act.delete(c.fn);
          direct(c);
        } else {
          done(c, { message: e.e[0], details: e.e[1], hint: e.e[2], code: e.e[3] }, 400);
        }
      } else if (e.s === 1) {
        done(c, { message: 'Skipped: an earlier step failed', details: null, hint: null, code: 'TV_SKIP' }, 409);
      } else if (e.s === 2) {
        again.push(c);                    // the server ran out of time before this one: it goes first next time
      } else {
        let kept: Kept;
        if (e.u) {
          stats.unchanged++;
          kept = prior[i] ?? { h: '', parts: new Map() };   // nothing held and nothing to add: {}
        } else if (e.c || e.z) {
          const parts = mergeParts(prior[i]?.parts, e);
          // The pieces do not add up: ask once more, as somebody who holds nothing.
          if (!parts) { held.delete(slot(c)); again.push(c); return; }
          kept = { h: e.h ?? '', parts };
        } else {
          kept = { h: e.h ?? '', d: e.d };
        }
        if (kept.parts || (c.cond && kept.h)) hold(slot(c), kept);
        let d = kept.parts ? fromParts(kept.parts) : kept.d;
        if (STATE.has(c.fn) && d && typeof d === 'object') { d = { ...(d as object), _rev: out.rev }; hadState = true; }
        done(c, d);
      }
    });
    if (again.length) queue.unshift(...again);
    const info: BatchInfo = { rev: out.rev, hs: out.hs ?? null, hadState, serverTime: out.t, calls: batch.length };
    for (const l of listeners) { try { l(info); } catch { /* a listener's problem is not the batch's */ } }
  }

  return {
    fetch: netFetch as Fetch,
    setRules,
    reset,
    /** Runs after every answered batch (state revision, the hero's stamp). Returns the way to stop listening. */
    onBatch(fn: (b: BatchInfo) => void) { listeners.add(fn); return () => { listeners.delete(fn); }; },
    /** Runs when the server stops answering at all (false) and when it answers again (true). Returns the way to stop listening. */
    onLine(fn: (up: boolean) => void) { lines.add(fn); return () => { lines.delete(fn); }; },
    /** Runs when the server says that a call had gone through whose answer was lost: what is on screen is older than that. Returns the way to stop listening. */
    onWent(fn: () => void) { went.add(fn); return () => { went.delete(fn); }; },
    /** How to get a new login token when the server calls the sent one expired. */
    setRenew(fn: (sent: string) => Promise<string | null>) { renew = fn; },
    get on() { return on; },
    get stats() { return stats; },
    get rev() { return rev; },
    /** The server's clock, as far as the last answer told. */
    serverNow: () => now() + skew,
    kindOf: (fn: string) => (act.has(fn) ? 'act' : read.has(fn) ? 'read' : null),
  };
}

/** The game's one transport (wired into the Supabase client in supabase.ts). */
export const net = makeNet();

const RULES_KEY = 'tv-play-rules';
/** The rules kept from the last visit, so the very first requests of a visit can already travel together.
 *  They may be out of date: the server refuses what it no longer allows and that call is then sent directly. */
export function rulesFromLastVisit() {
  const r = store.json<Rules | null>(RULES_KEY, null);
  if (r) net.setRules(r);
}
export function keepRules(r: Rules | null) {
  net.setRules(r);
  if (r) store.setJson(RULES_KEY, { read: r.read, act: r.act, max: r.max, once: r.once });
  else store.del(RULES_KEY);
}
