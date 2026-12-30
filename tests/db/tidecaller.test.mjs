// v0.35.8: the Tidecaller. The tide and who calls it, the Swell, the things on the beach, the Moon and Spring Tide, the same in the ring; and the small golden fish.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql, db } from './helpers.mjs';
import { callIn, callRefuse, calmPct, ebbPct, findHeal, findPct, finds, fitsTide, healPct, highPct, lowPct, moonPct, moonTop, pocketPct, pocketTop, springLen, surgePct, swellTop, takes, tideLen, tideNote, turnIn, wavePct } from '../../src/lib/tides.ts';

useDb();

const BIG = 1000000;
const one = async (q, v = []) => Object.values((await sql(q, v))[0])[0];
async function wet(name, { level = 30, role = null, spec = null, skills = [], perks = [] } = {}) {
  const p = await Player.create(name);
  await sql(`update public.characters set class = 'tidecaller', role = $2, subclass = $3, level = $4, vit = 60, agi = 80, intellect = 60, gold = 100000 where id = $1`, [p.heroId, role, spec, level]);
  for (const s of skills) await sql(`insert into public.character_skills (character_id, skill_id, equipped) values ($1, $2, true)`, [p.heroId, s]);
  for (const s of perks) await sql(`insert into public.character_perks (character_id, perk_id, rank) values ($1, $2, 1)`, [p.heroId, s]);
  return p;
}
const FIVE = ['three_points', 'cold_feet', 'sea_air', 'everything_that_floats', 'the_seventh_wave'];
const fight = async (p) => (await sql(`select * from public.battles where character_id = $1 order by started_at desc, id desc limit 1`, [p.heroId]))[0];
const put = (p, q, v = []) => sql(`update public.battles set ${q} where character_id = $1 and status = 'active'`, [p.heroId, ...v]);
const PLAIN = { monster_hp: BIG, monster_max_hp: BIG, monster_atk: 0, distance: 0, m_reach: 1, swings_left: 1, swings_total: 1, monster_heavy: null, mana: 300, max_mana: 500, hero_hp: 4000, hero_max_hp: 4000, shield: 0, m_state: '{}', m_weak_turns: 0, m_res: '{}', pets: '[]',
  stunned: true, skill_cds: '{}', guarding: false, dot_turns: 0, dmg_dealt: 0 };
const WATER = ['wl', 'wc', 'bc', 'bt', 'pk', 'mo', 'st', 'x', 'rg'];
/** A foe right in front of you that does not die and does nothing on its own; `c`: how the water stands. */
async function again(p, c = {}, over = {}) {
  const o = { ...PLAIN, ...over }, k = Object.keys(o);
  await sql(`update public.battles set ${k.map((x, i) => `${x} = $${i + 4}`).join(', ')}, hero = hero || '{"dodge": 0, "block": 0, "thorns": 0, "regen": 0, "crit": 0, "double": 0, "heal_pow": 0, "mregen": 0, "cdr": 0, "def": 0}',
    h_state = jsonb_set(h_state - 'an' - 'bleed' - 'burn' - 'poison' - 'buffs', '{cm}', (h_state -> 'cm') - $2::text[] || $3::jsonb) where character_id = $1 and status = 'active'`,
    [p.heroId, WATER, JSON.stringify({ n: 0, wa: 'l', wl: 4, ...c }), ...Object.values(o)]);
  return fight(p);
}
async function solo(p, c = {}, over = {}) {
  await p.moveTo('mossy_hollow');
  await p.call('start_fight', { p_monster: 'bramble_wolf' });
  return again(p, c, over);
}
const act = (p, a) => p.call('fight_action', { p_action: a });
const use = (p, id) => act(p, `skill:${id}`);
const count = (b, k) => b.log.filter((l) => l.k === k).length;
const cm = (b) => b.h_state.cm;
const dealt = (b) => BIG - b.monster_hp;
const near = (a, b, t, why) => assert.ok(Math.abs(a / b - 1) <= t, `${why ?? ''} ${a} ${b}`);
const J = JSON.stringify;

test('the class is complete: skills, two kit skills, two trees, a weapon in the shop, and nobody who teaches it', async () => {
  const mine = `(class = 'tidecaller' or subclass in (select id from public.subclasses where class = 'tidecaller'))`;
  const n = Object.fromEntries((await sql(`select scope, count(*)::int n from public.skills k where ${mine} group by 1`)).map((r) => [r.scope, r.n]));
  assert.deepEqual(n, { class: 10, role: 8, subclass: 40, kit: 2 });
  assert.equal(await one(`select count(*)::int from public.perks where class = 'branch' and req_role in ('shorewalker', 'moonherd')`), 2 * 142);
  assert.deepEqual(await sql(`select name from public.skills group by name having count(*) > 1 and bool_or(class = 'tidecaller')`), []);
  const keys = (await sql(`select distinct jsonb_object_keys(fx) k from public.skills k where ${mine}`)).map((r) => r.k);
  for (const k of ['low', 'high', 'swell', 'lune', 'find', 'ebbs', 'pour', 'held', 'shoal', 'spring']) assert.ok(keys.includes(k), k);
  assert.deepEqual(await sql(`select name from public.skills k where ${mine} and cardinality(public.skill_tags(k)) = 0`), []);
  assert.equal(await one(`select count(*)::int from public.quests where reward_class = 'tidecaller'`), 0, 'no trainer gives it to you');
  assert.equal(await one(`select count(*)::int from public.city_spots a where a.npc = 'bard' and not exists (select 1 from public.city_spots b where b.city = a.city and b.npc = 'tidecaller')`), 0);
  assert.equal(await one(`select count(*)::int from public.shop_stock where item_id like 'shop\\_trident%'`), 15);
  assert.deepEqual(await sql(`select distinct t.armor_type from public.item_templates t where t.id like 'shop\\_souwester%'`), [{ armor_type: 'light' }]);
});

test('the tide turns by itself every four turns; what fits it hits harder and gathers Swell', async () => {
  const p = await wet('Tidal', { level: 70, skills: FIVE });
  await p.moveTo('mossy_hollow'); await p.call('start_fight', { p_monster: 'bramble_wolf' });
  let b = await fight(p); assert.deepEqual([cm(b).k, cm(b).c, cm(b).wa, cm(b).wl, cm(b).bc ?? null], ['tide', 'tidecaller', 'l', 4, null], 'low tide, and no beach without the Shorewalker');
  for (const [x, len] of [[{}, 4], [{ 'tide:long': 1 }, 5]]) {
    b = await again(p, { x, wl: len }); assert.deepEqual([tideLen(cm(b)), turnIn(cm(b))], [len, len]);
    for (let i = len - 1; i > 0; i--) { b = await act(p, 'skip'); await put(p, 'stunned = true'); assert.deepEqual([cm(b).wa, turnIn(cm(b))], ['l', i]); }
    b = await act(p, 'skip'); assert.deepEqual([cm(b).wa, cm(b).wl], ['h', len]);
    await again(p, { x, wa: 'h', wl: 1 }); b = await act(p, 'skip'); assert.deepEqual([cm(b).wa, cm(b).wl], ['l', len]);
  }
  // Blows and physical skills at low tide, spells at high tide.
  const hit = {};
  for (const [a, id] of [['blow', null], ['phys', 'three_points'], ['spell', 'cold_feet']]) for (const wa of ['l', 'h']) { hit[a + wa] = 0; let r; for (let i = 0; i < 6; i++) { r = await again(p, { wa }); b = id ? await use(p, id) : await act(p, 'attack'); hit[a + wa] += dealt(b); } hit[`${a}${wa}n`] = cm(b).n; assert.equal(!!hit[`${a}${wa}n`], fitsTide(cm(r), id ? (await sql(`select * from public.skills where id = $1`, [id]))[0] : null), `${a} ${wa}`); }
  assert.deepEqual([hit.blowln, hit.blowhn, hit.physln, hit.physhn, hit.spellln, hit.spellhn], [1, 0, 1, 0, 0, 1]);
  assert.ok(hit.physl > hit.physh * 1.02 && hit.spellh > hit.spelll * 1.02, J(hit));
  // The arithmetic is the same on both sides.
  const [three] = await sql(`select * from public.skills where id = 'three_points'`), [cold] = await sql(`select * from public.skills where id = 'cold_feet'`), [keel] = await sql(`select * from public.skills where id = 'something_under_the_keel'`), [salt] = await sql(`select * from public.skills where id = 'salt_in_the_wound'`);
  for (const c of [{ wa: 'l' }, { wa: 'h' }, { wa: 'h', st: 2 }, { wa: 'l', x: { 'tide:low': 0.12, 'tide:high': 0.1, 'tide:calm': 0.08 } }, { wa: 'h', x: { 'tide:low': 0.12, 'tide:high': 0.1, 'tide:calm': 0.08 } }]) {
    const full = { k: 'tide', c: 'tidecaller', n: 0, ...c };
    for (const s of [three, cold, keel, salt]) {
      const m = Number(await one(`select public.tide_gain($1::jsonb, (select k from public.skills k where id = $2))`, [J(full), s.id])), t = tideNote(full, s);
      const want = t ? (1 + t.dmg / 100) * (1 + t.n / 100 / (Number(s.mult) * s.hits)) : 1; near(m, want, 0.001, `${s.id} ${J(c)}`);
    }
    near(Number((await one(`select public.cm_hit($1::jsonb, '{}')`, [J(full)])).m), c.wa === 'l' || c.st ? 1 + lowPct(full) / 100 : 1, 1e-6);
    near(Number(await one(`select public.tide_calm($1::jsonb)`, [J(full)])), c.wa === 'h' ? 1 - calmPct(full) / 100 : 1, 1e-6);
    assert.equal(Math.round(100 * Number(await one(`select public.tide_heal($1::jsonb)`, [J(full)]))), c.wa === 'h' ? healPct(full) : 0);
  }
  assert.deepEqual([highPct({ x: { 'tide:high': 0.1 } }), swellTop({ x: { 'swell:cap': 1 } })], [30, 6]); assert.equal(await one(`select public.cm_top('{"k": "tide", "x": {"swell:cap": 1}}')`), 6);
  // Healing at high tide, and a foe that hits softer.
  const got = {}; for (const wa of ['l', 'h']) { await again(p, { wa }, { hero_hp: 1000 }); b = await use(p, 'sea_air'); got[wa] = b.hero_hp - 1000; assert.equal(cm(b).n, wa === 'h' ? 1 : 0); }
  near(got.h / got.l, 1.3, 0.02, J(got));
  const hurt = {}; for (const wa of ['l', 'h']) { let sum = 0; for (let i = 0; i < 12; i++) { await again(p, { wa }, { monster_atk: 800, stunned: false }); b = await act(p, 'skip'); sum += 4000 - b.hero_hp; } hurt[wa] = sum; }
  near(hurt.h / hurt.l, 0.9, 0.09, J(hurt));
});

test('Swell: a wave when the water comes in, health when it goes out, and then it is gone', async () => {
  const p = await wet('Swelly', { level: 70, skills: FIVE });
  await solo(p);
  // The water comes in.
  await again(p, { wl: 1, n: 4 }); let b = await act(p, 'skip'); const atk = Number(b.hero.atk);
  assert.deepEqual([cm(b).wa, cm(b).n, count(b, 'l_tide_in')], ['h', 0, 1]); assert.equal(wavePct({ n: 4 }), 100); assert.ok(dealt(b) > atk * 0.75 && dealt(b) < atk * 1.7, `${dealt(b)} ${atk}`);
  await again(p, { wl: 1, n: 0 }); b = await act(p, 'skip'); assert.equal(dealt(b), 0, 'no Swell, no wave');
  // It goes out: 3.5% of the health for each, and what burned and bled is washed off.
  await again(p, { wa: 'h', wl: 1, n: 4 }, { hero_hp: 2000 }); await put(p, `h_state = h_state || '{"bleed": {"t": 3, "d": 1}, "burn": {"t": 3, "d": 1}}'`);
  b = await act(p, 'skip'); assert.equal(ebbPct({ n: 4 }), 14); assert.deepEqual([cm(b).wa, cm(b).n, count(b, 'l_tide_heal'), b.h_state.bleed ?? null, b.h_state.burn ?? null], ['l', 0, 1, null, null]); near(b.hero_hp, 2560, 0.01);
  await again(p, { wa: 'h', wl: 1, n: 2, x: { 'ebb:heal': 0.02 } }, { hero_hp: 2000 }); b = await act(p, 'skip'); assert.equal(b.hero_hp, 2440); assert.equal(ebbPct({ n: 2, x: { 'ebb:heal': 0.02 } }), 11);
  // No more than five; the blow that takes all of it, and the one that only looks at it.
  await again(p, { n: 5 }); b = await act(p, 'attack'); assert.equal(cm(b).n, 5);
  const h = {}; for (const [id, wa] of [['everything_that_floats', 'l'], ['the_seventh_wave', 'h']]) for (const n of [0, 5]) { let sum = 0; for (let i = 0; i < 4; i++) { await again(p, { wa, n }); b = await use(p, id); sum += dealt(b); } h[id + n] = sum; if (n) assert.equal(cm(b).n, id === 'the_seventh_wave' ? 5 : 1, id); }
  near(h.everything_that_floats5 / h.everything_that_floats0, 1 + (0.35 * 5) / 1.6, 0.25, J(h)); near(h.the_seventh_wave5 / h.the_seventh_wave0, 1 + (0.15 * 5) / 1.95, 0.2, J(h));
  const [fl] = await sql(`select * from public.skills where id = 'everything_that_floats'`); assert.deepEqual(tideNote({ k: 'tide', c: 'tidecaller', wa: 'l', n: 2 }, fl), { fit: true, dmg: 20, n: 70, all: true });
  // A wave may end the fight.
  await again(p, { wl: 1, n: 5 }, { monster_hp: 5 }); b = await act(p, 'skip'); assert.equal(b.status, 'won');
});

test('calling the tide: no turn, every four turns', async () => {
  const p = await wet('Caller', { level: 70, skills: FIVE });
  await solo(p); await again(p, { n: 3 }); const t = (await fight(p)).turn;
  let b = await act(p, 'swap'); assert.deepEqual([b.turn, b.swings_left, cm(b).wa, cm(b).wl, cm(b).n, cm(b).wc, count(b, 'l_tide_call_in')], [t, 1, 'h', 4, 0, t, 1]); assert.ok(dealt(b) > 0);
  assert.deepEqual([callRefuse(cm(b), t), callIn(cm(b), t), callIn(cm(b), t + 3), callRefuse(cm(b), t + 4)], ['early', 4, 1, null]); await assert.rejects(act(p, 'swap'), /called twice in a row/);
  await again(p, { wa: 'h', wl: 3, n: 2, wc: t - 3 }, { hero_hp: 1000 }); await assert.rejects(act(p, 'swap'), /called twice/); await again(p, { wa: 'h', wl: 3, n: 2, wc: t - 4 }, { hero_hp: 1000 });
  b = await act(p, 'swap'); assert.deepEqual([cm(b).wa, b.hero_hp, count(b, 'l_tide_call_out')], ['l', 1280, 1]);
  assert.equal(callIn({ wc: 5, x: { 'tide:call': 1 } }, 6), 2); assert.equal(await one(`select public.tide_refuse('{"wa": "l", "wc": 5, "x": {"tide:call": 1}}', 8)`), null); assert.equal(await one(`select public.tide_refuse('{"wa": "l", "wc": 5, "x": {"tide:call": 1}}', 7)`), 'early');
  // A skill that turns the water, a skill that brings Swell.
  const q = await wet('Askingtc', { level: 70, skills: ['the_whole_sea_please', 'the_water_comes_back'] }); await solo(q);
  await again(q, { wa: 'h', n: 2 }, { hero_hp: 2000 }); b = await use(q, 'the_whole_sea_please'); assert.deepEqual([cm(b).wa, cm(b).n, count(b, 'l_tide_out')], ['l', 0, 1]); assert.ok(b.hero_hp >= 2420, 'the Swell of the spell itself counts too'); assert.equal(cm(b).wc, undefined);
  await again(q, { wa: 'h' }); b = await use(q, 'the_water_comes_back'); assert.equal(cm(b).n, 2); await again(q, { wa: 'l' }); b = await use(q, 'the_water_comes_back'); assert.equal(cm(b).n, 1);
  const o = await Player.create('Nobodytc'); await o.moveTo('mossy_hollow'); await o.call('start_fight', { p_monster: 'bramble_wolf' });
  for (const a of ['swap', 'take:anchor', 'skill:spring_tide']) await assert.rejects(act(o, a), /Unknown action|not equipped/);
});

test('a Shorewalker: two things lie there at low tide, one may be taken, and each of them does something else', async () => {
  const p = await wet('Comber', { level: 70, role: 'shorewalker', spec: 'castaway', skills: [...FIVE, 'look_what_i_found'] });
  await p.moveTo('mossy_hollow'); await p.call('start_fight', { p_monster: 'bramble_wolf' });
  let b = await fight(p); assert.deepEqual([cm(b).k, finds(cm(b)).length, takes(cm(b))], ['beach', 2, 1]);
  const take = async (id, c = {}, over = {}) => { await again(p, { bc: [id, id === 'boot' ? 'net' : 'boot'], bt: 1, ...c }, over); const t = (await fight(p)).turn; b = await act(p, `take:${id}`); assert.deepEqual([b.turn, b.swings_left, cm(b).pk, cm(b).bc ?? null, count(b, `l_take_${id}`) > 0], [t, 1, (c.pk ?? 0) + 1, null, true], id); return b; };
  await again(p, { bc: ['net'], bt: 1 }); await assert.rejects(act(p, 'take:anchor'), /does not lie on the beach/);
  b = await take('anchor'); const atk = Number(b.hero.atk); assert.ok(dealt(b) > atk * 0.9 && dealt(b) < atk * 1.9, `${dealt(b)}`); assert.equal(findPct({}, 'anchor'), 120);
  b = await take('boot'); assert.ok(dealt(b) > atk * 0.35 && dealt(b) < atk * 0.9); assert.equal(cm(b).n, 2);
  b = await take('barrel', {}, { hero_hp: 1000 }); assert.equal(b.hero_hp, 1600);
  b = await take('barrel', { x: { 'beach:heal': 0.04 } }, { hero_hp: 1000 }); assert.equal(b.hero_hp, 1760); assert.deepEqual([findPct({ x: { 'beach:heal': 0.04 } }, 'barrel'), findHeal({ x: { 'beach:heal': 0.04 } })], [19, 4]);
  b = await take('net', { x: { 'beach:heal': 0.04 } }, { hero_hp: 1000 }); assert.deepEqual([Number(b.m_weak_pct), b.m_weak_turns, b.hero_hp], [0.3, 2, 1160]);
  b = await take('chest', {}, { mana: 100 }); assert.equal(b.mana, 225);
  b = await take('bottle', {}, { skill_cds: J({ three_points: 3, cold_feet: 1, sea_steps_back: 5 }) }); assert.deepEqual([b.skill_cds.three_points, b.skill_cds.cold_feet, b.skill_cds.sea_steps_back], [1, 0, 5]);
  b = await take('powder'); assert.deepEqual([b.dot_turns, b.dot_type], [3, 'fire']); near(b.dot_dmg, atk * 0.4, 0.02);
  b = await take('powder', { x: { 'beach:dmg': 0.4 } }); near(b.dot_dmg, atk * 0.56, 0.02); assert.equal(findPct({ x: { 'beach:dmg': 0.4 } }, 'powder'), 56);
  // The bell: the announced blow is gone.
  await again(p, { bc: ['bell'], bt: 1 }, { stunned: false, monster_atk: 3000, monster_heavy: 3 }); await put(p, `m_state = '{"next": {"k": "smash", "name": "Smash"}}'`); b = await act(p, 'take:bell'); assert.equal(b.m_state.next, undefined); assert.equal(b.m_state.cl, b.turn);
  // Everything that was taken counts, five at most.
  for (const c of [{ pk: 0 }, { pk: 3 }, { pk: 5, x: { 'pocket:dmg': 0.02 } }]) near(Number((await one(`select public.cm_hit($1::jsonb, '{}')`, [J({ k: 'beach', c: 'tidecaller', wa: 'h', n: 0, ...c })])).m), 1 + pocketPct(c) / 100, 1e-6);
  b = await take('net', { pk: 4 }); await again(p, { bc: ['net'], bt: 1, pk: 5 }); b = await act(p, 'take:net'); assert.equal(cm(b).pk, 5); assert.equal(pocketTop({ x: { 'pocket:max': 2 } }), 7);
  // The water takes what was left there; when it goes out again, there is something new.
  await again(p, { wl: 1, bc: ['net', 'boot'], bt: 1 }); b = await act(p, 'skip'); assert.deepEqual([cm(b).wa, cm(b).bc ?? null], ['h', null]);
  await again(p, { wa: 'h', wl: 1, x: { 'beach:more': 1 } }); b = await act(p, 'skip'); assert.deepEqual([cm(b).bc.length, new Set(cm(b).bc).size, cm(b).bt], [3, 3, 1]);
  await again(p, { wa: 'h' }); b = await use(p, 'look_what_i_found'); assert.deepEqual([cm(b).bc.length, cm(b).bt, count(b, 'l_beach_more')], [1, 1, 1]);
  await again(p, { bc: ['net'], bt: 1 }); b = await use(p, 'look_what_i_found'); assert.deepEqual([cm(b).bc.length, cm(b).bt], [2, 2]);
  // The Sea Steps Back.
  await again(p, { wa: 'h', wl: 4, n: 3 }, { hero_hp: 1000 }); const t = (await fight(p)).turn; b = await use(p, 'sea_steps_back');
  assert.deepEqual([b.turn, cm(b).wa, cm(b).wl, cm(b).bc.length, cm(b).bt, b.hero_hp, b.skill_cds.sea_steps_back, cm(b).wc ?? null], [t, 'l', 4, 3, 2, 1420, 8, null]);
  const [f1, f2, f3] = cm(b).bc; await act(p, `take:${f1}`); b = await act(p, `take:${f2}`); assert.equal(cm(b).bc ?? null, null); await assert.rejects(act(p, `take:${f3}`), /does not lie/); await assert.rejects(use(p, 'sea_steps_back'), /ready in/); await assert.rejects(use(p, 'spring_tide'), /not equipped/);
  const y = await wet('Youngsh', { level: 9, role: 'shorewalker' }); await solo(y); await assert.rejects(use(y, 'sea_steps_back'), /not equipped/);
});

test('a Moonherd: the Moon grows, and with a full one it is high tide and low tide at once', async () => {
  const p = await wet('Herder', { level: 70, role: 'moonherd', spec: 'lightkeeper', skills: [...FIVE, 'moonmilk', 'it_falls_a_little'] });
  await solo(p); let b = await again(p, { mo: 0 }); assert.equal(cm(b).k, 'moon');
  b = await act(p, 'skip'); assert.equal(cm(b).mo, 1); await again(p, { mo: 1, wl: 1 }); b = await act(p, 'skip'); assert.equal(cm(b).mo, 3, 'one for the turn, one for the tide');
  await again(p, { mo: 1 }); b = await act(p, 'swap'); assert.equal(cm(b).mo, 2); await again(p, { mo: 1 }); b = await use(p, 'it_falls_a_little'); assert.equal(cm(b).mo, 3);
  await again(p, { mo: 5 }); b = await act(p, 'skip'); assert.deepEqual([cm(b).mo, count(b, 'l_moon_full')], [6, 1]); b = await act(p, 'skip'); assert.deepEqual([cm(b).mo, count(b, 'l_moon_full')], [6, 1]);
  for (const c of [{ mo: 0 }, { mo: 4 }, { mo: 6, x: { 'moon:dmg': 0.015 } }]) near(Number((await one(`select public.cm_hit($1::jsonb, '{}')`, [J({ k: 'moon', c: 'tidecaller', wa: 'h', n: 0, ...c })])).m), 1 + moonPct(c) / 100, 1e-6);
  await again(p, { mo: 5 }); await assert.rejects(use(p, 'spring_tide'), /not full yet/);
  // Spring Tide: three turns, a wave in each.
  await again(p, { mo: 6, wa: 'l', wl: 2, n: 1 }); const t = (await fight(p)).turn; b = await use(p, 'spring_tide'); const atk = Number(b.hero.atk);
  assert.deepEqual([b.turn, cm(b).st, cm(b).mo, cm(b).n, count(b, 'l_tide_spring')], [t, 3, 0, 1, 1]); assert.ok(dealt(b) > atk * 0.28 && dealt(b) < atk * 0.7, `${dealt(b)} ${atk}`); assert.deepEqual([springLen({}), surgePct({}), surgePct({ x: { 'wave:dmg': 0.25 } })], [3, 40, 50]);
  assert.equal(callRefuse(cm(b), b.turn), 'spring'); await assert.rejects(act(p, 'swap'), /high tide and low tide already/);
  for (const [a, n] of [['attack', 2], ['skill:cold_feet', 3], ['skill:sea_air', 0]]) { b = await act(p, a); await put(p, 'stunned = true, swings_left = 1'); assert.equal(cm(b).n, n, a); assert.equal(cm(b).st ?? 0, n && 4 - n, a); }
  assert.deepEqual([cm(b).wa, cm(b).mo, count(b, 'l_tide_out')], ['l', 1, 1], 'then the water goes out and takes the Swell along');
  await again(p, { mo: 6, x: { 'moon:long': 1 } }); b = await use(p, 'spring_tide'); assert.equal(cm(b).st, 4); assert.equal(springLen(cm(b)), 4);
  // What the fork in the tree gives at the beginning of a fight.
  const q = await wet('Herdtwo', { level: 40, role: 'moonherd' }); const [{ c }] = await sql(`select public.cm_tuned(public.cm_new('tidecaller', 'moonherd'), '{"moon:start": 2, "swell:start": 1}') c`); assert.deepEqual([c.mo, c.n], [2, 1]); assert.ok(q);
  assert.equal(moonTop({ rg: 1 }), 3);
});

test('Auto-Battle takes what lies there, calls the tide and opens the gate', async () => {
  for (const role of ['shorewalker', 'moonherd']) {
    const p = await wet(`Robottc_${role.slice(0, 4)}`, { role, level: 70, skills: FIVE });
    await solo(p, {}, { monster_atk: 500, stunned: false, monster_heavy: 4 }); await put(p, `mode = 'auto'`);
    const b = await fight(p), seen = {}; let last = 0;
    for (let i = 0; i < 50; i++) {
      const [{ r }] = await sql(`select to_jsonb(public.battle_act(b, public.battle_auto_pick(b, public.auto_style(b.character_id, b.monster_id)))) r from public.battles b where b.id = $1`, [b.id]);
      for (const l of r.log) seen[l.k] = (seen[l.k] ?? 0) + 1;
      if (r.status !== 'active') break;
      last = r.turn;
      const q = { ...r, mana: 300, monster_hp: BIG, distance: 0, stunned: false, hero_hp: Math.max(r.hero_hp, 1500), log: [] };
      await sql(`update public.battles b set turn = r.turn, swings_left = r.swings_left, h_state = r.h_state, m_state = r.m_state, skill_cds = r.skill_cds, mana = r.mana, hero_hp = r.hero_hp, monster_hp = r.monster_hp, log = r.log, distance = r.distance, stunned = r.stunned, dmg_dealt = r.dmg_dealt, hits = r.hits, hero = r.hero, pets = r.pets, bandages = r.bandages, potions = r.potions
        from jsonb_populate_record(null::public.battles, $2::jsonb) r where b.id = $1`, [b.id, J(q)]);
    }
    assert.ok(last > 25, `${role} ${last}`);
    for (const k of role === 'shorewalker' ? ['l_tide_call_out', 'l_tide_in', 'l_take_anchor', 'l_take_bell'] : ['l_tide_call_in', 'l_tide_spring', 'l_moon_full']) assert.ok(seen[k], `${role} ${k} ${J(seen)}`);
  }
});

test('the ring: the water turns every two rounds, everybody gets wet, and the Moon is full after three', async () => {
  const a = await wet('Ringshore', { role: 'shorewalker', level: 70, skills: FIVE }), c = await wet('Ringmoon', { role: 'moonherd', level: 70, skills: FIVE });
  const [{ f }] = await sql(`select jsonb_build_array(public.pvp_fighter_live($1, 'a'), public.pvp_fighter_live($2, 'b')) f`, [a.heroId, c.heroId]);
  assert.deepEqual([f[0].cm.k, f[1].cm.k, f[0].cm.wa, f[0].cm.rg], ['beach', 'moon', 'l', 1]); assert.deepEqual([tideLen(f[0].cm), moonTop(f[1].cm)], [2, 3]);
  const plain = { hp: 50000, max: 100000, mana: 100, mmax: 600, atk: 2000, dodge: 0, block: 0, crit: 0, swings: 1, swings_total: 1, cds: {}, pets: [], shield: 0, dealt: 0, healpow: 0, regen: 0, dots: [], an: null, stun: 0, def: 0, res: {} };
  const st = (cx = {}, cy = {}, x = {}, y = {}, more = {}) => ({ f: [{ ...f[0], ...plain, cm: { ...f[0].cm, wl: 2, ...cx }, ...x }, { ...f[1], ...plain, cm: { ...f[1].cm, wl: 2, ...cy }, ...y }], order: [0, 1], pos: 0, round: 5, actor: 0, dist: 1, ...more });
  const [{ id }] = await sql(`insert into public.pvp_fights (location, challenger, target, side_a, side_b, kind, stake, status, live, started_at, state, log)
    values ((select location from public.characters where id = $1), $1, $2, array[$1::uuid], array[$2::uuid], 'duel', 0, 'active', true, now(), $3::jsonb, '[]') returning id`, [a.heroId, c.heroId, J(st())]);
  const P = `jsonb_populate_record(p, jsonb_build_object('state', $2::jsonb))`;
  const run = async (state, call) => (await sql(`select (x).state st, (x).log log, (x).status from (select ${call} x from public.pvp_fights p where p.id = $1) q`, [id, J(state)]))[0];
  const go = (state, who, deed) => run(state, `public.pvp_do(${P}, ${who}, '${deed}', ${1 - who})`), begin = (state) => run(state, `public.pvp_begin(${P}, now())`);
  const fails = async (state, who, deed, re) => { await db.query('savepoint s'); await assert.rejects(go(state, who, deed), re); await db.query('rollback to savepoint s'); };
  // The first turn: two things on the beach. Then the water comes in and breaks over the other side.
  let r = await begin(st({ wl: undefined })); assert.deepEqual([r.st.f[0].cm.wl, r.st.f[0].cm.bc.length, r.st.f[0].cm.bt], [2, 2, 1]);
  r = await begin(st({ wl: 1, n: 4 })); assert.deepEqual([r.st.f[0].cm.wa, r.st.f[0].cm.n], ['h', 0]); assert.ok(r.st.f[1].hp < 50000); assert.match(J(r.log), /The water comes in around Ringshore/);
  r = await begin(st({ wa: 'h', wl: 1, n: 4 }, {}, { dots: [{ id: 'x', name: 'X', d: 1, t: 3, ty: 'fire', side: 'b' }] })); assert.deepEqual([r.st.f[0].cm.wa, r.st.f[0].dots.length], ['l', 0]); assert.ok(r.st.f[0].hp > 50000); assert.equal(r.st.f[1].hp, 50000);
  r = await go(st({ n: 2 }), 0, 'swap'); assert.deepEqual([r.st.f[0].cm.wa, r.st.f[0].cm.wc, r.st.f[0].swings], ['h', 5, 1]); assert.ok(r.st.f[1].hp < 50000); await fails(st({ wc: 3 }), 0, 'swap', /called twice/);
  // What lies on the beach.
  const on = (id2) => st({ bc: [id2, 'boot'], bt: 1 }); await fails(on('net'), 0, 'take:anchor', /does not lie/);
  r = await go(on('anchor'), 0, 'take:anchor'); const lostA = 50000 - r.st.f[1].hp; assert.ok(lostA > 0); assert.deepEqual([r.st.f[0].cm.pk, r.st.f[0].cm.bc, r.st.f[0].swings], [1, undefined, 1]);
  r = await go(st({ bc: ['boot'], bt: 1 }), 0, 'take:boot'); assert.equal(r.st.f[0].cm.n, 2); assert.ok(50000 - r.st.f[1].hp > 0 && 50000 - r.st.f[1].hp < lostA);
  r = await go(on('barrel'), 0, 'take:barrel'); assert.ok(r.st.f[0].hp > 50000); r = await go(on('chest'), 0, 'take:chest'); assert.equal(r.st.f[0].mana, 250);
  r = await go(on('net'), 0, 'take:net'); assert.deepEqual([r.st.f[1].weak.p, r.st.f[1].weak.t], [0.3, 2]); r = await go(on('bell'), 0, 'take:bell'); assert.equal(r.st.f[1].weak.t, 1); assert.ok(r.st.f[1].weak.p >= 0.3);
  r = await go(on('powder'), 0, 'take:powder'); assert.deepEqual([r.st.f[1].dots.length, r.st.f[1].dots[0].t, r.st.f[1].dots[0].ty], [1, 3, 'fire']);
  r = await go({ ...on('bottle'), f: [{ ...on('bottle').f[0], cds: { three_points: 3 } }, on('bottle').f[1]] }, 0, 'take:bottle'); assert.equal(r.st.f[0].cds.three_points, 1);
  r = await go(st({ wa: 'h', n: 1 }), 0, 'skill:sea_steps_back'); assert.deepEqual([r.st.f[0].cm.wa, r.st.f[0].cm.bc.length, r.st.f[0].cm.bt, r.st.f[0].cds.sea_steps_back], ['l', 3, 2, 8]);
  // The Moon.
  const own = { actor: 1, pos: 1 }; await fails(st({}, { mo: 2 }, {}, {}, own), 1, 'skill:spring_tide', /not full/);
  r = await go(st({}, { mo: 3 }, {}, {}, own), 1, 'skill:spring_tide'); assert.deepEqual([r.st.f[1].cm.st, r.st.f[1].cm.mo], [3, 0]); assert.ok(r.st.f[0].hp < 50000);
  // Softer blows at high tide, harder ones at low tide.
  const sum = {}; for (const [k, x, y] of [['low', { wa: 'l' }, {}], ['high', { wa: 'h' }, {}], ['calm', {}, { wa: 'h' }]]) { sum[k] = 0; for (let i = 0; i < 16; i++) { r = await go(st(x, y), 0, 'attack'); sum[k] += 50000 - r.st.f[1].hp; } }
  near(sum.low / sum.high, 1.17, 0.18, J(sum)); near(sum.calm / sum.low, 0.9, 0.18, J(sum));
  r = await go(st({ bc: ['anchor', 'net'], bt: 1 }, {}, { ai: true }), 0, 'attack'); assert.match(J(r.log), /An anchor from the beach|throws an old net/);
  await sql(`delete from public.pvp_fights where id = $1`, [id]);
});

// ---- how it is found ---------------------------------------------------------------------------------------------
test('the small golden fish: it bites in the sea and nowhere else, one at a time, and it wants to go back into salt water', async () => {
  const p = await Player.create('Fishertc'), q = await Player.create('Quietertc'); for (const h of [p, q]) await sql(`update public.characters set level = 40, class = 'warden' where id = $1`, [h.heroId]);
  const place = (w, t = 2) => sql(`select * from public.zones where gather = 'water' and water = $1 and gather_tier >= $2 order by id limit 1`, [w, t]).then((r) => r[0]);
  const sea = await place('sea'), lake = (await place('lake', 1)) ?? (await place('river', 1)); assert.ok(sea && lake);
  const bag = (h = p) => one(`select coalesce((select qty from public.character_resources where character_id = $1 and resource_id = 'ing_golden_fish'), 0)`, [h.heroId]);
  const cast = async (z, n = 5000) => { for (let i = 0; i < 6 && !(await bag()); i++) await sql(`select public.golden_fish($1, z, $3, '{}') from public.zones z where z.id = $2`, [p.heroId, z.id, n]); return bag(); };
  assert.equal(await cast(lake), 0, 'not in fresh water'); assert.equal(await cast(sea), 1); assert.equal(await cast(sea), 1, 'one is enough');
  const back = (h, id) => h.call('throw_back', { p_res: id });
  await p.moveTo('mossy_hollow'); await assert.rejects(back(p, 'ing_golden_fish'), /no water here/); await assert.rejects(back(p, 'ore_1'), /did not come out of the water/);
  await p.moveTo(lake.id); await back(p, 'ing_golden_fish'); assert.equal(await bag(), 1, 'it climbs back into the bag'); assert.deepEqual(await one(`select secrets from public.characters where id = $1`, [p.heroId]), []);
  await p.moveTo(sea.id); await sql(`select public.res_add($1, 'ing_pond_crayfish', 1)`, [p.heroId]); await back(p, 'ing_pond_crayfish'); assert.deepEqual(await one(`select secrets from public.characters where id = $1`, [p.heroId]), [], 'any other fish only swims off');
  await back(p, 'ing_golden_fish'); assert.equal(await bag(), 0); assert.deepEqual(await one(`select secrets from public.characters where id = $1`, [p.heroId]), ['tidecaller']);
  assert.equal(await one(`select count(*)::int from public.chat_messages where body like 'Fishertc is the first hero of Thornvale to find a class that is on no list%'`), 1);
  assert.equal(await cast(sea), 0, 'it does not come twice'); await assert.rejects(back(p, 'ing_golden_fish'));
  // Fishing itself can bring it.
  await sql(`update public.combat_tune set val = 1 where key = 'tide_fish'`); assert.equal(await one(`select coalesce((public.golden_fish($1, z, 1, '{}') ->> 'ing_golden_fish')::int, 0) from public.zones z where z.id = $2`, [q.heroId, sea.id]), 1);
  assert.equal((await one(`select prosrc from pg_proc where proname = 'gather_finish_v0206'`)).includes('golden_fish'), true);
});

test('the crest at the end of the wet footprints, and nobody else can read about it', async () => {
  const p = await Player.create('Cresttc'); await sql(`update public.characters set level = 30, class = 'warden', gold = 0, secrets = '{deathless}' where id = $1`, [p.heroId]);
  const take = () => p.call('take_crest', { p_perk: 'w_start_tidecaller' });
  const see = async () => {
    await db.query('set local role authenticated'); await db.query(`select set_config('request.jwt.claim.sub', $1, true)`, [p.userId]);
    try { return [(await db.query(`select count(*)::int n from public.perks where start_class = 'tidecaller' or req_start = 'tidecaller' or req_role in ('shorewalker', 'moonherd')`)).rows[0].n, (await db.query(`select count(*)::int n from public.skills where class = 'tidecaller' or role in ('shorewalker', 'moonherd')`)).rows[0].n, (await db.query(`select public.content_revs() r`)).rows[0].r._h]; } finally { await db.query('set local role postgres'); }
  };
  await sql(`insert into public.character_perks (character_id, perk_id, rank) values ($1, 'w_wet_2', 1)`, [p.heroId]); await assert.rejects(take(), /nothing here/);
  const a = await see(); assert.deepEqual(a.slice(0, 2), [0, 0], 'knowing one of them says nothing about the other'); await sql(`update public.characters set secrets = '{deathless,tidecaller}' where id = $1`, [p.heroId]); const b = await see(); assert.ok(b[0] > 100 && b[1] > 15); assert.notEqual(a[2], b[2]);
  await take(); const h = await p.hero(); assert.deepEqual([h.class, h.subclass, h.gold], ['tidecaller', null, 0]);
  assert.equal(await one(`select t.wtype from public.inventory i join public.item_templates t on t.id = i.item_id where i.character_id = $1 and i.equipped and t.slot = 'weapon'`, [p.heroId]), 'trident');
  assert.ok(await one(`select count(*)::int from public.character_skills where character_id = $1 and skill_id = 'three_points'`, [p.heroId])); await assert.rejects(take(), /already/);
});
