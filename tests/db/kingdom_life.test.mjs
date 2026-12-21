// v0.33.6: living player kingdoms: vassals, citizens, crown lands, treasury and upkeep, fronts with the old kingdoms,
// the War of the crown, the fall of a kingdom and giving up the crown.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const one = async (q, a) => (await sql(q, a))[0];
async function joinedLands(start, n) {
  const seen = [start];
  for (let i = 0; i < seen.length && seen.length < n; i++) {
    const next = await sql(`select x.id from (select case when a = $1 then b else a end id from public.region_roads where kind = 'road' and (a = $1 or b = $1)) x
                              join public.regions r on r.id = x.id where r.contestable and r.open order by 1`, [seen[i]]);
    for (const { id } of next) if (!seen.includes(id) && seen.length < n) seen.push(id);
  }
  return seen;
}
const own = (land, gid, name) => sql(`update public.regions set owner_kind = 'guild', owner_ref = $2, owner_name = $3, owner_since = now() - interval '5 days' where id = $1`, [land, gid, name]);
async function newGuild(name, tag, leader, { side = null, treasury = 1000000 } = {}) {
  const { id } = await one(`insert into public.guilds (name, tag, side, independent, treasury) values ($1, $2, $3, $4, $5) returning id`, [name, tag, side, side === null, treasury]);
  const p = await Player.create(leader);
  await sql(`update public.characters set side = $2 where id = $1`, [p.heroId, side ?? 'ashcross']);
  await sql(`insert into public.guild_members (guild_id, character_id, rank) values ($1, $2, 'leader')`, [id, p.heroId]);
  return { gid: id, p, name };
}
/** A crowned kingdom of n lands around a start land; `vassal`: how many of them an allied guild pledges. */
async function crowned(tag, start, { n = 8, vassal = 0, edict = 'forge' } = {}) {
  const f = await newGuild(`Royals ${tag}`, tag, `Mon${tag.toLowerCase()}`);
  await sql(`update public.guilds set glory = 300 where id = $1`, [f.gid]);
  await sql(`insert into public.guild_upgrades (guild_id, upgrade) values ($1, 'royal_charter')`, [f.gid]);
  const lands = await joinedLands(start, n);
  const olds = Object.fromEntries((await sql(`select id, side from public.regions where id = any($1)`, [lands])).map((r) => [r.id, r.side]));
  let v = null;
  if (vassal) {
    v = await newGuild(`Vassals ${tag}`, tag.slice(0, 3) + 'V', `Vas${tag.toLowerCase()}`);
    const { id: aid } = await one(`insert into public.alliances (name, ends_at) values ($1, now() + interval '7 days') returning id`, [`League ${tag}`]);
    await sql(`insert into public.alliance_members (alliance_id, guild_id) values ($1, $2), ($1, $3)`, [aid, f.gid, v.gid]);
  }
  for (const [i, l] of lands.entries()) await own(l, i >= n - vassal ? v.gid : f.gid, i >= n - vassal ? v.name : f.name);
  const { id: city } = await one(`insert into public.settlements (region, guild_id, type, name, x, y) select $1, $2, 'city', $3, r.x + 0.2, r.y from public.regions r where r.id = $1 returning id`,
    [lands[0], f.gid, `Seat ${tag}`]);
  for (const [res, q] of [['ingot_10', 30], ['plank_10', 30], ['ingot_5', 60]]) await sql('select public.guild_res_add($1, $2, $3)', [f.gid, res, q]);
  if (vassal) {
    await assert.rejects(f.p.call('kingdom_proclaim', { p_name: `Realm ${tag}`, p_capital: city, p_edict: edict }), /lands joined by roads/);
    await v.p.call('kingdom_pledge', { p_guild: f.gid });
  }
  await f.p.call('kingdom_proclaim', { p_name: `Realm ${tag}`, p_capital: city, p_edict: edict });
  await sql(`update public.kingdom_foundings set ends_at = now() - interval '1 second' where guild_id = $1`, [f.gid]);
  await sql('select public.kingdom_settle()');
  const { side } = await one('select side from public.guilds where id = $1', [f.gid]);
  assert.match(side, /^crown_/);
  const { zone } = await one('select zone from public.settlements where id = $1', [city]);
  return { ...f, lands, olds, city, zone, side, v };
}
const crownRow = (side) => one('select * from public.crowns where side_id = $1', [side]);
const sideOfLand = async (id) => (await one('select side from public.regions where id = $1', [id])).side;

test('an ally pledges its lands, becomes a vassal at the crowning, and every held land turns into a crown land', async () => {
  const k = await crowned('VASS', 'cl_mistvia', { vassal: 3 });
  const v = await one('select side, independent from public.guilds where id = $1', [k.v.gid]);
  assert.deepEqual(v, { side: k.side, independent: false });
  assert.equal((await one('select side from public.characters where id = $1', [k.v.p.heroId])).side, k.side);
  for (const l of k.lands) assert.equal(await sideOfLand(l), k.side);
  const st = await k.v.p.call('kingdom_state');
  assert.equal(st.crown.size, 8);
  assert.equal(st.crown.citizens_max, 120);
  assert.equal(st.crown.guilds.length, 2);
  assert.equal(st.crown.guilds[0].royal, true);
  assert.equal((await one(`select count(*)::int n from public.city_spots where kind = 'court' and npc = $1 and city = $2`, [k.side, k.zone])).n, 1);

  // Only the Monarch rules; the royal guild cannot walk out, the vassal can, and its lands go with it.
  await assert.rejects(k.v.p.call('kingdom_tax', { p_pct: 3 }), /Only a Monarch/);
  await assert.rejects(k.p.call('guild_declare_independence'), /cannot break away from its own crown/);
  await k.v.p.call('guild_declare_independence');
  await sql('select public.kingdom_settle()');
  assert.equal((await k.p.call('kingdom_state')).crown.size, 5);
  assert.equal(await sideOfLand(k.lands[7]), k.olds[k.lands[7]]);

  // It asks again; the Monarch accepts.
  await k.v.p.call('kingdom_pledge', { p_guild: k.gid });
  assert.equal((await k.p.call('kingdom_state')).pledges.length, 1);
  await k.p.call('kingdom_vassal', { p_guild: k.v.gid, p_accept: true });
  assert.equal((await k.p.call('kingdom_state')).crown.size, 8);
  assert.equal(await sideOfLand(k.lands[7]), k.side);
});

test('heroes join a player kingdom up to 15 per land; newcomers from the isle land in its capital', async () => {
  const k = await crowned('CITZ', 'cl_mistvia');
  await sql(`update public.combat_tune set val = 0 where key = 'crown_citizens'`);   // no room
  const w = await Player.create('Citizenone');
  await sql(`update public.characters set level = 30, gold = 100000, side = 'kaldmark', side_since = null, location = 'skarnhold' where id = $1`, [w.heroId]);
  await assert.rejects(w.call('change_side', { p_side: k.side }), /is full/);
  await sql(`update public.combat_tune set val = 15 where key = 'crown_citizens'`);
  await w.call('change_side', { p_side: k.side });
  assert.equal((await one('select side, gold from public.characters where id = $1', [w.heroId])).side, k.side);

  const { min_level: lv } = await one('select min_level from public.regions where id = $1', [k.lands[0]]);
  const n = await Player.create('Citizentwo');
  await sql(`update public.characters set level = $2, side = null, location = 'hearthmoor' where id = $1`, [n.heroId, Math.max(10, lv - 6)]);
  await sql(`update public.characters set city_spot = 'hm_harbour' where id = $1`, [n.heroId]);
  if (lv - 6 >= 10) await assert.rejects(n.call('choose_side', { p_side: k.side }), /too dangerous for a newcomer/);
  await sql(`update public.characters set level = $2 where id = $1`, [n.heroId, Math.max(10, lv)]);
  await n.call('choose_side', { p_side: k.side });
  assert.equal((await one('select location from public.characters where id = $1', [n.heroId])).location, k.zone);
  const b = await n.call('war_board');
  assert.equal(b.at_capital, true);
});

test('the crown treasury: tax on collected gold, deposits, grants, upkeep, and lands lost when it stays unpaid', async () => {
  const k = await crowned('GOLD', 'cl_cinderdeep');
  await assert.rejects(k.p.call('kingdom_tax', { p_pct: 11 }), /0 to 10 percent/);
  await k.p.call('kingdom_tax', { p_pct: 10 });
  const { id: vil, zone } = await one(`insert into public.settlements (region, guild_id, type, name, x, y, stash) select $1, $2, 'village', 'Taxed Village', r.x - 0.3, r.y, 1000 from public.regions r where r.id = $1 returning id, zone`, [k.lands[1], k.gid]);
  const z = zone ?? (await one('select zone from public.settlements where id = $1', [vil])).zone;
  await sql(`update public.characters set location = $2, gold = 5000 where id = $1`, [k.p.heroId, z]);
  const t0 = Number((await one('select treasury from public.guilds where id = $1', [k.gid])).treasury);
  const got = Number(await k.p.call('settlement_collect', { p_id: vil }));
  assert.ok(got >= 1000);
  assert.equal(Number((await crownRow(k.side)).treasury), Math.floor(got * 0.1));
  assert.equal(Number((await one('select treasury from public.guilds where id = $1', [k.gid])).treasury) - t0, got - Math.floor(got * 0.1));

  await sql('update public.crowns set treasury = 0 where side_id = $1', [k.side]);
  await assert.rejects(k.p.call('kingdom_deposit', { p_gold: 6000 }), /do not have that much/);
  await k.p.call('kingdom_deposit', { p_gold: 1000 });
  await k.p.call('kingdom_deposit', { p_gold: 4000, p_guild: true });
  await k.p.call('kingdom_grant', { p_guild: k.gid, p_gold: 500 });
  await assert.rejects(k.p.call('kingdom_grant', { p_guild: k.gid, p_gold: 50000 }), /does not hold that much/);
  assert.equal(Number((await crownRow(k.side)).treasury), 4500);

  const day = async () => { await sql(`update public.crowns set upkeep_at = now() where side_id = $1`, [k.side]); await sql('select public.kingdom_settle()'); return crownRow(k.side); };
  assert.equal(Number((await day()).treasury), 500);      // 8 lands x 500
  assert.equal((await day()).unpaid, 1);
  assert.equal((await day()).unpaid, 2);
  assert.equal((await k.p.call('kingdom_state')).crown.size, 8);
  await day();
  let c = (await k.p.call('kingdom_state')).crown;
  assert.equal(c.size, 7);
  const gone = c.lands.find((l) => l.lapsed);
  assert.notEqual(gone.id, k.lands[0]);
  assert.equal(await sideOfLand(gone.id), k.olds[gone.id]);
  assert.equal((await one('select owner_ref from public.regions where id = $1', [gone.id])).owner_ref, k.gid);
  await day();
  assert.equal((await k.p.call('kingdom_state')).crown.size, 6);
  // Paid again: one land a day comes back.
  await sql('update public.crowns set treasury = 100000 where side_id = $1', [k.side]);
  assert.equal((await day()).unpaid, 0);
  assert.equal((await k.p.call('kingdom_state')).crown.size, 7);
  await day();
  assert.equal((await k.p.call('kingdom_state')).crown.size, 8);
  // The capital is never the outermost land.
  await sql(`update public.crown_lands set lapsed_at = now() where side_id = $1 and region <> $2`, [k.side, k.lands[0]]);
  assert.equal((await one('select public.crown_outermost($1) r', [k.side])).r, null);
});

test('after 14 days the bordering kingdoms open fronts; a full meter means tribute', async () => {
  const k = await crowned('FRNT', 'cl_mistvia');
  assert.equal((await sql('select 1 from public.war_fronts where a = $1', [k.side])).length, 0);
  // Give the realm a border with an old kingdom, whatever the lands around it are.
  const { id: out } = await one(`select case when rr.a = any($1) then rr.b else rr.a end id from public.region_roads rr join public.regions r on r.id = case when rr.a = any($1) then rr.b else rr.a end
     where rr.kind = 'road' and (rr.a = any($1)) <> (rr.b = any($1)) and r.open limit 1`, [k.lands]);
  await sql(`update public.regions set side = 'kaldmark' where id = $1`, [out]);
  await sql(`update public.crowns set fronts_at = now() where side_id = $1`, [k.side]);
  await sql('select public.kingdom_settle()');
  const fr = await sql('select * from public.war_fronts where a = $1', [k.side]);
  assert.ok(fr.length >= 1 && fr.length <= 2);
  assert.ok((await k.p.call('war_board')).fronts.some((f) => f.id === fr[0].id && f.mine));

  await sql('update public.crowns set treasury = 7000 where side_id = $1', [k.side]);
  const tick = async (m) => { await sql(`update public.war_fronts set meter = $2, pending = $3 where id = $1`, [fr[0].id, m, m > 0 ? 40 : -40]); await sql('select public.war_tick()'); };
  await tick(90);
  assert.equal(Number((await crownRow(k.side)).treasury), 12000);
  assert.equal((await one('select meter from public.war_fronts where id = $1', [fr[0].id])).meter, 0);
  await tick(-90);
  await tick(-90);
  assert.equal(Number((await crownRow(k.side)).treasury), 2000);
  assert.equal((await k.p.call('kingdom_state')).crown.size, 8);
  await tick(-90);   // 2,000 of 5,000: the outermost land goes
  assert.equal(Number((await crownRow(k.side)).treasury), 0);
  assert.equal((await one('select public.crown_size($1) n', [k.side])).n, 7);
});

test('the War of the crown: the capital can be claimed at 4 lands or fewer, its battle takes 3 hours, and its fall ends the kingdom', async () => {
  const k = await crowned('FALL', 'cl_mistvia');
  const foe = await newGuild('Crown Takers', 'CTKR', 'Crowntaker', { side: 'kaldmark' });
  const cap = k.lands[0];
  const declare = () => foe.p.call('war_declare', { p_guild: k.gid, p_claims: [cap], p_hours: 3 });
  await assert.rejects(declare(), /capital of a kingdom with 8 crown lands/);
  await sql(`update public.crown_lands set lapsed_at = now() where region = any($1)`, [k.lands.slice(4)]);
  const w = await declare();
  await sql(`update public.guild_wars set status = 'open', opens_at = now() where id = $1`, [w]);
  // Neither terms nor a peace can hand the capital over.
  await assert.rejects(foe.p.call('war_peace', { p_war: w, p_terms: { gold: 0, payer: 'd', land: cap, pact_days: 0 } }), /cannot be handed over by terms/);

  const { min_level: lv } = await one('select min_level from public.regions where id = $1', [cap]);
  const { id: z } = await one('select id from public.zones where region = $1 and settlement is null order by min_level limit 1', [cap]);
  await sql(`update public.characters set level = $2, gold = 100000, location = $3 where id = $1`, [foe.p.heroId, Math.max(20, lv), z]);
  // Back above 4 lands: no siege.
  await sql(`update public.crown_lands set lapsed_at = null where region = $1`, [k.lands[4]]);
  await assert.rejects(foe.p.call('siege_declare', { p_region: cap }), /only when 4 or fewer/);
  await sql(`update public.crown_lands set lapsed_at = now() where region = $1`, [k.lands[4]]);
  const sid = await foe.p.call('siege_declare', { p_region: cap });
  const s = await one(`select crown_soldiers, extract(epoch from ends_at - declared_at)::int secs, garrison_max from public.sieges where id = $1`, [sid]);
  assert.equal(s.secs, 10800);
  assert.equal(s.crown_soldiers, 30);
  await assert.rejects(k.p.call('kingdom_abdicate'), /while the capital is besieged/);
  // A vassal guild outside any alliance defends the capital with the royal guild, and only there.
  const v = await newGuild('Loyal Vassals', 'LOYV', 'Loyalone', { side: k.side });
  await sql(`update public.characters set level = 30, location = $2, seen_at = now() where id = $1`, [v.p.heroId, z]);
  const field = async (land) => (await one('select public.siege_side_heroes($1, $2) h', [land, k.gid])).h;
  assert.ok((await field(cap)).includes(v.p.heroId));
  assert.ok(!(await field(k.lands[1])).includes(v.p.heroId));

  await sql('update public.crowns set treasury = 4000, upkeep_at = now() + interval \'1 day\' where side_id = $1', [k.side]);
  const t0 = Number((await one('select treasury from public.guilds where id = $1', [foe.gid])).treasury);
  const g0 = Number((await one('select glory from public.guilds where id = $1', [foe.gid])).glory);
  await sql(`select public.siege_won($1, 'Test.')`, [sid]);
  await sql('select public.kingdom_settle()');
  assert.equal((await one('select kind from public.sides where id = $1', [k.side])).kind, 'fallen');
  assert.equal((await one('select guild_id from public.settlements where id = $1', [k.city])).guild_id, foe.gid);
  const f = await one('select treasury, glory from public.guilds where id = $1', [foe.gid]);
  assert.equal(Number(f.treasury) - t0, 4000);
  assert.ok(Number(f.glory) - g0 >= 20);
  assert.deepEqual(await one('select side, independent from public.guilds where id = $1', [k.gid]), { side: 'ashcross', independent: true });
  for (const l of k.lands) assert.equal(await sideOfLand(l), k.olds[l]);
  assert.equal((await one('select owner_ref from public.regions where id = $1', [k.lands[1]])).owner_ref, k.gid);
  assert.equal((await sql(`select 1 from public.city_spots where kind = 'court' and npc = $1`, [k.side])).length, 0);
  assert.equal((await sql('select 1 from public.crown_lands where side_id = $1', [k.side])).length, 0);

  // Its heroes choose again once for free; the old royal guild waits 30 days; nobody joins a fallen kingdom.
  let st = await k.p.call('kingdom_state');
  assert.equal(st.exile, true);
  assert.equal(st.crown, null);
  assert.ok(st.reqs.wait_until);
  await assert.rejects(k.p.call('kingdom_proclaim', { p_name: 'Again', p_capital: k.city, p_edict: 'forge' }), /waits 30 days/);
  await sql(`update public.characters set location = 'skarnhold', gold = 7 where id = $1`, [k.p.heroId]);
  await assert.rejects(k.p.call('change_side', { p_side: k.side }), /has fallen/);
  await k.p.call('change_side', { p_side: 'kaldmark' });
  assert.deepEqual(await one('select side, gold from public.characters where id = $1', [k.p.heroId]), { side: 'kaldmark', gold: 7 });
  st = await k.p.call('kingdom_state');
  assert.equal(st.exile, false);
});

test('giving up the crown returns the treasury to the royal guild; losing the royal guild ends the kingdom too', async () => {
  const k = await crowned('QUIT', 'cl_mistvia');
  await sql('update public.crowns set treasury = 2500 where side_id = $1', [k.side]);
  const t0 = Number((await one('select treasury from public.guilds where id = $1', [k.gid])).treasury);
  await k.p.call('kingdom_abdicate');
  assert.equal(Number((await one('select treasury from public.guilds where id = $1', [k.gid])).treasury) - t0, 2500);
  assert.equal((await one('select kind from public.sides where id = $1', [k.side])).kind, 'fallen');

  const d = await crowned('GONE', 'cl_cinderdeep');
  await d.p.call('guild_disband');
  await sql('select public.kingdom_settle()');
  assert.equal((await one('select kind from public.sides where id = $1', [d.side])).kind, 'fallen');
  assert.equal((await one('select side from public.characters where id = $1', [d.p.heroId])).side, 'ashcross');
});

test('crown helpers are not callable by players', async () => {
  const p = await Player.create('Helperpeek');
  await assert.rejects(p.call('crown_settle'), /permission denied/);
  await assert.rejects(p.call('kingdom_fall', { p_side: 'kaldmark', p_why: 'x', p_to: null, p_conquered: true }), /permission denied/);
  await assert.rejects(p.call('crown_tax', { p_guild: null, p_gold: 1 }), /permission denied/);
  await assert.rejects(p.call('crown_size', { p_side: 'kaldmark' }), /permission denied/);
});
