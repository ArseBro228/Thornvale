// v0.27.5: found in a 9-against-9 siege test. Heals and shields on garrison companies and engines count from the
// biggest hero on their side, night prowlers leave the guilds of an open assault alone, and the battle report does
// not count engines as soldiers.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql, clime } from './helpers.mjs';

useDb();

async function guild(name, tag) {
  const [{ id }] = await sql(`insert into public.guilds (name, tag, side) values ($1, $2, 'kaldmark') returning id`, [name, tag]);
  return id;
}
async function siege(att, def, { open = true, breached = true } = {}) {
  await sql(`delete from public.sieges where region = 'lisle_fens'`);
  const [{ id }] = await sql(`insert into public.sieges (region, attacker, attacker_name, attacker_tag, attacker_color, defender_kind, defender_ref,
             starts_at, ends_at, garrison_max, garrison_hp, breached_at) values ('lisle_fens', $1, 'Rams', 'RAM', '#c33', 'guild', $2,
             now() + case when $3 then interval '-1 hour' else interval '1 hour' end, now() + interval '3 hours', 100000, 50000,
             case when $4 then now() end) returning id`, [att, def, open, breached]);
  return id;
}
const hero = (name, side, max = 1000, extra = {}) => ({ id: name, name, side, hp: max, max, out: null, level: 30, atk: 100, shield: 0, ...extra });
const troop = (name, side, max, extra = {}) => ({ id: 'stl:' + name, name, side, company: 1, men: 10, shp: max / 10, sa: 10, hp: max, max, out: null, level: 30, atk: 100, shield: 0, ...extra });
async function fight(sid, f, att, def) {
  const state = { f, order: f.map((_, i) => i), pos: 0, round: 3, dist: 0, actor: null };
  const [{ id }] = await sql(`insert into public.pvp_fights (location, challenger, target, side_a, side_b, kind, stake, status, live, started_at, siege_id, state, log)
      values ('lisle_fens', $1, $2, array[$1]::uuid[], array[$2]::uuid[], 'siege', 0, 'active', true, now(), $3, $4, '[]') returning id`,
    [att.heroId, def.heroId, sid, JSON.stringify(state)]);
  return id;
}

test('aid on a garrison company or an engine counts from the biggest hero on its side', async () => {
  const att = await guild('Rams', 'RAM'), def = await guild('Walls', 'WAL');
  const a = await Player.create('Ram'), d = await Player.create('Wall');
  const sid = await siege(att, def);
  const id = await fight(sid, [
    hero('Healer', 'b', 2000), hero('Big', 'b', 6000),
    troop('Castle', 'b', 50000, { hp: 1000 }), troop('Ballista', 'b', 20000, { engine: 'ballista', company: -1, men: 1, hp: 1000 }),
    troop('Tiny', 'b', 3000, { hp: 1000, company: 2 }),
    hero('Foe', 'a', 3000),
  ], a, d);
  const aidMax = async (i) => Number((await sql(`select public.pvp_aid_max(p, $2) m from public.pvp_fights p where id = $1`, [id, i]))[0].m);
  assert.equal(await aidMax(0), 2000, 'a hero counts from their own max HP');
  assert.equal(await aidMax(1), 6000);
  assert.equal(await aidMax(2), 6000, 'a 50,000 HP company counts as the biggest hero');
  assert.equal(await aidMax(3), 6000, 'so does a ballista');
  assert.equal(await aidMax(4), 3000, 'a company smaller than the biggest hero counts from itself');
  // a 10% heal on the castle company mends what it would on the biggest hero, not 5,000
  const [{ hp }] = await sql(`select (public.pvp_heal(p, 2, 0.1)).state -> 'f' -> 2 ->> 'hp' hp from public.pvp_fights p where id = $1`, [id]);
  const [{ sc }] = await sql(`select public.pvp_heal_scale() sc`);
  assert.equal(Number(hp), 1000 + Math.round(6000 * 0.1 * Number(sc)));
  // the skill and class-mechanic shields use the same base
  for (const fn of ['pvp_use_skill_v0170', 'cm_apply_p']) {
    const [{ src }] = await sql(`select prosrc src from pg_proc where proname = $1`, [fn]);
    assert.match(src, /pvp_aid_max\(p, j\)/, fn);
  }
});

test('night prowlers leave alone the guilds of a land whose assault is open', async () => {
  await clime({ on: true, night: true });
  const att = await guild('Night Rams', 'NRM'), def = await guild('Night Walls', 'NWL');
  const p = await Player.create('Besieger');
  await sql(`update public.characters set class = 'warden', level = 14, str = 40, agi = 30, intellect = 20, vit = 50 where id = $1`, [p.heroId]);
  await sql(`insert into public.guild_members (guild_id, character_id, rank) values ($1, $2, 'leader')`, [att, p.heroId]);
  const [{ zone }] = await sql(`select id zone from public.zones where region = 'lisle_fens' and gather is null and public.zone_wild(id)
                                  order by id limit 1`);
  await p.moveTo(zone);
  await sql(`update public.characters set hp = (select max_hp from public.char_stats($1)), hp_updated_at = now(), prowl_at = now() - interval '1 second' where id = $1`, [p.heroId]);
  // the assault is open: no ambush, and nothing is on its way
  await siege(att, def, { open: true, breached: false });
  await sql(`select public.night_watch($1)`, [p.heroId]);
  const h = await p.hero();
  assert.equal(h.prowl_at, null);
  assert.equal((await sql(`select count(*)::int n from public.battles where character_id = $1 and ended_at is null`, [p.heroId]))[0].n, 0);
  // before the assault opens the night is as dangerous as ever
  await siege(att, def, { open: false, breached: false });
  await sql(`select public.night_watch($1)`, [p.heroId]);
  assert.ok((await p.hero()).prowl_at, 'something is on its way');
});

test('the battle report does not count engines as garrison soldiers', async () => {
  const att = await guild('Bolts', 'BLT'), def = await guild('Gates', 'GTS');
  const a = await Player.create('Bolt'), d = await Player.create('Gate');
  const sid = await siege(att, def);
  const id = await fight(sid, [
    hero('Bolt', 'a', 1000, { out: 'ko', hp: 0 }), troop('B1', 'a', 20000, { engine: 'ballista', company: -1, men: 1 }),
    hero('Gate', 'b'), troop('Castle', 'b', 1000, { men: 10, shp: 100 }), troop('B2', 'b', 20000, { engine: 'ballista', company: -2, men: 1 }),
  ], a, d);
  const [{ log }] = await sql(`select (public.siege_field_end(p, 'b')).log log from public.pvp_fights p where id = $1`, [id]);
  const [{ how }] = await sql(`select battle ->> 'how' how from public.sieges where id = $1`, [sid]);
  assert.match(how, /\(10 of 10 soldiers left standing\)/, how + ' | ' + log.map((l) => l.x).join(' | '));
});
