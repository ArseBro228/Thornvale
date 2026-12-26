// v0.31.1: play() carries an ordered list of calls in one request. These tests cover order, retries, partial
// failures, limits, what may not travel in a batch, and that a batch can do nothing a single call could not.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, GameError, sql, db } from './helpers.mjs';

useDb();

let keyN = 0;
const newKey = () => `test-key-${String(++keyN).padStart(6, '0')}`;
/** Sends a batch as the player. `c` is the list of calls; the rest of the envelope has working defaults. */
const play = (p, c, over = {}) => p.call('play', { p: JSON.stringify({ k: newKey(), i: 'tab-1', t: Date.now(), c, ...over }) });
const code = (e) => { assert.ok(e instanceof GameError, String(e)); return JSON.parse(e.details ?? '{}').k; };
const errCode = (entry) => JSON.parse(entry.e[1] ?? '{}').k;
async function hero(name, points = 10) {
  const p = await Player.create(name);
  await sql('update public.characters set stat_points = $2 where id = $1', [p.heroId, points]);
  return p;
}
const stat = async (p) => { const h = await p.hero(); return { str: h.str, points: h.stat_points }; };

test('a batch runs its calls in order and answers each one', async () => {
  const p = await hero('Batcha');
  const before = await stat(p);
  const r = await play(p, [
    { f: 'allocate_stat', a: { p_stat: 'str', p_amount: 2 }, g: 'a' },
    { f: 'sync', g: 'a' },
    { f: 'get_skill_points' },
    { f: 'allocate_stat', a: { p_stat: 'str', p_amount: 1 } },
    { f: 'get_my_state' },
  ]);
  assert.equal(r.v, 1);
  assert.equal(r.dup, false);
  assert.equal(r.r.length, 5);
  // the sync after the first action already sees it, the state after the second sees both
  assert.equal(r.r[1].d.character.str, before.str + 2);
  assert.equal(r.r[1].d.character.stat_points, before.points - 2);
  assert.equal(r.r[4].d.character.str, before.str + 3);
  assert.deepEqual(await stat(p), { str: before.str + 3, points: before.points - 3 });
  assert.match(r.hs, /^[0-9a-f]{32}$/);
  assert.ok(Math.abs(r.t - Date.now()) < 60000);
});

test('a batch answers exactly what the single calls answer', async () => {
  const p = await hero('Samey');
  const r = await play(p, [{ f: 'get_skill_points' }, { f: 'nearby' }, { f: 'mail_count' }, { f: 'party_state' }, { f: 'get_town' }]);
  assert.deepEqual(r.r[0].d, await p.call('get_skill_points'));
  assert.deepEqual(r.r[1].d, await p.call('nearby'));
  assert.deepEqual(r.r[2].d, await p.call('mail_count'));
  assert.deepEqual(r.r[3].d, await p.call('party_state'));
  assert.deepEqual(r.r[4].d, await p.call('get_town'));
});

test('sending the same batch again never runs its actions twice', async () => {
  const p = await hero('Retry');
  const before = await stat(p);
  const body = { k: newKey(), n: 1, c: [{ f: 'allocate_stat', a: { p_stat: 'str', p_amount: 1 }, g: 'a' }, { f: 'sync', g: 'a' }] };
  const first = await play(p, body.c, body);
  assert.equal(first.dup, false);
  for (let i = 0; i < 3; i++) {
    const again = await play(p, body.c, body);
    assert.equal(again.dup, true);
    assert.deepEqual(again.r[0], first.r[0]);              // the stored answer of the action
    assert.equal(again.r[1].d.character.str, before.str + 1); // the read is fresh, and shows one spend only
    assert.ok(again.rev > first.rev);
  }
  assert.deepEqual(await stat(p), { str: before.str + 1, points: before.points - 1 });
  // an action that failed is not tried again either: the retry gets the same refusal
  const bad = { k: newKey(), n: 2, c: [{ f: 'allocate_stat', a: { p_stat: 'nope', p_amount: 1 } }] };
  const f1 = await play(p, bad.c, bad);
  const f2 = await play(p, bad.c, bad);
  assert.ok(f1.r[0].e);
  assert.deepEqual(f2.r[0], f1.r[0]);
  assert.equal(f2.dup, true);
});

test('a key cannot be used again for something else, and a batch with actions needs a key', async () => {
  const p = await hero('Keyed');
  const k = newKey();
  await play(p, [{ f: 'allocate_stat', a: { p_stat: 'str', p_amount: 1 } }], { k });
  await assert.rejects(play(p, [{ f: 'allocate_stat', a: { p_stat: 'agi', p_amount: 5 } }], { k }), (e) => code(e) === 'e_play_key_reuse');
  await assert.rejects(play(p, [{ f: 'allocate_stat', a: { p_stat: 'str', p_amount: 1 } }], { k: null }), (e) => code(e) === 'e_play_key');
  await assert.rejects(play(p, [{ f: 'allocate_stat', a: { p_stat: 'str', p_amount: 1 } }], { k: 'short' }), (e) => code(e) === 'e_play_key');
  // reads need none
  const r = await play(p, [{ f: 'mail_count' }], { k: null, t: null });
  assert.equal(r.r[0].d, 0);
  // another account may use the same key: keys are per account
  const q = await hero('KeyedTwo');
  const other = await play(q, [{ f: 'allocate_stat', a: { p_stat: 'str', p_amount: 1 } }], { k });
  assert.equal(other.dup, false);
});

test('a failing call undoes only itself; the calls chained to it are skipped, the others run', async () => {
  const p = await hero('Partial');
  const before = await stat(p);
  const r = await play(p, [
    { f: 'allocate_stat', a: { p_stat: 'str', p_amount: 1 } },
    { f: 'start_fight', a: { p_monster: 'no_such_monster' }, g: 'x' },
    { f: 'sync', g: 'x' },
    { f: 'allocate_stat', a: { p_stat: 'str', p_amount: 99 }, g: 'y' },
    { f: 'get_skill_points', g: 'y' },
    { f: 'allocate_stat', a: { p_stat: 'str', p_amount: 1 } },
    { f: 'get_my_state' },
  ]);
  assert.deepEqual(Object.keys(r.r[0]), ['d']);
  assert.equal(r.r[1].e.length, 4);                 // [message, details, hint, code], as the Data API reports errors
  assert.equal(typeof r.r[1].e[0], 'string');
  assert.ok(errCode(r.r[1]));
  assert.equal(r.r[1].e[3], 'P0001');
  assert.deepEqual(r.r[2], { s: 1 });
  assert.ok(r.r[3].e);
  assert.deepEqual(r.r[4], { s: 1 });
  assert.equal(r.r[6].d.character.str, before.str + 2);
  assert.deepEqual(await stat(p), { str: before.str + 2, points: before.points - 2 });
});

test('a call that fails half-way leaves nothing behind', async () => {
  const p = await hero('Halfway');
  // a test-only action that writes and then fails
  await sql(`create function public.zz_half() returns void language plpgsql security definer set search_path = public as $$
             begin
               update public.characters set gold = gold + 777 where user_id = auth.uid();
               raise exception 'half' using detail = public.err_ev('e_play_bad', '[]'::jsonb);
             end $$`);
  await sql(`grant execute on function public.zz_half() to authenticated`);
  await sql(`insert into public.play_rules values ('zz_half', 'act')`);
  const gold = (await p.hero()).gold;
  const r = await play(p, [{ f: 'allocate_stat', a: { p_stat: 'str', p_amount: 1 } }, { f: 'zz_half' }, { f: 'get_my_state' }]);
  assert.equal(r.r[1].e[0], 'half');
  assert.equal(String(r.r[2].d.character.gold), String(gold));
  assert.equal(String((await p.hero()).gold), String(gold));
});

test('fights, PvP, trades, auctions, guilds, sieges, parties and chat cannot travel in a batch', async () => {
  const p = await hero('Direct');
  const mustBeDirect = ['fight_action', 'pvp_challenge', 'pvp_attack', 'pvp_act', 'pvp_accept', 'trade_open', 'trade_offer',
    'trade_confirm', 'auction_buy', 'auction_list', 'guild_create', 'guild_join', 'guild_deposit', 'siege_declare',
    'siege_join', 'party_invite', 'party_accept', 'party_start_fight', 'party_action', 'attack_boss', 'pick_up',
    'chat_send', 'mail_send', 'admin_give_gold', 'roll_item', 'write_log', 'play', 'play_begin', 'no_such_function'];
  for (let at = 0; at < mustBeDirect.length; at += 20) {
    const part = mustBeDirect.slice(at, at + 20);
    const r = await play(p, part.map((f) => ({ f })), { k: null });
    assert.equal(r.r.length, part.length);
    r.r.forEach((x, i) => assert.equal(errCode(x), 'e_play_direct', part[i]));
  }

  // and the list itself holds no action from those families
  const acts = (await sql(`select fn from public.play_rules where kind = 'act'`)).map((x) => x.fn);
  const shared = acts.filter((f) => /^(fight_|pvp_|trade_|auction_|guild_|siege_|party_|chat_send|say|admin_|boss_|attack_boss|settlement_|engine_|tr_|pick_up|duel_|rob)/.test(f));
  assert.deepEqual(shared, []);
  const reads = (await sql(`select fn from public.play_rules where kind = 'read'`)).map((x) => x.fn);
  assert.deepEqual(reads.filter((f) => /^(admin_|tr_)/.test(f)), []);
});

test('every listed call exists, and players could already call it directly', async () => {
  const rows = await sql(
    `select r.fn, r.kind,
            (select count(*) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = r.fn)::int as n,
            (select bool_and(has_function_privilege('authenticated', p.oid, 'execute'))
               from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = r.fn) as ok
       from public.play_rules r order by 1`);
  assert.ok(rows.length > 150, `${rows.length} rules`);
  assert.deepEqual(rows.filter((r) => r.n === 0).map((r) => r.fn), [], 'listed but missing');
  assert.deepEqual(rows.filter((r) => !r.ok).map((r) => r.fn), [], 'listed but not open to players');
});

test('a batch has the rights of the player, never more', async () => {
  const [f] = await sql(`select prosecdef from pg_proc where oid = 'public.play(jsonb)'::regprocedure`);
  assert.equal(f.prosecdef, false, 'play() must not be SECURITY DEFINER');
  // even if someone listed an internal function by mistake, the database still refuses it
  const p = await hero('Sneak');
  await sql(`insert into public.play_rules values ('res_add', 'act'), ('rng_key', 'read')`);
  const [sig] = await sql(`select p.proargnames as names from pg_proc p where p.proname = 'res_add' and p.pronamespace = 'public'::regnamespace limit 1`);
  const args = Object.fromEntries(sig.names.map((n, i) => [n, i === 0 ? p.heroId : i === 1 ? 'iron_ore' : 5]));
  const r = await play(p, [{ f: 'res_add', a: args }, { f: 'rng_key', a: { p_label: 'srv|weather' } }]);
  assert.match(r.r[0].e[0], /permission denied/);
  assert.equal(r.r[0].e[3], '42501');
  assert.match(r.r[1].e[0], /permission denied/);
  // visitors who are not signed in cannot use it at all
  const [g] = await sql(`select has_function_privilege('anon', 'public.play(jsonb)', 'execute') as anon,
                                has_table_privilege('authenticated', 'public.play_done', 'select') as done,
                                has_table_privilege('authenticated', 'public.play_state', 'update') as state,
                                has_table_privilege('authenticated', 'public.play_rules', 'insert') as rules`);
  assert.deepEqual(g, { anon: false, done: false, state: false, rules: false });
});

test('arguments are passed as values, never as SQL', async () => {
  const p = await hero('Bobby');
  const r = await play(p, [
    { f: 'allocate_stat', a: { p_stat: `str'; update public.characters set gold = 999999; --`, p_amount: 1 } },
    { f: 'allocate_stat', a: { p_stat: 'str', p_amount: 1, p_extra: 1 } },
    { f: 'allocate_stat', a: { 'p_stat) from x; drop table public.play_rules; --': 'str' } },
    { f: 'allocate_stat"; drop table public.play_rules; --', a: {} },
    { f: 'allocate_stat', a: { p_stat: 'str', p_amount: 'lots' } },
    { f: 'allocate_stat', a: [1, 2] },
  ]);
  for (const x of r.r) assert.ok(x.e, JSON.stringify(x));
  assert.equal(errCode(r.r[1]), 'e_play_args');
  assert.equal(errCode(r.r[2]), 'e_play_args');
  assert.equal(errCode(r.r[3]), 'e_play_direct');
  assert.ok((await sql('select count(*)::int as n from public.play_rules'))[0].n > 150);
  assert.ok(Number((await p.hero()).gold) < 999999);
});

test('requests of one tab must arrive in order; old or future-dated ones are refused', async () => {
  const p = await hero('Order');
  const c = [{ f: 'allocate_stat', a: { p_stat: 'str', p_amount: 1 } }];
  await play(p, c, { n: 5 });
  await assert.rejects(play(p, c, { n: 5 }), (e) => code(e) === 'e_play_order');
  await assert.rejects(play(p, c, { n: 3 }), (e) => code(e) === 'e_play_order');
  await play(p, c, { n: 6 });
  await play(p, c, { n: 1, i: 'tab-2' });       // another tab or a reloaded page counts from its own start
  await assert.rejects(play(p, c, { n: 7, i: 'tab-2', t: Date.now() - 6 * 60 * 1000 }), (e) => code(e) === 'e_play_stale');
  await assert.rejects(play(p, c, { n: 8, i: 'tab-2', t: Date.now() + 6 * 60 * 1000 }), (e) => code(e) === 'e_play_stale');
  await assert.rejects(play(p, c, { n: 9, i: 'tab-2', t: null }), (e) => code(e) === 'e_play_stale');
  // none of the refused ones spent a point
  assert.equal((await p.hero()).stat_points, 10 - 3);
});

test('limits: calls per batch, calls and requests per minute', async () => {
  const p = await hero('Flood');
  const many = Array.from({ length: 25 }, () => ({ f: 'mail_count' }));
  await assert.rejects(play(p, many, { k: null }), (e) => code(e) === 'e_play_size');
  await assert.rejects(play(p, [], { k: null }), (e) => code(e) === 'e_play_size');
  await play(p, many.slice(0, 24), { k: null });
  await sql(`update public.net_tune set val = 40 where key = 'calls_per_min'`);
  await assert.rejects(play(p, many.slice(0, 24), { k: null }), (e) => code(e) === 'e_play_rate');
  await play(p, many.slice(0, 10), { k: null });   // 34 of 40: still fine
  await sql(`update public.net_tune set val = 600 where key = 'calls_per_min'`);
  await sql(`update public.net_tune set val = 4 where key = 'reqs_per_min'`);
  await play(p, [{ f: 'mail_count' }], { k: null });
  await play(p, [{ f: 'mail_count' }], { k: null });
  await assert.rejects(play(p, [{ f: 'mail_count' }], { k: null }), (e) => code(e) === 'e_play_rate');
  // someone else is not held back by this account's flood
  const q = await hero('Calm');
  assert.equal((await play(q, [{ f: 'mail_count' }], { k: null })).r[0].d, 0);
  // and the window opens again after a minute
  await sql(`with a as (update public.play_state set win = now() - interval '61 seconds' where user_id = $1)
             update public.play_reads set win = now() - interval '61 seconds' where user_id = $1`, [p.userId]);
  assert.equal((await play(p, [{ f: 'mail_count' }], { k: null })).r[0].d, 0);
});

test('a call out of time is sent back as not run, and can be sent again', async () => {
  const p = await hero('Slowpoke');
  await sql(`update public.net_tune set val = 0 where key = 'batch_ms'`);
  const r = await play(p, [{ f: 'mail_count' }, { f: 'allocate_stat', a: { p_stat: 'str', p_amount: 1 } }, { f: 'mail_count' }]);
  assert.equal(r.r[0].d, 0);
  assert.deepEqual(r.r[1], { s: 2 });
  assert.deepEqual(r.r[2], { s: 2 });
  assert.equal((await p.hero()).stat_points, 10);
});

test('the state revision only grows, and an unchanged answer is not sent twice', async () => {
  const p = await hero('Revvy');
  let last = 0;
  for (let i = 0; i < 5; i++) {
    const r = await play(p, [{ f: 'sync' }], { k: null });
    assert.ok(r.rev > last, `${r.rev} > ${last}`);
    last = r.rev;
    // v0.40.7: a batch of questions carries the revision of the last thing that was done
    assert.equal((await play(p, [{ f: 'mail_count' }], { k: null })).rev, last);
  }
  const a = await play(p, [{ f: 'nearby', h: '' }, { f: 'get_town', h: '' }], { k: null });
  assert.ok(a.r[0].h && a.r[1].h && 'd' in a.r[0]);
  const b = await play(p, [{ f: 'nearby', h: a.r[0].h }, { f: 'get_town', h: 'something else' }], { k: null });
  assert.deepEqual(b.r[0], { u: 1 });
  assert.deepEqual(b.r[1].d, a.r[1].d);
  // the hero's stamp says whether anything the client shows has changed
  const s1 = (await play(p, [{ f: 'mail_count' }], { k: null })).hs;
  const s2 = (await play(p, [{ f: 'mail_count' }], { k: null })).hs;
  assert.equal(s1, s2);
  const s3 = (await play(p, [{ f: 'allocate_stat', a: { p_stat: 'str', p_amount: 1 } }])).hs;
  assert.notEqual(s3, s1);
  assert.equal(await p.call('hero_stamp'), s3);
});

test('hints one call leaves in the session never reach the next call of the batch', async () => {
  // every transaction-local tv.* setting the game uses is known to play_tidy()
  await sql(`select public.play_gucs_refresh()`);
  const known = new Set((await sql(`select name from public.play_gucs`)).map((r) => r.name));
  const used = await sql(`select distinct x[1] as name from pg_proc p, regexp_matches(p.prosrc, '''(tv\\.[a-z_0-9]+)''', 'g') x
                           where p.pronamespace = 'public'::regnamespace`);
  const outside = ['tv.rng_pg', 'tv.mvar_force'];   // test switches, set from outside the game
  // v0.41.6: this number only goes up. Emptied between two calls it began at 1 again, and the third call met the memory of the first.
  const stays = 'tv.cs_gen';
  assert.deepEqual(used.map((r) => r.name).filter((n) => !known.has(n) && !outside.includes(n)), []);
  assert.ok(known.size >= 20, `${known.size}`);

  const p = await hero('Tidy');
  // sync() turns the stat-sheet cache on and leaves it on; after the batch nothing is left of it
  await play(p, [{ f: 'sync' }, { f: 'get_my_state' }], { k: null });
  const left = await sql(`select g.name, current_setting(g.name, true) as v from public.play_gucs g
                           where g.name <> $1 and coalesce(current_setting(g.name, true), '') <> ''`, [stays]);
  assert.deepEqual(left, []);
  // a leftover from one call is gone before the next one starts
  await sql(`create function public.zz_leave() returns text language sql as $$ select set_config('tv.craft_aim', 'legendary', true) $$`);
  await sql(`create function public.zz_peek() returns text language sql as $$ select coalesce(current_setting('tv.craft_aim', true), '') $$`);
  await sql(`grant execute on function public.zz_leave(), public.zz_peek() to authenticated`);
  await sql(`insert into public.play_rules values ('zz_leave', 'read'), ('zz_peek', 'read')`);
  const r = await play(p, [{ f: 'zz_leave' }, { f: 'zz_peek' }], { k: null });
  assert.equal(r.r[0].d, 'legendary');
  assert.equal(r.r[1].d, '');
  // the test switches survive (otherwise tests could not fix the dice inside a batch)
  assert.equal((await sql(`select current_setting('tv.rng_pg', true) as v`))[0].v, '1');
});

test('a stat sheet worked out inside a batch is never stale', async () => {
  const p = await hero('Fresh');
  await sql(`select set_config('tv.cs_gen', '', true)`);      // as at the beginning of a request
  const r = await play(p, [
    { f: 'get_my_state' },
    { f: 'allocate_stat', a: { p_stat: 'vit', p_amount: 5 } },
    { f: 'get_my_state' },
  ]);
  const direct = await p.call('get_my_state');
  assert.deepEqual(r.r[2].d.stats, direct.stats);
  assert.equal(r.r[2].d.stats.vit, r.r[0].d.stats.vit + 5);
  assert.ok(r.r[2].d.stats.max_hp > r.r[0].d.stats.max_hp, 'more Vitality, more health');
});

test('one-pass bonuses: the same numbers as the old way, for every effect', async () => {
  const p = await hero('Bonus');
  // a developed hero: 80 passives at random ranks, 6 masteries, training, and a cursed item worn
  await sql(`insert into public.character_perks (character_id, perk_id, rank)
             select $1, id, 1 + (abs(hashtext(id)) % greatest(max_rank, 1)) from public.perks order by md5(id) limit 80`, [p.heroId]);
  await sql(`insert into public.character_masteries (character_id, mastery_id)
             select $1, id from public.masteries order by md5(id) limit 6 on conflict do nothing`, [p.heroId]);
  await sql(`update public.inventory set curse = '{"id": "test", "fx": {"crit_chance": -0.05, "max_hp_pct": -0.1}}'::jsonb
              where id = (select id from public.inventory where character_id = $1 and equip_slot is not null order by id limit 1)`, [p.heroId]);
  const keys = (await sql(
    `select distinct k from (
       select effect as k from public.perks
       union all select jsonb_object_keys(fx) from public.perks where jsonb_typeof(fx) = 'object'
       union all select jsonb_object_keys(effects) from public.masteries where jsonb_typeof(effects) = 'object'
       union all select unnest(array['crit_chance', 'max_hp_pct', 'no_such_effect'])) x where k is not null`)).map((r) => r.k);
  assert.ok(keys.length > 50, `${keys.length} effects`);
  const each = await sql(`select k, public.perk_bonus_v0110_each($1, k) as v from unnest($2::text[]) k order by k`, [p.heroId, keys]);
  await sql(`select set_config('tv.cs_on', '1', true)`);
  const onePass = await sql(`select k, public.perk_bonus_v0110($1, k) as v from unnest($2::text[]) k order by k`, [p.heroId, keys]);
  await sql(`select set_config('tv.cs_on', '', true), public.stats_forget()`);
  const plain = await sql(`select k, public.perk_bonus_v0110($1, k) as v from unnest($2::text[]) k order by k`, [p.heroId, keys]);
  assert.ok(each.filter((r) => Number(r.v) !== 0).length > 30, 'the hero has too few bonuses for this test to mean anything');
  for (let i = 0; i < keys.length; i++) {
    assert.equal(Number(onePass[i].v), Number(each[i].v), each[i].k);
    assert.equal(Number(plain[i].v), Number(each[i].v), each[i].k);
  }
  // and the sheet the player sees is the same with and without the one-pass sums
  const viaSync = (await p.call('get_my_state')).stats;
  await sql(`create or replace function public.perk_bonus_v0110(cid uuid, eff text) returns numeric
             language sql stable security definer set search_path = public as $$ select public.perk_bonus_v0110_each(cid, eff) $$`);
  await sql(`select public.stats_forget()`);
  assert.deepEqual((await p.call('get_my_state')).stats, viaSync);
});

test('one-pass bonuses follow every change at once (no stale sums inside one request)', async () => {
  const p = await hero('Follow');
  const [perk] = await sql(`select id, (jsonb_each(fx)).key as k from public.perks where jsonb_typeof(fx) = 'object' and fx <> '{}' order by id limit 1`);
  await sql(`select set_config('tv.cs_on', '1', true)`);
  const v0 = Number((await sql(`select public.perk_bonus_v0110($1, $2) as v`, [p.heroId, perk.k]))[0].v);
  await sql(`insert into public.character_perks (character_id, perk_id, rank) values ($1, $2, 1)`, [p.heroId, perk.id]);
  const v1 = Number((await sql(`select public.perk_bonus_v0110($1, $2) as v`, [p.heroId, perk.k]))[0].v);
  assert.notEqual(v1, v0);
  await sql(`delete from public.character_perks where character_id = $1`, [p.heroId]);
  assert.equal(Number((await sql(`select public.perk_bonus_v0110($1, $2) as v`, [p.heroId, perk.k]))[0].v), v0);
  // two heroes in one request (a party fight) never share sums
  const q = await hero('FollowTwo');
  await sql(`insert into public.character_perks (character_id, perk_id, rank) values ($1, $2, 1)`, [q.heroId, perk.id]);
  const both = await sql(`select public.perk_bonus_v0110($1, $3) as a, public.perk_bonus_v0110($2, $3) as b, public.perk_bonus_v0110($1, $3) as a2`,
    [p.heroId, q.heroId, perk.k]);
  assert.equal(Number(both[0].a), v0);
  assert.equal(Number(both[0].b), v1);
  assert.equal(Number(both[0].a2), v0);
});

test('pulse: one cheap answer tells which parts of the screen are out of date', async () => {
  const a = await hero('Pulsa');
  const b = await hero('Pulsb');
  const p0 = await a.call('pulse');
  assert.deepEqual(Object.keys(p0).sort(), ['friends', 'ground', 'guild', 'mail', 'party', 'pvp', 'support', 'trade', 'war']);
  assert.deepEqual(await a.call('pulse'), p0);                    // nothing happened: nothing changes
  // a party invitation
  await b.call('party_invite', { p_name: 'Pulsa' });
  const p1 = await a.call('pulse');
  assert.notEqual(p1.party, p0.party);
  assert.equal(p1.trade, p0.trade);
  // a friend request
  await b.call('friend_add', { p_name: 'Pulsa' });
  const p2 = await a.call('pulse');
  assert.notEqual(p2.friends, p1.friends);
  // a duel challenge
  await b.call('pvp_challenge', { p_target: a.heroId, p_stake: 0 });
  const p3 = await a.call('pulse');
  assert.notEqual(p3.pvp, p2.pvp);
  // a letter
  await b.call('mail_send', { p_to: 'Pulsa', p_subject: 'x', p_body: 'y' });
  await sql(`update public.mail set arrives_at = now() - interval '1 second' where to_id = $1`, [a.heroId]);
  const p4 = await a.call('pulse');
  assert.equal(p4.mail, 1);
  assert.equal(p4.mail, await a.call('mail_count'));
  // something dropped on the ground where the hero stands
  const loc = (await a.hero()).location;
  await sql(`insert into public.ground_items (id, zone_id, item, item_id, name, expires_at)
             values (987654321, $1, '{}'::jsonb, 'rusty_sword', 'Rusty Sword', now() + interval '10 minutes')`, [loc]);
  const p5 = await a.call('pulse');
  assert.notEqual(p5.ground, p4.ground);
  // a trade between the two
  await b.call('trade_open', { p_char: a.heroId });
  const p6 = await a.call('pulse');
  assert.notEqual(p6.trade, p5.trade);
  // each part matches what the detailed call shows
  const party = await a.call('party_state');
  assert.equal(party.invites.length, 1);
  const trade = await a.call('trade_state');
  assert.ok(trade.trade ?? trade.id ?? trade.open ?? trade, 'trade_state answers');
  // a player without a hero gets nothing, and pulse rides in a batch
  assert.equal(await (await Player.create(null)).call('pulse'), null);
  const r = await play(a, [{ f: 'pulse' }], { k: null });
  assert.deepEqual(r.r[0].d, p6);
});

test('nudges: the database tells a hero when something waits, and a failed nudge never blocks the action', async () => {
  const names = (await sql(`select c.relname from pg_trigger t join pg_class c on c.oid = t.tgrelid where t.tgname = 'zz_poke' order by 1`)).map((r) => r.relname);
  assert.deepEqual(names, ['friend_requests', 'friends', 'guild_invites', 'guild_members', 'mail', 'party_fights', 'party_invites', 'party_members', 'pvp_fights', 'trades']);
  // catch what would be sent over Realtime
  await sql(`create table public.zz_sent (topic text, event text, payload jsonb)`);
  await sql(`create or replace function public.rt_send(p_topic text, p_event text, p_payload jsonb) returns void
             language sql security definer set search_path = public as $$ insert into public.zz_sent values (p_topic, p_event, p_payload) $$`);
  const a = await hero('Nudga');
  const b = await hero('Nudgb');
  await b.call('party_invite', { p_name: 'Nudga' });
  await b.call('friend_add', { p_name: 'Nudga' });
  await b.call('pvp_challenge', { p_target: a.heroId, p_stake: 0 });
  await b.call('trade_open', { p_char: a.heroId });
  const sent = await sql(`select payload ->> 'k' as k from public.zz_sent where topic = 'tv:me:' || $1 and event = 'poke'`, [a.heroId]);
  for (const k of ['party', 'friends', 'pvp', 'trade']) assert.ok(sent.some((s) => s.k === k), `no ${k} nudge`);
  // a nudge carries no game data, only which part to look at
  const all = await sql(`select payload from public.zz_sent where event = 'poke'`);
  for (const s of all) assert.deepEqual(Object.keys(s.payload), ['k']);
  // players cannot send nudges themselves
  await assert.rejects(a.call('poke', { p_char: b.heroId, p_what: 'trade' }), /permission denied/);
  // a nudge that fails: the action still goes through
  await sql(`create or replace function public.poke(p_char uuid, p_what text) returns void
             language plpgsql as $$ begin raise exception 'realtime is down'; end $$`);
  const c = await hero('Nudgc');
  await c.call('friend_add', { p_name: 'Nudga' });
  assert.equal((await sql(`select count(*)::int as n from public.friend_requests where from_id = $1`, [c.heroId]))[0].n, 1);
});

test('the minute job runs every part, and one failing part does not stop the others', async () => {
  await sql(`select public.minute_tick()`);
  await sql(`insert into public.play_done (user_id, key, at, fp, acks) values (gen_random_uuid(), 'old-key-000001', now() - interval '1 hour', 'x', '[]')`);
  await sql(`create or replace function public.junk_settle() returns integer language plpgsql as $$ begin raise exception 'boom'; end $$`);
  await sql(`select public.minute_tick()`);
  assert.equal((await sql(`select count(*)::int as n from public.play_done where key = 'old-key-000001'`))[0].n, 0);
  for (const role of ['authenticated', 'anon']) {
    assert.equal((await sql(`select has_function_privilege($1, 'public.minute_tick()', 'execute') as x`, [role]))[0].x, false);
  }
});

test('the record of a batch is written by the batch alone, and an account keeps its newest', async () => {
  const p = await hero('Recorder');
  const rows = async () => (await sql('select key, acks from public.play_done where user_id = $1 order by at desc, key', [p.userId]));
  await p.call('play_end', { p_key: 'made-by-hand-1', p_fp: 'x'.repeat(32), p_acks: '[]' });
  assert.deepEqual(await rows(), []);
  await play(p, [{ f: 'allocate_stat', a: { p_stat: 'str', p_amount: 1 } }], { k: 'real-batch-1' });
  assert.deepEqual((await rows()).map((r) => r.key), ['real-batch-1']);
  // inside the batch the size still has a limit
  await sql(`select set_config('play.key', 'big-batch-01', true)`);
  await p.call('play_end', { p_key: 'big-batch-01', p_fp: 'x'.repeat(32), p_acks: JSON.stringify(['y'.repeat(300001)]) });
  assert.equal((await rows()).length, 1);
  await sql(`insert into public.play_done (user_id, key, at, fp, acks) select $1, 'older-' || lpad(g::text, 4, '0'), now() - g * interval '1 second', repeat('x', 32), '[]' from generate_series(1, 70) g`, [p.userId]);
  const again = await play(p, [{ f: 'allocate_stat', a: { p_stat: 'str', p_amount: 1 } }], { k: 'real-batch-2' });
  assert.ok(again.r[0]);
  const left = (await rows()).map((r) => r.key);
  assert.equal(left.length, 50);
  assert.ok(left.includes('real-batch-2') && left.includes('older-0001') && !left.includes('older-0060'));
  assert.equal((await play(p, [{ f: 'allocate_stat', a: { p_stat: 'str', p_amount: 1 } }], { k: 'real-batch-2' })).dup, true, 'a lost answer is still answered from the record');
});

test('older clients keep working: every call still answers on its own', async () => {
  const p = await hero('Oldie');
  const s = await p.call('sync');
  assert.equal(s.character.name, 'Oldie');
  await p.call('allocate_stat', { p_stat: 'str', p_amount: 1 });
  assert.equal((await p.call('get_my_state')).character.stat_points, 9);
  assert.ok(Array.isArray(await p.call('battles_recent')));
  assert.equal(await p.call('play_kind', { p_fn: 'sync' }), 'read');
  assert.equal(await p.call('play_kind', { p_fn: 'fight_action' }), null);
});
