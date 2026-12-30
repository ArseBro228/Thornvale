// v0.40.2: your account and data. A player can delete the account (what others have a share in is settled first), take the data
// along, and a ban stays with its e-mail address until it ends.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const one = async (q, a = []) => (await sql(q, a))[0];
const val = async (q, a = []) => Object.values((await one(q, a)) ?? {})[0];
const set = (p, s, a = []) => sql(`update public.characters set ${s} where id = $1`, [p.heroId, ...a]);
const fails = (promise, code) => assert.rejects(promise, (e) => { assert.equal(e.details && JSON.parse(e.details).k, code, `${e.message} ${e.details}`); return true; });
const gone = (p, name) => p.call('delete_my_account', { p_name: name });
const exists = async (p) => Number(await val(`select (select count(*) from auth.users where id = $1) + (select count(*) from public.characters where user_id = $1)`, [p.userId]));
const mail = (p, email) => sql(`update auth.users set email = $2, updated_at = now() where id = $1`, [p.userId, email]);
const ban = (p, until) => sql(`with s as (insert into public.chat_sanctions (character_id, kind, reason, until, created_by) values ($1, 'ban', 'spam', $2, 'admin'))
  update public.characters set banned_until = $2 where id = $1`, [p.heroId, until]);
async function hero(name, gold = 1000) {
  const p = await Player.create(name);
  p.name = name;
  await set(p, `gold = $2, level = 30, side = 'ashcross'`, [gold]);
  return p;
}
async function guild(name, tag, ...members) {
  const id = await val(`insert into public.guilds (name, tag, side, independent, treasury) values ($1, $2, 'ashcross', true, 5000) returning id`, [name, tag]);
  for (const [i, [p, rank]] of members.entries())
    await sql(`insert into public.guild_members (character_id, guild_id, rank, joined_at) values ($1, $2, $3, now() - make_interval(days => $4))`, [p.heroId, id, rank, 100 - i]);
  return id;
}
const rank = (p) => val(`select rank from public.guild_members where character_id = $1`, [p.heroId]);
const item = (p, maker = null) => val(`insert into public.inventory (character_id, item_id, rarity, maker_id, maker) values ($1, 'shop_heavy_chest_18', 'rare', $2, $3) returning id::int`, [p.heroId, maker?.heroId ?? null, maker?.name ?? null]);
const parcel = (from, to, { gold = 0, items = [], returned = false } = {}) => val(`insert into public.mail (from_id, from_name, to_id, subject, body, gold, items, post, from_post, arrives_at, returned)
  values ($1, $2, $3, 'Hello', 'A letter', $4, $5, 'hearthmoor', 'hearthmoor', now(), $6) returning id::int`, [from.heroId, from.name, to.heroId, gold, JSON.stringify(items), returned]);
/** All gold and all pieces that belong to these heroes, wherever they lie; a parcel belongs to its reader, and one on the way to the leaver still to its sender. */
const worth = (ps, leaver) => one(`with h as (select unnest($1::uuid[]) id), m as (select * from public.mail where collected_at is null and (to_id in (select id from h)
        or to_id = $2 and from_id in (select id from h) and not returned))
  select (select sum(gold) from public.characters where id in (select id from h)) + (select coalesce(sum(gold), 0) from public.bank_accounts where owner_id in (select id from h))
       + (select coalesce(sum(gold), 0) from m) + (select coalesce(sum(treasury), 0) from public.guilds) gold,
         (select count(*) from public.inventory where character_id in (select id from h)) + (select coalesce(sum(jsonb_array_length(items)), 0) from m)
       + (select count(*) from public.bank_items where owner_id in (select id from h)) items`, [ps.map((p) => p.heroId), leaver.heroId]);

test('only with the name of the hero, only oneself, and nothing of the account stays', async () => {
  const p = await hero('Leaver'), o = await hero('Stayer');
  await fails(gone(p, 'Stayer'), 'e_leave_name');
  await fails(gone(p, ''), 'e_leave_name');
  await fails(p.call('delete_my_account', {}), 'e_leave_name');
  assert.equal(await exists(p), 2);
  await p.call('call_count').catch(() => {});
  await sql(`insert into public.contacts (from_id, to_id, kind) values ($1, $2, 'friend')`, [p.heroId, o.heroId]);
  await sql(`insert into public.login_places (user_id, addr) values ($1, 'x')`, [p.userId]);
  await gone(p, ' leaver ');
  assert.equal(await exists(p), 0);
  assert.equal(await exists(o), 2);
  assert.equal(Number(await val(`select count(*) from public.contacts where from_id = $1`, [p.heroId])), 0);
  assert.equal(Number(await val(`select count(*) from public.login_places where user_id = $1`, [p.userId])), 0);
  // The login is still good for some minutes: it finds nothing, and makes nothing.
  await fails(gone(p, 'Leaver'), 'e_not_signed_in');
  await fails(p.call('export_my_data'), 'e_not_signed_in');
  await fails(p.call('create_character', { p_name: 'Leaver', p_class: null }), 'e_not_signed_in');
});

test('nobody deletes without a login; the parts are not for players', async () => {
  for (const f of ['hero_leaves(uuid)', 'ban_follow(uuid)', 'mail_mark(text)', 'farewell_run()', 'gone_name()', 'export_tables()'])
    for (const r of ['anon', 'authenticated']) assert.equal(await val(`select has_function_privilege($1, 'public.${f}'::regprocedure, 'execute')`, [r]), false, `${r} ${f}`);
  for (const f of ['delete_my_account(text)', 'export_my_data()']) assert.equal(await val(`select has_function_privilege('anon', 'public.${f}'::regprocedure, 'execute')`), false, f);
  for (const t of ['farewells', 'banned_mails', 'data_exports']) {
    assert.equal(await val(`select relrowsecurity from pg_class where oid = $1::regclass`, [`public.${t}`]), true);
    assert.equal(await val(`select has_table_privilege('authenticated', $1, 'select, insert, update, delete')`, [`public.${t}`]), false);
  }
});

test('an account without a hero, and one without an address, can leave too', async () => {
  const p = await Player.create();
  await p.call('delete_my_account', {});
  assert.equal(await exists(p), 0);
  const g = await hero('Guesty');
  await gone(g, 'Guesty');
  assert.equal(await exists(g), 0);
});

test('an admin gives the rights back first', async () => {
  const p = await hero('Chief');
  await sql(`insert into public.admins (user_id) values ($1)`, [p.userId]);
  await fails(gone(p, 'Chief'), 'e_leave_admin');
  await sql(`delete from public.admins where user_id = $1`, [p.userId]);
  await sql(`insert into public.admin_actions (admin_name, target_id, target_name, action, detail) values ('Boss', $1, 'Chief', 'give_gold', 'Chief got 5 gold')`, [p.heroId]);
  await gone(p, 'Chief');
  assert.deepEqual(await one(`select target_id, target_name, detail from public.admin_actions order by id desc limit 1`), { target_id: null, target_name: 'a hero who left', detail: 'a hero who left got 5 gold' });
});

test('everything at once: guild, party, lots, letters, loan, ship, home, and others keep every coin and piece', async () => {
  const l = await hero('Goner', 70000), o = await hero('Officer'), m = await hero('Member'), s = await hero('Sailor');
  const all = [o, m, s];
  const g = await guild('Last Lanterns', 'LAST', [l, 'leader'], [m, 'member'], [o, 'officer']);
  await sql(`insert into public.guild_orders (guild_id, poster, poster_name, prof, kind, what, what_name, tier, qty, gold, post) values ($1, $2, 'Goner', 'smith', 'item', 'x', 'x', 1, 2, 100, 'hearthmoor')`, [g, l.heroId]);
  const pid = await val(`insert into public.parties (leader_id) values ($1) returning id::int`, [l.heroId]);
  for (const p of [l, o, m]) await sql(`insert into public.party_members (character_id, party_id) values ($1, $2)`, [p.heroId, pid]);
  // what lies about
  const made = await item(o, l), own = await item(o, o);
  await sql(`insert into public.bank_accounts (owner_id, gold, loan, loan_rate, loan_days, loan_at, loan_due, loan_paid) values ($1, 300, 5000, 0.1, 7, now(), now() + interval '7 days', 0), ($2, 77, null, null, null, null, null, null)`, [l.heroId, o.heroId]);
  await sql(`insert into public.bank_items (id, owner_id, item) values (900001, $1, jsonb_build_object('item_id', 'shop_heavy_chest_18', 'maker', 'Goner', 'maker_id', $2::text))`, [m.heroId, l.heroId]);
  await sql(`insert into public.auction_listings (seller_id, seller_name, item, item_id, name, slot, rarity, min_level, price, status, expires_at) values ($1, 'Goner', '{}', 'shop_heavy_chest_18', 'x', 'chest', 'rare', 1, 5, 'open', now() + interval '1 day')`, [l.heroId]);
  await sql(`insert into public.auction_listings (seller_id, seller_name, item, item_id, name, slot, rarity, min_level, price, status, buyer_name, expires_at, closed_at) values ($1, 'Officer', '{}', 'shop_heavy_chest_18', 'x', 'chest', 'rare', 1, 5, 'sold', 'Goner', now(), now())`, [o.heroId]);
  await sql(`insert into public.resource_listings (seller_id, seller_name, resource_id, qty, qty_start, unit_price, status, expires_at) values ($1, 'Goner', (select id from public.resources where kind = 'ore' limit 1), 5, 5, 3, 'open', now() + interval '1 day')`, [l.heroId]);
  const piece = { item_id: 'shop_heavy_chest_18', rarity: 'rare', maker: 'Goner', maker_id: l.heroId };
  const waits = await parcel(o, l, { gold: 250, items: [piece] }), sent = await parcel(l, m, { gold: 40, items: [piece, { item_id: 'x', maker: 'Member', maker_id: m.heroId }] });
  const filled = await parcel(o, l, { items: [piece] });   // what a guild order brought: the sender has the gold for it
  await sql(`update public.mail set subject = 'Order: 1 × Plate', body = '' where id = $1`, [filled]);
  const back = await parcel(m, l, { gold: 60, returned: true }), letter = await parcel(o, l), taken = await parcel(o, l, { gold: 9 });
  await sql(`update public.mail set collected_at = now() where id = $1`, [taken]);
  await sql(`insert into public.homes (owner_id, city, size, paid, door) values ($1, 'mosshithe', 1, 5000, 'all')`, [l.heroId]);
  await sql(`insert into public.home_shops (owner_id, city, station, grade, open_to, till, earned) values ($1, 'mosshithe', 'melee', 1, 'all', 500, 500)`, [l.heroId]);
  await set(m, `location = 'mosshithe', shop_host = $2`, [l.heroId]);
  // the hero sails with a friend, far from any harbour
  const water = await val(`select id from public.sea_waters where kind = 2 order by id limit 1`);
  const ship = await val(`insert into public.ships (owner_id, name, hull, build, parts, state, water, hp, sailors, rations) values ($1, 'Gull', 'skiff', 'even',
      (select jsonb_object_agg(part, id) from (select distinct on (part) part, id from public.ship_natures order by part, id) x), 'anchored', $2, 100, 3, 20) returning id::int`, [l.heroId, water]);
  for (const p of [l, s]) { await set(p, `location = $2, city_spot = null`, [`sea_${water}`]); await sql(`insert into public.ship_aboard (character_id, ship_id) values ($1, $2)`, [p.heroId, ship]); }
  // words
  await sql(`insert into public.chat_messages (character_id, author, kind, body) values ($1, 'Goner', 'player', 'Good evening'), (null, 'Thornvale', 'system', 'Sailor defeated Goner in a fight for 10 gold.'),
    (null, 'Thornvale', 'system', 'Goner reached level 10!'), (null, 'Thornvale', 'system', 'Goner Watch [GW] has been disbanded.')`, [l.heroId]);
  await sql(`insert into public.guild_chat (guild_id, character_id, author, kind, body) values ($1, $2, 'Goner', 'player', 'To arms'), ($1, null, 'Guild', 'system', 'Goner founded Last Lanterns.')`, [g, l.heroId]);
  await sql(`insert into public.chat_reports (reporter, target, channel, message_id, author, body, said_at, reason) values ($1, $2, 'global', 1, 'Sailor', 'rude', now(), 'rude'), ($2, $1, 'global', 2, 'Goner', 'x', now(), 'x')`, [l.heroId, s.heroId]);
  await sql(`insert into public.friends (owner, friend) values ($1, $2), ($2, $1)`, [l.heroId, o.heroId]);
  const before = await worth(all, l);

  await gone(l, 'Goner');
  assert.equal(await exists(l), 0);
  assert.deepEqual(await worth(all, l), { ...before, items: String(before.items - 1) }, 'the others have what they had, without the piece the hero had paid for');

  assert.equal(await rank(o), 'leader', 'the officer leads, not the older member');
  assert.equal(await rank(m), 'member');
  assert.ok([o.heroId, m.heroId].includes(await val(`select leader_id from public.parties where id = $1`, [pid])));
  assert.equal(Number(await val(`select count(*) from public.party_members where party_id = $1`, [pid])), 2);
  // letters
  const mails = Object.fromEntries((await sql(`select * from public.mail`)).map((x) => [x.id, x]));
  assert.deepEqual([mails[waits].to_id, mails[waits].from_id, mails[waits].from_name, mails[waits].returned, mails[waits].gold], [o.heroId, null, 'a hero who left', true, 250]);
  assert.deepEqual([mails[sent].to_id, mails[sent].from_id, mails[sent].from_name], [m.heroId, null, 'a hero who left']);
  for (const x of [back, letter, taken, filled]) assert.equal(mails[x], undefined, 'letters to the hero go');
  await sql(`update public.mail set arrives_at = now() where id = $1`, [waits]);
  await sql(`update public.characters set location = 'hearthmoor' where id = any($1)`, [[o.heroId]]);
  await o.call('mail_collect', { p_id: waits });
  // the sailor stands in a harbour, free of charge, with a line about it
  const h = await s.hero();
  assert.ok(Number(await val(`select count(*) from public.sea_ports where city = $1`, [h.location])), h.location);
  assert.equal(h.gold, 1000);
  assert.equal(h.action, null);
  assert.equal((await m.hero()).shop_host, null);
  for (const t of ['ships', 'homes', 'home_shops', 'auction_listings where status = \'open\'', 'resource_listings', `guild_orders where poster = '${l.heroId}'`, 'friends', 'bank_accounts where loan is not null'])
    assert.equal(Number(await val(`select count(*) from public.${t}`)), 0, t);
  // words: the line stays, the name does not
  const lines = [...await sql(`select author, body from public.chat_messages`), ...await sql(`select author, body from public.guild_chat`), ...await sql(`select author, body from public.party_chat`)];
  assert.ok(lines.some((x) => x.body === 'Good evening' && x.author === 'a hero who left'));
  for (const t of ['Sailor defeated a hero who left in a fight for 10 gold.', 'a hero who left reached level 10!', 'Goner Watch [GW] has been disbanded.', 'a hero who left founded Last Lanterns.']) assert.ok(lines.some((x) => x.body === t), t);
  assert.ok(lines.some((x) => x.body === 'To arms' && x.author === 'a hero who left'));
  assert.deepEqual(lines.filter((x) => /Goner(?! Watch)/.test(x.author + x.body)), []);
  const reports = await sql(`select reporter, author from public.chat_reports`);
  assert.deepEqual(reports, [{ reporter: null, author: 'Sailor' }], 'a report of the hero stays open, one about the hero goes');

  // The name on things of others goes within a minute; that somebody made them stays.
  assert.equal(await val(`select public.farewell_run()`), 1);
  assert.deepEqual(await sql(`select maker_id, maker from public.inventory where id = any($1) order by id`, [[made, own]]), [{ maker_id: null, maker: 'a hero who left' }, { maker_id: o.heroId, maker: 'Officer' }]);
  assert.equal(await val(`select item ->> 'maker' from public.bank_items`), 'a hero who left');
  assert.deepEqual((await val(`select items from public.mail where id = $1`, [sent])).map((x) => x.maker), ['a hero who left', 'Member']);
  assert.equal(await val(`select buyer_name from public.auction_listings where seller_id = $1`, [o.heroId]), 'a hero who left');
  assert.equal(Number(await val(`select count(*) from public.farewells`)), 0);
});

test('no row of any table names a hero who left', async () => {
  const l = await hero('Zzvanish'), o = await hero('Other');
  const g = await guild('Zz Guild', 'ZZG', [l, 'leader'], [o, 'member']);
  await item(o, l);
  await sql(`insert into public.guild_upgrades (guild_id, upgrade, bought_by) values ($1, (select id from public.guild_upgrade_defs limit 1), $2)`, [g, l.heroId]);
  await sql(`insert into public.ground_items (id, zone_id, item, item_id, name, dropped_by, dropper, expires_at) values (900001, 'hearthmoor', jsonb_build_object('maker_id', $1::text, 'maker', 'Zzvanish'), 'x', 'x', $1::uuid, 'Zzvanish', now() + interval '1 day')`, [l.heroId]);
  await sql(`insert into public.combo_firsts (combo_id, character_id, name) select id, $1, 'Zzvanish' from public.combos limit 1`, [l.heroId]);
  await sql(`insert into public.pvp_fights (location, challenger, target, side_a, side_b, kind, status, live) values ('x', $1, $2, array[$1::uuid], array[$2::uuid], '1v1', 'done', true),
    ('x', $2, $2, array[$2::uuid], array[$2::uuid, $1::uuid], 'party', 'done', true)`, [l.heroId, o.heroId]);
  await gone(l, 'Zzvanish');
  await sql(`select public.farewell_run()`);
  const tables = (await sql(`select oid::regclass::text t from pg_class where relkind = 'r' and relnamespace in ('public'::regnamespace, 'auth'::regnamespace)`)).map((r) => r.t);
  const left = [];
  for (const t of tables) {
    const n = Number(await val(`select count(*) from ${t} x where x::text ilike '%Zzvanish%' or x::text like $1 or x::text like $2`, [`%${l.heroId}%`, `%${l.userId}%`]));
    if (n) left.push(t);
  }
  assert.deepEqual(left, []);
});

test('the last of a guild ends it; not while it stands in a siege', async () => {
  const p = await hero('Lonely'), foe = await hero('Foe');
  const g = await guild('Lone Wolves', 'LONE', [p, 'leader']);
  const h = await guild('Foes', 'FOES', [foe, 'leader']);
  const land = await val(`select id from public.regions order by id limit 1`);
  const siege = await val(`insert into public.sieges (region, attacker, attacker_name, attacker_tag, attacker_color, defender_kind, defender_ref, starts_at, ends_at, garrison_max, garrison_hp, status)
    values ($1, $2, 'Foes', 'FOES', '#ffffff', 'guild', $3, now() - interval '1 hour', now() + interval '1 hour', 100, 100, 'pending') returning id::int`, [land, h, g]);
  await fails(gone(p, 'Lonely'), 'e_leave_siege');
  await sql(`update public.sieges set status = 'failed' where id = $1`, [siege]);
  await gone(p, 'Lonely');
  assert.equal(await val(`select count(*)::int from public.guilds where id = $1`, [g]), 0);
  assert.equal(await val(`select count(*)::int from public.guilds where id = $1`, [h]), 1);
});

test('the galleon stays with the guild, in the hands of its new leader', async () => {
  const p = await hero('Admiral'), o = await hero('Mate');
  const g = await guild('Salt', 'SALT', [p, 'leader'], [o, 'member']);
  const id = await val(`insert into public.ships (owner_id, guild_id, name, hull, build, parts, state, city) values ($1, $2, 'Pride', 'galleon', 'even', '{}', 'docked', 'mosshithe') returning id::int`, [p.heroId, g]);
  await gone(p, 'Admiral');
  assert.equal(await val(`select owner_id from public.ships where id = $1`, [id]), o.heroId);
  assert.equal(await rank(o), 'leader');
});

test('a fight and an open trade are finished first; Auto-Battle and unanswered asks hold nobody back', async () => {
  const p = await hero('Fighter'), o = await hero('Partner');
  const monster = await val(`select id from public.monsters where level < 5 order by level, id limit 1`);
  const fight = (mode) => sql(`insert into public.battles (character_id, monster_id, monster_name, monster_level, monster_atk, mode, status, hero_hp, hero_max_hp, monster_hp, monster_max_hp, hero)
    values ($1, $2, 'Rat', 1, 1, $3, 'active', 10, 10, 10, 10, '{}')`, [p.heroId, monster, mode]);
  await fight('manual');
  await fails(gone(p, 'Fighter'), 'e_leave_fight');
  await sql(`delete from public.battles where character_id = $1`, [p.heroId]);
  const duel = await val(`insert into public.pvp_fights (location, challenger, target, side_a, side_b, kind, status, live, turn_ends_at, state) values ('x', $2, $2, array[$2::uuid], array[$1::uuid], '1v1', 'active', true, now() + interval '1 minute', '{}') returning id::int`, [p.heroId, o.heroId]);
  await fails(gone(p, 'Fighter'), 'e_leave_fight');
  await sql(`update public.pvp_fights set status = 'pending' where id = $1`, [duel]);
  const trade = await val(`insert into public.trades (a, b, b_joined, status) values ($1, $2, true, 'open') returning id::int`, [o.heroId, p.heroId]);
  await fails(gone(p, 'Fighter'), 'e_leave_trade');
  await sql(`update public.trades set b_joined = false where id = $1`, [trade]);
  await fight('auto');
  await gone(p, 'Fighter');
  assert.equal(await exists(p), 0);
  assert.equal(await exists(o), 2);
});

test('a battle at sea is finished first, also for those who only sail along', async () => {
  const p = await hero('Skipper'), o = await hero('Deckhand');
  const ship = await val(`insert into public.ships (owner_id, name, hull, build, parts, state, water, hp) values ($1, 'Gull', 'skiff', 'even',
      (select jsonb_object_agg(part, id) from (select distinct on (part) part, id from public.ship_natures order by part, id) x), 'battle', (select id from public.sea_waters limit 1), 100) returning id::int`, [p.heroId]);
  await sql(`insert into public.ship_aboard (character_id, ship_id) values ($1, $2)`, [o.heroId, ship]);
  await sql(`insert into public.sea_battles (ship_id, water, block, foe, level, foe_name, status, st, turn_ends_at, sailors, hull, started_at) values ($1, 1, 1, (select id from public.sea_foes limit 1), 1, 'x', 'active', '{}', now() + interval '1 hour', 1, 1, now())`, [ship]);
  await fails(gone(p, 'Skipper'), 'e_leave_sea');
  await fails(gone(o, 'Deckhand'), 'e_leave_sea');
});

test('a lot at the Junk Dealer is free again when its best bidder leaves', async () => {
  const p = await hero('Bidder');
  await sql(`insert into public.junk_stock (hour, slot, kind, ref, qty, stock, price, bid, bidder, bid_at, ends_at, bids, settled, city) values (1, 1, 'resource', 'x', 1, 1, 10, 20, $1, now(), now() + interval '5 minutes', 1, false, 'zz')`, [p.heroId]);
  await gone(p, 'Bidder');
  assert.deepEqual(await one(`select bidder, bid, bids from public.junk_stock where city = 'zz'`), { bidder: null, bid: null, bids: 0 });
});

test('a ban stays with the address until it ends, and only a hash of it is kept', async () => {
  const p = await hero('Rude'), clean = await hero('Polite');
  await mail(p, 'Rude.One@example.com'); await mail(clean, 'polite@example.com');
  const until = new Date(Date.now() + 5 * 864e5);
  await ban(p, until);
  await fails(p.call('sync'), 'e_banned_until');
  await gone(p, 'Rude');
  await gone(clean, 'Polite');
  const rows = await sql(`select * from public.banned_mails`);
  assert.equal(rows.length, 1);
  assert.match(rows[0].mark, /^[0-9a-f]{64}$/);
  assert.equal(rows[0].until.getTime(), until.getTime());
  // The same address again, written another way: the new hero carries the ban, and an admin can lift it as any other.
  const again = await Player.create();
  await mail(again, 'rude.one+x@EXAMPLE.com');
  again.heroId = await again.call('create_character', { p_name: 'Rudeagain', p_class: null });
  await fails(again.call('sync'), 'e_banned_until');
  assert.equal(Number(await val(`select count(*) from public.banned_mails`)), 0);
  assert.equal(await val(`select count(*)::int from public.chat_messages where body like 'Rudeagain has arrived%'`), 0);
  // Another address is not touched.
  const other = await Player.create();
  await mail(other, 'other@example.com');
  other.heroId = await other.call('create_character', { p_name: 'Otherone', p_class: null });
  await other.call('sync');
});

test('a guest who saves the hero with a banned address gets the ban; a ban that is over leaves nothing', async () => {
  const p = await hero('Shouter');
  await mail(p, 'shout@example.com');
  await ban(p, 'infinity');
  await gone(p, 'Shouter');
  const g = await hero('Newguest');
  await g.call('sync');
  await mail(g, 'shout@example.com');
  await sql(`select public.farewell_run()`);
  await fails(g.call('sync'), 'e_banned_forever');
  await sql(`insert into public.banned_mails values ('old', now() - interval '1 minute')`);
  await sql(`select public.farewell_run()`);
  assert.equal(Number(await val(`select count(*) from public.banned_mails`)), 0);
  // No ban, no trace of the address.
  const q = await hero('Mutedone');
  await mail(q, 'muted@example.com');
  await gone(q, 'Mutedone');
  assert.equal(Number(await val(`select count(*) from public.banned_mails`)), 0);
});

test('the data of a player: everything of their own, names of others at most, three times a day', async () => {
  const p = await hero('Curious'), o = await hero('Friendly');
  await mail(p, 'curious@example.com'); await mail(o, 'friendly@example.com');
  await item(p, o);
  await parcel(p, o, { gold: 5 }); await parcel(o, p, { items: [{ item_id: 'x', maker_id: o.heroId, maker: 'Friendly' }] });
  await sql(`insert into public.friends (owner, friend) values ($1, $2)`, [p.heroId, o.heroId]);
  await sql(`insert into public.chat_messages (character_id, author, kind, body) values ($1, 'Curious', 'player', 'mine'), ($2, 'Friendly', 'player', 'not mine')`, [p.heroId, o.heroId]);
  await sql(`insert into public.chat_sanctions (character_id, kind, reason, created_by) values ($1, 'warn', 'caps', 'Bossadmin')`, [p.heroId]);
  await sql(`insert into public.chat_reports (reporter, target, channel, message_id, author, body, said_at, reason) values ($2, $1, 'global', 1, 'Curious', 'x', now(), 'secret reason')`, [p.heroId, o.heroId]);
  await sql(`insert into public.homes (owner_id, city, size, paid) values ($1, 'mosshithe', 1, 5000)`, [p.heroId]);
  await sql(`insert into public.hero_blocks (owner, blocked) values ($1, $2)`, [o.heroId, p.heroId]);
  const d = await p.call('export_my_data');
  assert.equal(d.account.email, 'curious@example.com');
  assert.equal(d.hero.name, 'Curious');
  assert.ok(d.items.some((i) => i.item_id === 'shop_heavy_chest_18'));
  assert.deepEqual(d.chat.map((x) => x.text), ['mine']);
  assert.deepEqual([d.letters_sent[0].to, d.letters_received[0].from], ['Friendly', 'Friendly']);
  assert.deepEqual(d.sanctions.map((x) => [x.kind, x.reason]), [['warn', 'caps']]);
  assert.equal(d.reports_about_you, 1);
  assert.equal(d.friends[0].name, 'Friendly');
  assert.equal(d.home_contents.length, 1);
  const text = JSON.stringify(d);
  for (const no of [o.heroId, o.userId, 'friendly@example.com', 'not mine', 'Bossadmin', 'secret reason', 'encrypted_password']) assert.ok(!text.includes(no), no);
  await p.call('export_my_data'); await p.call('export_my_data');
  await fails(p.call('export_my_data'), 'e_export_limit');
  await sql(`update public.data_exports set at = now() - interval '25 hours'`);
  await p.call('export_my_data');
  // Whoever is banned, or has no hero yet, may ask too.
  await ban(o, 'infinity');
  assert.equal((await o.call('export_my_data')).hero.name, 'Friendly');
  const n = await Player.create();
  assert.ok((await n.call('export_my_data')).account);
});

// ---- every table that names a hero has an answer ----
// 'own': goes with the hero (a foreign key with cascade). 'name': the row stays, the name goes. Anything new needs a decision:
// what hero_leaves() / farewell_run() do with it, whether export_my_data() shows it, and a line in docs/DEVELOPMENT.md.
const NOT_EXPORTED = {
  battles: 'fights', mail: 'letters', friends: 'friends', friend_requests: 'friend_requests_sent', hero_blocks: 'blocked', pvp_fights: 'duels', guild_members: 'guild', guild_requests: 'guild_requests',
  party_members: 'party_since', chat_messages: 'chat', guild_chat: 'chat', party_chat: 'chat', place_chat: 'chat', admin_chat: 'chat', home_book: 'chat', chat_sanctions: 'sanctions', chat_reports: 'reports_written', support_lines: 'support',
  error_reports: 'errors_reported', characters: 'hero', forge_gifts: 'gifts',
  // nothing that is not said elsewhere in the file, or gone within the hour
  parties: '', party_invites: '', guild_invites: '', party_fights: '', trades: '', home_sleeps: '', junk_stock: '', city_builds: '', site_clears: '', diplo_offers: '', guild_wars: '', sieges: '', lab_bots: '', admin_actions: '',
};
const LOOSE = {
  'call_counts.user_id': 'deleted', 'play_done.user_id': 'deleted', 'play_state.user_id': 'deleted', 'contacts.from_id': 'deleted', 'contacts.to_id': 'deleted', 'lab_bots.user_id': 'with the hero',
  'farewells.hero': 'gone in a minute', 'farewells.user_id': 'gone in a minute', 'ground_items.dropped_by': 'emptied', 'guild_upgrades.bought_by': 'emptied', 'inventory.maker_id': 'emptied',
  'pvp_fights.side_a': 'deleted', 'pvp_fights.side_b': 'deleted', 'sea_battles.ready': 'two days', 'sea_duels.ready': 'two days', 'leviathan_ships.crew': 'an id that means nothing',
  'characters.id': 'the hero', 'guilds.id': 'a guild', 'crowns.royal': 'a guild', 'guild_wars.peace_from': 'a guild', 'tr_content_list.id': 'a text', 'ladder_places.who': 'the hero or the guild of the same row, which takes it along',
};
test('a new column that names a hero needs a decision', async () => {
  const fk = await sql(`select k.conrelid::regclass::text t, a.attname c, k.confdeltype::text d from pg_constraint k join pg_attribute a on a.attrelid = k.conrelid and a.attnum = any(k.conkey)
     where k.contype = 'f' and k.confrelid = 'public.characters'::regclass and k.connamespace = 'public'::regnamespace`);
  assert.deepEqual(fk.filter((r) => !['c', 'n'].includes(r.d)), [], 'on delete cascade or set null, or nobody can leave');
  const parts = (await val(`select to_jsonb(public.export_tables())`));
  const shown = new Set(parts.map((x) => x[1]));
  assert.deepEqual([...new Set(fk.map((r) => r.t))].filter((t) => !shown.has(t) && !(t in NOT_EXPORTED)), [], 'add it to export_tables() or to NOT_EXPORTED');
  for (const [, t, c] of parts) assert.ok(fk.some((r) => r.t === t && r.c === c), `${t}.${c}`);
  const loose = (await sql(`select c.relname || '.' || a.attname n from pg_attribute a join pg_class c on c.oid = a.attrelid where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and a.attnum > 0
     and not a.attisdropped and a.atttypid::regtype::text in ('uuid', 'uuid[]') and not exists (select 1 from pg_constraint k where k.conrelid = c.oid and k.contype = 'f' and a.attnum = any(k.conkey))`)).map((r) => r.n);
  assert.deepEqual(loose.filter((n) => !(n in LOOSE)), [], 'an id without a foreign key: say what happens to it');
});
