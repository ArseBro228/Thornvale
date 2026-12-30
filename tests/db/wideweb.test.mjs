// v0.34.7: the wide web. Sixteen places, gates, forks, full circles, growing nodes and "condition:effect" keys.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const BIG = 100000;
async function hero(name, cls = 'warden', level = 40) {
  const p = await Player.create(name);
  const role = (await sql(`select role from public.subclasses where class = $1 order by role limit 1`, [cls]))[0].role;
  await sql(`update public.characters set class = $2, role = $3, level = $4, str = 30, agi = 20, intellect = 20, vit = 40, gold = 100000 where id = $1`, [p.heroId, cls, role, level]);
  return p;
}
const own = (p, ...ids) => sql(`insert into public.character_perks (character_id, perk_id, rank) select $1, x, 1 from unnest($2::text[]) x on conflict do nothing`, [p.heroId, ids]);
const owned = async (p) => (await sql(`select perk_id from public.character_perks where character_id = $1 order by 1`, [p.heroId])).map((r) => r.perk_id);
const one = async (q, v = []) => Object.values((await sql(q, v))[0])[0];
const whenMap = (p) => one(`select public.when_map($1)`, [p.heroId]);
/** The nodes from the Warden's start to `to`, without gates, forks, curses or other starts. */
const path = async (to, from = 'w_start_warden') => one(`
  with recursive e as (
    select p.id a, l b from public.perks p, unnest(p.links) l where p.class = 'web'
    union all select l, p.id from public.perks p, unnest(p.links) l where p.class = 'web'
  ), r(id, par, d) as (
    select $2::text, null::text, 0
    union select e.b, e.a, r.d + 1 from r join e on e.a = r.id join public.perks x on x.id = e.b
     where r.d < 14 and (x.kind in ('travel', 'minor', 'notable', 'sigil') or x.id = $1)
  ), f as (select distinct on (id) * from r order by id, d), w(id, par, n) as (
    select id, par, 0 from f where id = $1 union all select f.id, f.par, n + 1 from w join f on f.id = w.par
  ) select array_agg(id order by n desc) from w where id <> $2`, [to, from]);

test('the ring has sixteen places, and everything on it is joined up', async () => {
  const starts = await sql(`select start_class, round(degrees(atan2(y, x)) + 450)::int % 360 a from public.perks where class = 'web' and kind = 'start' and start_class <> 'wanderer' and start_class <> all (public.hidden_classes()) order by a`);
  assert.deepEqual(starts.map((s) => s.start_class), ['warden', 'mimic', 'druid', 'twinsoul', 'necromancer', 'artificer', 'arcanist', 'augur', 'priest', 'hourkeeper', 'bard', 'ranger', 'oathsworn', 'monk', 'marshal']);
  const kinds = Object.fromEntries((await sql(`select kind, count(*)::int n from public.perks where class = 'web' group by 1`)).map((r) => [r.kind, r.n]));
  assert.deepEqual([kinds.gate, kinds.fork, kinds.grow, kinds.curse, kinds.combo, kinds.sigil], [8, 48, 12, 10, 10, 16]);   // v0.45.0
  // v0.45.0: there is room between the class starts (they stood 507 apart).
  const near = await one(`select min(sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2))::int from public.perks a join public.perks b on a.id < b.id where a.class = 'web' and b.class = 'web' and a.start_class = any ($1) and b.start_class = any ($1)`, [starts.map((s) => s.start_class)]);
  assert.ok(near >= 1000, `only ${near} between two class starts`);
  // No two nodes sit on each other.
  assert.equal(await one(`select count(*)::int from public.perks a join public.perks b on a.id < b.id where a.class = 'web' and b.class = 'web' and (a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 < 400`), 0);
});

test('gates stand in pairs on opposite sides, forks share a crossing, circles know their size', async () => {
  const gates = await sql(`select a.id, a.gate, a.x ax, a.y ay, b.x bx, b.y by, b.gate back from public.perks a join public.perks b on b.id = a.gate where a.kind = 'gate'`);
  assert.equal(gates.length, 8);
  for (const g of gates) { assert.equal(g.back, g.id); assert.ok(Math.hypot(+g.ax + +g.bx, +g.ay + +g.by) < 5, g.id); }
  const forks = await sql(`select fork, array_agg(id order by id) ids from public.perks where class = 'web' and fork is not null group by 1`);
  assert.equal(forks.length, 24);
  for (const f of forks) {
    assert.equal(f.ids.length, 2);
    const near = await Promise.all(f.ids.map((id) => one(`select array_agg(x order by x) from (select unnest(links) x from public.perks where id = $1 union select id from public.perks where $1 = any(links)) q`, [id])));
    assert.deepEqual(near[0], near[1], `${f.fork}: both halves have the same neighbours`);
  }
  assert.equal(await one(`select count(*)::int from public.perks m where m.ring_n is not null and m.ring_n <> (select count(*) from public.perks r where r.ring = m.id)`), 0);
  assert.equal(await one(`select count(*)::int from public.perks m where m.ring_n is not null and coalesce(m.ring_fx, '{}') = '{}'`), 0);
});

test('a gate costs three points, puts you on the other side, and goes back as a pair', async () => {
  const p = await hero('Gatewalker');
  const way = await path('w_gate_0');
  assert.ok(way.length <= 5, `${way.length} steps to the nearest gate`);
  for (const id of way.slice(0, -1)) await p.call('learn_perk', { p_perk: id });
  const before = (await p.call('get_my_state')).perk_points;
  await p.call('learn_perk', { p_perk: 'w_gate_0' });
  assert.equal((await p.call('get_my_state')).perk_points, before - 3);
  const have = await owned(p);
  assert.ok(have.includes('w_gate_0') && have.includes('w_gate_4'));
  // From the far gate the hero walks on.
  const next = await one(`select l from public.perks g, unnest(g.links) l where g.id = 'w_gate_4' and l <> 'w_gate_0' limit 1`)
    ?? await one(`select id from public.perks where 'w_gate_4' = any(links) limit 1`);
  await p.call('learn_perk', { p_perk: next });
  await assert.rejects(p.call('learn_perk', { p_perk: 'w_gate_1' }), /one pair of gates/);
  await p.moveTo('hearthmoor');
  await sql(`update public.characters set city_spot = 'hm_warden', free_respec_until = now() + interval '1 day' where id = $1`, [p.heroId]);
  await assert.rejects(p.call('refund_perk', { p_perk: 'w_gate_0' }), /cut off/);
  await sql(`delete from public.character_perks where character_id = $1 and perk_id = $2`, [p.heroId, next]);
  await p.call('refund_perk', { p_perk: 'w_gate_4' });
  assert.deepEqual((await owned(p)).filter((x) => x.startsWith('w_gate')), []);
  // Two points are not enough.
  await sql(`update public.characters set bonus_perk_points = bonus_perk_points - $2 where id = $1`, [p.heroId, before - 2]);
  await assert.rejects(p.call('learn_perk', { p_perk: 'w_gate_0' }), /3 passive points/);
});

test('at a fork you own one side only', async () => {
  const p = await hero('Forkstand');
  const at = await one(`select l from public.perks f, unnest(f.links) l where f.id = 'w_fork_opener' limit 1`) ?? await one(`select id from public.perks where 'w_fork_opener' = any(links) and fork is null limit 1`);
  await own(p, at);
  await p.call('learn_perk', { p_perk: 'w_fork_opener' });
  await assert.rejects(p.call('learn_perk', { p_perk: 'w_fork_closer' }), /fork/);
  assert.equal((await whenMap(p))['hi:dmg'], 0.15);
});

test('a full circle gives its bonus, one node less does not', async () => {
  const p = await hero('Ringwright');
  const ring = (await sql(`select id from public.perks where ring = 'w_heavy_hand' order by id`)).map((r) => r.id);
  const mid = (await sql(`select fx, ring_fx from public.perks where id = 'w_heavy_hand'`))[0];
  const key = Object.keys(mid.ring_fx)[0];
  const sum = async () => Number(await one(`select public.perk_bonus($1, $2)`, [p.heroId, key]));
  await own(p, ...ring.slice(1));
  const a = await sum(), add = Number(await one(`select coalesce((fx ->> $2)::numeric, 0) from public.perks where id = $1`, [ring[0], key]));
  await own(p, ring[0]);
  assert.ok(Math.abs((await sum()) - a - add - mid.ring_fx[key]) < 1e-6);
  assert.ok(Math.abs(Number(await one(`select public.perk_bonus_map($1) ->> $2`, [p.heroId, key])) + Number(await one(`select public.train_bonus($1, $2)`, [p.heroId, key])) - (await one(`select public.perk_bonus_v0110_each($1, $2)`, [p.heroId, key]))) < 1e-6, 'both sums agree');
});

test('a growing node grows with deeds, in steps', async () => {
  const p = await hero('Longroad');
  await own(p, 'w_grow_giant_slayer');
  const boss = async () => Number(await one(`select public.perk_bonus($1, 'boss_pct')`, [p.heroId]));
  const zero = await boss();
  const g = (await sql(`select fx, grow from public.perks where id = 'w_grow_giant_slayer'`))[0];
  await sql(`select public.deeds_add($1, $2)`, [p.heroId, { boss: Math.ceil(g.grow.goal / g.grow.steps) }]);
  assert.ok(Math.abs((await boss()) - zero - g.fx.boss_pct / g.grow.steps) < 1e-6);
  await sql(`select public.deeds_add($1, '{"boss": 100000}')`, [p.heroId]);
  assert.ok(Math.abs((await boss()) - zero - g.fx.boss_pct) < 1e-6);
  assert.ok((await p.call('get_my_state')).deeds.boss > 100000);
});

// ---- in fights
const calm = (p, over = {}) => {
  const o = { monster_hp: BIG, monster_max_hp: BIG, monster_atk: 60, distance: 0, m_reach: 1, swings_left: 1, swings_total: 1, monster_heavy: null, mana: 300, max_mana: 500, turn: 4,
    hero_hp: 1000, hero_max_hp: 2000, shield: 0, m_state: '{"x": 1}', m_weak_turns: 0, m_res: '{}', pets: '[]', stunned: false, ...over };
  const keys = Object.keys(o);
  return sql(`update public.battles set ${keys.map((k, i) => `${k} = $${i + 2}`).join(', ')}, hero = hero || '{"dodge": 0, "block": 0, "thorns": 0, "regen": 0, "crit": 0}'
    where character_id = $1 and status = 'active'`, [p.heroId, ...keys.map((k) => o[k])]);
};
async function fight(p, over) {
  await p.moveTo('mossy_hollow');
  await p.call('start_fight', { p_monster: 'bramble_wolf' });
  const at = (await sql(`select * from public.battles where character_id = $1 and status = 'active'`, [p.heroId]))[0];
  await calm(p, over);
  return at;
}
/** Damage of one plain blow of 100% with this web, on the same dice. */
async function blow(p, w, over = {}) {
  await calm(p, over);
  await sql(`select setseed(0.3)`);
  return Number(await one(`select ((public.battle_hit(jsonb_populate_record(b, jsonb_build_object('hero', b.hero || jsonb_build_object('web', (b.hero -> 'web') || $2::jsonb))), 1, false, 'Test', 'physical'))).dmg_dealt - b.dmg_dealt
    from public.battles b where character_id = $1 and status = 'active'`, [p.heroId, w]));
}

test('conditions: the bonus counts only while the condition holds', async () => {
  const p = await hero('Momentous');
  await fight(p);
  const base = await blow(p, {});
  const near = (a, b) => assert.ok(Math.abs(a / base - b) < 0.02, `${a / base} is not ${b}`);
  near(await blow(p, { w: { 'hi:dmg': 0.5 } }), 1.5);
  near(await blow(p, { w: { 'lo:dmg': 0.5 } }), 1);
  near(await blow(p, { w: { 'lo:dmg': 0.5 } }, { monster_hp: BIG * 0.2 }), 1.5);
  near(await blow(p, { w: { 'night:dmg': 0.5 }, n: true }), 1.5);
  near(await blow(p, { w: { 'night:dmg': 0.5 }, n: false }), 1);
  near(await blow(p, { w: { 'late:dmg': 0.5 } }, { turn: 9 }), 1.5);
  near(await blow(p, { w: { 'early:dmg': 0.5 } }, { turn: 9 }), 1);
  near(await blow(p, { w: { 'solo:dmg': 0.2, 'near:dmg': 0.3, 'ally:dmg': 9 } }), 1.5);
  near(await blow(p, { w: { 'shield:dmg': 0.5 } }, { shield: 10 }), 1.5);
  near(await blow(p, { w: { 'plain:dmg': -0.35 } }), 0.65);
  near(await blow(p, { w: { 'state:dmg': 0.5 } }, { m_state: '{"cs": {"burning": {"t": 6}}}' }), 1.5);
});

test('damage taken, a shield at the start, a marked foe, a gift for a kill', async () => {
  const p = await hero('Shieldstart');
  await own(p, 'w_combo_marked_prey', 'w_key_stone_vow');
  const b0 = await fight(p);
  const vow = (await sql(`select fx from public.perks where id = 'w_key_stone_vow'`))[0].fx;
  assert.ok(Math.abs(b0.shield - Math.round(b0.hero_max_hp * vow['start:shield'])) <= 1, `shield ${b0.shield} of ${b0.hero_max_hp}`);
  assert.ok(b0.m_state.cs.offbalance);
  assert.deepEqual(b0.log.map((l) => l.k).filter((k) => k?.startsWith('l_web')), ['l_web_start_shield', 'l_web_start_mark']);
  const hurt = async (w, over) => { await calm(p, over); return Number(await one(`select (public.battle_hurt(jsonb_populate_record(b, jsonb_build_object('hero', b.hero || jsonb_build_object('web', $2::jsonb))), 400, 'fire', true)).dmg_taken - b.dmg_taken from public.battles b where character_id = $1 and status = 'active'`, [p.heroId, w])); };
  const plain = await hurt({});
  assert.ok((await hurt({ w: { 'any:taken': 0.5 } })) > plain * 1.4);
  assert.ok((await hurt({ w: { 'hurt:taken': -0.4 } }, { hero_hp: 500 })) < plain * 0.7);
  assert.equal(await hurt({ w: { 'hurt:taken': -0.4 } }), plain);
  await calm(p, { monster_hp: 1 });
  const [{ r }] = await sql(`select to_jsonb(public.battle_hit(jsonb_populate_record(b, jsonb_build_object('hero', b.hero || '{"web": {"w": {"kill:heal": 0.1, "kill:mana": 0.1}}}')), 1, false, 'Test', 'physical')) r from public.battles b where character_id = $1 and status = 'active'`, [p.heroId]);
  assert.equal(r.status, 'won');
  assert.ok(r.hero_hp >= 1200 && r.mana === 350, `${r.hero_hp} ${r.mana}`);
});

const useSkill = async (p, id, web, over) => {
  await calm(p, over); await sql(`select setseed(0.3)`);
  return one(`select to_jsonb(public.battle_use_skill(jsonb_populate_record(b, jsonb_build_object('hero', b.hero || jsonb_build_object('web', $3::jsonb))), s)) from public.battles b, public.skills s where b.character_id = $1 and b.status = 'active' and s.id = $2`, [p.heroId, id, web]);
};

test('combos: stronger, with a gift, and the first one keeps its state', async () => {
  const p = await hero('Combowright');
  await fight(p);
  const sk = await one(`select id from public.skills where class = 'warden' and scope = 'class' and mult > 0 and not stun and dot_turns = 0 and weak_turns = 0 and not coalesce(fx, '{}') ? 'opens' order by min_level limit 1`);
  const cs = { m_state: '{"cs": {"chilled": {"t": 9, "by": "x"}}}' };
  const plain = await useSkill(p, sk, {}, cs), strong = await useSkill(p, sk, { w: { 'combo:dmg': 0.5, 'combo:heal': 0.05, 'combo:mana': 0.1, 'combo:keep': 1 } }, cs);
  assert.ok(Math.abs(strong.dmg_dealt / plain.dmg_dealt - 1.5) < 0.03, `${strong.dmg_dealt / plain.dmg_dealt}`);
  assert.ok(strong.hero_hp > plain.hero_hp && strong.mana === plain.mana + 50);
  assert.ok(strong.m_state.cs.chilled && !plain.m_state.cs?.chilled);
  assert.deepEqual([strong.h_state.kept, strong.h_state.cmb, strong.h_state.tl.c], [true, undefined, 1]);
  assert.ok((await useSkill(p, sk, { w: { 'skill:hp': 0.1 } })).hero_hp <= 800 + 1);
  // Overpressure: blows that are not combos lose, the combo does not.
  assert.ok(Math.abs((await useSkill(p, sk, { w: { 'plain:dmg': -0.35 } }, cs)).dmg_dealt / plain.dmg_dealt - 1) < 0.03);
});

test('Poise and answers listen to the web', async () => {
  const p = await hero('Quickguard');
  await fight(p);
  const crack = async (w) => { await calm(p); return one(`select to_jsonb(public.battle_crack(jsonb_populate_record(b, jsonb_build_object('hero', b.hero || jsonb_build_object('web', $2::jsonb))), 99)) from public.battles b where character_id = $1 and status = 'active'`, [p.heroId, w]); };
  assert.equal((await crack({})).m_state.po.b, 5);
  const c = await crack({ w: { 'broke:turns': 1, 'broke:heal': 0.1 } });
  assert.equal(c.m_state.po.b, 6); assert.ok(c.hero_hp >= 1200);
  const rest = (w, an, t) => one(`select public.answer_rest($1, $2, a, $3) from public.answers a where id = 'shield_catch'`, [w, an, t]);
  assert.deepEqual(await rest({}, { id: 'shield_catch', r: 0 }, 4), { id: 'shield_catch', r: 10 });
  assert.equal((await rest({ w: { 'ans:rest': 1 } }, {}, 4)).r, 9);
  const first = await rest({ w: { 'ans:two': 1 } }, {}, 4);
  assert.deepEqual([first.r, first.u], [5, 4]);
  assert.equal((await rest({ w: { 'ans:two': 1 } }, first, 6)).r, 12);
  assert.equal((await one(`select public.when_answer('{"w": {"ans:pow": 0.5}}', '{"hit": 0.8, "back": 2}')`)).hit, 1.2);
});

test('a won fight is remembered', async () => {
  const p = await hero('Deedkeeper');
  await fight(p, { monster_hp: 1, h_state: '{"tl": {"b": 3, "c": 2}}' });
  await p.call('fight_action', { p_action: 'attack' });
  const d = (await sql(`select d from public.hero_deeds where character_id = $1`, [p.heroId]))[0].d;
  assert.equal(d.wins, 1); assert.equal(d.combos, 2); assert.ok(d.blows >= 3);
});

test('the ring: conditions, a kept state and shields work there too', async () => {
  const a = await hero('Ringside'), c = await hero('Ropeburn');
  await own(a, 'w_key_stone_vow', 'w_fork_opener');
  const [{ f }] = await sql(`select jsonb_build_array(public.pvp_fighter_live($1, 'a'), public.pvp_fighter_live($2, 'b')) f`, [a.heroId, c.heroId]);
  assert.ok(Number(f[0].shield) > 0);
  const hit = async (web) => {
    const st = { f: [{ ...f[0], web, crit: 0 }, { ...f[1], dodge: 0, block: 0 }], round: 4, actor: 0, turn: 0, dist: 1 };
    const [{ id }] = await sql(`insert into public.pvp_fights (location, challenger, target, side_a, side_b, kind, stake, status, live, started_at, state, log)
      values ('hearthmoor', $1, $2, array[$1]::uuid[], array[$2]::uuid[], 'duel', 0, 'active', true, now(), $3, '[]') returning id`, [a.heroId, c.heroId, JSON.stringify(st)]);
    await sql(`select setseed(0.3)`);
    const r = await one(`select (public.pvp_hit_v0345(p, 0, 1, 0.3, false, 'Test hits')).state -> 'f' -> 0 -> 'dealt' from public.pvp_fights p where id = $1`, [id]);
    await sql(`delete from public.pvp_fights where id = $1`, [id]);
    return Number(r);
  };
  const base = await hit({});
  assert.ok(Math.abs((await hit({ w: { 'hi:dmg': 0.5 } })) / base - 1.5) < 0.05);
  assert.ok(Math.abs((await hit({ w: { 'lo:dmg': 0.5 } })) / base - 1) < 0.05);
});
