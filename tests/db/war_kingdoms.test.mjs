// v0.33.2: kingdom fronts and guild wars, plunder and contract war score, bullying, the underdog bonus,
// reinforcements, sieges from next door and crown soldiers.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const LAND = 'lisle_fens';
const zoneIn = async (r) => (await sql(`select id from public.zones where region = $1 and not city and settlement is null order by id limit 1`, [r]))[0].id;
async function guild(name, tag, side = 'kaldmark', independent = false) {
  const [{ id }] = await sql(`insert into public.guilds (name, tag, side, independent, treasury) values ($1, $2, $3, $4, 100000) returning id`,
    [name, tag, side, independent]);
  return id;
}
async function member(name, gid, rank = 'leader', where = LAND) {
  const p = await Player.create(name);
  await sql(`insert into public.guild_members (guild_id, character_id, rank) values ($1, $2, $3)`, [gid, p.heroId, rank]);
  await sql(`update public.characters set level = 40, gold = 100000, seen_at = now() where id = $1`, [p.heroId]);
  await p.moveTo(await zoneIn(where));
  await sql(`update public.characters set seen_at = now() where id = $1`, [p.heroId]);
  return p;
}
const holdLand = (gid) => sql(`update public.regions set owner_kind = 'guild', owner_ref = $2, owner_name = 'Holders', owner_since = now() - interval '5 days'
                               where id = $1`, [LAND, gid]);
async function openWar(att, def) {
  const [{ id }] = await sql(`with w as (insert into public.guild_wars (attacker, defender, claims, opens_at, ends_at, status)
               values ($1, $2, array[$3], now(), now() + interval '7 days', 'open') returning id),
             s as (insert into public.war_sides (war_id, guild_id, side, joined_at)
                   select id, $1, 'a', now() from w union all select id, $2, 'd', now() from w)
             select id from w`, [att, def, LAND]);
  return Number(id);
}
const war = async (id) => (await sql('select * from public.guild_wars where id = $1', [id]))[0];
const lastSiege = async () => (await sql(`select * from public.sieges order by id desc limit 1`))[0];
const fightOf = async (sid) => (await sql(`select * from public.pvp_fights where siege_id = $1 order by id desc limit 1`, [sid]))[0];

test('a land taken from a guild of another kingdom pushes the front; plunder and contracts score', async () => {
  const att = await guild('Crown Takers', 'CRTK', 'valdremar');
  const def = await guild('Crown Keepers', 'CRKP', 'kaldmark');
  const a = await member('Crowntaker', att);
  await member('Crownkeeper', def);
  await holdLand(def);
  const wid = await openWar(att, def);
  await sql(`update public.war_fronts set pending = 0 where id = 'crown_war'`);
  const [{ id: sid }] = await sql(`insert into public.sieges (region, attacker, attacker_name, attacker_tag, attacker_color, defender_kind, defender_ref,
      defender_name, starts_at, ends_at, garrison_max, garrison_hp)
    values ($1, $2, 'Crown Takers', 'CRTK', '#c9a14a', 'guild', $3, 'Crown Keepers', now(), now() + interval '30 minutes', 10, 10) returning id`, [LAND, att, def]);
  await sql('select public.siege_won($1, $2)', [sid, 'Taken.']);
  const [{ pending }] = await sql(`select pending, a from public.war_fronts where id = 'crown_war'`);
  assert.equal(Number(pending), 10, 'valdremar is side a of the Crown War');
  assert.equal((await war(wid)).score_a, 40);

  for (let i = 0; i < 7; i++) await sql('select public.war_raid_score($1, $2, $3)', [a.heroId, def, 'Keeper Farm']);
  assert.equal((await war(wid)).score_a, 40 + 5 * 3);
  await sql(`update public.characters set side = 'valdremar' where id = $1`, [a.heroId]);
  await sql(`select public.war_contract_score($1, 'crown_war')`, [a.heroId]);
  await sql(`select public.war_contract_score($1, 'pearl_war')`, [a.heroId]);   // not their front
  const w = await war(wid);
  assert.equal(w.score_a, 40 + 15 + 2);
  const kinds = (await sql('select kind from public.war_events where war_id = $1', [wid])).map((r) => r.kind);
  assert.equal(kinds.filter((k) => k === 'raid').length, 5);
  assert.equal(kinds.filter((k) => k === 'contract').length, 1);
});

test('declaring war on a much smaller side costs Standing', async () => {
  const big = await guild('Big Host', 'BIGH', 'sunreach');
  const small = await guild('Small Band', 'SMLB', 'kaldmark');
  const lead = await member('Bighost', big);
  for (const n of ['Bigtwo', 'Bigthree', 'Bigfour', 'Bigfive']) await member(n, big, 'member');
  await member('Smallone', small);
  await holdLand(small);
  await lead.call('war_declare', { p_guild: small, p_claims: [LAND], p_hours: 3 });
  const [{ standing }] = await sql('select standing from public.guilds where id = $1', [big]);
  assert.equal(standing, 50 - 15);
});

test('outnumbered defenders get the underdog bonus; late heroes join every 10th round', async () => {
  for (const [a, d, k] of [[1, 1, 0], [3, 2, 0], [2, 1, 0.1], [10, 4, 0.2], [3, 1, 0.3], [9, 1, 0.3]]) {
    const [{ u }] = await sql('select public.siege_underdog($1, $2) u', [a, d]);
    assert.equal(Number(u), k, `${a} to ${d}`);
  }
  await sql(`delete from public.sieges where region = $1`, [LAND]);
  const att = await guild('Many Spears', 'MSPR', 'sunreach');
  const def = await guild('Few Shields', 'FSHL', 'kaldmark');
  const a = await member('Spearone', att);
  await member('Speartwo', att, 'member');
  await member('Spearthree', att, 'member');
  const d = await member('Shieldone', def);
  await holdLand(def);
  await openWar(att, def);
  await a.call('siege_declare', { p_region: LAND });
  let s = await lastSiege();
  await sql(`update public.sieges set garrison_hp = 0, ends_at = now() - interval '1 second' where id = $1`, [s.id]);
  await sql('select public.siege_tick()');
  s = await lastSiege();
  const p = await fightOf(s.id);
  assert.ok(p, 'the battle began');
  assert.equal(Number(p.state.ud), 0.3);
  const keeper = p.state.f.find((x) => x.id === d.heroId);
  const [{ raw }] = await sql(`select public.lb_fx(public.pvp_fighter_live($1, 'b'), $1) raw`, [d.heroId]);
  assert.equal(keeper.max, Math.round(raw.max * 1.3));
  assert.match(JSON.stringify(p.log), /fight harder: \+30%/);

  // A defender arrives late: they join at round 11.
  const late = await member('Shieldlate', def, 'member');
  const [{ st }] = await sql(`select (public.siege_reinforce(p)).state st from public.pvp_fights p where id = $1`, [p.id]);
  const joined = st.f.find((x) => x.id === late.heroId);
  assert.ok(joined, 'the late hero is on the field');
  assert.equal(joined.side, 'b');
  assert.ok(st.order.includes(st.f.length - 1));
  const row = (await sql('select side_b from public.pvp_fights where id = $1', [p.id]))[0];
  assert.ok(row.side_b.includes(late.heroId));
  assert.equal((await sql('select action from public.characters where id = $1', [late.heroId]))[0].action, 'pvp');
  // Heroes already fighting are not added twice.
  const [{ st: again }] = await sql(`select (public.siege_reinforce(p)).state st from public.pvp_fights p where id = $1`, [p.id]);
  assert.equal(again.f.length, p.state.f.length);
});

test('a siege may be declared from a land next door, not from further away', async () => {
  await sql(`delete from public.sieges where region = $1`, [LAND]);
  const g = await guild('Next Door', 'NXTD');
  const a = await member('Nextdoor', g, 'leader', 'lanternglade');
  await a.call('siege_declare', { p_region: LAND });
  assert.equal((await lastSiege()).region, LAND);
  await sql(`delete from public.sieges where region = $1`, [LAND]);
  await a.moveTo(await zoneIn('millbrook'));
  await assert.rejects(a.call('siege_declare', { p_region: LAND }), /or a land next to it by road/);
});

test('a kingdom guild defending against another kingdom hires crown soldiers, who fight as a company', async () => {
  await sql(`delete from public.sieges where region = $1`, [LAND]);
  const att = await guild('Far Lances', 'FLNC', 'sunreach');
  const def = await guild('Home Guard', 'HGRD', 'kaldmark');
  const a = await member('Farlance', att);
  const d = await member('Homeguard', def);
  await holdLand(def);
  await openWar(att, def);
  await a.call('siege_declare', { p_region: LAND });
  let s = await lastSiege();
  let st = await d.call('siege_state');
  const mine = st.sieges.find((x) => x.id === Number(s.id));
  assert.equal(mine.crown_ok, true);
  assert.equal(st.crown_max, 30);
  await assert.rejects(a.call('siege_crown_hire', { p_siege: s.id, p_soldiers: 5 }), /not against your guild/);
  await assert.rejects(d.call('siege_crown_hire', { p_siege: s.id, p_soldiers: 31 }), /up to 30/);
  const before = Number((await sql('select treasury from public.guilds where id = $1', [def]))[0].treasury);
  await d.call('siege_crown_hire', { p_siege: s.id, p_soldiers: 10 });
  const after = Number((await sql('select treasury from public.guilds where id = $1', [def]))[0].treasury);
  assert.equal(before - after, 10 * st.crown_price);
  await sql(`update public.sieges set ends_at = now() - interval '1 second' where id = $1`, [s.id]);
  await sql('select public.siege_tick()');
  s = await lastSiege();
  const p = await fightOf(s.id);
  const crown = p.state.f.find((x) => x.id === 'crown');
  assert.ok(crown, 'crown soldiers on the field');
  assert.equal(crown.men, 10);
  assert.equal(crown.side, 'b');
  st = await d.call('siege_state');
  assert.equal(st.sieges.find((x) => x.id === Number(s.id)).crown_ok, false, 'not once the battle began');
  // An independent defender gets no crown help.
  await sql('update public.guilds set independent = true where id = $1', [def]);
  await sql(`update public.sieges set status = 'pending', battle = null where id = $1`, [s.id]);
  const [{ ok2 }] = await sql('select public.siege_crown_ok(s) ok2 from public.sieges s where id = $1', [s.id]);
  assert.equal(ok2, false);
});

test('new helpers are not callable by players', async () => {
  for (const f of ['war_between', 'war_score_capped', 'war_raid_score', 'war_contract_score', 'siege_boost', 'siege_underdog', 'siege_crown_ok', 'siege_reinforce']) {
    const [{ ok }] = await sql(`select bool_or(has_function_privilege('authenticated', p.oid, 'execute')) ok
                                  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = $1`, [f]);
    assert.equal(ok, false, f);
  }
});
