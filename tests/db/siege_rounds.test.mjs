// v0.27.6: a battle for the land lasts 120 rounds and is played in slices; tavern companions fight in live fights.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

async function guild(name, tag) {
  const [{ id }] = await sql(`insert into public.guilds (name, tag, side) values ($1, $2, 'kaldmark') returning id`, [name, tag]);
  return id;
}
const hero = (name, side, extra = {}) => ({ id: name, name, side, hp: 1000, max: 1000, out: null, level: 30, atk: 100, def: 0, shield: 0,
  mana: 0, mmax: 0, speed: 1, ai: true, pets: [], buffs: [], dots: [], cds: {}, afk: 0, ...extra });
async function fight(f, { siege = true } = {}) {
  const a = await Player.create('Left' + Math.floor(Math.random() * 1e6)), b = await Player.create('Right' + Math.floor(Math.random() * 1e6));
  let sid = null;
  if (siege) {
    const att = await guild('Rounders', 'RND'), def = await guild('Holders', 'HLD');
    await sql(`delete from public.sieges where region = 'lisle_fens'`);
    [{ id: sid }] = await sql(`insert into public.sieges (region, attacker, attacker_name, attacker_tag, attacker_color, defender_kind, defender_ref,
               starts_at, ends_at, garrison_max, garrison_hp, breached_at) values ('lisle_fens', $1, 'Rounders', 'RND', '#c33', 'guild', $2,
               now() - interval '1 hour', now() + interval '1 hour', 100000, 0, now()) returning id`, [att, def]);
  }
  const state = { f, order: f.map((_, i) => i), pos: 0, round: 1, dist: 0, actor: null };
  const [{ id }] = await sql(`insert into public.pvp_fights (location, challenger, target, side_a, side_b, kind, stake, status, live, started_at, siege_id, state, log)
      values ('lisle_fens', $1, $2, array[$1]::uuid[], array[$2]::uuid[], $4, 0, 'active', true, now(), $3, $5, '[]') returning id`,
    [a.heroId, b.heroId, sid, siege ? 'siege' : 'duel', JSON.stringify(state)]);
  return { id, a, b };
}

test('a battle for the land lasts 120 rounds, a duel 30', async () => {
  const s = await fight([hero('A', 'a'), hero('B', 'b')]);
  const d = await fight([hero('C', 'a'), hero('D', 'b')], { siege: false });
  const rounds = async (id) => Number((await sql(`select public.pvp_rounds_of(p) n from public.pvp_fights p where id = $1`, [id]))[0].n);
  assert.equal(await rounds(s.id), 120);
  assert.equal(await rounds(d.id), 30);
  const [{ m }] = await sql(`select public.pvp_live_json(p, $2) ->> 'max_rounds' m from public.pvp_fights p where id = $1`, [s.id, s.a.heroId]);
  assert.equal(Number(m), 120);
  // the time limit is checked against the battle's own limit
  for (const fn of ['pvp_begin', 'pvp_time_up', 'pvp_finish_v0204', 'siege_field_end']) {
    const [{ src }] = await sql(`select prosrc src from pg_proc where proname = $1`, [fn]);
    assert.ok(!src.includes('pvp_live_rounds()'), fn);
  }
});

test('a battle left to resume carries on at the next settle instead of counting a missed turn', async () => {
  const s = await fight([hero('Stone', 'a', { hp: 100000, max: 100000 }), hero('Wall', 'b', { hp: 100000, max: 100000 })]);
  await sql(`update public.pvp_fights set state = jsonb_set(jsonb_set(state, '{f,0,id}', to_jsonb(challenger::text)), '{f,1,id}', to_jsonb(target::text))
               || '{"resume": true, "actor": null, "round": 5}', turn_ends_at = now() - interval '1 second' where id = $1`, [s.id]);
  await sql(`select public.pvp_settle($1)`, [s.id]);
  const [{ st }] = await sql(`select state st from public.pvp_fights where id = $1`, [s.id]);
  assert.equal(st.resume, undefined);
  assert.ok(Number(st.round) > 5, `round ${st.round}`);
  assert.ok(st.f.every((x) => !x.afk), 'nobody was counted as away');
});

test('active tavern companions fight beside their hero, and healers mend them', async () => {
  const p = await Player.create('Keeper');
  await sql(`update public.characters set level = 20 where id = $1`, [p.heroId]);
  await sql(`insert into public.character_companions (character_id, merc_id, name, level, active)
             values ($1, 'temple_acolyte', 'Ada the Temple Acolyte', 20, true), ($1, 'sellsword', 'Bo the Sellsword', 20, false)`, [p.heroId]);
  const [{ pets }] = await sql(`select public.pvp_fighter_live($1, 'a') -> 'pets' pets`, [p.heroId]);
  const names = pets.map((x) => x.name);
  assert.ok(names.includes('Ada the Temple Acolyte'), names.join(', '));
  assert.ok(!names.includes('Bo the Sellsword'), 'only active companions come');
  const ada = pets.find((x) => x.name === 'Ada the Temple Acolyte');
  assert.ok(ada.power > 0 && ada.heal > 0, JSON.stringify(ada));
  // after the hero's turn the healer mends them
  const s = await fight([hero('Hurt', 'a', { hp: 500, pets: [ada] }), hero('Foe', 'b', { hp: 100000, max: 100000 })], { siege: false });
  const [{ f }] = await sql(`select (public.pvp_turn_over_v0170(p, 0)).state -> 'f' -> 0 f from public.pvp_fights p where id = $1`, [s.id]);
  assert.ok(Number(f.hp) > 500, `hp ${f.hp}`);
});
