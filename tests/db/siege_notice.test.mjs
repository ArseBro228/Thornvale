// v0.33.0: sieges with 30 minutes' notice: encirclement, walls as the defenders' bonus, Breach, quiet hours, limits, allies.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const LAND = 'lisle_fens';
const zone = async () => (await sql(`select id from public.zones where region = $1 and not city and settlement is null order by id limit 1`, [LAND]))[0].id;
async function guild(name, tag, side = 'kaldmark') {
  const [{ id }] = await sql(`insert into public.guilds (name, tag, side, treasury) values ($1, $2, $3, 100000) returning id`, [name, tag, side]);
  return id;
}
async function member(name, gid, rank = 'leader') {
  const p = await Player.create(name);
  await sql(`insert into public.guild_members (guild_id, character_id, rank) values ($1, $2, $3)`, [gid, p.heroId, rank]);
  await sql(`update public.characters set level = 40, gold = 100000, seen_at = now() where id = $1`, [p.heroId]);
  await p.moveTo(await zone());
  await sql(`update public.characters set seen_at = now() where id = $1`, [p.heroId]);
  return p;
}
const holdLand = (gid) => sql(`update public.regions set owner_kind = 'guild', owner_ref = $2, owner_name = 'Holders', owner_since = now() - interval '5 days'
                               where id = $1`, [LAND, gid]);
async function openWar(att, def) {
  await sql(`with w as (insert into public.guild_wars (attacker, defender, claims, opens_at, ends_at, status)
               values ($1, $2, array[$3], now(), now() + interval '7 days', 'open') returning id)
             insert into public.war_sides (war_id, guild_id, side, joined_at)
             select id, $1, 'a', now() from w union all select id, $2, 'd', now() from w`, [att, def, LAND]);
}
const lastSiege = async () => (await sql(`select *, extract(epoch from starts_at - now())::int opens, extract(epoch from ends_at - now())::int ends,
                                                 extract(epoch from battle_at - ends_at)::int battle_after_end
                                            from public.sieges order by id desc limit 1`))[0];
const fightOf = async (sid) => (await sql(`select * from public.pvp_fights where siege_id = $1 order by id desc limit 1`, [sid]))[0];

test('declaring opens a 30 minute encirclement at once, with walls at a quarter of the old strength', async () => {
  await sql(`delete from public.sieges where region = $1`, [LAND]);
  const g = await guild('Quick Rams', 'QRAM');
  const a = await member('Quickram', g);
  const full = Number((await sql(`select public.siege_garrison($1, false) hp`, [LAND]))[0].hp);
  await a.call('siege_declare', { p_region: LAND });
  const s = await lastSiege();
  assert.ok(s.opens <= 0 && s.opens >= -5, `opens ${s.opens}`);
  assert.ok(s.ends > 1790 && s.ends <= 1800, `ends ${s.ends}`);
  assert.equal(Number(s.garrison_max), Math.max(1, Math.round(full * 0.25)));
  const st = await a.call('siege_state');
  assert.equal(st.notice_min, 30);
  // Strikes start straight away.
  const r = await a.call('siege_strike');
  assert.equal(r.side, 'attack');
  // A ruler's land whose walls stand at minute 30 holds.
  await sql(`update public.sieges set ends_at = now() - interval '1 second' where id = $1`, [s.id]);
  await sql('select public.siege_tick()');
  assert.equal((await lastSiege()).status, 'failed');
  // ...and is safe for 12 hours, not 24.
  const [{ h }] = await sql(`select round(extract(epoch from public.siege_land_free_at($1) - now()) / 3600) h`, [LAND]);
  assert.equal(Number(h), 12);
});

test('no battle may start in the quiet hours (Kyiv time)', async () => {
  await sql(`delete from public.sieges where region = $1`, [LAND]);
  const g = await guild('Night Owls', 'NOWL');
  const a = await member('Nightowl', g);
  await sql(`with h as (select extract(hour from (now() + interval '30 minutes') at time zone 'Europe/Kiev')::int h)
             update public.combat_tune set val = case key when 'quiet_from' then (select h from h) else ((select h from h) + 1) % 24 end
              where key in ('quiet_from', 'quiet_to')`);
  await assert.rejects(a.call('siege_declare', { p_region: LAND }), /Kyiv time/);
  assert.equal((await a.call('siege_state')).quiet_now, true);
  // Midnight to 8: 23:59 and 07:59 are quiet, 08:00 and 23:29 are not.
  await sql(`update public.combat_tune set val = case key when 'quiet_from' then 0 else 8 end where key in ('quiet_from', 'quiet_to')`);
  const q = async (t) => (await sql(`select public.siege_quiet(($1::timestamp) at time zone 'Europe/Kiev') q`, [t]))[0].q;
  assert.equal(await q('2026-12-21 00:10'), true);
  assert.equal(await q('2026-12-21 07:59'), true);
  assert.equal(await q('2026-12-21 08:00'), false);
  assert.equal(await q('2026-12-21 23:59'), false);
});

test('at minute 30 a guild land goes to battle; the walls left are the defenders\' armour', async () => {
  await sql(`delete from public.sieges where region = $1`, [LAND]);
  const att = await guild('Wall Breakers', 'WBRK', 'sunreach');
  const def = await guild('Wall Keepers', 'WKEP');
  const ally = await guild('Keeper Friends', 'KFRD');
  const a = await member('Breaker', att);
  const d = await member('Keeper', def);
  const f = await member('Friend', ally);
  await sql(`insert into public.alliances (name, ends_at) values ('Keeper Alliance', now() + interval '7 days')`);
  await sql(`insert into public.alliance_members (guild_id, alliance_id) select x, (select max(id) from public.alliances) from unnest($1::uuid[]) x`, [[def, ally]]);
  await holdLand(def);
  await openWar(att, def);
  await sql(`insert into public.war_sides (war_id, guild_id, side, joined_at) select max(id), $1, 'd', now() from public.guild_wars`, [ally]);   // v0.33.7: the ally answered the call
  await a.call('siege_declare', { p_region: LAND });
  let s = await lastSiege();
  await sql(`update public.sieges set garrison_hp = garrison_max / 2, ends_at = now() - interval '1 second' where id = $1`, [s.id]);
  await sql('select public.siege_tick()');
  s = await lastSiege();
  assert.ok(s.battle, 'the battle began with the walls standing');
  const p = await fightOf(s.id);
  assert.ok(p.side_b.includes(f.heroId), 'the ally fights beside the defenders');
  assert.ok(p.side_a.includes(a.heroId));
  const keeper = p.state.f.find((x) => x.id === d.heroId);
  const [{ raw }] = await sql(`select public.lb_fx(public.pvp_fighter_live($1, 'b'), $1) raw`, [d.heroId]);
  assert.ok(Math.abs(keeper.def - raw.def * 1.125) < 0.05, `def ${keeper.def} vs ${raw.def}`);
  assert.match(JSON.stringify(p.log), /\+13% armour/);
  assert.ok(!p.state.f.find((x) => x.id === a.heroId).buffs.some((b) => b.name === 'Breach'));
});

test('walls broken early: the battle still waits for minute 30, and the attackers get Breach', async () => {
  await sql(`delete from public.sieges where region = $1`, [LAND]);
  const att = await guild('Gate Smashers', 'GSMH', 'sunreach');
  const def = await guild('Gate Holders', 'GHLD');
  const a = await member('Smasher', att);
  await member('Holder', def);
  await holdLand(def);
  await openWar(att, def);
  await a.call('siege_declare', { p_region: LAND });
  let s = await lastSiege();
  await sql(`select public.siege_breach($1, 'Smasher')`, [s.id]);
  s = await lastSiege();
  assert.ok(s.breached_at);
  assert.equal(s.battle_after_end, 0, 'the battle is set for the end of the encirclement');
  assert.equal(s.battle, null);
  await sql(`update public.sieges set ends_at = now() - interval '1 second', battle_at = now() - interval '1 second' where id = $1`, [s.id]);
  await sql('select public.siege_tick()');
  const p = await fightOf(s.id);
  assert.ok(p, 'the battle began');
  assert.ok(p.state.f.find((x) => x.id === a.heroId).buffs.some((b) => b.name === 'Breach'));
});

test('at most 2 sieges a day against one guild', async () => {
  await sql(`delete from public.sieges where region = $1`, [LAND]);
  const att = await guild('Day Raiders', 'DRAI', 'sunreach');
  const def = await guild('Day Sleepers', 'DSLP');
  const a = await member('Raider', att);
  await member('Sleeper', def);
  await holdLand(def);
  await openWar(att, def);
  for (let k = 0; k < 2; k++) {
    await sql(`insert into public.sieges (region, attacker, attacker_name, attacker_tag, attacker_color, defender_kind, defender_ref, starts_at, ends_at,
                 garrison_max, garrison_hp, status, resolved_at, declared_at)
               values ('millbrook', $1, 'x', 'x', '#000', 'guild', $2, now() - interval '3 hours', now() - interval '2 hours', 1, 1, 'failed', now() - interval '2 hours',
                       now() - interval '3 hours')`, [att, def]);
  }
  await assert.rejects(a.call('siege_declare', { p_region: LAND }), /already faced 2 sieges today/);
});

test('siege helpers are not callable by players', async () => {
  for (const f of ['siege_land_free_at', 'siege_quiet', 'siege_side_heroes']) {
    const [{ ok }] = await sql(`select bool_or(has_function_privilege('authenticated', p.oid, 'execute')) ok
                                  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = $1`, [f]);
    assert.equal(ok, false, f);
  }
});
