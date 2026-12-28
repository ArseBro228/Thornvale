// v0.42.6 (0352): every request has a size, a time and a number, and every deed counts once.
import { test, describe, before, after } from 'node:test';
import assert from 'node:assert/strict';
import pg from 'pg';
import { useDb, db, Player, sql } from './helpers.mjs';
import { WORLD } from '../../src/lib/worldtables.ts';

const kOf = (e) => JSON.parse((e.details ?? e.detail) || '{}').k;
const fails = (promise, k) => assert.rejects(promise, (e) => { assert.equal(kOf(e), k, e.message); return true; });

// ---------------------------------------------------------------- two requests at the same moment

describe('a journal waits for nobody', () => {
  const open = new Set(), users = [];
  const conn = async () => {
    const c = new pg.Client({ connectionString: process.env.TEST_DB_URL });
    c.on('error', () => {}); c.on('end', () => open.delete(c));
    await c.connect();
    open.add(c);
    return c;
  };
  let root;
  before(async () => { root = await conn(); });
  after(async () => {
    for (const c of open) if (c !== root) await c.end();
    await root.query('delete from auth.users where id = any($1)', [users]);
    await root.query('delete from public.farewells where user_id = any($1)', [users]);
    await root.end();
  });

  test('two entries at the same moment: both are written, and the old lines go', async () => {
    const uid = (await root.query('insert into auth.users (id) values (gen_random_uuid()) returning id')).rows[0].id;
    users.push(uid);
    await root.query('begin');
    await root.query(`select set_config('request.jwt.claim.sub', $1, true)`, [uid]);
    const id = (await root.query('select public.create_character($1, null) id', [`Diary${Math.random().toString(36).replace(/[^a-z]/g, '').slice(0, 7)}`])).rows[0].id;
    await root.query('commit');
    await root.query(`insert into public.adventure_log (character_id, kind, body) select $1, 'info', 'Day ' || i from generate_series(1, 700) i`, [id]);
    // About every eighth entry tidies up, by its number: here each of them has such a number.
    const tidies = async () => root.query(`select setval(pg_get_serial_sequence('public.adventure_log', 'id'), (select min(n) from generate_series(s.v + 1, s.v + 64) n where ((n # (n >> 3)) & 7) = 0), false)
      from (select coalesce(max(last_value), 0) v from pg_sequences where format('%I.%I', schemaname, sequencename)::regclass = pg_get_serial_sequence('public.adventure_log', 'id')::regclass) s`);
    const A = await conn(), B = await conn();
    for (const c of [A, B]) { await c.query('begin'); await c.query(`set local lock_timeout = '2s'`); }
    await tidies(); await A.query(`select public.write_log($1, 'info', 'The first')`, [id]);
    await tidies(); await B.query(`select public.write_log($1, 'info', 'The second')`, [id]);
    await A.query('commit'); await B.query('commit');
    await A.end(); await B.end();
    await tidies(); await root.query(`select public.write_log($1, 'info', 'The third')`, [id]);
    const rows = (await root.query('select body from public.adventure_log where character_id = $1 order by id', [id])).rows.map((r) => r.body);
    assert.deepEqual(rows.slice(-3), ['The first', 'The second', 'The third']);
    assert.ok(rows.length < 60, `${rows.length} lines are left`);
  });
});

// ---------------------------------------------------------------- the rest runs in transactions that are rolled back

useDb();

const rows = sql;
const one = async (t, p = []) => Object.values((await sql(t, p))[0] ?? {})[0];
const tune = (key, val) => sql('update public.net_tune set val = $2 where key = $1', [key, val]);

/** Runs `job` as the Data API does for a request: the role, whose request it is, what was asked for and with which headers. Returns the rows, or the refusal's code. */
async function request(p, path, { headers = {}, method = 'POST', text = null, params = [] } = {}) {
  await db.query('savepoint a');
  try {
    await db.query(`set local role ${p ? 'authenticated' : 'anon'}`);
    await db.query(`select set_config('request.path', $1, true), set_config('request.method', $2, true), set_config('request.headers', $3, true), set_config('request.jwt.claims', $4, true), set_config('request.jwt.claim.sub', $5, true)`,
      [path, method, JSON.stringify({ 'x-forwarded-for': '192.0.2.7', ...headers }), JSON.stringify(p ? { sub: p.userId, role: 'authenticated' } : { role: 'anon' }), p?.userId ?? '']);
    await db.query('select public.before_request()');
    const r = text ? (await db.query(text, params)).rows : null;
    await db.query('release savepoint a');
    return r;
  } catch (e) {
    await db.query('rollback to savepoint a');
    return kOf(e) ?? e.message;
  } finally {
    await db.query(`set local role postgres; set local statement_timeout = 0; select set_config('request.path', '', true)`);
  }
}
const asks = async (p, path, n, o) => { const r = []; for (let i = 0; i < n; i++) r.push(await request(p, path, o)); return r; };

test('questions are counted by account and minute, and past the limit they wait for the next one', async () => {
  const [a, b] = [await Player.create('Ana'), await Player.create('Bob')];
  await tune('asks_per_min', 9);
  assert.deepEqual(await asks(a, '/rpc/pvp_state', 10), [...Array(9).fill(null), 'e_play_rate']);
  assert.equal(await request(b, '/rpc/pvp_state'), null, 'others have a number of their own');
  assert.equal(await request(a, '/rpc/fight_action'), null, 'so have deeds');
  assert.equal(await request(a, '/rpc/play'), null, 'play() counts for itself');
  assert.equal(await request(a, '/rpc/admin_health'), null, 'and the tools of the admins are not counted');
  await sql(`select set_config('req.asks', jsonb_set(current_setting('req.asks')::jsonb, '{m}', '"1"')::text, false)`);
  assert.equal(await request(a, '/rpc/pvp_state'), null, 'the next minute');
  // What costs the server more counts for more: a page of a table as much as three small questions.
  assert.deepEqual(await asks(b, '/zones', 4), [null, null, null, 'e_play_rate']);
  await tune('asks_per_min', 0);
  assert.equal(await request(a, '/zones'), null, '0 = no limit');
});

test('visitors are counted by address, and nobody waits because of a counter in trouble', async () => {
  await tune('visitor_per_min', 3);
  assert.deepEqual(await asks(null, '/rpc/content_revs', 4), [null, null, null, 'e_play_rate']);
  assert.equal(await request(null, '/rpc/content_revs', { headers: { 'x-forwarded-for': '192.0.2.8' } }), null, 'another address');
  assert.deepEqual(await asks(null, '/rpc/content_revs', 5, { headers: { 'x-forwarded-for': 'nonsense' } }), Array(5).fill(null), 'no address, no number');
  await sql(`select set_config('req.asks', 'nonsense', false)`);
  assert.equal(await request(null, '/rpc/content_revs'), null);
  const a = await Player.create('Ana');
  await sql('alter table public.net_tune rename to net_tune_away');
  for (const f of ['/zones', '/rpc/pvp_state', '/rpc/fight_action']) assert.equal(await request(a, f), null, f);
});

test('the limits are far from what a game in three windows asks', async () => {
  // A window asks pulse() inside play(); what travels on its own is a login (some twenty small questions and pages) and a big question now and then.
  assert.ok(Number(await one(`select val from public.net_tune where key = 'asks_per_min'`)) >= 5 * 60);
  // A visit without an account: the numbers of the world, the languages, the newest words; many visitors may share an address.
  const visit = await one(`select public.ask_weight('content_revs') + public.ask_weight('tr_languages') + 2 * public.ask_weight('tr_news')`);
  assert.ok(Number(await one(`select val from public.net_tune where key = 'visitor_per_min'`)) >= 25 * visit);
});

test('a page of a table has its time, a request its size, and only tables and functions are asked for', async () => {
  const a = await Player.create('Ana'), time = `select current_setting('statement_timeout') t`;
  assert.equal((await request(a, '/zones', { text: time }))[0].t, '3s');
  await tune('read_ms', 1500);
  assert.equal((await request(a, '/zones', { text: time }))[0].t, '1500ms');
  await sql(`set local statement_timeout = '7s'`);
  assert.notEqual((await request(a, '/rpc/nearby', { text: time }))[0].t, '1500ms', 'a function has the time of its role');
  for (const p of [a, null]) {
    assert.equal(await request(p, '/'), 'e_play_bad');
    assert.equal(await request(p, '/rpc/graphql'), 'e_play_bad');
    assert.equal(await request(p, '/rpc/report_error', { headers: { 'content-length': '3000000' } }), 'e_play_bad');
    assert.equal(await request(p, '/rpc/report_error', { headers: { 'content-length': '60000' } }), null);
  }
  assert.equal(await request(null, '/rpc/report_error', { headers: { 'content-length': '200000' } }), 'e_play_bad', 'visitors have less to say');
  assert.equal(await request(a, '/rpc/mail_send', { headers: { 'content-length': '200000' } }), null);
  assert.equal(await request(a, '/rpc/admin_tr_save', { headers: { 'content-length': '3000000' } }), null, 'a whole dictionary comes in through the tools');
});

test('a batch that is too long is refused at a glance', async () => {
  const a = await Player.create('Ana');
  // Counts how many of its calls are looked at. (A sequence keeps its number when a request is undone.)
  await sql('create sequence public.looks');
  await sql('alter function public.play_kind(text) rename to play_kind_itself');
  await sql(`create function public.play_kind(p_fn text) returns text language plpgsql security definer set search_path = 'public' as $$ begin perform nextval('public.looks'); return public.play_kind_itself(p_fn); end $$`);
  await sql('grant execute on function public.play_kind(text) to authenticated');
  await fails(a.call('play', { p: JSON.stringify({ k: 'long', s: 1, c: Array.from({ length: 3000 }, () => ({ f: 'nearby' })) }) }), 'e_play_size');
  assert.ok(Number(await one('select last_value from public.looks')) <= 200);
});

// ---------------------------------------------------------------- tables

test('every table that players read asks for a plain question', async () => {
  const bad = await rows(`select c.relname t, p.polname from pg_class c left join pg_policy p on p.polrelid = c.oid and p.polcmd in ('r', '*') and p.polpermissive
     where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p', 'v', 'm') and has_table_privilege('authenticated', c.oid, 'select')
       and (not c.relrowsecurity or p.oid is null or position('SELECT asked_plain() AS asked_plain' in pg_get_expr(p.polqual, p.polrelid)) = 0)`);
  assert.deepEqual(bad, [], 'its row rule begins with (select public.asked_plain()) and …');
});

test('the pages of the game are plain questions: the same rows as ever', async () => {
  const a = await Player.create('Ana');
  await sql(`insert into public.inventory (character_id, item_id) values ($1, 'shop_heavy_chest_5')`, [a.heroId]);
  // The way the Data API writes them.
  const page = (t, cols, more) => `WITH pgrst_source AS (SELECT ${cols.map((c) => `"public"."${t}"."${c}"`).join(', ')} FROM "public"."${t}" ${more}) SELECT count(*)::int n FROM pgrst_source`;
  const count = async (t, cols, more, params = []) => {
    const r = await request(a, `/${t}`, { method: 'GET', text: page(t, cols, more), params });
    assert.ok(Array.isArray(r), `${t}: ${r}`);
    return r[0].n;
  };
  assert.equal(await count('characters', ['id', 'name'], 'WHERE "public"."characters"."id" = $1', [a.heroId]), 1);
  assert.equal(await count('inventory', ['id'], `WHERE "public"."inventory"."character_id" = $1 AND "public"."inventory"."item_id" = 'shop_heavy_chest_5'`, [a.heroId]), 1);
  assert.equal(await count('item_templates', ['id'], `WHERE NOT "public"."item_templates"."id" like $1 ORDER BY id LIMIT 1000`, ['%~%']), 1000);
  assert.ok(await count('zones', ['id', 'name', 'region'], 'ORDER BY sort LIMIT 1000') > 100);
  const shop = `WITH pgrst_source AS (SELECT s.price, row_to_json(i.*)::jsonb item FROM "public"."shop_stock" s LEFT JOIN LATERAL (SELECT t.* FROM "public"."item_templates" t WHERE t.id = s.item_id) i ON TRUE LIMIT 20) SELECT count(item)::int n FROM pgrst_source`;
  assert.equal((await request(a, '/shop_stock', { method: 'GET', text: shop }))[0].n, 20, 'the shelves of a shop come with their pieces');
  // Another shape is none of the game's.
  assert.equal(await request(a, '/zones', { method: 'GET', text: 'SELECT z.id FROM public.zones z LEFT JOIN LATERAL (SELECT 1) x ON TRUE' }), 'e_play_bad');
  assert.equal(await request(a, '/zones', { method: 'GET', text: 'SELECT id FROM public.zones WHERE name ~* $1', params: ['a'] }), 'e_play_bad');
  assert.equal(await request(a, '/zones', { method: 'GET', text: `SELECT ${Array(400).fill('zones.name').join(', ')} FROM public.zones` }), 'e_play_bad');
  // Functions look into the tables as they like.
  assert.ok((await request(a, '/rpc/nearby', { text: 'SELECT z.id FROM public.zones z LEFT JOIN LATERAL (SELECT 1) x ON TRUE' })).length > 100);
  // The switch, for a Data API that one day writes the game's questions in another way.
  await tune('plain_only', 0);
  assert.ok((await request(a, '/zones', { method: 'GET', text: 'SELECT z.id FROM public.zones z LEFT JOIN LATERAL (SELECT 1) x ON TRUE' })).length > 100);
});

test('no function that players may call takes or gives whole rows of a table', async () => {
  const bad = await rows(`select p.oid::regprocedure::text f from pg_proc p where p.pronamespace = 'public'::regnamespace and has_function_privilege('authenticated', p.oid, 'execute')
     and exists (select 1 from pg_class c where c.relkind in ('r', 'p') and c.relnamespace = 'public'::regnamespace and (c.reltype = p.prorettype or c.reltype = any(p.proargtypes)))`);
  assert.deepEqual(bad.map((r) => r.f), [], 'revoke it from authenticated: it is a helper of the server');
});

test('whoever has no account reads the world through world_page(), row for row what a player reads', async () => {
  assert.deepEqual(await rows(`select table_name from information_schema.table_privileges where table_schema = 'public' and grantee = 'anon'`), []);
  const a = await Player.create('Ana');
  const page = async (args) => {
    const names = Object.keys(args);
    return request(null, '/rpc/world_page', { text: `select public.world_page(${names.map((n, i) => `${n} => $${i + 1}`).join(', ')}) r`, params: names.map((n) => args[n]) });
  };
  for (const [name, w] of Object.entries(WORLD)) {
    const order = w.order ?? ['sort', 'id'], got = [];
    for (let from = 0; ; from += 1000) {
      const r = await page({ p_table: w.table, p_columns: w.columns?.split(', ') ?? null, p_order: order, p_eq: w.eq ?? null, p_from: from });
      assert.ok(Array.isArray(r), `${name}: ${r}`);
      got.push(...r[0].r);
      if (r[0].r.length < 1000) break;
    }
    const want = await request(a, '/rpc/nearby', { text: `select to_jsonb(the_row) r from (select ${w.columns ?? '*'} from public.${w.table} where ${w.table === 'item_templates' ? `id not like '%~%'` : 'true'}
      and ${w.eq ? `${w.eq[0]} = '${w.eq[1]}'` : 'true'}) the_row` });
    const set = (l) => l.map((x) => JSON.stringify(Object.entries(x).sort(([p], [q]) => (p < q ? -1 : 1)))).sort();
    assert.deepEqual(set(got), set(want.map((x) => x.r)), name);
  }
  // It knows the tables of the world and their columns, nothing else.
  for (const args of [{ p_table: 'characters' }, { p_table: 'nowhere' }, { p_table: 'zones', p_columns: ['id', 'nowhere'] }, { p_table: 'zones', p_order: ['id desc'] }, { p_table: 'zones', p_eq: ['id'] }, { p_table: 'zones', p_from: -1 }])
    assert.equal(await page(args), 'e_play_bad', JSON.stringify(args));
});

// ---------------------------------------------------------------- every call once

test('a call with the key of an earlier one is told that it went through', async () => {
  const [a, b] = [await Player.create('Ana'), await Player.create('Bob')];
  const key = (n) => ({ headers: { 'x-client-info': `supabase-js-web/2.50.0 tv/${n.toString(16).padStart(16, '0')}` } });
  assert.equal((await a.call('play_info')).once, true, 'the game asks for it');
  assert.equal(await request(a, '/rpc/guild_donate', key(1)), null);
  assert.equal(await request(a, '/rpc/guild_donate', key(1)), 'e_call_done');
  assert.equal(await request(a, '/rpc/guild_donate', key(2)), null);
  assert.equal(await request(b, '/rpc/guild_donate', key(1)), null, 'every account has its own');
  assert.equal(await request(a, '/rpc/guild_donate'), null, 'without a key nothing is remembered');
  // What was refused may be tried again: nothing of it is left, the key neither.
  assert.match(await request(a, '/rpc/guild_donate', { ...key(3), text: 'select 1 / 0' }), /division/);
  assert.equal(await request(a, '/rpc/guild_donate', key(3)), null);
  // The last twenty are kept.
  for (let i = 4; i <= 21; i++) assert.equal(await request(a, '/rpc/guild_donate', key(i)), null);
  assert.equal(await request(a, '/rpc/guild_donate', key(3)), 'e_call_done');
  assert.equal(await request(a, '/rpc/guild_donate', key(1)), null);
  assert.equal(await one('select cardinality(keys) from public.call_counts where user_id = $1', [a.userId]), 20);
  await tune('direct_per_min', 0);
  assert.equal(await request(a, '/rpc/guild_donate', key(1)), 'e_call_done', 'also when nothing is counted');
});

// ---------------------------------------------------------------- one's own work

const xpOf = async (p, prof) => Number((await one('select xp from public.character_proficiencies where character_id = $1 and prof_id = $2', [p.heroId, prof])) ?? 0);
const workOf = async (p, prof) => Number((await one('select own_work from public.character_proficiencies where character_id = $1 and prof_id = $2', [p.heroId, prof])) ?? 0);
const give = (p, id, qty) => sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, $2, $3)
  on conflict (character_id, resource_id) do update set qty = character_resources.qty + excluded.qty`, [p.heroId, id, qty]);
async function guild(...members) {
  const id = await one(`insert into public.guilds (name, tag) values ('Good Order', 'GOOD') returning id`);
  for (const [i, m] of members.entries()) await sql(`insert into public.guild_members (character_id, guild_id, rank) values ($1, $2, $3)`, [m.heroId, id, i ? 'member' : 'leader']);
  return id;
}
const mayFill = (p, node) => sql(`insert into public.character_charter_nodes (character_id, node_id, rank) values ($1, $2, 1)`, [p.heroId, node]);

test('an order of the guild teaches for the hero\'s own work, each piece once, and pays for all of it', async () => {
  const lead = await Player.create('Orderer'), miner = await Player.create('Miner');
  await guild(lead, miner);
  await sql('update public.characters set gold = 10000 where id = $1', [lead.heroId]);
  await mayFill(miner, 'mining_w0');
  await sql(`update public.character_proficiencies set own_work = 0, xp = 0 where character_id = $1`, [miner.heroId]);
  await sql(`insert into public.character_proficiencies (character_id, prof_id) values ($1, 'mining') on conflict do nothing`, [miner.heroId]);
  const fill = async (qty) => {
    await lead.call('order_post', { p_prof: 'mining', p_what: 'ore_1', p_qty: qty, p_gold: 100 });
    const o = await one(`select id from public.guild_orders where poster = $1 and status = 'open'`, [lead.heroId]), x = await xpOf(miner, 'mining'), g = (await miner.hero()).gold;
    await miner.call('order_fill', { p_id: o, p_qty: qty });
    assert.equal((await miner.hero()).gold, g + 100, 'the pay is the pay');
    return (await xpOf(miner, 'mining')) - x;
  };
  // Six pieces out of the mountain, ten from a friend.
  await sql(`select public.res_gain($1, 'ore_1', 6)`, [miner.heroId]);
  await give(miner, 'ore_1', 10);
  assert.equal(await workOf(miner, 'mining'), 6);
  const first = await fill(4);
  assert.ok(first >= 4, `${first} XP for four pieces of one's own`);
  assert.ok(await fill(4) < first, 'two of one\'s own are left');
  assert.equal(await fill(8), 0, 'the rest is somebody else\'s work');
  assert.equal(await workOf(miner, 'mining'), 0);
});

test('what a hero gathers, brews, cooks, forges and grows is own work', async () => {
  const p = await Player.create('Maker');
  await sql(`insert into public.character_proficiencies (character_id, prof_id, xp) select $1, id, public.prof_xp_for(60) from public.proficiencies on conflict (character_id, prof_id) do update set xp = excluded.xp, own_work = 0`, [p.heroId]);
  await sql(`update public.characters set level = 40, gold = 1000000 where id = $1`, [p.heroId]);
  const grows = async (prof, job, atLeast) => { const a = await workOf(p, prof); await job(); const b = await workOf(p, prof); assert.ok(b - a >= atLeast, `${prof}: ${a} and then ${b}`); };
  const make = async (kind, prof) => {
    const [r] = await sql(`select r.id, r.station, r.tier, r.prof from public.recipes r where r.out_kind = $1 and r.prof = $2 and r.tier = 1 order by r.id limit 1`, [kind, prof]);
    const spot = await one(`select id from public.city_spots where city = 'hearthmoor' and station = $1 limit 1`, [r.station]);
    await sql(`update public.characters set city_spot = coalesce($2, city_spot) where id = $1`, [p.heroId, spot]);
    await sql(`insert into public.character_resources (character_id, resource_id, qty) select $1, m.key, m.value::int * 5 from public.recipes r, jsonb_each_text(r.inputs) m where r.id = $2
      on conflict (character_id, resource_id) do update set qty = excluded.qty`, [p.heroId, r.id]);
    await sql(`select set_config('request.jwt.claim.sub', $1, true)`, [p.userId]);
    await sql('select public.craft_now($1, 2)', [r.id]);
  };
  await grows('smithing', () => make('item', 'smithing'), 10);
  await grows('alchemy', () => make('consumable', 'alchemy'), 10);
  await grows('mining', () => sql(`select public.res_gain($1, 'ore_2', 3)`, [p.heroId]), 6);
  // A trade, a parcel, the storehouse of the guild: goods, and no lesson.
  const x = await xpOf(p, 'alchemy'), w = await workOf(p, 'herbalism');
  await sql(`select public.res_add($1, 'herb_1', 50)`, [p.heroId]);
  assert.deepEqual([await xpOf(p, 'alchemy'), await workOf(p, 'herbalism')], [x, w]);
  await sql(`select public.res_gain($1, 'herb_1', 10)`, [p.heroId]);
  assert.ok(await xpOf(p, 'alchemy') > x, 'herbs from the meadow teach a little Alchemy');
  assert.equal(await workOf(p, 'herbalism') - w, 10);
});

test('herbs of a full bag teach on their way into the chest, too', async () => {
  const p = await Player.create('Grower');
  await p.moveTo('rimeholt');
  await sql(`update public.characters set city_spot = 'rimeholt_homes' where id = $1`, [p.heroId]);
  const home = Number(await one(`insert into public.homes (owner_id, city, size, paid) values ($1, 'rimeholt', 2, 3000) returning id`, [p.heroId]));
  await sql(`insert into public.home_rooms (home_id, kind, level) values ($1, 'garden', 1)`, [home]);
  await give(p, 'herb_1', 1);
  await p.call('home_plant', { p_plant: 'herb_1', p_beds: 1 });
  await sql(`update public.home_beds set ready_at = now() - interval '1 minute' where home_id = $1`, [home]);
  await give(p, 'wood_1', Number(await one('select public.res_cap($1)', [p.heroId])));
  await sql(`insert into public.character_proficiencies (character_id, prof_id) values ($1, 'alchemy'), ($1, 'herbalism') on conflict do nothing`, [p.heroId]);
  const x = await xpOf(p, 'alchemy'), w = await workOf(p, 'herbalism');
  const got = (await p.call('home_harvest')).total;
  assert.equal(Number(await one(`select qty from public.home_goods where home_id = $1 and resource_id = 'herb_1'`, [home])), got);
  assert.ok(await xpOf(p, 'alchemy') > x);
  assert.equal(await workOf(p, 'herbalism') - w, got);
});

// ---------------------------------------------------------------- houses, passwords, the copy of one's data

test('a house that stands behind a loan keeps its rooms until the loan is paid', async () => {
  const p = await Player.create('Debtor');
  await p.moveTo('rimeholt');
  await sql(`update public.characters set city_spot = 'rimeholt_homes', gold = 100000 where id = $1`, [p.heroId]);
  const home = Number(await one(`insert into public.homes (owner_id, city, size, paid) values ($1, 'rimeholt', 2, 20000) returning id`, [p.heroId]));
  await sql(`insert into public.home_rooms (home_id, kind, level, paid) values ($1, 'study', 1, 9000)`, [home]);
  await sql(`insert into public.bank_accounts (owner_id, loan, loan_backed, loan_at, loan_due) values ($1, 5000, true, now(), now() + interval '7 days')
    on conflict (owner_id) do update set loan = excluded.loan, loan_backed = true, loan_at = excluded.loan_at, loan_due = excluded.loan_due`, [p.heroId]);
  await fails(p.call('home_room_remove', { p_kind: 'study' }), 'e_bank_house');
  await sql('update public.bank_accounts set loan_backed = false where owner_id = $1', [p.heroId]);
  assert.ok(Number(await p.call('home_room_remove', { p_kind: 'study' })) > 0, 'a loan on the hero\'s own name leaves the house alone');
});

test('an entry in a journal looks at the lines of its own hero, however many others there are', async () => {
  const [a, b] = [await Player.create('Ana'), await Player.create('Bob')];
  await sql(`insert into public.adventure_log (character_id, kind, body) select $1, 'info', 'Day ' || i from generate_series(1, 5000) i`, [b.heroId]);
  await sql('analyze public.adventure_log');
  const all = () => one(`select seq_tup_read::int from pg_stat_xact_user_tables where relid = 'public.adventure_log'::regclass`);
  const before = await all();
  for (let i = 1; i <= 80; i++) await sql(`select public.write_log($1, 'info', $2)`, [a.heroId, `Line ${i}`]);
  assert.equal(await all() - before, 0, 'the whole table was read');
  const left = (await rows('select body from public.adventure_log where character_id = $1 order by id', [a.heroId])).map((r) => r.body);
  assert.ok(left.length >= 50 && left.length < 60 && left.at(-1) === 'Line 80', `${left.length} lines, the last one is ${left.at(-1)}`);
  assert.equal(await one('select count(*)::int from public.adventure_log where character_id = $1 and body like $2', [b.heroId, 'Day %']), 5000);
});

test('a guest leaves one line in the journal of the house, however often they write', async () => {
  const o = await Player.create('Hostess'), guests = [await Player.create('Poet'), await Player.create('Poetess')];
  for (const p of [o, ...guests]) { await p.moveTo('rimeholt'); await sql(`update public.characters set city_spot = 'rimeholt_homes' where id = $1`, [p.heroId]); }
  const home = Number(await one(`insert into public.homes (owner_id, city, size, paid, door) values ($1, 'rimeholt', 1, 3000, 'all') returning id`, [o.heroId]));
  const sign = async (g, p_body) => { await sql('update public.characters set last_chat_at = null where id = $1', [g.heroId]); await g.call('home_sign', { p_home: home, p_body }); };
  const told = async () => (await rows(`select body from public.adventure_log where character_id = $1 and body like '%guest book%' order by id`, [o.heroId])).map((r) => r.body.split(' ')[0]);
  await sign(guests[1], 'What a view');
  await sign(guests[0], 'A fine chimney');
  await guests[0].call('home_unsign', { p_id: await one(`select id from public.home_book where home_id = $1 and author = 'Poet'`, [home]) });
  await sign(guests[0], 'A very fine chimney');
  await sign(guests[1], 'What a view it is');
  assert.deepEqual(await told(), ['Poetess', 'Poet']);
  assert.equal(await one('select count(*)::int from public.home_book where home_id = $1', [home]), 2, 'the book itself has the newest words of both');
});

test('a new password from the administration ends the logins made with the old one', async () => {
  const [boss, p, other] = [await Player.create('Boss'), await Player.create('Lost'), await Player.create('Other')];
  await sql('insert into public.admins (user_id) values ($1)', [boss.userId]);
  await sql(`update auth.users set email = id || '@example.com', encrypted_password = 'x' where id = any($1)`, [[boss.userId, p.userId, other.userId]]);
  // The login service, which does not run beside the tests, brings this table with it.
  await sql('create table if not exists auth.sessions (id uuid primary key, user_id uuid not null)');
  const left = async () => {
    const r = await rows(`select user_id::text u from auth.sessions union all select user_id::text from auth.refresh_tokens`);
    return [p, other, boss].map((x) => r.filter((y) => y.u === x.userId).length);
  };
  for (const x of [p, other, boss]) {
    await sql('insert into auth.sessions (id, user_id) values (gen_random_uuid(), $1)', [x.userId]);
    await sql('insert into auth.refresh_tokens (user_id, token) values ($1, gen_random_uuid()::text)', [x.userId]);
  }
  await boss.call('admin_set_password', { p_char: p.heroId, p_password: 'a brand new one' });
  assert.deepEqual(await left(), [0, 2, 2]);
});
