// v0.33.5: founding a kingdom. A 5-star independent guild with the Royal charter, 8 lands joined by roads and a city
// proclaims a kingdom, holds it through a 7 day coronation and is crowned as a new side.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const one = async (q, a) => (await sql(q, a))[0];
// n lands joined by roads, breadth first from a start land.
async function joinedLands(start, n) {
  const seen = [start];
  for (let i = 0; i < seen.length && seen.length < n; i++) {
    const next = await sql(`select x.id from (select case when a = $1 then b else a end id from public.region_roads where kind = 'road' and (a = $1 or b = $1)) x
                              join public.regions r on r.id = x.id where r.contestable and r.open order by 1`, [seen[i]]);
    for (const { id } of next) if (!seen.includes(id) && seen.length < n) seen.push(id);
  }
  return seen;
}
async function founders(name, tag, start, n = 8) {
  const { id: gid } = await one(`insert into public.guilds (name, tag, side, independent, treasury, glory) values ($1, $2, null, true, 1000000, 300) returning id`, [name, tag]);
  await sql(`insert into public.guild_upgrades (guild_id, upgrade) values ($1, 'royal_charter')`, [gid]);
  const lands = await joinedLands(start, n);
  assert.equal(lands.length, n, `${n} joined lands around ${start}`);
  for (const l of lands) {
    await sql(`update public.regions set owner_kind = 'guild', owner_ref = $2, owner_name = $3, owner_since = now() - interval '5 days' where id = $1`, [l, gid, name]);
  }
  const { id: city } = await one(`insert into public.settlements (region, guild_id, type, name, x, y) select $1, $2, 'city', $3, r.x + 0.2, r.y from public.regions r where r.id = $1 returning id`,
    [lands[0], gid, `${name} Seat`.slice(0, 30)]);
  for (const [res, q] of [['ingot_10', 30], ['plank_10', 30], ['ingot_5', 60]]) await sql('select public.guild_res_add($1, $2, $3)', [gid, res, q]);
  const p = await Player.create(name.split(' ')[0] + 'lord');
  await sql(`insert into public.guild_members (guild_id, character_id, rank) values ($1, $2, 'leader')`, [gid, p.heroId]);
  return { gid, lands, city, p };
}
const treasury = async (gid) => Number((await one('select treasury from public.guilds where id = $1', [gid])).treasury);

test('a guild proclaims a kingdom, is open to war during the coronation, and is crowned on day 7', async () => {
  const f = await founders('Crown Seekers', 'CRSK', 'cl_mistvia');
  let st = await f.p.call('kingdom_state');
  assert.equal(st.reqs.realm, 8);
  assert.equal(st.reqs.charter, true);
  assert.equal(st.cities.length, 1);
  assert.equal(st.edicts.length, 6);

  await assert.rejects(f.p.call('kingdom_proclaim', { p_name: 'X', p_capital: f.city, p_edict: 'forge' }), /3 to 30 letters/);
  await assert.rejects(f.p.call('kingdom_proclaim', { p_name: 'Kaldmark', p_capital: f.city, p_edict: 'forge' }), /already a kingdom called/);
  await assert.rejects(f.p.call('kingdom_proclaim', { p_name: 'Seekerland', p_capital: f.city, p_edict: 'nope' }), /royal edict/);
  const t0 = await treasury(f.gid);
  st = await f.p.call('kingdom_proclaim', { p_name: 'Seekerland', p_capital: f.city, p_edict: 'forge' });
  assert.equal(t0 - (await treasury(f.gid)), 100000);
  assert.equal(st.mine.status, 'coronation');
  assert.equal(Number((await one(`select qty from public.guild_resources where guild_id = $1 and resource_id = 'ingot_10'`, [f.gid])).qty), 0);
  assert.match((await one(`select body from public.chat_messages where kind = 'system' order by id desc limit 1`)).body, /proclaims the Kingdom of Seekerland/);
  await assert.rejects(f.p.call('kingdom_proclaim', { p_name: 'Seekertwo', p_capital: f.city, p_edict: 'forge' }), /already under way/);

  // No new-land shield and no outnumber surcharge while being crowned.
  await sql(`update public.regions set owner_since = now() where owner_ref = $1`, [f.gid]);
  const { id: foe } = await one(`insert into public.guilds (name, tag, side, treasury) values ('Crown Breakers', 'CRBK', 'kaldmark', 100000) returning id`);
  const fp = await Player.create('Crownbreaker');
  await sql(`insert into public.guild_members (guild_id, character_id, rank) values ($1, $2, 'leader')`, [foe, fp.heroId]);
  for (let i = 0; i < 4; i++) {
    const x = await Player.create('Breakerfriend' + 'abcd'[i]);
    await sql(`insert into public.guild_members (guild_id, character_id, rank) values ($1, $2, 'member')`, [foe, x.heroId]);
  }
  const q = await fp.call('war_quote', { p_guild: f.gid });
  assert.equal(q.blocked, null);
  assert.equal(Number(q.outnumber_x), 1);

  // Day 7: crowned.
  await sql(`update public.kingdom_foundings set ends_at = now() - interval '1 second' where guild_id = $1`, [f.gid]);
  await sql('select public.kingdom_settle()');
  const g = await one('select side, independent from public.guilds where id = $1', [f.gid]);
  assert.match(g.side, /^crown_/);
  assert.equal(g.independent, false);
  const s = await one('select * from public.sides where id = $1', [g.side]);
  assert.equal(s.kind, 'crown');
  assert.equal(s.name, 'Seekerland');
  assert.equal(s.capital, 'Crown Seekers Seat');
  assert.equal(Number(s.fx.craft_speed), 0.1);
  assert.equal((await one('select side from public.characters where id = $1', [f.p.heroId])).side, g.side);
  st = await f.p.call('kingdom_state');
  assert.equal(st.kingdoms.length, 1);
  await assert.rejects(f.p.call('kingdom_proclaim', { p_name: 'Seekertwo', p_capital: f.city, p_edict: 'forge' }), /already rules a kingdom/);

  // Another hero swears to the new crown (v0.33.6; the rest is in kingdom_life.test.mjs).
  const w = await Player.create('Wouldbecitizen');
  await sql(`update public.characters set level = 10, side = null, location = (select id from public.zones where name = 'Skarnhold' and city) where id = $1`, [w.heroId]);
  await w.call('choose_side', { p_side: g.side });
  assert.equal((await one('select side from public.characters where id = $1', [w.heroId])).side, g.side);
});

test('a realm that falls below 8 lands fails its coronation and gets half the gold back; giving up does too', async () => {
  const f = await founders('Short Crowns', 'SHCR', 'cl_cinderdeep');
  await f.p.call('kingdom_proclaim', { p_name: 'Shortreach', p_capital: f.city, p_edict: 'harvest' });
  const t0 = await treasury(f.gid);
  await sql(`update public.regions set owner_ref = gen_random_uuid()::text where id = $1`, [f.lands[7]]);
  await sql('select public.kingdom_settle()');
  const k = await one('select status, reason from public.kingdom_foundings where guild_id = $1', [f.gid]);
  assert.equal(k.status, 'failed');
  assert.match(k.reason, /fell to 7 lands/);
  assert.equal((await treasury(f.gid)) - t0, 50000);

  // Not enough land: refused.
  await assert.rejects(f.p.call('kingdom_proclaim', { p_name: 'Shortreach', p_capital: f.city, p_edict: 'harvest' }), /needs 8 lands joined by roads/);

  const g2 = await founders('Quit Crowns', 'QTCR', 'cl_first_grey_halls');
  await g2.p.call('kingdom_proclaim', { p_name: 'Quitland', p_capital: g2.city, p_edict: 'mercy' });
  const t1 = await treasury(g2.gid);
  await g2.p.call('kingdom_abandon');
  assert.equal((await treasury(g2.gid)) - t1, 50000);
  assert.equal((await one('select status from public.kingdom_foundings where guild_id = $1', [g2.gid])).status, 'abandoned');
});

test('at most 2 player kingdoms at a time; only with the charter and independent', async () => {
  const a = await founders('First Crown', 'FSTC', 'cl_mistvia');
  const b = await founders('Second Crown', 'SNDC', 'cl_cinderdeep');
  const c = await founders('Third Crown', 'THDC', 'cl_first_grey_halls');
  await a.p.call('kingdom_proclaim', { p_name: 'Firstland', p_capital: a.city, p_edict: 'forge' });
  await b.p.call('kingdom_proclaim', { p_name: 'Secondland', p_capital: b.city, p_edict: 'roads' });
  await assert.rejects(c.p.call('kingdom_proclaim', { p_name: 'Thirdland', p_capital: c.city, p_edict: 'shield' }), /at most 2 player kingdoms/);
  await sql(`delete from public.kingdom_foundings where guild_id in ($1, $2)`, [a.gid, b.gid]);
  await sql(`update public.guilds set glory = 100 where id = $1`, [c.gid]);   // 3 stars: the charter switches off
  await assert.rejects(c.p.call('kingdom_proclaim', { p_name: 'Thirdland', p_capital: c.city, p_edict: 'shield' }), /needs the Royal charter/);
  await sql(`update public.guilds set glory = 300, independent = false, side = 'kaldmark' where id = $1`, [c.gid]);
  await assert.rejects(c.p.call('kingdom_proclaim', { p_name: 'Thirdland', p_capital: c.city, p_edict: 'shield' }), /Only an independent guild/);
});

test('kingdom helpers are not callable by players', async () => {
  const p = await Player.create('Crownpeeker');
  await assert.rejects(p.call('kingdom_settle'), /permission denied/);
  await assert.rejects(p.call('realm_lands', { p_guild: null, p_region: 'lisle_fens' }), /permission denied/);
});
