// v0.35.7: the Deathless. Candles, the body that stays behind, what gets it up again, Coins, the same in the ring; and how a class that is on no list is found.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql, db, clime } from './helpers.mjs';
import { bodyGone, bodyHp, breathPct, COINS_LIGHT, coinPct, coinTop, ghostNote, outPct, relightIn, riseHp, risesLeft, scarPct, scars, stepRefuse, tearPct, toll, turnsOut } from '../../src/lib/ghosts.ts';

useDb();

const BIG = 1000000;
const one = async (q, v = []) => Object.values((await sql(q, v))[0])[0];
async function dead(name, { level = 30, role = null, spec = null, skills = [], perks = [] } = {}) {
  const p = await Player.create(name);
  await sql(`update public.characters set class = 'deathless', role = $2, subclass = $3, level = $4, vit = 80, str = 60, gold = 100000 where id = $1`, [p.heroId, role, spec, level]);
  for (const s of skills) await sql(`insert into public.character_skills (character_id, skill_id, equipped) values ($1, $2, true)`, [p.heroId, s]);
  for (const s of perks) await sql(`insert into public.character_perks (character_id, perk_id, rank) values ($1, $2, 1)`, [p.heroId, s]);
  return p;
}
const FIVE = ['first_shovel', 'light_one_for_me', 'through_the_wall', 'what_the_body_forgot', 'still_here'];
const fight = async (p) => (await sql(`select * from public.battles where character_id = $1 order by started_at desc, id desc limit 1`, [p.heroId]))[0];
const put = (p, q, v = []) => sql(`update public.battles set ${q} where character_id = $1 and status = 'active'`, [p.heroId, ...v]);
const PLAIN = { monster_hp: BIG, monster_max_hp: BIG, monster_atk: 0, distance: 0, m_reach: 1, swings_left: 1, swings_total: 1, monster_heavy: null, mana: 300, max_mana: 500, hero_hp: 4000, hero_max_hp: 4000, shield: 0, m_state: '{}', m_weak_turns: 0, m_res: '{}', pets: '[]',
  stunned: true, skill_cds: '{}', guarding: false, dot_turns: 0, dmg_dealt: 0 };
/** A foe right in front of you that does not die and does nothing on its own; `c`: what the candles and the body are like. */
async function again(p, c = {}, over = {}) {
  const o = { ...PLAIN, ...over }, k = Object.keys(o);
  await sql(`update public.battles set ${k.map((x, i) => `${x} = $${i + 3}`).join(', ')}, hero = hero || '{"dodge": 0, "block": 0, "thorns": 0, "regen": 0, "crit": 0, "double": 0, "heal_pow": 0, "mregen": 0, "cdr": 0, "def": 0}',
    h_state = jsonb_set(h_state - 'an' - 'bleed' - 'burn' - 'poison' - 'buffs', '{cm}', (h_state -> 'cm') - array['gh', 'bh', 'bm', 'bo', 'bn', 'gs', 'sc', 'ru', 'x', 'wt'] || $2) where character_id = $1 and status = 'active'`,
    [p.heroId, JSON.stringify({ n: 0, wk: 3, wm: 3, ...c }), ...Object.values(o)]);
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
const OUT = { gh: 1, bh: 2000, bm: 4000 };        // outside, and the body has half of its health
const DOWN = { gh: 1, bh: 0, bm: 4000, bo: 1 };

test('the class is complete: skills, two kit skills, two trees, a weapon in the shop, and nobody who teaches it', async () => {
  const mine = `(class = 'deathless' or subclass in (select id from public.subclasses where class = 'deathless'))`;
  const n = Object.fromEntries((await sql(`select scope, count(*)::int n from public.skills k where ${mine} group by 1`)).map((r) => [r.scope, r.n]));
  assert.deepEqual(n, { class: 10, role: 8, subclass: 40, kit: 2 });
  assert.equal(await one(`select count(*)::int from public.perks where class = 'branch' and req_role in ('revenant', 'ferryman')`), 2 * 142);
  assert.deepEqual(await sql(`select name from public.skills group by name having count(*) > 1 and bool_or(class = 'deathless')`), []);
  const keys = (await sql(`select distinct jsonb_object_keys(fx) k from public.skills k where ${mine}`)).map((r) => r.k);
  for (const k of ['wick', 'out', 'snuff', 'gone', 'breath', 'coin', 'toll', 'slip', 'tear', 'cross']) assert.ok(keys.includes(k), k);
  assert.deepEqual(await sql(`select name from public.skills k where ${mine} and cardinality(public.skill_tags(k)) = 0`), []);
  assert.equal(await one(`select count(*)::int from public.quests where reward_class = 'deathless'`), 0, 'no trainer gives it to you');
  assert.equal(await one(`select count(*)::int from public.city_spots a where a.npc = 'bard' and not exists (select 1 from public.city_spots b where b.city = a.city and b.npc = 'deathless')`), 0);
  assert.equal(await one(`select count(*)::int from public.shop_stock where item_id like 'shop\\_gravespade%'`), 15);
  assert.deepEqual(await sql(`select distinct t.armor_type from public.item_templates t where t.id like 'shop\\_shroud%'`), [{ armor_type: 'medium' }]);
});

test('out of the body and back: one step a turn, blows pass through, and every turn outside costs a candle', async () => {
  const p = await dead('Walker', { level: 40, skills: FIVE });
  let b = await solo(p, {}, { hero_hp: 1500, monster_atk: 300, stunned: false });
  assert.deepEqual([cm(b).k, cm(b).wk, cm(b).wm], ['ghost', 3, 3]); const t = b.turn;
  b = await act(p, 'swap');
  assert.deepEqual([b.turn, b.swings_left, cm(b).gh, cm(b).bh, b.hero_hp, count(b, 'l_ghost_out')], [t, 1, 1, 1500, 4000, 1], 'it takes no turn, and the health of the body waits');
  assert.equal(bodyHp(cm(b), b.hero_hp), 1500); assert.equal(stepRefuse(cm(b), b.turn), 'done');
  await assert.rejects(act(p, 'swap'), /once this turn/);
  b = await act(p, 'skip'); assert.deepEqual([b.hero_hp, cm(b).bh, cm(b).wk, count(b, 'l_ghost_through')], [4000, 1500, 2, 1]); assert.equal(turnsOut(cm(b)), 2);
  b = await act(p, 'skip'); assert.equal(cm(b).wk, 1);
  b = await act(p, 'swap'); assert.deepEqual([b.hero_hp, cm(b).gh, cm(b).wk, count(b, 'l_ghost_in')], [1500, undefined, 1, 1]);
  // The last candle puts you back.
  await again(p, { ...OUT, wk: 1 }); b = await act(p, 'skip'); assert.deepEqual([b.hero_hp, cm(b).gh, cm(b).wk, count(b, 'l_ghost_dark')], [2000, undefined, 0, 1]);
  assert.equal(stepRefuse(cm(b), b.turn), 'dark'); await assert.rejects(act(p, 'swap'), /No candle burns/);
  // In the body one lights again every four turns.
  for (const [x, n] of [[{}, 4], [{ 'ghost:light': 1 }, 3]]) {
    b = await again(p, { wk: 0, wt: 0, x }); assert.equal(relightIn(cm(b)), n);
    for (let i = n; i > 0; i--) { assert.equal(relightIn(cm(b)), i); assert.equal(cm(b).wk, 0); b = await act(p, 'skip'); await put(p, 'stunned = true'); }
    assert.equal(cm(b).wk, 1); assert.equal(count(b, 'l_ghost_light') >= 1, true);
  }
  assert.equal(relightIn({ wk: 3, wm: 3 }), null);
});

test('outside: harder blows, no hands, no harm, and what heals reaches the body', async () => {
  const p = await dead('Outsider', { level: 40, skills: FIVE });
  await solo(p); const hit = {};
  for (const [k, c] of [['in', {}], ['out', OUT]]) { await again(p, c); hit[k] = dealt(await use(p, 'through_the_wall')); }
  assert.ok(hit.out > hit.in * 1.35, JSON.stringify(hit));
  for (const c of [{}, OUT, { ...OUT, x: { 'ghost:dmg': 0.1 } }]) assert.ok(Math.abs(Number((await one(`select public.cm_hit($1::jsonb, '{}')`, [JSON.stringify({ k: 'ghost', c: 'deathless', wk: 3, wm: 3, ...c })])).m) - 1 - (c.gh ? outPct(c) / 100 : 0)) < 1e-6);
  await again(p, OUT); for (const a of ['guard', 'bandage', 'potion', 'use:bandage']) await assert.rejects(act(p, a), /no hands out here/);
  // Bleeding waits with the body; a hard blow with a daze in it finds nobody.
  await again(p, OUT, { stunned: false, monster_atk: 2000, monster_heavy: 1 }); await put(p, `h_state = h_state || '{"bleed": {"t": 3, "d": 100}}'`);
  let b = await act(p, 'skip'); assert.deepEqual([b.hero_hp, cm(b).bh, b.h_state.bleed.t], [4000, 2000, 3]);
  await again(p, OUT); b = await use(p, 'what_the_body_forgot'); assert.deepEqual([b.hero_hp, cm(b).bh, count(b, 'l_ghost_mend')], [4000, 2880, 1]);
  // A drain does not: only the body can be healed, and it is over there.
  await again(p, { ...OUT, x: { 'ghost:heal': 0.05, 'ghost:shield': 0.06, 'ghost:mana': 0.04 } }, { mana: 100 }); b = await act(p, 'skip'); assert.deepEqual([cm(b).bh, b.shield], [2200, 240]); assert.ok(b.mana >= 120, `${b.mana}`);
  // Running away takes the body along.
  await again(p, OUT); b = await act(p, 'flee'); assert.ok(['fled', 'active'].includes(b.status)); assert.equal(b.hero_hp, 2000); assert.equal(cm(b)?.gh, undefined); assert.equal(count(b, 'l_ghost_dark'), 0);
  const o = await Player.create('Nobodydl'); await o.moveTo('mossy_hollow'); await o.call('start_fight', { p_monster: 'bramble_wolf' });
  for (const a of ['swap', 'skill:tear_loose']) await assert.rejects(act(o, a), /Unknown action|not equipped/);
});

test('a killing blow fells only the body; a kill gets it up again, and the last candle ends it', async () => {
  const p = await dead('Faller', { level: 40, skills: FIVE });
  await solo(p);
  await again(p, { wk: 2 }, { hero_hp: 50, monster_atk: 3000, stunned: false }); let b = await act(p, 'skip');
  assert.deepEqual([b.status, b.hero_hp, cm(b).bo, cm(b).bh, cm(b).wk, count(b, 'l_ghost_fell')], ['active', 4000, 1, 0, 2, 1], 'no candle burns down in the turn of the fall'); assert.equal(turnsOut(cm(b)), 2);
  assert.equal(stepRefuse(cm(b), b.turn), 'down'); await assert.rejects(act(p, 'swap'), /body is down/); await assert.rejects(act(p, 'flee'), /cannot leave your body/);
  await put(p, 'stunned = false'); b = await act(p, 'skip'); assert.deepEqual([b.status, cm(b).wk], ['active', 1]);
  b = await act(p, 'skip'); assert.deepEqual([b.status, b.hero_hp, count(b, 'l_ghost_end'), count(b, 'l_fall')], ['lost', 0, 1, 1]);
  // A kill.
  await sql(`update public.characters set action = null, action_ends_at = null, hp = 500 where id = $1`, [p.heroId]);
  await solo(p, { ...DOWN, wk: 2 }, { monster_hp: 5 }); b = await act(p, 'attack'); assert.deepEqual([b.status, b.hero_hp, cm(b).bo, count(b, 'l_ghost_kill')], ['won', 1400, undefined, 1]);
  // Won from outside while the body stands: it has what it had.
  await solo(p, { ...OUT, wk: 2 }, { monster_hp: 5 }); b = await act(p, 'attack'); assert.deepEqual([b.status, b.hero_hp, cm(b).gh], ['won', 2000, undefined]);
  // Without a candle a killing blow is one.
  await solo(p, { wk: 0 }, { hero_hp: 50, monster_atk: 3000, stunned: false }); b = await act(p, 'skip'); assert.deepEqual([b.status, b.hero_hp], ['lost', 0]);
  assert.deepEqual([bodyGone(DOWN, 4000, 4000), bodyGone(OUT, 4000, 4000), bodyGone({}, 1000, 4000)], [1, 0.5, 0.75]);
  for (const [c, hp] of [[DOWN, 4000], [OUT, 4000], [{}, 1000]]) assert.equal(Number(await one(`select public.ghost_gone($1::jsonb, $2, 4000)`, [JSON.stringify(c), hp])), bodyGone(c, hp, 4000));
});

test('skills that look at the body and the candles', async () => {
  const p = await dead('Looker', { level: 70, skills: ['still_here', 'blow_out_the_candle', 'light_one_for_me', 'first_shovel'] });
  await solo(p); const hit = {};
  for (const [k, c, hp] of [['full', {}, 4000], ['half', {}, 2000], ['down', DOWN, 4000]]) { await again(p, c, { hero_hp: hp }); hit[k] = dealt(await use(p, 'still_here')); }
  assert.ok(hit.half > hit.full * 1.2 && hit.down > hit.half * 1.2, JSON.stringify(hit));
  let b = await again(p, { wk: 1 }); b = await use(p, 'blow_out_the_candle'); const dim = dealt(b); assert.equal(cm(b).wk, 1, 'never the last one');
  await again(p, { wk: 3 }); b = await use(p, 'blow_out_the_candle'); assert.equal(cm(b).wk, 2); assert.ok(dealt(b) > dim * 1.35, `${dealt(b)} ${dim}`);
  await again(p, { wk: 1 }); b = await use(p, 'light_one_for_me'); assert.equal(cm(b).wk, 2); assert.ok(b.shield >= 380);
  const S = Object.fromEntries((await sql(`select id, fx from public.skills where id in ('still_here', 'blow_out_the_candle', 'through_the_wall', 'everybody_pays')`)).map((s) => [s.id, s.fx]));
  const c = { k: 'coins', c: 'deathless', wk: 2, wm: 3, n: 3 };
  assert.deepEqual([ghostNote(c, S.still_here, 1000, 4000), ghostNote(c, S.still_here, 4000, 4000), ghostNote({ ...c, wk: 1 }, S.blow_out_the_candle, 1, 1), ghostNote(c, S.blow_out_the_candle, 1, 1), ghostNote(c, S.through_the_wall, 1, 1), ghostNote({ ...c, gh: 1, bh: 1 }, S.through_the_wall, 1, 1), ghostNote(c, S.everybody_pays, 1, 1)],
    [{ k: 'gone', n: 90 }, null, null, { k: 'snuff', n: 110 }, null, { k: 'out', n: 60 }, { k: 'toll', n: 60 }]);
});

test('a Revenant: Breath from outside, a body that gets up by itself, scars, and Tear Loose', async () => {
  const p = await dead('Reven', { level: 40, role: 'revenant', spec: 'digger', skills: [...FIVE, 'the_first_breath'] });
  await solo(p); let b = await again(p, OUT); assert.equal(cm(b).k, 'breath');
  b = await act(p, 'attack'); assert.equal(cm(b).n, 15); await put(p, 'swings_left = 1, stunned = true'); b = await use(p, 'first_shovel'); assert.equal(cm(b).n, 40);
  await again(p, {}); b = await act(p, 'attack'); assert.equal(cm(b).n, 0, 'the body breathes by itself'); await again(p, {}); b = await use(p, 'the_first_breath'); assert.equal(cm(b).n, 20);
  await again(p, { ...DOWN, n: 80, wk: 2 }); b = await use(p, 'first_shovel');
  assert.deepEqual([cm(b).bo, cm(b).gh, cm(b).n, cm(b).sc, cm(b).ru, b.hero_hp, count(b, 'l_ghost_breath')], [undefined, undefined, 0, 1, 1, 1600, 1]); assert.equal(risesLeft(cm(b)), 2);
  // Breath that was there before the fall lifts it at the next turn; three times in a fight, no more.
  await again(p, { n: 100, wk: 2 }, { hero_hp: 50, monster_atk: 3000, stunned: false }); b = await act(p, 'skip'); assert.equal(cm(b).bo ?? 0, 0, JSON.stringify(cm(b))); assert.equal(b.hero_hp, 1600);
  await again(p, { ...DOWN, n: 100, wk: 2, ru: 3 }); b = await act(p, 'attack'); assert.equal(cm(b).bo, 1);
  for (const c of [{ sc: 2 }, { sc: 5 }, { sc: 5, x: { 'scar:max': 1, 'scar:dmg': 0.05 } }]) { const m = Number((await one(`select public.cm_hit($1::jsonb, '{}')`, [JSON.stringify({ k: 'breath', c: 'deathless', wk: 3, wm: 3, n: 0, ...c })])).m); assert.ok(Math.abs(m - 1 - scarPct(c) / 100) < 1e-6, `${m} ${scarPct(c)}`); assert.equal(await one(`select public.scar_n($1::jsonb)`, [JSON.stringify(c)]), scars(c)); }
  // Tear Loose: no turn, harder the more the body has lost; it also works from outside, and then only hits.
  await again(p, {}, { hero_hp: 1000 }); b = await fight(p); const t = b.turn, want = tearPct(cm(b), 1000, 4000); assert.equal(want, 160); b = await use(p, 'tear_loose');
  assert.deepEqual([b.turn, b.swings_left, cm(b).gh, cm(b).bh, b.skill_cds.tear_loose, cm(b).wk], [t, 1, 1, 1000, 5, 3]); const at = b.hero.atk * want / 100; assert.ok(dealt(b) > at * 0.8 && dealt(b) < at * 1.8, `${dealt(b)} ${at}`);
  assert.equal(stepRefuse(cm(b), b.turn), null, 'you may step back in at once'); await assert.rejects(use(p, 'tear_loose'), /ready in/);
  await again(p, { ...DOWN, wk: 1 }); b = await use(p, 'tear_loose'); assert.ok(dealt(b) > at); assert.equal(cm(b).bo, 1);
  await again(p, { wk: 0 }); await assert.rejects(use(p, 'tear_loose'), /No candle/); await assert.rejects(use(p, 'the_crossing'), /not equipped/);
  await again(p, { ...DOWN, x: { 'ghost:rise': 0.1 } }, { monster_hp: 5 }); assert.deepEqual(riseHp({ x: { 'ghost:rise': 0.1 } }), { kill: 45, breath: 50 }); b = await act(p, 'attack'); assert.equal(b.hero_hp, 1800);
  const y = await dead('Youngrev', { level: 9, role: 'revenant' }); await solo(y); await assert.rejects(use(y, 'tear_loose'), /not equipped/);
});

test('Breath in the lungs makes a Revenant hit harder', async () => {
  for (const n of [0, 50, 99]) { const m = Number((await one(`select public.cm_hit($1::jsonb, '{}')`, [JSON.stringify({ k: 'breath', c: 'deathless', wk: 3, wm: 3, n })])).m); assert.ok(Math.abs(m - 1 - breathPct({ n }) / 100) < 1e-6, `${n} ${m}`); }
  assert.equal(breathPct({ n: 50 }), 10);
});

test('a Ferryman: Coins for every turn outside, collected at the door, and one of them can pay for a candle', async () => {
  const p = await dead('Ferry', { level: 40, role: 'ferryman', spec: 'tollkeeper', skills: [...FIVE, 'exact_change_please', 'everybody_pays', 'mind_the_step'] });
  await solo(p); let b = await again(p, OUT); assert.equal(cm(b).k, 'coins');
  b = await act(p, 'skip'); assert.deepEqual([cm(b).n, cm(b).wk, count(b, 'l_coin_leave')], [1, 2, 1]);
  await again(p, {}); b = await use(p, 'exact_change_please'); assert.equal(cm(b).n, 1);
  await again(p, { ...OUT, n: 4 }); b = await act(p, 'skip'); assert.equal(cm(b).n, 4); assert.equal(coinTop({ x: { 'coin:cap': 1 } }), 5); assert.equal(await one(`select public.cm_top('{"k": "coins", "x": {"coin:cap": 1}}')`), 5);
  // Stepping in collects them; being put back does not.
  await again(p, { ...OUT, n: 3 }); b = await act(p, 'swap'); const w = toll({ n: 3 }); assert.deepEqual(w, { dmg: 120, heal: 12 });
  assert.deepEqual([cm(b).n, b.hero_hp, count(b, 'l_coin_take')], [0, 2480, 1]); const at = b.hero.atk * 1.2; assert.ok(dealt(b) > at * 0.8 && dealt(b) < at * 1.8, `${dealt(b)} ${at}`);
  await again(p, { ...OUT, n: 3, wk: 1 }); b = await act(p, 'skip'); assert.deepEqual([cm(b).n, cm(b).gh], [4, undefined]);
  // Two Coins at the door light a candle again, one does not.
  for (const [n, wk, seen] of [[1, 1, 0], [COINS_LIGHT, 2, 1], [4, 2, 2]]) { await again(p, { ...OUT, n, wk: 1 }); b = await act(p, 'swap'); assert.deepEqual([cm(b).wk, count(b, 'l_ghost_light')], [wk, seen]); }
  await again(p, { ...OUT, n: 3 }, { monster_hp: 5 }); b = await act(p, 'swap'); assert.deepEqual([b.status, b.hero_hp], ['won', 2480]);
  // The body is down: the last candle is paid with Coins.
  await solo(p); await again(p, { ...DOWN, n: 2, wk: 1 }); assert.equal(turnsOut({ ...DOWN, k: 'coins', n: 2, wk: 1 }), 3);
  for (const n of [1, 0]) { b = await act(p, 'skip'); await put(p, 'stunned = true'); assert.deepEqual([b.status, cm(b).n, cm(b).wk], ['active', n, 1]); } b = await act(p, 'skip'); assert.equal(b.status, 'lost');
  await sql(`update public.characters set action = null, action_ends_at = null, hp = 500 where id = $1`, [p.heroId]);
  for (const c of [{ n: 3 }, { n: 4, x: { 'coin:dmg': 0.02 } }]) { const m = Number((await one(`select public.cm_hit($1::jsonb, '{}')`, [JSON.stringify({ k: 'coins', c: 'deathless', wk: 3, wm: 3, ...c })])).m); assert.ok(Math.abs(m - 1 - coinPct(c) / 100) < 1e-6); }
  await solo(p); const hit = {}; for (const n of [0, 4]) { await again(p, { n }); hit[n] = dealt(await use(p, 'everybody_pays')); } assert.ok(hit[4] > hit[0] * 1.45, JSON.stringify(hit));
  // A skill that takes you out is not the step of the turn.
  await again(p, {}); b = await use(p, 'mind_the_step'); assert.deepEqual([cm(b).gh, cm(b).gs, cm(b).wk], [1, undefined, 2]); assert.equal(stepRefuse(cm(b), b.turn), null);
  // The Crossing.
  await again(p, { wk: 3 }, { monster_atk: 500, stunned: false, monster_heavy: 1 }); const t = (await fight(p)).turn; b = await use(p, 'the_crossing');
  assert.deepEqual([b.turn, cm(b).wk, cm(b).gh, cm(b).n, b.skill_cds.the_crossing, count(b, 'l_ghost_cross')], [t, 2, 1, 2, 8, 1]);
  b = await act(p, 'swap'); assert.equal(cm(b).n, 0); const h = b.hero_hp; b = await act(p, 'attack'); assert.equal(b.hero_hp, h, 'the foe does not strike in this turn');
  await again(p, { wk: 1 }); await assert.rejects(use(p, 'the_crossing'), /two burning candles/); await assert.rejects(use(p, 'tear_loose'), /not equipped/);
});

test('in a party the last candle does not end the fight for the others', async () => {
  const p = await dead('Leaderdl', { role: 'revenant', level: 40, skills: FIVE }), a = await dead('Followdl', { role: 'ferryman', level: 40, skills: FIVE });
  await p.call('party_invite', { p_name: 'Followdl' }); await a.call('party_accept', { p_party: (await a.call('party_state')).invites[0].party_id });
  await p.moveTo('mossy_hollow'); await a.moveTo('mossy_hollow'); await p.call('party_start_fight', { p_monster: 'bramble_wolf' });
  const gid = (await fight(p)).group_id; assert.ok(gid);
  const set = (who, c, hp = 4000) => sql(`update public.battles set swings_left = 1, swings_total = 1, hero_hp = $3, hero_max_hp = 4000, mana = 300, monster_heavy = null, stunned = true, m_state = '{}', h_state = jsonb_set(h_state - 'an', '{cm}', (h_state -> 'cm') || $2) where character_id = $1 and status = 'active'`, [who.heroId, JSON.stringify(c), hp]);
  await sql(`update public.party_fights set monster_hp = ${BIG}, monster_max_hp = ${BIG}, monster_heavy = null, turn_ends_at = now() + interval '1 hour', m_state = '{}', stunned = true where id = $1`, [gid]);
  await set(p, { ...DOWN, wk: 1, n: 0 }); await set(a, { ...OUT, wk: 2, n: 0 });
  const seen = await one(`select public.party_fight_json($1, $2)`, [gid, a.heroId]); const me = seen.heroes.find((h) => h.character_id === p.heroId), him = seen.heroes.find((h) => h.character_id === a.heroId);
  assert.deepEqual([me.hp, me.gh, him.hp, him.gh], [0, true, 2000, true]);
  await act(p, 'attack'); await act(a, 'attack'); const b = await fight(p), c = await fight(a);
  assert.deepEqual([b.status, b.hero_hp, cm(b).bo, cm(b).gh], ['active', 1, undefined, undefined]); assert.deepEqual([c.status, cm(c).n, cm(c).wk], ['active', 1, 1]);
});

test('Auto-Battle steps out before a hard blow, comes back for the Coins, and tears itself loose', async () => {
  for (const role of ['revenant', 'ferryman']) {
    const p = await dead(`Robotdl_${role.slice(0, 4)}`, { role, level: 40, skills: FIVE });
    await solo(p, {}, { monster_atk: 900, stunned: false, monster_heavy: 4 }); await put(p, `mode = 'auto'`);
    const b = await fight(p), seen = {};
    for (let i = 0; i < 60; i++) {
      const [{ r }] = await sql(`select to_jsonb(public.battle_act(b, public.battle_auto_pick(b, public.auto_style(b.character_id, b.monster_id)))) r from public.battles b where b.id = $1`, [b.id]);
      for (const l of r.log) seen[l.k] = (seen[l.k] ?? 0) + 1;
      if (r.status !== 'active') break;
      const q = { ...r, mana: 300, monster_hp: BIG, distance: 0, stunned: false, log: [] };
      await sql(`update public.battles b set turn = r.turn, swings_left = r.swings_left, h_state = r.h_state, m_state = r.m_state, skill_cds = r.skill_cds, mana = r.mana, hero_hp = r.hero_hp, monster_hp = r.monster_hp, log = r.log, distance = r.distance, stunned = r.stunned, dmg_dealt = r.dmg_dealt, hits = r.hits, hero = r.hero, pets = r.pets, bandages = r.bandages, potions = r.potions
        from jsonb_populate_record(null::public.battles, $2::jsonb) r where b.id = $1`, [b.id, JSON.stringify(q)]);
    }
    for (const k of role === 'revenant' ? ['l_ghost_out', 'l_ghost_through', 'l_ghost_dark'] : ['l_ghost_out', 'l_ghost_in', 'l_coin_take', 'l_ghost_cross']) assert.ok(seen[k], `${role} ${k} ${JSON.stringify(seen)}`);
  }
});

test('the ring: two candles, half of every blow, a fall that is not the end, and an end', async () => {
  const a = await dead('Ringrev', { role: 'revenant', level: 40, skills: FIVE }), c = await dead('Ringfer', { role: 'ferryman', level: 40, skills: FIVE });
  const [{ f }] = await sql(`select jsonb_build_array(public.pvp_fighter_live($1, 'a'), public.pvp_fighter_live($2, 'b')) f`, [a.heroId, c.heroId]);
  assert.deepEqual([f[0].cm.k, f[1].cm.k, f[0].cm.wk, f[0].cm.wm, f[0].cm.rg], ['breath', 'coins', 2, 2, 1]); assert.equal(relightIn({ ...f[0].cm, wk: 1 }), null);
  const plain = { hp: 50000, max: 100000, mana: 500, mmax: 600, atk: 2000, dodge: 0, block: 0, crit: 0, swings: 1, swings_total: 1, cds: {}, pets: [], shield: 0, dealt: 0, healpow: 0, regen: 0, dots: [], an: null, stun: 0 };
  const st = (cx = {}, cy = {}, x = {}, y = {}, more = {}) => ({ f: [{ ...f[0], ...plain, cm: { ...f[0].cm, ...cx }, ...x }, { ...f[1], ...plain, cm: { ...f[1].cm, ...cy }, ...y }], order: [0, 1], pos: 0, round: 5, actor: 0, dist: 1, ...more });
  const [{ id }] = await sql(`insert into public.pvp_fights (location, challenger, target, side_a, side_b, kind, stake, status, live, started_at, state, log)
    values ((select location from public.characters where id = $1), $1, $2, array[$1::uuid], array[$2::uuid], 'duel', 0, 'active', true, now(), $3::jsonb, '[]') returning id`, [a.heroId, c.heroId, JSON.stringify(st())]);
  const P = `jsonb_populate_record(p, jsonb_build_object('state', $2::jsonb))`;
  const run = async (state, call) => (await sql(`select (x).state st, (x).log log, (x).status from (select ${call} x from public.pvp_fights p where p.id = $1) q`, [id, JSON.stringify(state)]))[0];
  const go = (state, who, deed) => run(state, `public.pvp_do(${P}, ${who}, '${deed}', ${1 - who})`), begin = (state) => run(state, `public.pvp_begin(${P}, now())`);
  let r = await go(st(), 0, 'swap'); assert.deepEqual([r.st.f[0].cm.gh, r.st.f[0].cm.gs, r.st.f[0].swings, r.st.f[0].hp], [1, 5, 1, 50000]);
  const fails = async (state, who, deed, re) => { await db.query('savepoint s'); await assert.rejects(go(state, who, deed), re); await db.query('rollback to savepoint s'); };
  await fails(st({ gh: 1, gs: 5 }), 0, 'swap', /once this turn/); await fails(st({ gh: 1, bo: 1 }), 0, 'swap', /body is down/); await fails(st({ wk: 0 }), 0, 'swap', /No candle/); await fails(st({ gh: 1 }), 0, 'guard', /no hands/);
  // Half of a blow finds somebody outside; nothing finds somebody without a body.
  const lost = {}; for (const [k, cx] of [['in', {}], ['out', { gh: 1 }], ['down', { gh: 1, bo: 1 }]]) { r = await go(st(cx, {}, {}, {}, { actor: 1, pos: 1 }), 1, 'attack'); lost[k] = 50000 - r.st.f[0].hp; }
  assert.ok(lost.in > 0 && Math.abs(lost.out / lost.in - 0.5) < 0.15 && lost.down === 0, JSON.stringify(lost));
  // The fall, the turns after it, and the end.
  r = await go(st({}, {}, { hp: 5 }, {}, { actor: 1, pos: 1 }), 1, 'attack'); assert.deepEqual([r.status, r.st.f[0].cm.bo, r.st.f[0].cm.gh, r.st.f[0].hp, r.st.f[0].out ?? null], ['active', 1, 1, 1, null]); assert.match(JSON.stringify(r.log), /The body of Ringrev falls/);
  r = await begin(st({ gh: 1, bo: 1, bn: 1, wk: 2 }, {}, { hp: 1 })); assert.deepEqual([r.status, r.st.f[0].cm.wk], ['active', 2]); r = await begin(st({ gh: 1, bo: 1, wk: 2 }, {}, { hp: 1 })); assert.equal(r.st.f[0].cm.wk, 1);
  r = await begin(st({ gh: 1, bo: 1, wk: 1 }, {}, { hp: 1 })); assert.notEqual(r.status, 'active'); assert.match(JSON.stringify(r.log), /last candle of Ringrev goes out/);
  r = await begin(st({ gh: 1, wk: 1 })); assert.deepEqual([r.status, r.st.f[0].cm.gh, r.st.f[0].cm.wk, r.st.f[0].hp], ['active', undefined, 0, 50000]);
  r = await begin(st({ gh: 1, bo: 1, wk: 2, n: 100 }, {}, { hp: 1 })); assert.deepEqual([r.st.f[0].cm.bo, r.st.f[0].cm.sc], [undefined, 1]); assert.ok(r.st.f[0].hp > 10000 && r.st.f[0].hp <= 40000, `${r.st.f[0].hp}`);
  // Tear Loose and Coins.
  r = await go(st({}, {}, { hp: 20000 }), 0, 'skill:tear_loose'); assert.deepEqual([r.st.f[0].cm.gh, r.st.f[0].cds.tear_loose, r.st.f[0].swings], [1, 5, 1]); assert.ok(r.st.f[1].hp < 50000);
  r = await begin(st({}, { gh: 1, wk: 2 }, {}, {}, { actor: 1, pos: 1, order: [0, 1] })); if (r.st.f[1].cm.wk === 1) assert.equal(r.st.f[1].cm.n, 1);
  r = await go(st({}, { gh: 1, n: 3 }, {}, {}, { actor: 1, pos: 1 }), 1, 'swap'); assert.deepEqual([r.st.f[1].cm.n, r.st.f[1].cm.gh], [0, undefined]); assert.ok(r.st.f[1].hp > 50000 && r.st.f[0].hp < 50000);
  r = await go(st({}, {}, {}, {}, { actor: 1, pos: 1 }), 1, 'skill:the_crossing'); assert.deepEqual([r.st.f[1].cm.wk, r.st.f[1].cm.n, r.st.f[1].cm.gh, r.st.f[0].weak.t], [1, 2, 1, 1]);
  await fails(st({}, { wk: 1 }, {}, {}, { actor: 1, pos: 1 }), 1, 'skill:the_crossing', /two burning/);
  r = await go(st({}, {}, { ai: true }), 0, 'attack'); assert.match(JSON.stringify(r.log), /steps out of the body/);
  await sql(`delete from public.pvp_fights where id = $1`, [id]);
});

// ---- how it is found ---------------------------------------------------------------------------------------------
const BOSS = 'old_hob_hollin';
/** Ends a fight with that boss the way the test says. */
async function meet(p, won, used = {}) {
  await sql(`update public.characters set action = null, action_ends_at = null, hp = 5000 where id = $1`, [p.heroId]);
  await sql(`delete from public.battles where character_id = $1`, [p.heroId]); await sql(`update public.monster_records set last_win_at = null where character_id = $1`, [p.heroId]);   // they are back at once
  const [{ zone_id }] = await sql(`select zone_id from public.monsters where id = $1`, [BOSS]); await p.moveTo(zone_id);
  await p.call('start_fight', { p_monster: BOSS });
  await sql(`update public.battles set hero = jsonb_set(hero, '{used}', $2::jsonb), status = $3, hero_hp = $4 where character_id = $1`, [p.heroId, JSON.stringify(used), won ? 'won' : 'lost', won ? 100 : 0]);
  await sql(`select public.battle_conclude(b) from public.battles b where b.character_id = $1`, [p.heroId]);
  return one(`select secrets from public.characters where id = $1`, [p.heroId]);
}

test('the deed: three defeats, then a victory at night with an empty belt; the first hero to do it is announced', async () => {
  const p = await Player.create('Stubborn'); await sql(`update public.characters set level = 30, class = 'warden' where id = $1`, [p.heroId]);
  await clime({ on: true, night: true });
  for (let i = 0; i < 2; i++) assert.deepEqual(await meet(p, false), []);
  assert.deepEqual(await meet(p, true), [], 'two defeats are not enough');
  assert.deepEqual(await meet(p, false), []);
  await clime({ on: true, night: false }); assert.deepEqual(await meet(p, true), [], 'not by day');
  await clime({ on: true, night: true }); assert.deepEqual(await meet(p, true, { bandage: 1 }), [], 'not with a bandage');
  assert.deepEqual(await one(`select count(*)::int from public.secret_firsts`), 0);
  assert.deepEqual(await meet(p, true), ['deathless']);
  const [first] = await sql(`select id, name from public.secret_firsts`); assert.deepEqual(first, { id: 'deathless', name: 'Stubborn' });
  assert.equal(await one(`select count(*)::int from public.chat_messages where body like 'Stubborn is the first hero of Thornvale to find a class that is on no list%'`), 1);
  const board = await p.call('secret_board'); assert.equal(board.n >= 1, true); assert.deepEqual([board.found[0].id, board.found[0].name], ['deathless', 'Stubborn']);
  // The second one gets the class, not the fame.
  const q = await Player.create('Stubborner'); await sql(`update public.characters set level = 30, class = 'warden' where id = $1`, [q.heroId]);
  for (let i = 0; i < 3; i++) await meet(q, false); assert.deepEqual(await meet(q, true), ['deathless']); assert.equal(await one(`select count(*)::int from public.secret_firsts`), 1);
  assert.equal(await one(`select count(*)::int from public.chat_messages where body like '%class that is on no list%'`), 1);
});

test('the crest at the end of the path: only for those who know, only from next to it, and the old class stays behind', async () => {
  const p = await Player.create('Crester'); await sql(`update public.characters set level = 30, class = 'warden', gold = 0 where id = $1`, [p.heroId]);
  const take = () => p.call('take_crest', { p_perk: 'w_start_deathless' });
  await assert.rejects(take(), /nothing here/); await sql(`update public.characters set secrets = '{deathless}' where id = $1`, [p.heroId]);
  await assert.rejects(take(), /Walk there first/); await sql(`insert into public.character_perks (character_id, perk_id, rank) values ($1, 'w_unmarked_2', 1)`, [p.heroId]);
  await assert.rejects(p.call('take_crest', { p_perk: 'w_start_warden' }), /nothing here/);
  await p.moveTo('mossy_hollow'); await p.call('start_fight', { p_monster: 'bramble_wolf' }); await assert.rejects(take(), /in a fight/); await sql(`delete from public.battles where character_id = $1`, [p.heroId]); await sql(`update public.characters set action = null, action_ends_at = null where id = $1`, [p.heroId]);
  await take();
  const h = await p.hero(); assert.deepEqual([h.class, h.subclass, h.gold], ['deathless', null, 0]);
  assert.equal(await one(`select t.wtype from public.inventory i join public.item_templates t on t.id = i.item_id where i.character_id = $1 and i.equipped and t.slot = 'weapon'`, [p.heroId]), 'gravespade');
  assert.equal(await one(`select count(*)::int from public.character_perks where character_id = $1`, [p.heroId]), 0); assert.ok(await one(`select count(*)::int from public.character_skills where character_id = $1 and skill_id = 'first_shovel'`, [p.heroId]));
  await assert.rejects(take(), /already/);
  // From there the tree goes on for them, and only for them.
  const w = await Player.create('Outsidecr'); await sql(`update public.characters set level = 30, class = 'warden' where id = $1`, [w.heroId]);
  await sql(`insert into public.character_perks (character_id, perk_id, rank) values ($1, 'w_unmarked_2', 1)`, [w.heroId]);
  for (const id of ['w_start_deathless', 'w_deathless_1']) await assert.rejects(w.call('learn_perk', { p_perk: id }));
});

test('nobody can read about the class before they have found it', async () => {
  const p = await Player.create('Readerdl');
  const see = async () => {
    await db.query('set local role authenticated'); await db.query(`select set_config('request.jwt.claim.sub', $1, true)`, [p.userId]);
    try {
      const n = {};
      for (const [t, q] of Object.entries({ perks: `perks where start_class = 'deathless' or req_start = 'deathless' or req_role in ('revenant', 'ferryman')`, skills: `skills where class = 'deathless' or role in ('revenant', 'ferryman')`, masteries: `masteries where class = 'deathless'`, answers: `answers where class = 'deathless'` })) n[t] = (await db.query(`select count(*)::int n from public.${q}`)).rows[0].n;
      return { n, h: (await db.query(`select public.content_revs() r`)).rows[0].r._h };
    } finally { await db.query('set local role postgres'); }
  };
  const a = await see(); assert.deepEqual(a.n, { perks: 0, skills: 0, masteries: 0, answers: 0 }); assert.ok(Number.isInteger(a.h) && a.h !== 0);
  await sql(`update public.characters set secrets = array['deathless'] where id = $1`, [p.heroId]);
  const b = await see(); for (const k of Object.keys(b.n)) assert.ok(b.n[k] > 0, `${k} ${JSON.stringify(b)}`); assert.notEqual(b.h, a.h);
});

test('an admin can let a hero know, and forget', async () => {
  const boss = await Player.create('Headdl'); await sql(`insert into public.admins (user_id, added_by) values ($1, 'test')`, [boss.userId]);
  const p = await Player.create('Testdl'), tell = (who, on, id = 'deathless') => who.call('admin_secret', { p_char: p.heroId, p_id: id, p_on: on });
  await assert.rejects(tell(p, true), /Admins only/); await assert.rejects(tell(boss, true, 'warden'), /nothing here/);
  for (const [on, want] of [[true, ['deathless']], [true, ['deathless']], [false, []]]) { await tell(boss, on); assert.deepEqual(await one(`select secrets from public.characters where id = $1`, [p.heroId]), want); }
  assert.equal(await one(`select count(*)::int from public.secret_firsts`), 0, 'an admin takes no first from anybody');
});
