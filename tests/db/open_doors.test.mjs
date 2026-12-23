// v0.37.3 "Open Doors": guests, the guest book, the Guest room, the finest houses, workshops open to others, Home Street in the cities of guilds.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { db, useDb, Player, GameError, sql } from './helpers.mjs';

useDb();

const CITY = 'rimeholt';
const code = (e) => { assert.ok(e instanceof GameError, String(e)); return JSON.parse(e.details ?? '{}').k; };
const fails = (promise, k) => assert.rejects(promise, (e) => { assert.equal(code(e), k, e.message); return true; });
const one = async (q, a) => (await sql(q, a))[0];

/** A hero in a city: on Home Street ('homes') or on Craftsmen's Row ('plots'). */
async function hero(name, spot = 'homes', gold = 100000) {
  const p = await Player.create(name);
  await p.moveTo(CITY);
  await stand(p, spot);
  await sql(`update public.characters set gold = $2 where id = $1`, [p.heroId, gold]);
  return p;
}
const stand = (p, spot, city = CITY) => sql(`update public.characters set city_spot = $2 where id = $1`, [p.heroId, `${city}_${spot}`]);
/** A hero with a house in the city. */
async function owner(name, { size = 1, door = 'friends' } = {}) {
  const p = await hero(name);
  p.home = Number((await one(`insert into public.homes (owner_id, city, size, paid, door) values ($1, $2, $3, 3000, $4) returning id`, [p.heroId, CITY, size, door])).id);
  return p;
}
const room = (p, kind, level = 1) => sql(`insert into public.home_rooms (home_id, kind, level) values ($1, $2, $3) on conflict (home_id, kind) do update set level = excluded.level`, [p.home, kind, level]);
const friends = async (a, b) => { await sql(`insert into public.friends (owner, friend) values ($1, $2), ($2, $1) on conflict do nothing`, [a.heroId, b.heroId]); };
async function guild(name, tag, ...members) {
  const { id } = await one(`insert into public.guilds (name, tag) values ($1, $2) returning id`, [name, tag]);
  for (const [i, m] of members.entries()) await sql(`insert into public.guild_members (character_id, guild_id, rank) values ($1, $2, $3)`, [m.heroId, id, i ? 'member' : 'leader']);
  return id;
}
const gold = async (p) => Number((await p.hero()).gold);
const state = (p) => p.call('homes_state');
const look = (p, o) => p.call('home_look', { p_home: o.home });
const give = async (p, mats) => { for (const [k, v] of Object.entries(mats)) await sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, $2, $3) on conflict (character_id, resource_id) do update set qty = excluded.qty`, [p.heroId, k, v]); };
const shop = (p, station, grade, to = 'nobody', pct = 0.5) => sql(`insert into public.home_shops (owner_id, city, station, grade, open_to, open_pct) values ($1, $2, $3, $4, $5, $6)`, [p.heroId, CITY, station, grade, to, pct]);
const till = async (p, station) => { const r = await one(`select till, earned from public.home_shops where owner_id = $1 and station = $2`, [p.heroId, station]); return [Number(r.till), Number(r.earned)]; };
const endJob = async (p) => {
  await sql(`update public.characters set action_started_at = now() - interval '1 day', action_ends_at = now() - interval '1 second' where id = $1`, [p.heroId]);
  await sql(`select set_config('request.jwt.claim.sub', $1, true)`, [p.userId]);
  await sql('select public.craft_finish($1)', [p.heroId]);
  return (await p.hero()).craft_last;
};
const logs = async (p) => (await sql(`select body from public.adventure_log where character_id = $1 order by id desc limit 5`, [p.heroId])).map((r) => r.body).join('\n');

test('the owner decides who may come in: nobody, friends, the guild or everybody', async () => {
  const o = await owner('Hostess'), f = await hero('Pal'), g = await hero('Mate'), x = await hero('Stranger');
  await friends(o, f); await guild('Open Door Club', 'ODC', o, g);
  const seen = async () => { const r = []; for (const p of [f, g, x]) r.push((await p.call('home_street')).finest.some((h) => Number(h.id) === o.home)); return r; };
  assert.equal((await state(o)).home.door, 'friends', 'friends at first');
  assert.deepEqual(await seen(), [true, false, false]);
  assert.equal((await look(f, o)).owner.name, 'Hostess');
  await fails(look(g, o), 'e_door_closed');
  await o.call('home_door', { p_door: 'guild' });
  assert.deepEqual(await seen(), [true, true, false]);
  await o.call('home_door', { p_door: 'all' });
  assert.deepEqual(await seen(), [true, true, true]);
  // someone the owner has blocked stays outside
  await sql(`insert into public.hero_blocks (owner, blocked) values ($1, $2)`, [o.heroId, x.heroId]);
  await fails(look(x, o), 'e_door_closed');
  await o.call('home_door', { p_door: 'nobody' });
  assert.deepEqual(await seen(), [false, false, false]);
  assert.equal((await look(o, o)).mine, true, 'the owner always sees it');
  await fails(o.call('home_door', { p_door: 'cats' }), 'e_door_choice');
  await fails(x.call('home_door', { p_door: 'all' }), 'e_home_none');
  // only from inside the same city
  await o.call('home_door', { p_door: 'all' });
  await f.moveTo('ashcross');
  await fails(look(f, o), 'e_door_closed');
});

test('a guest sees the rooms and the trophies, but not the chest', async () => {
  const o = await owner('Collector', { size: 4, door: 'all' }), x = await hero('Looker');
  await room(o, 'kitchen', 2); await room(o, 'trophies', 1);
  await sql(`insert into public.home_rooms (home_id, kind, level, ready_at) values ($1, 'study', 1, now() + interval '5 minutes')`, [o.home]);
  const [b] = await sql(`select id, name from public.monsters where kind = 'boss' order by level limit 1`);
  await sql(`insert into public.home_trophies (home_id, monster_id) values ($1, $2)`, [o.home, b.id]);
  const v = await look(x, o);
  assert.deepEqual(v.rooms.map((r) => [r.kind, r.level]), [['kitchen', 2], ['trophies', 1]], 'a room that is still being built is not shown');
  assert.deepEqual(v.trophies.map((t) => t.name), [b.name]);
  assert.equal(v.guests, null); assert.deepEqual(v.book, []); assert.equal(v.mine, false);
  assert.ok(!JSON.stringify(v).includes('items'));
  assert.equal(v.renown, 10 * 4 + 5 * 3 + 1);
});

test('the finest houses of a city are listed by what is in them and by their guests', async () => {
  const a = await owner('Plain', { size: 2, door: 'all' }), b = await owner('Fancy', { size: 2, door: 'all' }), x = await hero('Judge');
  await room(b, 'garden', 1);
  const list = async () => (await x.call('home_street')).finest.filter((h) => [a.home, b.home].includes(Number(h.id))).map((h) => [h.owner, h.renown]);
  assert.deepEqual(await list(), [['Fancy', 25], ['Plain', 20]]);
  for (let i = 0; i < 3; i++) { const g = await hero(`Fan${'abc'[i]}`); await g.call('home_sign', { p_home: a.home, p_body: 'Lovely curtains' }); }
  assert.deepEqual(await list(), [['Plain', 26], ['Fancy', 25]]);
  await friends(x, b);
  assert.deepEqual((await x.call('home_street')).close.map((h) => h.owner), ['Fancy']);
});

test('the guest book: one line for each guest, with the manners of the chats', async () => {
  const o = await owner('Bookkeeper', { door: 'all' }), g = await hero('Poet'), x = await hero('Critic');
  const calm = (p) => sql(`update public.characters set last_chat_at = null where id = $1`, [p.heroId]);
  await fails(g.call('home_sign', { p_home: o.home, p_body: '   ' }), 'e_book_length');
  await fails(g.call('home_sign', { p_home: o.home, p_body: 'x'.repeat(141) }), 'e_book_length');
  await fails(o.call('home_sign', { p_home: o.home, p_body: 'I like it here' }), 'e_door_own');
  await g.call('home_sign', { p_home: o.home, p_body: '  A  fine\n chimney ' });
  assert.match(await logs(o), /Poet left a line in the guest book of your house in Rimeholt/);
  await fails(g.call('home_sign', { p_home: o.home, p_body: 'Again' }), 'e_slow_down_little');
  await calm(g);
  await g.call('home_sign', { p_home: o.home, p_body: 'A fine chimney, and good soup' });
  let v = await look(x, o);
  assert.deepEqual(v.book.map((b) => [b.author, b.body, b.mine]), [['Poet', 'A fine chimney, and good soup', false]]);
  assert.equal((await state(o)).home.book.length, 1);
  // others cannot take it out, the owner and the writer can
  await fails(x.call('home_unsign', { p_id: v.book[0].id }), 'e_report_message_gone');
  await o.call('home_unsign', { p_id: v.book[0].id });
  assert.deepEqual((await look(x, o)).book, []);
  await calm(g); await g.call('home_sign', { p_home: o.home, p_body: 'Third try' });
  await g.call('home_unsign', { p_id: (await look(g, o)).book[0].id });
  // the word filter and the mute work here too
  await sql(`insert into public.chat_filter (word, added_by) values ('turnip', 'test')`);
  await calm(g); await g.call('home_sign', { p_home: o.home, p_body: 'You turnip' });
  assert.equal((await look(g, o)).book[0].body, 'You ******');
  await sql(`update public.characters set muted_until = now() + interval '1 hour', last_chat_at = null where id = $1`, [g.heroId]);
  await fails(g.call('home_sign', { p_home: o.home, p_body: 'Let me speak' }), 'e_muted_for_min');
});

test('a line in a guest book can be reported, and an admin can delete it or everything a hero wrote', async () => {
  const o = await owner('Victim', { door: 'all' }), g = await hero('Rude'), x = await hero('Witness');
  const boss = await Player.create('Overseer'); await sql(`insert into public.admins (user_id) values ($1)`, [boss.userId]);
  await g.call('home_sign', { p_home: o.home, p_body: 'Bad words' });
  const id = (await look(o, o)).book[0].id;
  await fails(g.call('report_chat', { p_channel: 'book', p_id: id, p_reason: 'me' }), 'e_report_self');
  await x.call('report_chat', { p_channel: 'book', p_id: id, p_reason: 'rude' });
  assert.equal((await boss.call('admin_mod_reports', { p_status: 'open' })).some((r) => r.channel === 'book' && r.body === 'Bad words'), true);
  assert.equal((await boss.call('admin_mod_hero', { p_char: g.heroId })).lines.some((l) => l.channel === 'book'), true);
  await boss.call('admin_mod_delete', { p_channel: 'book', p_id: id });
  assert.deepEqual((await look(o, o)).book, []);
  await sql(`update public.characters set last_chat_at = null where id = $1`, [g.heroId]);
  await g.call('home_sign', { p_home: o.home, p_body: 'Worse words' });
  assert.equal((await one(`select public.chat_purge($1, 24) n`, [g.heroId])).n, 1);
  // a closed door: nobody outside can report what is behind it
  await o.call('home_door', { p_door: 'nobody' });
  await sql(`insert into public.home_book (home_id, guest_id, author, body) values ($1, $2, 'Rude', 'Hidden')`, [o.home, g.heroId]);
  await fails(x.call('report_chat', { p_channel: 'book', p_id: (await look(o, o)).book[0].id, p_reason: 'x' }), 'e_report_message_gone');
});

test('a night in the Guest room: health, mana and Rested, for as many guests a day as it has beds', async () => {
  const o = await owner('Innkeeper', { door: 'all' }), a = await hero('Aguest'), b = await hero('Bguest'), c = await hero('Cguest');
  await fails(a.call('home_guest_sleep', { p_home: o.home }), 'e_room_none');
  await room(o, 'guests', 1);
  await sql(`update public.characters set hp = 1, mana = 0, hp_updated_at = now(), mana_updated_at = now() where id = $1`, [a.heroId]);
  await a.call('home_guest_sleep', { p_home: o.home });
  const h = await a.hero();
  const { max_hp } = await one(`select max_hp from public.char_stats($1)`, [a.heroId]);
  assert.equal(h.hp, max_hp); assert.equal(Number(h.rested_pct), 0.08);
  assert.match(await logs(a), /You sleep in the Guest room of Innkeeper\. For 12 hours you learn 8% more/);
  assert.match(await logs(o), /Aguest slept in the Guest room of your house in Rimeholt/);
  await a.call('home_guest_sleep', { p_home: o.home });   // the same guest takes no second bed
  await b.call('home_guest_sleep', { p_home: o.home });
  assert.deepEqual((await look(c, o)).guests, { rest: 0.08, beds: 2, taken: 2, mine: false });
  await fails(c.call('home_guest_sleep', { p_home: o.home }), 'e_guest_full');
  await sql(`update public.home_sleeps set at = now() - interval '21 hours' where home_id = $1`, [o.home]);
  await c.call('home_guest_sleep', { p_home: o.home });
  assert.equal((await look(c, o)).guests.mine, true);
  await fails(o.call('home_guest_sleep', { p_home: o.home }), 'e_door_own');
  // a better rest from one's own bed stays, but health still comes back
  await sql(`update public.characters set hp = 1, rested_pct = 0.2, rested_work = 0.1, rested_until = now() + interval '3 hours' where id = $1`, [c.heroId]);
  await c.call('home_guest_sleep', { p_home: o.home });
  const r = await c.hero();
  assert.deepEqual([Number(r.rested_pct), Number(r.rested_work)], [0.2, 0.1]); assert.ok(r.hp > 1);
  assert.ok(new Date(r.rested_until) - Date.now() < 4 * 3600e3);
  await stand(b, 'plots');
  await fails(b.call('home_guest_sleep', { p_home: o.home }), 'e_walk_first');
});

test('the Guest room is a room like the others', async () => {
  const o = await owner('Host', { size: 5 });
  await give(o, { plank_2: 40, leather_2: 15 });
  assert.equal(await o.call('home_room_build', { p_kind: 'guests' }), 1);
  assert.deepEqual((await state(o)).rooms.map((r) => r.kind), ['cellar', 'kitchen', 'garden', 'study', 'trophies', 'guests']);
  assert.equal((await look(o, o)).guests, null, 'not before the builders are done');
});

const recipe = (station) => one(`select r.id, r.gold, r.inputs, r.prof, r.prof_level from public.recipes r join public.item_templates t on t.id = r.out_id
  where r.station = $1 and r.out_kind = 'item' and r.kind not in ('ammo', 'tool') and r.tier = 1 and r.gold > 3 order by r.gold desc, r.id limit 1`, [station]);

test('a guest works in another hero\'s workshop at its grade and pays the owner\'s price into the till', async () => {
  const o = await hero('Smith', 'plots'), g = await hero('Client', 'plots'), r = await recipe('melee');
  await shop(o, 'melee', 5);
  assert.deepEqual(await g.call('shops_open'), []);
  await fails(g.call('shop_enter', { p_owner: o.heroId }), 'e_door_closed');
  await fails(o.call('shop_open', { p_station: 'arcane', p_to: 'all', p_pct: 0.5 }), 'e_shop_none');
  await fails(o.call('shop_open', { p_station: 'melee', p_to: 'all', p_pct: 3 }), 'e_door_choice');
  await o.call('shop_open', { p_station: 'melee', p_to: 'all', p_pct: 0.5 });
  assert.deepEqual((await g.call('shops_open')).map((s) => [s.name, s.station, s.grade, s.pct]), [['Smith', 'melee', 5, 0.5]]);
  assert.deepEqual(await o.call('shops_open'), [], 'one\'s own is not in the list');
  await fails(g.call('craft', { p_recipe: r.id }), 'e_shop_none');
  await g.call('shop_enter', { p_owner: o.heroId });
  assert.deepEqual((await state(g)).host, { id: o.heroId, name: 'Smith', shops: [{ station: 'melee', grade: 5, pct: 0.5 }] });
  assert.equal((await one(`select public.own_shop_grade($1, 'melee') g`, [g.heroId])).g, 5);
  await give(g, Object.fromEntries(Object.entries(r.inputs).map(([k, v]) => [k, v * 4])));
  const before = await gold(g), price = Math.ceil(r.gold * 0.5) * 2;
  await g.call('craft', { p_recipe: r.id, p_times: 2 });
  // the owner closes the door and raises the price: what was agreed at the start still holds
  await o.call('shop_open', { p_station: 'melee', p_to: 'nobody', p_pct: 2 });
  const last = await endJob(g);
  assert.equal(last.error, undefined); assert.equal(last.n, 2);
  assert.equal(before - await gold(g), price);
  assert.deepEqual(await till(o, 'melee'), [price, price]);
  await fails(g.call('craft', { p_recipe: r.id }), 'e_shop_none');
  assert.equal((await one(`select current_setting('tv.shop_job', true) s`)).s, '', 'nothing left behind');
  // the owner empties the till
  const own = await gold(o);
  assert.equal((await state(o)).shops[0].till, price);
  assert.equal(Number(await o.call('shop_till')), price);
  assert.equal(await gold(o), own + price);
  await fails(o.call('shop_till'), 'e_till_empty');
  assert.deepEqual(await till(o, 'melee'), [0, price]);
});

test('for friends for nothing; a weak workshop makes no strong patterns; walking away is leaving', async () => {
  const o = await hero('Kind', 'plots'), g = await hero('Buddy', 'plots'), x = await hero('Other', 'plots'), r = await recipe('melee');
  await shop(o, 'melee', 1, 'friends', 0); await friends(o, g);
  assert.deepEqual(await x.call('shops_open'), []);
  await g.call('shop_enter', { p_owner: o.heroId });
  await give(g, r.inputs);
  const before = await gold(g);
  await g.call('craft', { p_recipe: r.id }); await endJob(g);
  assert.equal(await gold(g), before); assert.deepEqual(await till(o, 'melee'), [0, 0]);
  const hard = await one(`select id from public.recipes where station = 'melee' and tier = 9 order by id limit 1`);
  await fails(g.call('craft', { p_recipe: hard.id }), 'e_shop_grade');
  await stand(g, 'homes');
  assert.equal((await g.hero()).shop_host, null);
  await stand(g, 'plots');
  assert.equal((await state(g)).host, null);
  // back out on foot, and one's own workshop is one's own again
  await shop(g, 'melee', 2);
  await g.call('shop_enter', { p_owner: o.heroId });
  assert.equal((await one(`select public.own_shop_grade($1, 'melee') g`, [g.heroId])).g, 1);
  await g.call('shop_enter', { p_owner: null });
  assert.equal((await one(`select public.own_shop_grade($1, 'melee') g`, [g.heroId])).g, 2);
  assert.equal(Number((await one(`select public.shop_pct($1, 'melee') p`, [g.heroId])).p), 0);
  await stand(g, 'homes');
  assert.equal(Number((await one(`select public.shop_pct($1, 'melee') p`, [g.heroId])).p), 1);
});

test('tempering a finished piece as a guest pays the owner too', async () => {
  const o = await hero('Temperer', 'plots'), g = await hero('Bringer', 'plots');
  await shop(o, 'melee', 5, 'all', 1.5);
  await g.call('shop_enter', { p_owner: o.heroId });
  const t = await one(`select t.id, public.temper_fee(t) fee, public.temper_units(t) units from public.item_templates t join public.recipes r on r.out_id = t.id and r.station = 'melee' where t.slot = 'weapon' and t.min_level between 5 and 9 order by t.id limit 1`);
  const m = await one(`select x.id from public.tempers x join public.resources r on r.id = x.id where r.kind = 'ingot' and r.tier = 1 limit 1`);
  const { id } = await one(`insert into public.inventory (character_id, item_id) values ($1, $2) returning id`, [g.heroId, t.id]);
  await give(g, { [m.id]: t.units });
  const before = await gold(g), fee = Math.ceil(t.fee * 1.5);
  await g.call('temper_item', { p_inv: Number(id), p_temper: m.id, p_station: 'melee' });
  assert.equal(before - await gold(g), fee);
  assert.deepEqual(await till(o, 'melee'), [fee, fee]);
});

test('at the city\'s own bench nothing has changed', async () => {
  const p = await hero('Citizen', 'homes'), r = await recipe('melee');
  await sql(`update public.characters set city_spot = (select id from public.city_spots where city = $2 and station = 'melee') where id = $1`, [p.heroId, CITY]);
  await give(p, r.inputs);
  const before = await gold(p);
  await p.call('craft', { p_recipe: r.id });
  assert.equal((await p.hero()).craft_job.shop, null);
  await endJob(p);
  assert.equal(before - await gold(p), r.gold);
});

/** A guild with a city of its own. */
async function guildCity(name, tag, ...members) {
  const gid = await guild(name, tag, ...members);
  const { id: region } = await one(`select r.id from public.regions r where r.contestable and not r.water and r.owner_kind is distinct from 'guild' and exists (select 1 from public.zones z where z.region = r.id) order by r.id limit 1`);
  const { id } = await one(`insert into public.settlements (region, guild_id, type, name, x, y) select $1, $2, 'city', $3, r.x + 0.2, r.y from public.regions r where r.id = $1 returning id`, [region, gid, name]);
  const { zone } = await one(`select zone from public.settlements where id = $1`, [id]);
  await sql(`select public.city_make_town(s) from public.settlements s where id = $1`, [id]);
  return { gid, id: Number(id), zone };
}

test('a guild builds Home Street in its city, and a fifth of what is paid there goes to the city', async () => {
  const boss = await Player.create('Guildlord'), p = await Player.create('Settler');
  const c = await guildCity('Hearthkeepers', 'HKP', boss);
  assert.equal((await one(`select count(*)::int n from public.city_facilities where id = 'homes' and not leader`)).n, 1);
  await sql(`insert into public.city_builds (settlement_id, facility, started_by) values ($1, 'homes', $2)`, [c.id, boss.heroId]);
  await sql(`select public.city_build_finish(b) from public.city_builds b where settlement_id = $1`, [c.id]);
  assert.deepEqual((await sql(`select id, kind from public.city_spots where city = $1 and kind in ('homes', 'plots') order by id`, [c.zone])).map((r) => [r.id, r.kind]), [[`c${c.id}_homes`, 'homes'], [`c${c.id}_plots`, 'plots']]);
  await p.moveTo(c.zone);
  await sql(`update public.characters set city_spot = $2, gold = 10000 where id = $1`, [p.heroId, `c${c.id}_homes`]);
  const stash = async () => Number((await one(`select stash from public.settlements where id = $1`, [c.id])).stash), s0 = await stash();
  await p.call('home_buy');
  assert.equal(await gold(p), 7000); assert.equal(await stash(), s0 + 600);
  await sql(`insert into public.home_goods (home_id, resource_id, qty) select id, 'ore_1', 77 from public.homes where owner_id = $1`, [p.heroId]);
  await sql(`insert into public.home_shops (owner_id, city, station, grade) values ($1, $2, 'melee', 3)`, [p.heroId, c.zone]);
  await sql(`update public.characters set city_spot = $2 where id = $1`, [p.heroId, `c${c.id}_plots`]);
  assert.equal((await one(`select public.own_shop_grade($1, 'melee') g`, [p.heroId])).g, 3);
  // the city falls: the house and the workshop move to a city of the world, with everything in them
  await sql(`update public.characters set location = 'mossy_hollow' where location = $1`, [c.zone]);
  await sql(`delete from public.settlements where id = $1`, [c.id]);
  const h = await one(`select h.city, z.settlement, g.qty from public.homes h join public.zones z on z.id = h.city join public.home_goods g on g.home_id = h.id where h.owner_id = $1`, [p.heroId]);
  assert.equal(h.settlement, null); assert.notEqual(h.city, c.zone); assert.equal(h.qty, 77);
  const s = await one(`select city, grade from public.home_shops where owner_id = $1`, [p.heroId]);
  assert.deepEqual([s.city, s.grade], [h.city, 3], 'both to the nearest city');
  assert.match(await logs(p), /Your house now stands in .+, with everything in it/);
});

test('nobody can call the helpers', async () => {
  const p = await hero('Hacker');
  for (const f of [`lets_in('${p.heroId}', 'all', '${p.heroId}')`, `shop_earn('${p.heroId}', 'melee', 100)`, `shop_pct('${p.heroId}', 'melee')`]) {
    await db.query('savepoint h'); await db.query('set local role authenticated');
    await assert.rejects(db.query(`select public.${f}`), /permission denied/);
    await db.query('rollback to savepoint h');
  }
});
