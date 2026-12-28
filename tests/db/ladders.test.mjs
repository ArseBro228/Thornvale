// v0338: the Hall of Names: four ladders of fifty (this week, level, duels, guilds), worked out at most every ten minutes.
import { after, before, test } from 'node:test';
import assert from 'node:assert/strict';
import pg from 'pg';
import { useDb, Player, sql } from './helpers.mjs';

// Heroes of other test files stay out of these ladders, and come back afterwards (before useDb() lets go of the database).
const AWAY = '2099-01-01T00:00:00Z';
after(() => sql(`update public.characters set banned_until = null where banned_until = $1`, [AWAY]));
useDb();

const one = async (q, v = []) => Object.values((await sql(q, v))[0] ?? { x: undefined })[0];
const look = (p, kind) => p.call('ladder', { p_kind: kind });
const names = (l) => l.rows.map((r) => r.hero_name ?? r.guild_name);
const full = async (level) => Number(await one('select public.xp_to_next($1)', [level]));
const win = (level) => level * 12 + 6;   // what a win at one's own level gives
const old = (minutes = 11) => sql(`update public.ladders set at = now() - make_interval(mins => $1) where true`, [minutes]);

before(() => sql(`update public.characters set banned_until = $1 where banned_until is null`, [AWAY]));

async function hero(name, level, xp = 0) {
  const p = await Player.create(name);
  await stands(p, level, xp);
  return p;
}
const stands = (p, level, xp, over = 0) => sql(`update public.characters set level = $2, xp = $3, xp_over = $4, class = 'warden' where id = $1`, [p.heroId, level, xp, over]);
/** They came on this day (0 = this Monday, -3 = the Friday before) and stood there. */
const came = (p, day, level, xp) => sql(`insert into public.hero_days (day, character_id, level, xp) values (public.ladder_week() + $2::int, $1, $3, $4)
  on conflict (day, character_id) do update set level = excluded.level, xp = excluded.xp`, [p.heroId, day, level, xp]);

test('the week counts wins at the hero\'s own level: level 12 can stand before level 70', async () => {
  const small = await hero('Upstart', 13, 5 * win(13)), big = await hero('Giant', 70, 100000 + 100 * win(70));
  await came(small, 0, 12, 0); await came(big, 0, 70, 100000);
  await old();
  const l = await look(small, 'week');
  assert.deepEqual(names(l), ['Upstart', 'Giant']);
  const whole = Math.floor(await full(12) / win(12) + 5 + 1e-6);
  assert.ok(whole > 100);
  assert.deepEqual(l.rows.map((r) => r.v), [whole, 100]);
  assert.deepEqual(l.me, { hero_name: 'Upstart', class: 'warden', level: 13, v: whole, place: 1 });
  assert.equal(l.n, 2);
  assert.equal(new Date(l.ends_at) - Date.parse(`${await one(`select public.ladder_week()::text`)}T00:00:00Z`), 7 * 864e5);
});

test('whoever comes for the first time on Wednesday counts from there, and what was won the week before is not in it', async () => {
  const p = await hero('Midweek', 20, 5000 + 30 * win(20));
  await came(p, -3, 18, 0); await came(p, 2, 20, 5000); await came(p, 4, 20, 5000 + 10 * win(20));
  await old();
  assert.equal((await look(p, 'week')).me.v, 30);
});

test('no line under one win, but one\'s own line is always there', async () => {
  const p = await hero('Dozer', 20, 100), q = await hero('Neverhere', 20, 100);
  await came(p, 0, 20, 0);
  await old();
  const l = await look(p, 'week');
  assert.deepEqual(l.rows, []);
  assert.deepEqual(l.me, { hero_name: 'Dozer', class: 'warden', level: 20, v: 0 });
  assert.equal((await look(q, 'week')).me.v, undefined, 'nobody has seen them come yet');
});

test('past the highest level experience is counted, and nothing else happens', async () => {
  const top = await full(70);
  const p = await hero('Summit', 70, top - 100);
  const give = (n) => sql('select public.give_xp($1, $2)', [p.heroId, n]);
  const { stat_points: points } = await p.hero();
  await give(1000);
  let h = await p.hero();
  const more = Number(h.xp_over);
  assert.ok(more >= 900, `${more}`);
  assert.deepEqual([h.level, h.xp, h.stat_points], [70, top, points]);
  await give(1000);
  h = await p.hero();
  assert.equal(Number(h.xp_over), 2 * more + 100, 'all of it');
  assert.equal(h.xp, top);
  // the last level is reached with something left over
  await stands(p, 69, await full(69) - 1);
  await give(top + 5000);
  h = await p.hero();
  assert.equal(h.level, 70);
  assert.equal(h.xp, top);
  assert.ok(Number(h.xp_over) > 0);
  // and it counts in the week and among those at the top
  const q = await hero('Newcomer', 70, top);
  await came(p, 0, 70, top); await stands(p, 70, top, 40 * win(70));
  await old();
  assert.equal((await look(p, 'week')).me.v, 40);
  const l = await look(q, 'level');
  assert.deepEqual(names(l).slice(0, 2), ['Summit', 'Newcomer']);
  assert.deepEqual(l.rows.slice(0, 2).map((r) => [r.v, r.x]), [[70, Math.floor(100 * (top + 40 * win(70)) / top)], [70, 100]], 'the way through the level, in percent');
  assert.deepEqual([l.me.v, l.me.x, l.me.place], [70, 100, 2]);
});

test('a visit writes down where the hero stands', async () => {
  const p = await hero('Visitor', 70, 1234);
  await sql('update public.characters set xp_over = 1000 where id = $1', [p.heroId]);
  await sql('delete from public.hero_visits where character_id = $1', [p.heroId]);
  await sql('delete from public.hero_days where character_id = $1', [p.heroId]);
  await p.call('sync');
  const [d] = await sql('select level, xp from public.hero_days where character_id = $1', [p.heroId]);
  assert.deepEqual([d.level, Number(d.xp)], [70, 2234]);
});

/** As if the week had begun this many hours ago, whatever day it is. */
const weekBegan = (hours) => sql(`create or replace function public.ladder_week_at() returns timestamptz language plpgsql stable set search_path to 'public' as $f$ begin return now() - interval '${hours} hours'; end $f$`);
const days = (p) => sql('select level, xp::float8 xp from public.hero_days where character_id = $1 order by day', [p.heroId]);
/** A hero of level 30 whose Auto-Battle nobody has looked at for so many hours, and who has not been here since. */
async function away(name, hours) {
  const p = await hero(name, 30);
  await sql(`update public.characters set str = 900, vit = 900, agi = 400 where id = $1`, [p.heroId]);
  const [m] = await sql(`select m.id, m.zone_id from public.monsters m join public.zones z on z.id = m.zone_id
    where m.kind = 'normal' and m.level between 24 and 27 and z.dungeon is null and cardinality(m.tricks) = 0 and m.pack_max = 0 order by m.level, m.id limit 1`);
  await p.moveTo(m.zone_id);
  await sql(`insert into public.monster_records (character_id, monster_id, kills) values ($1, $2, 500)`, [p.heroId, m.id]);
  await sql('select public.set_hp($1, 1000000)', [p.heroId]);
  await p.call('start_auto', { p_monster: m.id });
  await sql(`update public.characters set action_ends_at = now() - make_interval(hours => $2) where id = $1`, [p.heroId, hours]);
  await sql('delete from public.hero_visits where character_id = $1', [p.heroId]);
  await sql('delete from public.hero_days where character_id = $1', [p.heroId]);
  return p;
}
/** Asks until everything is in the books, as the game does. How many wins at their own level all of it was. */
async function back(p) {
  for (let i = 0; i < 40 && (await p.call('sync')).catching_up; i++);
  const h = await p.hero();
  assert.equal(h.level, 30, 'no new level on the way');
  assert.ok(h.xp / win(30) > 100, `${h.xp} experience`);
  return h.xp / win(30);
}

test('fights won while a hero was away: those before the week do not count for it, those since do', async () => {
  const p = await away('Overnight', 10);
  await weekBegan(4);
  const all = await back(p), { v } = (await look(p, 'week')).me;
  assert.ok(v > 0.3 * all && v < 0.5 * all, `${v} of ${all} wins, for four of ten hours`);
  assert.equal((await days(p)).length, 1, 'the day is counted once');
});

test('whoever comes back later in the week has everything of the last hours counted', async () => {
  const p = await away('Latecomer', 10);
  await weekBegan(72);
  assert.equal(await back(p) >= 100 && (await look(p, 'week')).me.v, Math.floor((await p.hero()).xp / win(30) + 1e-6));
  assert.deepEqual(await days(p), [{ level: 30, xp: 0 }]);
});

test('while a hero is still catching up, the start of the week stays open', async () => {
  const p = await away('Halfthrough', 10), other = new pg.Client({ connectionString: process.env.TEST_DB_URL });
  await weekBegan(4);
  await other.connect();
  try {
    await other.query('select pg_advisory_lock(4321, 1)');   // somebody else is catching up: this hero has to wait
    assert.equal((await p.call('sync')).catching_up, true);
    assert.deepEqual(await days(p), [{ level: 30, xp: null }]);
    assert.equal((await look(p, 'week')).me.v, undefined, 'nothing is said about the week yet');
  } finally { await other.end(); }
  const all = await back(p), { v } = (await look(p, 'week')).me;
  assert.ok(v > 0.3 * all && v < 0.5 * all, `${v} of ${all} wins, for four of ten hours`);
});

test('a list is kept for ten minutes; one\'s own numbers are those of now', async () => {
  const a = await hero('Quick', 20, 10 * win(20)), b = await hero('Slow', 20, 20 * win(20));
  await came(a, 0, 20, 0); await came(b, 0, 20, 0);
  await old();
  assert.deepEqual(names(await look(a, 'week')), ['Slow', 'Quick']);
  await stands(a, 20, 30 * win(20));
  await old(9);
  const kept = await look(a, 'week');
  assert.deepEqual(names(kept), ['Slow', 'Quick'], 'nine minutes: the same list');
  assert.equal(kept.me.v, 30);
  assert.equal(kept.me.place, 2);
  await old(11);
  assert.deepEqual(names(await look(a, 'week')), ['Quick', 'Slow']);
  // nobody has won anything since: nothing is written again
  const lines = () => sql(`select who, place, ctid::text at, xmin::text by from public.ladder_places where kind = 'week' order by place`);
  const before = await lines();
  await old(11); await look(a, 'week');
  assert.deepEqual(await lines(), before);
  assert.ok(Date.now() - new Date((await look(b, 'week')).at) < 60_000);
});

test('test heroes and banned ones are out, a deleted one is gone at once, a renamed one has the new name', async () => {
  const [a, b, bot, bad] = [await hero('First', 40), await hero('Second', 39), await hero('Robot', 60), await hero('Rascal', 50)];
  await sql(`insert into public.lab_bots (character_id, user_id, n) values ($1, $2, 1)`, [bot.heroId, bot.userId]);
  await sql(`update public.characters set banned_until = now() + interval '1 day' where id = $1`, [bad.heroId]);
  for (const p of [a, b, bot, bad]) { await came(p, 0, 30, 0); }
  await old();
  assert.deepEqual(names(await look(b, 'level')), ['First', 'Second']);
  assert.deepEqual(names(await look(b, 'week')), ['First', 'Second']);
  await sql(`update public.characters set name = 'Secondborn' where id = $1`, [b.heroId]);
  assert.deepEqual(names(await look(b, 'level')), ['First', 'Secondborn']);
  await sql(`delete from public.characters where id = $1`, [a.heroId]);
  const l = await look(b, 'level');
  assert.deepEqual(names(l), ['Secondborn']);
  assert.equal(l.me.place, 1, 'the place among those who are left');
  assert.equal(l.n, 1);
});

test('fifty lines, one\'s own place behind them, and an answer that stays small', async () => {
  const me = await hero('Fiftysecond', 2);
  const [{ cols }] = await sql(`select string_agg(quote_ident(column_name), ', ') cols from information_schema.columns where table_schema = 'public' and table_name = 'characters'
    and column_name not in ('id', 'user_id', 'name', 'level', 'created_at') and is_generated = 'NEVER' and is_identity = 'NO'`);
  await sql(`with u as (insert into auth.users (id) select gen_random_uuid() from generate_series(1, 51) returning id), n as (select id, row_number() over (order by id) as i from u)
    insert into public.characters (user_id, name, level, created_at, ${cols}) select n.id, 'Hero_' || n.i, 70 - n.i, now(), ${cols} from n, public.characters c where c.id = $1`, [me.heroId]);
  await old();
  const l = await look(me, 'level');
  assert.equal(l.rows.length, 50);
  assert.equal(l.rows[0].level, 69);
  assert.equal(l.n, 52);
  assert.equal(l.me.place, 52);
  assert.equal(l.me.v, 2);
  assert.ok(JSON.stringify(l).length < 6000, `${JSON.stringify(l).length} characters`);
});

test('duels: whoever has fought one to its end, by rating', async () => {
  const [a, b, c] = [await hero('Fencer', 20), await hero('Brawler', 30), await hero('Bystander', 40)];
  await sql(`update public.characters set pvp_rating = 1100, pvp_wins = 5, pvp_losses = 2 where id = $1`, [a.heroId]);
  await sql(`update public.characters set pvp_rating = 1300 where id = $1`, [c.heroId]);
  await sql(`insert into public.pvp_fights (location, challenger, target, side_a, side_b, kind, status, live, winner) values ('emberdeep', $1, $2, array[$1::uuid], array[$2::uuid], '1v1', 'done', true, 'a')`, [a.heroId, b.heroId]);
  await old();
  const l = await look(c, 'duels');
  assert.deepEqual(l.rows.map((r) => [r.hero_name, r.v, r.x, r.y]), [['Fencer', 1100, 5, 2], ['Brawler', 1000, 0, 0]]);
  assert.deepEqual([l.me.v, l.me.x, l.me.y, l.me.place], [1300, 0, 0, undefined]);
});

test('guilds: Glory, members and lands, and the line of one\'s own guild', async () => {
  const [a, b, bot] = [await hero('Chief', 20), await hero('Loner', 30), await hero('Robotnik', 30)];
  const guild = (name, tag, glory) => one(`insert into public.guilds (name, tag, side, glory) values ($1, $2, 'varnholt', $3) returning id`, [name, tag, glory]);
  const [mine, , tests] = [await guild('Lamplighters', 'LMP', 80), await guild('No Glory Yet', 'NGY', 0), await guild('Test Heroes', 'TST', 500)];
  await sql(`insert into public.lab_bots (character_id, user_id, n) values ($1, $2, 1)`, [bot.heroId, bot.userId]);
  await sql(`insert into public.guild_members (character_id, guild_id, rank) values ($1, $2, 'leader'), ($3, $4, 'leader')`, [a.heroId, mine, bot.heroId, tests]);
  await sql(`update public.regions set owner_kind = 'guild', owner_ref = $1 where id = 'kl_withermoor'`, [mine]);
  await old();
  const l = await look(a, 'guilds');
  assert.deepEqual(names(l), ['Lamplighters']);
  assert.deepEqual([l.rows[0].tag, l.rows[0].v, l.rows[0].x, l.rows[0].y, l.rows[0].stars], ['LMP', 80, 1, 1, Number(await one('select public.guild_stars(80)'))]);
  assert.equal(l.me.guild_name, 'Lamplighters');
  assert.equal(l.me.place, 1);
  assert.equal((await look(b, 'guilds')).me, null, 'no guild, no line');
});

test('when a week is over, its three first are written down, once, and a new list begins', async () => {
  const heroes = [await hero('Gold', 20), await hero('Silver', 30), await hero('Bronze', 40), await hero('Fourth', 50)];
  const wins = [400, 300, 200, 100];
  for (const [i, p] of heroes.entries()) {
    const l = [20, 30, 40, 50][i];
    await came(p, -7, l, 0);
    // two have come since: their last week ended with what they had then; the others have not been back
    if (i < 2) { await came(p, 0, l, wins[i] * win(l)); await stands(p, l, (wins[i] + 10 + 2 * i) * win(l)); } else await stands(p, l, wins[i] * win(l));
  }
  await sql(`update public.ladders set week = public.ladder_week() - 7, at = now() where kind = 'week'`);
  await sql(`delete from public.ladder_firsts where true`);
  const l = await look(heroes[0], 'week');
  const firsts = await sql(`select f.place, c.name, f.wins, public.ladder_week() - f.week as ago from public.ladder_firsts f join public.characters c on c.id = f.character_id order by f.place`);
  assert.deepEqual(firsts, [{ place: 1, name: 'Gold', wins: 400, ago: 7 }, { place: 2, name: 'Silver', wins: 300, ago: 7 }, { place: 3, name: 'Bronze', wins: 200, ago: 7 }]);
  assert.deepEqual(l.last.map((r) => [r.hero_name, r.v]), [['Gold', 400], ['Silver', 300], ['Bronze', 200]]);
  assert.deepEqual(l.rows.map((r) => [r.hero_name, r.v]), [['Silver', 12], ['Gold', 10]]);
  assert.equal(await one('select public.ladder_week_turn()'), false, 'nothing left to do');
  assert.equal(Number(await one('select count(*) from public.ladder_firsts')), 3);
  // the minute run does it too, should nobody look at the ladder that day
  assert.ok((await sql(`select public.tick_parts() as t`)).flat().some((r) => JSON.stringify(r).includes('ladder_week_turn')));
});

test('last week: a banned winner is not shown, and nobody moves up to the place of one who is gone', async () => {
  const [a, b, c] = [await hero('Goldie', 20), await hero('Silvers', 20), await hero('Bronzo', 20)];
  await sql(`update public.ladders set week = public.ladder_week() where kind = 'week'`);
  await sql(`delete from public.ladder_firsts where true`);
  for (const [i, p] of [a, b, c].entries()) await sql(`insert into public.ladder_firsts (week, place, character_id, wins) values (public.ladder_week() - 7, $1, $2, $3)`, [i + 1, p.heroId, 30 - i]);
  const ban = (until) => sql(`update public.characters set banned_until = now() + $2::interval where id = $1`, [a.heroId, until]);
  const last = async () => (await look(c, 'week')).last.map((r) => [r.place, r.hero_name, r.v]);
  assert.deepEqual(await last(), [[1, 'Goldie', 30], [2, 'Silvers', 29], [3, 'Bronzo', 28]]);
  await ban('1 day');
  assert.deepEqual(await last(), [[2, 'Silvers', 29], [3, 'Bronzo', 28]]);
  await sql(`delete from public.characters where id = $1`, [b.heroId]);
  assert.deepEqual(await last(), [[3, 'Bronzo', 28]]);
  await ban('-1 day');
  assert.deepEqual(await last(), [[1, 'Goldie', 30], [3, 'Bronzo', 28]], 'the ban is over');
});

test('nobody else calls the work behind it, and an unknown ladder is no ladder', async () => {
  const p = await hero('Curious', 20);
  assert.equal(await look(p, 'gold'), null);
  for (const [fn, args] of [['ladder_fill', { p_kind: 'week' }], ['ladder_rank', { p_kind: 'week' }], ['ladder_week_turn', {}], ['ladder_week_wins', { p_week: '2026-01-05', p_heroes: [p.heroId] }],
    ['hero_day_start', { p_hero: p.heroId }], ['ladder_week_at', {}]])
    await assert.rejects(p.call(fn, args), /permission denied/, fn);
  await assert.rejects(p.call('story_ends'));
  for (const t of ['ladders', 'ladder_places', 'ladder_firsts', 'story_ends'])
    assert.equal(await one(`select relrowsecurity from pg_class where oid = $1::regclass`, [`public.${t}`]), true, t);
});

test('a fight written down for somebody who has not come this week opens the week for them, and does not count them among those who came', async () => {
  const p = await hero('Unseen', 20, 0);
  await came(p, -3, 20, 0);
  await sql('delete from public.hero_visits where character_id = $1', [p.heroId]);
  const today = () => sql('select xp::float8 xp, seen from public.hero_days where character_id = $1 and day >= public.ladder_week()', [p.heroId]);
  await sql('select public.play_at(array[$1::uuid], now())', [p.heroId]);   // the job of the minute books a group's fight
  await sql('select public.play_at(null, null)');
  assert.deepEqual(await today(), [{ xp: 0, seen: false }]);
  await stands(p, 20, 7 * win(20));
  assert.equal((await look(p, 'week')).me.v, 7);
  await sql('select public.hero_visit($1)', [p.heroId]);
  assert.deepEqual(await today(), [{ xp: 0, seen: true }], 'they came, and the start of the week stays as it was');
});
