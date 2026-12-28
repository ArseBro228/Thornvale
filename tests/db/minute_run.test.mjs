// v0.39.7: the minute (cron: call public.minute_run()) saves after every part and after every group in Auto-Battle, so a long
// minute holds nobody but the group it is working on. This needs real commits, so the file does not use the rolled-back
// transaction of the other tests: it makes two groups, looks from a second connection, and takes everything away again.
import test, { after, before } from 'node:test';
import assert from 'node:assert/strict';
import pg from 'pg';

const url = process.env.TEST_DB_URL;
const cron = new pg.Client({ connectionString: url }), other = new pg.Client({ connectionString: url }), look = new pg.Client({ connectionString: url });
const users = [];
const one = async (c, q, p) => Object.values((await c.query(q, p)).rows[0] ?? {})[0];

before(async () => { for (const c of [cron, other, look]) await c.connect(); });
after(async () => {
  await other.query('rollback');
  await look.query('delete from public.party_autos where leader_id in (select id from public.characters where user_id = any($1))', [users]);
  await look.query('delete from public.parties where leader_id in (select id from public.characters where user_id = any($1))', [users]);
  await look.query('delete from public.characters where user_id = any($1)', [users]);
  await look.query('delete from auth.users where id = any($1)', [users]);
  await look.query('delete from public.tick_log where true');
  for (const c of [cron, other, look]) await c.end();
});

/** Two strong heroes who hunt together; their next fight is due. */
async function group(name, at) {
  const ids = [];
  for (const n of ['a', 'b']) {
    const u = await one(look, 'insert into auth.users (id) values (gen_random_uuid()) returning id');
    users.push(u);
    ids.push(await one(look, `insert into public.characters (user_id, name, level, location, seen_at, str, agi, intellect, vit, hp)
      values ($1, $2, 30, 'hearthmoor', now(), 60, 60, 20, 60, 500) returning id`, [u, name + n]));
  }
  const party = await one(look, 'insert into public.parties (leader_id) values ($1) returning id', [ids[0]]);
  await look.query('insert into public.party_members (party_id, character_id) select $1, unnest($2::uuid[])', [party, ids]);
  const m = (await look.query(`select id, name, zone_id from public.monsters where id = 'thornrat'`)).rows[0];
  const id = await one(look, `insert into public.party_autos (party_id, leader_id, monster_id, monster_name, zone_id, next_at) values ($1, $2, $3, $4, $5, now() - make_interval(secs => $6)) returning id::int`, [party, ids[0], m.id, m.name, m.zone_id, at]);
  await look.query(`update public.characters set group_auto = $1, action = 'group', location = $2, city_spot = null where id = any($3)`, [id, m.zone_id, ids]);
  return { id, ids };
}

test('each group is saved by itself: one that has to wait holds nobody else', { timeout: 60_000 }, async () => {
  const first = await group('Minutea', 20), second = await group('Minuteb', 10);
  await other.query('begin');
  await other.query('select 1 from public.characters where id = $1 for update', [second.ids[0]]);   // a hero of the second group is busy
  const run = cron.query('call public.minute_run()');
  const next = (g) => one(look, 'select next_at > now() from public.party_autos where id = $1', [g.id]);
  for (let i = 0; i < 100 && !(await next(first)); i++) await new Promise((r) => setTimeout(r, 100));
  assert.equal(await next(first), true, 'the first group has fought and it is saved');
  assert.equal(await next(second), false, 'the second one waits for its hero');
  assert.ok(await one(look, `select ran_at > now() - interval '1 minute' from public.tick_log where part = 'bank'`), 'the parts before it are saved too');
  assert.equal(await one(look, `select count(*)::int from (select 1 from public.characters where id = any($1) for update nowait) x`, [first.ids]), 2, 'nobody holds the heroes of the first group');
  await other.query('rollback');
  await run;
  assert.equal(await next(second), true);
  assert.equal(await one(look, `select fails from public.tick_log where part = 'groups'`), 0);
});

test('a group that fails is noted, the others fight on, and the old rows are looked at once an hour', { timeout: 60_000 }, async () => {
  const { rows: [bad, good] } = await look.query('select id::int, leader_id from public.party_autos order by id desc limit 2');
  await look.query(`update public.party_autos set next_at = now() - interval '5 seconds' where id = any($1)`, [[bad.id, good.id]]);
  await look.query(`create function public.zz_poison() returns trigger language plpgsql as $$ begin raise exception 'poisoned'; end $$`);
  await look.query(`create trigger zz_poison before update on public.party_autos for each row when (old.id = ${bad.id}) execute function public.zz_poison()`);
  try {
    const swept = await one(look, `select ran_at from public.tick_log where part = 'retention'`);
    assert.ok(swept, 'the first minute swept');
    await cron.query('call public.minute_run()');
    assert.deepEqual(await one(look, `select ran_at from public.tick_log where part = 'retention'`), swept, 'not every minute');
    assert.equal(await one(look, 'select next_at > now() from public.party_autos where id = $1', [good.id]), true);
    const { rows: [l] } = await look.query(`select fails, last_error from public.tick_log where part = 'groups'`);
    assert.equal(l.fails, 1); assert.match(l.last_error, new RegExp(`group ${bad.id}: .*poisoned`));
  } finally {
    await look.query('drop trigger zz_poison on public.party_autos');
    await look.query('drop function public.zz_poison()');
  }
});

// ---- v0.42.0 (migration 0323): one note for all the parts that went well -----------------------------------------
const parts = async () => (await one(look, 'select public.tick_parts()')).map((p) => p[0]);
const notes = async () => Object.fromEntries((await look.query(`select part, ran_at, ok_at, fails, last_error, xmin::text as written from public.tick_log`)).rows.map((r) => [r.part, r]));

test('the parts that went well are written down together', { timeout: 60_000 }, async () => {
  await cron.query('call public.minute_run()');
  const all = await parts(), before = await notes();
  await cron.query('call public.minute_run()');
  const now = await notes();
  assert.ok(all.length > 10 && all.includes('siege'));
  assert.equal(new Set(all.map((p) => now[p].written)).size, 1, 'one write');
  for (const p of all) {
    assert.ok(now[p].ran_at > before[p].ran_at && now[p].ok_at.getTime() === now[p].ran_at.getTime(), p);
    assert.equal(now[p].fails, 0, p);
  }
});

test('a part that fails is noted at once, by itself, and until it has gone well again', { timeout: 60_000 }, async () => {
  const def = await one(look, `select pg_get_functiondef('public.world_day_note()'::regprocedure)`);
  await look.query(`create or replace function public.world_day_note() returns boolean language plpgsql security definer set search_path to 'public' as $$ begin raise exception 'no such day'; end $$`);
  try {
    for (const n of [1, 2]) {
      await cron.query('call public.minute_run()');
      const t = await notes();
      assert.equal(t.days.fails, n); assert.match(t.days.last_error, /no such day/);
      assert.ok(t.days.ran_at > t.days.ok_at);
      assert.notEqual(t.days.written, t.bank.written, 'not together with the others');
      assert.deepEqual([t.farewell.fails, t.bank.fails, t.minute.fails], [0, 0, 0], 'the parts after it run');
    }
  } finally { await look.query(def); }
  await cron.query('call public.minute_run()');
  const t = await notes();
  assert.equal(t.days.fails, 0); assert.equal(t.days.ok_at.getTime(), t.days.ran_at.getTime());
});

test('after minutes that never came to their end each part is noted by itself, to show where it stops', { timeout: 60_000 }, async () => {
  await look.query(`update public.tick_log set ran_at = now() - interval '4 minutes' where part = 'minute'`);
  await cron.query('call public.minute_run()');
  const all = await parts(), t = await notes();
  assert.equal(new Set(all.map((p) => t[p].written)).size, all.length);
});
