// Gold and stores of guilds, cities and crowns: who may give and take, where it comes from, where it goes.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, GameError, sql } from './helpers.mjs';

useDb();

const LAND = 'sedgemoor';
const one = async (q, a = []) => (await sql(q, a))[0];
const num = async (q, a = []) => Number(Object.values(await one(q, a))[0]);
const code = (e) => { assert.ok(e instanceof GameError, String(e)); return JSON.parse(e.details ?? '{}').k; };
const fails = (promise, k) => assert.rejects(promise, (e) => { assert.equal(code(e), k, e.message); return true; });
const gold = async (p) => Number((await p.hero()).gold);
const treasury = (g) => num('select treasury from public.guilds where id = $1', [g]);
const stored = (g, r) => num('select coalesce(sum(qty), 0) from public.guild_resources where guild_id = $1 and resource_id = $2', [g, r]);
const carried = (p, r) => num('select coalesce(sum(qty), 0) from public.character_resources where character_id = $1 and resource_id = $2', [p.heroId, r]);
const give = (p, r, n) => sql('insert into public.character_resources (character_id, resource_id, qty) values ($1, $2, $3) on conflict (character_id, resource_id) do update set qty = excluded.qty', [p.heroId, r, n]);
async function hero(name, { gold: g = 100000, side = 'sunreach', level = 30 } = {}) {
  const p = await Player.create(name);
  await sql(`update public.characters set level = $2, gold = $3, side = $4 where id = $1`, [p.heroId, level, g, side]);
  return p;
}
async function guild(name, tag, ranks, { gold: g = 0 } = {}) {
  const { id } = await one(`insert into public.guilds (name, tag, side, treasury) values ($1, $2, 'sunreach', $3) returning id`, [name, tag, g]);
  for (const [p, rank] of ranks) await sql('insert into public.guild_members (guild_id, character_id, rank) values ($1, $2, $3)', [id, p.heroId, rank]);
  return id;
}
/** A settlement of the guild; the people of the guild stand in it. */
async function town(gid, type, folk = []) {
  await sql(`update public.regions set owner_kind = 'guild', owner_ref = $2 where id = $1`, [LAND, gid]);
  const { id } = await one(`insert into public.settlements (region, guild_id, type, name, x, y, stash_at) select $1, $2, $3, 'Coinstead', r.x + 0.3, r.y, now() from public.regions r where r.id = $1 returning id`, [LAND, gid, type]);
  const { zone } = await one('select zone from public.settlements where id = $1', [id]);
  for (const p of folk) await p.moveTo(zone);
  return { id: Number(id), zone };
}

test('founding a guild costs what it says, once, and asks for the level and a guild hall', async () => {
  const p = await hero('Founder'), [cost, level] = [await num('select public.guild_found_cost()'), await num('select public.guild_found_level()')];
  const call = (name, tag) => p.call('guild_found', { p_name: name, p_tag: tag, p_motto: '' });
  assert.ok(cost > 0);
  await sql(`update public.characters set city_spot = 'hm_gate' where id = $1`, [p.heroId]);
  await assert.rejects(call('Honest Hands', 'HOHA'), GameError);
  await sql(`update public.characters set city_spot = 'hm_guildhall', level = $2 where id = $1`, [p.heroId, level - 1]);
  await fails(call('Honest Hands', 'HOHA'), 'e_need_level_found_guild');
  await sql(`update public.characters set level = $2, gold = $3 where id = $1`, [p.heroId, level, cost - 1]);
  await fails(call('Honest Hands', 'HOHA'), 'e_founding_guild_costs_gold');
  await sql('update public.characters set gold = $2 where id = $1', [p.heroId, cost + 5]);
  const g = await call('Honest Hands', 'HOHA');
  assert.equal(await gold(p), 5);
  assert.equal((await one('select rank from public.guild_members where character_id = $1 and guild_id = $2', [p.heroId, g])).rank, 'leader');
  await sql('update public.characters set gold = $2 where id = $1', [p.heroId, cost * 2]);
  await fails(call('Second Hands', 'SEHA'), 'e_leave_guild_first'); assert.equal(await gold(p), cost * 2);
});

test('the storehouse is opened by officers, for people of the guild, and never gives more than it holds', async () => {
  const [lead, off, mem, out] = [await hero('Keeper'), await hero('Officer'), await hero('Member'), await hero('Outsider')];
  const g = await guild('Store Hall', 'STOR', [[lead, 'leader'], [off, 'officer'], [mem, 'member']]);
  await sql(`select public.guild_res_add($1, 'ore_1', 10)`, [g]);
  const take = (p, n, to) => p.call('guild_res_give_member', { p_res: 'ore_1', p_qty: n, p_member: to?.heroId ?? null });
  await assert.rejects(take(mem, 5), GameError, 'a member does not open the storehouse'); await assert.rejects(take(mem, 5, mem), GameError);
  await assert.rejects(take(out, 5, mem), GameError);
  await fails(take(off, 5, out), 'e_that_hero_not_in');
  for (const n of [0, -5, null]) await fails(take(off, n, mem), 'e_pick_amount');
  await fails(take(off, 11, mem), 'e_storehouse_has_only');
  assert.deepEqual([await stored(g, 'ore_1'), await carried(mem, 'ore_1')], [10, 0]);
  assert.equal(await take(off, 4, mem), 4);
  assert.deepEqual([await stored(g, 'ore_1'), await carried(mem, 'ore_1')], [6, 4]);
});

test('ranks are given by the leader alone', async () => {
  const [lead, off, mem] = [await hero('Crowned'), await hero('Second'), await hero('Third')];
  await guild('Rank Hall', 'RANK', [[lead, 'leader'], [off, 'officer'], [mem, 'member']]);
  for (const p of [off, mem]) for (const rank of ['officer', 'leader']) await assert.rejects(p.call('guild_set_rank', { p_char: mem.heroId, p_rank: rank }), GameError);
  const ranks = async () => (await sql(`select rank from public.guild_members where character_id = any($1) order by array_position($1, character_id)`, [[lead.heroId, off.heroId, mem.heroId]])).map((r) => r.rank);
  assert.deepEqual(await ranks(), ['leader', 'officer', 'member']);
  await lead.call('guild_set_rank', { p_char: mem.heroId, p_rank: 'officer' });
  assert.deepEqual(await ranks(), ['leader', 'officer', 'officer']);
});

test('an order of the guild pays, in parts, exactly the gold that was put aside for it', async () => {
  const [poster, miner] = [await hero('Wanter'), await hero('Filler')], g = await guild('Order Hall', 'ORDE', [[poster, 'leader'], [miner, 'member']]);
  await poster.call('order_post', { p_prof: 'mining', p_what: 'ore_1', p_qty: 10, p_gold: 1001 });
  const id = await num('select id from public.guild_orders where guild_id = $1', [g]);
  await sql(`insert into public.character_charter_nodes (character_id, node_id, rank) select $1, id, 2 from public.charter_nodes where prof = 'mining' and effect = 'orders' order by id limit 1`, [miner.heroId]);
  await give(miner, 'ore_1', 20);
  const g0 = await gold(miner), paid = [];
  for (const n of [3, 3, 99]) { const b = await gold(miner); await miner.call('order_fill', { p_id: id, p_qty: n }); paid.push((await gold(miner)) - b); }
  assert.deepEqual(paid, [300, 300, 401]);
  assert.equal((await gold(miner)) - g0, 1001);
  assert.equal(await carried(miner, 'ore_1'), 10, 'only what was asked for left the bag');
  await fails(miner.call('order_fill', { p_id: id, p_qty: 1 }), 'e_order_gone');
  const before = await gold(poster); await poster.call('order_cancel', { p_id: id }).catch(() => {}); assert.equal(await gold(poster), before, 'nothing is left to pay back');
});

test('the takings of a town are brought home by its guild, on the spot, once; its governor has a share', async () => {
  const [lead, gov, mem, out] = [await hero('Mayor'), await hero('Governor'), await hero('Carrier'), await hero('Robber')];
  const g = await guild('Coin Hall', 'COIN', [[lead, 'leader'], [gov, 'member'], [mem, 'member']]); await guild('Other Hall', 'OTHR', [[out, 'leader']]);
  const t = await town(g, 'city', [mem, out]);
  await sql(`update public.settlements set stash = 10000, governor = $2, policy = '{"governor_share": 0.1}' where id = $1`, [t.id, gov.heroId]);
  const collect = (p) => p.call('settlement_collect', { p_id: t.id });
  await fails(collect(out), 'e_that_not_guild'); await fails(collect(lead), 'e_go_collect');
  const share = 0.1;
  const [t0, g0, m0] = [await treasury(g), await gold(gov), await gold(mem)], got = Number(await collect(mem));
  assert.ok(got >= 10000);
  assert.equal((await gold(gov)) - g0, Math.floor(got * share));
  assert.equal((await treasury(g)) - t0, got - Math.floor(got * share), 'the rest is in the treasury');
  assert.equal(await gold(mem), m0, 'who carries it keeps nothing');
  await fails(collect(mem), 'e_nothing_collect_yet');
  assert.equal((await treasury(g)) - t0, got - Math.floor(got * share));
  await sql(`update public.characters set action = 'gather' where id = $1`, [mem.heroId]); await sql('update public.settlements set stash = 50 where id = $1', [t.id]);
  await assert.rejects(collect(mem), GameError, 'busy with something else');
});

test('a building in the city: what is given leaves the purse, the bag or the treasury', async () => {
  const [lead, mem] = [await hero('Builder'), await hero('Helper')], g = await guild('Brick Hall', 'BRIC', [[lead, 'leader'], [mem, 'member']], { gold: 100000 }), t = await town(g, 'city', [lead, mem]);
  await lead.call('city_build_start', { p_id: t.id, p_fac: 'junk' });
  const left = async () => (await one(`select public.city_build_left(b) l from public.city_builds b where settlement_id = $1 and facility = 'junk'`, [t.id])).l, at = { p_id: t.id, p_fac: 'junk' };
  const need = await left(), res = Object.keys(need).find((k) => k !== 'gold');
  const [t0, p0] = [await treasury(g), await gold(mem)];
  await mem.call('city_build_give', { ...at, p_what: 'gold', p_qty: 40, p_from: 'bag' }); assert.deepEqual([await gold(mem), await treasury(g)], [p0 - 40, t0]);
  await assert.rejects(mem.call('city_build_give', { ...at, p_what: 'gold', p_qty: 30, p_from: 'store' }), /Only officers/);
  await lead.call('city_build_give', { ...at, p_what: 'gold', p_qty: 60, p_from: 'store' }); assert.equal(await treasury(g), t0 - 60);
  assert.equal((await left()).gold, need.gold - 100);
  await sql('select public.guild_res_add($1, $2, 5)', [g, res]); const s0 = await stored(g, res);
  await lead.call('city_build_give', { ...at, p_what: res, p_qty: 3, p_from: 'store' }); assert.equal(await stored(g, res), s0 - 3);
  await give(mem, res, 4); await mem.call('city_build_give', { ...at, p_what: res, p_qty: 4, p_from: 'bag' }); assert.equal(await carried(mem, res), 0);
  assert.equal((await left())[res] ?? 0, need[res] - 7);
  // Asked for more than there is, it takes what is there, and then nothing.
  await sql('update public.characters set gold = 5 where id = $1', [mem.heroId]); await sql('update public.guilds set treasury = 6 where id = $1', [g]);
  const bring = async (p, from) => Number((await p.call('city_build_give', { ...at, p_what: 'gold', p_qty: 50, p_from: from })).given);
  assert.deepEqual([await bring(mem, 'bag'), await bring(lead, 'store')], [5, 6]); assert.deepEqual([await gold(mem), await treasury(g)], [0, 0]);
  await fails(bring(mem, 'bag'), 'e_have_no_gold'); await fails(bring(lead, 'store'), 'e_treasury_empty');
  assert.equal((await left()).gold, need.gold - 111);
});

test('gold for the crown is given, never taken; a pledge can be taken back', async () => {
  const [king, subject, lead] = [await hero('Kingly'), await hero('Subject'), await hero('Pledger')], crown = await guild('Crown Hall', 'CROW', [[king, 'leader']], { gold: 1000 }), g = await guild('Vow Hall', 'VOWH', [[lead, 'leader']]);
  // A crown of players with its capital, as a coronation leaves it.
  const capital = await town(crown, 'city');
  await sql(`insert into public.sides select (jsonb_populate_record(null::public.sides, to_jsonb(s) || jsonb_build_object('id', 'testcrown', 'name', 'Testcrown', 'kind', 'crown', 'royal_guild', $1::uuid, 'capital_settlement', $2::bigint))).* from public.sides s where id = 'sunreach'`, [crown, capital.id]);
  await sql(`insert into public.crowns (side_id, royal, treasury, fronts_at) values ('testcrown', $1, 500, now())`, [crown]);
  await sql(`update public.characters set side = 'testcrown', gold = 1000 where id = any($1)`, [[king.heroId, subject.heroId]]); await sql(`update public.guilds set side = 'testcrown', independent = false where id = $1`, [crown]);
  const chest = () => num(`select treasury from public.crowns where side_id = 'testcrown'`), pay = (p, n, fromGuild = false) => p.call('kingdom_deposit', { p_gold: n, p_guild: fromGuild });
  for (const n of [0, -1000000, null]) for (const store of [false, true]) await fails(pay(king, n, store), 'e_crown_give');
  assert.deepEqual([await chest(), await gold(king), await treasury(crown)], [500, 1000, 1000]);
  await fails(pay(subject, 1001), 'e_crown_purse'); await fails(pay(king, 1001, true), 'e_crown_guild_gold');
  await pay(subject, 300); await pay(king, 200, true);
  assert.deepEqual([await chest(), await gold(subject), await treasury(crown)], [1000, 700, 800]);
  await fails(pay(lead, 10), 'e_crown_not_citizen');
  await sql('insert into public.kingdom_pledges (guild_id, founder) values ($1, $2)', [g, crown]);
  await assert.rejects(subject.call('kingdom_unpledge'), GameError);
  await lead.call('kingdom_unpledge'); assert.equal(await num('select count(*) from public.kingdom_pledges where guild_id = $1', [g]), 0);
});
