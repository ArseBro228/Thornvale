// v0.39.9 (0307): who may read what, who may call what, and how often.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { mkdtempSync, readFileSync, rmSync, symlinkSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { useDb, db, Player, sql } from './helpers.mjs';
import { migrationFiles, migrationsDir, root } from '../../scripts/lib/migrate.mjs';

useDb();

const one = async (t, p = []) => Object.values((await sql(t, p))[0] ?? {})[0];
const code = (k) => (e) => { assert.equal(JSON.parse(e.details ?? '{}').k, k, e.message); return true; };
/** Reads as this player does through the Data API. */
async function reads(p, text, params = []) {
  await db.query('savepoint r');
  try {
    await db.query('set local role authenticated');
    await db.query(`select set_config('request.jwt.claim.sub', $1, true)`, [p.userId]);
    return (await db.query(text, params)).rows;
  } finally {
    await db.query('rollback to savepoint r');
    await db.query('set local role postgres');
  }
}
const lines = async (p, like) => Number(await one('select count(*) from public.adventure_log where character_id = $1 and body like $2', [p.heroId, like]));

// ---------------------------------------------------------------- what players read

test("a player reads the row of their own hero, an admin every hero's", async () => {
  const [a, b] = [await Player.create('Ana'), await Player.create('Bob')];
  assert.deepEqual((await reads(b, 'select name from public.characters')).map((r) => r.name), ['Bob']);
  // The rules of the hero's other tables look into this one.
  await sql(`insert into public.inventory (character_id, item_id, rarity) values ($1, 'shop_heavy_chest_5', 'rare'), ($2, 'shop_heavy_chest_5', 'rare')`, [a.heroId, b.heroId]);
  assert.deepEqual([...new Set((await reads(b, 'select character_id from public.inventory')).map((r) => r.character_id))], [b.heroId]);
  assert.ok((await reads(b, 'select id from public.adventure_log')).length > 0);
  // What the game shows of others comes from its functions.
  await b.call('nearby');
  await sql('update public.characters set seen_at = now() where id = $1', [a.heroId]);
  assert.deepEqual((await b.call('nearby')).here.filter((h) => h.name === 'Ana').length, 1);
  assert.equal((await b.call('get_my_state')).character.name, 'Bob');
  await sql('insert into public.admins (user_id) values ($1)', [b.userId]);
  assert.ok((await reads(b, 'select name, race, class, level, created_at, seen_at from public.characters')).length >= 2, 'the /watch page reads all of them');
});

test("a guild's roster and treasury are for its members; its chat still reaches them", async () => {
  const [a, b] = [await Player.create('Ana'), await Player.create('Bob')];
  const g = await one(`insert into public.guilds (name, tag, treasury) values ('Tester Guild', 'TST', 500) returning id`);
  await sql(`insert into public.guild_members (guild_id, character_id, rank) values ($1, $2, 'leader')`, [g, a.heroId]);
  await sql(`insert into public.guild_chat (guild_id, character_id, author, body) values ($1, $2, 'Ana', 'hello')`, [g, a.heroId]);
  assert.deepEqual((await reads(a, 'select treasury from public.guilds')).map((r) => Number(r.treasury)), [500]);
  assert.equal((await reads(a, `select id from public.guild_chat where guild_id = $1`, [g])).length, 1);
  assert.equal((await reads(b, 'select id from public.guilds')).length, 0);
  assert.equal((await reads(b, 'select character_id from public.guild_members')).length, 0);
  assert.equal((await reads(b, 'select id from public.guild_chat')).length, 0);
});

// ---------------------------------------------------------------- what may be called

const VISITORS = ['before_request', 'content_revs', 'login_email', 'report_error', 'tr_languages', 'tr_news', 'world_page'];

test('without an account only this list can be called', async () => {
  const open = await sql(`select distinct proname from pg_proc where pronamespace = 'public'::regnamespace and has_function_privilege('anon', oid, 'execute') order by 1`);
  assert.deepEqual(open.map((r) => r.proname), VISITORS);
  assert.deepEqual((await one('select public.visitor_functions()')).sort(), VISITORS);
});

test('nothing is open to everybody by itself, and a new function starts closed', async () => {
  const pub = await sql(`select p.oid::regprocedure::text f from pg_proc p, aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
    where p.pronamespace = 'public'::regnamespace and a.grantee = 0
      and not exists (select 1 from pg_depend d where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e')`);
  assert.deepEqual(pub.map((r) => r.f), [], 'grant it to authenticated by name, or revoke it from public');
  await sql('create function public.house_rules_new() returns int language sql as $$ select 1 $$');
  for (const r of ['anon', 'authenticated']) assert.equal(await one(`select has_function_privilege($1, 'public.house_rules_new()', 'execute')`, [r]), false, r);
  await sql('create table public.house_rules_table (id int)');
  for (const r of ['anon', 'authenticated']) for (const k of ['select', 'insert', 'truncate', 'references', 'trigger']) {
    assert.equal(await one(`select has_table_privilege($1, 'public.house_rules_table', $2)`, [r, k]), false, `${r} ${k}`);
  }
  assert.equal(await one(`select count(*)::int from information_schema.table_privileges where table_schema = 'public' and grantee in ('anon', 'authenticated', 'PUBLIC') and privilege_type <> 'SELECT'`), 0);
});

test('play() finds every function it needs open to players', async () => {
  // It runs with the rights of its caller, and so does every plain helper it calls: a closed one would stop the whole batch.
  const bad = await sql(`with recursive f as (select proname, string_agg(prosrc, ' ') src, bool_and(prosecdef) def, bool_or(has_function_privilege('authenticated', oid, 'execute')) ok
       from pg_proc where pronamespace = 'public'::regnamespace and prorettype <> 'trigger'::regtype group by 1),
     need(fn) as (select unnest(array['play'] || (select array_agg(fn) from public.play_rules)) collate "C"
       union select m[1] from need join f on f.proname = need.fn and not f.def, lateral regexp_matches(f.src, '\\m([a-z0-9_]+)\\s*\\(', 'g') m)
    select fn from need join f on f.proname = need.fn where not ok order by 1`);
  assert.deepEqual(bad.map((r) => r.fn), []);
});

test('helpers that answer for any hero are not for players', async () => {
  for (const f of ['char_stats(uuid)', 'court_rep(uuid, text)', 'reset_perks()', 'contact_gate(uuid, uuid, text, text)', 'call_count()', 'caller_place()'])
    assert.equal(await one(`select has_function_privilege('authenticated', 'public.' || $1, 'execute')`, [f]), false, f);
  for (const t of ['call_counts', 'contacts', 'login_places', 'migration_log', 'login_attempts'])
    assert.equal(await one(`select has_table_privilege('authenticated', 'public.' || $1, 'select') or has_table_privilege('anon', 'public.' || $1, 'select')`, [t]), false, t);
});

// ---------------------------------------------------------------- how often

/** What the API does before a call. `claims`: false = none at all. */
async function hook(p, path, { claims = true } = {}) {
  await db.query('savepoint h');
  try {
    await db.query(`set local role ${p ? 'authenticated' : 'anon'}`);
    await db.query(`select set_config('request.path', $1, true), set_config('request.jwt.claim.sub', '', true), set_config('request.jwt.claims', $2, true)`,
      [path, claims ? JSON.stringify(p ? { sub: p.userId, role: 'authenticated' } : { role: 'anon' }) : '']);
    await db.query('select public.before_request()');
    await db.query('release savepoint h');
    return null;
  } catch (e) {
    await db.query('rollback to savepoint h');
    return e;
  } finally {
    await db.query('set local role postgres');
  }
}
const counted = async (p) => Number((await one('select n from public.call_counts where user_id = $1', [p.userId])) ?? 0);

test('calls that change something are counted by account and minute; questions, batches and tables are not', async () => {
  const a = await Player.create('Ana');
  for (const f of ['pulse', 'pvp_state', 'nearby', 'play', 'hero_look', 'admin_health', 'siege_state']) assert.equal(await hook(a, `/rpc/${f}`), null, f);
  assert.equal(await hook(a, '/zones'), null);
  assert.equal(await counted(a), 0);
  for (const f of ['fight_action', 'pvp_act', 'sync']) assert.equal(await hook(a, `/rpc/${f}`), null, f);
  assert.equal(await counted(a), 3);
  assert.equal(await hook(null, '/rpc/login_email'), null, 'nobody to count');
});

test('past the limit an account waits for the next minute, others play on, and 0 switches the limit off', async () => {
  const [a, b] = [await Player.create('Ana'), await Player.create('Bob')];
  const limit = Number(await one(`select val from public.net_tune where key = 'direct_per_min'`));
  // Three windows with a fight each (an action every 2 s) and a battle at sea in one of them stay far below.
  assert.ok(limit >= 2 * (3 * 30 + 20), `${limit} a minute`);
  await sql(`insert into public.call_counts (user_id, win, n) values ($1, now(), $2)`, [a.userId, limit - 1]);
  assert.equal(await hook(a, '/rpc/fight_action'), null);
  const e = await hook(a, '/rpc/fight_action');
  assert.equal(JSON.parse(e.detail).k, 'e_play_rate');
  assert.equal(await hook(a, '/rpc/pulse'), null, 'looking is still possible');
  assert.equal(await hook(b, '/rpc/fight_action'), null);
  await sql(`update public.call_counts set win = now() - interval '61 seconds' where user_id = $1`, [a.userId]);
  assert.equal(await hook(a, '/rpc/fight_action'), null);
  assert.equal(await counted(a), 1);
  await sql(`update public.call_counts set n = 99999 where user_id = $1`, [a.userId]);
  await sql(`update public.net_tune set val = 0 where key = 'direct_per_min'`);
  assert.equal(await hook(a, '/rpc/fight_action'), null);
});

test('a counter in trouble, a call without claims or a strange id never stops the API', async () => {
  const a = await Player.create('Ana');
  assert.equal(await hook(a, '/rpc/fight_action', { claims: false }), null);
  assert.equal(await hook({ userId: 'not-an-id' }, '/rpc/fight_action'), null);
  await sql('drop table public.call_counts');
  assert.equal(await hook(a, '/rpc/fight_action'), null);
  // ... and the queue of the account is still held then.
  await hook(a, '/rpc/fight_action');
  assert.ok(Number(await one(`select count(*) from pg_locks where locktype = 'advisory' and pid = pg_backend_pid() and granted`)) > 0);
});

// ---------------------------------------------------------------- contact, letters

test('asking the same hero again and again leaves one line in their log', async () => {
  const [a, b] = [await Player.create('Ana'), await Player.create('Bob')];
  for (let i = 0; i < 5; i++) {
    await a.call('friend_add', { p_name: 'Bob' });
    await a.call('friend_cancel', { p_to: b.heroId });
  }
  await a.call('friend_add', { p_name: 'Bob' });
  assert.equal(await lines(b, 'Ana wants to be your friend%'), 1);
  assert.equal((await b.call('friends_state')).incoming.length, 1, 'the request itself is there');
  for (let i = 0; i < 3; i++) await a.call('party_invite', { p_name: 'Bob' });
  assert.equal(await lines(b, 'Ana invites you%'), 1);
  for (let i = 0; i < 3; i++) await a.call('trade_open', { p_char: b.heroId });
  assert.equal(await lines(b, 'Ana wants to trade%'), 1);
  for (let i = 0; i < 3; i++) await a.call('pvp_cancel', { p_id: await a.call('pvp_challenge', { p_target: b.heroId }) });
  assert.equal(await lines(b, 'Ana challenges you%'), 1);
  // Ten minutes later it is news again.
  await sql(`update public.contacts set at = now() - interval '11 minutes' where from_id = $1`, [a.heroId]);
  await a.call('party_invite', { p_name: 'Bob' });
  assert.equal(await lines(b, 'Ana invites you%'), 2);
});

test('a dozen times to one hero and sixty in all are enough for ten minutes', async () => {
  const [a, b] = [await Player.create('Ana'), await Player.create('Bob')];
  for (let i = 0; i < 12; i++) await a.call('party_invite', { p_name: 'Bob' });
  await assert.rejects(a.call('party_invite', { p_name: 'Bob' }), code('e_contact_often'));
  await a.call('friend_add', { p_name: 'Bob' });       // another kind of request
  // A leader calls a big party together: forty invites to forty heroes are no trouble.
  await sql(`insert into public.contacts (from_id, to_id, kind) select $1, gen_random_uuid(), 'party' from generate_series(1, 46)`, [a.heroId]);
  await a.call('trade_open', { p_char: b.heroId });    // the 60th
  await assert.rejects(a.call('pvp_challenge', { p_target: b.heroId }), code('e_contact_many'));
  await sql('select public.minute_sweep()');
  assert.ok(Number(await one('select count(*) from public.contacts')) > 0);
  await sql(`update public.contacts set at = now() - interval '2 hours' where true`);
  await sql('select public.minute_sweep()');
  assert.equal(Number(await one('select count(*) from public.contacts')), 0);
});

const letter = (to, p_subject, p_body, more = {}) => ({ p_to: to, p_subject, p_body, ...more });

test('whoever is muted writes no letters, but may send a parcel without words', async () => {
  const [a] = [await Player.create('Ana'), await Player.create('Bob')];
  await sql(`update public.characters set gold = 500, muted_until = 'infinity' where id = $1`, [a.heroId]);
  await assert.rejects(a.call('mail_send', letter('Bob', '', 'hello')), code('e_muted_forever'));
  await assert.rejects(a.call('mail_send', letter('Bob', 'hello', '')), code('e_muted_forever'));
  const post = await one('select id from public.mail_posts() where id = $1', ['hearthmoor']);
  await a.call('mail_send', letter('Bob', '', '', { p_gold: 5, p_post: post }));
  await sql(`update public.characters set muted_until = null where id = $1`, [a.heroId]);
  await a.call('mail_send', letter('Bob', 'hello', 'there'));
});

test('a letter goes through the filter of the chat, and its reader can report it once', async () => {
  const [a, b, c] = [await Player.create('Ana'), await Player.create('Bob'), await Player.create('Cid')];
  await sql(`update public.characters set gold = 500 where id = $1`, [a.heroId]);
  await sql(`insert into public.chat_filter (word, added_by) values ('grumblefoot', 'test')`);
  const { id } = await a.call('mail_send', letter('Bob', 'you grumblefoot', 'grumblefoot!'));
  assert.deepEqual(await sql('select subject, body from public.mail where id = $1', [id]), [{ subject: 'you ***********', body: '***********!' }]);
  const report = (p) => p.call('report_chat', { p_channel: 'mail', p_id: id, p_reason: 'Insults' });
  await assert.rejects(report(b), code('e_report_message_gone'), 'still on the road');
  await sql(`update public.mail set arrives_at = now() - interval '1 second' where id = $1`, [id]);
  await assert.rejects(report(c), code('e_report_message_gone'), 'somebody else');
  await assert.rejects(report(a), code('e_report_message_gone'), 'the writer');
  await report(b);
  await assert.rejects(report(b), code('e_report_already'));
  const r = (await sql(`select target, body from public.chat_reports where channel = 'mail'`))[0];
  assert.deepEqual(r, { target: a.heroId, body: 'you ***********\n***********!' });
  // An admin takes the words out; what the parcel holds is not touched.
  await sql(`update public.mail set gold = 7 where id = $1`, [id]);
  await sql('insert into public.admins (user_id) values ($1)', [c.userId]);
  await c.call('admin_mod_delete', { p_channel: 'mail', p_id: id });
  assert.deepEqual(await sql('select subject, body, gold from public.mail where id = $1', [id]), [{ subject: '', body: '', gold: 7 }]);
});

// ---------------------------------------------------------------- news from the server

test('who may listen to a fight is who may look at it', async () => {
  const [a, b, c, d] = [await Player.create('Ana'), await Player.create('Bob'), await Player.create('Cid'), await Player.create('Dan')];
  await sql(`update public.characters set location = (select id from public.zones where id <> 'hearthmoor' and not city order by id limit 1) where id = $1`, [d.heroId]);
  const id = await a.call('pvp_challenge', { p_target: b.heroId });
  const may = async (p, t) => (await reads(p, 'select public.rt_can_listen($1) ok', [t]))[0].ok;
  assert.equal(await may(a, `tv:pvp:${id}`), false, 'not begun');
  await b.call('pvp_accept', { p_id: id });
  assert.deepEqual([await may(a, `tv:pvp:${id}`), await may(b, `tv:pvp:${id}`), await may(c, `tv:pvp:${id}`), await may(d, `tv:pvp:${id}`)], [true, true, true, false]);
  for (const t of ['tv:pvp:', 'tv:pvp:0', 'tv:pvp:x', `tv:pvp:${'9'.repeat(18)}`, `tv:pvp:${'9'.repeat(40)}`, `pvp-${id}`, 'presence']) assert.equal(await may(a, t), false, t);
  for (const t of ['tv:settlements', 'tv:sieges']) assert.equal(await may(d, t), true, t);
});

/** Notes what rt_send() would say, instead of saying it. */
const ears = () => sql(`create table public.said_test (topic text, event text, d jsonb);
  create or replace function public.rt_send(p_topic text, p_event text, p_payload jsonb) returns void language sql security definer set search_path = public as
    $$ insert into public.said_test values (p_topic, p_event, p_payload) $$`);

test('every move of a fight is told on its topic, and the fighters are nudged as before', async () => {
  const [a, b] = [await Player.create('Ana'), await Player.create('Bob')];
  const id = await a.call('pvp_challenge', { p_target: b.heroId });
  await b.call('pvp_accept', { p_id: id });
  await ears();
  await a.call('pvp_act', { p_id: id, p_action: 'yield' });
  const seq = Number(await one('select seq from public.pvp_fights where id = $1', [id]));
  const said = await sql('select topic, event, d from public.said_test');
  assert.deepEqual(said.filter((s) => s.topic === `tv:pvp:${id}`).at(-1), { topic: `tv:pvp:${id}`, event: 'move', d: { seq } });
  for (const p of [a, b]) assert.ok(said.some((s) => s.topic === `tv:me:${p.heroId}` && s.d.k === 'pvp'));
});

test('a change of settlements or sieges is told once in a request, and nothing is told when nothing changed', async () => {
  const g = await one(`insert into public.guilds (name, tag) values ('Tester Guild', 'TST') returning id`);
  const reg = await one('select id from public.regions order by id limit 1');
  await sql(`insert into public.settlements (region, guild_id, type, name, x, y) select $1, $2, (select id from public.settlement_types order by sort limit 1), 'Test ' || n, n, n from generate_series(1, 3) n`, [reg, g]);
  await ears();
  await sql(`select set_config('tv.told_settlements', '', true)`);
  await sql(`update public.settlements set name = name where guild_id = $1`, [g]);
  assert.equal(Number(await one('select count(*) from public.said_test')), 0);
  await sql(`update public.settlements set raids = raids + 1 where guild_id = $1`, [g]);
  assert.deepEqual(await sql('select topic, event from public.said_test'), [{ topic: 'tv:settlements', event: 'news' }]);
  // Tabs from before v0.39.9 listen to the tables themselves.
  assert.deepEqual((await sql(`select tablename from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename in ('settlements', 'sieges') order by 1`)).map((r) => r.tablename), ['settlements', 'sieges']);
});

test('who is online is what the server saw of them', async () => {
  const [a, b, c] = [await Player.create('Ana'), await Player.create('Bob'), await Player.create('Cid')];
  await sql(`insert into public.play_state (user_id, rev, win) values ($1, 1, now()), ($2, 1, now() - interval '5 minutes'), ($3, 1, now())
    on conflict (user_id) do update set win = excluded.win`, [a.userId, b.userId, c.userId]);
  await sql(`update public.characters set banned_until = 'infinity' where id = $1`, [c.heroId]);
  const on = await b.call('online_now');
  assert.ok(on.includes('Ana') && !on.includes('Bob') && !on.includes('Cid'), on.join());
});

// ---------------------------------------------------------------- the login by name

test('wrong passwords count by name and address', async (t) => {
  // scripts/test-db.mjs adds this column of the account service; a database copied by hand may not have it.
  if (!(await one(`select count(*)::int from information_schema.columns where table_schema = 'auth' and table_name = 'users' and column_name = 'is_anonymous'`))) return t.skip('auth.users is not set up');
  const a = await Player.create('Ana'), b = await Player.create('Bob');
  await sql(`update auth.users set email = 'ana@example.test', encrypted_password = extensions.crypt('right one', extensions.gen_salt('bf', 4)) where id = $1`, [a.userId]);
  await sql(`update auth.users set email = 'bob@example.test', encrypted_password = extensions.crypt('right two', extensions.gen_salt('bf', 4)) where id = $1`, [b.userId]);
  const login = async (name, password, headers) => {
    await sql(`select set_config('request.headers', $1, true)`, [headers === null ? '' : JSON.stringify(headers)]);
    await db.query('set local role anon');
    const { r } = (await db.query('select public.login_email($1, $2) r', [name, password])).rows[0];
    await db.query('set local role postgres');
    return r;
  };
  const home = { 'cf-connecting-ip': '203.0.113.5' }, far = (n) => ({ 'x-forwarded-for': `198.51.100.${n}, 10.0.0.1` });
  const many = /Too many/, wrong = /Wrong name/;
  assert.equal((await login('ana', 'right one', home)).email, 'ana@example.test');
  for (let i = 0; i < 5; i++) assert.match((await login('Ana', 'no', far(1))).error, wrong);
  assert.match((await login('Ana', 'right one', far(1))).error, many, 'five from one address');
  assert.equal((await login('Ana', 'right one', far(2))).email, 'ana@example.test', 'another address is not concerned');
  // From everywhere together: thirty, but where the player has logged in before nothing changes.
  await sql(`insert into public.login_attempts (name_lower, addr) select 'ana', 'x' || n from generate_series(1, 30) n`);
  assert.match((await login('Ana', 'right one', far(3))).error, many);
  assert.equal((await login('Ana', 'right one', home)).email, 'ana@example.test');
  for (let i = 0; i < 5; i++) await login('Ana', 'no', home);
  assert.match((await login('Ana', 'right one', home)).error, many, 'and the own wrong ones count');
  // One address, many names.
  for (let i = 0; i < 25; i++) await login(`nobody${i}`, 'no', far(1));
  assert.match((await login('Bob', 'right two', far(1))).error, many);
  assert.equal((await login('Bob', 'right two', far(9))).email, 'bob@example.test');
  // The server is told no address, or nonsense: by name alone, as before.
  for (const h of [null, {}, { 'x-forwarded-for': 'nonsense' }]) assert.equal((await login('Bob', 'right two', h)).email, 'bob@example.test');
  for (let i = 0; i < 5; i++) await login('Bob', 'no', null);
  assert.match((await login('Bob', 'right two', {})).error, many);
  // Addresses are not kept as they are.
  assert.equal(Number(await one(`select count(*) from public.login_places where addr ~ '\\.'`)) + Number(await one(`select count(*) from public.login_attempts where addr ~ '\\.'`)), 0);
  const place = async (ip) => one(`select public.caller_place() from set_config('request.headers', $1, true)`, [JSON.stringify({ 'cf-connecting-ip': ip })]);
  assert.equal(await place('2001:db8:1:2::1'), await place('2001:db8:1:2:ffff::9'), 'an IPv6 line is one place');
  assert.notEqual(await place('2001:db8:1:2::1'), await place('2001:db8:1:3::1'));
});

// ---------------------------------------------------------------- which migrations a database has

test('migration_log knows every migration up to 0307 by its full name, with the md5 of its text', async () => {
  const have = new Map((await sql('select name, md5 from public.migration_log')).map((r) => [r.name, r.md5]));
  const files = migrationFiles().filter((f) => f.name < '0308');
  assert.deepEqual(files.filter((f) => !have.has(f.name)).map((f) => f.name), []);
  assert.deepEqual(files.filter((f) => f.name < '0307' && have.get(f.name) !== f.md5).map((f) => f.name), [], 'a migration that was released never changes');
});

test('the text of release-bundle.mjs runs on this database once, and only after the right migration', async () => {
  const dir = mkdtempSync(join(tmpdir(), 'tv-bundle-'));
  try {
    const files = migrationFiles(), last = files.at(-1).name;
    for (const f of files) symlinkSync(join(migrationsDir, f.name), join(dir, f.name));
    writeFileSync(join(dir, '9999_try.sql'), 'create table public.bundle_try (id int);\n');
    // A database made by hand may miss names that came after 0307: here only the bundle is tried.
    for (const f of files) await sql('insert into public.migration_log (name, md5) values ($1, $2) on conflict (name) do nothing', [f.name, f.md5]);
    const text = (after) => execFileSync(process.execPath, [join(root, 'scripts', 'release-bundle.mjs'), '--dir', dir, '--after', after], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'], maxBuffer: 64 << 20 })
      // This test has its own transaction around everything.
      .replace(/^begin;$/m, '').replace(/^rollback;\n[\s\S]*$/m, '');
    await sql('savepoint s');
    await assert.rejects(sql(text(files.at(-2).name.slice(0, 4))), /This database is at/);
    await db.query('rollback to savepoint s');
    await sql(text(last.slice(0, 4)));
    assert.equal(await one(`select md5 from public.migration_log where name = '9999_try.sql'`), await one('select md5($1)', ['create table public.bundle_try (id int);\n']));
    assert.equal(await one(`select to_regclass('public.bundle_try') is not null`), true);
    await assert.rejects(sql(text(last.slice(0, 4))), /This database is at 9999/);
  } finally { rmSync(dir, { recursive: true, force: true }); }
});

test('a release takes all it will lock at one moment, before its first file', async () => {
  const held = async () => (await sql(`select n.nspname || '.' || c.relname t from pg_locks l join pg_class c on c.oid = l.relation join pg_namespace n on n.oid = c.relnamespace
    where l.pid = pg_backend_pid() and l.mode = 'AccessExclusiveLock' and c.relkind in ('r', 'p') and n.nspname <> 'pg_catalog' order by 1`)).map((r) => r.t);
  const files = migrationFiles(), good = files.find((f) => f.name.endsWith('_good_order.sql')).name;
  const bundle = execFileSync(process.execPath, [join(root, 'scripts', 'release-bundle.mjs'), '--after', files.at(-2).name.slice(0, 4)], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'], maxBuffer: 1 << 26 });
  // The release does it once for all its files, and 0352 for itself, if it is run by hand.
  for (const step of [/^do \$all\$[^]*?^end \$all\$;$/m.exec(bundle)[0], /^-- All of them at one moment[^]*?^end \$\$;$/m.exec(readFileSync(join(migrationsDir, good), 'utf8'))[0]]) {
    await sql('savepoint s');
    await sql(step);
    const first = await held();
    const ours = (await sql(`select 'public.' || tablename t from pg_tables where schemaname = 'public' and pg_has_role(tableowner, 'usage') order by 1`)).map((r) => r.t);
    assert.deepEqual(first.filter((t) => t.startsWith('public.')), ours);
    // A hosted project borrows tables of the login for every change of a row rule: they are among them already.
    const [r] = await sql(`select tablename t, policyname p from pg_policies where schemaname = 'public' and cmd = 'SELECT' order by 1, 2 limit 1`);
    await sql(`alter policy "${r.p}" on public."${r.t}" using (true)`);
    assert.deepEqual(await held(), first);
    await sql('rollback to savepoint s');
  }
});
