// v0.39.7: the work in the background goes on when one thing in it fails, old rows go away but nothing a player can still
// see or own, a crowded place lists sixty heroes, and the admin sees how it all is.
import test from 'node:test';
import assert from 'node:assert/strict';
import { useDb, sql, Player, clime } from './helpers.mjs';

useDb();
const one = async (q, p) => Object.values((await sql(q, p))[0] ?? {})[0];
const log = async (part) => (await sql('select * from public.tick_log where part = $1', [part]))[0];
/** Makes every write to rows of this kind fail. */
async function poison(table, when) {
  await sql(`create function pg_temp.poison() returns trigger language plpgsql as $$ begin raise exception 'poisoned'; end $$`);
  await sql(`create trigger zz_poison before update on public.${table} for each row when (${when}) execute function pg_temp.poison()`);
}
const cure = async (table) => { await sql(`drop trigger zz_poison on public.${table}`); await sql('drop function pg_temp.poison()'); };

test('one bad account does not hold up the other loans, and the failure is written down until it is over', async () => {
  const a = await Player.create('Badluck'), b = await Player.create('Goodluck');
  for (const p of [a, b]) {
    await sql(`insert into public.bank_accounts (owner_id, gold, loan, loan_rate, loan_days, loan_at, loan_due) values ($1, 5000, 1000, 0.05, 7, now() - interval '8 days', now() - interval '1 day')`, [p.heroId]);
  }
  await poison('bank_accounts', `old.owner_id = '${a.heroId}'`);
  await sql('select public.minute_tick()');
  assert.equal(Number(await one('select loan from public.bank_accounts where owner_id = $1', [a.heroId])), 1000);
  assert.equal(Number(await one('select loan from public.bank_accounts where owner_id = $1', [b.heroId])), 0, 'the other loan is settled');
  let l = await log('bank');
  assert.equal(l.fails, 1); assert.match(l.last_error, /poisoned/); assert.equal(l.ok_at, null);
  assert.equal((await log('junk')).fails, 0);
  await sql('select public.minute_tick()');
  assert.equal((await log('bank')).fails, 2, 'in a row');
  await cure('bank_accounts');
  await sql('select public.minute_tick()');
  l = await log('bank');
  assert.equal(l.fails, 0); assert.ok(l.ok_at); assert.ok(l.last_error, 'the last failure can still be read');
  assert.equal(Number(await one('select loan from public.bank_accounts where owner_id = $1', [a.heroId])), 0);
});

test('one bad lot does not hold up the others of the Junk Dealer; a sync settles none', async () => {
  const p = await Player.create('Bidder');
  await sql('delete from public.junk_stock where true');
  for (const slot of [1, 2, 3]) {
    await sql(`insert into public.junk_stock (city, hour, slot, kind, ref, qty, price, bid, bidder, ends_at) values ('hearthmoor', 1, $1::int, 'resource', 'plank_1', 1, 5, 9, $2, now() - interval '1 minute' * $1::int)`, [slot, p.heroId]);
  }
  await p.call('sync');
  assert.equal(await one('select count(*)::int from public.junk_stock where settled'), 0);
  await poison('junk_stock', 'old.slot = 2');
  assert.equal(await one('select public.junk_settle()'), 2);
  assert.deepEqual((await sql('select slot from public.junk_stock where not settled')).map((r) => r.slot), [2]);
});

test('one bad front does not hold up the others, and trade and fronts are in the log too', async () => {
  const [f] = await sql('select id from public.war_fronts order by sort limit 1');
  await sql(`update public.war_fronts set ticked_at = now() - interval '1 day' where true`);
  await poison('war_fronts', `old.id = '${f.id}'`);
  assert.equal(await one(`select public.tick_part('fronts', 'select public.war_tick()')`), false);
  assert.deepEqual((await sql(`select id from public.war_fronts where ticked_at < now()`)).map((r) => r.id), [f.id]);
  assert.match((await log('fronts')).last_error, new RegExp(`front ${f.id}: poisoned`));
  assert.equal(await one(`select public.tick_part('trade', 'select public.trade_tick()')`), true);
  assert.equal((await log('trade')).fails, 0);
});

test('every loop of the periodic functions has a handler of its own', async () => {
  const src = async (f) => one(`select pg_get_functiondef($1::regproc)`, [f]);
  for (const f of ['bank_tick', 'junk_settle', 'city_builds_settle', 'siege_tick', 'pvp_settle_all', 'kingdom_settle', 'crown_settle', 'war_settle', 'war_tick', 'party_auto_tick', 'retention_sweep']) {
    assert.match(await src(`public.${f}`), /exception when others then\s+perform public\.tick_fail\(/, f);
  }
});

test('the cron jobs call the new functions, and nobody else may', async () => {
  if (await one(`select to_regclass('cron.job') is not null`)) {
    const jobs = Object.fromEntries((await sql(`select jobname, command from cron.job where jobname like 'tv-%'`)).map((r) => [r.jobname, r.command]));
    if (jobs['tv-minute']) {
      assert.match(jobs['tv-minute'], /^call public\.minute_run\(\)/);
      assert.match(jobs['tv-trade-tick'], /tick_part\('trade'/);
      assert.match(jobs['tv-war-tick'], /tick_part\('fronts'/);
    }
  }
  for (const f of ['tick_fail(text,text)', 'tick_try(text)', 'tick_note(text,timestamptz,text)', 'tick_part(text,text)', 'tick_parts()', 'minute_sweep()', 'minute_run()', 'minute_tick()',
    'retention_sweep(integer)', 'weather_fill()', 'weather_forget()', 'night_watch(uuid,boolean)', 'get_my_state_core()', 'clime_fx_all(text,text[],timestamptz)']) {
    for (const role of ['anon', 'authenticated']) assert.equal(await one(`select has_function_privilege($1, 'public.${f}'::regprocedure, 'execute')`, [role]), false, `${role} ${f}`);
  }
  assert.equal(await one(`select has_function_privilege('anon', 'public.clime_map()', 'execute')`), false);
  assert.equal(await one(`select has_function_privilege('authenticated', 'public.clime_map()', 'execute')`), true);
  for (const t of ['tick_log', 'weather_now']) {
    assert.equal(await one('select relrowsecurity from pg_class where oid = $1::regclass', [`public.${t}`]), true);
    for (const role of ['anon', 'authenticated']) assert.equal(await one(`select has_table_privilege($1, $2, 'select, insert, update, delete')`, [role, `public.${t}`]), false, `${role} ${t}`);
  }
});

test('old rows: what a player can still see stays, and nothing of value is touched', async () => {
  const a = await Player.create('Oldtimer'), b = await Player.create('Oldfriend'), c = await Player.create('Oldrival');
  const ago = (d) => `now() - interval '${d} days'`;
  const duel = (status, days, live, kind = '1v1', side = [b.heroId], from = a.heroId) => one(`insert into public.pvp_fights (location, challenger, target, side_a, side_b, kind, status, live, winner, created_at, ended_at, log, state)
    values ('hearthmoor', $1, $2, array[$1::uuid], $3::uuid[], $4, $5, $6, 'a', ${ago(days)}, ${ago(days)}, '[{"t":"x"}]', '{}') returning id::int`, [from, side[0], side, kind, status, live]);
  // the ladder needs one live one-against-one duel, "your last fights" the newest five
  const ranked = await duel('done', 90, true);
  const old = [];
  for (let i = 0; i < 6; i++) old.push(await duel('done', 60 - i, false));
  const fresh = await duel('done', 2, false);
  const dead = [await duel('declined', 3, true), await duel('expired', 3, true), await duel('pending', 3, false)];
  const asked = await duel('pending', 0, true);
  const bystander = await duel('done', 80, false, 'party', [c.heroId, b.heroId]);
  // trades, auctions
  const trade = (status, days) => one(`insert into public.trades (a, b, status, closed_at) values ($1, $2, $3, ${days == null ? 'null' : ago(days)}) returning id::int`, [a.heroId, b.heroId, status]);
  const trades = [await trade('done', 10), await trade('done', 1), await trade('open', null)];
  const lot = (status, days) => one(`insert into public.auction_listings (seller_id, seller_name, item, item_id, name, slot, rarity, min_level, price, status, expires_at, closed_at)
    values ($1, 'x', '{}', (select id from public.item_templates order by id limit 1), 'x', 'ring', 'rare', 1, 5, $2, ${ago(30)}, ${days == null ? 'null' : ago(days)}) returning id::int`, [a.heroId, status]);
  const lots = [await lot('sold', 20), await lot('sold', 10), await lot('open', null)];
  // fights: fifteen in the journal
  await sql(`insert into public.battles (character_id, monster_id, monster_name, monster_level, monster_atk, mode, status, hero_hp, hero_max_hp, monster_hp, monster_max_hp, hero, started_at, ended_at)
    select $1, 'thornrat', 'T', 1, 1, 'manual', 'won', 1, 1, 0, 1, '{}', ${ago(4)}, ${ago(4)} from generate_series(1, 22)`, [a.heroId]);
  // summaries of Auto-Battle: five
  await sql(`insert into public.auto_sessions (character_id, monster_id, monster_name, started_at, ended_at, sample) select $1, 'thornrat', 'T', ${ago(9)}, ${ago(9)}, '[1]' from generate_series(1, 8)`, [a.heroId]);
  await sql(`insert into public.auto_sessions (character_id, monster_id, monster_name, sample) values ($1, 'thornrat', 'T', '[1]')`, [b.heroId]);
  // letters
  const letter = (subject, extra) => sql(`insert into public.mail (from_id, from_name, to_id, subject, sent_at, arrives_at, ${Object.keys(extra).join(', ')}) values ($1, 'x', $2, $3, ${ago(20)}, ${ago(20)}, ${Object.values(extra).join(', ')})`, [b.heroId, a.heroId, subject]);
  await letter('hidden', { hidden_to: true });
  await letter('collected', { hidden_to: true, gold: 5, post: `'hearthmoor'`, collected_at: 'now()' });
  await letter('kept', { hidden_to: false });
  await letter('gold inside', { hidden_to: true, gold: 5, post: `'hearthmoor'` });
  await letter('item inside', { hidden_to: true, items: `'[{"item_id": "x"}]'`, post: `'hearthmoor'` });
  await letter('goods inside', { hidden_to: true, res: `'{"plank_1": 3}'` });

  const before = { near: (await a.call('nearby')).recent, rating: await one('select public.pvp_ladder() ->> 0') };
  const o = await one('select public.retention_sweep()');
  assert.equal(await one(`select fails from public.tick_log where part = 'retention'`) ?? 0, 0);
  const left = async (t, ids) => (await sql(`select id::int from public.${t} where id = any($1) order by id`, [ids])).map((r) => r.id);
  assert.deepEqual(await left('pvp_fights', [ranked, ...old, fresh, ...dead, asked, bystander]), [ranked, ...old.slice(3), fresh, asked, bystander].sort((x, y) => x - y));
  assert.deepEqual((await a.call('nearby')).recent, before.near, 'the last fights are the same');
  assert.equal(before.near.length, 5);
  assert.deepEqual(await left('trades', trades), trades.slice(1));
  assert.deepEqual(await left('auction_listings', lots), lots.slice(1));
  assert.equal(await one('select count(*)::int from public.battles where character_id = $1', [a.heroId]), 15);
  assert.equal(await one('select count(*)::int from public.auto_sessions where character_id = $1', [a.heroId]), 5);
  assert.equal(await one(`select count(*)::int from public.auto_sessions where character_id = $1 and sample <> '[]'`, [a.heroId]), 0);
  assert.equal(await one(`select count(*)::int from public.auto_sessions where character_id = $1 and sample <> '[]'`, [b.heroId]), 1, 'a running session keeps its samples');
  assert.deepEqual((await sql(`select subject from public.mail where to_id = $1 order by 1`, [a.heroId])).map((r) => r.subject), ['gold inside', 'goods inside', 'item inside', 'kept']);
  assert.equal(o.letters, 2);
  // at most so many at a time
  await sql(`insert into public.trades (a, b, status, closed_at) select $1, $2, 'done', ${ago(9)} from generate_series(1, 7)`, [a.heroId, b.heroId]);
  assert.equal((await one('select public.retention_sweep(5)')).trades, 5);
  assert.equal((await one('select public.retention_sweep(5)')).trades, 2);
});

test('a crowded place: sixty heroes, the own party and guild first, and how many there are', async () => {
  const p = await Player.create('Crowded'), mate = await Player.create('Mate');
  const party = await one('insert into public.parties (leader_id) values ($1) returning id', [p.heroId]);
  await sql('insert into public.party_members (party_id, character_id) values ($1, $2), ($1, $3)', [party, p.heroId, mate.heroId]);
  await mate.call('nearby');
  await sql(`with u as (insert into auth.users (id) select gen_random_uuid() from generate_series(1, 90) returning id)
    insert into public.characters (user_id, name, level, location, seen_at, str, agi, intellect, vit, hp) select id, 'Extra' || translate(i::text, '0123456789', 'abcdefghij'), 20 + i % 40, 'hearthmoor', now(), 5, 5, 5, 5, 50 from (select id, row_number() over () i from u) x`);
  const n = await p.call('nearby');
  assert.equal(n.here.length, 60);
  assert.equal(n.here_n, 91);
  assert.ok(n.here.some((h) => h.id === mate.heroId && h.same_party), 'level 1, and still in the list');
  assert.equal(n.here[0].level, 59);
  await sql(`update public.characters set seen_at = now() - interval '1 day' where name like 'Extra%'`);
  const few = await p.call('nearby');
  assert.deepEqual([few.here.length, few.here_n], [1, 1]);
});

test('a heartbeat writes the hero at most every 45 seconds, and looks into the dark once a minute', async () => {
  const p = await Player.create('Heart');
  const seen = (s) => sql(`update public.characters set seen_at = now() - interval '${s} seconds' where id = $1`, [p.heroId]);
  const at = () => one('select extract(epoch from now() - seen_at)::int from public.characters where id = $1', [p.heroId]);
  await seen(30); await p.call('nearby'); assert.equal(await at(), 30);
  await seen(50); await p.call('nearby'); assert.equal(await at(), 0);
  // in the dark: the night catches a hero at the first heartbeat a minute after the last look, and at once in a sync
  await clime({ on: true, night: true });
  await sql(`update public.characters set level = 20, location = 'mossy_hollow', city_spot = null, action = null, hp = 1, hp_updated_at = now() - interval '3 hours', watch_at = now() - interval '20 seconds' where id = $1`, [p.heroId]);
  const { location } = await p.hero();
  await p.call('pulse');
  assert.equal((await p.hero()).location, location, 'looked twenty seconds ago');
  await sql(`update public.characters set watch_at = now() - interval '70 seconds' where id = $1`, [p.heroId]);
  await p.call('pulse');
  assert.notEqual((await p.hero()).location, location, 'carried to the hearth');
});

test('health of the server: for the admins only', async () => {
  const p = await Player.create('Keeper');
  await assert.rejects(p.call('admin_health'), /Admins only/);
  await sql(`insert into public.admins (user_id, added_by) values ($1, 'test')`, [p.userId]);
  await sql('select public.minute_tick()');
  await sql(`select public.tick_note('siege', now(), 'boom')`);
  await sql(`update public.tick_log set ran_at = now() - interval '1 hour' where part in ('weather', 'minute')`);
  await sql(`insert into public.tick_log (part, ran_at) values ('fronts', now() - interval '5 hours') on conflict (part) do update set ran_at = excluded.ran_at`);
  const real = await sql(`select n.nspname as schema, c.relname as table, pg_total_relation_size(c.oid) as bytes from pg_class c join pg_namespace n on n.oid = c.relnamespace
     where c.relkind = 'r' and n.nspname in ('public', 'auth', 'cron') order by 3 desc limit 3`);
  // (it goes by the last count the database made of each table; one that was only just built has not counted all of them)
  for (const t of real) await sql(`analyze ${t.schema}."${t.table}"`);
  const h = await p.call('admin_health');
  const part = Object.fromEntries(h.parts.map((x) => [x.part, x]));
  assert.ok(h.size > 1e6 && h.size_warn === 350 * 1024 * 1024 && h.big.length === 5);
  // v0.41.5: found without opening every table, and still the biggest ones with their real sizes.
  assert.deepEqual(h.big.slice(0, 3).map((t) => [t.table, Number(t.bytes)]), real.map((t) => [t.table, Number(t.bytes)]));
  assert.deepEqual([part.siege.fails, part.siege.error], [1, 'boom']);
  assert.equal(part.bank.error, null);
  assert.deepEqual([part.weather.late, part.minute.late, part.fronts.late, part.bank.late], [true, true, false, false]);
});

test('an alliance lists its founder first, then the others by name, when they joined at the same moment', async () => {
  const src = await one(`select pg_get_functiondef('public.diplo_state()'::regprocedure)`);
  assert.match(src, /order by am\.joined_at, \(am\.guild_id = a\.founder\) desc, x\.name\)/);
});
