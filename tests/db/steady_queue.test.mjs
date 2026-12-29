// v0.39.6: what arrives at the same moment counts once. These tests need two connections at a time, so their heroes are really
// saved; everything they made is deleted at the end (the rest of tests/db runs in transactions that are rolled back).
import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import pg from 'pg';
import './clock.mjs';

const open = new Set();
const conn = async () => {
  const c = new pg.Client({ connectionString: process.env.TEST_DB_URL });
  c.on('error', () => {}); c.on('end', () => open.delete(c));
  await c.connect();
  open.add(c);
  return c;
};
let root;
const users = [];
const q = async (t, p = []) => (await root.query(t, p)).rows;
const one = async (t, p = []) => Object.values((await q(t, p))[0] ?? {})[0];
const CHEST = 'shop_heavy_chest_18';

before(async () => { root = await conn(); });
after(async () => {
  // A test that failed halfway may have left requests open.
  for (const c of open) if (c !== root) await c.end();
  // Heroes, bags, letters, listings and trades go with their account.
  await q(`delete from public.guilds where id in (select g.guild_id from public.guild_members g join public.characters c on c.id = g.character_id where c.user_id = any($1))`, [users]);
  await q(`delete from public.auction_listings where seller_id in (select id from public.characters where user_id = any($1))`, [users]);
  await q(`delete from auth.users where id = any($1)`, [users]);
  await q(`delete from public.farewells where user_id = any($1)`, [users]);
  assert.equal(Number(await one(`select count(*) from public.characters where user_id = any($1)`, [users])), 0);
  await root.end();
});

async function hero(name, { gold = 100000, lvl = 40 } = {}) {
  const uid = await one('insert into auth.users (id) values (gen_random_uuid()) returning id');
  users.push(uid);
  const h = { uid, name: name + Math.random().toString(36).replace(/[^a-z]/g, '').slice(0, 7) };
  const r = await call(h, 'create_character', { p_name: h.name, p_class: null });
  assert.ok(r.ok, r.error);
  h.id = r.value;
  await q(`update public.characters set level = $2, gold = $3, class = 'warden', action = null, action_ends_at = null where id = $1`, [h.id, lvl, gold]);
  await at(h, 'gate');
  return h;
}
/** Begins a request as this player and leaves it open. */
async function begin(c, h, { hook = null } = {}) {
  await c.query('begin');
  await c.query('set local role authenticated');
  await c.query(`select set_config('request.jwt.claims', $1, true), set_config('request.jwt.claim.sub', $2, true), set_config('request.path', $3, true)`,
    [JSON.stringify({ sub: h.uid, role: 'authenticated' }), h.uid, hook ?? '']);
  if (hook) await c.query('select public.before_request()');
}
async function run(c, h, fn, args) {
  try {
    await begin(c, h);
    const k = Object.keys(args);
    const r = await c.query(`select public.${fn}(${k.map((n, i) => `${n} => $${i + 1}`).join(', ')}) as r`, k.map((x) => args[x]));
    return { ok: true, value: r.rows[0]?.r };
  } catch (e) { return { ok: false, error: e.message, code: e.code }; }
}
async function call(h, fn, args = {}) {
  const c = await conn();
  const r = await run(c, h, fn, args);
  await c.query(r.ok ? 'commit' : 'rollback');
  await c.end();
  return r;
}
/** The first request has done its work but is not finished when the second one arrives. Returns both answers. No queue: the functions stand alone. */
async function together([h1, f1, a1], [h2, f2, a2]) {
  const A = await conn(), B = await conn();
  const a = await run(A, h1, f1, a1);
  const second = run(B, h2, f2, a2);
  await new Promise((r) => setTimeout(r, 120));
  await A.query(a.ok ? 'commit' : 'rollback');
  const b = await second;
  await B.query(b.ok ? 'commit' : 'rollback').catch((e) => { b.ok = false; b.error = e.message; });
  await A.end(); await B.end();
  assert.ok(a.ok, `the first call: ${a.error}`);
  // A refusal in the game's own words, never a bare database error.
  if (!b.ok) assert.equal(b.code, 'P0001', b.error);
  return { a, b };
}
const at = async (h, kind, city = 'hearthmoor') => {
  await q(`update public.characters set location = $2 where id = $1`, [h.id, city]);   // a new city starts at its gate
  await q(`update public.characters set location = $3, city_spot = (select id from public.city_spots where kind = $2 and city = $3 order by id limit 1),
    action = null, walk_to = null where id = $1`, [h.id, kind, city]);
};
const item = (h, id = CHEST) => one(`insert into public.inventory (character_id, item_id, rarity) values ($1, $2, 'rare') returning id`, [h.id, id]);
const gold = async (h) => Number(await one('select gold from public.characters where id = $1', [h.id]));
/** Every place where this piece lies. */
const places = async (i) => (await q(`select 'bag' at from public.inventory where id = $1
    union all select 'vault' from public.bank_items where id = $1
    union all select 'ground' from public.ground_items where id = $1
    union all select 'auction' from public.auction_listings where status = 'open' and (item ->> 'id')::bigint = $1
    union all select 'parcel' from public.mail m, jsonb_array_elements(m.items) e where m.collected_at is null and (e ->> 'id')::bigint = $1`, [i])).map((r) => r.at);

test('a piece leaves the bag once, whichever two ways it is sent', async () => {
  const a = await hero('Ana'), b = await hero('Bob');
  const parcel = (i) => ({ p_to: b.name, p_subject: 'x', p_body: '', p_post: 'hearthmoor', p_items: [i] });
  await q(`insert into public.bank_accounts (owner_id, vault) values ($1, 5) on conflict (owner_id) do update set vault = 5`, [a.id]);
  // [where the hero stands, the ways out that work there]; the vault is at Ashcross.
  const ways = {
    junk: [['sell_item', (i) => ({ p_inventory_id: i })], ['sell_items', (i) => ({ p_ids: [i] })], ['junk_sell_bulk', (i) => ({ p_items: [i] })], ['mail_send', parcel], ['drop_item', (i) => ({ p_inv: i })]],
    auction: [['auction_list', (i) => ({ p_inventory_id: i, p_price: 10 })], ['mail_send', parcel], ['drop_item', (i) => ({ p_inv: i })]],
    smith: [['dismantle_items', (i) => ({ p_ids: [i] })], ['disenchant', (i) => ({ p_inv: i })], ['mail_send', parcel]],
    bank: [['bank_store', (i) => ({ p_items: [i] })], ['mail_send', parcel]],
  };
  for (const [spot, fns] of Object.entries(ways)) {
    await at(a, spot, spot === 'bank' ? 'ashcross' : 'hearthmoor');
    const alone = {};
    for (const [f1, a1] of fns) {
      for (const [f2, a2] of fns) {
        const i = await item(a);
        if (f1 === 'disenchant' || f2 === 'disenchant') await q(`update public.inventory set enchanted = true, ench = '{"str": 2}', bonus = '{"str": 2}' where id = $1`, [i]);
        const g0 = await gold(a);
        const { b: second } = await together([a, f1, a1(i)], [a, f2, a2(i)]);
        const text = `${f1} and ${f2}`;
        assert.ok((await places(i)).length <= 1, `${text}: ${await places(i)}`);
        if (f2 !== 'sell_items' && f2 !== 'junk_sell_bulk') assert.equal(second.ok, false, `${text}: the second one is refused`);
        const paid = (await gold(a)) - g0;
        alone[f1] ??= paid;
        assert.equal(paid, alone[f1], `${text}: paid once`);
      }
    }
  }
});

test('the owner cannot use a piece while a trade closes on it, and the trade does not close on a piece that is gone', async () => {
  const a = await hero('Ana'), b = await hero('Bob');
  const open = async (i) => {
    await q(`update public.trades set status = 'cancelled' where status = 'open' and a = $1`, [a.id]);
    const t = (await call(a, 'trade_open', { p_char: b.id })).value.id;
    await call(b, 'trade_answer', { p_trade: t, p_yes: true });
    await call(a, 'trade_set', { p_trade: t, p_items: [i], p_gold: 0 });
    const s = (await call(b, 'trade_set', { p_trade: t, p_items: [], p_gold: 500 })).value.stamp;
    assert.ok((await call(a, 'trade_accept', { p_trade: t, p_seen: s })).ok);
    return { p_trade: t, p_seen: s };
  };
  const owner = async (i) => one('select character_id from public.inventory where id = $1', [i]);
  for (const [fn, args] of [['drop_item', (i) => ({ p_inv: i })], ['mail_send', (i) => ({ p_to: b.name, p_subject: 'x', p_body: '', p_post: 'hearthmoor', p_items: [i] })], ['equip_item', (i) => ({ p_inventory_id: i })]]) {
    let i = await item(a, 'shop_light_chest_1');
    let g = [await gold(a), await gold(b)];
    let r = await together([b, 'trade_accept', await open(i)], [a, fn, args(i)]);
    assert.equal(r.a.value.status, 'done');
    assert.equal(r.b.ok, false, fn);
    assert.equal(await owner(i), b.id);
    assert.deepEqual([(await gold(a)) - g[0], (await gold(b)) - g[1]], [500, -500]);
    i = await item(a, 'shop_light_chest_1');
    g = await gold(b);
    r = await together([a, fn, args(i)], [b, 'trade_accept', await open(i)]);
    assert.ok(!r.b.ok || r.b.value.refused, `${fn} first: the trade does not close`);
    assert.equal(await gold(b), g);
    assert.notEqual(await owner(i), b.id);
  }
});

test('points are spent once', async () => {
  const a = await hero('Ana');
  await q('update public.characters set stat_points = 10 where id = $1', [a.id]);
  const s0 = await one('select str from public.characters where id = $1', [a.id]);
  const r = await together([a, 'allocate_stat', { p_stat: 'str', p_amount: 10 }], [a, 'allocate_stat', { p_stat: 'str', p_amount: 10 }]);
  assert.equal(r.b.ok, false);
  assert.deepEqual((await q('select str - $2::int as more, stat_points from public.characters where id = $1', [a.id, s0]))[0], { more: 10, stat_points: 0 });

  const [start] = await q(`select id, links from public.perks where class = 'web' and kind = 'start' and id = (select public.web_start_of(c) from public.characters c where c.id = $1)`, [a.id]);
  const near = (await q(`select id from public.perks where class = 'web' and (id = any($1) or $2 = any(links)) and req_start is null and coalesce(kind, '') <> 'start' order by id limit 2`, [start.links ?? [], start.id])).map((x) => x.id);
  assert.equal(near.length, 2);
  await q('update public.characters set level = 1, bonus_perk_points = 1 - public.perk_points_total(1) where id = $1', [a.id]);
  const p = await together([a, 'learn_perk', { p_perk: near[0] }], [a, 'learn_perk', { p_perk: near[1] }]);
  assert.equal(p.b.ok, false, 'one point, one node');
  assert.equal(Number(await one('select count(*) from public.character_perks where character_id = $1', [a.id])), 1);
});

test('three runes make one', async () => {
  const a = await hero('Ana');
  await at(a, 'smith');
  await q(`insert into public.character_resources (character_id, resource_id, qty) select $1, id, 500 from public.resources where kind in ('essence', 'cutgem')`, [a.id]);
  await q(`insert into public.character_proficiencies (character_id, prof_id, xp) values ($1, 'runecrafting', 100000000)`, [a.id]);
  const kind = await one('select id from public.rune_kinds order by id limit 1');
  const ids = [];
  for (let k = 0; k < 3; k++) ids.push(await one('insert into public.character_runes (character_id, kind) values ($1, $2) returning id', [a.id, kind]));
  const r = await together([a, 'rune_combine', { p_rune: ids[0] }], [a, 'rune_combine', { p_rune: ids[1] }]);
  assert.equal(r.b.ok, false);
  assert.deepEqual(await q('select rank, count(*)::int n from public.character_runes where character_id = $1 group by 1', [a.id]), [{ rank: 2, n: 1 }]);
});

test('time away is paid once', async () => {
  const [m] = await q('select id, zone_id from public.monsters where level <= 5 order by level, id limit 1');
  const away = async (name) => {
    const a = await hero(name);
    await q(`update public.characters set str = 500, vit = 500, location = $2, city_spot = null, discovered = array_append(discovered, $2) where id = $1`, [a.id, m.zone_id]);
    await q(`insert into public.monster_records (character_id, monster_id, kills) values ($1, $2, 100) on conflict do nothing`, [a.id, m.id]);
    const g = await call(a, 'start_auto', { p_monster: m.id });
    assert.ok(g.ok, g.error);
    await q(`update public.characters set action_ends_at = now() - interval '10 minutes', hp = (select max_hp from public.char_stats($1)) where id = $1`, [a.id]);
    return { ...a, k0: await one('select kills from public.characters where id = $1', [a.id]) };
  };
  const wins = async (a) => (await one('select kills from public.characters where id = $1', [a.id])) - a.k0;
  // one request works for a second or two; on a busy machine the rest comes with the next ones
  const home = async (a) => { for (let i = 0; i < 40 && (await call(a, 'sync')).value?.catching_up; i++); };
  const once = await away('Cid');
  await home(once);
  const n = await wins(once);
  assert.ok(n > 10, `ten minutes of fights: ${n}`);
  const a = await away('Ana');
  await together([a, 'sync', {}], [a, 'sync', {}]);
  await home(a);
  assert.ok((await wins(a)) < n * 1.5, `${await wins(a)} wins, ${n} for a hero who came back once`);
});

test('two heroes who buy from each other at the same moment both get their goods', async () => {
  const a = await hero('Ana'), b = await hero('Bob');
  await at(a, 'auction'); await at(b, 'auction');
  const [i, j] = [await item(a), await item(b)];
  const la = (await call(a, 'auction_list', { p_inventory_id: i, p_price: 10 })).value;
  const lb = (await call(b, 'auction_list', { p_inventory_id: j, p_price: 10 })).value;
  const r = await together([a, 'auction_buy', { p_listing: lb }], [b, 'auction_buy', { p_listing: la }]);
  assert.equal(r.b.ok, true, r.b.error);
  assert.deepEqual((await q('select id, character_id from public.inventory where id = any($1) order by id', [[i, j]])).map((x) => x.character_id), [b.id, a.id]);
});

// ---------------------------------------------------------------- the queue

test('requests of one account run one after another; other accounts, questions and tables do not wait', async () => {
  const a = await hero('Ana'), b = await hero('Bob');
  const first = await conn();
  await begin(first, a, { hook: '/rpc/sell_item' });
  /** Does a request to this path get past the hook within a moment? */
  const passes = async (h, path) => {
    const c = await conn();
    await c.query(`set statement_timeout = '700ms'`);
    try { await begin(c, h, { hook: path }); return true; } catch (e) { assert.equal(e.code, '57014', e.message); return false; } finally { await c.query('rollback'); await c.end(); }
  };
  const got = {};
  for (const p of ['/rpc/sell_item', '/rpc/sync', '/rpc/no_such_function', '/characters', '/rpc/play', '/rpc/get_town', '/rpc/trade_state', '/rpc/lab_state', '/rpc/admin_players', '/zones']) got[p] = await passes(a, p);
  assert.deepEqual(got, { '/rpc/sell_item': false, '/rpc/sync': false, '/rpc/no_such_function': false, '/characters': true, '/rpc/play': true, '/rpc/get_town': true, '/rpc/trade_state': true, '/rpc/lab_state': true, '/rpc/admin_players': true, '/zones': true });
  assert.equal(await passes(b, '/rpc/sell_item'), true, 'another account');
  assert.equal(await passes({ uid: '' }, '/rpc/sell_item'), true, 'nobody signed in');

  // play() looks at what it carries.
  const play = async (calls, extra = {}) => {
    const c = await conn();
    await c.query(`set statement_timeout = '1500ms'`);
    const r = await run(c, a, 'play', { p: { i: 'steady', t: Date.now(), c: calls, ...extra } });
    await c.query('rollback'); await c.end();
    return r;
  };
  assert.equal((await play([{ f: 'get_town' }])).ok, true, 'a batch of questions');
  assert.equal((await play([{ f: 'sync' }])).code, '57014', 'sync waits');
  assert.equal((await play([{ f: 'allocate_stat', a: { p_stat: 'str', p_amount: 1 } }], { k: 'steady1', n: 1 })).code, '57014', 'an action waits');
  await first.query('commit');
  await first.end();
  assert.equal(await passes(a, '/rpc/sell_item'), true, 'the queue moves on');
});

test('a request that waits too long, or finds the queue full, gets the game\'s own answer', async () => {
  const a = await hero('Ana');
  const cs = [];
  for (let i = 0; i < 6; i++) cs.push(await conn());
  await begin(cs[0], a, { hook: '/rpc/sell_item' });
  const t0 = Date.now();
  const waiting = cs.slice(1, 5).map((c) => begin(c, a, { hook: '/rpc/sell_item' }).then(() => null, (e) => ({ code: e.code, k: JSON.parse(e.detail).k, ms: Date.now() - t0 })));
  await new Promise((r) => setTimeout(r, 200));
  const t1 = Date.now();
  await assert.rejects(begin(cs[5], a, { hook: '/rpc/sell_item' }), (e) => JSON.parse(e.detail).k === 'e_play_busy');
  assert.ok(Date.now() - t1 < 1000, 'a full queue says so at once');
  for (const w of await Promise.all(waiting)) {
    assert.equal(w.k, 'e_play_busy');
    assert.equal(w.code, 'P0001');
    assert.ok(w.ms > 4500 && w.ms < 7000, `${w.ms} ms`);
  }
  for (const c of cs) { await c.query('rollback'); await c.end(); }
});

test('questions wait for no action, and an account has four seats for them', async () => {
  const a = await hero('Ana'), b = await hero('Bob');
  const first = await conn();
  // An action that is not finished yet, inside a batch: it holds the queue, the hero and the account's row.
  const act = await run(first, a, 'play', { p: { i: 'act', t: Date.now(), k: 'steady-act-1', n: 1, c: [{ f: 'lock_item', a: { p_inv: 0 } }, { f: 'sync' }] } });
  assert.ok(act.ok, act.error);
  await first.query('update public.characters set gold = gold where id = $1', [a.id]).catch(() => first.query('rollback'));
  const ask = (h, calls) => ['play', { p: { i: 'look', t: Date.now(), c: calls } }, h];
  const seats = [], t0 = Date.now();
  for (let i = 0; i < 5; i++) seats.push(await conn());
  const got = [];
  for (const c of seats) { const [fn, args, h] = ask(a, [{ f: 'mail_count' }, { f: 'nearby' }, { f: 'pulse' }]); got.push(await run(c, h, fn, args)); }
  assert.ok(Date.now() - t0 < 1500, `${Date.now() - t0} ms`);
  assert.deepEqual(got.map((r) => r.ok), [true, true, true, true, false]);
  assert.match(got[4].error, /still running/);
  assert.equal(got[0].value.r[0].d, 0);
  assert.equal((await call(b, 'play', { p: { i: 'look', t: Date.now(), c: [{ f: 'mail_count' }] } })).ok, true, 'another account has its own');
  for (const c of [first, ...seats]) { await c.query('rollback'); await c.end(); }
  assert.equal((await call(a, ...ask(a, [{ f: 'mail_count' }]).slice(0, 2))).ok, true, 'the seats are free again');
});

test('a question that needs a row an action holds comes back as not run', async () => {
  const a = await hero('Ana');
  await q(`update public.characters set action = 'walk', walk_to = 'hm_gate', action_ends_at = now() - interval '1 second' where id = $1`, [a.id]);
  const first = await conn();
  await first.query('begin');
  await first.query('select 1 from public.characters where id = $1 for update', [a.id]);
  const r = await call(a, 'play', { p: { i: 'look', t: Date.now(), c: [{ f: 'mail_count' }, { f: 'get_town' }] } });
  assert.ok(r.ok, r.error);
  assert.deepEqual([r.value.r[0].d, r.value.r[1]], [0, { s: 2 }]);
  await first.query('rollback'); await first.end();
  const n = await call(a, 'play', { p: { i: 'look', t: Date.now(), c: [{ f: 'get_town' }] } });
  assert.ok(n.value.r[0].d, JSON.stringify(n.value));
});

// ---- v0.40.2: somebody deletes the account while others deal with that hero ----
const total = async (hs) => Number(await one(`select (select coalesce(sum(gold), 0) from public.characters where id = any($1)) + (select coalesce(sum(gold), 0) from public.mail where to_id = any($1) and collected_at is null)`, [hs.map((h) => h.id)]));
const there = async (h) => Number(await one('select count(*) from public.characters where id = $1', [h.id]));
const bye = (h) => [h, 'delete_my_account', { p_name: h.name }];

test('a lot is sold or goes with its seller, never both', async () => {
  for (const first of ['buyer', 'leaver']) {
    const a = await hero('Sell'), b = await hero('Buy');
    await at(b, 'auction');
    const i = await item(a);
    const lot = await one(`insert into public.auction_listings (seller_id, seller_name, item, item_id, name, slot, rarity, min_level, price, status, expires_at)
      select $1::uuid, $2, to_jsonb(v), v.item_id, 'x', 'chest', 'rare', 1, 500, 'open', now() + interval '1 day' from public.inventory v where v.id = $3 returning id`, [a.id, a.name, i]);
    await q('delete from public.inventory where id = $1', [i]);
    const buy = [b, 'auction_buy', { p_listing: lot }];
    const r = await together(...(first === 'buyer' ? [buy, bye(a)] : [bye(a), buy]));
    assert.equal(await there(a), 0);
    const got = await places(i), g = await gold(b);
    if (first === 'buyer') { assert.deepEqual(got, ['bag']); assert.equal(g, 99500); }
    else { assert.equal(r.b.ok, false); assert.deepEqual(got, []); assert.equal(g, 100000); }
  }
});

test('a parcel on its way to a hero who leaves comes back, or is never sent', async () => {
  const a = await hero('Addr'), b = await hero('Send');
  await at(b, 'junk');
  const i = await item(b);
  await together([b, 'mail_send', { p_to: a.name, p_subject: 'x', p_body: '', p_post: 'hearthmoor', p_items: [i], p_gold: 700 }], bye(a));
  assert.deepEqual(await places(i), ['parcel']);
  assert.equal(await one('select to_id from public.mail where to_id = $1', [b.id]), b.id);
  const c = await hero('Addr'), j = await item(b), before = await total([b]);
  // (this one is refused by the database itself: the reader is gone at the last moment)
  const A = await conn(), B = await conn();
  const x = await run(A, ...bye(c)), late = run(B, b, 'mail_send', { p_to: c.name, p_subject: 'x', p_body: '', p_post: 'hearthmoor', p_items: [j], p_gold: 700 });
  await new Promise((r) => setTimeout(r, 120));
  await A.query('commit');
  assert.ok(x.ok, x.error);
  const y = await late;
  await B.query(y.ok ? 'commit' : 'rollback');
  await A.end(); await B.end();
  assert.equal(y.ok, false);
  assert.deepEqual(await places(j), ['bag']);
  assert.equal(await total([b]), before);
});

test('the leader and the next in rank leave together: the guild has one leader', async () => {
  const [a, b, c] = [await hero('Lead'), await hero('Offi'), await hero('Memb')];
  const tag = Math.random().toString(36).replace(/[^a-z]/g, '').slice(0, 4).toUpperCase().padEnd(4, 'X');
  const g = await one(`insert into public.guilds (name, tag) values ($1, $2) returning id`, [`Leaving ${tag}`, tag]);
  for (const [h, r] of [[a, 'leader'], [b, 'officer'], [c, 'member']]) await q('insert into public.guild_members (character_id, guild_id, rank) values ($1, $2, $3)', [h.id, g, r]);
  const r = await together(bye(a), bye(b));
  if (!r.b.ok) assert.ok((await call(...bye(b))).ok, 'asked again, it works');
  assert.deepEqual(await q('select character_id, rank from public.guild_members where guild_id = $1', [g]), [{ character_id: c.id, rank: 'leader' }]);
  await q('delete from public.guilds where id = $1', [g]);
});

test('pressed twice, the account goes once', async () => {
  const a = await hero('Twice');
  const { b } = await together(bye(a), bye(a));
  assert.equal(b.ok, false);
  assert.equal(await there(a), 0);
});
