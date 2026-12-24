// v0.40.0: who may do what in a guild and in a party: joining, ranks, removing, leaving, treasury and storehouse.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const one = async (q, a = []) => (await sql(q, a))[0];
async function hero(name, { gold = 100000 } = {}) {
  const p = await Player.create(name);
  await sql(`update public.characters set level = 20, gold = $2, side = 'sunreach', class = 'warden', city_spot = 'hm_guildhall' where id = $1`, [p.heroId, gold]);
  return p;
}
async function guild(tag, ranks) {
  const { id } = await one(`insert into public.guilds (name, tag, side) values ($1, $2, 'sunreach') returning id`, [`House ${tag}`, tag]);
  for (const [p, rank] of ranks) await sql(`insert into public.guild_members (guild_id, character_id, rank) values ($1, $2, $3)`, [id, p.heroId, rank]);
  return id;
}
const rank = async (p) => (await one(`select max(rank) r from public.guild_members where character_id = $1`, [p.heroId])).r;
const gold = async (p) => Number((await p.hero()).gold);
const treasury = async (g) => Number((await one('select treasury t from public.guilds where id = $1', [g])).t);
const stored = async (g, res) => Number((await one('select coalesce(sum(qty), 0) q from public.guild_resources where guild_id = $1 and resource_id = $2', [g, res])).q);
const carried = async (p, res) => Number((await one('select coalesce(sum(qty), 0) q from public.character_resources where character_id = $1 and resource_id = $2', [p.heroId, res])).q);

test('a request is answered by officers only, and a withdrawn one cannot be answered', async () => {
  const [a, b, c, d] = [await hero('Leaderone'), await hero('Memberone'), await hero('Askerone'), await hero('Askertwo')];
  const g = await guild('RQST', [[a, 'leader'], [b, 'member']]);
  await c.call('guild_request', { p_guild: g });
  await assert.rejects(c.call('guild_request', { p_guild: g }), /already asked/);
  await assert.rejects(b.call('guild_answer', { p_char: c.heroId, p_accept: true }), /Only officers/);
  await a.call('guild_answer', { p_char: c.heroId, p_accept: true });
  assert.equal(await rank(c), 'member');
  await d.call('guild_request', { p_guild: g });
  await d.call('guild_withdraw', { p_guild: g });
  await assert.rejects(a.call('guild_answer', { p_char: d.heroId, p_accept: true }));
  assert.equal(await rank(d), null);
});

test('an invite is good for the hero it was sent to, for a day', async () => {
  const [a, b, c] = [await hero('Hostone'), await hero('Guestone'), await hero('Guesttwo')];
  const g = await guild('INVT', [[a, 'leader']]);
  await sql(`insert into public.guild_invites (guild_id, character_id, invited_by, created_at) values ($1, $2, $4, now()), ($1, $3, $4, now() - interval '2 days')`, [g, b.heroId, c.heroId, a.heroId]);
  await assert.rejects(c.call('guild_invite_answer', { p_guild: g, p_accept: true }), /expired/);
  assert.equal(await rank(c), null);
  await b.call('guild_invite_answer', { p_guild: g, p_accept: false });
  assert.equal(await rank(b), null);
  await assert.rejects(b.call('guild_invite_answer', { p_guild: g, p_accept: true }), /expired/, 'an answer is final');
});

test('ranks: only the leader gives them, nobody removes their equal or better, a leader hands the guild over before leaving', async () => {
  const [a, b, c, d, x] = [await hero('Rankone'), await hero('Ranktwo'), await hero('Rankthree'), await hero('Rankfour'), await hero('Outsider')];
  const g = await guild('RANK', [[a, 'leader'], [b, 'officer'], [c, 'officer'], [d, 'member']]);
  await guild('ELSE', [[x, 'leader']]);
  // changing ranks
  for (const p of [b, d]) await assert.rejects(p.call('guild_set_rank', { p_char: d.heroId, p_rank: 'officer' }), /Only the guild leader/);
  await assert.rejects(b.call('guild_set_rank', { p_char: b.heroId, p_rank: 'leader' }), /Only the guild leader/);
  await assert.rejects(x.call('guild_set_rank', { p_char: d.heroId, p_rank: 'officer' }), /not in your guild/, 'a leader of another guild');
  await assert.rejects(a.call('guild_set_rank', { p_char: d.heroId, p_rank: 'king' }), /Unknown rank/);
  // removing
  await assert.rejects(d.call('guild_kick', { p_char: c.heroId }), /Only officers/);
  await assert.rejects(b.call('guild_kick', { p_char: c.heroId }), /rank or higher/);
  await assert.rejects(b.call('guild_kick', { p_char: a.heroId }), /rank or higher/);
  await assert.rejects(x.call('guild_kick', { p_char: d.heroId }), /not in your guild/);
  await b.call('guild_kick', { p_char: d.heroId });
  assert.equal(await rank(d), null);
  // leaving
  await assert.rejects(a.call('guild_leave'), /Hand leadership/);
  await a.call('guild_set_rank', { p_char: b.heroId, p_rank: 'leader' });
  assert.deepEqual([await rank(a), await rank(b)], ['officer', 'leader'], 'one leader at any time');
  await a.call('guild_leave');
  assert.equal(await rank(a), null);
  assert.equal((await one(`select count(*)::int n from public.guild_members where guild_id = $1 and rank = 'leader'`, [g])).n, 1);
});

test('gold given to the treasury leaves the purse, once, and never more than there is', async () => {
  const a = await hero('Giverone', { gold: 700 });
  const g = await guild('GIVE', [[a, 'leader']]);
  await a.call('guild_donate', { p_amount: 500 });
  assert.deepEqual([await gold(a), await treasury(g)], [200, 500]);
  for (const n of [500, 0, -100, null]) await assert.rejects(a.call('guild_donate', { p_amount: n }), `an amount of ${n}`);
  assert.deepEqual([await gold(a), await treasury(g)], [200, 500]);
});

test('storehouse: members put in, officers give out, nothing appears or is lost on the way', async () => {
  const [a, b, x] = [await hero('Storeone'), await hero('Storetwo'), await hero('Storeother')];
  const g = await guild('STOR', [[a, 'officer'], [b, 'member']]);
  const res = 'ingot_1';
  await sql('select public.res_add($1, $2, 10)', [b.heroId, res]);
  await b.call('guild_res_donate', { p_res: res, p_qty: 6 });
  assert.deepEqual([await carried(b, res), await stored(g, res)], [4, 6]);
  for (const n of [5, 0, -3, null]) await assert.rejects(b.call('guild_res_donate', { p_res: res, p_qty: n }), `an amount of ${n}`);
  await assert.rejects(b.call('guild_res_give_member', { p_res: res, p_qty: 1, p_member: b.heroId }), /Only officers/);
  await assert.rejects(a.call('guild_res_give_member', { p_res: res, p_qty: 1, p_member: x.heroId }), /not in your guild/);
  for (const n of [7, 0, -2, null]) await assert.rejects(a.call('guild_res_give_member', { p_res: res, p_qty: n, p_member: b.heroId }), `an amount of ${n}`);
  assert.equal(await a.call('guild_res_give_member', { p_res: res, p_qty: 2, p_member: b.heroId }), 2);
  assert.equal(await a.call('guild_res_give_member', { p_res: res, p_qty: 1 }), 1, 'without a name: the officer');
  assert.deepEqual([await carried(b, res), await carried(a, res), await stored(g, res)], [6, 1, 3]);
  // no room: only what fits leaves the storehouse
  const { cap, used } = await one('select public.res_cap($1)::int cap, public.res_used($1)::int used', [b.heroId]);
  await sql('update public.character_resources set qty = qty + $3 where character_id = $1 and resource_id = $2', [b.heroId, res, cap - used - 1]);
  assert.equal(await a.call('guild_res_give_member', { p_res: res, p_qty: 3, p_member: b.heroId }), 1);
  assert.equal(await stored(g, res), 2);
  await assert.rejects(a.call('guild_res_give_member', { p_res: res, p_qty: 1, p_member: b.heroId }), /Bag is full/);
  assert.equal(await stored(g, res), 2);
});

test('party: only the leader removes others, an invite can be declined, anybody can leave', async () => {
  const [a, b, c, d] = [await hero('Partylead'), await hero('Partytwo'), await hero('Partythree'), await hero('Partyfour')];
  for (const n of ['Partytwo', 'Partythree', 'Partyfour']) await a.call('party_invite', { p_name: n });
  const { party_id: id } = await one('select party_id from public.party_invites where character_id = $1', [b.heroId]);
  await b.call('party_accept', { p_party: id });
  await c.call('party_accept', { p_party: id });
  await d.call('party_decline', { p_party: id });
  await assert.rejects(d.call('party_accept', { p_party: id }));
  await assert.rejects(b.call('party_kick', { p_char: c.heroId }), /leader/);
  await assert.rejects(b.call('party_kick', { p_char: a.heroId }), /leader/);
  await a.call('party_kick', { p_char: c.heroId });
  await b.call('party_leave');
  await assert.rejects(b.call('party_leave'), /not in a party/);
  assert.equal((await one('select count(*)::int n from public.party_members where character_id = any($1)', [[b.heroId, c.heroId, d.heroId]])).n, 0);
});

test('a siege is called off by an officer of the attackers, and only before it begins', async () => {
  const [a, b, x] = [await hero('Siegeone'), await hero('Siegetwo'), await hero('Siegeother')];
  const g = await guild('SGEA', [[a, 'leader'], [b, 'member']]);
  await guild('SGEB', [[x, 'leader']]);
  const siege = async (starts) => (await one(`insert into public.sieges (region, attacker, attacker_name, attacker_tag, attacker_color, defender_kind, starts_at, ends_at, garrison_max, garrison_hp)
    values ('sedgemoor', $1, 'House SGEA', 'SGEA', '#aa0000', 'lord', now() + $2::interval, now() + $2::interval + interval '1 day', 1000, 1000) returning id`, [g, starts])).id;
  const status = async (id) => (await one('select status from public.sieges where id = $1', [id])).status;
  const s = await siege('2 hours');
  await assert.rejects(b.call('siege_cancel'), /Only officers/);
  await assert.rejects(x.call('siege_cancel'), /not besieging/);
  assert.equal(await status(s), 'pending');
  await a.call('siege_cancel');
  assert.equal(await status(s), 'cancelled');
  await assert.rejects(a.call('siege_cancel'), /not besieging/);
  const late = await siege('-1 minute');
  await assert.rejects(a.call('siege_cancel'), /too late/);
  assert.equal(await status(late), 'pending');
});
