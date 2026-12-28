// Migration 0339: asking to join a guild from everywhere, the list that says who is still there, and requests that end after a week.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const one = async (q, a = []) => (await sql(q, a))[0];
async function hero(name, set = {}) {
  const p = await Player.create(name), s = { level: 20, side: 'sunreach', gold: 100000, ...set };
  await sql(`update public.characters set level = $2, side = $3, gold = $4, class = 'warden', location = 'mossy_hollow', city_spot = null where id = $1`, [p.heroId, s.level, s.side, s.gold]);
  return p;
}
async function guild(tag, lead, { side = 'sunreach', open = false, independent = false } = {}) {
  const { id } = await one(`insert into public.guilds (name, tag, side, open, independent) values ($1, $2, $3, $4, $5) returning id`, [`House ${tag}`, tag, side, open, independent]);
  if (lead) await sql(`insert into public.guild_members (guild_id, character_id, rank) values ($1, $2, 'leader')`, [id, lead.heroId]);
  return id;
}
const seen = (p, days) => sql(`insert into public.hero_visits (character_id, last_at) values ($1, now() - make_interval(days => $2)) on conflict (character_id) do update set last_at = excluded.last_at`, [p.heroId, days])
  .then(() => sql('update public.characters set seen_at = null where id = $1', [p.heroId]));
const day = async (days) => (await one(`select ((now() - make_interval(days => $1)) at time zone 'utc')::date::text d`, [days])).d;
const journal = async (p) => (await sql(`select body from public.adventure_log where character_id = $1 order by id desc limit 5`, [p.heroId])).map((r) => r.body);
const asks = async (p) => Number((await one('select count(*) n from public.guild_requests where character_id = $1', [p.heroId])).n);
const notes = async (g) => (await sql(`select body from public.guild_chat where guild_id = $1 and body like '%asks to join%'`, [g])).length;

test('a hero asks, and joins an open guild, from wherever they stand; a guild is founded in its hall', async () => {
  const [a, b, c, d] = [await hero('Askera'), await hero('Askerb'), await hero('Askerc'), await hero('Askerd')];
  const shut = await guild('SHUT', a), wide = await guild('WIDE', b, { open: true });
  assert.equal(await c.call('guild_request', { p_guild: shut }), 'asked');
  assert.equal((await c.call('my_guild')).my_requests[0].guild_id, shut);
  await a.call('guild_answer', { p_char: c.heroId, p_accept: true });
  assert.equal((await c.call('my_guild')).guild.id, shut);
  assert.equal(await d.call('guild_request', { p_guild: wide }), 'joined');
  const e = await hero('Askere');
  await assert.rejects(e.call('guild_found', { p_name: 'House Afield', p_tag: 'AFLD' }), /city|Walk to/);
});

test('a guild of another side, the fourth guild and a leader who blocked the hero say so at once', async () => {
  const [a, b, x, y, z, c] = [await hero('Doora'), await hero('Doorb', { side: 'duskmere' }), await hero('Doorx'), await hero('Doory'), await hero('Doorz'), await hero('Knocker')];
  const own = await guild('OWN', a), other = await guild('OTHR', b, { side: 'duskmere' }), free = await guild('FREE', x, { side: 'duskmere', independent: true });
  const [g3, g4] = [await guild('THRD', y), await guild('FRTH', z)];
  await assert.rejects(c.call('guild_request', { p_guild: other }), /only takes heroes of/);
  await sql('insert into public.hero_blocks (owner, blocked) values ($1, $2)', [a.heroId, c.heroId]);
  await assert.rejects(c.call('guild_request', { p_guild: own }), /can't contact/);
  await sql('delete from public.hero_blocks where owner = $1', [a.heroId]);
  for (const g of [own, free, g3]) assert.equal(await c.call('guild_request', { p_guild: g }), 'asked');
  await assert.rejects(c.call('guild_request', { p_guild: g4 }), /at most 3/);
});

test('asking again and again writes one line into the chat of the guild, and is refused after a dozen times', async () => {
  const [a, c] = [await hero('Quieta'), await hero('Eagerc')], g = await guild('QUIE', a);
  for (let i = 0; i < 12; i++) { await c.call('guild_request', { p_guild: g }); await c.call('guild_withdraw', { p_guild: g }); }
  assert.equal(await notes(g), 1);
  await assert.rejects(c.call('guild_request', { p_guild: g }), /often enough/);
});

test('the list names the day somebody was here last, and the guilds of this week stand first', async () => {
  const [a, b, c, m, n] = [await hero('Lista'), await hero('Listb'), await hero('Listc'), await hero('Listm'), await hero('Listn')];
  const big = await guild('ZBIG', a), small = await guild('ZSML', b);
  for (const p of [m, n]) await sql(`insert into public.guild_members (guild_id, character_id, rank) values ($1, $2, 'member')`, [big, p.heroId]);
  await seen(a, 40); await seen(m, 12); await seen(n, 90); await seen(b, 2);
  const all = await c.call('guild_list', { p_search: 'House Z' });
  assert.deepEqual(all.map((x) => [x.tag, x.members, x.seen]), [['ZSML', 1, await day(2)], ['ZBIG', 3, await day(12)]]);
  assert.deepEqual([all[1].leader, all[1].leader_name], Array(2).fill((await a.hero()).name));
  assert.equal((await c.call('guild_list', { p_search: 'zsm' }))[0].id, small, 'found by its tag as well');
  assert.deepEqual(await c.call('guild_list', { p_search: '%' }), [], 'a search is for letters, not for patterns');
});

test('the members of a guild see on which day each of them was here last: a day, no hour', async () => {
  const [a, b, c] = [await hero('Rolla'), await hero('Rollb'), await hero('Rollc')], g = await guild('ROLL', a);
  for (const p of [b, c]) await sql(`insert into public.guild_members (guild_id, character_id, rank) values ($1, $2, 'member')`, [g, p.heroId]);
  await seen(a, 0); await seen(b, 3); await sql('delete from public.hero_visits where character_id = $1', [c.heroId]); await sql('update public.characters set seen_at = null where id = $1', [c.heroId]);
  const m = Object.fromEntries((await a.call('my_guild')).members.map((x) => [x.id, x.seen_at]));
  assert.deepEqual([m[a.heroId], m[b.heroId], m[c.heroId]], [await day(0), await day(3), null]);
});

test('a request nobody answers ends after a week, and the hero reads why', async () => {
  const [a, b, c, d] = [await hero('Sleepya'), await hero('Awakeb'), await hero('Waiterc'), await hero('Waiterd')];
  const quiet = await guild('ZZZZ', a), busy = await guild('BUSY', b), moved = await guild('MOVE', null, { side: 'duskmere' });
  await seen(a, 21); await seen(b, 0);
  for (const g of [quiet, busy]) await c.call('guild_request', { p_guild: g });
  await d.call('guild_request', { p_guild: busy });
  assert.ok(Math.abs(Date.parse((await d.call('my_guild')).my_requests[0].until) - Date.now() - 7 * 86400e3) < 60e3, 'the hero knows until when');
  await sql(`update public.guild_requests set created_at = now() - interval '8 days' where character_id = $1`, [c.heroId]);
  await sql(`update public.guild_requests set created_at = now() - interval '6 days' where character_id = $1`, [d.heroId]);
  await sql(`insert into public.guild_requests (character_id, guild_id) values ($1, $2)`, [d.heroId, moved]);
  assert.equal((await one('select public.retention_sweep() o')).o.guild_requests, 3);
  assert.deepEqual([await asks(c), await asks(d)], [0, 1]);
  const lines = await journal(c);
  assert.ok(lines.some((x) => /^Nobody of House ZZZZ has been seen for 21 days/.test(x)), lines.join('\n'));
  assert.ok(lines.some((x) => /^House BUSY did not answer in 7 days/.test(x)), lines.join('\n'));
  assert.match((await journal(d))[0], /^House MOVE only takes heroes of its own side/);
  assert.equal((await one('select public.retention_sweep() o')).o.guild_requests, undefined, 'done once');
});
