// Wanted goods (migration 0343) with two requests at the same moment. That needs two connections, so these heroes are really saved; they are deleted at the end.
import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import pg from 'pg';
import './clock.mjs';

const ORE = 'ore_3', users = [], conns = [];
let root;
const conn = async () => { const c = new pg.Client({ connectionString: process.env.TEST_DB_URL }); c.on('error', () => {}); await c.connect(); conns.push(c); return c; };
const q = async (t, p = []) => (await root.query(t, p)).rows;
const one = async (t, p = []) => Object.values((await q(t, p))[0] ?? {})[0];
before(async () => { root = await conn(); });
after(async () => {
  await q(`delete from auth.users where id = any($1)`, [users]);
  await q(`delete from public.farewells where user_id = any($1)`, [users]);
  const left = Number(await one(`select count(*) from public.want_orders where buyer_name like 'Two%'`));
  for (const c of conns) await c.end();
  assert.equal(left, 0, 'an order goes with its hero');
});
const as = (c, h) => c.query(`select set_config('request.jwt.claim.sub', $1, true)`, [h.uid]);
/** One request, left open: whoever comes next has to wait for it. */
async function begin(c, h, call, args) {
  await c.query('begin'); await c.query('set local role authenticated'); await as(c, h);
  return c.query(`select ${call} r`, args).then((r) => ({ ok: true, value: r.rows[0].r }), (e) => ({ ok: false, error: e.message }));
}
const end = (c, r) => c.query(r.ok ? 'commit' : 'rollback');
async function hero(ore = 0) {
  const uid = await one('insert into auth.users (id) values (gen_random_uuid()) returning id'), c = await conn();
  users.push(uid);
  const name = 'Two' + Math.random().toString(36).replace(/[^a-z]/g, '').slice(0, 9), h = { uid, name };
  const r = await begin(c, h, 'public.create_character(p_name => $1, p_class => null)', [name]);
  assert.ok(r.ok, r.error); await end(c, r);
  h.id = r.value;
  await q(`update public.characters set level = 20, gold = 10000, side = 'valdremar', location = 'crownwatch', action = null, action_ends_at = null where id = $1`, [h.id]);
  await q(`update public.characters set city_spot = (select id from public.city_spots where city = 'crownwatch' and kind = 'auction' limit 1) where id = $1`, [h.id]);
  if (ore) await q(`select public.res_add($1::uuid, $2, $3)`, [h.id, ORE, ore]);
  return h;
}
const gold = async (...hs) => Number(await one(`select (select sum(gold) from public.characters where id = any($1)) + (select coalesce(sum(kept), 0) from public.want_orders where buyer_id = any($1))`, [hs.map((h) => h.id)]));
const ore = async (...hs) => Number(await one(`select (select coalesce(sum(qty), 0) from public.character_resources where character_id = any($1) and resource_id = $2)
   + (select coalesce(sum((res ->> $2)::int), 0) from public.mail where to_id = any($1) and collected_at is null)`, [hs.map((h) => h.id), ORE]));
async function order(a, qty, price) {
  const c = await conn(), r = await begin(c, a, 'public.want_post($1, $2, $3)', [ORE, qty, price]);
  assert.ok(r.ok, r.error); await end(c, r);
  return r.value;
}
/** Two requests: the second is sent while the first is still open, then the first ends. */
async function both(x, y) {
  const A = await conn(), B = await conn();
  const a = await begin(A, ...x), waiting = begin(B, ...y);
  await new Promise((r) => setTimeout(r, 150));
  await end(A, a);
  const b = await waiting;
  await end(B, b);
  return [a, b];
}
const SELL = 'public.want_sell($1, $2)';

test('two sellers at the same moment: the second sells what the first has left', async () => {
  const a = await hero(), b = await hero(30), c = await hero(30), g0 = await gold(a, b, c), n0 = await ore(a, b, c);
  const o = await order(a, 40, 50);
  const [x, y] = await both([b, SELL, [o.id, 30]], [c, SELL, [o.id, 30]]);
  assert.deepEqual([x.value?.sold, y.value?.sold, y.value?.status], [30, 10, 'done'], x.error ?? y.error);
  assert.equal(await gold(a, b, c), g0 - o.fee - 75 - 25);
  assert.equal(await ore(a, b, c), n0);
  const [late, later] = await both([b, SELL, [o.id, 1]], [c, SELL, [o.id, 1]]);
  assert.deepEqual([late.ok, later.ok], [false, false]);
});

test('somebody sells while the order is taken back, and the other way round', async () => {
  const a = await hero(), b = await hero(20), g0 = await gold(a, b), n0 = await ore(a, b);
  const o = await order(a, 10, 50), p = await order(a, 10, 60);
  const [s, k] = await both([b, SELL, [o.id, 4]], [a, 'public.want_cancel($1)', [o.id]]);
  assert.deepEqual([s.value?.sold, k.value?.back], [4, 300], s.error ?? k.error);
  const [k2, s2] = await both([a, 'public.want_cancel($1)', [p.id]], [b, SELL, [p.id, 4]]);
  assert.deepEqual([k2.value?.back, s2.ok], [600, false], k2.error);
  assert.match(s2.error, /Nobody asks/);
  assert.equal(await gold(a, b), g0 - o.fee - p.fee - 10);
  assert.equal(await ore(a, b), n0);
});

test('two heroes who sell to each other at the same moment do not lock each other out', async () => {
  const a = await hero(20), b = await hero(20), g0 = await gold(a, b), n0 = await ore(a, b);
  const x = await order(a, 10, 50), y = await order(b, 10, 50);
  const [s, r] = await both([b, SELL, [x.id, 10]], [a, SELL, [y.id, 10]]);
  assert.deepEqual([s.value?.sold, r.value?.sold], [10, 10], s.error ?? r.error);
  assert.equal(await gold(a, b), g0 - x.fee - y.fee - 50);
  assert.equal(await ore(a, b), n0);
});

test('the minute that closes an order waits for nobody who is selling', async () => {
  const a = await hero(), b = await hero(20), g0 = await gold(a, b);
  const o = await order(a, 10, 50), S = await conn();
  await q(`update public.want_orders set expires_at = clock_timestamp() + interval '1 second' where id = $1`, [o.id]);
  const s = await begin(S, b, SELL, [o.id, 4]);
  assert.ok(s.ok, s.error);
  await new Promise((r) => setTimeout(r, 1100));
  await q(`set statement_timeout = 2000`);
  await q(`select public.want_tick()`);                                   // it has run out, but a seller holds it: left for the next minute
  await q(`reset statement_timeout`);
  await end(S, s);
  assert.equal(await one(`select status from public.want_orders where id = $1`, [o.id]), 'open');
  await q(`select public.want_tick()`);
  assert.equal(await one(`select status from public.want_orders where id = $1`, [o.id]), 'expired');
  assert.equal(await gold(a, b), g0 - o.fee - 10);
});

test('the minute that closes orders waits for no buyer who is busy: the others have their gold at once, this one a minute later', async () => {
  const a = await hero(), b = await hero(), S = await conn(), g0 = await gold(a, b);
  const x = await order(a, 10, 50), y = await order(b, 10, 50), z = await order(a, 5, 50);
  const how = async () => (await q(`select status from public.want_orders where id = any($1) order by id`, [[x.id, y.id, z.id]])).map((r) => r.status);
  await q(`update public.want_orders set expires_at = now() - interval '1 second' where id = any($1)`, [[x.id, y.id, z.id]]);
  await S.query('begin'); await S.query(`select 1 from public.characters where id = $1 for no key update`, [a.id]);   // a is in the middle of something
  await q(`set statement_timeout = 2000`);
  try { await q(`select public.want_tick()`); } finally { await q(`reset statement_timeout`); await S.query('rollback'); }
  assert.deepEqual(await how(), ['open', 'expired', 'open']);
  await q(`select public.want_tick()`);
  assert.deepEqual(await how(), ['expired', 'expired', 'expired']);
  assert.equal(await gold(a, b), g0 - x.fee - y.fee - z.fee);
  assert.equal(Number(await one(`select sum(kept) from public.want_orders where id = any($1)`, [[x.id, y.id, z.id]])), 0);
});
