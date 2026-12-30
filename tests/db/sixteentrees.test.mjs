// v0.34.9: every subclass branch is a tree of its own: a trunk with a fork, five crowns, roots for the late levels, a graft.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { db, useDb, Player, sql } from './helpers.mjs';
import { tuneSkill } from '../../src/lib/skilltune.ts';
import { CROWNS as LOOKS, bough, on } from '../../src/lib/crowns.ts';
import { CROWNS as OLD } from '../../scripts/branchtrees/crowns.mjs';
import { readdirSync } from 'node:fs';

// The classes added since then, one design file each.
const NEWER = await Promise.all(readdirSync(new URL('../../scripts/newclass/', import.meta.url)).filter((f) => f.endsWith('.mjs') && !['lib.mjs', 'build.mjs'].includes(f)).map((f) => import(`../../scripts/newclass/${f}`)));

const BUILD = { ...Object.fromEntries(Object.entries(OLD).map(([k, v]) => [k, v.look])), ...Object.fromEntries(NEWER.flatMap((c) => c.SPECS).map((s) => [s.id, s.look])) };

useDb();

const BIG = 1000000;
const one = async (q, v = []) => Object.values((await sql(q, v))[0])[0];
const near = (a, b, e = 0.02, m = '') => assert.ok(Math.abs(a - b) < e, `${m} ${a} is not ${b}`);
async function hero(name, role, level = 60) {
  const p = await Player.create(name);
  const [r] = await sql(`select r.role, r.class, (select id from public.subclasses s where s.role = r.role order by id limit 1) spec from public.subclasses r where role = $1 limit 1`, [role]);
  await sql(`update public.characters set class = $2, role = $3, subclass = $4, level = $5, str = 40, agi = 40, intellect = 40, vit = 60, spirit = 40, gold = 100000 where id = $1`, [p.heroId, r.class, role, r.spec, level]);
  return Object.assign(p, r);
}
const own = (p, ...ids) => sql(`insert into public.character_perks (character_id, perk_id, rank) select $1, x, 1 from unnest($2::text[]) x on conflict do nothing`, [p.heroId, ids]);
const owned = async (p) => (await sql(`select perk_id from public.character_perks where character_id = $1 order by 1`, [p.heroId])).map((r) => r.perk_id);
const ROLES = ['guardian', 'warlord', 'elementalist', 'occultist', 'marksman', 'stalker', 'shepherd', 'purifier', 'striker', 'sage', 'bonelord', 'plaguebringer', 'wildshaper', 'grovewarden', 'skald', 'trickster', ...NEWER.flatMap((c) => c.ROLES.map((r) => r.id))];

test('a tree for every subclass, each with a trunk, five crowns, roots and a graft, all of it joined up', async () => {
  const rows = await sql(`select req_role role, kind, count(*)::int n from public.perks where class = 'branch' group by 1, 2`);
  assert.deepEqual([...new Set(rows.map((r) => r.role))].sort(), [...ROLES].sort());
  for (const role of ROLES) {
    const k = Object.fromEntries(rows.filter((r) => r.role === role).map((r) => [r.kind, r.n]));
    assert.deepEqual([k.start, k.fork, k.graft, k.combo, k.grow, k.keystone], [1, 12, 1, 1, 5, 10], role);
    assert.ok(k.curse >= 1, role);
  }
  // Every node can be reached from the root.
  assert.equal(await one(`
    with recursive e as (select p.id a, l b from public.perks p, unnest(p.links) l where p.class = 'branch' union select l, p.id from public.perks p, unnest(p.links) l where p.class = 'branch'),
      r(id) as (select id from public.perks where class = 'branch' and kind = 'start' union select e.b from r join e on e.a = r.id)
    select count(*)::int from public.perks where class = 'branch' and id not in (select id from r)`), 0);
  assert.equal(await one(`select count(*)::int from public.perks a join public.perks b on a.id < b.id and a.req_role = b.req_role where a.class = 'branch' and b.class = 'branch' and (a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 < 1600`), 0);
  const crowns = await sql(`select m.id, m.ring_n, m.ring_fx, (select count(*)::int from public.perks r where r.ring = m.id) n from public.perks m where m.class = 'branch' and m.ring_n is not null`);
  assert.equal(crowns.length, 5 * ROLES.length);
  for (const c of crowns) { assert.equal(c.ring_n, 8, c.id); assert.equal(c.n, 8, c.id); assert.ok(Object.keys(c.ring_fx).length, c.id); }
  // Names of their own.
  assert.equal(await one(`select count(*)::int from public.perks where class = 'branch' and name in ('Ascension', 'Pinnacle')`), 0);
  const twice = await sql(`select name from public.perks where class = 'branch' and kind not in ('minor', 'travel', 'start', 'graft') group by req_role, name having count(*) > 1 order by name`);
  assert.deepEqual(twice.map((r) => r.name), ['One Shot', 'Shield of the Vale']);   // two old pairs
});

test('points: one at level 10, then two every five levels', async () => {
  const pts = async (l) => one(`select public.branch_points_total($1)`, [l]);
  assert.deepEqual(await Promise.all([9, 10, 12, 13, 15, 20, 30, 50, 70].map(pts)), [0, 1, 1, 2, 3, 5, 9, 17, 25]);
});

/** The cheapest way from what the hero owns to a node, as a player would click it. */
const wayTo = async (p, to) => {
  const by = new Map((await sql(`select id, kind, links, req_subclass, req_role from public.perks where class = 'branch' and req_role = $1`, [p.role])).map((n) => [n.id, { ...n, near: new Set() }]));
  for (const n of by.values()) for (const l of n.links) if (by.has(l)) { n.near.add(l); by.get(l).near.add(n.id); }
  const from = [...(await owned(p)).filter((id) => by.has(id)), ...[...by.values()].filter((n) => n.kind === 'start').map((n) => n.id)], back = new Map(from.map((id) => [id, null])), line = [...from];
  for (const id of line) for (const l of by.get(id).near) {
    const n = by.get(l);
    if (back.has(l) || (l !== to && !['minor', 'notable', 'grow', 'travel'].includes(n.kind)) || (n.req_subclass && n.req_subclass !== p.spec)) continue;
    back.set(l, id); line.push(l);
  }
  if (!back.has(to)) return null;
  const way = [];
  for (let k = to; back.get(k) !== null; k = back.get(k)) way.unshift(k);
  return way;
};
const learn = async (p, to) => { for (const id of await wayTo(p, to) ?? [to]) await p.call('learn_perk', { p_perk: id }); };

test('up the trunk, into a crown, a fork, a keystone, a graft', async () => {
  const p = await hero('Climber', 'guardian', 60);
  await learn(p, 'b_guardian_fork_a');
  await assert.rejects(p.call('learn_perk', { p_perk: 'b_guardian_fork_b' }), /fork/);
  await learn(p, 'b_guardian_fork');
  const cap = await one(`select id from public.perks where req_subclass = $1 and ring_n is not null`, [p.spec]);
  await learn(p, cap);
  assert.ok((await owned(p)).includes(cap));
  // The graft: one named node of another crown, and only one.
  const [a, b] = (await sql(`select id from public.perks where req_role = 'guardian' and kind = 'notable' and ring is not null and req_subclass <> $1 order by req_subclass, id limit 2`, [p.spec])).map((r) => r.id);
  const minor = await one(`select id from public.perks where req_role = 'guardian' and kind = 'minor' and ring is not null and req_subclass <> $1 order by id limit 1`, [p.spec]);
  await assert.rejects(p.call('learn_perk', { p_perk: a }), /specialization/i);
  await learn(p, 'b_guardian_graft');
  await assert.rejects(p.call('learn_perk', { p_perk: minor }), /specialization/i);
  await p.call('learn_perk', { p_perk: a });
  await assert.rejects(p.call('learn_perk', { p_perk: b }), /graft already holds/);
  assert.equal(await one(`select grafted from public.character_perks where character_id = $1 and perk_id = $2`, [p.heroId, a]), true);
  const st = await p.call('get_my_state');
  assert.ok(st.perks[a] === 1);
  // What it gives counts.
  const [k, v] = Object.entries((await sql(`select fx from public.perks where id = $1`, [a]))[0].fx)[0];
  assert.ok(Number(await one(`select public.perk_bonus($1, $2)`, [p.heroId, k])) >= v - 1e-9);
  // Giving back: the graft holds its node.
  await p.moveTo('hearthmoor');
  await sql(`update public.characters set city_spot = 'hm_warden', free_respec_until = now() + interval '1 day' where id = $1`, [p.heroId]);
  await assert.rejects(p.call('refund_perk', { p_perk: 'b_guardian_graft' }), /cut off/);
  await p.call('refund_perk', { p_perk: a });
  await p.call('refund_perk', { p_perk: 'b_guardian_graft' });
  assert.ok(!(await owned(p)).includes('b_guardian_graft'));
});

test('a new specialization keeps the trunk and the graft, and drops the old crown', async () => {
  const p = await hero('Changeling', 'warlord', 60);
  await learn(p, 'b_warlord_fork'); await learn(p, 'b_warlord_graft');
  const others = (await sql(`select id from public.subclasses where role = 'warlord' and id <> $1 order by id`, [p.spec])).map((r) => r.id);
  const cap = await one(`select id from public.perks where req_subclass = $1 and ring_n is not null`, [p.spec]);
  await learn(p, cap);
  const g = await one(`select id from public.perks where req_subclass = $1 and kind = 'notable' and ring is not null order by id limit 1`, [others[0]]);
  await p.call('learn_perk', { p_perk: g });
  await sql(`update public.characters set subclass = $2 where id = $1`, [p.heroId, others[1]]);
  await sql(`select public.spec_cleanup($1)`, [p.heroId]);
  let now = await owned(p);
  assert.ok(now.includes(g) && now.includes('b_warlord_graft') && now.includes('b_warlord_fork') && !now.includes(cap));
  await sql(`update public.characters set subclass = $2 where id = $1`, [p.heroId, others[0]]);
  await sql(`select public.spec_cleanup($1)`, [p.heroId]);
  now = await owned(p);
  assert.ok(!now.includes(g) && now.includes('b_warlord_graft'));
});

// ---------------------------------------------------------------- skills as the tree changes them
const tune = async (over, w) => one(`select to_jsonb(public.skill_tune(jsonb_populate_record(s, $1::jsonb), $2::jsonb)) from public.skills s where id = (select id from public.skills where mult > 0 and hits = 1 order by id limit 1)`,
  [{ mult: 2, hits: 1, mana: 40, cooldown: 6, dot_pct: 0, dot_turns: 0, weak_pct: 0, weak_turns: 0, stun: false, exec_below: 0, exec_mult: 0, heal_pct: 0, shield_pct: 0, drain_pct: 0, buff_k: null, buff_turns: 0, summon: null, fx: {}, dmg_type: 'fire', ...over }, w]);
test('skill tuners', async () => {
  const dot = { dot_pct: 0.3, dot_turns: 3 };
  assert.equal((await tune(dot, { 'dot:turns': 2 })).dot_turns, 5);
  near((await tune(dot, { 'dot:power': 0.2 })).dot_pct, 0.36, 0.01);
  const burst = await tune(dot, { 'dot:burst': 0.8 });
  near(burst.mult, 2 + 0.72, 0.03); assert.equal(burst.dot_turns, 0); assert.equal(burst.fx.opens, 'burning');
  assert.equal((await tune(dot, {})).mult, 2);
  const st = await tune({ stun: true }, { 'stun:weak': 0.15 }); near(st.weak_pct, 0.15); assert.equal(st.weak_turns, 2);
  assert.equal((await tune({ weak_pct: 0.2, weak_turns: 2 }, { 'weak:turns': 1 })).weak_turns, 3);
  assert.equal((await tune({ buff_k: 'atk', buff_turns: 3 }, { 'buff:turns': 1 })).buff_turns, 4);
  assert.equal((await tune({ summon: 'wolf', dot_turns: 4 }, { 'summon:turns': 2, 'dot:turns': 5 })).dot_turns, 6);
  near((await tune({ heal_pct: 0.2 }, { 'heal:shield': 0.5 })).shield_pct, 0.1, 0.01);
  near((await tune({ shield_pct: 0.2 }, { 'shield:heal': 0.5 })).heal_pct, 0.1, 0.01);
  near((await tune({ drain_pct: 0.2 }, { 'drain:more': 0.5 })).drain_pct, 0.3, 0.02);
  assert.equal((await tune({}, { 'cost:less': 0.25 })).mana, 30);
  const ex = await tune({ exec_below: 0.3, exec_mult: 4 }, { 'exec:from': 0.1, 'exec:dmg': 0.2 }); near(ex.exec_below, 0.4); near(ex.exec_mult, 4.8, 0.05); assert.equal(ex.mult, 2);
  near((await tune({}, { 'single:dmg': 0.1, 'multi:dmg': 0.9, 'long:dmg': 0.9, 'short:dmg': 0.9 })).mult, 2.2, 0.02);
  near((await tune({ hits: 3 }, { 'single:dmg': 0.9, 'multi:dmg': 0.1 })).mult, 2.2, 0.02);
  near((await tune({ cooldown: 9 }, { 'long:dmg': 0.1 })).mult, 2.2, 0.02);
  near((await tune({ cooldown: 4 }, { 'short:dmg': 0.1 })).mult, 2.2, 0.02);
});

// ---------------------------------------------------------------- in fights
const calm = (p, over = {}) => {
  const o = { monster_hp: BIG, monster_max_hp: BIG, monster_atk: 60, distance: 0, m_reach: 1, swings_left: 1, swings_total: 1, monster_heavy: null, mana: 300, max_mana: 500, turn: 4,
    hero_hp: 1000, hero_max_hp: 2000, shield: 0, m_state: '{"x": 1}', m_weak_turns: 0, m_res: '{}', pets: '[]', stunned: false, h_state: '{}', skill_cds: '{}', log: '[]', crits: 0, ...over };
  const keys = Object.keys(o);
  return sql(`update public.battles set ${keys.map((k, i) => `${k} = $${i + 2}`).join(', ')}, hero = hero || '{"dodge": 0, "block": 0, "thorns": 0, "regen": 0, "crit": 0, "buffs": []}'
    where character_id = $1 and status = 'active'`, [p.heroId, ...keys.map((k) => o[k])]);
};
async function fight(p, over) {
  await p.moveTo('mossy_hollow');
  await p.call('start_fight', { p_monster: 'bramble_wolf' });
  await calm(p, over);
}
const withWeb = (web) => ({ web });
/** Runs one engine function on the running fight with this web, always on the same dice, and returns the fight after it. */
async function run(p, fn, web, over = {}, heroOver = {}) {
  await calm(p, over); await sql(`select setseed(0.3)`);
  return one(`select to_jsonb(${fn}) from (select (jsonb_populate_record(b, jsonb_build_object('hero', b.hero || $2::jsonb))).* from public.battles b where character_id = $1 and status = 'active' offset 0) q, lateral (select q::text::public.battles b) x`,
    [p.heroId, { ...withWeb({ w: web }), ...heroOver }]);
}
const HIT = `public.battle_hit(b, 1, false, 'Test', 'physical')`;
const HURT = (n) => `public.battle_hurt(b, ${n}, 'fire', true)`;

test('new conditions: stunned, pets, blessings, songs, longer and longer, plain blows, after a dodge', async () => {
  const p = await hero('Conditional', 'guardian', 40);
  await fight(p);
  const base = (await run(p, HIT, {})).dmg_dealt, x = async (w, o, h) => (await run(p, HIT, w, o, h)).dmg_dealt / base;
  near(await x({ 'stun:dmg': 0.5 }), 1); near(await x({ 'stun:dmg': 0.5 }, { stunned: true }), 1.5);
  near(await x({ 'pet:dmg': 0.5 }), 1); near(await x({ 'pet:dmg': 0.5 }, { pets: '[{"name": "Wolf", "power": 0.2}]' }), 1.5);
  near(await x({ 'bless:dmg': 0.5 }), 1); near(await x({ 'bless:dmg': 0.5 }, {}, { buffs: [{ k: 'res', add: 0.1, turns: 3 }] }), 1.5);
  near(await x({ 'song:dmg': 0.5 }), 1); near(await x({ 'song:dmg': 0.5 }, { h_state: '{"cm": {"k": "x", "song": {"id": "s"}}}' }), 1.5);
  near(await x({ 'ramp:dmg': 0.05 }, { turn: 1 }), 1); near(await x({ 'ramp:dmg': 0.05 }, { turn: 5 }), 1.2); near(await x({ 'ramp:dmg': 0.05 }, { turn: 40 }), 1.4);
  near(await x({ 'swing:dmg': 0.5 }), 1.5); near(await x({ 'swing:dmg': 0.5 }, { h_state: '{"sk": true}' }), 1);
  near(await x({ 'evade:dmg': 0.5 }), 1);
  const ev = await run(p, HIT, { 'evade:dmg': 0.5 }, { h_state: '{"ev": true}' }); near(ev.dmg_dealt / base, 1.5); assert.ok(!('ev' in ev.h_state));
  const hurt = async (w, o) => (await run(p, HURT(400), w, o)).dmg_taken, h0 = await hurt({});
  near((await hurt({ 'pet:taken': -0.2 }, { pets: '[{"name": "Wolf", "power": 0.2}]' })) / h0, 0.8, 0.03);
  near((await hurt({ 'stun:taken': 0.2 }, { stunned: true })) / h0, 1.2, 0.03);
});

test('new moments: a critical hit, a kill, low health, a new turn, a dodge', async () => {
  const p = await hero('Momental', 'guardian', 40);
  await fight(p);
  const crit = `public.battle_hit(b, 1, true, 'Test', 'physical')`, w = { 'crit:heal': 0.05, 'crit:mana': 0.1, 'crit:shield': 0.05 };
  const c = await run(p, crit, w); assert.ok(c.hero_hp >= 1090 && c.mana >= 350 && c.shield >= 95, JSON.stringify([c.hero_hp, c.mana, c.shield]));
  const c2 = await run(p, crit, w, { h_state: '{"ct": 4}' }); assert.ok(c2.hero_hp === 1000 && c2.shield === 0, 'once a turn');
  assert.equal((await run(p, HIT, w)).shield, 0);
  const k = await run(p, HIT, { 'kill:shield': 0.1, 'kill:cds': 2, 'kill:heal': 0.1 }, { monster_hp: 1, skill_cds: '{"a": 5, "b": 1}' });
  assert.equal(k.status, 'won'); assert.ok(k.hero_hp >= 1190);
  const low = await run(p, HURT(700), { 'low:shield': 0.2 }, { hero_hp: 1000 });
  assert.ok(low.shield > 350 && low.h_state.ls, JSON.stringify([low.hero_hp, low.shield]));
  assert.equal((await run(p, HURT(700), { 'low:shield': 0.2 }, { hero_hp: 1000, h_state: '{"ls": true}' })).shield, 0);
  assert.ok((await run(p, `public.battle_begin_turn(b)`, { 'turn:shield': 0.03 })).shield >= 58);
  const e = await run(p, `public.web_evaded(b)`, { 'evade:heal': 0.05, 'evade:mana': 0.1, 'evade:shield': 0.05 });
  assert.ok(e.hero_hp >= 1090 && e.mana >= 350 && e.shield >= 95 && e.h_state.ev && e.h_state.evt === 4);
  assert.equal((await run(p, `public.web_evaded(b)`, { 'evade:heal': 0.05 }, { h_state: '{"evt": 4}' })).hero_hp, 1000);
  // A dodge and a block in the fight itself are noticed.
  await calm(p);
  await sql(`update public.battles set hero = hero || '{"dodge": 50, "web": {"w": {"evade:shield": 0.05}}}' where character_id = $1 and status = 'active'`, [p.heroId]);
  for (let i = 0; i < 6; i++) await p.call('fight_action', { p_action: 'guard' });
  const b = (await sql(`select log, shield, h_state from public.battles where character_id = $1 and status = 'active'`, [p.heroId]))[0];
  if (b.log.some((l) => /dodge/.test(l.k))) assert.ok(b.log.some((l) => l.k === 'l_web_shield'), b.log.map((l) => l.k).join());
});

test('skills that cost nothing or are ready again at once', async () => {
  const p = await hero('Luckyhand', 'guardian', 40);
  await fight(p);
  const id = await one(`select id from public.skills where class = 'warden' and scope = 'class' and mult > 0 and mana > 0 and cooldown > 2 order by min_level limit 1`);
  const use = (w, over) => run(p, `public.battle_use_skill(b, (select s from public.skills s where id = '${id}'))`, w, over);
  const a = await use({ 'swing:dmg': 0.1 }), free = await use({ 'skill:free': 0.5, 'skill:again': 0.5 });
  assert.ok(a.mana < 300); assert.ok(!('sk' in a.h_state));
  let nf = 0, na = 0;
  for (let i = 0; i < 40; i++) {
    await calm(p); await sql(`select setseed($1)`, [i / 41]);
    const r = await one(`select to_jsonb(public.battle_use_skill(jsonb_populate_record(b, jsonb_build_object('hero', b.hero || '{"web": {"w": {"skill:free": 0.4, "skill:again": 0.4}}}')), s)) from public.battles b, public.skills s where b.character_id = $1 and b.status = 'active' and s.id = $2`, [p.heroId, id]);
    const f = r.log.some((l) => l.k === 'l_skill_free'), g = r.log.some((l) => l.k === 'l_skill_again');
    nf += f; na += g;
    assert.equal(r.mana >= 300, f); assert.equal(r.skill_cds[id] === 1, g);
  }
  assert.ok(nf > 6 && nf < 28 && na > 6 && na < 28, `${nf} ${na}`);
  assert.ok(free);
});

// ---------------------------------------------------------------- the fork in each trunk
const pre = (cm, sk, ctx = {}) => one(`select public.cm_pre_skill($1, jsonb_populate_record((select s from public.skills s where id = (select min(id) from public.skills where mult > 0 and hits = 1)), $2::jsonb), $3)`,
  [cm, { mult: 2, hits: 1, mana: 40, cooldown: 6, exec_below: 0, heal_pct: 0, shield_pct: 0, buff_k: null, stun: false, dot_turns: 0, weak_turns: 0, summon: null, kind: 'magic', dmg_type: 'fire', fx: {}, ...sk }, { turn: 4, hp: 100, max: 100, ...ctx }]);
const after = (cm, kind, sk = {}, landed = 1) => one(`select public.cm_after($1, $2, jsonb_populate_record((select s from public.skills s where id = (select min(id) from public.skills where mult > 0 and hits = 1)), $3::jsonb), $4)`,
  [cm, kind, { mult: 2, hits: 1, exec_below: 0, heal_pct: 0, shield_pct: 0, buff_k: null, mana_pct: 0, stun: false, dot_turns: 0, weak_turns: 0, summon: null, guard: false, kind: 'magic', dmg_type: 'fire', fx: {}, ...sk }, landed]);
const hit = (cm, dt = 'physical') => one(`select public.cm_hit($1, $2)`, [cm, { dtype: dt }]);
const hurt = (cm, taken, max = 1000) => one(`select public.cm_hurt($1, $2, $3, false)`, [cm, taken, max]);
const tick = (cm, ctx = {}) => one(`select public.cm_tick($1, $2)`, [cm, { turn: 5, far: true, ...ctx }]);

test('Grit, Momentum, Reactions, Hex, Aim, Openings', async () => {
  let r = await hurt({ k: 'grit', n: 5 }, 50); assert.equal(r.cm.n, 5);
  r = await hurt({ k: 'grit', n: 5, x: { 'grit:cap': 2 } }, 50); assert.equal(r.cm.n, 6);
  assert.equal((await pre({ k: 'grit', n: 4, x: { 'grit:keep': 2 } })).cm.n, 2); assert.equal((await pre({ k: 'grit', n: 4 })).cm.n, 0);
  assert.equal((await hurt({ k: 'momentum', n: 5 }, 500)).cm.n, 0); assert.equal((await hurt({ k: 'momentum', n: 5, x: { 'momentum:hold': 1 } }, 500)).cm.n, 2);
  near((await hit({ k: 'momentum', n: 5, x: { 'momentum:per': 0.02 } })).m, 1.3);
  // Three elements in a row: the third one adds.
  const x = { 'react:triad': 0.3 };
  r = await pre({ k: 'attune', el: 'fire', x }, { dmg_type: 'frost' }); near(r.cm.cur.m, 1.3); assert.equal(r.cm.el0, 'fire');
  r = await pre(r.cm, { dmg_type: 'lightning' }); near(r.cm.cur.m, 1.69); r = await pre(r.cm, { dmg_type: 'frost' }); near(r.cm.cur.m, 1.3);
  near((await pre({ k: 'attune', el: 'fire', x: { 'react:same': 0.12 } })).cm.cur.m, 1.12); near((await pre({ k: 'attune', el: 'fire' })).cm.cur.m, 1);
  assert.equal((await after({ k: 'hex', n: 5, x: { 'hex:cap': 2 } }, 'skill')).cm.n, 6); assert.equal((await after({ k: 'hex', n: 5 }, 'skill')).cm.n, 5);
  assert.equal((await pre({ k: 'hex', n: 5, x: { 'hex:keep': 3 } }, { exec_below: 0.3 })).cm.n, 3);
  assert.equal((await hurt({ k: 'aim', n: 3 }, 50)).cm.n, 2); assert.equal((await hurt({ k: 'aim', n: 3, x: { 'aim:hold': 1 } }, 50)).cm.n, 3);
  assert.equal((await tick({ k: 'aim', n: 3 })).cm.n, 3); assert.equal((await tick({ k: 'aim', n: 3, x: { 'aim:cap': 1 } })).cm.n, 4);
  near((await hit({ k: 'opening', n: 1, x: { 'opening:per': 0.2 } })).m, 1.35);
  assert.equal(await one(`select public.cm_tuned('{"k": "opening", "n": 1}', '{"opening:start": 2, "hi:dmg": 1}') ->> 'n'`), '2');
  assert.deepEqual(await one(`select public.cm_tuned('{"k": "grit"}', '{"grit:cap": 2, "song:dmg": 0.1, "hi:dmg": 1}') -> 'x'`), { 'grit:cap': 2 });
});

test('Zeal, Chi, Harmony, Souls, Blight, Shapes, Songs', async () => {
  let r = await after({ k: 'zeal', n: 2, x: { 'zeal:need': 1, 'zeal:burst': 0.8 } }, 'skill'); assert.equal(r.cm.n, 0); assert.equal(r.riders[0].m, 2);
  assert.equal((await after({ k: 'zeal', n: 2 }, 'skill')).cm.n, 3);
  assert.equal((await after({ k: 'chi', n: 5, x: { 'chi:cap': 2 } }, 'basic', {}, 2)).cm.n, 7); assert.equal((await pre({ k: 'chi', n: 5, x: { 'chi:keep': 2 } })).cm.n, 2);
  // Harmony: attack, support, attack, support: each change of hand adds a step.
  const x = { 'harmony:rise': 0.1 }, sup = { mult: 0, heal_pct: 0.2 };
  let cm = { k: 'harmony', x }; const ms = [];
  for (const s of [{}, sup, {}, sup, {}, sup, {}]) { const q = await pre(cm, s); if (!s.heal_pct) ms.push(q.cm.cur.m); cm = (await after(q.cm, 'skill', s)).cm; }
  assert.deepEqual(ms, [1, 1.5, 1.7, 1.7]);
  cm = (await after(cm, 'skill')).cm; assert.equal(cm.hr, 0);
  r = await after({ k: 'bone', c: 'necromancer', so: 3, x: { 'bone:cap': 1, 'bone:soul': 0.08 } }, 'skill', { summon: 'x' }); near(r.riders[0].soul, 0.23, 0.001); assert.equal(r.riders[0].cap, 4);
  r = await after({ k: 'blight', bl: { n: 6, p: 0.1, t: 1 }, x: { 'blight:cap': 3, 'blight:turns': 3 } }, 'skill', { fx: { blight: 0.1 } }); assert.deepEqual([r.cm.bl.n, r.cm.bl.t], [7, 7]);
  near((await hit({ k: 'wild', c: 'druid', form: 'wolf', x: { 'shape:power': 0.2 } })).m, 1.44); near((await hit({ k: 'wild', c: 'druid', form: 'tree', x: { 'tree:walk': 1 } })).m, 1); near((await hit({ k: 'wild', c: 'druid', form: 'tree' })).m, 0.7);
  near((await tick({ k: 'grove', form: 'tree', x: { 'tree:deep': 0.02 } })).riders[0].p, 0.05, 0.001);
  const song = { id: 's', name: 'Song', p: { atk: 0.1 }, cres: 5 };
  assert.equal((await tick({ k: 'skald', song, x: { 'song:cap': 2 } })).cm.song.cres, 6); assert.equal((await tick({ k: 'skald', song })).cm.song.cres, 5);
  assert.equal((await after({ k: 'skald', song, x: { 'song:encore': 1 } }, 'skill', { fx: { finale: true } })).cm.song.cres, 0); assert.ok(!('song' in (await after({ k: 'skald', song }, 'skill', { fx: { finale: true } })).cm));
  assert.ok(await tick({ k: 'trick', song, x: { 'trick:charm': 0.1, 'trick:pulse': 0.25 } }));
});

// ---------------------------------------------------------------- everything at once, for every subclass
test('every power of every tree at once: whole fights with every skill, without an error', async () => {
  for (const role of ROLES) {
    const p = await hero(`All_${role.slice(0, 11)}`, role, 60);
    await own(p, ...(await sql(`select id from public.perks where class = 'branch' and req_role = $1 and kind <> 'start'`, [role])).map((r) => r.id));
    const tuneKeys = Object.keys((await p.call('get_my_state')).tune ?? {});
    assert.ok(tuneKeys.length, role);
    const ids = (await sql(`select s.id from public.skills s where s.class = $1 and (s.scope = 'class' or s.role = $2 or s.subclass = $3)`, [p.class, role, p.spec])).map((r) => r.id);
    await sql(`insert into public.character_skills (character_id, skill_id, equipped) select $1, x, true from unnest($2::text[]) x on conflict do nothing`, [p.heroId, ids]);
    await fight(p, { hero_hp: 60000, hero_max_hp: 60000, mana: 9000, max_mana: 9000 });
    let used = 0;
    for (const id of ids) {
      await sql(`update public.battles set mana = max_mana, skill_cds = '{}', stunned = false, distance = 1, hero_hp = greatest(hero_hp, 40000) where character_id = $1 and status = 'active'`, [p.heroId]);
      try { await p.call('fight_action', { p_action: `skill:${id}` }); used++; }
      catch (e) { assert.ok(!/column|operator|function|syntax|constraint|type |record/i.test(e.message), `${role} ${id}: ${e.message}`); }
      if (!(await sql(`select 1 from public.battles where character_id = $1 and status = 'active'`, [p.heroId])).length) break;
    }
    assert.ok(used >= 4, `${role} used ${used} of ${ids.length}`);
    await p.call('fight_action', { p_action: 'attack' }).catch((e) => assert.ok(!/column|operator|function|syntax|constraint|type |record/i.test(e.message), e.message));
    await sql(`delete from public.battles where character_id = $1`, [p.heroId]);
  }
});

test('the same in the ring, both sides, every skill', async () => {
  for (const role of ROLES) {
    const a = await hero(`Ra_${role.slice(0, 11)}`, role, 60), c = await hero(`Rb_${role.slice(0, 11)}`, role, 60);
    const all = (await sql(`select id from public.perks where class = 'branch' and req_role = $1 and kind <> 'start'`, [role])).map((r) => r.id);
    await own(a, ...all); await own(c, ...all);
    const ids = (await sql(`select s.id from public.skills s where s.class = $1 and (s.scope = 'class' or s.role = $2 or s.subclass = $3)`, [a.class, role, a.spec])).map((r) => r.id);
    for (const p of [a, c]) await sql(`insert into public.character_skills (character_id, skill_id, equipped) select $1, x, true from unnest($2::text[]) x on conflict do nothing`, [p.heroId, ids]);
    const [{ f }] = await sql(`select jsonb_build_array(public.pvp_fighter_live($1, 'a'), public.pvp_fighter_live($2, 'b')) f`, [a.heroId, c.heroId]);
    assert.ok(f[0].web.w && (f[0].cm?.x || role === 'none'), role);
    for (const q of f) Object.assign(q, { hp: 90000, max: 90000, mana: 9000, maxm: 9000, dodge: 5 });
    const [{ id }] = await sql(`insert into public.pvp_fights (location, challenger, target, side_a, side_b, kind, stake, status, live, started_at, state, log)
      values ('hearthmoor', $1, $2, array[$1]::uuid[], array[$2]::uuid[], 'duel', 0, 'active', true, now(), $3, '[]') returning id`, [a.heroId, c.heroId, JSON.stringify({ f, round: 3, actor: 0, turn: 0, dist: 1 })]);
    let used = 0;
    for (const [n, s] of [...ids, null, null].entries())
      for (const i of [n % 2]) {
        await db.query('savepoint one');
        try {
          const [{ st, log }] = await sql(`select (x).state st, (x).log log from (select public.pvp_do(p, ${i}, '${s ? `skill:${s}` : 'attack'}', ${1 - i}) x from public.pvp_fights p where id = $1) q`, [id]);
          st.round += i; st.dist = 1; log.splice(0);
          for (const q of st.f) Object.assign(q, { mana: 9000, cds: {}, stun: 0, hp: Math.max(q.hp, 50000), out: null });
          await sql(`update public.pvp_fights set state = $2, log = $3 where id = $1`, [id, JSON.stringify(st), JSON.stringify(log)]);
          used++;
        } catch (e) { await db.query('rollback to savepoint one'); assert.equal(e.code, 'P0001', `${role} ${s}: ${e.message} ${e.where ?? ''}`); }
      }
    assert.ok(used >= ids.length / 2, `${role} used ${used} of ${ids.length}`);
  }
});

test('the client shows a skill as the server uses it', async () => {
  const skills = (await sql(`select to_jsonb(s) j from public.skills s order by id`)).map((r) => r.j);
  const keys = ['dot:power', 'dot:turns', 'dot:burst', 'summon:turns', 'weak:turns', 'stun:weak', 'buff:turns', 'heal:shield', 'shield:heal', 'drain:more', 'cost:less', 'exec:from', 'exec:dmg', 'multi:dmg', 'single:dmg', 'long:dmg', 'short:dmg'];
  const val = (k, n) => (/turns$/.test(k) ? n : k === 'dot:burst' ? 0.4 * n : 0.17 * n);
  const cases = [...keys.map((k) => ({ [k]: val(k, 1) })), ...[1, 2, 4].map((n) => Object.fromEntries(keys.map((k) => [k, val(k, n)]))), Object.fromEntries(keys.filter((k) => k !== 'dot:burst').map((k) => [k, val(k, 2)]))];
  const pick = (s) => Object.fromEntries(['mult', 'hits', 'mana', 'dot_pct', 'dot_turns', 'weak_pct', 'weak_turns', 'buff_turns', 'heal_pct', 'shield_pct', 'drain_pct', 'exec_below', 'exec_mult'].map((k) => [k, Math.round(Number(s[k] ?? 0) * 1000) / 1000]).concat([['opens', s.fx?.opens ?? null]]));
  for (const w of cases) {
    const rows = await sql(`select to_jsonb(public.skill_tune(s, $1::jsonb)) j from public.skills s order by id`, [w]);
    skills.forEach((s, i) => {
      const a = pick(rows[i].j), b = pick(tuneSkill(s, w));
      for (const k of Object.keys(a)) if (a[k] !== b[k] && !(typeof a[k] === 'number' && Math.abs(a[k] - b[k]) < 0.0015)) assert.fail(`${s.id} ${JSON.stringify(w)} ${k}: server ${a[k]}, client ${b[k]}`);
    });
  }
});

test('crowns.ts and crowns.mjs name the same colours, leaves and signs, and stand where the nodes are', async () => {
  assert.deepEqual(Object.fromEntries(Object.entries(LOOKS)), BUILD);
  const caps = await sql(`select req_role role, req_subclass spec, x::int x, y::int y from public.perks where class = 'branch' and ring_n is not null order by req_role, x`);
  const at = [[-1180, 0], [-640, -640], [0, -900], [640, -640], [1180, 0]];   // v0.45.0: further apart
  for (const role of ROLES) assert.deepEqual(caps.filter((c) => c.role === role).map((c) => [c.x, c.y]), at);
  // The small node on each bough lies on the curve the client draws.
  for (const n of await sql(`select req_role role, req_subclass spec, x::int x, y::int y from public.perks where id like '%\\_n0' and class = 'branch'`)) {
    const i = caps.filter((c) => c.role === n.role).findIndex((c) => c.spec === n.spec), curve = bough(i, at);
    const off = Math.min(...Array.from({ length: 201 }, (_, k) => { const [x, y] = on(curve, k / 200); return Math.hypot(x - n.x, y - n.y); }));
    assert.ok(off < 6, `${n.spec}: ${off}`);
  }
});
