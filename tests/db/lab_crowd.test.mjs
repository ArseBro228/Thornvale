// v0.42.0 (migration 0323): many players' heartbeats at the same moment, each over a connection of its own, and test heroes among them.
// This needs real commits, so the file does not use the rolled-back transaction of the other tests; it takes everything away again.
import test, { after, before } from 'node:test';
import assert from 'node:assert/strict';
import pg from 'pg';
import './clock.mjs';

const url = process.env.TEST_DB_URL;
const own = new pg.Client({ connectionString: url }), games = Array.from({ length: 8 }, () => new pg.Client({ connectionString: url }));
const users = [];
const one = async (q, p) => Object.values((await own.query(q, p)).rows[0] ?? {})[0];
const PLACE = 'mossy_hollow';

before(async () => {
  for (const c of [own, ...games]) await c.connect();
  await own.query('update public.lab_switch set enabled = true where true');
  await own.query(`update public.net_tune set val = val * 20 where key = 'batch_ms'`);   // eight requests at once on a busy machine: nothing is sent back for lack of time
});
after(async () => {
  await own.query(`update public.net_tune set val = val / 20 where key = 'batch_ms'`);
  await own.query('update public.lab_switch set enabled = false, live_ran_at = null, live_note = null where true');
  await own.query('delete from public.parties where leader_id in (select id from public.characters where user_id = any ($1))', [users]);
  await own.query('delete from public.characters where user_id = any ($1)', [users]);
  await own.query('delete from auth.users where id = any ($1)', [users]);
  for (const c of [own, ...games]) await c.end();
});

async function hero(name, level = 14) {
  const u = await one('insert into auth.users (id) values (gen_random_uuid()) returning id');
  users.push(u);
  const id = await one(`insert into public.characters (user_id, name, level, location, seen_at, str, agi, intellect, vit, hp) values ($1, $2, $3, $4, now(), 20, 20, 20, 30, 400) returning id`, [u, name, level, PLACE]);
  return { u, id, name };
}
async function as(c, u, text, args = []) {
  await c.query('begin');
  try {
    await c.query('set local role authenticated');
    await c.query(`select set_config('request.jwt.claim.sub', $1, true), set_config('request.jwt.claims', $2, true)`, [u, JSON.stringify({ sub: u, role: 'authenticated' })]);
    const r = await c.query(text, args);
    await c.query('commit');
    return r.rows[0].r;
  } catch (e) { await c.query('rollback'); throw e; }
}
const beat = (c, h, n) => as(c, h.u, 'select public.play($1::jsonb) as r', [JSON.stringify({ i: 'tab-1', n, t: Date.now(), c: [{ f: 'pulse' }, { f: 'nearby' }, { f: 'party_state' }] })]);

test('eight heartbeats at once: every one is answered, and the test heroes among them join and move', { timeout: 90_000 }, async () => {
  const players = [], bots = [];
  for (let i = 0; i < 8; i++) players.push(await hero(`Crowd${'abcdefgh'[i]}`));
  for (let i = 0; i < 3; i++) {
    const h = await hero(`Lively${'abc'[i]}`);
    await own.query(`insert into public.lab_bots (character_id, user_id, n, live) values ($1, $2, $3, '{"hunt": true, "wander": false, "answer": true, "duels": false, "chat": "off"}')`, [h.id, h.u, 900 + i]);
    bots.push(h);
  }
  // each test hero is asked into the party of a player: what they answer touches rows of the players
  for (const [i, b] of bots.entries()) await as(games[i], players[i].u, 'select public.party_invite_id($1) as r', [b.id]);
  await own.query(`update public.party_invites set created_at = now() - interval '10 seconds' where character_id = any ($1)`, [bots.map((b) => b.id)]);
  const moved = async () => Number(await one(`select count(*) from public.lab_bots where character_id = any ($1) and live_at > now() - interval '30 seconds'`, [bots.map((b) => b.id)]));
  let turns = 0;
  for (let k = 1; k <= 6; k++) {
    await own.query(`update public.lab_bots set live_next = now(), live_at = now() - case when live_did is null then interval '9 minutes' else interval '5 minutes' end where character_id = any ($1)`, [bots.map((b) => b.id)]);
    const answers = await Promise.all(games.map((c, i) => beat(c, players[i], k)));
    for (const a of answers) assert.ok(a.r.length === 3 && a.r.every((x) => 'd' in x && !x.e), JSON.stringify(a.r.map((x) => ('d' in x ? 0 : x))));
    turns += await moved();
  }
  assert.ok(turns >= 6, `${turns} turns in six rounds`);
  const { rows } = await own.query(`select b.live_did, (select count(*)::int from public.party_members m where m.character_id = b.character_id) as party from public.lab_bots b where character_id = any ($1)`, [bots.map((b) => b.id)]);
  assert.ok(rows.every((r) => !/^error/.test(r.live_did ?? '')), JSON.stringify(rows));
  assert.deepEqual(rows.map((r) => r.party), [1, 1, 1], 'all three are in the parties they were asked into');
});

test('a test hero gives way when somebody holds what it needs', { timeout: 60_000 }, async () => {
  const [p, b] = [users[0], await one(`select character_id from public.lab_bots where n = 900`)];
  await own.query(`update public.lab_bots set live_next = now(), live_at = now() - interval '5 minutes', live_did = null where true`);
  await own.query(`update public.lab_bots set live_next = now() + interval '1 hour', live_at = now() where character_id <> $1`, [b]);
  await own.query(`update public.characters set seen_at = now() - interval '5 minutes' where id = $1`, [b]);   // so its first move is to be seen again
  await games[7].query('begin');
  await games[7].query('select 1 from public.characters where id = $1 for update', [b]);   // an admin works on this very hero
  try {
    const a = await beat(games[0], { u: p }, 50);   // answered while the row is still held
    assert.ok(a.r.every((x) => 'd' in x && !x.e), JSON.stringify(a.r.map((x) => ('d' in x ? 0 : x))));
    // by itself, and not because the request had waited long enough: here nothing else ends the waiting
    await own.query(`update public.lab_bots set live_next = now(), live_at = now() - interval '5 minutes' where character_id = $1`, [b]);
    await games[1].query(`begin; set local lock_timeout = 0; set local statement_timeout = '20s'`);
    await games[1].query('select public.lab_beat((select id from public.characters where user_id = $1), $2)', [p, PLACE]).finally(() => games[1].query('rollback'));
  } finally { await games[7].query('rollback'); }
});

test('while one test hero moves no other one does', { timeout: 60_000 }, async () => {
  await own.query(`update public.lab_bots set live_next = now(), live_at = now() - interval '5 minutes' where true`);
  const moves = () => one('select json_agg(live_at order by n) from public.lab_bots where live is not null');
  const then = await moves();
  await games[7].query('begin');
  await games[7].query('select pg_advisory_xact_lock(4321, 22)');   // as a heartbeat holds it that moves one
  await beat(games[0], { u: users[0] }, 60);
  await games[7].query('rollback');
  assert.deepEqual(await moves(), then);
  await beat(games[0], { u: users[0] }, 61);
  assert.notDeepEqual(await moves(), then, 'the next heartbeat moves one');
});
