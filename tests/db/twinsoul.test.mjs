// v0.35.3: the Twinsoul. Two souls with a health bar each, changing places, Rest and Grudge, the last one standing, Side by Side, and the same in the ring.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';
import { alonePct, dayPct, freshPct, giftPct, grudgeBlow, nightPct, restPct, sideBlow, soulNote, soulOther, soulRefuse, soulTop } from '../../src/lib/soul.ts';

useDb();

const BIG = 1000000;
const one = async (q, v = []) => Object.values((await sql(q, v))[0])[0];
async function twinsoul(name, { level = 30, role = null, spec = null, skills = [], perks = [] } = {}) {
  const p = await Player.create(name);
  await sql(`update public.characters set class = 'twinsoul', role = $2, subclass = $3, level = $4, spirit = 80, agi = 30, vit = 60, gold = 100000 where id = $1`, [p.heroId, role, spec, level]);
  for (const s of skills) await sql(`insert into public.character_skills (character_id, skill_id, equipped) values ($1, $2, true)`, [p.heroId, s]);
  for (const s of perks) await sql(`insert into public.character_perks (character_id, perk_id, rank) values ($1, $2, 1)`, [p.heroId, s]);
  return p;
}
const fight = async (p) => (await sql(`select * from public.battles where character_id = $1 order by started_at desc, id desc limit 1`, [p.heroId]))[0];
const put = (p, q, v = []) => sql(`update public.battles set ${q} where character_id = $1 and status = 'active'`, [p.heroId, ...v]);
/** A foe right in front of you that does not die and does nothing on its own. The Day is out, it is neither day nor night, both souls are whole. */
async function solo(p, over = {}) {
  await p.moveTo('mossy_hollow');
  await p.call('start_fight', { p_monster: 'bramble_wolf' });
  const o = { monster_hp: BIG, monster_max_hp: BIG, monster_atk: 0, distance: 0, m_reach: 1, swings_left: 1, swings_total: 1, monster_heavy: null, mana: 300, max_mana: 500, hero_hp: 4000, hero_max_hp: 4000, shield: 0,
    m_state: '{}', m_weak_turns: 0, m_res: '{}', pets: '[]', stunned: true, skill_cds: '{}', ...over };
  const k = Object.keys(o);
  await sql(`update public.battles set ${k.map((x, i) => `${x} = $${i + 2}`).join(', ')}, hero = hero || '{"dodge": 0, "block": 0, "thorns": 0, "regen": 0, "crit": 0, "double": 0}',
    h_state = jsonb_set(h_state - 'an', '{cm}', (h_state -> 'cm') || '{"a": "d", "tm": "-", "oh": 4000, "om": 4000, "dd": 0.1, "nn": 0.1, "n": 0}') where character_id = $1 and status = 'active'`, [p.heroId, ...k.map((x) => o[x])]);
  return fight(p);
}
/** The same turn again: a fresh swing, no cooldowns; cm: keys of the mechanic to set. */
const again = (p, cm = {}, more = '') => put(p, `swings_left = 1, swings_total = 1, distance = 0, skill_cds = '{}', mana = 300, hero_hp = 4000, shield = 0, monster_hp = ${BIG}, m_state = '{}', m_weak_turns = 0, stunned = true, m_dots = '[]'${more},
  h_state = jsonb_set(h_state - 'bleed' - 'burn' - 'poison', '{cm}', (h_state -> 'cm') - 'cg' - 'f' - 'oa' - 'al' - 'sd' || $2)`.replace(", m_dots = '[]'", ''), [JSON.stringify({ a: 'd', oh: 4000, n: 0, ...cm })]);
const act = (p, a) => p.call('fight_action', { p_action: a });
const use = (p, id) => act(p, `skill:${id}`);
const count = (b, k) => b.log.filter((l) => l.k === k).length;
const cm = (b) => b.h_state.cm;
const dealt = (b) => BIG - b.monster_hp;
const mult = async (m) => Number((await one(`select public.cm_hit($1::jsonb, '{}')`, [JSON.stringify(m)])).m);

test('the class is complete: skills, two kit skills, two trees, a trainer in every city that has trainers', async () => {
  const n = Object.fromEntries((await sql(`select scope, count(*)::int n from public.skills k where class = 'twinsoul' or subclass in (select id from public.subclasses where class = 'twinsoul') group by 1`)).map((r) => [r.scope, r.n]));
  assert.deepEqual(n, { class: 10, role: 8, subclass: 40, kit: 2 });
  assert.equal(await one(`select count(*)::int from public.perks where class = 'branch' and req_role in ('kindred', 'riven')`), 2 * 142);
  assert.equal(await one(`select count(*)::int from public.city_spots a where a.npc = 'bard' and not exists (select 1 from public.city_spots b where b.city = a.city and b.npc = 'twinsoul')`), 0);
  assert.deepEqual(await sql(`select name from public.skills group by name having count(*) > 1 and bool_or(class = 'twinsoul')`), []);
  // Both souls have something to do at every step: a skill of the Day and one of the Night in the class, in each subclass and in most crowns.
  for (const w of [`class = 'twinsoul' and scope = 'class'`, `role = 'kindred' and scope = 'role'`, `role = 'riven' and scope = 'role'`])
    assert.equal(await one(`select count(distinct fx ->> 'soul')::int from public.skills where ${w} and fx ? 'soul'`), 2, w);
  // Every skill says who can do it, and no skill has a key the rules do not know.
  const keys = (await sql(`select distinct jsonb_object_keys(fx) k from public.skills k where class = 'twinsoul' or subclass in (select id from public.subclasses where class = 'twinsoul')`)).map((r) => r.k);
  for (const k of ['soul', 'change', 'tend', 'wake', 'chorus', 'twin', 'side', 'provoke']) assert.ok(keys.includes(k), k);
});

test('two souls walk in, the one whose hour it is goes first', async () => {
  const p = await twinsoul('Walker', { level: 5 });
  await p.moveTo('mossy_hollow');
  await p.call('start_fight', { p_monster: 'bramble_wolf' });
  const b = await fight(p), night = await one(`select public.world_night($1)`, [b.started_at]);
  assert.deepEqual([cm(b).k, cm(b).a, cm(b).tm, cm(b).oh, cm(b).om], ['souls', night ? 'n' : 'd', night ? 'n' : 'd', b.hero_hp, b.hero_max_hp]);
  assert.deepEqual([dayPct(cm(b)), nightPct(cm(b))], night ? [10, 20] : [20, 10]);
  assert.deepEqual([Math.round(cm(b).dd * 100), Math.round(cm(b).nn * 100)], [dayPct(cm(b)), nightPct(cm(b))]);
  assert.deepEqual(await one(`select public.cm_label($1::jsonb)`, [JSON.stringify(cm(b))]), { name: 'Rest', n: 0, max: soulTop(cm(b)) });
});

test('changing places is free, once a turn; health and afflictions stay with their soul', async () => {
  const p = await twinsoul('Changer', { level: 5 });
  await solo(p);
  await again(p, { oh: 2500 }); await put(p, `h_state = h_state || '{"bleed": {"d": 30, "t": 3}}'`);
  const t = (await fight(p)).turn;
  let b = await act(p, 'swap');
  assert.deepEqual([b.turn, b.swings_left, cm(b).a, b.hero_hp, cm(b).oh], [t, 1, 'n', 2500, 4000]);
  assert.deepEqual([b.h_state.bleed, cm(b).oa], [undefined, { bleed: { d: 30, t: 3 } }], 'the wound waits inside');
  assert.equal(count(b, 'l_soul_night_out'), 1);
  await assert.rejects(act(p, 'swap'), /changed places this turn/);
  assert.equal(soulRefuse(cm(b), b.turn), 'done');
  b = await act(p, 'skip');
  assert.equal(b.hero_hp, 2500, 'nobody bleeds'); assert.equal(soulRefuse(cm(b), b.turn), null);
  b = await act(p, 'swap');
  assert.deepEqual([cm(b).a, b.h_state.bleed, cm(b).oa], ['d', { d: 30, t: 3 }, undefined]);
  b = await act(p, 'skip'); assert.ok(b.log.some((l) => l.k === 'l_bleed_for'));
  await again(p, { al: 1, oh: 0 });
  await assert.rejects(act(p, 'swap'), /nobody left/);
});

test('the Day hits harder and the Night takes less, twice as much in their own hour; the card says the same', async () => {
  const b0 = { k: 'souls', c: 'twinsoul', oh: 10, om: 100, n: 3 };
  for (const x of [{}, { 'soul:day': 0.05, 'soul:night': 0.08, 'soul:fresh': 0.3, 'soul:alone': 0.1 }]) for (const tm of ['d', 'n']) {
    const m = { ...(await one(`select public.soul_sum($1::jsonb)`, [JSON.stringify({ ...b0, tm, x })])) };
    const near = (a, b, s) => assert.ok(Math.abs(a - b) < 0.006, `${s}: ${a} ${b}`);
    near(await mult({ ...m, a: 'd' }), 1 + dayPct(m) / 100, 'day'); near(await mult({ ...m, a: 'n' }), 1, 'night hits as usual');
    near(await mult({ ...m, a: 'n', f: 4 }), 1 + freshPct(m, 4) / 100, 'rested'); near(await mult({ ...m, a: 'n', al: 1 }), 1 + alonePct(m) / 100, 'alone');
    near(await mult({ ...m, a: 'n', sd: 1 }), 1 + dayPct(m) / 100, 'both');
    const taken = async (q) => Number(await one(`select public.cm_taken($1::jsonb)`, [JSON.stringify(q)]));
    near(await taken({ ...m, a: 'n' }), 1 - nightPct(m) / 100, 'night'); near(await taken({ ...m, a: 'd' }), 1, 'day');
    near(await taken({ ...m, a: 'd', sd: 2 }), (1 - nightPct(m) / 100) / 2, 'shared');
  }
  for (const c of [{ oh: 1 }, { oh: 0 }, { oh: 5, al: 1 }, { oh: 5, cg: 3 }, { oh: 5, cg: 2 }, {}]) {
    assert.equal(soulRefuse(c, 3), await one(`select public.soul_refuse($1::jsonb, 3)`, [JSON.stringify(c)]), JSON.stringify(c));
    for (const s of ['four_hands', 'good_morning', 'lights_out']) for (const a of ['d', 'n']) for (const sd of [0, 1]) {
      const sk = (await sql(`select * from public.skills where id = $1`, [s]))[0], m = { ...c, a, sd };
      assert.equal(soulOther(m, sk), await one(`select public.soul_other($1::jsonb, s) from public.skills s where id = $2`, [JSON.stringify(m), s]), `${s} ${JSON.stringify(m)}`);
    }
  }
});

test('a Kindred: the one inside heals and rests, comes out stronger for one blow and leaves something behind', async () => {
  const p = await twinsoul('Kinder', { role: 'kindred' });
  let b = await solo(p); assert.equal(cm(b).k, 'kindred');
  await again(p, { oh: 1000 });
  b = await act(p, 'skip');
  assert.deepEqual([cm(b).n, cm(b).oh], [1, 1000 + 40 * restPct(cm(b))]);
  await again(p, { n: 4 }); b = await act(p, 'swap');
  assert.deepEqual([cm(b).n, cm(b).f, cm(b).a], [0, 4, 'n']);
  assert.ok(Math.abs(b.shield - 4000 * 0.06 * (1 + Number(b.hero.heal_pow ?? 0))) <= 1, `${b.shield}`);
  assert.equal(giftPct({ ...cm(b), a: 'd' }), 6);
  b = await act(p, 'guard'); assert.equal(cm(b).f, 4, 'it waits for a blow');
  b = await act(p, 'attack'); assert.ok(dealt(b) > 0); assert.equal(cm(b).f, undefined);
  await again(p, { a: 'n', n: 2 }); await put(p, 'mana = 100'); b = await act(p, 'swap');
  assert.equal(b.mana, 125);
  for (let i = 0; i < 7; i++) b = await act(p, 'skip');
  assert.equal(cm(b).n, 5, 'five at most');
});

test('a Riven: the one inside counts turns and blows, strikes when it comes out, and breaks out at six', async () => {
  const p = await twinsoul('River', { role: 'riven' });
  let b = await solo(p); assert.equal(cm(b).k, 'riven');
  await again(p, { n: 1 }); await put(p, 'monster_atk = 300, stunned = false');
  b = await act(p, 'skip'); assert.ok(b.hero_hp < 4000); assert.equal(cm(b).n, 3, 'one for the turn, one for the blow');
  await put(p, 'monster_atk = 0');
  const hit = {};
  for (const n of [2, 5]) { await again(p, { n }); b = await act(p, 'swap'); hit[n] = dealt(b); assert.deepEqual([cm(b).n, b.swings_left], [0, 1]); }
  assert.ok(hit[5] / hit[2] > 2.3 && hit[5] / hit[2] < 2.7, JSON.stringify(hit));
  await again(p, { n: 6, oh: 3000 }); b = await act(p, 'guard');
  assert.equal(count(b, 'l_soul_night_tears'), 1, JSON.stringify(b.log.slice(-5)));
  assert.deepEqual([cm(b).a, b.hero_hp, cm(b).oh, cm(b).n], ['n', 3000, 3800, 0], 'the one who was pushed in pays a twentieth of the health');
  const atk = Number(b.hero.atk); assert.ok(dealt(b) > hit[5] * 1.5, `${dealt(b)} ${hit[5]} ${atk}`);
  await again(p, { n: 6, oh: 3000 }); await put(p, 'hero_hp = 60'); b = await act(p, 'skip');
  assert.deepEqual([b.status, cm(b).oh], ['active', 1], 'it never kills');
  assert.equal(grudgeBlow({ k: 'riven', n: 5 }), 90); assert.equal(Math.round(100 * Number(await one(`select public.soul_blow('{"k": "riven", "n": 5, "x": {"soul:grudge": 0.2}}', true)`))), grudgeBlow({ n: 5, x: { 'soul:grudge': 0.2 } }, true));
});

test('when one falls the other stands up and fights alone; when both have fallen it is over', async () => {
  const p = await twinsoul('Faller', { role: 'kindred' });
  await solo(p);
  await again(p, { oh: 1500, n: 3 }); await put(p, `hero_hp = 5, monster_atk = 900, stunned = false`);
  let b = await act(p, 'skip');
  assert.deepEqual([b.status, b.hero_hp, cm(b).a, cm(b).al, cm(b).oh], ['active', 1660, 'n', 1, 0], JSON.stringify(b.log.slice(-4)));
  const at = b.log.findIndex((l) => l.k === 'l_soul_day_fell'); assert.ok(at > 0 && b.log[at - 1].w === 'monster', 'the line comes after the blow');
  assert.equal(b.h_state.sf, undefined);
  await put(p, `monster_atk = 0, swings_left = 1`);
  b = await act(p, 'skip'); assert.deepEqual([cm(b).n ?? 0, cm(b).oh], [0, 0], 'nobody rests any more');
  await assert.rejects(use(p, 'side_by_side'), /both of you/);
  await put(p, `hero_hp = 5, monster_atk = 900, stunned = false`);
  b = await act(p, 'skip'); assert.equal(b.status, 'lost');
  // Poison does it too.
  await sql(`delete from public.battles where character_id = $1`, [p.heroId]); await sql(`select public.set_hp($1, 100000)`, [p.heroId]);
  await solo(p); await again(p, { oh: 700 }); await put(p, `hero_hp = 5, h_state = h_state || '{"poison": {"d": 50, "t": 3}}'`);
  b = await act(p, 'skip');
  assert.deepEqual([b.status, b.hero_hp, cm(b).al, b.h_state.poison], ['active', 860, 1, undefined], JSON.stringify(b.log.slice(-4)));
});

test('a skill of the one inside brings it out; it is closed when they have changed places already', async () => {
  const p = await twinsoul('Skiller', { level: 60, role: 'kindred', spec: 'gobetween', skills: ['good_morning', 'lights_out', 'now_you', 'left_you_some', 'the_same_dream', 'ten_minutes', 'two_against_one'] });
  await solo(p);
  await again(p); let b = await use(p, 'lights_out');
  assert.deepEqual([cm(b).a, count(b, 'l_soul_night_out')], ['n', 1]); assert.ok(dealt(b) > 0);
  await again(p, { a: 'd' }); await act(p, 'swap');
  await assert.rejects(use(p, 'good_morning'), /Only the Day/);
  // Without the mana for it nobody moves.
  await again(p); await put(p, 'mana = 1'); await assert.rejects(use(p, 'lights_out')); assert.equal(cm(await fight(p)).a, 'd');
  // Now You: a shield, and they change places after it; the free change is still there.
  await again(p, { oh: 3000 }); b = await use(p, 'now_you');
  assert.deepEqual([cm(b).a, b.hero_hp, cm(b).cg], ['n', 3000, undefined]); assert.ok(b.shield > 4000 * 0.18);
  await again(p, { oh: 1000 }); b = await use(p, 'left_you_some'); assert.equal(cm(b).oh, 1000 + 4000 * (0.14 + 0.04), 'a share for the one inside, and its rest');
  await again(p, { n: 1 }); b = await use(p, 'ten_minutes'); assert.equal(cm(b).n, 4);
  const hit = {};
  for (const n of [0, 5]) { await again(p, { a: 'n', n }); await sql('select setseed(0.42)'); hit[n] = dealt(await use(p, 'the_same_dream')); }   // the same dice for both
  assert.ok(hit[5] / hit[0] > 1.35 && hit[5] / hit[0] < 1.75, JSON.stringify(hit));
  await again(p, { a: 'n' }); b = await use(p, 'two_against_one'); assert.equal(b.log.filter((l) => l.x?.startsWith('The Day joins in')).length, 1);
  await again(p, { a: 'n', al: 1, oh: 0 }); const n0 = b.log.filter((l) => l.x?.startsWith('The Day joins in')).length;
  b = await use(p, 'two_against_one'); assert.equal(b.log.filter((l) => l.x?.startsWith('The Day joins in')).length, n0, 'there is no other one');
  assert.deepEqual([soulNote({ oh: 1, n: 5 }, { chorus: 0.16 }), soulNote({ oh: 1, n: 5 }, { twin: 1 }), soulNote({ oh: 1, al: 1, n: 5 }, { twin: 1 })], [{ k: 'chorus', n: 80 }, { k: 'twin', n: 100 }, null]);
});

test('Side by Side: both are out for two turns, the damage is shared, every skill is open', async () => {
  const p = await twinsoul('Sider', { role: 'kindred', skills: ['good_morning', 'lights_out'] });
  await solo(p); await again(p);
  const t = (await fight(p)).turn;
  let b = await use(p, 'side_by_side');
  assert.deepEqual([b.turn, b.swings_left, cm(b).sd, b.skill_cds.side_by_side], [t, 1, 2, 8]);
  await assert.rejects(use(p, 'side_by_side'), /ready in/);
  b = await use(p, 'lights_out'); assert.equal(cm(b).a, 'd', 'nobody has to move'); assert.equal(b.log.filter((l) => l.x?.startsWith('The Night joins in')).length, 1);
  assert.equal(cm(b).sd, 1);
  await put(p, `swings_left = 1, monster_atk = 400, stunned = false, hero_hp = 4000, h_state = jsonb_set(h_state, '{cm,oh}', '3000')`);
  b = await act(p, 'skip');
  const lost = 4000 - b.hero_hp; assert.ok(lost > 0); assert.equal(cm(b).oh, 3000 - lost + 160, 'the other half');
  assert.equal(cm(b).sd, undefined, 'two turns');
  assert.equal(sideBlow({}), 40);
  await assert.rejects(use(p, 'say_that_again'), /not equipped/);
  const r = await twinsoul('Sayer', { role: 'riven' }); await solo(r); await again(r, { n: 1 });
  b = await use(r, 'say_that_again'); assert.deepEqual([cm(b).n, b.swings_left], [4, 1]); assert.equal(b.hero_hp, 4000 - 240);
});

test('what they take home is what the two of them have left between them', async () => {
  const p = await twinsoul('Homer', { role: 'kindred' });
  await solo(p); const mx = await one(`select max_hp from public.char_stats($1)`, [p.heroId]);
  await again(p, { oh: 100 }); await put(p, `monster_hp = 1, hero_max_hp = $2, hero_hp = 300`, [mx]);
  let b; for (let i = 0; i < 6; i++) { b = await act(p, 'attack'); if (b.status !== 'active') break; await put(p, 'monster_hp = 1, distance = 0, swings_left = 1'); }
  assert.equal(b.status, 'won');
  const hp = await one(`select public.current_hp($1)`, [p.heroId]); assert.ok(hp >= 195 && hp <= 215 + mx * 0.05, `${hp}`);
  assert.equal(await one(`select public.soul_hp(b) from public.battles b where id = $1`, [b.id]), Math.round((b.hero_hp + cm(b).oh) / 2));
});

test('Auto-Battle changes places for skills, for Rest and Grudge and to save the one who is out', async () => {
  for (const role of ['kindred', 'riven']) {
    const p = await twinsoul(`Robot_${role.slice(0, 5)}`, { role, skills: ['good_morning', 'cold_side_of_the_bed', 'four_hands', role === 'riven' ? 'red_morning' : 'the_same_dream'] });
    await solo(p, { monster_atk: 20, stunned: false });
    await put(p, `mode = 'auto'`);
    let b = await fight(p); const seen = {};
    const step = async (more = {}) => {
      const [{ r }] = await sql(`select to_jsonb(public.battle_act(b, public.battle_auto_pick(b, public.auto_style(b.character_id, b.monster_id)))) r from public.battles b where b.id = $1`, [b.id]);
      const q = { ...r, mana: 300, hero_hp: Math.max(r.hero_hp, 3000), monster_hp: BIG, distance: 0, stunned: false, ...more };
      await sql(`update public.battles b set turn = r.turn, swings_left = r.swings_left, h_state = r.h_state, m_state = r.m_state, skill_cds = r.skill_cds, mana = r.mana, hero_hp = r.hero_hp, monster_hp = r.monster_hp, log = r.log, distance = r.distance, swings_total = r.swings_total, stunned = r.stunned, shield = r.shield
        from jsonb_populate_record(null::public.battles, $2::jsonb) r where b.id = $1`, [b.id, JSON.stringify(q)]);
      return r;
    };
    for (let i = 0; i < 24; i++) { const r = await step(); for (const l of r.log.slice(-8)) seen[l.k] = 1; }
    for (const k of ['l_soul_night_out', 'l_soul_day_out', role === 'kindred' ? 'l_soul_side' : 'l_soul_provoke']) assert.ok(seen[k], `${role} ${k} ${Object.keys(seen)}`);
    // In need: the healthier one comes out.
    await put(p, `hero_hp = 600, swings_left = 1, skill_cds = '{"side_by_side": 5, "say_that_again": 5, "good_morning": 5, "cold_side_of_the_bed": 5}', h_state = jsonb_set(h_state, '{cm}', (h_state -> 'cm') - 'cg' - 'sd' - 'f' || '{"oh": 3500, "n": 0}')`);
    const a = cm(await fight(p)).a; const r = await step();
    assert.notEqual(r.h_state.cm.a, a, role);
  }
});

test('the ring: changing places, Grudge, Side by Side, falling and standing up', async () => {
  const a = await twinsoul('Ringkin', { role: 'kindred', skills: ['good_morning', 'lights_out'] });
  const c = await twinsoul('Ringriv', { role: 'riven', skills: ['good_morning', 'lights_out', 'four_hands'] });
  const [{ f }] = await sql(`select jsonb_build_array(public.pvp_fighter_live($1, 'a'), public.pvp_fighter_live($2, 'b')) f`, [a.heroId, c.heroId]);
  assert.deepEqual([f[0].cm.k, f[1].cm.k, f[0].cm.oh, f[1].cm.om], ['kindred', 'riven', f[0].hp, f[1].max]);
  const plain = { hp: BIG, max: BIG, mana: 500, atk: 2000, dodge: 0, block: 0, crit: 0, swings: 1, swings_total: 1, cds: {} };
  const m = (i, x = {}) => ({ ...f[i].cm, a: 'd', tm: '-', dd: 0.1, nn: 0.1, oh: BIG / 2, om: BIG, n: 0, ...x });
  const st = (x = {}, y = {}, cx = {}, cy = {}) => ({ f: [{ ...f[0], ...plain, cm: m(0, cx), ...x }, { ...f[1], ...plain, cm: m(1, cy), ...y }], order: [0, 1], pos: 0, round: 3, actor: 0, dist: 1 });
  const [{ id }] = await sql(`insert into public.pvp_fights (location, challenger, target, side_a, side_b, kind, stake, status, live, started_at, state, log)
    values ((select location from public.characters where id = $1), $1, $2, array[$1::uuid], array[$2::uuid], 'duel', 0, 'active', true, now(), $3::jsonb, '[]') returning id`, [a.heroId, c.heroId, JSON.stringify(st())]);
  const run = async (state, call) => (await sql(`select (x).state st, (x).log log, (x).status from (select ${call} x from public.pvp_fights p where p.id = $1) q`, [id, JSON.stringify(state)]))[0];
  const P = `jsonb_populate_record(p, jsonb_build_object('state', $2::jsonb))`;
  const go = (state, who, deed) => run(state, `public.pvp_do(${P}, ${who}, '${deed}', ${1 - who})`);
  let r = await go(st({}, {}, { n: 3 }), 0, 'swap');
  assert.deepEqual([r.st.f[0].cm.a, r.st.f[0].hp, r.st.f[0].cm.oh, r.st.f[0].cm.f, r.st.f[0].swings], ['n', BIG / 2, BIG, 3, 1]); assert.ok(r.st.f[0].shield > 0);
  assert.equal(soulRefuse(r.st.f[0].cm, 3), 'done');
  const hit = {};
  for (const n of [2, 5]) { r = await go(st({}, {}, {}, { n }), 1, 'swap'); hit[n] = BIG - r.st.f[0].hp; }
  assert.ok(hit[5] / hit[2] > 2.2 && hit[5] / hit[2] < 2.8, JSON.stringify(hit));
  r = await go(st(), 0, 'skill:lights_out'); assert.equal(r.st.f[0].cm.a, 'n'); assert.ok(r.st.f[1].hp < BIG);
  r = await go(st(), 0, 'skill:side_by_side'); assert.deepEqual([r.st.f[0].cm.sd, r.st.f[0].swings], [2, 1]);
  r = await go(r.st, 0, 'attack'); assert.match(JSON.stringify(r.log), /Night of Ringkin joins in/);
  r = await go(st(), 1, 'skill:say_that_again'); assert.deepEqual([r.st.f[1].cm.n, r.st.f[1].hp < BIG], [3, true]);
  // The one who is out falls: the other one is there at once, and the fight goes on.
  r = await go(st({}, { hp: 1 }), 0, 'attack');
  assert.deepEqual([r.st.f[1].out ?? null, r.st.f[1].hp, r.st.f[1].cm.al, r.status], [null, BIG / 2, 1, 'active'], JSON.stringify(r.log));
  r = await go(st({}, { hp: 1 }, {}, { al: 1, oh: 0 }), 0, 'attack'); assert.equal(r.st.f[1].out, 'ko');
  assert.equal(Number(await one(`select public.ring_left($1::jsonb)`, [JSON.stringify(st().f[0])])), 0.75);
  await sql(`delete from public.pvp_fights where id = $1`, [id]);
});
