#!/usr/bin/env node
// Checks that need real, simultaneous HTTP requests (the tests in tests/db run inside one transaction and cannot
// show what happens when two requests race). Run against the local stack after migration 0221:
//
//   node tests/load/checks.mjs
import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import { API, ANON, connect, players, mint, b64 } from './lib.mjs';

const db = await connect();
const [a, b] = await players(db, 2);
let failed = 0;
const check = async (name, fn) => {
  try { await fn(); console.log(`ok    ${name}`); } catch (e) { failed++; console.log(`FAIL  ${name}\n      ${String(e.message).split('\n').slice(0, 6).join('\n      ')}`); }
};
const post = async (token, fn, body) => {
  const res = await fetch(`${API}/rest/v1/rpc/${fn}`, { method: 'POST', body: JSON.stringify(body),
    headers: { apikey: ANON, ...(token ? { authorization: `Bearer ${token}` } : {}), 'content-type': 'application/json' } });
  const text = await res.text();
  let data = null; try { data = JSON.parse(text); } catch { /* empty */ }
  return { status: res.status, data, k: (() => { try { return JSON.parse(data.details).k; } catch { return null; } })() };
};
const key = () => randomBytes(12).toString('hex');
const env = (c, over = {}) => ({ p: { k: key(), i: 'checks', t: Date.now(), c, ...over } });
const hero = async (p) => (await db.query('select str, stat_points, gold from public.characters where id = $1', [p.hid])).rows[0];
const setPoints = (p, n) => db.query('update public.characters set stat_points = $2 where id = $1', [p.hid, n]);
const spend = [{ f: 'allocate_stat', a: { p_stat: 'str', p_amount: 1 } }];
let seq = 1000;

await check('20 requests at once, 1 stat point: exactly one spends it', async () => {
  await setPoints(a, 1);
  const before = await hero(a);
  const all = await Promise.all(Array.from({ length: 20 }, (_, i) => post(a.token, 'play', env(spend, { i: `race-${i}` }))));
  const won = all.filter((r) => r.status === 200 && r.data.r[0].d !== undefined && !r.data.r[0].e).length;
  const after = await hero(a);
  assert.equal(after.str - before.str, 1, 'strength went up by more than the one point');
  assert.equal(after.stat_points, 0);
  assert.equal(won, 1, `${won} requests were told they spent the point`);
  assert.ok(all.every((r) => r.status === 200 || r.k === 'e_play_busy'), 'unexpected failure: ' + JSON.stringify(all.find((r) => r.status !== 200 && r.k !== 'e_play_busy')));
});

await check('the same batch sent 20 times at once (same key): runs once, every answer agrees', async () => {
  await setPoints(a, 50);
  const before = await hero(a);
  const body = env(spend, { n: ++seq });
  const all = await Promise.all(Array.from({ length: 20 }, () => post(a.token, 'play', body)));
  const after = await hero(a);
  assert.equal(after.str - before.str, 1);
  assert.equal(after.stat_points, 49);
  const good = all.filter((r) => r.status === 200);
  assert.ok(good.length >= 1);
  assert.equal(good.filter((r) => !r.data.dup).length, 1, 'more than one request ran the action');
  assert.ok(all.every((r) => r.status === 200 || r.k === 'e_play_busy'));
  for (const r of good) assert.deepEqual(r.data.r[0], good[0].data.r[0]);
});

await check('replay: a captured request sent again later does nothing (and cannot be re-used for something else)', async () => {
  await setPoints(a, 50);
  const body = env(spend, { n: ++seq });
  const first = await post(a.token, 'play', body);
  assert.equal(first.status, 200);
  const before = await hero(a);
  for (let i = 0; i < 5; i++) { const r = await post(a.token, 'play', body); assert.equal(r.data.dup, true); }
  assert.deepEqual(await hero(a), before);
  const twisted = await post(a.token, 'play', { p: { ...body.p, c: [{ f: 'allocate_stat', a: { p_stat: 'str', p_amount: 40 } }] } });
  assert.equal(twisted.k, 'e_play_key_reuse');
  // someone else replaying it with their own token only ever acts on their own hero
  await setPoints(b, 5);
  const other = await post(b.token, 'play', body);
  assert.equal(other.status, 200);
  assert.equal((await hero(b)).stat_points, 4);
  assert.deepEqual(await hero(a), before);
});

await check('order: two actions racing with reversed sequence numbers never both apply out of order', async () => {
  await setPoints(a, 50);
  const n1 = ++seq, n2 = ++seq;
  const late = await post(a.token, 'play', env(spend, { n: n2, i: 'ord' }));
  const early = await post(a.token, 'play', env(spend, { n: n1, i: 'ord' }));
  assert.equal(late.status, 200);
  assert.equal(early.k, 'e_play_order');
  assert.equal((await hero(a)).stat_points, 49);
});

await check('manipulated requests: forged, expired, missing and other players\' tokens', async () => {
  await setPoints(a, 50);
  const before = await hero(a);
  const forged = mint({ sub: a.uid, role: 'authenticated' }, 'not-the-real-secret-not-the-real-secret');
  assert.equal((await post(forged, 'play', env(spend))).status, 401);
  const expired = mint({ sub: a.uid, role: 'authenticated', exp: Math.floor(Date.now() / 1000) - 60 });
  assert.equal((await post(expired, 'play', env(spend))).status, 401);
  // "alg: none" and a token whose payload was edited after signing
  const none = `${b64({ alg: 'none', typ: 'JWT' })}.${b64({ sub: a.uid, role: 'authenticated', exp: Math.floor(Date.now() / 1000) + 600 })}.`;
  assert.equal((await post(none, 'play', env(spend))).status, 401);
  const parts = b.token.split('.');
  const edited = `${parts[0]}.${b64({ ...JSON.parse(Buffer.from(parts[1], 'base64url')), sub: a.uid })}.${parts[2]}`;
  assert.equal((await post(edited, 'play', env(spend))).status, 401);
  // not signed in at all: play() is not open to visitors
  const anon = await post(null, 'play', env(spend));
  assert.ok(anon.status === 401 || anon.status === 403 || anon.status === 404, `anon got ${anon.status}`);
  // a service-style role claim does not get past either
  const role = await post(mint({ sub: a.uid, role: 'postgres' }), 'play', env(spend));
  assert.ok(role.status >= 400, `role postgres got ${role.status}`);
  assert.deepEqual(await hero(a), before);
});

await check('a batch cannot reach what a single call cannot: internals, other heroes, the lists themselves', async () => {
  const goldBefore = (await hero(a)).gold;
  const r = await post(a.token, 'play', env([
    { f: 'admin_give_gold', a: { p_char: a.hid, p_amount: 100000 } },
    { f: 'roll_item', a: { p_char: a.hid, p_item: 'rusty_sword' } },
    { f: 'play_begin', a: {} }, { f: 'rng_key', a: { p_label: 'srv|weather' } }, { f: 'minute_tick' }, { f: 'poke', a: { p_char: b.hid, p_what: 'trade' } },
    { f: 'fight_action', a: { p_action: 'attack' } }, { f: 'trade_open', a: { p_char: b.hid } }, { f: 'pvp_challenge', a: { p_target: b.hid, p_stake: 0 } },
  ], { k: undefined }));
  assert.equal(r.status, 200);
  for (const e of r.data.r) assert.equal(JSON.parse(e.e[1]).k, 'e_play_direct');
  assert.equal(String((await hero(a)).gold), String(goldBefore));
  for (const t of ['play_rules', 'play_done', 'play_state', 'rng_keys', 'net_tune']) {
    const res = await fetch(`${API}/rest/v1/${t}?select=*`, { headers: { apikey: ANON, authorization: `Bearer ${a.token}` } });
    const rows = await res.json();
    assert.ok(res.status >= 400 || (Array.isArray(rows) && rows.length === 0), `${t} is readable: ${res.status}`);
  }
  for (const fn of ['rng_key', 'rng_raw', 'rnd', 'play_gucs_refresh', 'minute_tick', 'poke', 'perk_bonus_map']) {
    const res = await post(a.token, fn, {});
    assert.ok(res.status >= 400, `${fn} answered ${res.status}`);
  }
});

await check('rate limit: a flooding account is stopped, its neighbour is not', async () => {
  await db.query('delete from public.play_state where user_id = any($1)', [[a.uid, b.uid]]);
  const many = Array.from({ length: 24 }, () => ({ f: 'mail_count' }));
  let ok = 0, limited = 0;
  for (let i = 0; i < 40; i++) {
    const r = await post(a.token, 'play', { p: { c: many } });
    if (r.status === 200) ok++; else if (r.k === 'e_play_rate') limited++;
  }
  assert.equal(ok, 25, `${ok} batches of 24 got through (600 calls a minute = 25)`);
  assert.equal(limited, 15);
  assert.equal((await post(b.token, 'play', { p: { c: [{ f: 'mail_count' }] } })).status, 200);
  await db.query('delete from public.play_state where user_id = $1', [a.uid]);
});

await check('seeds: two requests at once and a reconnect get the same seeds; they differ per hero', async () => {
  const [s1, s2, s3, o] = await Promise.all([post(a.token, 'rng_seeds', {}), post(a.token, 'rng_seeds', {}), post(mint({ sub: a.uid, role: 'authenticated' }), 'rng_seeds', {}), post(b.token, 'rng_seeds', {})]);
  assert.deepEqual(s1.data, s2.data);
  assert.deepEqual(s1.data, s3.data);
  assert.notEqual(s1.data.cur.key, o.data.cur.key);
  assert.equal(s1.data.world.key, o.data.world.key);
});

await db.end();
console.log(failed ? `\n${failed} check(s) FAILED` : '\nAll checks passed.');
process.exit(failed ? 1 : 0);
