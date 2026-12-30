// v0.35.2: the Oathsworn. Oaths and what breaks them, Weight, Shame, breaking on purpose, forbidden moves, the oath book, and the same in the ring.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';
import { needsWeight, oathCalm, oathDamage, oathNote, oathPain, oathRefuse, oathStars, oathWould, oathsReady, weightPct } from '../../src/lib/oath.ts';
import * as O from '../../scripts/newclass/oathsworn.mjs';

useDb();

const BIG = 1000000;
const one = async (q, v = []) => Object.values((await sql(q, v))[0])[0];
async function oathsworn(name, { level = 30, role = null, spec = null, skills = [], oaths = [], perks = [], cls = 'oathsworn' } = {}) {
  const p = await Player.create(name);
  await sql(`update public.characters set class = $5, role = $2, subclass = $3, level = $4, oaths = $6, str = 20, resolve = 80, vit = 60, gold = 100000 where id = $1`, [p.heroId, role, spec, level, cls, oaths]);
  for (const s of skills) await sql(`insert into public.character_skills (character_id, skill_id, equipped) values ($1, $2, true)`, [p.heroId, s]);
  for (const s of perks) await sql(`insert into public.character_perks (character_id, perk_id, rank) values ($1, $2, 1)`, [p.heroId, s]);
  return p;
}
/** A foe right in front of you that does not die, does nothing on its own and hits for a known sum. */
async function solo(p, over = {}) {
  await p.moveTo('mossy_hollow');
  await p.call('start_fight', { p_monster: 'bramble_wolf' });
  const o = { monster_hp: BIG, monster_max_hp: BIG, monster_atk: 0, distance: 0, m_reach: 1, swings_left: 1, swings_total: 1, monster_heavy: null, mana: 300, max_mana: 500, hero_hp: 4000, hero_max_hp: 4000, shield: 0,
    m_state: '{}', m_weak_turns: 0, m_res: '{}', pets: '[]', stunned: true, skill_cds: '{}', ...over };
  const k = Object.keys(o);
  await sql(`update public.battles set ${k.map((x, i) => `${x} = $${i + 2}`).join(', ')}, hero = hero || '{"dodge": 0, "block": 0, "thorns": 0, "regen": 0, "crit": 0, "double": 0}' where character_id = $1 and status = 'active'`, [p.heroId, ...k.map((x) => o[x])]);
  await put(p, `h_state = h_state - 'an'`);   // an answer would strike on its own
  return fight(p);
}
const fight = async (p) => (await sql(`select * from public.battles where character_id = $1 order by started_at desc, id desc limit 1`, [p.heroId]))[0];
const put = (p, q, v = []) => sql(`update public.battles set ${q} where character_id = $1 and status = 'active'`, [p.heroId, ...v]);
/** The same turn again: a fresh swing, no cooldowns; cm: keys of the mechanic to set. */
const again = (p, cm = {}, more = '') => put(p, `swings_left = 1, swings_total = 1, distance = 0, skill_cds = '{}', mana = 300, hero_hp = 4000, shield = 0, monster_hp = ${BIG}, m_state = '{}', m_weak_turns = 0, stunned = true${more},
  h_state = jsonb_set(h_state, '{cm}', (h_state -> 'cm') || $2)`, [JSON.stringify(cm)]);
const act = (p, a) => p.call('fight_action', { p_action: a });
const use = (p, id) => act(p, `skill:${id}`);
const count = (b, k) => b.log.filter((l) => l.k === k).length;
const cm = (b) => b.h_state.cm;
const dealt = (b) => BIG - b.monster_hp;

test('the class is complete: skills, two kit skills, nineteen oaths, two trees, a trainer in every city that has trainers', async () => {
  const n = Object.fromEntries((await sql(`select scope, count(*)::int n from public.skills k where class = 'oathsworn' or subclass in (select id from public.subclasses where class = 'oathsworn') group by 1`)).map((r) => [r.scope, r.n]));
  assert.deepEqual(n, { class: 10, role: 8, subclass: 40, kit: 2 });
  assert.equal(await one(`select count(*)::int from public.oaths`), O.OATHS.length);
  assert.equal(await one(`select count(*)::int from public.perks where class = 'branch' and req_role in ('vowkeeper', 'forsworn')`), 2 * 142);
  assert.equal(await one(`select count(*)::int from public.city_spots a where a.npc = 'bard' and not exists (select 1 from public.city_spots b where b.city = a.city and b.npc = 'oathsworn')`), 0);
  assert.deepEqual(await sql(`select name from public.skills group by name having count(*) > 1 and bool_or(class = 'oathsworn')`), []);
  // Each specialization has one great oath behind its keystone, and the keystone carries its name.
  assert.deepEqual(await sql(`select o.id from public.oaths o left join public.perks p on p.id = o.perk where o.subclass is not null and (p.id is null or p.name <> o.name or o.seals <> 4)`), []);
  assert.equal(await one(`select count(distinct subclass)::int from public.oaths where subclass is not null`), 10);
  // At every level there is something to swear, and three to choose from at level 5.
  assert.equal(await one(`select count(*)::int from public.oaths where min_level = 1`), 2);
  assert.equal(await one(`select count(*)::int from public.oaths where min_level <= 5 and perk is null`), 3);
});

test('the first oath is sworn as the fight begins, Weight grows with every kept turn and adds damage', async () => {
  const p = await oathsworn('Grower', { level: 5, oaths: ['dry_lips', 'open_hands'] });
  let b = await solo(p);
  assert.deepEqual([cm(b).k, cm(b).o, cm(b).os, cm(b).n], ['vow', ['dry_lips'], 1, 0], 'before any subclass');
  assert.deepEqual(cm(b).kn.map((k) => k.i), ['dry_lips', 'open_hands', 'not_one_step'], 'the list is filled up');
  assert.equal(count(b, 'l_oath_sworn'), 1);
  b = await act(p, 'skip');
  assert.equal(cm(b).n, 1);
  for (const n of [0, 5, 10]) {
    await again(p, { n }); b = await act(p, 'attack'); assert.ok(dealt(b) > 0); assert.equal(cm(b).n, Math.min(10, n + 1));
    assert.equal(Number((await one(`select public.cm_hit($1::jsonb, '{}')`, [JSON.stringify({ ...cm(b), n })])).m), 1 + 0.03 * n);
  }
  // What the card says is what the server does.
  assert.equal(Math.round(100 * cm(b).ow), weightPct(1));
  assert.equal(oathDamage(cm(b)), 30);
  assert.deepEqual(await one(`select public.cm_label($1::jsonb)`, [JSON.stringify(cm(b))]), { name: 'Weight', n: 10, max: 10 });
  assert.equal(Number(await one(`select public.cm_taken($1::jsonb)`, [JSON.stringify(cm(b))])), 1 - oathCalm(cm(b)) / 100);
});

test('every oath is broken by what it forbids, and by nothing else', async () => {
  const deeds = ['attack', 'guard', 'retreat', 'skip', 'advance', 'bandage', 'use:dewdrop', 'skill:a', 'skill:heal', 'skill:shield', 'skill:guard', 'skill:break'];
  const skill = { 'skill:a': {}, 'skill:heal': { heal_pct: 0.1 }, 'skill:shield': { shield_pct: 0.1 }, 'skill:guard': { guard: true }, 'skill:break': { fx: { breaks: 0.4 } } };
  let broken = 0;
  for (const [id, , , , , , , breaks] of O.OATHS) for (const a0 of [undefined, 'attack', 'skill:a']) for (const sw of [0, 1]) {
    const m = { k: 'vow', n: 4, o: [id], ob: breaks, ...(a0 ? { a0 } : {}), sw };
    for (const d of deeds) {
      const s = { fx: {}, guard: false, heal_pct: 0, shield_pct: 0, ...(skill[d] ?? {}) };
      const db = await one(`select public.oath_would($1::jsonb, $2, jsonb_populate_record(null::public.skills, $3::jsonb), $4)`, [JSON.stringify(m), d, JSON.stringify(s), false]);
      assert.equal(oathWould(m, d, s), db, `${id} ${d} after ${a0} (${sw})`);
      if (db) broken += 1;
      if (sw) assert.equal(db, null, 'By My Word');
    }
  }
  assert.ok(broken > 60, `${broken}`);
});

test('a broken oath: the Weight comes down, Shame for three turns, then another one', async () => {
  const p = await oathsworn('Breaker', { level: 10, oaths: ['open_hands', 'not_one_step', 'dry_lips'] });
  let b = await solo(p);
  await again(p, { n: 8 });
  assert.equal(oathPain({ ...cm(b), n: 8 }), 20);
  b = await act(p, 'guard');
  assert.equal(count(b, 'l_oath_broken'), 1);
  assert.equal(b.hero_hp, 4000 - 800, 'a fortieth of the health for each Weight');
  assert.deepEqual([cm(b).n, cm(b).o, cm(b).sh, cm(b).br], [0, undefined, 2, ['open_hands']]);
  await assert.rejects(act(p, 'swear:not_one_step'), /believes you/);
  assert.equal(Number((await one(`select public.cm_hit($1::jsonb, '{}')`, [JSON.stringify(cm(b))])).m), 0.8);
  await again(p, { sh: 0 });
  // The one that was broken has to wait until the others are used up.
  await assert.rejects(act(p, 'swear:open_hands'), /broke this oath/);
  await assert.rejects(act(p, 'swear:the_verdict'), /did not bring/);
  const t = (await fight(p)).turn;
  b = await act(p, 'swear:not_one_step');
  assert.deepEqual([b.turn, cm(b).o, b.swings_left > 0], [t, ['not_one_step'], true], 'it takes no turn');
  await assert.rejects(act(p, 'swear:dry_lips'), /under an oath/);
  await assert.rejects(act(p, 'swear:not_one_step'), /under this oath/);
  // It never kills.
  await again(p, { n: 10 }); await put(p, `hero_hp = 50`);
  b = await act(p, 'retreat');
  assert.deepEqual([b.status, b.hero_hp >= 1], ['active', true]);
  // Why it cannot be sworn: the same on the card as on the server.
  const kn = cm(b).kn;
  for (const m of [{ kn }, { kn, o: ['dry_lips'] }, { kn, sh: 1 }, { kn, br: ['dry_lips'] }, { kn, br: kn.map((k) => k.i) }, { kn, o: ['dry_lips'], x: { 'oath:two': 1 } }])
    for (const id of ['dry_lips', 'open_hands', 'silence'])
      assert.equal(oathRefuse(m, id), await one(`select public.oath_refuse($1::jsonb, $2)`, [JSON.stringify(m), id]), `${id} ${JSON.stringify(m)}`);
});

test('oaths with a clock, with a limit of health, and the same thing twice', async () => {
  const p = await oathsworn('Clock', { level: 30, oaths: ['before_the_candle', 'head_high', 'never_twice'] });
  await solo(p);
  await again(p, { n: 7, ot: 6 });
  let b = await act(p, 'skip');
  assert.deepEqual([cm(b).ot, cm(b).o], [7, ['before_the_candle']]);
  await again(p);
  b = await act(p, 'skip');
  assert.equal(count(b, 'l_oath_broken'), 1, 'eight turns are over');
  assert.equal(cm(b).sh, 3);
  await again(p, { sh: 0 }); b = await act(p, 'swear:head_high');
  await again(p, { n: 4 }); await put(p, `hero_hp = 2100, stunned = false, monster_atk = 900`);
  b = await act(p, 'attack');
  assert.equal(count(b, 'l_oath_broken'), 2, `the blow took more than half: ${b.hero_hp}`);
  await again(p, { sh: 0 }, `, monster_atk = 0`); await act(p, 'swear:never_twice');
  await again(p, { n: 4, a0: 'skip' });
  b = await act(p, 'attack'); assert.deepEqual(cm(b).o, ['never_twice']);
  await again(p);
  b = await act(p, 'attack'); assert.equal(count(b, 'l_oath_broken'), 3);
});

test('a Vowkeeper: By My Word costs no turn, doubles the Weight and lets nothing break the oath', async () => {
  const p = await oathsworn('Keeper', { role: 'vowkeeper', oaths: ['open_hands', 'not_one_step', 'dry_lips'] });
  await solo(p);
  await again(p, { n: 4 });
  await assert.rejects(use(p, 'my_word'), /5 Weight/);
  await again(p, { n: 6 });
  const t = (await fight(p)).turn;
  let b = await use(p, 'my_word');
  assert.deepEqual([b.turn, cm(b).sw, cm(b).n, b.skill_cds.my_word], [t, 2, 6, 7]);
  assert.equal(oathDamage(cm(b)), 36);
  b = await act(p, 'guard');
  assert.deepEqual([count(b, 'l_oath_broken'), cm(b).sw, cm(b).n], [0, 1, 7]);
  await assert.rejects(use(p, 'my_word'), /ready in/);
  b = await act(p, 'skip');
  assert.equal(cm(b).sw, 0);
  b = await act(p, 'guard');
  assert.equal(count(b, 'l_oath_broken'), 1);
  await assert.rejects(use(p, 'break_it'), /not equipped/);
});

test('a Forsworn: breaking on purpose throws the Weight, hurts nobody else and leaves no Shame', async () => {
  const p = await oathsworn('Liar', { role: 'forsworn', skills: ['technically', 'nobody_is_perfect', 'fingers_crossed'], oaths: ['open_hands', 'not_one_step', 'dry_lips'] });
  let b = await solo(p);
  assert.equal(cm(b).k, 'breaker');
  await again(p, { n: 2 });
  await assert.rejects(use(p, 'break_it'), /3 Weight/);
  const hit = {};
  for (const n of [3, 10]) {
    await again(p, { n, br: [] }); await put(p, `h_state = jsonb_set(h_state, '{cm}', public.oath_put((h_state -> 'cm') - 'o' - 'br', 'open_hands', 0))`); await again(p, { n });
    b = await use(p, 'break_it'); hit[n] = dealt(b);
    assert.deepEqual([cm(b).o, cm(b).sh ?? 0, cm(b).n, b.hero_hp >= 3990], [undefined, 0, 0, true], JSON.stringify(b.log.slice(-3)));
  }
  assert.ok(hit[10] > hit[3] * 2.1, JSON.stringify(hit));
  // The next oath at once.
  b = await act(p, 'swear:not_one_step'); assert.deepEqual(cm(b).o, ['not_one_step']);
  await again(p, { n: 6 });
  b = await use(p, 'technically'); assert.ok(dealt(b) > 0 && !cm(b).o);
  // By accident: half of it falls on the foe, half of the pain is yours.
  await again(p, { sh: 0 }); await act(p, 'swear:dry_lips'); await again(p, { n: 8 });
  await put(p, `h_state = jsonb_set(h_state, '{cm}', public.oath_put((h_state -> 'cm') - 'o' - 'br', 'open_hands', 0))`);
  b = await act(p, 'guard');
  assert.equal(b.hero_hp, 4000 - 400); assert.ok(dealt(b) > 0); assert.equal(cm(b).sh, 0);
  // Fingers Crossed swears the next one with 2 Weight, Nobody Is Perfect gives the broken ones back.
  await again(p); b = await use(p, 'fingers_crossed'); assert.deepEqual([cm(b).o?.length, cm(b).n], [1, 3]);
  await again(p, { n: 1 }); b = await use(p, 'nobody_is_perfect'); assert.equal(cm(b).br, undefined);
});

test('heavy skills, forbidden moves', async () => {
  const p = await oathsworn('Orator', { level: 40, role: 'vowkeeper', skills: ['heavy_words', 'look_me_in_the_eye', 'first_word'], oaths: ['not_one_step'] });
  await solo(p);
  const hit = {};
  for (const n of [0, 10]) { await again(p, { n }); hit[n] = dealt(await use(p, 'heavy_words')); }
  assert.ok(hit[10] / hit[0] > 2.2, JSON.stringify(hit));
  await again(p, { n: 2 });
  let b = await use(p, 'first_word'); assert.equal(cm(b).n, 4, 'one for the skill, one for the turn');
  await again(p, { n: 0 });
  b = await use(p, 'look_me_in_the_eye');
  assert.ok(b.m_state.fb.d > 0, JSON.stringify(b.m_state));
  const fb = b.m_state.fb;
  await again(p); await put(p, `stunned = false, m_state = $2`, [JSON.stringify({ fb: { ...fb, u: 999 }, next: 'heavy' })]);
  await put(p, `monster_heavy = turn`);
  b = await act(p, 'skip');
  assert.equal(b.log.filter((l) => l.x?.startsWith('It was told not to')).length, 1, JSON.stringify(b.log.slice(-6)));
});

test('three oaths are readied outside of a fight, great ones only with their keystone', async () => {
  const p = await oathsworn('Chooser', { level: 40, role: 'vowkeeper', spec: 'judge' });
  await assert.rejects(p.call('set_oaths', { p_oaths: ['the_verdict'] }), /do not know this oath/);
  await assert.rejects(p.call('set_oaths', { p_oaths: ['dry_lips', 'dry_lips'] }), /Three oaths/);
  await assert.rejects(p.call('set_oaths', { p_oaths: ['dry_lips', 'open_hands', 'not_one_step', 'head_high'] }), /Three oaths/);
  await p.call('set_oaths', { p_oaths: ['head_high', 'dry_lips'] });
  assert.deepEqual((await one(`select public.oaths_ready($1)`, [p.heroId])).map((k) => k.i).slice(0, 2), ['head_high', 'dry_lips']);
  await sql(`insert into public.character_perks (character_id, perk_id, rank) values ($1, 'judge_cap', 1)`, [p.heroId]);
  assert.equal((await one(`select public.oaths_ready($1)`, [p.heroId]))[2].i, 'the_verdict', 'a great oath fills the free place');
  await sql(`insert into public.character_perks (character_id, perk_id, rank) values ($1, 'b_vowkeeper_curse', 1)`, [p.heroId]);
  assert.equal(Number((await one(`select public.tune_map($1)`, [p.heroId]))['oath:pow']), 0.25, 'the oath book knows what the tree adds to a Weight');
  await p.call('set_oaths', { p_oaths: ['the_verdict'] });
  // Another class swears nothing.
  const w = await oathsworn('Outsider', { cls: 'warden' });
  await assert.rejects(w.call('set_oaths', { p_oaths: ['dry_lips'] }), /do not know this oath/);
  await solo(w); await assert.rejects(act(w, 'swear:dry_lips'), /Unknown action/);
  await solo(p); await assert.rejects(p.call('set_oaths', { p_oaths: ['dry_lips'] }), /Finish your fight/);
});

test('the oath book in the client puts the oaths in the same order as the server, and knows what a skill asks for', async () => {
  const all = (await sql(`select * from public.oaths order by class, sort`));
  for (const [i, [level, chosen, perks]] of [[3, [], []], [12, [], []], [30, [], []], [30, ['head_high'], []], [70, ['the_verdict', 'open_hands'], ['the_verdict']], [70, ['the_verdict'], []], [70, [], ['no_quarter']]].entries()) {
    const ks = perks.map((x) => all.find((o) => o.id === x).perk);
    const p = await oathsworn(`Bookish ${'abcdefgh'[i]}`.replace(' ', ''), { level, oaths: chosen, perks: ks });
    const kn = (await one(`select public.oaths_ready($1)`, [p.heroId])).map((k) => k.i);
    assert.deepEqual(oathsReady(all, level, Object.fromEntries(ks.map((k) => [k, 1])), chosen).map((o) => o.id), kn, `level ${level}, ${chosen}`);
  }
  // The buttons ask for the same Weight as the server, and say the damage it does.
  const kit = Object.fromEntries((await sql(`select id, fx, name from public.skills where id in ('my_word', 'break_it', 'heavy_words')`)).map((s) => [s.id, s]));
  for (const [id, n] of [['my_word', 4], ['my_word', 5], ['break_it', 2], ['break_it', 3]]) {
    const m = { kn: [], k: 'vow', o: ['x'], ob: { back: 1 }, os: 2, n };
    const no = await one(`select public.cm_refuse($1::jsonb, s, 1, 10, 10) from public.skills s where id = $2`, [JSON.stringify(m), id]);
    assert.equal(needsWeight(m, kit[id]) > 0, no !== null, `${id} at ${n}: ${no}`);
    if (id === 'break_it') assert.equal(oathNote(m, kit[id].fx).n, Math.round(100 * Number(await one(`select public.oath_blow($1::jsonb, 0.35)`, [JSON.stringify(m)]))));
  }
  assert.deepEqual(oathNote({ kn: [], o: ['x'], n: 5 }, kit.heavy_words.fx), { k: 'heavy', n: 70 });
});

test('the oath book: a win with an oath counts, and stars make it stronger', async () => {
  const p = await oathsworn('Bookish', { oaths: ['not_one_step'] });
  await sql(`update public.characters set oath_book = '{"not_one_step": {"k": 9}}' where id = $1`, [p.heroId]);
  await solo(p, { monster_hp: 1 });
  await act(p, 'attack');
  let b = await fight(p); for (let i = 0; i < 5 && b.status === 'active'; i++) { await put(p, 'monster_hp = 1, distance = 0, swings_left = 1'); await act(p, 'attack'); b = await fight(p); }
  assert.equal(b.status, 'won');
  const book = await one(`select oath_book from public.characters where id = $1`, [p.heroId]);
  assert.deepEqual(book, { not_one_step: { k: 10 } });
  assert.equal(oathStars(book, 'not_one_step'), 1);
  assert.equal(await one(`select public.oath_stars($1::jsonb, 'not_one_step')`, [JSON.stringify(book)]), 1);
  assert.equal(await one(`select count(*)::int from public.adventure_log where character_id = $1 and body like 'Your oath %'`, [p.heroId]), 1);
  b = await solo(p); assert.equal(cm(b).kn[0].r, 1); assert.ok(cm(b).ow > 0.03);
});

test('Auto-Battle keeps its oath, swears the next one, and a Forsworn breaks it for the blow', async () => {
  for (const role of ['vowkeeper', 'forsworn']) {
    const p = await oathsworn(`Robot_${role.slice(0, 5)}`, { role, skills: ['first_word', 'heavy_words', 'your_bit_of_ground', ...(role === 'forsworn' ? ['technically'] : ['held_to_it'])], oaths: ['open_hands', 'dry_lips', 'not_one_step'] });
    await solo(p, { monster_atk: 20, stunned: false });
    await put(p, `mode = 'auto'`);
    let b = await fight(p); const seen = new Set();
    for (let i = 0; i < 24; i++) {
      const [{ r }] = await sql(`select to_jsonb(public.battle_act(b, public.battle_auto_pick(b, public.auto_style(b.character_id, b.monster_id)))) r from public.battles b where b.id = $1`, [b.id]);
      await sql(`update public.battles b set turn = r.turn, swings_left = r.swings_left, h_state = r.h_state, m_state = r.m_state, skill_cds = r.skill_cds, mana = 300, hero_hp = 4000, monster_hp = ${BIG}, log = r.log, distance = 0, swings_total = r.swings_total, stunned = false
        from jsonb_populate_record(null::public.battles, $2::jsonb) r where b.id = $1`, [b.id, JSON.stringify(r)]);
      seen.add(r.h_state.cm.o?.[0]);
    }
    b = await fight(p);
    assert.equal(count(b, 'l_oath_broken'), 0, JSON.stringify(b.log.filter((l) => l.k === 'l_oath_broken')));
    if (role === 'vowkeeper') { assert.ok(count(b, 'l_oath_word') >= 1); assert.equal(count(b, 'l_oath_sworn'), 1); }
    else assert.ok(count(b, 'l_oath_sworn') >= 3, 'one after another');
  }
});

test('the ring: the oath is sworn on the way in, broken, thrown, and a rival pays for forbidden skills', async () => {
  const a = await oathsworn('Ringer', { role: 'vowkeeper', skills: ['look_me_in_the_eye', 'your_bit_of_ground', 'heavy_words'], oaths: ['open_hands', 'not_one_step', 'dry_lips'] });
  const c = await oathsworn('Cheat', { role: 'forsworn', skills: ['heavy_words'], oaths: ['open_hands', 'not_one_step', 'dry_lips'] });
  const [{ f }] = await sql(`select jsonb_build_array(public.pvp_fighter_live($1, 'a'), public.pvp_fighter_live($2, 'b')) f`, [a.heroId, c.heroId]);
  assert.deepEqual([f[0].cm.o, f[1].cm.k], [['open_hands'], 'breaker']);
  const plain = { hp: BIG, max: BIG, mana: 500, dodge: 0, block: 0, crit: 0, swings: 1, swings_total: 1, cds: {} };
  const st = (x = {}, y = {}) => ({ f: [{ ...f[0], ...plain, ...x }, { ...f[1], ...plain, ...y }], order: [0, 1], pos: 0, round: 3, actor: 0, dist: 1 });
  const [{ id }] = await sql(`insert into public.pvp_fights (location, challenger, target, side_a, side_b, kind, stake, status, live, started_at, state, log)
    values ((select location from public.characters where id = $1), $1, $2, array[$1::uuid], array[$2::uuid], 'duel', 0, 'active', true, now(), $3::jsonb, '[]') returning id`, [a.heroId, c.heroId, JSON.stringify(st())]);
  const go = async (state, who, deed) => (await sql(`select (x).state st, (x).log log from (select public.pvp_do(jsonb_populate_record(p, jsonb_build_object('state', $2::jsonb)), $3, $4, $5) x from public.pvp_fights p where p.id = $1) q`, [id, JSON.stringify(state), who, deed, 1 - who]))[0];
  const w = (i, n) => ({ cm: { ...f[i].cm, n } });
  let r = await go(st(w(0, 8)), 0, 'guard');
  assert.deepEqual([r.st.f[0].cm.sh, r.st.f[0].hp], [3, BIG * 0.8], JSON.stringify(r.log));
  r = await go(r.st, 0, 'skip'); assert.equal(oathRefuse(r.st.f[0].cm, 'dry_lips'), 'shame');
  r = await go(st(w(0, 6)), 0, 'skill:my_word'); assert.deepEqual([r.st.f[0].cm.sw, r.st.f[0].swings], [2, 1]);
  const hit = {};
  for (const n of [3, 10]) { r = await go(st({}, w(1, n)), 1, 'skill:break_it'); hit[n] = BIG - r.st.f[0].hp; assert.ok(!r.st.f[1].cm.o && !r.st.f[1].cm.sh); }
  assert.ok(hit[10] > hit[3] * 2, JSON.stringify(hit));
  r = await go(r.st, 1, 'swear:not_one_step'); assert.deepEqual(r.st.f[1].cm.o, ['not_one_step']);
  r = await go(st(), 0, 'skill:look_me_in_the_eye'); assert.equal(r.st.f[1].fbn.by, 0);
  const hp = r.st.f[1].hp;
  r.st.f[1].swings = 1; r = await go(r.st, 1, 'skill:heavy_words');
  assert.ok(r.st.f[1].hp < hp, 'it was told not to'); assert.match(JSON.stringify(r.log), /told not to/);
  await sql(`delete from public.pvp_fights where id = $1`, [id]);
});
