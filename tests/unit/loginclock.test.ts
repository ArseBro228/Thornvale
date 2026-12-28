// v0.40.7: a login lasts as long on a device whose clock is wrong, a busy login server ends no login, and neither does a full storage.
import test from 'node:test';
import assert from 'node:assert/strict';
import { createClient } from '@supabase/supabase-js';
import { bringLogin, keptUser, loginAnswer } from '../../src/lib/authlink.ts';
import { store } from '../../src/lib/store.ts';

const HOUR = 3600, realNow = Date.now;
const b = (o: object) => Buffer.from(JSON.stringify(o)).toString('base64url');
const KEY = 'sb-test-auth-token';

/** A login server with the right clock; `busy` answers of it say "too many requests". */
function server() {
  const s = { renewals: 0, busy: 0, logins: 0 };
  const session = () => {
    const at = Math.floor(realNow() / 1000);
    return { access_token: `${b({ alg: 'HS256' })}.${b({ sub: 'u1', exp: at + HOUR })}.sig`, token_type: 'bearer', expires_in: HOUR, expires_at: at + HOUR, refresh_token: `r${++s.logins}`, user: { id: 'u1', is_anonymous: true } };
  };
  const json = (o: object, status = 200) => new Response(JSON.stringify(o), { status, headers: { 'content-type': 'application/json' } });
  const fetch = async (input: RequestInfo | URL) => {
    const u = String(input);
    if (u.includes('/signup')) return loginAnswer(u, json(session()));
    if (!u.includes('/token')) return json([]);
    s.renewals++;
    if (s.busy > 0) { s.busy--; return loginAnswer(u, json({ code: 429, error_code: 'over_request_rate_limit', msg: 'Request rate limit reached' }, 429)); }
    return loginAnswer(u, json(session()));
  };
  const open = () => createClient('http://localhost:1', 'key', { auth: { persistSession: true, autoRefreshToken: false, detectSessionInUrl: false, storageKey: KEY, storage: { getItem: store.get, setItem: store.set, removeItem: store.del } }, global: { fetch } });
  return { s, open };
}

for (const ahead of [2, -3]) test(`the clock of the device is ${Math.abs(ahead)} h ${ahead > 0 ? 'ahead' : 'behind'}: a new login is good for its hour`, async (t) => {
  Date.now = () => realNow() + ahead * HOUR * 1000;
  t.after(() => { Date.now = realNow; store.del(KEY); });
  const { s, open } = server();
  await open().auth.signInAnonymously();
  for (let visit = 0; visit < 3; visit++) { const c = open(); for (let i = 0; i < 5; i++) assert.equal((await c.auth.getSession()).data.session?.user.id, 'u1'); }
  assert.equal(s.renewals, 0);
});

test('a login kept from before needs one renewal, also when the server is busy at first', async (t) => {
  Date.now = () => realNow() + 2 * HOUR * 1000;
  t.after(() => { Date.now = realNow; store.del(KEY); });
  const { s, open } = server();
  const at = Math.floor(realNow() / 1000);
  store.set(KEY, JSON.stringify({ access_token: `${b({ alg: 'HS256' })}.${b({ sub: 'u1', exp: at + HOUR })}.sig`, token_type: 'bearer', expires_in: HOUR, expires_at: at + HOUR, refresh_token: 'old', user: { id: 'u1', is_anonymous: true } }));
  s.busy = 2;
  const c = open();
  assert.equal((await c.auth.getSession()).data.session?.user.id, 'u1');
  assert.equal(keptUser(store.get(KEY))?.id, 'u1', 'the login stays on the device');
  assert.equal(s.renewals, 3, 'two refusals and one renewal');
  for (let i = 0; i < 5; i++) await open().auth.getSession();
  assert.equal(s.renewals, 3);
});

test('only the answers of the login server are touched, and a refused password still says so', async () => {
  const other = new Response('{"expires_in":5}'), no = new Response('{}', { status: 429 });
  assert.equal(await loginAnswer('http://x/rest/v1/rpc/play', other), other);
  assert.equal(await loginAnswer('http://x/auth/v1/token?grant_type=password', no), no);
  assert.equal((await (await loginAnswer('http://x/auth/v1/signup', new Response('{"id":"u","email":"a@b.c"}'))).json()).id, 'u');
});

test('a full storage: the login is still read, and a renewed one lasts for the visit', async (t) => {
  const kept = new Map<string, string>(), was = Object.getOwnPropertyDescriptor(globalThis, 'localStorage');
  let full = false;
  Object.defineProperty(globalThis, 'localStorage', { configurable: true, value: { getItem: (k: string) => kept.get(k) ?? null, setItem: (k: string, v: string) => { if (full) throw new Error('QuotaExceededError'); kept.set(k, v); }, removeItem: (k: string) => { kept.delete(k); } } });
  t.after(() => { store.del(KEY); if (was) Object.defineProperty(globalThis, 'localStorage', was); else delete (globalThis as { localStorage?: unknown }).localStorage; });
  const { s, open } = server();
  const at = Math.floor(realNow() / 1000) - 10 * HOUR;
  store.set(KEY, JSON.stringify({ access_token: `${b({ alg: 'HS256' })}.${b({ sub: 'u1', exp: at })}.sig`, token_type: 'bearer', expires_in: HOUR, expires_at: at, refresh_token: 'old', user: { id: 'u1', is_anonymous: true } }));
  full = true;
  assert.equal((await open().auth.getSession()).data.session?.user.id, 'u1');
  assert.equal((await open().auth.getSession()).data.session?.user.id, 'u1');
  assert.equal(s.renewals, 1);
});

test('v0.42.6: the game moves to another project: the device keeps its login and renews it at the first use', async (t) => {
  const OLD = 'sb-oldproject-auth-token';
  t.after(() => { store.del(KEY); store.del(OLD); });
  const { s, open } = server();
  await open().auth.signInAnonymously();
  store.set(OLD, store.get(KEY)!); store.del(KEY);
  bringLogin(store, undefined, KEY);
  assert.ok(store.get(OLD) && !store.get(KEY), 'only a build that knows the old project does it');
  bringLogin(store, 'oldproject', KEY);
  assert.equal(store.get(OLD), null);
  assert.equal((await open().auth.getSession()).data.session?.user.id, 'u1');
  assert.equal(s.renewals, 1);
  // Whoever is logged in to the new one stays so, and nonsense is no login.
  const now = store.get(KEY);
  store.set(OLD, now!.replace('u1', 'u2'));
  bringLogin(store, 'oldproject', KEY);
  assert.deepEqual([store.get(KEY), store.get(OLD)], [now, null]);
  store.del(KEY); store.set(OLD, 'nonsense');
  bringLogin(store, 'oldproject', KEY);
  assert.equal(store.get(KEY), null);
});
