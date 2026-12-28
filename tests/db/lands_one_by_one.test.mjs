// Migration 0345: the minute (cron: call public.minute_run()) brings the lands up to date one by one and saves each, so nobody who
// acts on a land waits for all the others. This needs real commits, like tests/db/minute_run.test.mjs: it builds in seven lands,
// looks from a second connection, and takes everything away again.
import test, { after, before } from 'node:test';
import assert from 'node:assert/strict';
import pg from 'pg';

const url = process.env.TEST_DB_URL;
const cron = new pg.Client({ connectionString: url }), other = new pg.Client({ connectionString: url }), look = new pg.Client({ connectionString: url });
const one = async (c, q, p) => Object.values((await c.query(q, p)).rows[0] ?? {})[0];
let guild, lands = [], user;
const due = (list, ago) => look.query('update public.land_economy set updated_at = now() - $2::interval where region = any($1)', [list, ago]);
const fresh = async (list) => Number(await one(look, `select count(*) from public.land_economy where region = any($1) and updated_at > now() - interval '1 minute'`, [list]));

before(async () => {
  for (const c of [cron, other, look]) await c.connect();
  user = await one(look, 'insert into auth.users (id) values (gen_random_uuid()) returning id');
  const hero = await one(look, `insert into public.characters (user_id, name, level, location, seen_at, str, agi, intellect, vit, hp) values ($1, 'Landlady', 30, 'hearthmoor', now() - interval '1 day', 60, 60, 20, 60, 500) returning id`, [user]);
  guild = await one(look, `insert into public.guilds (name, tag, side, color) values ('One by One', 'OBO', 'sunreach', '#339966') returning id`);
  await look.query(`insert into public.guild_members (guild_id, character_id, rank) values ($1, $2, 'leader')`, [guild, hero]);
  lands = (await look.query(`select r.id from public.regions r where public.settlement_spot(r.id) is not null and not exists (select 1 from public.settlements s where s.region = r.id) order by r.id limit 7`)).rows.map((r) => r.id);
  for (const l of lands) await look.query(`insert into public.settlements (region, guild_id, type, name, x, y) select $1, $2, 'farm', 'Farm of ' || $1, p[1], p[2] from (select public.settlement_spot($1) p) z`, [l, guild]);
});
after(async () => {
  await other.query('rollback');
  await look.query('delete from public.settlements where guild_id = $1', [guild]);
  await look.query('delete from public.guilds where id = $1', [guild]);
  for (const t of ['land_economy', 'land_granary']) await look.query(`delete from public.${t} where region = any($1)`, [lands]);
  await look.query('delete from public.characters where user_id = $1', [user]);
  await look.query('delete from auth.users where id = $1', [user]);
  await look.query('delete from public.tick_log where true');
  for (const c of [cron, other, look]) await c.end();
});

test('a land that is done is saved while others still have to wait', { timeout: 60_000 }, async () => {
  const [first, ...busy] = lands;
  await due(busy, '40 minutes'); await due([first], '50 minutes');
  assert.deepEqual(await one(look, 'select public.lands_due()'), [first, ...busy.sort()], 'the one that waited longest comes first');
  await other.query('begin');
  await other.query('select 1 from public.land_economy where region = any($1) for update', [busy]);   // somebody acts on six lands
  const pid = await one(cron, 'select pg_backend_pid()');
  let running = true, saved = false;
  const run = cron.query('call public.minute_run()').finally(() => { running = false; });
  try {
    while (running && !saved) {
      saved = await one(look, `select coalesce((select wait_event_type = 'Lock' from pg_stat_activity where pid = $1), false) and e.updated_at > now() - interval '1 minute' from public.land_economy e where e.region = $2`, [pid, first]);
      await new Promise((r) => setTimeout(r, 20));
    }
    assert.equal(saved, true, 'the first land is saved while the minute waits for the next one');
    await run;
    assert.equal(await fresh(lands), 1, 'half a second for each, then the minute goes on without them');
    assert.equal(await one(look, `select fails from public.tick_log where part = 'lands'`), 0, 'that is no failure');
  } finally { await other.query('rollback'); await run; }
  assert.deepEqual(await one(look, 'select public.lands_due()'), busy, 'they are the first of the next minute');
  await cron.query('call public.minute_run()');
  assert.equal(await fresh(lands), lands.length);
  assert.equal(Number(await one(look, 'select count(distinct xmin::text) from public.land_economy where region = any($1)', [busy])), busy.length, 'each was saved by itself');
});

test('a land that fails is noted by its name, and the others are worked out', { timeout: 60_000 }, async () => {
  const bad = lands[3];
  await due(lands, '40 minutes');
  await look.query(`create function public.zz_poison() returns trigger language plpgsql as $$ begin raise exception 'poisoned'; end $$`);
  await look.query(`create trigger zz_poison before update on public.land_economy for each row when (old.region = '${bad}') execute function public.zz_poison()`);
  try {
    await cron.query('call public.minute_run()');
    assert.equal(await fresh(lands), lands.length - 1);
    const { rows: [l] } = await look.query(`select fails, last_error from public.tick_log where part = 'lands'`);
    assert.equal(l.fails, 1); assert.match(l.last_error, new RegExp(`land ${bad}: poisoned`));
  } finally {
    await look.query('drop trigger zz_poison on public.land_economy');
    await look.query('drop function public.zz_poison()');
  }
  await cron.query('call public.minute_run()');
  assert.equal(await fresh(lands), lands.length);
  assert.equal(await one(look, `select fails from public.tick_log where part = 'lands'`), 0);
});
