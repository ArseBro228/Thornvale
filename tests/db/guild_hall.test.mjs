// v0.33.4: Guild Hall upgrades. Stars open tiers, the leader buys at a capital's Guild Hall with gold and materials,
// and the upgrades feed guild_fx (garrison price and size, war price, claims, repairs, muster, soldiers' health).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const one = async (q, a) => (await sql(q, a))[0];
async function guild(name, tag, glory = 0, side = 'kaldmark') {
  const { id } = await one(`insert into public.guilds (name, tag, side, treasury, glory) values ($1, $2, $3, 1000000, $4) returning id`,
    [name, tag, side, glory]);
  return id;
}
async function leader(name, gid, at = 'skarnhold_guildhall') {
  const p = await Player.create(name);
  await sql(`insert into public.guild_members (guild_id, character_id, rank) values ($1, $2, 'leader')`, [gid, p.heroId]);
  if (at) {
    const sp = await one('select city from public.city_spots where id = $1', [at]);
    await place(p, sp.city, at);
  }
  return p;
}
// Two steps: a trigger puts a hero who enters a city at its gate.
async function place(p, city, spot) {
  await sql(`update public.characters set location = $2, action = null, level = 40 where id = $1`, [p.heroId, city]);
  await sql(`update public.characters set city_spot = $2 where id = $1`, [p.heroId, spot]);
}
const store = (gid, res, qty) => sql('select public.guild_res_add($1, $2, $3)', [gid, res, qty]);
const fx = async (gid, eff) => Number((await one('select public.guild_fx($1, $2) v', [gid, eff])).v);
const treasury = async (gid) => Number((await one('select treasury from public.guilds where id = $1', [gid])).treasury);

test('stars open tiers; the leader buys at a capital Guild Hall with gold and materials', async () => {
  const gid = await guild('Hall Builders', 'HALB', 35);   // 2 stars
  const p = await leader('Hallbuilder', gid);
  let st = await p.call('guild_hall_state');
  assert.equal(st.stars, 2);
  assert.equal(st.hall, 'Skarnhold');
  assert.equal(st.upgrades.length, 9);

  await assert.rejects(p.call('guild_upgrade_buy', { p_upgrade: 'quartermaster' }), /needs 20 Oak Plank/);
  await store(gid, 'plank_2', 15);
  await sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, 'plank_2', 10)
             on conflict (character_id, resource_id) do update set qty = 10`, [p.heroId]);
  const t0 = await treasury(gid);
  st = await p.call('guild_upgrade_buy', { p_upgrade: 'quartermaster' });
  assert.equal(t0 - (await treasury(gid)), 5000);
  assert.equal(Number((await one(`select qty from public.guild_resources where guild_id = $1 and resource_id = 'plank_2'`, [gid])).qty), 0);
  assert.equal(Number((await one(`select qty from public.character_resources where character_id = $1 and resource_id = 'plank_2'`, [p.heroId])).qty), 5);
  assert.equal(st.upgrades.find((u) => u.id === 'quartermaster').on, true);
  await assert.rejects(p.call('guild_upgrade_buy', { p_upgrade: 'quartermaster' }), /already has the Quartermaster/);
  await store(gid, 'ingot_4', 100);
  await assert.rejects(p.call('guild_upgrade_buy', { p_upgrade: 'fourth_claim' }), /needs 3 stars/);

  // Only at the Guild Hall of a capital, and only the leader.
  await place(p, 'rimeholt', 'rimeholt_guildhall');
  assert.equal((await p.call('guild_hall_state')).hall, null);
  await store(gid, 'plank_2', 20);
  await assert.rejects(p.call('guild_upgrade_buy', { p_upgrade: 'banner' }), /Guild Hall of a kingdom capital/);
  const o = await Player.create('Hallofficer');
  await sql(`insert into public.guild_members (guild_id, character_id, rank) values ($1, $2, 'officer')`, [gid, o.heroId]);
  await place(o, 'ashcross', 'ashcross_guildhall');
  await assert.rejects(o.call('guild_upgrade_buy', { p_upgrade: 'banner' }));
  await place(p, 'ashcross', 'ashcross_guildhall');
  await p.call('guild_upgrade_buy', { p_upgrade: 'banner' });
  const b = await p.call('guild_banners');
  assert.ok(b[gid], 'the banner flies');
  const lad = await p.call('guild_ladder');
  assert.equal(lad.guilds.find((x) => x.id === gid).banner, true);
});

test('upgrades change garrison price and size, war price and claims; losing stars switches them off', async () => {
  const gid = await guild('Hall Keepers', 'HALK', 200);   // 4 stars
  for (const u of ['quartermaster', 'war_chest', 'fourth_claim', 'barracks', 'masons', 'outriders', 'drill_yard']) {
    await sql('insert into public.guild_upgrades (guild_id, upgrade) values ($1, $2)', [gid, u]);
  }
  assert.equal(await fx(gid, 'u_garrison_cost'), 0.1);
  assert.equal(await fx(gid, 'g_repair'), 0.25);
  assert.equal(await fx(gid, 'g_muster'), 0.15);
  assert.equal(await fx(gid, 'g_sold_hp'), 0.15);
  assert.equal(Number((await one('select public.war_claims_max($1) n', [gid])).n), 4);

  const { id: sid } = await one(`insert into public.settlements (region, guild_id, type, name, x, y, level) select 'sedgemoor', $1, 'village', 'Keep Village', r.x + 0.3, r.y, 1
                                   from public.regions r where r.id = 'sedgemoor' returning id`, [gid]);
  const base = Number((await one('select t.max_soldiers m from public.settlement_types t where id = $1', ['village'])).m);
  const mx = Number((await one('select public.settlement_soldiers_max(s) m from public.settlements s where id = $1', [sid])).m);
  assert.equal(mx, Math.floor(base * 1.25));

  const p = await leader('Hallkeeper', gid, null);
  const up = Number((await one('select public.soldier_upkeep() u')).u);
  const t0 = await treasury(gid);
  await p.call('settlement_garrison', { p_id: sid, p_soldiers: 5 });
  assert.equal(t0 - (await treasury(gid)), Math.ceil(5 * up * 0.9));

  // War chest and the fourth claim.
  const foe = await guild('Hall Targets', 'HALT', 0, 'sunreach');
  await leader('Halltarget', foe, null);
  const lands = (await sql(`select id from public.regions where contestable and open and owner_kind is distinct from 'guild' order by min_level, id limit 4`)).map((r) => r.id);
  for (const l of lands) await sql(`update public.regions set owner_kind = 'guild', owner_ref = $2, owner_name = 'x', owner_since = now() - interval '3 days' where id = $1`, [l, foe]);
  const q = await p.call('war_quote', { p_guild: foe });
  assert.equal(q.chest_x, 0.9);
  assert.equal(q.max_claims, 4);
  const t1 = await treasury(gid);
  await p.call('war_declare', { p_guild: foe, p_claims: lands, p_hours: 3 });
  const tiers = q.lands.filter((l) => lands.includes(l.id)).reduce((s, l) => s + l.cost, 0);
  assert.equal(t1 - (await treasury(gid)), Math.round((2000 + tiers) * q.mult));

  // Glory fades below 3 stars: tiers 3 and 4 switch off, nothing is refunded.
  await sql('update public.guilds set glory = 40 where id = $1', [gid]);
  assert.equal(Number((await one('select public.war_claims_max($1) n', [gid])).n), 3);
  assert.equal(await fx(gid, 'g_sold_hp'), 0);
  assert.equal(await fx(gid, 'u_garrison_cost'), 0.1);
  assert.equal(Number((await one('select count(*) n from public.guild_upgrades where guild_id = $1', [gid])).n), 7);
});

test('helpers are not callable by players', async () => {
  const p = await Player.create('Hallpeeker');
  for (const fn of ['guild_upgrade_on', 'war_claims_max']) {
    await assert.rejects(p.call(fn, fn === 'guild_upgrade_on' ? { p_guild: null, p_upgrade: 'banner' } : { p_guild: null }), /permission denied/);
  }
});
