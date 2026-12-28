// What arrives at the same moment lights one ember, opens a chest once and fells the king once. These tests need two connections at a
// time, so what they do is really saved; everything they made or changed is put back at the end (as in steady_queue.test.mjs).
import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import pg from 'pg';

const open = new Set();
const conn = async () => {
  const c = new pg.Client({ connectionString: process.env.TEST_DB_URL });
  c.on('error', () => {}); c.on('end', () => open.delete(c));
  await c.connect();
  open.add(c);
  return c;
};
let root, was;
const users = [];
const q = async (t, p = []) => (await root.query(t, p)).rows;
const one = async (t, p = []) => Object.values((await q(t, p))[0] ?? {})[0];
const num = async (t, p = []) => Number(await one(t, p));
const wait = (ms) => new Promise((r) => setTimeout(r, ms));

before(async () => {
  root = await conn();
  was = {
    tune: await q(`select key, val from public.combat_tune where key like 'king_%'`), king: (await q('select * from public.world_boss where id = 1'))[0],
    chat: await num('select coalesce(max(id), 0) from public.chat_messages'),
  };
});
after(async () => {
  for (const c of open) if (c !== root) await c.end();
  await q('delete from public.king_nights where true');
  for (const t of was.tune) await q('update public.combat_tune set val = $2 where key = $1', [t.key, t.val]);
  await q(`update public.world_boss set hp = $1, max_hp = $2, generation = $3, spawned_at = $4, fitted_at = $5, told_at = $6 where id = 1`, [was.king.hp, was.king.max_hp, was.king.generation, was.king.spawned_at, was.king.fitted_at, was.king.told_at]);
  await q('delete from public.chat_messages where id > $1', [was.chat]);
  await q('delete from auth.users where id = any($1)', [users]);
  await q('delete from public.farewells where user_id = any($1)', [users]);
  assert.equal(await num('select count(*) from public.boss_damage d join public.characters c on c.id = d.character_id where c.user_id = any($1)', [users]), 0);
  await root.end();
});

/** A request as this player (or as the server itself, without one), left open. */
async function run(c, h, text, args = []) {
  try {
    await c.query('begin');
    if (h) {
      await c.query('set local role authenticated');
      await c.query(`select set_config('request.jwt.claims', $1, true), set_config('request.jwt.claim.sub', $2, true)`, [JSON.stringify({ sub: h.uid, role: 'authenticated' }), h.uid]);
    }
    return { ok: true, value: (await c.query(text, args)).rows[0]?.r };
  } catch (e) { return { ok: false, error: e.message, code: e.code }; }
}
/** The first has done its work but is not finished when the second one arrives (or while it waits so long). Each is [hero or null, sql, arguments]. */
async function together(first, second, ms = 150) {
  const A = await conn(), B = await conn();
  const a = await run(A, ...first), later = run(B, ...second);
  await wait(ms);
  await A.query(a.ok ? 'commit' : 'rollback');
  const b = await later;
  await B.query(b.ok ? 'commit' : 'rollback');
  await A.end(); await B.end();
  assert.ok(a.ok, `the first: ${a.error}`);
  if (!b.ok) assert.equal(b.code, 'P0001', b.error);           // a refusal in the game's own words, never a bare database error
  return { a, b };
}
async function hero(name, level = 30) {
  const uid = await one('insert into auth.users (id) values (gen_random_uuid()) returning id');
  users.push(uid);
  const h = { uid, name: name + Math.random().toString(36).replace(/[^a-z]/g, '').slice(0, 7) }, c = await conn();
  const r = await run(c, h, 'select public.create_character(p_name => $1, p_class => null) as r', [h.name]);
  await c.query('commit'); await c.end();
  assert.ok(r.ok, r.error);
  h.id = r.value;
  await q(`update public.characters set level = $2, gold = 1000, side = 'varnholt', class = 'warden', location = 'hearthmoor' where id = $1`, [h.id, level]);
  await q('select public.set_hp($1, 1000000)', [h.id]);
  await q('delete from public.inventory where character_id = $1', [h.id]);
  return h;
}
const embers = async (h) => (await q('select done, days, total, chest is not null as opened from public.hero_embers where character_id = $1', [h.id]))[0];
const gold = (h) => num('select gold from public.characters where id = $1', [h.id]);
const deed = (h, act) => [null, 'select public.ember_do($1, $2)', [h.id, act]];
const strike = (h) => [h, 'select public.attack_boss() as r'];
const TICK = [null, 'select public.king_night_tick()'];
/** The King's Night began half an hour ago and goes on for another. */
async function night() {
  await q('delete from public.king_nights where true');
  await q('delete from public.boss_damage where true');
  await q(`update public.combat_tune t set val = x.v from (select extract(isodow from t)::numeric d, (extract(epoch from t::time) / 3600)::numeric h from (select (now() - interval '30 minutes') at time zone 'Europe/Kyiv' as t) y) n,
    lateral (values ('king_dow', n.d), ('king_from', n.h), ('king_mins', 60)) x(k, v) where t.key = x.k`);
}
const nightRow = async () => (await q('select falls, begun_at is not null as begun, paid_at is not null as paid from public.king_nights'))[0];
const hits = async (h) => (await q('select hits, paid from public.king_night_hits where character_id = $1', [h.id]))[0];
const said = (like) => num('select count(*) from public.chat_messages where id > $1 and body like $2', [was.chat, like]);

test('the third and the fourth deed at the same moment light one ember, and neither is lost', async () => {
  const h = await hero('Eqdeed');
  await q(`insert into public.hero_embers (character_id, day, week, done) values ($1, public.court_day(), public.court_key('weekly'), 1 | 2)`, [h.id]);
  await together(deed(h, 'gather'), deed(h, 'cook'));
  assert.deepEqual(await embers(h), { done: 1 | 2 | 16 | 32, days: await num('select 1 << (extract(isodow from public.court_day())::int - 1)'), total: 1, opened: false });
  assert.equal(await gold(h), 1000 + 1110);
  // The first two of a hero who has no row yet.
  const n = await hero('Eqfirst');
  await together(deed(n, 'gather'), deed(n, 'cook'));
  assert.deepEqual([(await embers(n)).done, (await embers(n)).total], [48, 0]);
});

test('a deed that counts already waits for nobody and writes nothing', async () => {
  const h = await hero('Eqagain'), A = await conn(), B = await conn();
  await run(A, ...deed(h, 'gather')); await A.query('commit');
  const row = () => one('select xmin::text || ctid::text from public.hero_embers where character_id = $1', [h.id]), was = await row();
  await run(A, null, 'select 1 from public.characters where id = $1 for update', [h.id]);      // somebody else holds the hero
  await run(A, null, 'select 1 from public.hero_embers where character_id = $1 for update', [h.id]);
  await B.query(`set statement_timeout = '2s'`);
  const r = await run(B, ...deed(h, 'gather'));
  assert.ok(r.ok, r.error);
  assert.equal((await B.query('select pg_current_xact_id_if_assigned() as x')).rows[0].x, null, 'nothing was written');
  await B.query('commit'); await A.query('rollback');
  assert.equal(await row(), was);
  await A.end(); await B.end();
});

test('the hearth chest opens once: pressed twice, or pressed while the first deed of a new week opens it', async () => {
  const chest = (h) => [h, 'select public.ember_chest() as r'];
  const h = await hero('Eqchest');
  await q(`insert into public.hero_embers (character_id, day, week, days, total) values ($1, public.court_day(), public.court_key('weekly'), 31, 5)`, [h.id]);
  const { a, b } = await together(chest(h), chest(h));
  assert.equal(b.ok, false);
  assert.match(b.error, /hearth chest opens when 5 embers/);
  assert.equal(await gold(h), 1000 + a.value.gold);
  assert.equal(await num('select count(*) from public.inventory where character_id = $1', [h.id]), 1);
  assert.equal(await num('select qty from public.character_resources where character_id = $1', [h.id]), 1);

  for (const order of [0, 1]) {
    const w = await hero('Eqweek');
    await q(`insert into public.hero_embers (character_id, day, week, days, total) values ($1, public.court_day() - 8, public.court_key('weekly') - 7, 31, 5)`, [w.id]);
    const pair = [chest(w), deed(w, 'gather')];
    await together(pair[order], pair[1 - order]);
    assert.equal(await gold(w), 1000 + a.value.gold, order ? 'the deed first' : 'the hand first');
    assert.equal(await num('select count(*) from public.inventory where character_id = $1', [w.id]), 1);
    assert.deepEqual([(await embers(w)).days, (await embers(w)).done], [0, 32]);
  }
});

test('two strikes at the same moment: he falls once, and the second meets the next king', async () => {
  await night();
  const [a, b] = [await hero('Eqstrikea', 40), await hero('Eqstrikeb', 40)];
  await q(...TICK.slice(1));
  assert.equal(await said(`The King's Night has begun%`), 1);
  await q('update public.world_boss set hp = 1 where id = 1');
  const g = await num('select generation from public.world_boss');
  const r = await together(strike(a), strike(b));
  assert.deepEqual([r.a.value.killed, r.b.ok, r.b.value.killed], [true, true, false]);
  assert.equal(await num('select generation from public.world_boss'), g + 1);
  assert.deepEqual(await nightRow(), { falls: 1, begun: true, paid: false });
  assert.deepEqual([(await hits(a)).hits, (await hits(b)).hits], [1, 1]);
});

test('the night begins once, whether by two minutes, by two strikes or by one of each', async () => {
  const [a, b] = [await hero('Eqbegina', 40), await hero('Eqbeginb', 40)];
  for (const pair of [[TICK, TICK], [strike(a), strike(b)], [TICK, strike(a)], [strike(a), TICK]]) {
    await night();
    await q('update public.characters set last_boss_hit = null where id = any($1)', [[a.id, b.id]]);
    const before = await said(`The King's Night has begun%`);
    const { b: second } = await together(...pair);
    assert.ok(second.ok, second.error);
    assert.equal(await said(`The King's Night has begun%`), before + 1);
    const struck = pair.filter((x) => x[0]).length;
    assert.equal(await num('select coalesce(sum(hits), 0) from public.king_night_hits'), struck, 'no strike is lost');
  }
});

test('the chests are given once, however many minutes run at the same time', async () => {
  await night();
  const hs = [await hero('Eqpaya', 60), await hero('Eqpayb', 60)];
  await q(...TICK.slice(1));
  for (const h of hs) await q('insert into public.king_night_hits (day, character_id, hits) select day, $1, 10 from public.king_nights', [h.id]);
  await q(`update public.king_nights set falls = 4, ends_at = now() - interval '1 second' where true`);
  await together(TICK, TICK);
  for (const h of hs) assert.equal(await gold(h), 1000 + (await hits(h)).paid.gold);
  assert.equal((await hits(hs[0])).paid.gold, 365 * 22);
  assert.equal(await said(`The King's Night is over. Falls of the King: 4. Chests carried home: 2.`), 1);
});

test('the end of the hour: a strike under way before the bells still counts, one that is behind them does not', async () => {
  const [h, late, slow] = [await hero('Eqlast', 60), await hero('Eqlate', 60), await hero('Eqslow', 60)];
  // Everybody has nine strikes, and the hour ends in a moment. (The settings are off already: a night that has begun keeps its hours.)
  const lastMoment = async () => {
    await night();
    await q(...TICK.slice(1));
    await q(`update public.combat_tune set val = 0 where key = 'king_mins'`);
    for (const x of [h, late, slow]) await q('insert into public.king_night_hits (day, character_id, hits) select day, $1, 9 from public.king_nights', [x.id]);
    await q(`update public.king_nights set ends_at = clock_timestamp() + interval '700 milliseconds' where true`);
  };
  await lastMoment();
  let [A, B] = [await conn(), await conn()];
  assert.ok((await run(A, ...strike(h))).ok);                    // the tenth, in time
  await wait(900);
  const closing = run(B, ...TICK);                               // the minute comes and waits for it
  await wait(150);
  await A.query('commit');
  assert.ok((await closing).ok);
  await B.query('commit');
  assert.ok((await run(A, ...strike(late))).ok);
  await A.query('commit');
  assert.equal((await hits(h)).hits, 10);
  assert.ok((await hits(h)).paid.gold > 0);
  assert.deepEqual(await hits(late), { hits: 9, paid: null }, 'after the end');

  // Asked for in time, but the minute was quicker to him: the night is closed and stays as it was told.
  await lastMoment();
  await A.query('begin');
  await wait(900);
  assert.ok((await run(B, ...TICK)).ok);
  const tenth = (async () => {
    await A.query('set local role authenticated');
    await A.query(`select set_config('request.jwt.claims', $1, true), set_config('request.jwt.claim.sub', $2, true)`, [JSON.stringify({ sub: slow.uid, role: 'authenticated' }), slow.uid]);
    return (await A.query('select public.attack_boss() as r')).rows[0].r;
  })();
  await wait(150);
  await B.query('commit');
  assert.ok((await tenth).damage > 0);
  await A.query('commit');
  await q(...TICK.slice(1));
  assert.deepEqual(await hits(slow), { hits: 9, paid: null });
  await A.end(); await B.end();
});
