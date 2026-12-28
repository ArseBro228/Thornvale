// The King's Night: one hour a week in which the Briar King gets up again and again, with a chest for whoever struck ten times.
// And how the king is told: only to those who look at him. Two requests at the same moment are in embers_queue.test.mjs.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const one = async (q, v = []) => Object.values((await sql(q, v))[0] ?? { x: undefined })[0];
const num = async (q, v = []) => Number(await one(q, v));
const tune = (o) => sql('update public.combat_tune t set val = x.val from jsonb_each_text($1::jsonb) j(k, v), lateral (select j.v::numeric as val) x where t.key = j.k', [JSON.stringify(o)]);
const near = (a, b, s = 1) => Math.abs(new Date(a) - new Date(b)) <= s * 1000;

/** The night begins so many minutes from now (or began, when negative) and lasts so long. */
async function night(inMin, mins = 60) {
  const [t] = await sql(`select extract(isodow from x)::int as d, extract(epoch from x::time) / 3600 as h from (select (now() + make_interval(secs => $1::numeric * 60)) at time zone 'Europe/Kyiv' as x) y`, [inMin]);
  await tune({ king_dow: t.d, king_from: t.h, king_mins: mins });
}
/** The night that is on ends now (or so many minutes ago). */
const over = (min = 0) => sql(`update public.king_nights set ends_at = now() - make_interval(mins => $1), starts_at = now() - make_interval(mins => $1 + 60) where paid_at is null`, [min]);
const tick = () => sql('select public.king_night_tick()');

async function hero(name, level = 30) {
  const p = await Player.create(name);
  await sql(`update public.characters set level = $2, side = 'varnholt', class = 'warden', gold = 1000, xp = 0 where id = $1`, [p.heroId, level]);
  return p;
}
async function strike(p) {
  await sql(`update public.characters set last_boss_hit = null where id = $1`, [p.heroId]);
  await sql('select public.set_hp($1, 1000000)', [p.heroId]);
  return p.call('attack_boss');
}
/** A strike that brings him down. */
async function fell(p) {
  await sql('update public.world_boss set hp = 1 where id = 1');
  const r = await strike(p);
  assert.equal(r.killed, true);
  return r;
}
/** Strikes of a hero as if they had been: before now, on his present or an earlier waking. */
const struck = (p, dmg, hits, { min = 0, gen = 0, night: n = 0 } = {}) => sql(`insert into public.boss_damage (generation, character_id, name, damage, hits, last_at, night)
  select generation - $4::int, $1, 'x', $2, $3, now() - make_interval(mins => $5), $6 from public.world_boss
  on conflict (generation, character_id) do update set damage = $2, hits = $3, last_at = excluded.last_at, night = $6`, [p.heroId, dmg, hits, gen, min, n]);
const clean = () => sql('delete from public.boss_damage where true');
const king = async () => (await sql('select * from public.world_boss where id = 1'))[0];
const nights = () => sql('select falls, rung_at, begun_at, ends_at, paid_at from public.king_nights k order by k.day');
const hits = async (p) => (await sql('select * from public.king_night_hits where character_id = $1', [p.heroId]))[0];
/** What the chat was told since this test began: a database made on a Saturday evening has rung its bells already. */
const chat = async (like) => num('select count(*) from public.chat_messages where created_at >= now() and body like $1', [like]);
const lines = async (p, like) => (await sql(`select body from public.adventure_log where character_id = $1 and body like $2 order by id`, [p.heroId, like])).map((r) => r.body);
const purse = async (p) => { const h = await p.hero(); return { gold: h.gold, xp: (await num(`select coalesce(sum(public.xp_to_next(l)), 0) from generate_series(1, $1::int - 1) l`, [h.level])) + h.xp }; };

// ---------------------------------------------------------------- when

test('the night of the week, by the clock of the court, through both changes of the clock', async () => {
  const at = async (t) => { const [r] = await sql('select day::text, starts_at, ends_at from public.king_night($1)', [t]); return r.day && [r.day, r.starts_at.toISOString(), r.ends_at.toISOString()].join(' '); };
  await tune({ king_dow: 6, king_from: 20, king_mins: 60 });
  const dec12 = '2026-12-12 2026-12-12T18:00:00.000Z 2026-12-12T19:00:00.000Z';
  assert.equal(await at('2026-12-06T23:00:00Z'), dec12, 'from Monday on: the coming Saturday');
  assert.equal(await at('2026-12-12T17:59:59Z'), dec12);
  assert.equal(await at('2026-12-12T18:59:59Z'), dec12, 'until its last second');
  assert.equal(await at('2026-12-12T19:00:00Z'), '2026-12-19 2026-12-19T18:00:00.000Z 2026-12-19T19:00:00.000Z');
  // Eight in the evening stays eight in the evening: the clock goes on in the night to 2027-03-28 and back in the night to 2027-10-31.
  assert.equal(await at('2027-03-27T12:00:00Z'), '2027-03-27 2027-03-27T18:00:00.000Z 2027-03-27T19:00:00.000Z');
  assert.equal(await at('2027-03-27T19:00:00Z'), '2027-04-03 2027-04-03T17:00:00.000Z 2027-04-03T18:00:00.000Z');
  assert.equal(await at('2027-10-30T12:00:00Z'), '2027-10-30 2027-10-30T17:00:00.000Z 2027-10-30T18:00:00.000Z');
  assert.equal(await at('2027-10-30T18:00:00Z'), '2027-11-06 2027-11-06T18:00:00.000Z 2027-11-06T19:00:00.000Z');
  // In the night of the change itself an hour is an hour.
  await tune({ king_dow: 7, king_from: 2.5 });
  assert.equal(await at('2027-03-28T01:00:00Z'), '2027-03-28 2027-03-28T00:30:00.000Z 2027-03-28T01:30:00.000Z');
  // Past midnight it is still Saturday's.
  await tune({ king_dow: 6, king_from: 23.5 });
  assert.equal(await at('2026-12-12T22:15:00Z'), '2026-12-12 2026-12-12T21:30:00.000Z 2026-12-12T22:30:00.000Z');
  await tune({ king_mins: 0 });
  assert.equal(await at('2026-12-12T18:30:00Z'), null, 'switched off');
  const p = await hero('Knoff');
  assert.equal((await p.call('boss_now')).night, null);
  assert.equal((await p.call('get_city_state')).king, null);
  await tick();
  assert.deepEqual(await nights(), []);
});

test('the page and the town know the time of this night or the next', async () => {
  const p = await hero('Knwhen');
  await night(90);
  const { starts_at: s, ends_at: e } = (await p.call('get_city_state')).king;
  assert.ok(near(s, Date.now() + 90 * 60e3, 30) && new Date(e) - new Date(s) === 3600e3, s);
  assert.equal((await p.call('boss_now')).night.starts_at, s);
});

test('the bells ring once, a quarter of an hour before, and not when it is too late for them', async () => {
  const bells = () => chat('The bells of every city ring%');
  await night(20); await tick();
  assert.equal(await bells(), 0);
  await night(14); await tick(); await tick();
  assert.equal(await bells(), 1);
  assert.equal((await nights())[0].begun_at, null);
  await sql('delete from public.king_nights where true');
  await night(5); await tick();
  assert.equal(await bells(), 1, 'the server was away: five minutes before, nobody is told of a quarter of an hour');
});

// ---------------------------------------------------------------- the hour

test('it begins once, by the minute or by the first strike, with a king that the strongest fells in a dozen strikes', async () => {
  await clean();
  const [a, b] = [await hero('Knbegina', 60), await hero('Knbeginb', 20)];
  await struck(a, 9000, 3, { gen: 1, min: 600 }); await struck(b, 5000, 10, { min: 600 });      // 3000 and 500 a strike
  await sql('update public.world_boss set max_hp = 900000, hp = 400000 where id = 1');
  await night(1); await tick();
  assert.equal(await num('select max_hp from public.world_boss'), 900000, 'not before its time');
  await night(-0.5); await tick(); await tick();
  let w = await king();
  assert.deepEqual([Number(w.max_hp), Number(w.hp)], [36000, 36000], 'twelve strikes of 3000');
  assert.equal(await chat(`The King's Night has begun%`), 1);
  assert.equal(await num('select damage from public.boss_damage where generation = (select generation from public.world_boss) and character_id = $1', [b.heroId]), 5000, 'what was done to him before counts');

  // The same by a strike, when the minute has not come yet.
  await sql('delete from public.king_nights where true');
  await sql('update public.world_boss set max_hp = 900000, hp = 400000 where id = 1');
  await strike(b); await tick();
  w = await king();
  assert.equal(Number(w.max_hp), 36000);
  assert.ok(Number(w.hp) < 36000);
  assert.equal(await chat(`The King's Night has begun%`), 2);
  assert.deepEqual((await nights()).map((n) => [n.falls, n.begun_at !== null, n.paid_at]), [[0, true, null]]);

  // Nobody struck him for days: he is small, so that whoever comes sees him fall.
  await sql('delete from public.king_nights where true'); await clean();
  await tick();
  assert.equal(await num('select max_hp from public.world_boss'), 1500);
});

test('every strike and every fall of the night is counted, and he rises with a dozen strikes of all who are there', async () => {
  await clean(); await night(-1);
  const [a, b, gone] = [await hero('Knfalla', 40), await hero('Knfallb', 25), await hero('Knfallc', 70)];
  await struck(gone, 90000, 10, { min: 30 });                       // struck him half an hour ago and went home
  const da = (await strike(a)).damage, db = (await strike(b)).damage;
  assert.deepEqual([(await hits(a)).hits, Number((await hits(a)).damage)], [1, da]);
  await fell(a);                                                    // a strike of one point: his average is made of both
  const one12 = Math.round(((da + 1) / 2 + db) * 12);
  assert.ok(Math.abs(await num('select max_hp from public.world_boss') - Math.max(1500, one12)) <= 1, `${one12}`);
  assert.deepEqual([(await nights())[0].falls, (await hits(a)).hits, (await hits(b)).hits], [1, 2, 1]);
  await fell(b);
  assert.equal((await nights())[0].falls, 2);
  assert.equal(await hits(gone), undefined);
});

test('the strikes of this night make him; what came in the days before weighs like five of them', async () => {
  await clean(); await night(-1); await tick();
  const [a, b] = [await hero('Knweigha', 40), await hero('Knweighb', 40)], strikes = async () => Math.round(await num(`select public.king_strikes('10 minutes')`));
  const tonight = async (p, dmg, n) => {
    await struck(p, dmg, n, { night: n });
    await sql(`insert into public.king_night_hits (day, character_id, hits, damage) select day, $1, $2, $3 from public.king_nights on conflict (day, character_id) do update set hits = $2, damage = $3`, [p.heroId, n, dmg]);
  };
  await struck(a, 30000, 300, { gen: 1, min: 600 });                // for days 100 a strike
  assert.equal(await strikes(), 0, 'who is not here does not count');
  await tonight(a, 10000, 5);                                       // tonight 2000
  assert.equal(await strikes(), (10000 + 500) / 10);
  await tonight(a, 90000, 45);
  assert.equal(await strikes(), (90000 + 500) / 50);
  await struck(b, 6000, 2, { gen: 1, min: 600 }); await tonight(b, 1000, 1);
  assert.equal(await strikes(), Math.round((90000 + 500) / 50 + (6000 + 1000) / 3), 'fewer than five weigh what they are');
});

test('a king who stood six minutes tires: what is left of him is cut, what was done to him is not', async () => {
  await clean(); await night(-20);
  const p = await hero('Kntired', 40);
  await strike(p);
  await struck(p, 3000, 3);                                          // 1000 a strike
  await sql(`update public.world_boss set max_hp = 50000, hp = 47000, spawned_at = now() - interval '5 minutes' where id = 1`);
  await sql(`update public.king_nights set begun_at = now() - interval '20 minutes' where true`);
  await tick();
  assert.equal(await num('select hp from public.world_boss'), 47000, 'not after five');
  await sql(`update public.world_boss set spawned_at = now() - interval '7 minutes' where id = 1`);
  await tick(); await tick();
  const w = await king();
  assert.deepEqual([Number(w.hp), Number(w.max_hp)], [4000, 7000]);
  // Nobody is there: he stands as he is.
  await sql(`update public.boss_damage set last_at = now() - interval '11 minutes' where true`);
  await sql('update public.world_boss set max_hp = 50000, hp = 47000 where id = 1');
  await tick();
  assert.equal(await num('select hp from public.world_boss'), 47000);
});

test('the certain piece goes to the hardest hitter, and round to another with the next fall', async () => {
  await clean(); await night(-1);
  const [a, b] = [await hero('Knsurea', 60), await hero('Knsureb', 15)], sure = async () => [(await hits(a)).sure, (await hits(b)).sure];
  const loot = async (p) => (await lines(p, 'Loot from the Briar King%')).length;
  await strike(a); await strike(b); await struck(a, 9000, 1); await struck(b, 10, 1);
  await fell(b);
  assert.deepEqual(await sure(), [true, false]);
  assert.ok(await loot(a) === 1);
  await strike(a); await strike(b); await struck(a, 9000, 1); await struck(b, 10, 1);
  const n = await loot(b);
  await fell(b);
  assert.deepEqual(await sure(), [true, true]);
  assert.ok(await loot(b) === n + 1);
  // On any other day it is the hardest hitter, always.
  await over(); await tick(); await tune({ king_mins: 0 });
  await strike(b); await struck(a, 9000, 1);
  const m = await loot(a);
  await fell(b);
  assert.equal(await loot(a), m + 1);
});

test('the crowd of one evening does not make the king of the next days', async () => {
  await clean();
  const p = await hero('Knnext', 60), health = () => num('select public.boss_health()');
  await struck(p, 100, 40, { night: 40 });
  assert.equal(await health(), 6000, 'as if nobody had struck him');
  await struck(p, 100, 41, { night: 40 });
  assert.equal(await health(), await num('select round(public.boss_strike(60) * public.boss_strikes(60))'));
  await night(-1); await clean(); await strike(p); await strike(p);
  assert.deepEqual(await sql('select hits, night from public.boss_damage'), [{ hits: 2, night: 2 }]);
});

// ---------------------------------------------------------------- the chest

test('ten strikes earn a chest, fuller with every fall; nine do not; it is given once', async () => {
  await clean(); await night(-1);
  const [a, b] = [await hero('Knchesta', 60), await hero('Knchestb', 60)];
  await strike(a); await strike(b);
  await sql('update public.king_night_hits set hits = 9 where true');
  let now = (await a.call('boss_now')).night;
  assert.deepEqual([now.hits, now.need, now.falls, now.gold, now.xp, now.piece, now.cipher, now.cipher_from], [9, 10, 0, 3650, 4840, 0.2, false, 3]);
  await strike(a);
  await sql('update public.king_nights set falls = 5 where true');
  now = (await a.call('boss_now')).night;
  assert.deepEqual([now.hits, now.falls, now.gold, now.xp, now.piece, now.cipher], [10, 5, 9125, 12100, 0.7, true]);

  await tune({ king_piece: 1 });
  await sql('delete from public.inventory where character_id = $1', [a.heroId]);
  const [pa, pb] = [await purse(a), await purse(b)];
  await over(); await tick();
  assert.deepEqual(await purse(a), { gold: pa.gold + 9125, xp: pa.xp + 12100 }, '25 fights in gold, two thirds of their XP');
  assert.deepEqual(await purse(b), pb, 'nine strikes');
  const bag = await sql(`select t.name, t.min_level from public.inventory i join public.item_templates t on t.id = i.item_id where character_id = $1`, [a.heroId]);
  assert.ok(bag.length === 1 && bag[0].min_level >= 55 && bag[0].min_level <= 60, JSON.stringify(bag));
  assert.equal(await num(`select qty from public.character_resources where character_id = $1 and resource_id = 'charter_1'`, [a.heroId]), 1);
  const [line] = await lines(a, `The King's Night is over%`);
  assert.match(line, /^The King's Night is over\. Your chest: 9125 gold, 12100 XP, .+, 1 Guild Cipher\.$/);
  assert.ok(line.includes(bag[0].name));
  assert.equal(await chat(`The King's Night is over. Falls of the King: 5. Chests carried home: 1.`), 1);

  await tick(); await sql('select public.king_chest_pay(day, character_id) from public.king_night_hits');
  await sql('update public.king_nights set paid_at = null where true'); await tick();
  assert.deepEqual(await purse(a), { gold: pa.gold + 9125, xp: pa.xp + 12100 }, 'once, whatever happens to the night');

  await tune({ king_mins: 0 });
  const past = (await a.call('boss_now')).past;
  assert.deepEqual([past.falls, past.hits, past.chest.gold, past.chest.xp, past.chest.cipher], [5, 10, 9125, 12100, 1]);
  assert.ok(past.chest.item.includes(bag[0].name));
  assert.deepEqual([(await b.call('boss_now')).past.hits, (await b.call('boss_now')).past.chest], [9, null]);
  await sql(`update public.king_nights set ends_at = now() - interval '7 days' where true`);
  assert.equal((await a.call('boss_now')).past, null, 'a week later it is old news');
});

test('a cipher that finds no room is paid in gold', async () => {
  await clean(); await night(-1); await tune({ king_piece: 0, king_piece_fall: 0 });
  const p = await hero('Knfull', 60);
  await strike(p);
  await sql('update public.king_nights set falls = 3 where true'); await sql('update public.king_night_hits set hits = 10 where true');
  await sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, 'ore_1', public.res_cap($1)) on conflict (character_id, resource_id) do update set qty = excluded.qty`, [p.heroId]);
  const before = await purse(p);
  await over(); await tick();
  assert.equal((await purse(p)).gold, before.gold + 6935 + 300);
  assert.deepEqual((await hits(p)).paid, { gold: 7235, xp: 9196, item: null, cipher: 0 });
  assert.deepEqual(await lines(p, `The King's Night is over%`), [`The King's Night is over. Your chest: 7235 gold, 9196 XP.`]);
});

test('after the hour a strike is one of any other day, even while the chests are not given out yet', async () => {
  await clean(); await night(-1);
  const p = await hero('Knafter', 60);
  await strike(p);
  await over();
  await fell(p);
  assert.deepEqual([(await hits(p)).hits, (await nights())[0].falls], [1, 0]);
  assert.equal(await num('select max_hp from public.world_boss'), await num('select public.boss_health()'), 'he rises as on any other day');
});

test('the chest has a bottom: after ten falls it holds no more', async () => {
  const chest = async (l, f) => { const [r] = await sql('select gold, xp, piece::float, cipher from public.king_chest($1, $2)', [l, f]); return [r.gold, r.xp, r.piece, r.cipher]; };
  assert.deepEqual(await chest(60, 0), [3650, 4840, 0.2, false]);
  assert.deepEqual(await chest(60, 3), [6935, 9196, 0.5, true]);
  assert.deepEqual(await chest(60, 10), [14600, 19360, 1, true]);
  assert.deepEqual(await chest(60, 50), [14600, 19360, 1, true]);
});

test('a night that ended while the server was away is paid when it is back', async () => {
  await clean(); await night(-1);
  const p = await hero('Knaway');
  await strike(p);
  await sql('update public.king_night_hits set hits = 12 where true');
  await over(3 * 24 * 60);
  assert.ok((await hits(p)).paid === null);
  await tick();
  assert.ok((await hits(p)).paid.gold > 0);
  assert.equal((await nights()).filter((n) => n.paid_at === null && n.ends_at < new Date()).length, 0);
});

test('a chest that fails takes no other with it, is reported, and is tried again', async () => {
  await clean(); await night(-1);
  const [a, b, c] = [await hero('Knfaila'), await hero('Knfailb'), await hero('Knfailc')];
  for (const p of [a, b, c]) await strike(p);
  await sql('update public.king_night_hits set hits = 10 where true');
  await sql(`create function public.fail_test() returns trigger language plpgsql as $$ begin raise exception 'the lid is stuck'; end $$`);
  await sql(`create trigger fail_test before update on public.king_night_hits for each row when (old.character_id = '${b.heroId}' and new.paid is not null) execute function public.fail_test()`);
  await over();
  const before = await purse(b);
  await sql(`select public.tick_part('king', 'select public.king_night_tick()')`);
  assert.deepEqual([(await hits(a)).paid !== null, (await hits(b)).paid, (await hits(c)).paid !== null], [true, null, true]);
  assert.deepEqual(await purse(b), before, 'nothing of it was given');
  assert.match(await one(`select last_error from public.tick_log where part = 'king'`), /lid is stuck/);
  await sql('drop trigger fail_test on public.king_night_hits');
  await sql(`select public.tick_part('king', 'select public.king_night_tick()')`);
  assert.ok((await hits(b)).paid.gold > 0);
  assert.equal(await num(`select fails from public.tick_log where part = 'king'`), 0);
  assert.equal(await chat(`The King's Night is over%`), 1, 'told once');
});

test('nobody came: nobody is told, and nothing is given', async () => {
  await clean(); await night(-1); await tick(); await over(); await tick();
  assert.equal(await chat(`The King's Night is over%`), 0);
  assert.ok((await nights())[0].paid_at);
});

test('a hero of the test lab strikes and earns no chest', async () => {
  await clean(); await night(-1);
  const bot = await hero('Knbot');
  await sql(`insert into public.lab_bots (character_id, user_id, n) values ($1, $2, 1)`, [bot.heroId, bot.userId]);
  for (let i = 0; i < 11; i++) await strike(bot);
  assert.equal(await hits(bot), undefined);
  const before = await purse(bot);
  await over(); await tick();
  assert.deepEqual(await purse(bot), before);
});

test('settings that move while it is on do not end it and do not begin a second one that day', async () => {
  await clean(); await night(-30);
  const p = await hero('Knmoved');
  await strike(p);
  await tune({ king_from: (await num(`select val from public.combat_tune where key = 'king_from'`)) - 5 });
  await strike(p);
  assert.equal((await hits(p)).hits, 2);
  assert.equal((await nights()).length, 1);
  await tune({ king_mins: 0 });
  await strike(p);
  assert.equal((await hits(p)).hits, 3, 'switched off: from the next one on');
});

// ---------------------------------------------------------------- how he is told and what the page shows

const ears = () => sql(`create table public.said_test (n serial, topic text, event text, d jsonb);
  create or replace function public.rt_send(p_topic text, p_event text, p_payload jsonb) returns void language sql security definer set search_path = public as
    $$ insert into public.said_test (topic, event, d) values (p_topic, p_event, p_payload) $$`);

test('strikes are told to those who look at him, once in two seconds at most, and a fall at once', async () => {
  await clean();
  const [a, b] = [await hero('Kntella', 60), await hero('Kntellb', 60)];
  await sql(`update public.world_boss set max_hp = 10000000, hp = 10000000, fitted_at = now(), told_at = 'epoch' where id = 1`);
  await ears();
  const ra = await strike(a); await strike(b); await strike(a);
  let said = await sql('select topic, event, d from public.said_test order by n');
  assert.deepEqual(said.map((s) => [s.topic, s.event]), [['tv:boss', 'boss']], 'three strikes, one message');
  const w = await king();
  assert.deepEqual(said[0].d, { hp: 10000000 - ra.damage, max_hp: 10000000, generation: w.generation, falls: null, all: ra.damage, rows: [{ character_id: a.heroId, name: 'Kntella', damage: ra.damage, hits: 1 }] });
  // Two seconds later the next strike brings what was not told.
  await sql(`update public.world_boss set told_at = clock_timestamp() - interval '2 seconds' where id = 1`);
  await strike(b);
  said = await sql('select d from public.said_test order by n');
  assert.equal(said.length, 2);
  assert.deepEqual(said[1].d.rows.map((r) => [r.name, r.hits]).sort(), [['Kntella', 2], ['Kntellb', 2]]);
  // He falls right after.
  await fell(a);
  said = await sql(`select d from public.said_test where topic = 'tv:boss' order by n`);
  assert.equal(said.length, 3);
  assert.deepEqual([said[2].d.generation, said[2].d.rows, said[2].d.hp === said[2].d.max_hp], [w.generation + 1, [], true]);
  assert.equal(await num(`select count(*) from public.said_test where topic = 'tv:world' and event <> 'chat'`), 0, 'nobody else hears of it but by the line in the chat');
});

test('whoever plays may listen to him', async () => {
  const p = await hero('Knlisten');
  assert.equal(await p.call('rt_can_listen', { p_topic: 'tv:boss' }), true);
  assert.equal(await p.call('rt_can_listen', { p_topic: 'tv:boss:1' }), false);
});

test('the page says what his fall would pay a hero now, and it pays that', async () => {
  await clean();
  const [a, b] = [await hero('Knpaya', 60), await hero('Knpayb', 12)];
  await sql('update public.world_boss set max_hp = 20000, hp = 20000, fitted_at = now() where id = 1');
  assert.equal((await a.call('boss_now')).mine, null, 'who did nothing gets nothing');
  await struck(a, 9000, 4); await struck(b, 1500, 6);
  await sql('update public.world_boss set hp = 1 where id = 1');
  const now = await a.call('boss_now');
  assert.deepEqual(now.board.map((r) => [r.character_id, r.damage, r.hits]), [[a.heroId, 9000, 4], [b.heroId, 1500, 6]]);
  assert.deepEqual([now.all, now.mine.damage, now.mine.hits, now.name], [10500, 9000, 4, 'Briar King']);
  // For one strike, and for all of it.
  assert.deepEqual([now.least, now.most], [[92, 726], [920, 7260]]);
  const r = await strike(b);
  assert.deepEqual(await lines(a, 'The Briar King has fallen%'), [`The Briar King has fallen! Your share: ${now.mine.xp} XP, ${now.mine.gold} gold.`]);
  assert.deepEqual([r.now.generation, r.now.board, r.now.mine], [now.generation + 1, [], null], 'the answer to a strike shows him as he is after it');
  assert.deepEqual(r.now, await b.call('boss_now'));
});

test('without a hero there is no page, and the inner functions and tables are not for players', async () => {
  const guest = await Player.create();
  assert.equal(await guest.call('boss_now'), null);
  const p = await hero('Knsneak');
  for (const [fn, a] of [['king_night_begin', {}], ['king_night_tick', {}], ['king_chest_pay', { p_day: '2026-12-12', cid: p.heroId }], ['king_night_strike', { cid: p.heroId, p_generation: 1, p_damage: 1, p_fell: true }], ['boss_tell', { p_now: true }], ['boss_top', { p_generation: 1 }]]) {
    await assert.rejects(p.call(fn, a), /permission denied/, fn);
  }
  for (const t of ['king_nights', 'king_night_hits']) for (const r of ['anon', 'authenticated']) {
    assert.equal(await one(`select has_table_privilege($1, $2, 'select, insert, update, delete')`, [r, 'public.' + t]), false);
  }
});

test('nights of two months ago are swept away with everything about them', async () => {
  const p = await hero('Knsweep');
  await sql(`insert into public.king_nights (day, starts_at, ends_at, paid_at) select (now() - n * interval '1 day')::date, now() - n * interval '1 day', now() - n * interval '1 day', now() from unnest(array[61, 59]) n`);
  await sql(`insert into public.king_night_hits (day, character_id, hits) select day, $1, 3 from public.king_nights`, [p.heroId]);
  await sql('select public.retention_sweep()');
  assert.equal((await nights()).length, 1);
  assert.equal(await num('select count(*) from public.king_night_hits'), 1);
});
