// v0.35.6: the Augur. A hand of cards out of the skills, omens that come true or do not, Certainty, rows of three, a coin, and the same in the ring.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql, db } from './helpers.mjs';
import { GUESSES, deckLeft, handTop, omenFar, omenNote, omenOf, omenPays, omenRefuse, omenTop, omenWorth, rowPay, rowWith, suitOf, surePct, sureTop, tossMult, tossOdds } from '../../src/lib/omens.ts';

useDb();

const BIG = 1000000;
const one = async (q, v = []) => Object.values((await sql(q, v))[0])[0];
async function augur(name, { level = 30, role = null, spec = null, skills = [], perks = [] } = {}) {
  const p = await Player.create(name);
  await sql(`update public.characters set class = 'augur', role = $2, subclass = $3, level = $4, spirit = 80, vit = 60, gold = 100000 where id = $1`, [p.heroId, role, spec, level]);
  await sql(`update public.character_skills set equipped = false where character_id = $1`, [p.heroId]);   // the blow everybody starts with would be a card too
  for (const s of skills) await sql(`insert into public.character_skills (character_id, skill_id, equipped) values ($1, $2, true)`, [p.heroId, s]);
  for (const s of perks) await sql(`insert into public.character_perks (character_id, perk_id, rank) values ($1, $2, 1)`, [p.heroId, s]);
  return p;
}
const FIVE = ['two_of_blades', 'cut_the_deck', 'reading_the_tea_leaves', 'you_will_meet_a_stranger', 'i_told_you_so'];
const fight = async (p) => (await sql(`select * from public.battles where character_id = $1 order by started_at desc, id desc limit 1`, [p.heroId]))[0];
const put = (p, q, v = []) => sql(`update public.battles set ${q} where character_id = $1 and status = 'active'`, [p.heroId, ...v]);
/** A foe right in front of you that does not die and does nothing on its own. */
async function solo(p, over = {}) {
  await p.moveTo('mossy_hollow');
  await p.call('start_fight', { p_monster: 'bramble_wolf' });
  const o = { monster_hp: BIG, monster_max_hp: BIG, monster_atk: 0, distance: 0, m_reach: 1, swings_left: 1, swings_total: 1, monster_heavy: null, mana: 300, max_mana: 500, hero_hp: 4000, hero_max_hp: 4000, shield: 0,
    m_state: '{}', m_weak_turns: 0, m_res: '{}', pets: '[]', stunned: true, ...over };
  const k = Object.keys(o);
  await sql(`update public.battles set ${k.map((x, i) => `${x} = $${i + 2}`).join(', ')}, hero = hero || '{"dodge": 0, "block": 0, "thorns": 0, "regen": 0, "crit": 0, "double": 0, "heal_pow": 0, "mregen": 0, "cdr": 0}', h_state = h_state - 'an' where character_id = $1 and status = 'active'`, [p.heroId, ...Object.values(o)]);
  return fight(p);
}
/** The same turn again: a fresh swing and this hand, with nothing on the table but what `c` says. */
async function again(p, hd, c = {}, more = {}) {
  const o = { swings_left: 1, swings_total: 1, distance: 0, skill_cds: '{}', mana: 300, hero_hp: 4000, shield: 0, monster_hp: BIG, m_state: '{}', m_weak_turns: 0, stunned: false, guarding: false, monster_atk: 0, monster_heavy: null, dmg_dealt: 0, dot_turns: 0, log: '[]', ...more };
  const k = Object.keys(o);
  await sql(`update public.battles set ${k.map((x, i) => `${x} = $${i + 3}`).join(', ')}, h_state = jsonb_set(h_state - 'bleed' - 'burn' - 'poison' - 'buffs', '{cm}', (h_state -> 'cm') - 'aw' - 'ot' - 'rf' - 'fl' - 'dx' - 'x' || $2) where character_id = $1 and status = 'active'`,
    [p.heroId, JSON.stringify({ n: 0, hd, dc: [], rw: '', ...c }), ...Object.values(o)]);
  return fight(p);
}
const act = (p, a) => p.call('fight_action', { p_action: a });
const use = (p, id) => act(p, `skill:${id}`);
const lay = (p, id, k, w) => act(p, `omen:${id}:${k}:${w}`);
const count = (b, k) => b.log.filter((l) => l.k === k).length;
const cm = (b) => b.h_state.cm;
const dealt = (b) => BIG - b.monster_hp;
const skill = async (id) => (await sql(`select * from public.skills where id = $1`, [id]))[0];

test('the class is complete: skills, two plain cards and three kit skills, two trees, a trainer in every city that has trainers', async () => {
  const n = Object.fromEntries((await sql(`select scope, count(*)::int n from public.skills k where class = 'augur' or subclass in (select id from public.subclasses where class = 'augur') group by 1`)).map((r) => [r.scope, r.n]));
  assert.deepEqual(n, { class: 10, role: 8, subclass: 40, kit: 5 });
  assert.equal(await one(`select count(*)::int from public.perks where class = 'branch' and req_role in ('doomreader', 'fatebinder')`), 2 * 142);
  assert.equal(await one(`select count(*)::int from public.city_spots a where a.npc = 'bard' and not exists (select 1 from public.city_spots b where b.city = a.city and b.npc = 'augur')`), 0);
  assert.deepEqual(await sql(`select name from public.skills group by name having count(*) > 1 and bool_or(class = 'augur')`), []);
  const keys = (await sql(`select distinct jsonb_object_keys(fx) k from public.skills k where class = 'augur' or subclass in (select id from public.subclasses where class = 'augur')`)).map((r) => r.k);
  for (const k of ['sure', 'held', 'pour', 'await', 'dice', 'omen', 'draw', 'plain', 'written', 'toss', 'redeal']) assert.ok(keys.includes(k), k);
  assert.deepEqual(await sql(`select name from public.skills k where (class = 'augur' or subclass in (select id from public.subclasses where class = 'augur')) and cardinality(public.skill_tags(k)) = 0`), []);
});

test('the skills are a deck, and three of them are in the hand; what is played comes back later', async () => {
  const p = await augur('Dealer', { level: 40, skills: FIVE });
  let b = await solo(p);
  assert.deepEqual([...cm(b).dk].sort(), [...FIVE].sort()); assert.equal(cm(b).hd.length, 3); assert.equal(handTop(cm(b)), 3); assert.equal(deckLeft(cm(b)), 2);
  for (const s of FIVE) assert.equal(b.skill_cds[s] ?? 0, cm(b).hd.includes(s) ? 0 : 99, s);
  const out = FIVE.find((s) => !cm(b).hd.includes(s)); await assert.rejects(use(p, out), /not in your hand/);
  // The whole deck goes round: nobody holds a card twice, a hand is always full again, and a played card is away for two turns.
  const played = {};
  for (let i = 0; i < 12; i++) {
    b = await fight(p); await put(p, `mana = 400, distance = 0, hero_hp = 4000, monster_hp = ${BIG}, stunned = true`);
    const id = cm(b).hd[i % 3]; if (id in played) assert.ok(b.turn - played[id] > 1, `${id} came back after ${b.turn - played[id]}`);
    played[id] = b.turn; b = await use(p, id);
    assert.equal(new Set(cm(b).hd).size, 3, JSON.stringify(cm(b))); assert.equal(cm(b).hd.includes(id), false);
  }
  assert.equal(Object.keys(played).length, 5, 'every card had its turn');
  // A larger hand, and a card that draws: one now, and one more in the next hand.
  let c = { k: 'cards', c: 'augur', n: 0, x: { 'hand:size': 1 }, dk: ['a', 'b', 'c', 'd', 'e', 'f'], hd: [], dc: [] };
  c = await one(`select public.hand_draw($1::jsonb, 1, null)`, [JSON.stringify(c)]); assert.equal(c.hd.length, 4); assert.equal(handTop(c), 4);
  c = await one(`select public.hand_draw($1::jsonb, 1, 1)`, [JSON.stringify(c)]); assert.deepEqual([c.hd.length, c.dx], [5, 1]);
  c = await one(`select public.hand_draw($1::jsonb, 2, null)`, [JSON.stringify({ ...c, hd: ['a'] })]); assert.deepEqual([c.hd.length, c.dx], [5, undefined]);
  // Only what has waited long enough is shuffled in, and only when the deck is empty.
  c = await one(`select public.hand_draw($1::jsonb, 5, null)`, [JSON.stringify({ c: 'augur', dk: ['a', 'b', 'c', 'd'], hd: ['a', 'b'], dc: [{ s: 'c', t: 6 }, { s: 'd', t: 5 }] })]); assert.deepEqual([c.hd, c.dc], [['a', 'b', 'd'], [{ s: 'c', t: 6 }]]);
});

test('a thin deck is filled up with two plain cards', async () => {
  const p = await augur('Thinny', { level: 3, skills: ['cut_the_deck'] });
  let b = await solo(p); assert.deepEqual([...cm(b).dk].sort(), ['cut_the_deck', 'the_fool', 'the_full_cup']); assert.equal(cm(b).hd.length, 3);
  b = await use(p, 'the_fool'); assert.ok(dealt(b) > 0); assert.equal(cm(b).hd.includes('the_fool'), false);
  await again(p, ['the_full_cup', 'the_fool'], {}, { hero_hp: 1000, stunned: true }); b = await use(p, 'the_full_cup'); assert.equal(b.hero_hp, 1240);
  const q = await augur('Thicky', { level: 40, skills: FIVE }); b = await solo(q); assert.equal(cm(b).dk.includes('the_fool'), false);
  // Attack speed and things that shorten cooldowns: a card may come straight back.
  await again(q, ['two_of_blades', 'cut_the_deck'], { x: { 'hand:back': 1 } }); b = await use(q, 'cut_the_deck'); assert.ok(cm(b).hd.includes('cut_the_deck')); assert.equal(count(b, 'l_hand_back'), 1); assert.equal(b.skill_cds.cut_the_deck ?? 0, 0);
});

test('an omen: what it costs, when it is held against the foe, and what a right or a wrong one does', async () => {
  const p = await augur('Seer', { level: 40, skills: FIVE });
  await solo(p); const s = await skill('cut_the_deck'), heal = await skill('reading_the_tea_leaves');
  const foe = { a: {}, s: { monster_heavy: 1 }, n: { stunned: true } };
  for (const w of GUESSES) {
    let b = await again(p, ['cut_the_deck', 'two_of_blades'], { n: 2 }, foe[w]); const t = b.turn, m0 = b.mana;
    b = await lay(p, 'cut_the_deck', 1, w); assert.deepEqual([b.turn, b.swings_left, b.mana, cm(b).hd, cm(b).aw.length, cm(b).ot], [t, 1, m0 - s.mana, ['two_of_blades'], 1, t]);
    const o = cm(b).aw[0]; assert.deepEqual([o.l, o.w, o.s], [1, w, 'cut_the_deck']); assert.equal(omenPays(o).dmg, omenOf(cm(b), s, 1, w).dmg);
    b = await act(p, 'guard'); assert.deepEqual([cm(b).n, cm(b).aw, count(b, 'l_omen_true'), count(b, 'l_omen_false')], [3, undefined, 1, 0], w);
    const want = b.hero.atk * o.m * 1.12; assert.ok(dealt(b) > want * 0.7 && dealt(b) < want * 1.4, `${w} ${dealt(b)} ${want}`);
    // And wrong.
    await again(p, ['cut_the_deck', 'two_of_blades'], { n: 2 }, foe[w]); await lay(p, 'cut_the_deck', 1, GUESSES.find((g) => g !== w)); b = await act(p, 'guard');
    assert.deepEqual([cm(b).n, dealt(b), count(b, 'l_omen_false')], [1, 0, 1]);
  }
  // Two turns ahead; a healing card heals.
  await again(p, ['reading_the_tea_leaves', 'two_of_blades'], {}, { hero_hp: 1000 }); await lay(p, 'reading_the_tea_leaves', 2, 'a');
  let b = await act(p, 'guard'); assert.equal(cm(b).aw[0].l, 1); const h1 = b.hero_hp; b = await act(p, 'guard'); assert.ok(Math.abs(b.hero_hp - h1 - 4000 * heal.heal_pct) <= 2);
  await again(p, ['cut_the_deck', 'i_told_you_so', 'two_of_blades']); await lay(p, 'cut_the_deck', 3, 's'); await assert.rejects(lay(p, 'i_told_you_so', 1, 'a'), /One omen a turn/);
  b = await act(p, 'guard'); await put(p, `h_state = jsonb_set(h_state, '{cm,hd}', '["i_told_you_so", "two_of_blades", "you_will_meet_a_stranger"]')`); await lay(p, 'i_told_you_so', 2, 'a'); b = await act(p, 'guard');
  assert.deepEqual(cm(b).aw.map((o) => o.l), [1, 1]); await put(p, `h_state = jsonb_set(h_state, '{cm,hd}', '["two_of_blades"]')`); await assert.rejects(lay(p, 'two_of_blades', 1, 'a'), /2 omens are waiting/);
  await put(p, 'monster_heavy = 1'); b = await act(p, 'guard'); assert.deepEqual([count(b, 'l_omen_true') >= 1, count(b, 'l_omen_false') >= 1, cm(b).aw], [true, true, undefined]);
  await again(p, ['two_of_blades']); await assert.rejects(lay(p, 'cut_the_deck', 1, 'a'), /not in your hand/);
  await again(p, ['cut_the_deck'], {}, { mana: 3 }); await assert.rejects(lay(p, 'cut_the_deck', 1, 'a'), /mana/);
  await assert.rejects(lay(p, 'cut_the_deck', 4, 'a'), /Unknown action/); await assert.rejects(lay(p, 'cut_the_deck', 1, 'x'), /Unknown action/);
  // Shields, health and mana out of the tree come with every omen.
  await again(p, ['cut_the_deck'], { x: { 'omen:heal': 0.02, 'omen:shield': 0.03, 'omen:mana': 0.04, 'omen:dmg': 0.5 } }, { hero_hp: 1000, mana: 100 }); await lay(p, 'cut_the_deck', 1, 'a');
  assert.equal(cm(await fight(p)).aw[0].m, 1.35); b = await act(p, 'guard'); assert.ok(b.hero_hp >= 1079 && b.hero_hp <= 1080); assert.ok(b.mana >= 100 - s.mana + 20);
  // It can win the fight.
  await again(p, ['cut_the_deck'], {}, { monster_hp: 10 }); await lay(p, 'cut_the_deck', 1, 'a'); b = await act(p, 'guard'); assert.equal(b.status, 'won');
});

test('the level decides how many omens wait and how far they reach; the client knows the same numbers', async () => {
  for (const l of [1, 3, 4, 7, 8, 30]) for (const x of [{}, { 'omen:count': 1 }]) assert.equal(omenTop({ x }, l), await one(`select public.omen_top($1::jsonb, $2)`, [JSON.stringify({ x }), l]), `${l}`);
  assert.deepEqual([3, 4, 8].map(omenFar), [0, 2, 3]);
  const y = await augur('Youngseer', { level: 3, skills: ['cut_the_deck'] }); await solo(y); await assert.rejects(lay(y, 'cut_the_deck', 1, 'a'), /from level 4/);
  const m = await augur('Midseer', { level: 7, skills: ['cut_the_deck'] }); await solo(m); await assert.rejects(lay(m, 'cut_the_deck', 3, 'a'), /from level 8/); let b = await lay(m, 'cut_the_deck', 2, 'a'); assert.equal(cm(b).aw.length, 1);
  await act(m, 'guard'); await assert.rejects(lay(m, 'the_fool', 1, 'a'), /1 omens are waiting/);
  const c = { k: 'doom', c: 'augur', n: 3, x: { 'omen:dmg': 0.2, 'omen:far': 0.25, 'dice:dmg': 0.1 } };
  const all = await sql(`select * from public.skills k where class = 'augur' or subclass in (select id from public.subclasses where class = 'augur')`); let mute = 0, silent = null;
  for (const s of all) for (const ring of [false, true]) for (const [k, w] of [[1, 'a'], [2, 's'], [3, 'n']]) {
    const o = await one(`select public.omen_make($1::jsonb, k, $3, $4, $5) from public.skills k where id = $2`, [JSON.stringify(c), s.id, k, w, ring]), mine = omenOf(c, s, k, w, ring);
    if (!o) { assert.equal(mine, null, s.id); mute++; if (k === 1 && !ring) silent ??= s; continue; }
    const pays = omenPays(o); for (const q of ['dmg', 'heal', 'shield', 'mana']) assert.ok(Math.abs(pays[q] - mine[q]) <= 1, `${s.id} ${q} ${pays[q]} ${mine[q]}`);
    assert.equal(suitOf(s), await one(`select public.card_suit(k) from public.skills k where id = $1`, [s.id]));
  }
  assert.ok(mute > 0); assert.ok(omenWorth(c, 3, 'n') > omenWorth({}, 3, 'n'));
  const cut = all.find((s) => s.id === 'cut_the_deck');
  assert.deepEqual([omenRefuse({ aw: [] }, cut, 5, 3, 99), omenRefuse({ ot: 5 }, cut, 5, 4, 99), omenRefuse({ aw: [{ l: 1 }] }, cut, 5, 4, 99), omenRefuse({}, cut, 5, 4, 3), omenRefuse({}, cut, 5, 4, 99), omenRefuse({}, silent, 5, 9, 99)], ['level', 'once', 'full', 'mana', null, 'mute']);
});

test('Certainty: what it adds, what pours it out, and skills that look at the table', async () => {
  for (const [k, x] of [['cards', {}], ['doom', {}], ['luck', {}], ['doom', { 'sure:dmg': 0.01, 'sure:cap': 2 }]]) for (const n of [0, 3, 5]) {
    const c = { k, c: 'augur', n, x }, m = Number((await one(`select public.cm_hit($1::jsonb, '{}')`, [JSON.stringify(c)])).m);
    assert.ok(Math.abs(m - 1 - surePct(c) / 100) < 1e-6, `${k} ${n} ${m}`); assert.equal(sureTop(c), await one(`select public.cm_top($1::jsonb)`, [JSON.stringify(c)]));
  }
  assert.deepEqual(await one(`select public.cm_label('{"k": "doom", "c": "augur", "n": 2}')`), { name: 'Certainty', n: 2, max: 5 });
  assert.equal((await one(`select public.cm_tuned('{"k": "cards", "c": "augur", "n": 0}', '{"sure:start": 2}')`)).n, 2);
  const p = await augur('Surely', { level: 70, role: 'doomreader', spec: 'nightreader', skills: ['the_world', 'i_told_you_so', 'a_good_feeling_about_this', 'everybody_dreams_of_it', 'pick_a_card'] });
  await solo(p); const hit = {};
  for (const n of [0, 5]) { await again(p, ['the_world'], { n }); const b = await use(p, 'the_world'); hit[n] = dealt(b); assert.equal(cm(b).n, 0); }
  assert.ok(hit[5] / hit[0] > 1.6 && hit[5] / hit[0] < 3.4, JSON.stringify(hit)); assert.deepEqual(omenNote({ c: 'augur', n: 5 }, { pour: 0.35 }), { k: 'pour', n: 175 });
  const w = {}; for (const k of [0, 2]) { await again(p, ['everybody_dreams_of_it'], { aw: Array.from({ length: k }, () => ({ s: 'pick_a_card', w: 'a', l: 3, m: 1 })) }); w[k] = dealt(await use(p, 'everybody_dreams_of_it')); }
  assert.ok(w[2] > w[0] * 1.02 && w[2] < w[0] * 2, JSON.stringify(w)); assert.deepEqual(omenNote({ c: 'augur', aw: [{ l: 1 }, { l: 2 }] }, { await: 0.35 }), { k: 'await', n: 70 });
  await again(p, ['a_good_feeling_about_this']); let b = await use(p, 'a_good_feeling_about_this'); assert.equal(cm(b).n, 1);
  // Dice: between the two numbers on them, and never below what the tree says.
  const seen = []; for (let i = 0; i < 12; i++) { const r = await one(`select public.cm_pre_skill('{"k": "cards", "c": "augur", "n": 0, "x": {"dice:low": 0.5}}', k, '{}') from public.skills k where id = 'pick_a_card'`); seen.push(Number(r.cm.cur.m)); }
  assert.ok(Math.min(...seen) >= 1.1 - 1e-9 && Math.max(...seen) <= 1.9 + 1e-9 && new Set(seen).size > 3, JSON.stringify(seen));
});

test('a Doomreader reads it out before its time', async () => {
  const p = await augur('Doomer', { level: 40, role: 'doomreader', spec: 'doomsayer', skills: FIVE });
  await solo(p); await again(p, FIVE.slice(0, 3)); await assert.rejects(use(p, 'it_is_written'), /Nothing has been foretold/);
  await again(p, ['two_of_blades'], { n: 1, aw: [{ s: 'cut_the_deck', w: 's', l: 3, m: 2, dt: 'physical' }, { s: 'reading_the_tea_leaves', w: 'n', l: 2, h: 0.1 }] }, { hero_hp: 1000 });
  let b = await fight(p); const t = b.turn, o = cm(b).aw[0]; b = await use(p, 'it_is_written');
  assert.deepEqual([b.turn, b.swings_left, cm(b).aw, cm(b).n, b.skill_cds.it_is_written, b.hero_hp, count(b, 'l_omen_written')], [t, 1, undefined, 3, 8, 1280, 1]);
  assert.deepEqual(omenPays(o, true), { dmg: 140, heal: 0, shield: 0, mana: 0 }); const want = b.hero.atk * 1.4 * 1.16; assert.ok(dealt(b) > want * 0.7 && dealt(b) < want * 1.45, `${dealt(b)} ${want}`);
  assert.deepEqual(cm(b).dc.map((e) => e.s).sort(), ['cut_the_deck', 'reading_the_tea_leaves']);
  await assert.rejects(use(p, 'it_is_written'), /ready in/); for (const a of ['double_or_nothing', 'another_three']) await assert.rejects(use(p, a), /not equipped/);
  // Certainty that a wrong omen does not take.
  await again(p, ['cut_the_deck'], { n: 3, x: { 'omen:keep': 1 } }); await lay(p, 'cut_the_deck', 1, 'n'); b = await act(p, 'guard'); assert.deepEqual([cm(b).n, count(b, 'l_omen_false') >= 1], [3, true]);
});

test('a Fatebinder: rows of three, a coin, another hand, and wrong omens that come back', async () => {
  const p = await augur('Binder', { level: 40, role: 'fatebinder', spec: 'croupier', skills: [...FIVE, 'a_new_deck'] });
  await solo(p); const c = { k: 'luck', c: 'augur', n: 2, x: { 'row:dmg': 0.1, 'row:same': 0.2 } };
  for (const r of ['bbb', 'bcs', 'bbs', 'bsb', 'sbb']) { const q = await one(`select public.row_pay($1::jsonb, $2)`, [JSON.stringify(c), r]), m = rowPay(c, r); assert.deepEqual([m.k, m.pct], [q.k, Math.round(Number(q.x) * 100)], r); }
  assert.equal(rowPay(c, 'bb'), null); assert.equal(rowWith({ k: 'luck', rw: 'bb' }, 'b').pct, 75); assert.equal(rowWith({ k: 'doom', rw: 'bb' }, 'b'), null);
  const hit = {};
  for (const rw of ['', 'bb', 'cs', 'bc']) { await again(p, ['cut_the_deck'], { rw }); const b = await use(p, 'cut_the_deck'); hit[rw] = dealt(b); assert.equal(cm(b).rw, rw === '' ? 'b' : ''); assert.equal(cm(b).hd.length, rw === 'cs' ? 4 : 3, `a card more only for three suits: ${rw}`); }
  assert.ok(hit.bb > hit[''] * 1.3 && hit.cs > hit[''] && hit.bb > hit.bc, JSON.stringify(hit));
  // A row that ends with a cup keeps its bonus for the next blow, and heals or shields if the tree says so.
  await again(p, ['reading_the_tea_leaves', 'cut_the_deck'], { rw: 'cc', x: { 'row:heal': 0.05, 'row:shield': 0.02 } }, { hero_hp: 1000 }); let b = await use(p, 'reading_the_tea_leaves');
  assert.equal(Number(cm(b).rf), 0.75); assert.equal(b.hero_hp, 1000 + 720 + 200); await put(p, `stunned = true, h_state = jsonb_set(h_state, '{cm,hd}', '["cut_the_deck"]')`); b = await use(p, 'cut_the_deck'); assert.equal(cm(b).rf, undefined);
  // The coin.
  for (const [n, x] of [[0, {}], [5, {}], [3, { 'toss:odds': 0.1 }], [5, { 'toss:odds': 0.9 }]]) assert.equal(tossOdds({ n, x }), Math.round(100 * Number(await one(`select public.toss_odds($1::jsonb)`, [JSON.stringify({ n, x })]))));
  await again(p, ['cut_the_deck'], { n: 3, x: { 'toss:odds': 0.9 } }); let won = 0;
  for (let i = 0; i < 8 && !won; i++) { await again(p, ['cut_the_deck'], { n: 3, x: { 'toss:odds': 0.9 } }); b = await use(p, 'double_or_nothing'); won = Number(cm(b).fl); }
  assert.equal(won, 2); assert.equal(tossMult({}), 2); assert.deepEqual([b.swings_left, cm(b).n, b.skill_cds.double_or_nothing, count(b, 'l_toss_won')], [1, 3, 3, 1]);
  assert.ok(Math.abs(Number((await one(`select public.cm_hit($1::jsonb, '{}')`, [JSON.stringify(cm(b))])).m) - 2.24) < 1e-6);
  b = await use(p, 'cut_the_deck'); assert.equal(cm(b).fl, undefined, 'only in this turn');
  await again(p, ['cut_the_deck'], { n: 0, x: { 'toss:odds': -5 } }); await again(p, ['cut_the_deck'], { n: 4, x: { 'toss:odds': -5 } }); b = await use(p, 'double_or_nothing'); assert.deepEqual([cm(b).fl, cm(b).n, count(b, 'l_toss_lost')], [0, 0, 1]);
  b = await use(p, 'cut_the_deck'); assert.ok(dealt(b) <= 5, `${dealt(b)}`);
  // Another three: other cards, as long as there are any.
  await again(p, FIVE.slice(0, 3)); b = await use(p, 'another_three'); assert.equal(cm(b).hd.length, 3); assert.equal(cm(b).hd.filter((s) => FIVE.slice(0, 3).includes(s)).length, 0); assert.equal(b.swings_left, 1); assert.equal(cm(b).dc.length, 3);
  // A wrong omen: back into the hand, with some of its mana if the tree says so, and no Certainty lost.
  const s = await skill('cut_the_deck'); await again(p, ['cut_the_deck'], { n: 3, x: { 'omen:back': 0.5 } }, { mana: 100 }); await lay(p, 'cut_the_deck', 1, 'n'); b = await act(p, 'guard');
  assert.deepEqual([cm(b).n, count(b, 'l_omen_back') >= 1, cm(b).hd.includes('cut_the_deck')], [3, true, true]); assert.ok(b.mana >= 100 - s.mana + Math.round(s.mana / 2));
  await again(p, ['a_new_deck'], {}); b = await use(p, 'a_new_deck'); assert.equal(cm(b).hd.length, 5, 'two cards more in the next hand');
  await assert.rejects(use(p, 'it_is_written'), /not equipped/);
  const o = await Player.create('Nobodyau'); await o.moveTo('mossy_hollow'); await o.call('start_fight', { p_monster: 'bramble_wolf' });
  for (const a of ['omen:cut_the_deck:1:a', 'skill:double_or_nothing']) await assert.rejects(act(o, a), /Unknown action/);
});

test('in a party every omen is held against the same foe, before it strikes', async () => {
  const p = await augur('Leaderau', { role: 'doomreader', level: 40, skills: FIVE }), a = await augur('Followau', { role: 'fatebinder', level: 40, skills: FIVE });
  await p.call('party_invite', { p_name: 'Followau' }); await a.call('party_accept', { p_party: (await a.call('party_state')).invites[0].party_id });
  await p.moveTo('mossy_hollow'); await a.moveTo('mossy_hollow');
  await p.call('party_start_fight', { p_monster: 'bramble_wolf' });
  const gid = (await fight(p)).group_id; assert.ok(gid, 'a fight of two');
  await sql(`update public.party_fights set monster_hp = ${BIG}, monster_max_hp = ${BIG}, monster_heavy = null, turn_ends_at = now() + interval '1 hour', m_state = '{}', stunned = false where id = $1`, [gid]);
  await sql(`update public.battles set swings_left = 1, swings_total = 1, hero_hp = 3000, hero_max_hp = 4000, mana = 300, monster_heavy = null, stunned = false, m_state = '{}', h_state = jsonb_set(h_state - 'an', '{cm}', (h_state -> 'cm') || '{"n": 2, "hd": ["cut_the_deck", "two_of_blades"], "dc": []}') where group_id = $1`, [gid]);
  await lay(p, 'cut_the_deck', 1, 'a'); await lay(a, 'cut_the_deck', 1, 'n');
  const hp0 = await one(`select monster_hp from public.party_fights where id = $1`, [gid]);
  await act(p, 'skip'); await act(a, 'skip');
  const g = (await sql(`select * from public.party_fights where id = $1`, [gid]))[0], b = await fight(p), c = await fight(a);
  assert.deepEqual([cm(b).n, cm(b).aw, cm(c).n, cm(c).aw, cm(c).hd.includes('cut_the_deck')], [3, undefined, 2, undefined, true]);
  assert.ok(g.monster_hp < hp0); assert.equal(g.log.filter((l) => /It comes true/.test(l.x)).length, 1);
});

test('Auto-Battle reads omens, is right about most of them, reads them out, and tosses its coin', async () => {
  for (const role of ['doomreader', 'fatebinder']) {
    const p = await augur(`Robot_${role.slice(0, 4)}`, { role, level: 40, skills: [...FIVE, role === 'doomreader' ? 'it_gets_worse' : 'up_the_sleeve'] });
    await solo(p, { monster_atk: 100, stunned: false, monster_heavy: 4 }); await put(p, `mode = 'auto'`);
    const b = await fight(p), seen = {};
    for (let i = 0; i < 40; i++) {
      const [{ r }] = await sql(`select to_jsonb(public.battle_act(b, public.battle_auto_pick(b, public.auto_style(b.character_id, b.monster_id)))) r from public.battles b where b.id = $1`, [b.id]);
      const q = { ...r, mana: 300, status: 'active', hero_hp: Math.max(r.hero_hp, 1300), monster_hp: BIG, distance: 0, stunned: false, log: [] };
      await sql(`update public.battles b set turn = r.turn, swings_left = r.swings_left, h_state = r.h_state, m_state = r.m_state, skill_cds = r.skill_cds, mana = r.mana, hero_hp = r.hero_hp, monster_hp = r.monster_hp, log = r.log, distance = r.distance, stunned = r.stunned, dmg_dealt = r.dmg_dealt, hits = r.hits
        from jsonb_populate_record(null::public.battles, $2::jsonb) r where b.id = $1`, [b.id, JSON.stringify(q)]);
      for (const l of r.log) seen[l.k] = (seen[l.k] ?? 0) + 1;
    }
    for (const k of role === 'doomreader' ? ['l_omen_lay', 'l_omen_true', 'l_omen_written'] : ['l_omen_lay', 'l_omen_true', 'l_toss_won', 'l_toss_lost']) assert.ok(seen[k], `${role} ${k} ${JSON.stringify(seen)}`);
    assert.ok(seen.l_omen_true > 2 * ((seen.l_omen_false ?? 0) + (seen.l_omen_back ?? 0)), JSON.stringify(seen));
  }
});

test('the ring: omens about a rival, who knows only that there are some', async () => {
  const a = await augur('Ringdoom', { role: 'doomreader', level: 40, skills: FIVE });
  const c = await augur('Ringluck', { role: 'fatebinder', level: 40, skills: FIVE });
  const [{ f }] = await sql(`select jsonb_build_array(public.pvp_fighter_live($1, 'a'), public.pvp_fighter_live($2, 'b')) f`, [a.heroId, c.heroId]);
  assert.deepEqual([f[0].cm.k, f[1].cm.k, f[0].cm.n], ['doom', 'luck', 0]);
  const plain = { hp: 50000, max: 100000, mana: 500, mmax: 600, atk: 2000, dodge: 0, block: 0, crit: 0, swings: 1, swings_total: 1, cds: {}, pets: [], shield: 0, dealt: 0, healpow: 0, regen: 0, dots: [], an: null, stun: 0 };
  const hand = { dk: FIVE, hd: ['cut_the_deck', 'two_of_blades', 'reading_the_tea_leaves'], dc: [], n: 2 };
  const st = (x = {}, y = {}, cx = {}, cy = {}, more = {}) => ({ f: [{ ...f[0], ...plain, cm: { ...f[0].cm, ...hand, ...cx }, ...x }, { ...f[1], ...plain, cm: { ...f[1].cm, ...hand, ...cy }, ...y }], order: [0, 1], pos: 0, round: 5, actor: 0, dist: 1, ...more });
  const [{ id }] = await sql(`insert into public.pvp_fights (location, challenger, target, side_a, side_b, kind, stake, status, live, started_at, state, log)
    values ((select location from public.characters where id = $1), $1, $2, array[$1::uuid], array[$2::uuid], 'duel', 0, 'active', true, now(), $3::jsonb, '[]') returning id`, [a.heroId, c.heroId, JSON.stringify(st())]);
  const run = async (state, call) => (await sql(`select (x).state st, (x).log log, (x).status from (select ${call} x from public.pvp_fights p where p.id = $1) q`, [id, JSON.stringify(state)]))[0];
  const P = `jsonb_populate_record(p, jsonb_build_object('state', $2::jsonb))`;
  const go = (state, who, deed) => run(state, `public.pvp_do(${P}, ${who}, '${deed}', ${1 - who})`);
  const s = await skill('cut_the_deck');
  let r = await go(st(), 0, 'omen:cut_the_deck:1:s'); let me = r.st.f[0];
  assert.deepEqual([me.cm.hd, me.cm.aw.length, me.cm.aw[0].to, me.mana, me.swings, r.st.aw, me.cds.cut_the_deck], [['two_of_blades', 'reading_the_tea_leaves'], 1, 1, 500 - s.mana, 1, true, 99]);
  assert.equal(omenPays(me.cm.aw[0]).dmg, omenOf(hand, s, 1, 's', true).dmg); assert.doesNotMatch(JSON.stringify(r.log), /Cut the Deck/, 'the log does not give it away');
  // What the rival is shown.
  await sql(`update public.pvp_fights set state = $2::jsonb where id = $1`, [id, JSON.stringify(r.st)]);
  const [{ own, other }] = await sql(`select public.pvp_live_json(p, $2) own, public.pvp_live_json(p, $3) other from public.pvp_fights p where id = $1`, [id, a.heroId, c.heroId]);
  assert.equal(own.fighters[0].cm.aw[0].s, 'cut_the_deck'); assert.deepEqual(other.fighters[0].cm.aw, [{ l: 1, to: 1 }]); for (const k of ['hd', 'dc', 'dk']) assert.equal(other.fighters[0].cm[k], undefined, k);
  // Right and wrong, for each of the three things a rival can do.
  const omen = (w, l = 1) => ({ s: 'cut_the_deck', w, l, m: 1, dt: 'physical', to: 1 });
  for (const [deed, w] of [['attack', 'a'], ['skill:two_of_blades', 's'], ['guard', 'n']]) for (const g of GUESSES) {
    r = await go(st({}, {}, { aw: [omen(g)] }, {}, { actor: 1, pos: 1, aw: true }), 1, deed);
    assert.equal(r.st.f[0].cm.n, g === w ? 3 : 1, `${deed} ${g}`); assert.equal(r.st.f[0].cm.aw, undefined); assert.equal(/comes true\./.test(JSON.stringify(r.log)) && !/does not/.test(JSON.stringify(r.log)), g === w); assert.equal(r.st.f[1].oj, 5);
  }
  r = await go(st({}, {}, { aw: [omen('a', 2)] }, {}, { actor: 1, pos: 1, aw: true }), 1, 'attack'); assert.equal(r.st.f[0].cm.aw[0].l, 1);
  // Only the first thing they do in a turn counts, and what takes no turn does not.
  r = await go(st({}, { oj: 5 }, { aw: [omen('a')] }, {}, { actor: 1, pos: 1, aw: true }), 1, 'skill:two_of_blades'); assert.equal(r.st.f[0].cm.aw.length, 1);
  r = await go(st({}, {}, { aw: [omen('n')] }, {}, { actor: 1, pos: 1, aw: true }), 1, 'skill:another_three'); assert.equal(r.st.f[0].cm.aw.length, 1); assert.equal(r.st.f[1].cm.hd.length, 3);
  // Somebody who does nothing at all has done nothing.
  r = await run(st({}, {}, { aw: [omen('n')] }, {}, { actor: 1, pos: 1, aw: true }), `public.pvp_turn_over(${P}, 1)`); assert.equal(r.st.f[0].cm.n, 3);
  // A Fatebinder takes the card back.
  r = await go(st({}, {}, {}, { aw: [{ ...omen('s'), to: 0 }], hd: ['two_of_blades'] }, { aw: true }), 0, 'attack'); assert.deepEqual([r.st.f[1].cm.n, r.st.f[1].cm.hd], [2, ['two_of_blades', 'cut_the_deck']]);
  // It is written; the coin; a card that is played.
  r = await go(st({}, {}, { aw: [omen('n', 3)] }, {}, { aw: true }), 0, 'skill:it_is_written'); assert.deepEqual([r.st.f[0].cm.aw, r.st.f[0].cm.n, r.st.f[0].cds.it_is_written, r.st.f[0].swings], [undefined, 3, 8, 1]); assert.ok(r.st.f[1].hp < 50000);
  r = await go(st({}, { }, {}, { n: 5, x: { 'toss:odds': 5 } }, { actor: 1, pos: 1 }), 1, 'skill:double_or_nothing'); if (r.st.f[1].cm.fl) assert.equal(Number(r.st.f[1].cm.fl), 2); assert.equal(r.st.f[1].cds.double_or_nothing, 3);
  r = await go(st(), 0, 'skill:cut_the_deck'); assert.ok(r.st.f[1].hp < 50000); assert.equal(r.st.f[0].cm.hd.includes('cut_the_deck'), false); assert.deepEqual(r.st.f[0].cm.dc.map((e) => e.s), ['cut_the_deck']);
  for (const deed of ['skill:i_told_you_so', 'omen:i_told_you_so:1:a']) { await db.query('savepoint s'); await assert.rejects(go(st(), 0, deed), /not in your hand/); await db.query('rollback to savepoint s'); }
  // A new turn fills the hand.
  r = await run(st({}, {}, { hd: ['two_of_blades'], dc: [{ s: 'cut_the_deck', t: 9 }] }), `public.pvp_begin(${P}, now())`); assert.equal(r.st.f[0].cm.hd.length, 3); assert.equal(r.st.f[0].cm.hd.includes('cut_the_deck'), false);
  // On instinct.
  r = await go(st({ ai: true }), 0, 'attack'); assert.match(JSON.stringify(r.log), /lays a card face down/); assert.equal(r.st.f[0].cm.aw.length, 1);
  // The first turn: two Certainty from the walk to the ring. A hero on instinct never picks a card that does not reach.
  r = await run(st({}, {}, { dk: undefined, n: 0 }), `public.pvp_begin(${P}, now())`); assert.equal(r.st.f[0].cm.n, 2);
  const [{ w }] = await sql(`select public.card_worth('{"atk": 400}', '{"def": 80, "res": {"physical": 0.25}}', k) w from public.skills k where id = 'the_tower'`), [{ v }] = await sql(`select public.card_worth('{"atk": 400}', '{"def": 80, "res": {"physical": 0.25}}', k) v from public.skills k where id = 'cards_on_the_table'`);
  assert.ok(Number(w) > Number(v), `${w} ${v}`);
  await sql(`update public.pvp_fights set state = $2::jsonb where id = $1`, [id, JSON.stringify(st({}, {}, {}, { dc: [{ s: 'cards_on_the_table', t: 9 }] }, { actor: 1, pos: 1, dist: 8 }))]);
  const [{ act }] = await sql(`select (public.omen_instinct_p(p, 1, 0, 'attack')).act from public.pvp_fights p where id = $1`, [id]); assert.equal(act, 'attack');
  await sql(`delete from public.pvp_fights where id = $1`, [id]);
});
