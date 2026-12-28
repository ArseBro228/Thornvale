// v0.25.6: the battle for the land: server-played fighters spread over their foes, heroes strike troops harder,
// surviving ballistae go home, and the siege panel sees the siege effects.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

async function guild(name, tag) {
  const [{ id }] = await sql(`insert into public.guilds (name, tag, side) values ($1, $2, 'kaldmark') returning id`, [name, tag]);
  return id;
}
async function siege(att, def) {
  await sql(`delete from public.sieges where region = 'lisle_fens'`);
  const [{ id }] = await sql(`insert into public.sieges (region, attacker, attacker_name, attacker_tag, attacker_color, defender_kind, defender_ref,
             starts_at, ends_at, garrison_max, garrison_hp, breached_at) values ('lisle_fens', $1, 'Rams', 'RAM', '#c33', 'guild', $2,
             now() - interval '1 hour', now() + interval '1 hour', 100000, 0, now()) returning id`, [att, def]);
  return id;
}
const hero = (name, side, hp = 1000, extra = {}) => ({ id: name, name, side, hp, max: 1000, out: null, level: 30, atk: 100, ...extra });
const troop = (name, side, extra = {}) => ({ id: 'stl:' + name, name, side, company: 1, men: 10, shp: 100, sa: 10, hp: 1000, max: 1000, out: null, level: 30, atk: 100, ...extra });
async function fight(sid, f, att, def) {
  const state = { f, order: f.map((_, i) => i), pos: 0, round: 3, dist: 0, actor: null };
  const [{ id }] = await sql(`insert into public.pvp_fights (location, challenger, target, side_a, side_b, kind, stake, status, live, started_at, siege_id, state, log)
      values ('lisle_fens', $1, $2, array[$1]::uuid[], array[$2]::uuid[], 'siege', 0, 'active', true, now(), $3, $4, '[]') returning id`,
    [att.heroId, def.heroId, sid, JSON.stringify(state)]);
  return id;
}
/** Picks a target for each of `who` in turn, the way their turns would, keeping each pick. */
async function picks(id, who) {
  const [{ st }] = await sql(`select state st from public.pvp_fights where id = $1`, [id]);
  const out = [];
  for (const i of who) {
    const [{ t }] = await sql(`select public.siege_ai_pick(p, $2) t from public.pvp_fights p where id = $1`, [id, i]);
    out.push(t);
    st.f[i].tg = t;
    await sql(`update public.pvp_fights set state = $2 where id = $1`, [id, JSON.stringify(st)]);
  }
  return out;
}

test('garrison companies spread over the besiegers instead of all striking the weakest', async () => {
  const att = await guild('Rams', 'RAM'), def = await guild('Walls', 'WAL');
  const a = await Player.create('Ram'), d = await Player.create('Wall');
  const sid = await siege(att, def);
  const id = await fight(sid, [
    hero('Weakling', 'a', 100), hero('Tank', 'a', 1000), hero('Middle', 'a', 600),
    troop('T1', 'b'), troop('T2', 'b'), troop('T3', 'b'),
  ], a, d);
  const got = await picks(id, [3, 4, 5]);
  assert.deepEqual([...got].sort(), [0, 1, 2], `companies picked ${got}`);
  // A company keeps its foe while it stands, and moves on when it falls.
  assert.deepEqual(await picks(id, [3]), [got[0]]);
  await sql(`update public.pvp_fights set state = jsonb_set(state, array['f', $2::text, 'out'], '"ko"') where id = $1`, [id, got[0]]);
  const [again] = await picks(id, [3]);
  assert.notEqual(again, got[0]);
});

test('ballistae go for enemy engines and companies first; heroes on instinct for wounded foes', async () => {
  const att = await guild('Bows', 'BOW'), def = await guild('Gate', 'GAT');
  const a = await Player.create('Bow'), d = await Player.create('Gate');
  const sid = await siege(att, def);
  const id = await fight(sid, [
    hero('Archer', 'a', 1000), troop('Ballista A', 'a', { engine: 'ballista', men: 1, shp: 1000, company: -1 }),
    hero('Guard', 'b', 1000), troop('Ballista B', 'b', { engine: 'ballista', men: 1, shp: 1000, company: -2 }), hero('Bleeding', 'b', 150),
  ], a, d);
  const [b] = await picks(id, [1]);
  assert.equal(b, 3);
  const [h] = await picks(id, [0]);
  assert.equal(h, 4);
});

test('heroes strike troops at the land-battle scale, heroes at the ring scale', async () => {
  const [{ hh, ht, th }] = await sql(`select public.pvp_scale_vs('{"level": 40}', '{"level": 40}') hh,
      public.pvp_scale_vs('{"level": 40}', '{"level": 40, "company": 3}') ht,
      public.pvp_scale_vs('{"level": 40, "company": 3}', '{"level": 40}') th`);
  assert.deepEqual([Math.round(Number(hh) * 1000) / 1000, Number(ht), Number(th)], [0.318, 0.75, 0.45]);
  // The scale is in the blows themselves.
  const [{ src }] = await sql(`select prosrc src from pg_proc where proname = 'pvp_hit_v0170'`);
  assert.match(src, /pvp_scale_vs\(a, t\)/);
});

test('ballistae still standing when the battle ends go back to the armoury', async () => {
  const att = await guild('Siegers', 'SGR'), def = await guild('Keepers', 'KPR');
  const a = await Player.create('Sieger'), d = await Player.create('Keeper');
  await sql(`insert into public.guild_engines (guild_id, kind, n) values ($1, 'ballista', 1)`, [att]);
  const sid = await siege(att, def);
  const id = await fight(sid, [
    hero('Sieger', 'a'), troop('B1', 'a', { engine: 'ballista', men: 1, shp: 1000, company: -1 }), troop('B2', 'a', { engine: 'ballista', men: 1, shp: 1000, company: -2 }),
    troop('B3', 'a', { engine: 'ballista', men: 1, shp: 1000, company: -3, out: 'ko', hp: 0 }),
    hero('Keeper', 'b', 0, { out: 'ko' }), troop('B4', 'b', { engine: 'ballista', men: 1, shp: 1000, company: -4 }), troop('Beast', 'b', { engine: 'beast', company: -5 }),
  ], a, d);
  const [{ log }] = await sql(`select (public.siege_field_end(p, 'a')).log log from public.pvp_fights p where id = $1`, [id]);
  const arm = async (g) => (await sql(`select coalesce((select n from public.guild_engines where guild_id = $1 and kind = 'ballista'), 0)::int n`, [g]))[0].n;
  assert.equal(await arm(att), 3);
  assert.equal(await arm(def), 1);
  const lines = log.map((l) => l.x);
  assert.ok(lines.includes('2 ballistae of [SGR] go back to the guild armoury.'), lines.join(' | '));
  assert.ok(lines.includes('A ballista of [KPR] goes back to the guild armoury.'), lines.join(' | '));
  const [{ battle }] = await sql(`select battle from public.sieges where id = $1`, [sid]);
  assert.deepEqual(battle.units.filter((u) => u.engine === 'ballista').map((u) => u.left), [1, 1, 0, 1]);
});

test('the siege panel sees the siege effects', async () => {
  const att = await guild('Burners', 'BRN'), def = await guild('Crystal', 'CRY');
  const p = await Player.create('Onlooker');
  const sid = await siege(att, def);
  await sql(`update public.sieges set sfx = jsonb_build_object('burn_until', now() + interval '1 minute', 'treb', now()) where id = $1`, [sid]);
  const st = await p.call('siege_state');
  const s = st.sieges.find((x) => x.id === Number(sid));
  assert.ok(s.sfx.burn_until && s.sfx.treb, JSON.stringify(s.sfx));
});
