// A Group Auto-Battle that several ask for at the same moment: the heroes who come back, the job of the minute, somebody who stops or leaves. These tests need
// several connections at a time, so what they do is really saved; everything they made is taken away at the end (as in embers_queue.test.mjs).
// They count fights, and at night or in bad weather a fight takes a few times as long: they run under a plain daytime sky, like the tests with useDb().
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
let root;
const users = [], parties = [];
const q = async (t, p = []) => (await root.query(t, p)).rows;
const one = async (t, p = []) => Object.values((await q(t, p))[0] ?? {})[0];
const wait = (ms) => new Promise((r) => setTimeout(r, ms));

let sky;
before(async () => {
  root = await conn();
  sky = await one(`select val from public.combat_tune where key = 'clime_on'`);
  await q(`update public.combat_tune set val = 0 where key = 'clime_on'`);
});
after(async () => {
  for (const c of open) if (c !== root) await c.end();
  await q(`update public.combat_tune set val = $1 where key = 'clime_on'`, [sky]);
  await q('delete from public.party_autos where party_id = any($1)', [parties]);
  await q('delete from public.party_fights where party_id = any($1) or id in (select group_id from public.battles b join public.characters c on c.id = b.character_id where c.user_id = any($2))', [parties, users]);
  await q('delete from public.parties where id = any($1)', [parties]);
  await q('delete from public.characters where user_id = any($1)', [users]);
  await q('delete from auth.users where id = any($1)', [users]);
  await q('delete from public.farewells where user_id = any($1)', [users]);
  await q('delete from public.tick_log where true');
  await root.end();
});

/** Two (or more) strong heroes who hunt together, whose players left long ago; their latest fights are known. The next fight is due since `min` minutes. */
async function group(name, min, n = 2) {
  const hs = [];
  for (let i = 0; i < n; i++) {
    const uid = await one('insert into auth.users (id) values (gen_random_uuid()) returning id');
    users.push(uid);
    const called = name + 'abcd'[i] + Math.random().toString(36).replace(/[^a-z]/g, '').slice(0, 6);
    hs.push({ uid, name: called, id: await one(`insert into public.characters (user_id, name, level, location, seen_at, str, agi, intellect, vit, hp, gold)
      values ($1, $2, 30, 'mossy_hollow', now() - interval '1 hour', 60, 60, 20, 60, 500, 1000) returning id`, [uid, called]) });
  }
  const ids = hs.map((h) => h.id), party = await one('insert into public.parties (leader_id) values ($1) returning id::int', [ids[0]]);
  parties.push(party);
  await q('insert into public.party_members (party_id, character_id) select $1, unnest($2::uuid[])', [party, ids]);
  await q(`insert into public.character_proficiencies (character_id, prof_id, xp) select c, p.id, public.prof_xp_for(60) from unnest($1::uuid[]) c, public.proficiencies p where p.kind in ('weapon', 'armor') on conflict do nothing`, [ids]);
  const id = await one(`insert into public.party_autos (party_id, leader_id, monster_id, monster_name, zone_id, started_at, next_at) values ($1, $2, 'thornrat', 'Thornrat', 'mossy_hollow', now() - interval '20 minutes', now() - interval '20 minutes') returning id::int`, [party, ids[0]]);
  await q(`insert into public.auto_sessions (character_id, monster_id, monster_name, group_run) select unnest($1::uuid[]), 'thornrat', 'Thornrat', $2`, [ids, id]);
  await q(`update public.characters set group_auto = $1, action = 'group' where id = any($2)`, [id, ids]);
  const g = { id, party, hs, ids };
  for (let i = 0; i < 40 && !(await state(g)).known; i++) {     // the weather may change on the way: then once more
    await q(`update public.party_autos set next_at = least(next_at, now() - interval '10 minutes') where id = $1`, [id]);
    await q('select public.party_auto_run($1, false, true)', [id]);
  }
  assert.equal((await state(g)).known, true);
  await due(g, min);
  return g;
}
const due = (g, min) => q(`update public.party_autos set next_at = now() - make_interval(mins => $2), look_at = null where id = $1`, [g.id, min]);
const state = async (g) => (await q(`select status, end_reason, fights, known, next_at > now() - interval '40 seconds' as fresh from public.party_autos where id = $1`, [g.id]))[0];
/** What every hero has, against what the sessions say: nothing twice, nothing lost. */
async function books(g) {
  const r = await state(g), rows = await q(`select c.gold, c.kills, s.fights, s.won, s.gold::int as sgold, s.gold_lost::int as lost, s.est, (select coalesce(sum(m.fights), 0)::int from public.monster_records m where m.character_id = c.id and m.monster_id = 'thornrat') as met
      from public.characters c join public.auto_sessions s on s.character_id = c.id and s.group_run = $1 order by c.id`, [g.id]);
  for (const h of rows) assert.deepEqual([h.fights, h.met, h.gold], [r.fights, r.fights, 1000 + h.sgold - h.lost]);
  return { ...r, est: rows[0].est };
}
/** A request as this player (or as the server itself, without one), left open. */
async function run(c, h, text, args = []) {
  try {
    await c.query('begin');
    await c.query(`set local statement_timeout = '30s'`);
    if (h) {
      await c.query('set local role authenticated');
      await c.query(`select set_config('request.jwt.claims', $1, true), set_config('request.jwt.claim.sub', $2, true)`, [JSON.stringify({ sub: h.uid, role: 'authenticated' }), h.uid]);
    }
    return { ok: true, value: (await c.query(text, args)).rows[0]?.r };
  } catch (e) { return { ok: false, error: e.message, code: e.code }; }
}
/** The first has done its work but is not saved when the second one arrives. Each is [hero or null, sql, arguments]. */
async function together(first, second, ms = 200) {
  const A = await conn(), B = await conn();
  const a = await run(A, ...first);
  let done = false;
  const later = run(B, ...second).then((x) => { done = true; return x; });
  await wait(ms);
  const early = done;
  await A.query(a.ok ? 'commit' : 'rollback');
  const b = await later;
  await B.query(b.ok ? 'commit' : 'rollback');
  await A.end(); await B.end();
  assert.ok(a.ok, `the first: ${a.error}`);
  assert.ok(b.ok, `the second: ${b.error}`);
  return { a, b, early };
}
const sync = (g, i) => [g.hs[i], 'select public.sync() as r'];
const job = (g) => [null, 'select public.party_auto_run($1, false, true)', [g.id]];
const bye = (g, i) => [g.hs[i], 'select public.delete_my_account($1) as r', [g.hs[i].name]];
/** As two players at two computers: the second one begins `ms` after the first, and each is saved when it is done. */
async function race(first, second, ms) {
  const go = async (x, after) => {
    const c = await conn();
    await wait(after);
    const r = await run(c, ...x);
    await c.query(r.ok ? 'commit' : 'rollback');
    await c.end();
    return r;
  };
  for (const [i, r] of (await Promise.all([go(first, 0), go(second, ms)])).entries()) assert.ok(r.ok, `the ${['first', 'second'][i]}, ${ms} ms apart: ${r.error}`);
}

/** The heroes go on asking, as the game does with every heartbeat, until the group is there: a slow server needs several requests for it. */
async function arrive(g) {
  for (let i = 0; i < 15 && !(await state(g)).fresh; i++) await race(sync(g, 1 - i % 2), sync(g, i % 2), 1000);
}

test('two heroes come back at the same moment: the fights are written down once', { timeout: 60_000 }, async () => {
  const g = await group('Gqa', 30);
  const was = await books(g);
  await together(sync(g, 0), sync(g, 1));
  await arrive(g);
  const now = await books(g);
  assert.ok(now.fresh && now.fights - was.fights > 30, `${now.fights - was.fights} fights in half an hour`);
  assert.ok(now.est - was.est > (now.fights - was.fights) * 0.9);
});

test('the job of the minute and a hero who comes back, in either order', { timeout: 90_000 }, async () => {
  for (const order of [0, 1]) {
    const g = await group('Gqb', 12);
    const was = await books(g), pair = [job(g), sync(g, 1)];
    await together(pair[order], pair[1 - order]);
    await arrive(g);
    const now = await books(g);
    assert.ok(now.fresh && now.fights - was.fights > 10 && now.fights - was.fights < 60, `${now.fights - was.fights} fights in twelve minutes`);
  }
});

test('requests that begin a moment apart: all of them are answered, and every fight is written down once', { timeout: 120_000 }, async () => {
  for (const [what, pair] of [['two heroes come back', (g) => [sync(g, 0), sync(g, 1)]], ['the job and a hero who comes back', (g) => [job(g), sync(g, 0)]]]) {
    for (const ms of [0, 25, 50, 100, 200]) {
      const g = await group('Gqf', 30);
      const was = await books(g);
      await race(...pair(g), ms);
      await arrive(g);       // whoever found it busy asks again
      const now = await books(g);
      assert.ok(now.fresh && now.fights - was.fights > 30 && now.fights - was.fights < 150, `${what}: ${now.fights - was.fights} fights in half an hour`);
    }
  }
});

test('whoever only refers to the heroes of a group does not hold up their fights', { timeout: 120_000 }, async () => {
  const refer = (g) => [null, 'select 1 from public.characters where id = any($1) for key share', [g.ids]];
  const look = async (g) => {
    const { early } = await together(refer(g), job(g), 4000);
    assert.equal(early, true, 'it does not wait');
  };
  const g = await group('Gqg', 12);
  const was = await books(g);
  await q(`update public.characters set xp = public.xp_to_next(level) - 1 where id = $1`, [g.ids[0]]);     // the first real fight brings a level
  await look(g);
  assert.ok((await books(g)).fights > was.fights);
  assert.equal(await one('select level from public.characters where id = $1', [g.ids[0]]), 31);
  await q(`update public.characters set level = 1, str = 1, agi = 1, vit = 1, intellect = 1, hp = 5 where id = any($1)`, [g.ids]);
  await q(`update public.party_autos set monster_id = 'ash_fiend_glassfurnace' where id = $1`, [g.id]);
  await due(g, 1);
  await look(g);
  assert.equal((await state(g)).end_reason, 'defeat');
});

test('everybody takes the party first, then its run, then the heroes', { timeout: 120_000 }, async () => {
  const free = async (table, id, how) => (await q(`select 1 from public.${table} where id = $1 for ${how} skip locked`, [id])).length === 1;
  // Whoever stops, leaves or deletes the account waits for the run and holds no hero meanwhile, also when no fight is left to write down.
  for (const [text, i] of [['select public.party_auto_stop()', 0], ['select public.party_auto_stop()', 1], ['select public.party_leave()', 1], ['select public.delete_my_account($1)', 0]]) {
    const g = await group('Gqh', 0, 3), X = await conn(), P = await conn();
    await run(X, null, 'select 1 from public.party_autos where id = $1 for update', [g.id]);
    let done = false;
    const p = run(P, g.hs[i], text, text.includes('$1') ? [g.hs[i].name] : []).then((r) => { done = true; return r; });
    await wait(700);
    assert.equal(done, false, `${text} waits for the run`);
    for (const id of g.ids) assert.equal(await free('characters', id, 'no key update'), true, `${text} waits and holds a hero`);
    await X.query('commit');
    assert.equal((await p).ok, true);
    await P.query('commit');
    await X.end(); await P.end();
  }
  // Whoever finds the party taken goes on without the run.
  const g = await group('Gqi', 12), X = await conn(), S = await conn();
  await run(X, null, 'select 1 from public.parties where id = $1 for update', [g.party]);
  assert.equal((await run(S, g.hs[1], 'select public.sync()')).ok, true);
  assert.equal(await free('party_autos', g.id, 'update'), true);
  await X.query('commit'); await S.query('commit');
  await X.end(); await S.end();
});

test('two minutes at the same time: the second one goes past', { timeout: 60_000 }, async () => {
  const g = await group('Gqc', 12);
  const { early } = await together(job(g), job(g), 1500);
  assert.equal(early, true, 'it does not wait');
  await books(g);
});

test('a hero of the group is busy: the job comes back later and holds nobody', { timeout: 60_000 }, async () => {
  const g = await group('Gqd', 12);
  const was = await books(g);
  const { early } = await together([null, 'select 1 from public.characters where id = $1 for update', [g.ids[1]]], job(g), 1500);
  assert.equal(early, true);
  assert.equal((await books(g)).fights, was.fights);
  await q('select public.party_auto_run($1, false, true)', [g.id]);
  assert.ok((await books(g)).fights > was.fights);
});

for (const [what, leave] of [
  ['the leader stops', (g) => [g.hs[0], 'select public.party_auto_stop() as r']],
  ['a member leaves the party', (g) => [g.hs[1], 'select public.party_leave()']],
]) {
  test(`${what} while the others are looked at: one after the other, and every fight once`, { timeout: 120_000 }, async () => {
    for (const [other, order] of [[job, 0], [job, 1], [(g) => sync(g, 2), 0], [(g) => sync(g, 2), 1]]) {
      const g = await group('Gqe', 12, 3);
      const was = await books(g), pair = [leave(g), other(g)];
      await together(pair[order], pair[1 - order]);
      const ends = (await q('select end_reason, fights from public.auto_sessions where group_run = $1 order by array_position($2::uuid[], character_id)', [g.id, g.ids]));
      const now = await state(g);
      assert.ok(now.fights - was.fights > 10 && now.fights - was.fights < 60, `${now.fights - was.fights} fights`);
      if (what === 'the leader stops') {
        await books(g);
        assert.deepEqual([now.status, ends.map((e) => e.end_reason)], ['ended', ['stopped', 'stopped', 'stopped']]);
      } else {
        assert.deepEqual([now.status, ends.map((e) => e.end_reason)], ['active', [null, 'left', null]]);
        assert.ok(ends[1].fights > was.fights && ends[1].fights <= now.fights);
      }
    }
  });
}

test('the leader deletes his account while the others are looked at: one after the other, every fight once, and the run is theirs', { timeout: 120_000 }, async () => {
  for (const [other, order] of [[job, 0], [job, 1], [(g) => sync(g, 2), 0], [(g) => sync(g, 2), 1]]) {
    const g = await group('Gqj', 12, 3);
    const was = await books(g), pair = [bye(g, 0), other(g)];
    await together(pair[order], pair[1 - order]);
    await q('select public.party_auto_run($1, false, true)', [g.id]);
    const now = await books(g);      // the two who are left: what they have is what the run says
    assert.ok(now.fights - was.fights > 10 && now.fights - was.fights < 60, `${now.fights - was.fights} fights`);
    assert.deepEqual([now.status, g.ids.slice(1).includes(await one('select leader_id from public.party_autos where id = $1', [g.id]))], ['active', true]);
    assert.equal(await one('select count(*)::int from public.characters where id = $1', [g.ids[0]]), 0);
    assert.equal(await one('select count(*)::int from public.characters where group_auto = $1', [g.id]), 2);
  }
});
