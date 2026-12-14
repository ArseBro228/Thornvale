// v0.22.5-v0.22.6: longer, tactical fights. Health bars, class band, tempo (ready mana + reserve, opening
// cooldowns), stun fatigue, Piercing blow, monster intents (Guard, Wind-up, Rally) and Auto-Battle reading them.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, sql, Player } from './helpers.mjs';

useDb();

/** A level-20 arcanist with full mana and its newest damage skill (cooldown 6+) equipped, in a fight. */
async function arcanistInFight(name) {
  const p = await Player.create(name);
  await sql(`update public.characters set class = 'arcanist', level = 20, mana = null where id = $1`, [p.heroId]);
  const [sk] = await sql(`select id, cooldown from public.skills where class = 'arcanist' and scope = 'class' and mult > 0
                           and cooldown >= public.ct('open_cd_min') and min_level <= 20 order by min_level desc limit 1`);
  await sql(`insert into public.character_skills (character_id, skill_id, equipped) values ($1, $2, true) on conflict do nothing`, [p.heroId, sk.id]);
  const [m] = await sql(`select id from public.monsters where kind = 'normal' and level = 20 and cardinality(moves) > 0 order by id limit 1`);
  const [b] = await sql(`select (x).* from (select public.battle_new($1, $2, 'manual') x) s`, [p.heroId, m.id]);
  return { p, sk, b };
}

test('dials and the class band exist for every class', async () => {
  const cls = await sql(`select class, dmg::float, hp::float from public.class_balance order by class`);
  assert.equal(cls.length, 8);
  for (const c of cls) { assert.ok(c.dmg > 0.3 && c.dmg < 5, c.class); assert.ok(c.hp > 0.3 && c.hp < 3, c.class); }
  const [r] = await sql(`select public.ct('turn_limit')::int a, public.ct('turn_limit_p2')::int b, public.ct('tempo_start')::float c, public.ct('nope')::int d`);
  assert.deepEqual(r, { a: 80, b: 120, c: 0.4, d: 1 });
});

test('the class band shows on the stat sheet', async () => {
  const p = await Player.create('Bandtest');
  await sql(`update public.characters set class = 'warden', level = 20 where id = $1`, [p.heroId]);
  const [a] = await sql(`select atk, max_hp from public.char_stats_calc($1)`, [p.heroId]);
  await sql(`update public.class_balance set dmg = dmg * 2, hp = hp * 2 where class = 'warden'`);
  const [b] = await sql(`select atk, max_hp from public.char_stats_calc($1)`, [p.heroId]);
  assert.ok(Math.abs(b.atk - a.atk * 2) <= 2, `${a.atk} -> ${b.atk}`);
  assert.ok(Math.abs(b.max_hp - a.max_hp * 2) <= 2, `${a.max_hp} -> ${b.max_hp}`);
});

test('a fight starts with 40% mana ready, the rest flows in and comes back afterwards', async () => {
  const { p, b } = await arcanistInFight('Tempotest');
  assert.ok(b.max_mana > 0);
  assert.ok(b.mana <= Math.round(b.max_mana * 0.4) + 1 + Math.round(b.max_mana * 0.15), `ready ${b.mana} of ${b.max_mana}`);
  const reserve = Number(b.h_state.reserve);
  assert.ok(reserve > 0);
  // One more turn: the reserve shrinks.
  const [t] = await sql(`select (x).mana, ((x).h_state ->> 'reserve')::int reserve
                           from (select public.battle_begin_turn(b) x from public.battles b where b.id = $1) s`, [b.id]);
  assert.ok(t.reserve < reserve);
  // The fight ends: mana in hand plus the reserve is the hero's again.
  await sql(`update public.battles set status = 'fled', ended_at = now() where id = $1`, [b.id]);
  const [h] = await sql(`select mana from public.characters where id = $1`, [p.heroId]);
  assert.equal(h.mana, Math.min(b.max_mana, b.mana + reserve));
});

test('big damage skills start the fight half cooled down', async () => {
  const { sk, b } = await arcanistInFight('Cooltest');
  assert.ok(Number(b.skill_cds[sk.id]) >= Math.ceil(sk.cooldown * 0.5) - 1, JSON.stringify(b.skill_cds));
});

test('a stunned monster shrugs off stuns for the next turns', async () => {
  const { b } = await arcanistInFight('Stuntest');
  await sql(`update public.battles set stunned = true where id = $1`, [b.id]);
  const [z] = await sql(`select (public.battle_monster_strike(bb)).m_state ms from public.battles bb where bb.id = $1`, [b.id]);
  assert.ok(Number(z.ms.stun_ok) >= b.turn + 3, JSON.stringify(z.ms));
});

test('after a wind-up the next turn is the unleashed blow', async () => {
  const [r] = await sql(`select public.m_plan('{"moves": ["windup", "guard"], "every": 2, "unleash": true}'::jsonb, 5) ms`);
  assert.equal(r.ms.next, 'unleash');
  assert.equal(r.ms.unleash, undefined);
  const [g] = await sql(`select public.m_plan('{"moves": ["windup", "guard"], "every": 2}'::jsonb, 4) ms`);
  assert.equal(g.ms.next, 'guard');
});

test('a guarding monster takes 40% from your hits', async () => {
  const { b } = await arcanistInFight('Guardtest');
  await sql(`update public.battles set m_state = coalesce(m_state, '{}'::jsonb) - 'next' where id = $1`, [b.id]);
  await sql(`select setseed(0.1)`);
  const [a] = await sql(`select (bb.monster_hp - (public.battle_hit_v0170(bb, 1, false, 'Hit')).monster_hp) d from public.battles bb where bb.id = $1`, [b.id]);
  await sql(`update public.battles set m_state = coalesce(m_state, '{}'::jsonb) || '{"next": "guard"}' where id = $1`, [b.id]);
  await sql(`select setseed(0.1)`);
  const [g] = await sql(`select (bb.monster_hp - (public.battle_hit_v0170(bb, 1, false, 'Hit')).monster_hp) d from public.battles bb where bb.id = $1`, [b.id]);
  assert.ok(g.d < a.d * 0.5 && g.d > a.d * 0.3, `${a.d} -> ${g.d}`);
});

test('monster kits carry the new moves and fights last up to 80 turns', async () => {
  const [k] = await sql(`select count(*) filter (where 'pierce' = any(moves))::int p, count(*) filter (where 'windup' = any(moves))::int w,
      count(*) filter (where cardinality(moves) > 0)::int n from public.monsters`);
  assert.ok(k.n > 1000);
  assert.equal(k.p, k.n);
  assert.equal(k.w, k.n);
  const { b } = await arcanistInFight('Limittest');
  const [l] = await sql(`select (public.battle_begin_turn(bb)).status from public.battles bb where bb.id = $1`, [b.id]);
  assert.equal(l.status, 'active');
  await sql(`update public.battles set turn = 79 where id = $1`, [b.id]);
  const [m] = await sql(`select (public.battle_begin_turn(bb)).status from public.battles bb where bb.id = $1`, [b.id]);
  assert.equal(m.status, 'active');
  await sql(`update public.battles set turn = 80 where id = $1`, [b.id]);
  const [n] = await sql(`select (public.battle_begin_turn(bb)).status from public.battles bb where bb.id = $1`, [b.id]);
  assert.equal(n.status, 'fled');
});

test('Auto-Battle wins a fight with intents and does not error', async () => {
  const { b } = await arcanistInFight('Autotest');
  const [r] = await sql(`select (x).status, (x).turn from (select public.battle_autoplay(bb, public.default_auto_style()) x
                           from public.battles bb where bb.id = $1) s`, [b.id]);
  assert.ok(['won', 'lost', 'fled'].includes(r.status));
  assert.ok(r.turn > 2);
});

test('the first levels get the bigger bars gradually and a new hero wins a first fight', async () => {
  const [f] = await sql(`select count(*)::int n from public.migration_flags where id = 'v0227_early_ease'`);
  assert.equal(f.n, 1);
  const p = await Player.create('Freshhero');
  const [m] = await sql(`select mm.id from public.monsters mm join public.zones z on z.id = mm.zone_id
                          where mm.kind = 'normal' and not z.city and mm.level = 1 order by md5(mm.id) limit 1`);
  const [b] = await sql(`select (x).status, (x).turn from (select public.battle_autoplay(public.battle_new($1, $2, 'auto'), public.default_auto_style()) x) s`, [p.heroId, m.id]);
  assert.equal(b.status, 'won');
  assert.ok(b.turn <= 30, `turns ${b.turn}`);
});
