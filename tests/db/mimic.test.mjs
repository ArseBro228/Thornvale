// v0.35.0: the Mimic. Echoes of the moves it lived through, clashes, Hunger and Likeness, hides, and the same in the ring.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';
import { echoDungeon, echoGreatSlots, echoSlots, foeMove, fullLikeness, hideSlots, wouldClash } from '../../src/lib/echoes.ts';
import * as M from '../../scripts/newclass/mimic.mjs';

useDb();

const BIG = 1000000;
const one = async (q, v = []) => Object.values((await sql(q, v))[0])[0];
async function mimic(name, { level = 30, role = null, spec = null, echoes = [], hides = {} } = {}) {
  const p = await Player.create(name);
  await sql(`update public.characters set class = 'mimic', role = $2, subclass = $3, level = $4, str = 20, agi = 80, vit = 60, gold = 100000 where id = $1`, [p.heroId, role, spec, level]);
  for (const e of echoes) await sql(`insert into public.character_skills (character_id, skill_id, equipped) values ($1, $2, true)`, [p.heroId, e]);
  for (const [t, w] of Object.entries(hides)) await sql(`insert into public.character_hides (character_id, trait, worn) values ($1, $2, $3)`, [p.heroId, t, w]);
  return p;
}
/** A foe right in front of you that does not die, does nothing on its own and hits for a known sum. */
async function solo(p, over = {}) {
  await p.moveTo('mossy_hollow');
  await p.call('start_fight', { p_monster: 'bramble_wolf' });
  const o = { monster_hp: BIG, monster_max_hp: BIG, monster_atk: 60, distance: 0, m_reach: 1, swings_left: 1, swings_total: 1, monster_heavy: null, mana: 300, max_mana: 500, hero_hp: 4000, hero_max_hp: 4000, shield: 0,
    m_state: '{}', m_weak_turns: 0, m_res: '{}', pets: '[]', stunned: false, skill_cds: '{}', ...over };
  const k = Object.keys(o);
  await sql(`update public.battles set ${k.map((x, i) => `${x} = $${i + 2}`).join(', ')}, hero = hero || '{"dodge": 0, "block": 0, "thorns": 0, "regen": 0, "crit": 0, "dbl": 0}' where character_id = $1 and status = 'active'`, [p.heroId, ...k.map((x) => o[x])]);
}
const put = (p, q, v = []) => sql(`update public.battles set ${q} where character_id = $1 and status = 'active'`, [p.heroId, ...v]);
const use = (p, id) => p.call('fight_action', { p_action: `skill:${id}` });
const count = (b, k) => b.log.filter((l) => l.k === k).length;
const cm = (n, k) => JSON.stringify({ cm: { k, c: 'mimic', n } });

test('the class is complete: skills, Echoes, two trees, hides, a trainer in every city that has trainers', async () => {
  const n = Object.fromEntries((await sql(`select scope, count(*)::int n from public.skills k where class = 'mimic' or subclass in (select id from public.subclasses where class = 'mimic') group by 1`)).map((r) => [r.scope, r.n]));
  assert.deepEqual(n, { class: 10, role: 8, subclass: 40, echo: 80 });
  assert.equal(await one(`select count(*)::int from public.subclasses where class = 'mimic'`), 10);
  assert.equal(await one(`select count(*)::int from public.perks where class = 'branch' and req_role in ('ravener', 'doppelganger')`), 192);
  assert.equal(await one(`select count(*)::int from public.city_spots a where a.npc = 'bard' and not exists (select 1 from public.city_spots b where b.city = a.city and b.npc = 'mimic')`), 0);
  // Every special move has an Echo, every last guardian a great one, every trait a hide.
  assert.deepEqual(await sql(`select id from public.monster_moves m where id <> 'unleash' and not exists (select 1 from public.skills s where s.id = 'ec_' || m.id)`), []);
  assert.deepEqual(await sql(`select id from public.monsters m where id like 'dg\\_%\\_g' and level = (select max(level) from public.monsters x where x.zone_id = m.zone_id) and not exists (select 1 from public.skills s where s.fx ->> 'of' = m.id)
    and exists (select 1 from public.dungeons d where m.id = 'dg_' || d.id || '_' || d.floors || '_g')`), []);
  assert.deepEqual(await sql(`select s.id from public.skills s where s.fx ? 'of' and not exists (select 1 from public.monsters m where m.id = s.fx ->> 'of')`), []);
  assert.deepEqual(await sql(`select id from public.monster_traits t where not exists (select 1 from public.hides h where h.trait = t.id)`), []);
  for (const g of await sql(`select fx from public.skills where fx ? 'of'`)) assert.ok(await one(`select count(*)::int from public.dungeons where id = $1`, [echoDungeon(g)]), JSON.stringify(g));
  // No name twice among skills.
  assert.deepEqual(await sql(`select name from public.skills group by name having count(*) > 1 and bool_or(class = 'mimic')`), []);
  assert.equal(M.SPECS.length, 10);
});

test('slots: the client knows the same numbers', async () => {
  for (let l = 1; l <= 70; l++) assert.deepEqual([echoSlots(l), echoGreatSlots(l), hideSlots(l)], Object.values((await sql(`select public.echo_slots($1), public.echo_great_slots($1), public.hide_slots($1)`, [l]))[0]), `level ${l}`);
});

test('an Echo is learned by living through the move and winning, and worn at once while there is room', async () => {
  const p = await mimic('Learner', { level: 6 });
  await solo(p, { m_state: '{"next": "bleed"}' });
  let b = await p.call('fight_action', { p_action: 'skip' });
  assert.deepEqual(b.m_state.sn, ['bleed']);
  assert.equal(b.m_state.lm, 'bleed');
  assert.equal((await p.call('get_my_state')).my_skills.ec_bleed, undefined, 'not before the win');
  await put(p, `monster_hp = 1`);
  b = await p.call('fight_action', { p_action: 'attack' });
  assert.equal(b.status, 'won', JSON.stringify(b.log.slice(-3)));
  let me = await p.call('get_my_state');
  assert.equal(me.my_skills.ec_bleed, true);
  // The third one finds both slots of level 6 taken.
  await sql(`select public.echo_learn($1, array['flurry', 'mend', 'bleed'], '{shell}', null)`, [p.heroId]);
  me = await p.call('get_my_state');
  assert.deepEqual([me.my_skills.ec_flurry, me.my_skills.ec_mend], [true, false].sort(() => (me.my_skills.ec_flurry ? 0 : 1)));
  assert.deepEqual(me.hides, { shell: false }, 'a hide waits until you are a Ravener');
  const rest = me.my_skills.ec_flurry ? 'ec_mend' : 'ec_flurry', worn = rest === 'ec_mend' ? 'ec_flurry' : 'ec_mend';
  await assert.rejects(p.call('equip_skill', { p_skill: rest, p_equip: true }), /You already wear 2 Echoes/);
  await p.call('equip_skill', { p_skill: worn, p_equip: false });
  await p.call('equip_skill', { p_skill: rest, p_equip: true });
  await assert.rejects(p.call('learn_skill', { p_skill: 'ec_hex' }), /Nobody teaches an Echo/);
  // They take no room from other skills.
  assert.equal(await one(`select count(*)::int from public.battle_skills((select b from public.battles b where character_id = $1 order by id desc limit 1)) s where s.scope = 'echo'`, [p.heroId]), 2);
});

test('another class learns nothing, and a stunned foe teaches nothing', async () => {
  const w = await Player.create('Onlooker');
  await sql(`update public.characters set class = 'warden', level = 20 where id = $1`, [w.heroId]);
  assert.equal(await one(`select public.echo_learn($1, array['bleed'], '{shell}', null)`, [w.heroId]), 0);
  const p = await mimic('Sleeper');
  await solo(p, { m_state: '{"next": "bleed"}', stunned: true });
  const b = await p.call('fight_action', { p_action: 'skip' });
  assert.equal(b.m_state.sn, undefined);
});

test('great Echoes: from the last guardian of a dungeon, one at a time', async () => {
  const p = await mimic('Delver', { level: 20 });
  await sql(`select public.echo_learn($1, '{}', '{}', 'dg_gnawed_deep_3_g')`, [p.heroId]);
  await sql(`select public.echo_learn($1, '{}', '{}', 'dg_rootmaw_warren_4_g')`, [p.heroId]);
  const me = await p.call('get_my_state');
  assert.deepEqual([me.my_skills.ec_g_gnawed_deep, me.my_skills.ec_g_rootmaw_warren], [true, false]);
  await assert.rejects(p.call('equip_skill', { p_skill: 'ec_g_rootmaw_warren', p_equip: true }), /one great Echo at a time/);
});

test('a clash: the Echo of the same move hits harder, takes the move and the strike away and cracks Poise twice', async () => {
  const p = await mimic('Clasher', { echoes: ['ec_bleed', 'ec_flurry'] });
  await solo(p, { m_state: '{"next": "bleed"}' });
  const before = (await sql(`select * from public.battles where character_id = $1 and status = 'active'`, [p.heroId]))[0];
  const sk = (await sql(`select * from public.skills where id in ('ec_bleed', 'ec_flurry') order by id`));
  assert.equal(foeMove(before, before.m_state), 'bleed');
  assert.deepEqual(sk.map((s) => wouldClash(s, 'bleed', false, null)), [true, false]);
  let b = await use(p, 'ec_bleed');
  assert.equal(count(b, 'l_clash'), 1, JSON.stringify(b.log));
  assert.equal(count(b, 'l_clash_lost'), 1);
  assert.equal(b.hero_hp, 4000, 'it never struck');
  assert.ok(b.m_state.po.n <= b.m_state.po.m - 2, JSON.stringify(b.m_state.po));
  assert.deepEqual(b.m_state.sn, ['bleed'], 'a met move counts as seen');
  const hit = BIG - b.monster_hp;
  // The same Echo against a plain attack is only itself.
  await put(p, `monster_hp = ${BIG}, m_state = '{}', dot_turns = 0, skill_cds = '{}', swings_left = 1, monster_atk = 60`);
  b = await use(p, 'ec_bleed');
  assert.equal(count(b, 'l_clash'), 1);
  assert.ok(b.hero_hp < 4000, 'this time it strikes');
  assert.ok(hit > (BIG - b.monster_hp) * 1.15, `${hit} against ${BIG - b.monster_hp}`);
  // A blow of the old crushing kind is a move too.
  await put(p, `monster_heavy = turn, m_state = '{}'`);
  const h = (await sql(`select * from public.battles where character_id = $1 and status = 'active'`, [p.heroId]))[0];
  assert.equal(await one(`select public.foe_move(b) from public.battles b where id = $1`, [h.id]), 'heavy');
  assert.equal(foeMove(h, h.m_state), 'heavy');
});

test('foe_move on the server and on the client agree', async () => {
  const p = await mimic('Watcher');
  await solo(p);
  for (const [heavy, ms] of [[null, {}], [null, { next: 'burn' }], [null, { next: 'unleash' }], [1, {}], [1, { seal: 99 }], [1, { next: 'mend' }], [null, { next: 'burn', rising: true }], [null, { next: 'burn', cl: 1 }], [null, { next: 'burn', po: { k: 1 } }]]) {
    await put(p, `turn = 1, monster_heavy = $2, m_state = $3`, [heavy, JSON.stringify(ms)]);
    const b = (await sql(`select b.*, public.foe_move(b) mv from public.battles b where character_id = $1 and status = 'active'`, [p.heroId]))[0];
    assert.equal(foeMove(b, b.m_state), b.mv, JSON.stringify([heavy, ms]));
  }
});

test('Hunger grows every turn, an Echo eats it all, and some of it can stay', async () => {
  const p = await mimic('Eater', { role: 'ravener', echoes: ['ec_heavy'] });
  await solo(p, { hero_hp: 2000 });
  let b = await p.call('fight_action', { p_action: 'skip' });
  assert.deepEqual([b.h_state.cm.k, b.h_state.cm.n], ['hunger', 1]);
  await put(p, `m_state = '{"next": "bleed"}', swings_left = 1`);
  b = await p.call('fight_action', { p_action: 'skip' });
  assert.equal(b.h_state.cm.n, 3, 'a special move feeds it once more');
  await put(p, `h_state = $2, swings_left = 1, monster_atk = 0, hero_hp = 2000`, [cm(5, 'hunger')]);
  b = await use(p, 'ec_heavy');
  assert.equal(count(b, 'l_echo_eats'), 1);
  assert.ok(b.hero_hp >= 2000 + 0.09 * 4000, `healed to ${b.hero_hp}`);
  assert.equal(b.h_state.cm.n, 1, 'eaten, and one more for the new turn');
  // With the fork "Never Quite Empty" two stay.
  await put(p, `h_state = $2, swings_left = 1, skill_cds = '{}'`, [JSON.stringify({ cm: { k: 'hunger', c: 'mimic', n: 5, x: { 'hunger:keep': 2 } } })]);
  b = await use(p, 'ec_heavy');
  assert.equal(b.h_state.cm.n, 3);
});

test('full Likeness makes the next Echo a perfect copy that meets any move; less of it does nothing', async () => {
  const p = await mimic('Mirror', { role: 'doppelganger', echoes: ['ec_heavy'] });
  assert.deepEqual([fullLikeness({ k: 'likeness', n: 4 }), fullLikeness({ k: 'likeness', n: 5 }), fullLikeness({ k: 'likeness', n: 4, x: { 'likeness:need': 1 } }), fullLikeness({ k: 'hunger', n: 5 })], [false, true, true, false]);
  await solo(p, { m_state: '{"next": "burn"}' });
  await put(p, `h_state = $2`, [cm(4, 'likeness')]);
  let b = await use(p, 'ec_heavy');
  assert.deepEqual([count(b, 'l_echo_copy'), count(b, 'l_clash')], [0, 0]);
  await put(p, `h_state = $2, m_state = '{"next": "burn"}', swings_left = 1, skill_cds = '{}'`, [cm(5, 'likeness')]);
  b = await use(p, 'ec_heavy');
  assert.deepEqual([count(b, 'l_echo_copy'), count(b, 'l_clash')], [1, 1]);
});

test('Borrowed Face does what the foe is about to do, or did last', async () => {
  const id = await one(`select id from public.skills where class = 'mimic' and fx ? 'borrow'`);
  const p = await mimic('Face', { role: 'doppelganger', echoes: [id] });
  await solo(p, { m_state: '{"next": "poison"}' });
  let b = await use(p, id);
  assert.deepEqual([count(b, 'l_echo_borrow'), count(b, 'l_clash'), b.dot_type], [1, 1, 'poison']);
  assert.ok(b.skill_cds[id] > 0 && !b.skill_cds.ec_poison, 'it rests under its own name');
  await put(p, `m_state = '{"lm": "mend"}', hero_hp = 1000, monster_atk = 0, swings_left = 1, skill_cds = '{}'`);
  b = await use(p, id);
  assert.ok(b.hero_hp > 1500, `it licked its wounds: ${b.hero_hp}`);
});

test('seal, open, counter, cleanse', async () => {
  const p = await mimic('Tricks', { echoes: ['ec_silence', 'ec_sunder', 'ec_counter', 'ec_rally'] });
  await solo(p, { m_state: '{"moves": ["burn"], "every": 1, "next": "burn"}' });
  let b = await use(p, 'ec_silence');
  assert.equal(count(b, 'l_sealed'), 1);
  assert.ok(!b.h_state.burn && !b.m_state.next, 'it lost this move and the next');
  assert.ok(b.m_state.seal >= b.turn, 'and stays sealed this turn too');
  await put(p, `m_state = '{}', swings_left = 1`);
  b = await use(p, 'ec_sunder');
  assert.ok(b.m_state.mk.p >= 0.12 && b.m_state.mk.u >= b.turn);
  assert.equal(Number(await one(`select public.foe_marked(m_state, turn) from public.battles where character_id = $1 and status = 'active'`, [p.heroId])), 1 + b.m_state.mk.p);
  await put(p, `m_state = '{}', swings_left = 1, monster_atk = 60, monster_hp = ${BIG}, shield = 0`);
  b = await use(p, 'ec_counter');
  assert.ok(b.monster_hp < BIG, 'the blow was paid back');
  await put(p, `h_state = h_state || '{"bleed": {"d": 5, "t": 3}, "burn": {"d": 5, "t": 3}}', swings_left = 1, monster_atk = 0`);
  b = await use(p, 'ec_rally');
  assert.ok(!b.h_state.bleed && !b.h_state.burn);
});

test('hides: only a Ravener wears them, one at 10 and two at 30, and they count at once', async () => {
  const p = await mimic('Skins', { level: 29, role: 'ravener', hides: { unbreakable: false, evasive: false, shell: false } });
  const dodge = async () => Number(await one(`select public.perk_bonus($1, 'dodge')`, [p.heroId]));
  const d0 = await dodge();
  await p.call('hide_wear', { p_trait: 'evasive', p_worn: true });
  assert.ok(Math.abs((await dodge()) - d0 - 0.06) < 1e-9);
  await assert.rejects(p.call('hide_wear', { p_trait: 'shell', p_worn: true }), /You can wear 1 hides/);
  await sql(`update public.characters set level = 30 where id = $1`, [p.heroId]);
  await p.call('hide_wear', { p_trait: 'shell', p_worn: true });
  await assert.rejects(p.call('hide_wear', { p_trait: 'enrage', p_worn: true }), /do not have that hide/);
  assert.equal(Number(await one(`select public.when_map($1) ->> 'start:shield'`, [p.heroId])), 0.14);
  await sql(`update public.characters set role = 'doppelganger' where id = $1`, [p.heroId]);
  assert.equal(await one(`select public.hide_magic($1)::text`, [p.heroId]), '{}');
  await assert.rejects(p.call('hide_wear', { p_trait: 'evasive', p_worn: false }), /Only a Ravener/);
});

test('Auto-Battle meets a move when it can, and learns while it is away', async () => {
  const p = await mimic('Robot', { echoes: ['ec_bleed', 'ec_heavy'] });
  await solo(p, { m_state: '{"next": "bleed"}' });
  assert.equal(await one(`select public.clash_pick(b) from public.battles b where character_id = $1 and status = 'active'`, [p.heroId]), 'ec_bleed');
  await put(p, `m_state = '{"next": "guard"}'`);
  assert.equal(await one(`select public.clash_pick(b) from public.battles b where character_id = $1 and status = 'active'`, [p.heroId]), null);
  await sql(`delete from public.battles where character_id = $1`, [p.heroId]);
  const m = await one(`select id from public.monsters where 'poison' = any (moves) and kind = 'normal' order by level limit 1`);
  await sql(`select public.auto_ff_wins($1, 1::bigint, $2, 5, 1.0)`, [p.heroId, m]);
  assert.notEqual((await p.call('get_my_state')).my_skills.ec_poison, undefined);
});

test('leaving the class keeps the book but takes the Echoes off', async () => {
  const p = await mimic('Leaver', { echoes: ['ec_bleed'] });
  await sql(`select public.initiate_class($1, 'warden')`, [p.heroId]);
  assert.equal((await p.call('get_my_state')).my_skills.ec_bleed, false);
  await sql(`select public.initiate_class($1, 'mimic')`, [p.heroId]);
  const me = await p.call('get_my_state');
  assert.equal(me.my_skills.ec_bleed, false);
  assert.equal(me.my_skills.ec_pierce, true, 'the first Echo comes with the initiation');
});

test('the ring: an Echo meets the last skill of a rival, Borrowed Face repeats it, and blows are paid back at half', async () => {
  const face = await one(`select id from public.skills where class = 'mimic' and fx ? 'borrow'`);
  const a = await mimic('Ringer', { role: 'doppelganger', echoes: ['ec_heavy', 'ec_counter', 'ec_silence', face] });
  const c = await Player.create('Rival');
  await sql(`update public.characters set class = 'arcanist', role = 'elementalist', level = 30, intellect = 60, vit = 60 where id = $1`, [c.heroId]);
  const spell = (await sql(`select id, name, public.skill_move(s) mv from public.skills s where class = 'arcanist' and scope = 'class' and mult > 0 and min_level <= 10 order by min_level limit 1`))[0];
  await sql(`insert into public.character_skills (character_id, skill_id, equipped) values ($1, $2, true) on conflict (character_id, skill_id) do update set equipped = true`, [c.heroId, spell.id]);
  const [{ f }] = await sql(`select jsonb_build_array(public.pvp_fighter_live($1, 'a'), public.pvp_fighter_live($2, 'b')) f`, [a.heroId, c.heroId]);
  const fresh = (turn, extraA = {}, extraB = {}) => JSON.stringify({ f: [{ ...f[0], hp: BIG, max: BIG, mana: 500, dodge: 0, block: 0, crit: 0, swings: 1, cds: {}, ...extraA }, { ...f[1], hp: BIG, max: BIG, mana: 500, dodge: 0, block: 0, crit: 0, swings: 1, cds: {}, ...extraB }], round: 3, actor: turn, order: [0, 1], pos: turn, dist: 1 });
  const [{ id }] = await sql(`insert into public.pvp_fights (location, challenger, target, side_a, side_b, kind, stake, status, live, started_at, state, log)
    values ('mossy_hollow', $1, $2, array[$1::uuid], array[$2::uuid], 'duel', 0, 'active', true, now(), $3, '[]') returning id`, [a.heroId, c.heroId, fresh(1)]);
  const go = async (i, s, state) => (await sql(`select (x).state st, (x).log log from (select public.pvp_use_skill(jsonb_populate_record(p, jsonb_build_object('state', $2::jsonb)), $3, $4, k) x from public.pvp_fights p, public.skills k where p.id = $1 and k.id = $5) q`, [id, state, i, 1 - i, s]))[0];
  const text = (r) => r.log.map((l) => l.x ?? l).join('\n');
  let r = await go(1, spell.id, fresh(1));
  assert.equal(r.st.f[1].last.mv, spell.mv);
  assert.equal(r.st.f[1].last.a, spell.id);
  assert.equal(r.st.f[0].cm.n, 1, 'a skill of a rival feeds Likeness');
  const ls = { id: spell.id, mv: 'heavy', r: 3, a: spell.id };
  r = await go(0, 'ec_heavy', fresh(0, {}, { last: ls, cds: { [spell.id]: 1 } }));
  assert.match(text(r), /Clash! /);
  assert.ok(r.st.f[1].cds[spell.id] >= 3);
  const met = BIG - r.st.f[1].hp;
  r = await go(0, 'ec_heavy', fresh(0, {}, { last: { ...ls, mv: 'mend' } }));
  assert.doesNotMatch(text(r), /Clash! /);
  assert.ok(met > (BIG - r.st.f[1].hp) * 1.05);
  r = await go(0, 'ec_heavy', fresh(0, {}, { last: { ...ls, r: 1 } }));
  assert.doesNotMatch(text(r), /Clash! /, 'two rounds later it is too late');
  r = await go(0, face, fresh(0, {}, { last: ls }));
  assert.match(text(r), new RegExp(`repeats ${spell.name}`));
  assert.ok(r.st.f[1].hp < BIG);
  r = await go(0, 'ec_silence', fresh(0, {}, { last: null, cds: { [spell.id]: 2 } }));
  assert.equal(r.st.f[1].cds[spell.id], 3);
  r = await go(0, 'ec_counter', fresh(0));
  assert.equal(typeof r.st.f[0].ctr, 'object');
  const hit = (await sql(`select (x).state st from (select public.pvp_hit(jsonb_populate_record(p, jsonb_build_object('state', $2::jsonb)), 1, 0, 1, false, 'Test hits') x from public.pvp_fights p where p.id = $1) q`, [id, JSON.stringify({ ...r.st, actor: 1 })]))[0];
  assert.ok(hit.st.f[1].hp < r.st.f[1].hp, 'paid back');
  // Everyone at the ring sees the last skill.
  await sql(`update public.pvp_fights set state = $2 where id = $1`, [id, fresh(0, {}, { last: ls })]);
  const seen = await one(`select public.pvp_live_json(p, $2) from public.pvp_fights p where id = $1`, [id, a.heroId]);
  assert.equal(seen.fighters[1].last.mv, 'heavy');
  await sql(`delete from public.pvp_fights where id = $1`, [id]);
});

test('in a party: a clash takes the move from everybody, and every Mimic in the fight learns', async () => {
  const lead = await mimic('Leader', { echoes: ['ec_bleed'] }), mate = await mimic('Shadow', { role: 'doppelganger' });
  for (const p of [lead, mate]) await p.moveTo('mossy_hollow');
  await lead.call('party_invite', { p_name: 'Shadow' });
  await mate.call('party_accept', { p_party: (await mate.call('party_state')).invites[0].party_id });
  await lead.call('party_start_fight', { p_monster: 'bramble_wolf' });
  const gid = await one(`select group_id from public.battles where character_id = $1 and status = 'active'`, [lead.heroId]);
  const both = `character_id in ('${lead.heroId}', '${mate.heroId}') and status = 'active'`;
  await sql(`update public.party_fights set monster_hp = ${BIG}, monster_max_hp = ${BIG}, monster_heavy = null, m_state = '{"next": "bleed"}' where id = $1`, [gid]);
  await sql(`update public.battles set swings_left = 1, swings_total = 1, hero_hp = 4000, hero_max_hp = 4000, mana = 300, hero = hero || '{"dodge": 0, "block": 0}' where ${both}`);
  let b = await use(lead, 'ec_bleed');
  assert.equal(count({ log: (await sql(`select log from public.party_fights where id = $1`, [gid]))[0].log }, 'l_clash') + count(b, 'l_clash') > 0, true);
  await mate.call('fight_action', { p_action: 'skip' });
  const g = (await sql(`select * from public.party_fights where id = $1`, [gid]))[0];
  assert.ok(!g.m_state.next || g.turn > 1);
  assert.deepEqual(g.m_state.sn, ['bleed'], JSON.stringify(g.m_state));
  const hp = await sql(`select hero_hp from public.battles where ${both}`);
  assert.deepEqual(hp.map((r) => r.hero_hp), [4000, 4000], 'nobody was struck');
  await sql(`update public.party_fights set monster_hp = 1 where id = $1`, [gid]);
  await sql(`update public.battles set swings_left = 1 where ${both}`);
  await lead.call('fight_action', { p_action: 'attack' });
  assert.notEqual((await mate.call('get_my_state')).my_skills.ec_bleed, undefined, 'the other Mimic saw it too');
});
