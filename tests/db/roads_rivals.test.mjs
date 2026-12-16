// v0.26.9: roads and rivals: bandits and plunder, escorts, robbing caravans, Wanted, guild caravan tolls.
import { before, test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();
before(async () => {
  await sql(`delete from public.trade_events`);
  await sql(`update public.trade_nation set mult = base`);
});

const zoneOf = async (where) => (await sql(`select z.id from public.zones z join public.regions r on r.id = z.region
   where not z.city and z.settlement is null and z.trade is null and z.dungeon is null and ${where} order by z.id limit 1`))[0].id;
async function hero(name, side, zone, level = 20, gold = 1000) {
  const p = await Player.create(name);
  await sql(`update public.characters set level = $2, gold = $3, side = $4, seen_at = now() where id = $1`, [p.heroId, level, gold, side]);
  await p.moveTo(zone);
  return p;
}
const cargo = async () => (await sql(`select id from public.resources where kind = 'cargo' order by tier, id limit 2`)).map((r) => r.id);
async function load(p, qty = 400) {
  const [a, b] = await cargo();
  for (const res of [a, b]) {
    await sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, $2, $3)
               on conflict (character_id, resource_id) do update set qty = $3`, [p.heroId, res, qty / 2]);
  }
  await sql(`update public.characters set gold = gold where id = $1`, [p.heroId]);
}
const units = async (p) => Number((await sql(`select public.trade_cargo_units($1) n`, [p.heroId]))[0].n);
const finish = (id, win) => sql(`select public.pvp_save(public.pvp_finish(p, $2)) from public.pvp_fights p where id = $1`, [id, win]);
const fightOf = async (p) => (await sql(`select * from public.pvp_fights where challenger = $1 order by id desc limit 1`, [p.heroId]))[0];

test('robbery: only loaded heroes, not in villages, not guildmates; same side is fine', async () => {
  const kz = await zoneOf(`r.side = 'kaldmark'`);
  const thief = await hero('Nightjar', 'kaldmark', kz);
  const mark = await hero('Wagoner', 'kaldmark', kz);
  await assert.rejects(thief.call('pvp_rob', { p_target: mark.heroId }), /no load worth robbing/);
  await load(mark);
  // A plain attack on your own side is still refused...
  await assert.rejects(thief.call('pvp_attack', { p_target: mark.heroId }), /serves your own side/);
  // ...but a robbery is not.
  const [{ village }] = await sql(`select tp.zone village from public.trade_posts tp where tp.size <> 'city' order by tp.zone limit 1`);
  await thief.moveTo(village); await mark.moveTo(village);
  await sql(`update public.characters set seen_at = now() where id in ($1, $2)`, [thief.heroId, mark.heroId]);
  await assert.rejects(thief.call('pvp_rob', { p_target: mark.heroId }), /village watch/);
  await thief.moveTo(kz); await mark.moveTo(kz);
  const near = await thief.call('nearby');
  const seen = near.here.find((h) => h.id === mark.heroId);
  assert.equal(seen.loaded, true);
  assert.equal(seen.wanted, false);
  const r = await thief.call('pvp_rob', { p_target: mark.heroId });
  assert.equal(r.status, 'active');
  assert.equal((await fightOf(thief)).rob, true);
});

test('a robber who wins takes a quarter of the load; in kingdom lands they become Wanted with a bounty', async () => {
  const kz = await zoneOf(`r.side = 'sunreach'`);
  const thief = await hero('Magpie', 'sunreach', kz, 20, 0);
  const mark = await hero('Carter', 'valdremar', kz, 20, 0);
  await load(mark, 400);
  await thief.call('pvp_rob', { p_target: mark.heroId });
  const th = await thief.hero();
  assert.ok(new Date(th.wanted_until) > new Date(Date.now() + 5.5 * 3600e3), 'Wanted for about 6 hours');
  assert.equal(Number(th.pvp_bounty), 50 * 20);
  await finish((await fightOf(thief)).id, 'a');
  assert.equal(await units(mark), 300);
  assert.equal(await units(thief), 100);
  const log = (await fightOf(thief)).log.map((l) => l.text ?? l.t ?? JSON.stringify(l)).join(' ');
  assert.match(log, /takes 100 units/);
  // Wanted: anyone may now attack the robber, even on their own side; cities shut their gates.
  const hunter = await hero('Lawkeeper', 'sunreach', kz, 20, 0);
  await sql(`update public.characters set pvp_safe_until = null where id = $1`, [thief.heroId]);
  const near = await hunter.call('nearby');
  assert.equal(near.here.find((h) => h.id === thief.heroId).wanted, true);
  await hunter.call('pvp_attack', { p_target: thief.heroId });
  await finish((await fightOf(hunter)).id, 'a');
  assert.equal(Number((await thief.hero()).pvp_bounty), 0, 'bounty claimed');
  assert.equal(Number((await hunter.hero()).gold), 1000);
  const [{ entry, city }] = await sql(`select r.id city, r.entry from public.regions r join public.zones z on z.id = r.entry
      where z.city and r.side = 'sunreach' limit 1`);
  const [{ ok }] = await sql(`select public.leg_ok($1, $2) ok`, [thief.heroId, city]);
  assert.equal(ok, false, 'no route leg into a city');
  await assert.rejects(sql(`select public.journey_leg($1, $2, now())`, [thief.heroId, city]), /turn you away/);
  void entry;
});

test('robbery in the neutral lands is no crime; an escort halves what robbers take', async () => {
  const nz = await zoneOf(`r.side = 'ashcross' and not r.water`);
  const thief = await hero('Kestrel', 'kaldmark', nz, 20, 0);
  const mark = await hero('Drayman', 'duskmere', nz, 20, 0);
  await load(mark, 400);
  await sql(`update public.characters set escort_until = now() + interval '1 hour' where id = $1`, [mark.heroId]);
  const near = await thief.call('nearby');
  assert.equal(near.here.find((h) => h.id === mark.heroId).escort, true);
  await thief.call('pvp_rob', { p_target: mark.heroId });
  const th = await thief.hero();
  assert.equal(th.wanted_until, null);
  assert.equal(Number(th.pvp_bounty), 0);
  await finish((await fightOf(thief)).id, 'a');
  assert.equal(await units(mark), 350);
  // The victim who wins keeps everything.
  const thief2 = await hero('Shrike', 'kaldmark', nz, 20, 0);
  await sql(`update public.characters set pvp_safe_until = null where id = $1`, [mark.heroId]);
  await thief2.call('pvp_rob', { p_target: mark.heroId });
  await finish((await fightOf(thief2)).id, 'b');
  assert.equal(await units(mark), 350);
});

test('bandits: loaded heroes meet them on the roads; beaten, the load is plundered', async () => {
  const p = await Player.create('Packhand');
  await sql(`update public.characters set level = 30 where id = $1`, [p.heroId]);
  const [{ m }] = await sql(`select public.road_bandit($1) m`, [p.heroId]);
  const [mon] = await sql(`select name, level from public.monsters where id = $1`, [m]);
  assert.match(mon.name, /bandit|brigand|highway|robber|outlaw|raider|cutthroat|cutpurse|corsair/i);
  const [{ c0 }] = await sql(`select public.bandit_chance($1) c0`, [p.heroId]);
  await sql(`update public.characters set escort_until = now() + interval '1 hour' where id = $1`, [p.heroId]);
  const [{ c1 }] = await sql(`select public.bandit_chance($1) c1`, [p.heroId]);
  assert.equal(Number(c0), 0.25);
  assert.equal(Number(c1), 0.125);
  await sql(`update public.characters set escort_until = null where id = $1`, [p.heroId]);
  await load(p, 400);
  const [{ lost }] = await sql(`select public.road_plunder($1) lost`, [p.heroId]);
  assert.equal(lost, 80);
  assert.equal(await units(p), 320);
  // Unloaded: nothing to plunder.
  const q = await Player.create('Emptyhand');
  assert.equal((await sql(`select public.road_plunder($1) n`, [q.heroId]))[0].n, 0);
});

test('escorts are hired at the Embassy by merchants: 25 gold x level an hour, at most 6 hours', async () => {
  const p = await Player.create('Guardbuyer');
  const [e] = await sql(`select id, city from public.city_spots where kind = 'embassy' order by id limit 1`);
  await sql(`update public.characters set level = 20, gold = 100000, location = $2, action = null where id = $1`, [p.heroId, e.city]);
  await sql(`update public.characters set city_spot = $2 where id = $1`, [p.heroId, e.id]);
  await assert.rejects(p.call('escort_hire', { p_hours: 2 }), /Register as a merchant/);
  await p.call('embassy_register');
  const g0 = Number((await p.hero()).gold);
  await p.call('escort_hire', { p_hours: 2 });
  assert.equal(g0 - Number((await p.hero()).gold), 2 * 25 * 20);
  await p.call('escort_hire', { p_hours: 9 });
  const st = await p.call('embassy_state');
  assert.ok(new Date(st.escort_until) <= new Date(Date.now() + 6 * 3600e3 + 5000), 'capped at 6 hours');
  assert.equal(st.escort_cost, 500);
});

test('guild caravan toll: outsiders hauling goods into the guild\'s land pay a share to the treasury', async () => {
  const lead = await Player.create('Tollmaster');
  const [{ gid }] = await sql(`insert into public.guilds (name, tag) values ('Road Wardens', 'RW') returning id gid`);
  await sql(`insert into public.guild_members (guild_id, character_id, rank) values ($1, $2, 'leader')`, [gid, lead.heroId]);
  await lead.call('guild_set_caravan_toll', { p_pct: 25 });
  assert.equal((await lead.call('caravan_toll_state')).pct, 10, 'clamped to 10%');
  const [rd] = await sql(`select rr.a, rr.b from public.region_roads rr join public.regions ra on ra.id = rr.a join public.regions rb on rb.id = rr.b
      join public.zones zb on zb.id = rb.entry where rr.kind is distinct from 'ship' and ra.open and rb.open and not ra.water and not rb.water
        and not zb.city and not public.on_isle(ra.id) and not public.on_isle(rb.id) order by rr.a, rr.b limit 1`);
  await sql(`update public.regions set owner_kind = 'guild', owner_ref = $2 where id = $1`, [rd.b, gid]);
  const trader = await Player.create('Tollpayer');
  const [{ entry }] = await sql(`select entry from public.regions where id = $1`, [rd.a]);
  await trader.moveTo(entry);
  await sql(`update public.characters set gold = 1000000 where id = $1`, [trader.heroId]);
  await load(trader, 400);
  const [{ due }] = await sql(`select coalesce((select toll from public.caravan_toll_due($1, $2)), 0) due`, [trader.heroId, rd.b]);
  assert.ok(Number(due) > 0);
  const t0 = Number((await sql(`select treasury from public.guilds where id = $1`, [gid]))[0].treasury);
  await sql(`select public.journey_leg($1, $2, now())`, [trader.heroId, rd.b]);
  const t1 = Number((await sql(`select treasury from public.guilds where id = $1`, [gid]))[0].treasury);
  assert.equal(t1 - t0, Number(due));
  // Members ride free; a plain member cannot set the toll.
  const mate = await Player.create('Tollmate');
  await sql(`insert into public.guild_members (guild_id, character_id, rank) values ($1, $2, 'member')`, [gid, mate.heroId]);
  await load(mate, 400);
  assert.equal((await sql(`select count(*)::int n from public.caravan_toll_due($1, $2)`, [mate.heroId, rd.b]))[0].n, 0);
  await assert.rejects(mate.call('guild_set_caravan_toll', { p_pct: 0 }), /leader and officers/);
});
