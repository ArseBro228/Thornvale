// v0.27.9 (Arsen, after the 12-against-12 siege test): a round of the battle for the land is 20 s + 3 s per hero
// playing, a missed turn there is played for you without a lock-out, necromancers fight with less health, and the
// gloom takes a quarter from the guilds of a land whose assault is open.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql, clime } from './helpers.mjs';

useDb();

async function guild(name, tag) {
  const [{ id }] = await sql(`insert into public.guilds (name, tag, side) values ($1, $2, 'kaldmark') returning id`, [name, tag]);
  return id;
}
async function siege(att, def, { open = true } = {}) {
  await sql(`delete from public.sieges where region = 'lisle_fens'`);
  const [{ id }] = await sql(`insert into public.sieges (region, attacker, attacker_name, attacker_tag, attacker_color, defender_kind, defender_ref,
             starts_at, ends_at, garrison_max, garrison_hp) values ('lisle_fens', $1, 'Rams', 'RAM', '#c33', 'guild', $2,
             now() + case when $3 then interval '-1 hour' else interval '1 hour' end, now() + interval '3 hours', 100000, 50000) returning id`,
    [att, def, open]);
  return id;
}
const hero = (id, name, side, extra = {}) => ({ id, name, side, hp: 100000, max: 100000, out: null, level: 30, atk: 100, def: 0, shield: 0,
  mana: 0, mmax: 0, speed: 1, pets: [], buffs: [], dots: [], cds: {}, afk: 0, ...extra });
async function fight(sid, f, a, b) {
  const state = { f, order: f.map((_, i) => i), pos: 0, round: 1, dist: 0, actor: null };
  const [{ id }] = await sql(`insert into public.pvp_fights (location, challenger, target, side_a, side_b, kind, stake, status, live, started_at, siege_id, state, log)
      values ('lisle_fens', $1, $2, array[$1]::uuid[], array[$2]::uuid[], $4, 0, 'active', true, now(), $3, $5, '[]') returning id`,
    [a.heroId, b.heroId, sid, sid ? 'siege' : 'duel', JSON.stringify(state)]);
  return id;
}

test('a turn in the battle for the land is 3 s + 20 s shared by the heroes playing; duels keep 30 s', async () => {
  const att = await guild('Pace Rams', 'PRM'), def = await guild('Pace Walls', 'PWL');
  const a = await Player.create('Quick'), b = await Player.create('Steady');
  const sid = await siege(att, def);
  const f = [hero(a.heroId, 'Quick', 'a'), hero(b.heroId, 'Steady', 'b'), hero('x', 'Away', 'a', { ai: true }),
    hero('stl:1', 'Garrison', 'b', { company: 1, men: 10 }), hero('eng:1', 'Ballista', 'a', { engine: 'ballista', ai: true })];
  const id = await fight(sid, f, a, b);
  const secs = async (q) => Number((await sql(`select ${q} n from public.pvp_fights p where id = $1`, [id]))[0].n);
  assert.equal(await secs('public.siege_turn_secs_of(p)'), 13);   // two heroes play: 3 + 20 / 2
  assert.equal(await secs(`(public.pvp_live_json(p, '${a.heroId}') ->> 'turn_secs')::int`), 13);
  await sql(`update public.pvp_fights set state = jsonb_set(state, '{f,1,out}', '"ko"') where id = $1`, [id]);
  assert.equal(await secs('public.siege_turn_secs_of(p)'), 23);   // alone: 3 + 20
  // the clock a turn really gets
  await sql(`update public.pvp_fights set state = jsonb_set(state, '{f,1,out}', 'null') where id = $1`, [id]);
  await sql(`update public.pvp_fights p set state = (public.pvp_begin(p, now())).state, turn_ends_at = (public.pvp_begin(p, now())).turn_ends_at where id = $1`, [id]);
  const [{ left }] = await sql(`select extract(epoch from turn_ends_at - now())::numeric left from public.pvp_fights where id = $1`, [id]);
  assert.ok(Number(left) > 10 && Number(left) <= 13.5, `turn of ${left} s`);
  const d = await fight(null, [hero(a.heroId, 'Quick', 'a'), hero(b.heroId, 'Steady', 'b')], a, b);
  const [{ n }] = await sql(`select (public.pvp_live_json(p, $2) ->> 'turn_secs')::int n from public.pvp_fights p where id = $1`, [d, a.heroId]);
  assert.equal(n, 30);
});

test('a missed turn in the battle for the land is played for you, and you keep command', async () => {
  const att = await guild('Miss Rams', 'MRM'), def = await guild('Miss Walls', 'MWL');
  const a = await Player.create('Sleepy'), b = await Player.create('Wakeful');
  const sid = await siege(att, def);
  const id = await fight(sid, [hero(a.heroId, 'Sleepy', 'a'), hero(b.heroId, 'Wakeful', 'b')], a, b);
  for (let k = 0; k < 4; k++) {
    await sql(`update public.pvp_fights set state = state || '{"actor": 0}', turn_ends_at = now() - interval '1 second' where id = $1`, [id]);
    await sql(`update public.pvp_fights p set state = (public.pvp_timeout(p)).state where id = $1`, [id]);
  }
  const [{ st, log }] = await sql(`select state st, log from public.pvp_fights where id = $1`, [id]);
  assert.ok(!st.f[0].ai, 'still in command after four missed turns');
  assert.ok(!log.some((l) => /three turns/.test(l.x ?? '')), 'no lock-out line');
  assert.equal(Number((await sql(`select public.pvp_role_hp('bonelord') n`))[0].n), 2.0);
  assert.equal(Number((await sql(`select public.pvp_role_hp('plaguebringer') n`))[0].n), 1.6);
});

test('the gloom takes a quarter from the guilds of a land whose assault is open', async () => {
  await clime({ on: true, night: true });
  const att = await guild('Dark Rams', 'DRM'), def = await guild('Dark Walls', 'DWL');
  const p = await Player.create('Nightsieger'), q = await Player.create('Passerby');
  for (const h of [p, q]) await sql(`update public.characters set class = 'warden', level = 14, vit = 50 where id = $1`, [h.heroId]);
  await sql(`insert into public.guild_members (guild_id, character_id, rank) values ($1, $2, 'leader')`, [att, p.heroId]);
  const [{ zone }] = await sql(`select id zone from public.zones where region = 'lisle_fens' and gather is null and public.zone_wild(id) order by id limit 1`);
  await p.moveTo(zone); await q.moveTo(zone);
  const tick = async (h) => Number((await sql(`select (public.clime_state($1) ->> 'tick')::numeric n`, [h.heroId]))[0].n);
  await siege(att, def, { open: false });
  const before = await tick(p);
  assert.ok(before > 0, 'the gloom bites here at night');
  await siege(att, def, { open: true });
  assert.ok(Math.abs(await tick(p) - before * 0.25) < 1e-9, 'a quarter while the assault is open');
  assert.equal(await tick(q), before, 'a hero of neither guild is not sheltered');
  // HP: an hour of open assault takes a quarter of what it takes the passer-by
  const m = Number((await sql(`select max_hp n from public.char_stats($1)`, [p.heroId]))[0].n);
  for (const h of [p, q]) await sql(`update public.characters set hp = $2, hp_updated_at = now() - interval '2 minutes' where id = $1`, [h.heroId, m]);
  const lost = async (h) => m - Number((await sql(`select public.hp_at($1, now()) n`, [h.heroId]))[0].n);
  const lp = await lost(p), lq = await lost(q);
  assert.ok(lq > 0 && Math.abs(lp - lq * 0.25) <= Math.max(2, lq * 0.02), `sieger lost ${lp}, passer-by ${lq}`);
});
