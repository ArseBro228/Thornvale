// v0.35.9: the Unwritten. The desk (two pages of the Combo book make a skill, an ink changes it), the sentence and its Words, Great Works, Rewrite, rhymes and the Refrain,
// Corrections and Strike It Out, the same in the ring; and the six grand combos that open the class.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql, db } from './helpers.mjs';
import { closes, opens } from '../../src/lib/combos.ts';
import { greatPct, redPct, redTop, refrainPct, rewriteIn, rewriteRefuse, rhymePct, rhymes, softPct, strikePct, verseNote, wordPct, wordTop } from '../../src/lib/verses.ts';

useDb();

const BIG = 1000000;
const one = async (q, v = []) => Object.values((await sql(q, v))[0])[0];
/** A hero of the class; `book`: more pages of the Combo book; `inks`: what they have learned; `pages`: what is written, [slot, a, b, ink, title]. */
async function pen(name, { level = 70, role = null, spec = null, book = [], inks = [], pages = [], perks = [] } = {}) {
  const p = await Player.create(name);
  await sql(`update public.characters set class = 'unwritten', role = $2, subclass = $3, level = $4, vit = 60, intellect = 80, spirit = 60, gold = 100000 where id = $1`, [p.heroId, role, spec, level]);
  for (const s of book) await sql(`insert into public.hero_combos (character_id, combo_id) values ($1, $2)`, [p.heroId, s]);
  for (const s of inks) await sql(`insert into public.character_skills (character_id, skill_id, equipped) values ($1, $2, false)`, [p.heroId, s]);
  for (const s of perks) await sql(`insert into public.character_perks (character_id, perk_id, rank) values ($1, $2, 1)`, [p.heroId, s]);
  for (const [i, [slot, a, b, ink, title]] of pages.entries()) await write(p, slot, a, b, ink, title ?? `Title ${i + 1}`, book.includes('*'));
  return p;
}
/** Past the desk: whatever the book says. */
async function write(p, slot, a, b, ink = null, title = 'Something') {
  await sql(`insert into public.hero_pages (character_id, skill_id, name, a, b, ink) values ($1, $2, $3, $4, $5, $6) on conflict (character_id, skill_id) do update set name = excluded.name, a = excluded.a, b = excluded.b, ink = excluded.ink`, [p.heroId, slot, title, a, b, ink]);
  await sql(`insert into public.character_skills (character_id, skill_id, equipped) values ($1, $2, true) on conflict do nothing`, [p.heroId, slot]);
}
const fight = async (p) => (await sql(`select * from public.battles where character_id = $1 order by started_at desc, id desc limit 1`, [p.heroId]))[0];
const put = (p, q, v = []) => sql(`update public.battles set ${q} where character_id = $1 and status = 'active'`, [p.heroId, ...v]);
const PLAIN = { monster_hp: BIG, monster_max_hp: BIG, monster_atk: 0, distance: 0, m_reach: 1, swings_left: 1, swings_total: 1, monster_heavy: null, mana: 500, max_mana: 900, hero_hp: 4000, hero_max_hp: 4000, shield: 0, m_state: '{}', m_weak_turns: 0, m_res: '{}', pets: '[]',
  stunned: true, skill_cds: '{}', guarding: false, dot_turns: 0, dot_dmg: 0, dmg_dealt: 0, log: '[]' };
const PEN = ['n', 'rd', 'ut', 'us', 'ur', 'um', 'x', 'rg'];
/** A foe right in front of you that does not die and does nothing on its own; `c`: what the sentence looks like; `on`: what lies on the foe. */
async function again(p, c = {}, over = {}, on = []) {
  const o = { ...PLAIN, ...over }, k = Object.keys(o);
  await sql(`update public.battles set ${k.map((x, i) => `${x} = $${i + 4}`).join(', ')}, hero = hero || '{"dodge": 0, "block": 0, "thorns": 0, "regen": 0, "crit": 0, "double": 0, "heal_pow": 0, "mregen": 0, "cdr": 0, "def": 0}',
    h_state = jsonb_set(h_state - 'an' - 'bleed' - 'burn' - 'poison' - 'buffs' - 'ctr', '{cm}', (h_state -> 'cm') - $2::text[] || $3::jsonb) where character_id = $1 and status = 'active'`,
    [p.heroId, PEN, JSON.stringify({ n: 0, ...c }), ...Object.values(o)]);
  if (on.length) await put(p, `m_state = jsonb_build_object('cs', (select jsonb_object_agg(s, jsonb_build_object('t', turn + 3, 'by', character_id::text)) from unnest($2::text[]) s))`, [on]);
  return fight(p);
}
async function solo(p, ...rest) {
  await p.moveTo('mossy_hollow');
  await p.call('start_fight', { p_monster: 'bramble_wolf' });
  return again(p, ...rest);
}
const act = (p, a) => p.call('fight_action', { p_action: a });
const use = (p, id) => act(p, `skill:${id}`);
const count = (b, k) => b.log.filter((l) => l.k === k).length;
const cm = (b) => b.h_state.cm;
const states = (b) => Object.keys(b.m_state.cs ?? {}).sort();
const dealt = (b) => BIG - b.monster_hp;
const near = (a, b, t, why) => assert.ok(Math.abs(a / b - 1) <= t, `${why ?? ''} ${a} ${b}`);
const J = JSON.stringify;
const row = async (p, slot = 'wr_1') => (await sql(`select (x).* from (select public.skill_written($1, s, $3) x from public.skills s where s.id = $2) q`, [p.heroId, slot, (await p.hero()).level]))[0];
const TYPES = ['physical', 'fire', 'frost', 'lightning', 'poison', 'shadow', 'arcane'];

test('the class is complete: twelve empty pages, 58 inks, two kit skills, two trees, a weapon in the shop, and nobody who teaches it', async () => {
  const mine = `(class = 'unwritten' or subclass in (select id from public.subclasses where class = 'unwritten'))`;
  const n = Object.fromEntries((await sql(`select scope, count(*)::int n from public.skills k where ${mine} group by 1`)).map((r) => [r.scope, r.n]));
  assert.deepEqual(n, { class: 10, role: 8, subclass: 40, kit: 2, page: 12 });
  assert.equal(await one(`select count(*)::int from public.skills k where ${mine} and scope in ('class', 'role', 'subclass') and not fx ? 'ink'`), 0);
  assert.equal(await one(`select count(*)::int from public.perks where class = 'branch' and req_role in ('rhymester', 'proofreader')`), 2 * 142);
  assert.deepEqual(await sql(`select name from public.skills group by name having count(*) > 1 and bool_or(class = 'unwritten')`), []);
  assert.deepEqual(await sql(`select name from public.skills k where ${mine} and cardinality(public.skill_tags(k)) = 0`), []);
  assert.deepEqual((await sql(`select id from public.page_words where m is not null order by sort`)).map((r) => r.id).sort(), [...TYPES, ...(await sql(`select id from public.grand_combos`)).map((r) => r.id)].sort(), 'every page of the book says something');
  assert.equal(await one(`select count(*)::int from public.quests where reward_class = 'unwritten'`), 0, 'no trainer gives it to you');
  assert.equal(await one(`select count(*)::int from public.city_spots a where a.npc = 'bard' and not exists (select 1 from public.city_spots b where b.city = a.city and b.npc = 'unwritten')`), 0);
  assert.equal(await one(`select count(*)::int from public.shop_stock where item_id like 'shop\\_quill%'`), 15);
  assert.deepEqual(await sql(`select distinct t.armor_type from public.item_templates t where t.id like 'shop\\_paperhat%'`), [{ armor_type: 'robe' }]);
  assert.deepEqual(await sql(`select id from public.combos where id = any(public.page_first()) order by id`), ['bleeding_physical', 'burning_frost', 'chilled_fire', 'offbalance_physical'].map((id) => ({ id })));
});

test('the desk: two pages of the Combo book, an ink and a title make a skill', async () => {
  const p = await pen('Writeruw', { level: 24, book: ['cursed_fire', 'black_sun'], inks: ['black_ink', 'red_ink'] });
  const w = (slot, a, b, ink = null, name = 'A Fine Mess') => p.call('write_skill', { p_slot: slot, p_a: a, p_b: b, p_ink: ink, p_name: name });
  await w('wr_1', 'burning_frost', 'cursed_fire');
  let s = await row(p); assert.deepEqual([s.name, s.dmg_type, s.kind, s.fx.reads, s.fx.opens, s.fx.great, s.cooldown], ['A Fine Mess', 'fire', 'magic', 'burning', 'cursed', undefined, 5]);
  assert.equal(Number(s.weak_pct), 0.18, 'how it strikes comes from the element of the first page'); assert.equal(s.mana, 28); near(Number(s.mult), 1.35 * (0.86 + 0.0105 * 24), 0.001);
  const state = await p.call('get_my_state'), W = state.written;
  assert.deepEqual([W.pages.wr_1, W.great, Object.keys(W.known).sort(), W.known.chilled_fire], [{ name: 'A Fine Mess', a: 'burning_frost', b: 'cursed_fire', ink: null }, 0, ['black_sun', 'bleeding_physical', 'burning_frost', 'chilled_fire', 'cursed_fire', 'offbalance_physical'], 'Meltdown']);
  assert.deepEqual([W.rows.length, W.rows[0].id, W.rows[0].name, W.rows[0].fx.reads], [1, 'wr_1', 'A Fine Mess', 'burning']);
  assert.equal(await one(`select equipped from public.character_skills where character_id = $1 and skill_id = 'wr_1'`, [p.heroId]), true, 'a free slot takes it at once');
  // What cannot be written.
  for (const [a, re] of [[['wr_2', 'burning_frost', 'burning_frost'], /joined to itself/], [['wr_2', 'black_sun', 'burning_frost'], /only be the second page/], [['wr_2', 'burning_frost', 'black_sun'], /from level 25/],
    [['wr_2', 'burning_frost', 'cursed_fire'], /already, on another page/], [['wr_2', 'burning_frost', 'marked_fire'], /not in your Combo book/], [['wr_2', 'chilled_fire', 'burning_frost', 'gold_ink'], /do not have this ink/], [['wr_9', 'chilled_fire', 'burning_frost'], /opens at level 28/],
    [['heavy_blow', 'chilled_fire', 'burning_frost'], /no such page/], [['wr_2', 'chilled_fire', 'burning_frost', null, 'Ab'], /3 to 24 letters/], [['wr_2', 'chilled_fire', 'burning_frost', null, '<b>Loud</b>'], /3 to 24 letters/], [['wr_2', 'chilled_fire', 'burning_frost', null, 'Two  gaps'], /3 to 24 letters/],
    [['wr_2', 'chilled_fire', 'burning_frost', null, 'A title that is much too long'], /3 to 24 letters/], [['wr_2', 'chilled_fire', 'burning_frost', null, 'a fine mess'], /this title already/]]) await assert.rejects(w(...a), re, J(a));
  await w('wr_2', 'chilled_fire', 'burning_frost', 'black_ink', '  Їжак у тумані, частина 2  '); s = await row(p, 'wr_2'); assert.equal(s.name, 'Їжак у тумані, частина 2'); near(Number(s.mult), 1.25 * 1.112 * 1.15, 0.001); assert.equal(Number(s.dot_pct), 0.3);
  await w('wr_3', 'bleeding_physical', 'chilled_fire', null, ''); assert.equal((await row(p, 'wr_3')).name, 'Third Draft', 'without a title it is a draft');
  // One ink, one skill: it goes where it was asked last.
  await w('wr_3', 'bleeding_physical', 'chilled_fire', 'black_ink', 'Third'); assert.deepEqual((await sql(`select skill_id, ink from public.hero_pages where character_id = $1 order by 1`, [p.heroId])).map((r) => r.ink), [null, null, 'black_ink']);
  // Great Works: one from level 25, two from level 45.
  await sql(`update public.characters set level = 25 where id = $1`, [p.heroId]); await w('wr_4', 'burning_frost', 'black_sun', null, 'The Sun, a Review'); s = await row(p, 'wr_4');
  assert.deepEqual([s.fx.great, s.fx.reads, s.fx.opens, opens(s), s.dmg_type, s.cooldown, Number(s.heal_pct)], ['black_sun', 'burning', '', null, 'shadow', 8, 0.18]); assert.equal(s.mana, Math.round((10 + 0.75 * 25) * 1.6));
  await assert.rejects(w('wr_5', 'chilled_fire', 'black_sun', null, 'Again'), /no room for one more Great Work/); await w('wr_4', 'chilled_fire', 'black_sun', null, 'The Sun, a Review');
  await sql(`update public.characters set level = 45 where id = $1`, [p.heroId]); await w('wr_5', 'burning_frost', 'black_sun', null, 'Again');
  // What would come of it: the same row as the one that is written.
  const look = (...a) => p.call('desk_preview', { p_slot: a[0], p_a: a[1], p_b: a[2], p_ink: a[3] ?? null }); let v = await look('wr_1', 'burning_frost', 'cursed_fire', 'red_ink'); await w('wr_1', 'burning_frost', 'cursed_fire', 'red_ink', 'Red'); s = await row(p);
  for (const k of ['mult', 'mana', 'cooldown', 'dot_pct', 'dot_turns', 'weak_pct', 'dmg_type', 'description']) assert.equal(String(v.row[k]), String(s[k]), k); assert.deepEqual(v.row.fx, s.fx); assert.deepEqual([Number(s.dot_pct), s.dot_turns], [0.2, 3]);
  assert.deepEqual(await look('wr_2', 'burning_frost', 'marked_fire'), { no: 'unknown' }); v = await look('wr_2', 'burning_frost', 'cursed_fire'); assert.deepEqual([v.no, v.row.fx.reads], ['twice', 'burning']); v = await look('wr_6', 'bleeding_physical', 'black_sun'); assert.equal(v.no, 'great_full');
  // Crossed out: the page is empty, the skill is gone, and "write the rest" fills what is empty.
  await p.call('cross_out', { p_slot: 'wr_1' }); s = await row(p); assert.deepEqual([s.name, Number(s.mult), s.fx], ['Page 1', 0, { page: 1 }]); assert.equal(await one(`select count(*)::int from public.character_skills where character_id = $1 and skill_id = 'wr_1'`, [p.heroId]), 0);
  await p.call('cross_out', { p_slot: 'heavy_blow' }); assert.equal(await one(`select count(*)::int from public.character_skills where character_id = $1 and skill_id = 'heavy_blow'`, [p.heroId]), 1, 'only pages');
  await p.call('desk_fill'); assert.equal(await one(`select count(*)::int from public.hero_pages where character_id = $1`, [p.heroId]), 11, 'the pages up to level 45'); await assert.rejects(p.call('desk_fill'), /no empty page/);
  const all = await sql(`select (public.skill_written($1, s, 45)).* from public.skills s join public.hero_pages h on h.skill_id = s.id where h.character_id = $1 order by s.sort`, [p.heroId]); for (const x of all) assert.ok(Number(x.mult) > 0.3 && x.fx.reads && x.tags.length, J(x)); assert.equal(new Set(all.map((x) => x.name)).size, all.length);
  // Not in a fight, not for other classes, and inks are not skills that can be used.
  await assert.rejects(p.call('equip_skill', { p_skill: 'black_ink', p_equip: true }), /goes into a skill that you write/); await assert.rejects(p.call('learn_skill', { p_skill: 'wr_12' }), /Nobody can teach you/);
  await solo(p); await assert.rejects(w('wr_1', 'chilled_fire', 'cursed_fire'), /fight first/); await assert.rejects(p.call('cross_out', { p_slot: 'wr_2' }), /fight first/);
  const o = await Player.create('Otheruw'); await assert.rejects(o.call('write_skill', { p_slot: 'wr_1', p_a: 'chilled_fire', p_b: 'burning_frost', p_ink: null, p_name: 'Nice try' }), /Only an Unwritten/); assert.equal(await o.call('desk_preview', { p_slot: 'wr_1', p_a: 'chilled_fire', p_b: 'burning_frost', p_ink: null }), null);
  assert.equal((await o.call('get_my_state')).written, null);
});

test('inks: learned with skill points, never in a slot; each one changes the skill it is in', async () => {
  const p = await pen('Inkeruw', { level: 70, role: 'rhymester', spec: 'nonsensist' });
  await sql(`update public.characters set location = 'hearthmoor' where id = $1`, [p.heroId]);
  await p.call('learn_skill', { p_skill: 'black_ink' }); assert.equal(await one(`select equipped from public.character_skills where character_id = $1 and skill_id = 'black_ink'`, [p.heroId]), false);
  const base = await (async () => { await write(p, 'wr_1', 'burning_frost', 'cursed_fire'); return row(p); })();
  const inks = await sql(`select id, name, fx -> 'ink' ink, class, role, subclass, min_level from public.skills where fx ? 'ink' order by id`); assert.equal(inks.length, 58);
  for (const i of inks) {
    const q = i.ink, want = { ...base, mult: Number(base.mult) };
    const [s] = await sql(`select (public.page_skill(s, 'burning_frost', 'cursed_fire', $1::jsonb, 'X', 70)).* from public.skills s where s.id = 'wr_1'`, [J(q)]);
    want.mult *= 1 + (q.dmg ?? 0); let hits = 1; if (q.hits) { hits = q.hits[0]; want.mult *= (1 + q.hits[1]) / hits; }
    near(Number(s.mult), want.mult, 0.002, i.id); assert.equal(s.hits, hits, i.id); assert.equal(s.cooldown, Math.max(2, 5 + (q.cd ?? 0)), i.id); assert.equal(s.stun, !!q.stun); assert.equal(s.crit, !!q.crit);
    assert.deepEqual([Number(s.heal_pct), Number(s.shield_pct), Number(s.drain_pct), Number(s.mana_pct)], [q.heal ?? 0, q.shield ?? 0, q.drain ?? 0, q.mana ?? 0], i.id);
    assert.equal(s.fx.reads, q.any ? '*' : 'burning', i.id); assert.equal(s.fx.opens, q.opens ?? 'cursed', i.id); near(Number(s.weak_pct), 0.18 + (q.weak?.[0] ?? 0), 0.001, i.id);
    for (const k of ['pierce', 'mark', 'seal', 'counter', 'cleanse', 'luck', 'held', 'thread', 'rhymes', 'word', 'stain', 'voids']) assert.deepEqual(s.fx[k], q[k], `${i.id} ${k}`);
    if (q.exec) { assert.equal(Number(s.exec_below), q.exec[0]); near(Number(s.exec_mult), Number(s.mult) * q.exec[1], 0.01); } if (q.hp) assert.equal(s.fx.hp_cost, q.hp);
  }
  // An ink of a specialization that is not yours any more has dried out.
  await sql(`insert into public.character_skills (character_id, skill_id, equipped) values ($1, 'a_splash_of_something', false)`, [p.heroId]); await write(p, 'wr_1', 'burning_frost', 'cursed_fire', 'a_splash_of_something'); assert.deepEqual((await row(p)).fx.luck, [0.7, 1.7]);
  await sql(`update public.characters set subclass = 'lullabist' where id = $1`, [p.heroId]); assert.equal((await row(p)).fx.luck, undefined);
});

test('a written skill reads what lies on the foe, leaves something else behind, and the sentence grows', async () => {
  const p = await pen('Sentenceuw', { pages: [['wr_1', 'burning_physical', 'chilled_frost'], ['wr_2', 'chilled_physical', 'burning_fire'], ['wr_3', 'cursed_physical', 'marked_arcane']] });
  await solo(p); let b = await again(p); assert.deepEqual([cm(b).k, cm(b).c, cm(b).uw], ['page', 'unwritten', 1]);
  // Nothing there: the sentence begins, the state is left. Then each one reads what the one before it left.
  b = await use(p, 'wr_1'); assert.deepEqual([cm(b).n, states(b), cm(b).us, count(b, 'l_combo'), cm(b).rd ?? null], [1, ['chilled'], 'wr_1', 0, null]);
  await put(p, `swings_left = 1, stunned = true`); b = await use(p, 'wr_2'); assert.deepEqual([cm(b).n, states(b), count(b, 'l_combo')], [2, ['burning'], 1]);
  await put(p, `swings_left = 1, stunned = true, skill_cds = '{}'`); b = await use(p, 'wr_1'); assert.deepEqual([cm(b).n, states(b), count(b, 'l_combo')], [3, ['chilled'], 2]);
  await put(p, `swings_left = 1, stunned = true, skill_cds = '{}'`); b = await use(p, 'wr_3'); assert.deepEqual([cm(b).n, states(b)], [1, ['chilled', 'marked']], 'it found nothing to read: a new sentence');
  // It reads its own state and no other, on both sides alike.
  const r1 = await row(p, 'wr_1'), r3 = await row(p, 'wr_3');
  for (const [s, cs, want] of [[r1, { burning: { t: 9 } }, 'burning'], [r1, { burning: { t: 3 } }, null], [r1, { chilled: { t: 9 } }, null], [r3, { cursed: { t: 6 }, marked: { t: 5 } }, 'cursed'], [{ ...r1, fx: { ...r1.fx, reads: '*' } }, { marked: { t: 8 }, chilled: { t: 6 } }, 'chilled'], [{ ...r1, fx: { ...r1.fx, reads: '*' } }, {}, null]]) {
    assert.equal(closes(cs, s, 5), want); assert.equal(await one(`select public.combo_closes($1::jsonb, jsonb_populate_record(null::public.skills, $2::jsonb), 5)`, [J(cs), J(s)]), want);
  }
  // The arithmetic is the same on both sides.
  const great = { ...r1, fx: { ...r1.fx, great: 'black_sun' } }, held = { ...r1, fx: { ...r1.fx, held: 0.08 } }, x = { 'words:dmg': 0.01, 'great:dmg': 0.03, 'rhyme:dmg': 0.1, 'read:dmg': 0.12, 'blank:dmg': 0.2 };
  for (const c of [{ n: 0 }, { n: 3 }, { n: 5, x }, { n: 2, k: 'verse', ut: 'frost', x }, { n: 2, k: 'verse', ut: 'fire' }]) for (const s of [r1, great, held]) for (const rd of [true, false]) {
    const full = { k: 'page', c: 'unwritten', uw: 1, ...c }, m = Number(await one(`select public.verse_gain($1::jsonb, jsonb_populate_record(null::public.skills, $2::jsonb), $3)`, [J(full), J(s), rd]));
    near(m, 1 + (verseNote(full, s, rd)?.all ?? 0) / 100, 0.006, J([c, rd]));
  }
  assert.deepEqual([wordPct({ x }), greatPct({ x }), wordTop({ x: { 'words:max': 1 } })], [6, 15, 6]); assert.equal(await one(`select public.cm_top('{"k": "page", "x": {"words:max": 1}}')`), 6);
  // Words are damage, and five of them are a whole sentence.
  const sum = {}; for (const n of [0, 5]) { sum[n] = 0; for (let i = 0; i < 8; i++) { await again(p, { n }); b = await use(p, 'wr_1'); sum[n] += dealt(b); } } near(sum[5] / sum[0], 1.25, 0.12, J(sum));
  await again(p, { n: 5 }, {}, ['burning']); b = await use(p, 'wr_1'); assert.equal(cm(b).n, 5);
  // A blow that misses says nothing. What the branches change.
  await again(p, { n: 2 }, {}, ['burning']); b = await act(p, 'attack'); assert.equal(cm(b).n, 2, 'an attack does not touch the sentence');
  await again(p, { n: 2, x: { 'words:heal': 0.02 } }, { hero_hp: 1000 }, ['burning']); b = await use(p, 'wr_1'); assert.equal(b.hero_hp, 1080);
  const [{ c }] = await sql(`select public.cm_tuned(public.cm_new('unwritten', 'rhymester'), '{"words:start": 1, "rhyme:dmg": 0.05}') c`); assert.deepEqual([c.k, c.n, c.x['rhyme:dmg']], ['verse', 1, 0.05]);
  // Threads, words and the ink that reads everything.
  await sql(`insert into public.character_skills (character_id, skill_id, equipped) values ($1, 'between_the_lines', false)`, [p.heroId]); await sql(`update public.hero_pages set ink = 'between_the_lines' where character_id = $1 and skill_id = 'wr_3'`, [p.heroId]);
  await again(p, { n: 2 }, {}, ['poisoned']); b = await use(p, 'wr_3'); assert.deepEqual([cm(b).n, states(b)], [3, ['marked']]);
  await assert.rejects(use(p, 'wr_7'), /not equipped/);
});

test('a Great Work takes the whole sentence and leaves nothing behind', async () => {
  const p = await pen('Greatuw', { pages: [['wr_1', 'burning_physical', 'the_unmaking'], ['wr_2', 'burning_physical', 'mountainfall'], ['wr_3', 'chilled_physical', 'the_pale_rider']] });
  await solo(p); const sum = {};
  for (const n of [0, 5]) { sum[n] = 0; for (let i = 0; i < 8; i++) { await again(p, { n }); const b = await use(p, 'wr_1'); sum[n] += dealt(b); assert.deepEqual([cm(b).n, states(b), cm(b).us ?? null], [0, [], null]); } } near(sum[5] / sum[0], 1.6, 0.14, J(sum));
  let b = await again(p, { n: 4 }, {}, ['burning']); b = await use(p, 'wr_1'); assert.deepEqual([states(b), count(b, 'l_combo'), cm(b).n], [[], 1, 0]); assert.ok(b.log.some((l) => /whole sentence with it: 4 Words/.test(l.x ?? J(l))), J(b.log)); assert.ok(b.skill_cds.wr_1 >= 7);
  await again(p, {}, {}, ['burning']); b = await use(p, 'wr_2'); assert.ok(b.stunned || b.monster_hp < BIG);
  const lo = {}; for (const hp of [BIG, BIG * 0.3]) { lo[hp] = 0; for (let i = 0; i < 6; i++) { await again(p, {}, { monster_hp: hp }); b = await use(p, 'wr_3'); lo[hp] += hp - b.monster_hp; } } near(lo[BIG * 0.3] / lo[BIG], 1.8, 0.2, J(lo));
});

test('Rewrite: the state on the foe becomes another one, for no turn, every three turns', async () => {
  const p = await pen('Rewriteruw', { pages: [['wr_1', 'burning_physical', 'chilled_frost']] });
  await solo(p); let b = await again(p, {}, {}, ['cursed']); const t = b.turn;
  b = await act(p, 'rewrite:burning'); assert.deepEqual([b.turn, b.swings_left, states(b), cm(b).ur, count(b, 'l_page_rewrite')], [t, 1, ['burning'], t, 1]);
  assert.deepEqual([rewriteIn(cm(b), t), rewriteRefuse(cm(b), b.m_state.cs, 'cursed', t), rewriteRefuse(cm(b), b.m_state.cs, 'cursed', t + 3)], [3, 'wet', null]); await assert.rejects(act(p, 'rewrite:cursed'), /still wet/);
  b = await use(p, 'wr_1'); assert.deepEqual([cm(b).n, states(b)], [1, ['chilled']]);
  await again(p); await assert.rejects(act(p, 'rewrite:burning'), /nothing on the foe/); await again(p, {}, {}, ['burning']); await assert.rejects(act(p, 'rewrite:burning'), /says already/); for (const x of ['rewrite:', 'rewrite:nonsense']) await assert.rejects(act(p, x), /Unknown action/);
  await again(p, { ur: t - 2, x: { 'rewrite:soon': 1 } }, { turn: t }, ['burning']); b = await act(p, 'rewrite:marked'); assert.deepEqual(states(b), ['marked']); assert.equal(rewriteIn({ ur: 5, x: { 'rewrite:soon': 1 } }, 6), 1);
  // The oldest of them is written over; the other one stays.
  await again(p, {}, {}, ['cursed', 'poisoned']); await put(p, `m_state = jsonb_set(m_state, '{cs,poisoned,t}', to_jsonb(turn + 1))`); b = await act(p, 'rewrite:burning'); assert.deepEqual(states(b), ['burning', 'cursed']);
  const o = await Player.create('Nobodyuw'); await o.moveTo('mossy_hollow'); await o.call('start_fight', { p_monster: 'bramble_wolf' }); for (const a of ['rewrite:burning', 'skill:refrain', 'skill:strike_it_out']) await assert.rejects(act(o, a), /Unknown action|not equipped/);
});

test('a Rhymester: the same element twice rhymes, and the Refrain sings the last skill once more', async () => {
  const p = await pen('Rhymeruw', { role: 'rhymester', spec: 'nonsensist', inks: ['a_splash_of_something'], pages: [['wr_1', 'burning_physical', 'chilled_fire'], ['wr_2', 'cursed_physical', 'marked_fire'], ['wr_3', 'chilled_physical', 'burning_frost'], ['wr_4', 'marked_physical', 'the_long_burn'], ['wr_5', 'poisoned_physical', 'offbalance_arcane', 'a_splash_of_something']] });
  await solo(p); const next = () => put(p, `swings_left = 1, stunned = true, skill_cds = '{}', distance = 0`), rhymed = (b) => b.log.filter((l) => /It rhymes/.test(J(l))).length;
  let b = await again(p); b = await use(p, 'wr_1'); assert.deepEqual([cm(b).ut, rhymed(b)], ['fire', 0]); assert.ok(rhymes(cm(b), await row(p, 'wr_2')) && !rhymes(cm(b), await row(p, 'wr_3')));
  await next(); b = await use(p, 'wr_2'); assert.deepEqual([cm(b).ut ?? null, rhymed(b)], [null, 1], 'a pair is a pair'); await next(); b = await use(p, 'wr_1'); assert.deepEqual([cm(b).ut, rhymed(b)], ['fire', 1]); await next(); b = await use(p, 'wr_3'); assert.deepEqual([cm(b).ut, rhymed(b)], ['frost', 1]);
  const sum = {}; for (const ut of ['frost', 'fire']) { sum[ut] = 0; for (let i = 0; i < 8; i++) { await again(p, { ut }); b = await use(p, 'wr_1'); sum[ut] += dealt(b); } } near(sum.fire / sum.frost, 1.25, 0.12, J(sum)); assert.equal(rhymePct({ x: { 'rhyme:dmg': 0.1 } }), 35);
  // The Refrain: no turn, no mana, a part of the last written skill, and it rhymes.
  await again(p); await assert.rejects(act(p, 'skill:refrain'), /First use a skill that you wrote/);
  await again(p, { n: 1, us: 'wr_1' }, { mana: 0 }, ['burning']); const t = (await fight(p)).turn; b = await act(p, 'skill:refrain'); assert.deepEqual([b.turn, b.swings_left, b.mana, states(b), cm(b).n, count(b, 'l_page_refrain'), b.skill_cds.refrain, b.skill_cds.wr_1 ?? 0, rhymed(b)], [t, 1, 0, ['chilled'], 2, 1, 6, 0, 1]);
  await assert.rejects(act(p, 'skill:refrain'), /ready in/);
  const r = { full: 0, part: 0 }; for (let i = 0; i < 10; i++) { await again(p, { us: 'wr_1' }); b = await act(p, 'skill:refrain'); r.part += dealt(b); await again(p, { us: 'wr_1', ut: 'fire' }); b = await use(p, 'wr_1'); r.full += dealt(b); } near(r.part / r.full, 0.6, 0.12, J(r)); assert.equal(refrainPct({ x: { 'refrain:dmg': 0.1 } }), 70);
  // A Great Work and an attack are not what the Refrain sings; ink that runs where it likes.
  await again(p, { us: 'wr_1', n: 2 }); b = await use(p, 'wr_4'); assert.equal(cm(b).us, 'wr_1'); await again(p); b = await use(p, 'wr_5'); assert.ok(b.log.some((l) => /runs where it likes/.test(J(l))));
  const y = await pen('Youngverse', { level: 9, role: 'rhymester' }); await solo(y); await assert.rejects(act(y, 'skill:refrain'), /not equipped/);
});

test('a Proofreader: every Word leaves a Correction on the foe, and one red line ends it', async () => {
  const p = await pen('Prooferuw', { role: 'proofreader', spec: 'censor', inks: ['red_pencil', 'the_whole_page'], pages: [['wr_1', 'burning_physical', 'chilled_frost'], ['wr_2', 'chilled_physical', 'burning_fire', 'red_pencil'], ['wr_3', 'cursed_physical', 'marked_arcane', 'the_whole_page']] });
  await solo(p); let b = await again(p); b = await use(p, 'wr_1'); assert.equal(cm(b).um ?? 0, 0, 'it read nothing');
  await again(p, {}, {}, ['burning']); b = await use(p, 'wr_1'); assert.equal(cm(b).um, 1); await again(p, { um: 1 }, {}, ['chilled']); b = await use(p, 'wr_2'); assert.equal(cm(b).um, 3, 'the red pencil adds one'); await again(p, { um: 5 }, {}, ['chilled']); b = await use(p, 'wr_2'); assert.equal(cm(b).um, 6);
  for (const c of [{ um: 0 }, { um: 4 }, { um: 6, x: { 'red:dmg': 0.01 } }]) { near(Number((await one(`select public.cm_hit($1::jsonb, '{}')`, [J({ k: 'proof', c: 'unwritten', uw: 1, ...c })])).m), 1 + redPct(c) / 100, 1e-6); near(Number(await one(`select public.cm_taken($1::jsonb)`, [J({ k: 'proof', c: 'unwritten', uw: 1, ...c })])), 1 - softPct(c) / 100, 1e-6); }
  const hurt = {}; for (const um of [0, 6]) { hurt[um] = 0; for (let i = 0; i < 12; i++) { await again(p, { um }, { monster_atk: 800, stunned: false }); b = await act(p, 'skip'); hurt[um] += 4000 - b.hero_hp; } } near(hurt[6] / hurt[0], 0.88, 0.09, J(hurt)); assert.equal(redTop({ x: { 'red:max': 2 } }), 8);
  // Strike It Out: no turn, and the foe forgets what it was about to do.
  await again(p, { um: 2 }); await assert.rejects(act(p, 'skill:strike_it_out'), /3 Corrections/);
  await again(p, { um: 4 }, { stunned: false, monster_atk: 3000 }); await put(p, `m_state = '{"next": {"k": "smash", "name": "Smash"}}'`); const t = (await fight(p)).turn; b = await act(p, 'skill:strike_it_out'); const atk = Number(b.hero.atk) * Number(b.hero.magic ?? 1);
  assert.deepEqual([b.turn, b.swings_left, cm(b).um ?? 0, b.m_state.next ?? null, b.m_state.cl, count(b, 'l_page_strike'), b.skill_cds.strike_it_out], [t, 1, 0, null, t, 1, 6]); near(dealt(b), (atk * strikePct({ um: 4 })) / 100, 0.35); b = await act(p, 'skip'); assert.equal(b.hero_hp, 4000, 'it does not strike this turn');
  // An ink of the Censor does that too.
  await again(p, {}, { stunned: false, monster_atk: 3000 }); await put(p, `m_state = '{"next": {"k": "smash", "name": "Smash"}}'`); b = await use(p, 'wr_3'); assert.deepEqual([b.m_state.next ?? null, count(b, 'l_page_voids'), b.hero_hp], [null, 1, 4000]);
});

test('Auto-Battle reads, rewrites, waits for a sentence before a Great Work, and uses the skills that take no turn', async () => {
  for (const role of ['rhymester', 'proofreader']) {
    const p = await pen(`Robotuw_${role.slice(0, 4)}`, { role, pages: [['wr_1', 'burning_physical', 'chilled_frost'], ['wr_2', 'chilled_physical', 'burning_fire'], ['wr_3', 'cursed_fire', 'marked_arcane'], ['wr_4', 'marked_frost', 'the_unmaking']] });
    await solo(p, {}, { monster_atk: 500, stunned: false }); await put(p, `mode = 'auto'`);
    const b = await fight(p), seen = {}; let last = 0, early = 0, words = 0;
    for (let i = 0; i < 50; i++) {
      const [{ r }] = await sql(`select to_jsonb(public.battle_act(b, public.battle_auto_pick(b, public.auto_style(b.character_id, b.monster_id)))) r from public.battles b where b.id = $1`, [b.id]);
      for (const l of r.log) { seen[l.k] = (seen[l.k] ?? 0) + 1; const m = /whole sentence with it: (\d)/.exec(J(l)); if (m) { seen.great = (seen.great ?? 0) + 1; if (Number(m[1]) < 3) early++; } }
      words = Math.max(words, r.h_state.cm.n);
      if (r.status !== 'active') break;
      last = r.turn;
      const q = { ...r, mana: 500, monster_hp: BIG, distance: 0, stunned: false, hero_hp: Math.max(r.hero_hp, 1500), log: [] };
      await sql(`update public.battles b set turn = r.turn, swings_left = r.swings_left, h_state = r.h_state, m_state = r.m_state, skill_cds = r.skill_cds, mana = r.mana, hero_hp = r.hero_hp, monster_hp = r.monster_hp, log = r.log, distance = 0, stunned = false, dot_turns = r.dot_turns, dot_dmg = r.dot_dmg, dot_type = r.dot_type
        from jsonb_populate_record(null::public.battles, $2::jsonb) r where b.id = $1`, [b.id, J(q)]);
    }
    assert.ok(last > 25, `${role} ${last}`); assert.equal(early, 0); assert.ok(words >= 4, `${role} ${words}`);
    for (const k of ['l_combo', 'l_page_rewrite', 'great', role === 'rhymester' ? 'l_page_refrain' : 'l_page_strike']) assert.ok(seen[k], `${role} ${k} ${J(seen)}`);
  }
});

test('the ring: the same rules, and the other side can read what stands on it', async () => {
  const pages = [['wr_1', 'burning_physical', 'chilled_frost'], ['wr_2', 'chilled_physical', 'burning_fire'], ['wr_3', 'cursed_physical', 'black_sun']];
  const a = await pen('Ringverse', { role: 'rhymester', pages }), c = await pen('Ringproof', { role: 'proofreader', pages });
  const [{ f }] = await sql(`select jsonb_build_array(public.pvp_fighter_live($1, 'a'), public.pvp_fighter_live($2, 'b')) f`, [a.heroId, c.heroId]);
  assert.deepEqual([f[0].cm.k, f[1].cm.k, f[0].cm.uw, f[0].cm.n], ['verse', 'proof', 1, 0]);
  const plain = { hp: 50000, max: 100000, mana: 300, mmax: 600, atk: 2000, dodge: 0, block: 0, crit: 0, swings: 1, swings_total: 1, cds: {}, pets: [], shield: 0, dealt: 0, healpow: 0, regen: 0, dots: [], an: null, stun: 0, def: 0, res: {}, cs: {}, mend: 0, parry: 0, luck: 0 };
  const st = (cx = {}, cy = {}, x = {}, y = {}, more = {}) => ({ f: [{ ...f[0], ...plain, cm: { ...f[0].cm, ...cx }, ...x }, { ...f[1], ...plain, cm: { ...f[1].cm, ...cy }, ...y }], order: [0, 1], pos: 0, round: 5, actor: 0, distance: 0, ...more });
  const [{ id }] = await sql(`insert into public.pvp_fights (location, challenger, target, side_a, side_b, kind, stake, status, live, started_at, state, log)
    values ((select location from public.characters where id = $1), $1, $2, array[$1::uuid], array[$2::uuid], 'duel', 0, 'active', true, now(), $3::jsonb, '[]') returning id`, [a.heroId, c.heroId, J(st())]);
  const P = `jsonb_populate_record(p, jsonb_build_object('state', $2::jsonb))`;
  const run = async (state, call) => (await sql(`select (x).state st, (x).log log, (x).status from (select ${call} x from public.pvp_fights p where p.id = $1) q`, [id, J(state)]))[0];
  const go = (state, who, deed) => run(state, `public.pvp_do(${P}, ${who}, '${deed}', ${1 - who})`);
  const fails = async (state, who, deed, re) => { await db.query('savepoint s'); await assert.rejects(go(state, who, deed), re); await db.query('rollback to savepoint s'); };
  const on = (s) => ({ cs: { [s]: { t: 8, by: 'x' } } });
  let r = await go(st(), 0, 'skill:wr_1'); assert.deepEqual([r.st.f[0].cm.n, Object.keys(r.st.f[1].cs), r.st.f[0].cm.us], [1, ['chilled'], 'wr_1']);
  r = await go(st({ n: 2 }, {}, {}, on('burning')), 0, 'skill:wr_1'); assert.deepEqual([r.st.f[0].cm.n, Object.keys(r.st.f[1].cs), r.st.f[0].cm.rd ?? null], [3, ['chilled'], null]); assert.match(J(r.log), /Combo/);
  r = await go(st({ n: 4 }, {}, {}, on('cursed')), 0, 'skill:wr_3'); assert.deepEqual([r.st.f[0].cm.n, Object.keys(r.st.f[1].cs)], [0, []]); assert.match(J(r.log), /whole sentence with it: 4 Words/);
  // Rewrite.
  r = await go(st({}, {}, {}, on('marked')), 0, 'rewrite:burning'); assert.deepEqual([Object.keys(r.st.f[1].cs), r.st.f[0].cm.ur, r.st.f[0].swings, r.st.actor], [['burning'], 5, 1, 0]); assert.match(J(r.log), /crosses out/);
  await fails(st({ ur: 3 }, {}, {}, on('marked')), 0, 'rewrite:burning', /still wet/); await fails(st(), 0, 'rewrite:burning', /nothing on the foe/);
  // Rhyme and Refrain.
  const sum = {}; for (const ut of ['fire', 'frost']) { sum[ut] = 0; for (let i = 0; i < 12; i++) { r = await go(st({ ut }), 0, 'skill:wr_1'); sum[ut] += 50000 - r.st.f[1].hp; } } near(sum.frost / sum.fire, 1.25, 0.12, J(sum));
  await fails(st(), 0, 'skill:refrain', /First use a skill/); r = await go(st({ us: 'wr_1', n: 1 }, {}, {}, on('burning')), 0, 'skill:refrain'); assert.deepEqual([r.st.f[0].cm.n, r.st.f[0].swings, r.st.f[0].mana, r.st.f[0].cds.refrain, r.st.actor], [2, 1, 300, 6, 0]); assert.ok(r.st.f[1].hp < 50000);
  // Corrections and the red line.
  const own = { actor: 1, pos: 1 }; r = await go(st({}, { um: 1 }, on('burning'), {}, own), 1, 'skill:wr_1'); assert.equal(r.st.f[1].cm.um, 2); await fails(st({}, { um: 2 }, {}, {}, own), 1, 'skill:strike_it_out', /3 Corrections/);
  r = await go(st({}, { um: 5 }, {}, {}, own), 1, 'skill:strike_it_out'); assert.deepEqual([r.st.f[1].cm.um ?? 0, r.st.f[1].swings, r.st.f[1].cds.strike_it_out], [0, 1, 6]); assert.ok(r.st.f[0].hp < 50000 && Number(r.st.f[0].weak.p) > 0);
  // On instinct (a siege).
  r = await go(st({ us: 'wr_1' }, {}, { ai: true }, on('marked')), 0, 'skill:wr_1'); assert.match(J(r.log), /crosses out|all together now/);
  await sql(`delete from public.pvp_fights where id = $1`, [id]);
});

// ---- how it is found ---------------------------------------------------------------------------------------------
test('six different grand combos: the Combo book opens in the middle, where the pages are empty', async () => {
  const p = await Player.create('Finderuw'); await sql(`update public.characters set level = 40, class = 'warden' where id = $1`, [p.heroId]);
  const all = (await sql(`select id from public.grand_combos order by sort`)).map((r) => r.id), note = (x) => sql(`select public.combo_note($1, $2, null, 'Finderuw')`, [p.heroId, x]), secrets = () => one(`select secrets from public.characters where id = $1`, [p.heroId]);
  for (const x of all.slice(0, 5)) await note(x); await note(all[0]); await note('burning_frost'); assert.deepEqual(await secrets(), [], 'five are not enough, and a pair is no grand combo');
  await note(all[5]); assert.deepEqual(await secrets(), ['unwritten']); await note(all[6]); assert.deepEqual(await secrets(), ['unwritten']);
  assert.equal(await one(`select count(*)::int from public.chat_messages where body like 'Finderuw is the first hero of Thornvale to find a class that is on no list%'`), 1);
});

test('the crest in the middle of the tree: whoever takes it keeps the book and finds two drafts on the desk', async () => {
  const p = await Player.create('Crestuw'); await sql(`update public.characters set level = 30, class = 'warden', gold = 0, secrets = '{deathless,tidecaller}' where id = $1`, [p.heroId]);
  const take = () => p.call('take_crest', { p_perk: 'w_start_unwritten' });
  const see = async () => {
    await db.query('set local role authenticated'); await db.query(`select set_config('request.jwt.claim.sub', $1, true)`, [p.userId]);
    try { return [(await db.query(`select count(*)::int n from public.perks where start_class = 'unwritten' or req_start = 'unwritten' or req_role in ('rhymester', 'proofreader')`)).rows[0].n, (await db.query(`select count(*)::int n from public.skills where class = 'unwritten'`)).rows[0].n]; } finally { await db.query('reset role'); }
  };
  await sql(`insert into public.character_perks (character_id, perk_id, rank) values ($1, 'w_blank_2', 1)`, [p.heroId]); await assert.rejects(take(), /nothing here/);
  assert.deepEqual(await see(), [0, 0]); await sql(`update public.characters set secrets = '{deathless,tidecaller,unwritten}' where id = $1`, [p.heroId]); const b = await see(); assert.ok(b[0] > 190 && b[1] === 32, J(b));
  await take(); const h = await p.hero(); assert.deepEqual([h.class, h.subclass, h.gold], ['unwritten', null, 0]);
  assert.equal(await one(`select t.wtype from public.inventory i join public.item_templates t on t.id = i.item_id where i.character_id = $1 and i.equipped and t.slot = 'weapon'`, [p.heroId]), 'quill');
  assert.deepEqual((await sql(`select h.name, cs.equipped, s.ink from public.hero_pages h join public.character_skills cs on cs.character_id = h.character_id and cs.skill_id = h.skill_id join public.hero_pages s on s.character_id = h.character_id and s.skill_id = h.skill_id where h.character_id = $1 order by h.skill_id`, [p.heroId])),
    [{ name: 'First Draft', equipped: true, ink: 'black_ink' }, { name: 'Second Draft', equipped: true, ink: null }]);
  assert.equal(await one(`select equipped from public.character_skills where character_id = $1 and skill_id = 'black_ink'`, [p.heroId]), false); await assert.rejects(take(), /already/);
});
