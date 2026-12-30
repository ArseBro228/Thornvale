// v0.35.4: the Marshal. Command, the three orders and who hears them, a banner that stands, a plan three turns long, Countermand, and the same in the ring.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';
import { bannerDmg, bannerGuard, bannerTurns, chargeBlow, commandNote, focusNow, orderCost, orderRefuse, planEnd, planFits, planKinds, planLetter, planNext, planWorth, shieldPct, stepPct } from '../../src/lib/command.ts';

useDb();

const BIG = 1000000;
const one = async (q, v = []) => Object.values((await sql(q, v))[0])[0];
async function marshal(name, { level = 30, role = null, spec = null, skills = [], perks = [] } = {}) {
  const p = await Player.create(name);
  await sql(`update public.characters set class = 'marshal', role = $2, subclass = $3, level = $4, str = 80, spirit = 40, vit = 60, gold = 100000 where id = $1`, [p.heroId, role, spec, level]);
  for (const s of skills) await sql(`insert into public.character_skills (character_id, skill_id, equipped) values ($1, $2, true)`, [p.heroId, s]);
  for (const s of perks) await sql(`insert into public.character_perks (character_id, perk_id, rank) values ($1, $2, 1)`, [p.heroId, s]);
  return p;
}
const fight = async (p) => (await sql(`select * from public.battles where character_id = $1 order by started_at desc, id desc limit 1`, [p.heroId]))[0];
const put = (p, q, v = []) => sql(`update public.battles set ${q} where character_id = $1 and status = 'active'`, [p.heroId, ...v]);
/** A foe right in front of you that does not die and does nothing on its own; two Command, nothing planted, nothing planned. */
async function solo(p, over = {}) {
  await p.moveTo('mossy_hollow');
  await p.call('start_fight', { p_monster: 'bramble_wolf' });
  const o = { monster_hp: BIG, monster_max_hp: BIG, monster_atk: 0, distance: 0, m_reach: 1, swings_left: 1, swings_total: 1, monster_heavy: null, mana: 300, max_mana: 500, hero_hp: 4000, hero_max_hp: 4000, shield: 0,
    m_state: '{}', m_weak_turns: 0, m_res: '{}', pets: '[]', stunned: true, skill_cds: '{}', ...over };
  const k = Object.keys(o);
  await sql(`update public.battles set ${k.map((x, i) => `${x} = $${i + 2}`).join(', ')}, hero = hero || '{"dodge": 0, "block": 0, "thorns": 0, "regen": 0, "crit": 0, "double": 0, "heal_pow": 0}', h_state = h_state - 'an' where character_id = $1 and status = 'active'`, [p.heroId, ...k.map((x) => o[x])]);
  return fight(p);
}
/** The same turn again: a fresh swing, no cooldowns; cm: keys of the mechanic to set, ms: the state of the foe. */
const again = (p, cm = {}, ms = {}) => put(p, `swings_left = 1, swings_total = 1, distance = 0, skill_cds = '{}', mana = 300, hero_hp = 4000, shield = 0, monster_hp = ${BIG}, m_state = $3, m_weak_turns = 0, stunned = true, guarding = false,
  h_state = jsonb_set(h_state, '{cm}', (h_state -> 'cm') - 'og' - 'la' - 'pl' - 'ps' - 'fs' - 'sx' - 'px' || $2)`, [JSON.stringify({ n: 5, ...cm }), JSON.stringify(ms)]);
const act = (p, a) => p.call('fight_action', { p_action: a });
const use = (p, id) => act(p, `skill:${id}`);
const count = (b, k) => b.log.filter((l) => l.k === k).length;
const cm = (b) => b.h_state.cm;
const dealt = (b) => BIG - b.monster_hp;
const PET = { id: 'test_pet', kind: 'companion', name: 'Test Dog', power: 0.5, verb: 'bites', dtype: 'physical' };

test('the class is complete: skills, three kit skills, two trees, a trainer in every city that has trainers', async () => {
  const n = Object.fromEntries((await sql(`select scope, count(*)::int n from public.skills k where class = 'marshal' or subclass in (select id from public.subclasses where class = 'marshal') group by 1`)).map((r) => [r.scope, r.n]));
  assert.deepEqual(n, { class: 10, role: 8, subclass: 40, kit: 3 });
  assert.equal(await one(`select count(*)::int from public.perks where class = 'branch' and req_role in ('linebreaker', 'tactician')`), 2 * 142);
  assert.equal(await one(`select count(*)::int from public.city_spots a where a.npc = 'bard' and not exists (select 1 from public.city_spots b where b.city = a.city and b.npc = 'marshal')`), 0);
  assert.deepEqual(await sql(`select name from public.skills group by name having count(*) > 1 and bool_or(class = 'marshal')`), []);
  const keys = (await sql(`select distinct jsonb_object_keys(fx) k from public.skills k where class = 'marshal' or subclass in (select id from public.subclasses where class = 'marshal')`)).map((r) => r.k);
  for (const k of ['cmd', 'held', 'crew', 'flag', 'root', 'bid', 'fits', 'void', 'plant', 'charge']) assert.ok(keys.includes(k), k);
});

test('two Command at the start, one more every turn, five at most; a skill can give some', async () => {
  const p = await marshal('Starter', { level: 10, skills: ['lead_by_example'] });
  let b = await solo(p);
  assert.deepEqual([cm(b).k, cm(b).n], ['orders', 2]);
  b = await act(p, 'skip'); assert.equal(cm(b).n, 3);
  for (let i = 0; i < 4; i++) b = await act(p, 'skip');
  assert.equal(cm(b).n, 5);
  assert.deepEqual(await one(`select public.cm_label($1::jsonb)`, [JSON.stringify(cm(b))]), { name: 'Command', n: 5, max: 5 });
  await again(p, { n: 1 }); b = await use(p, 'lead_by_example'); assert.equal(cm(b).n, 3, 'one from the skill, one from the turn');
  assert.equal((await one(`select public.cm_tuned('{"k": "orders", "c": "marshal", "n": 2}', '{"order:start": 2, "crew:dmg": 0.2, "banner:dmg": 0.01, "hi:dmg": 0.1}')`)).n, 4);
  assert.deepEqual((await one(`select public.cm_tuned('{"k": "orders", "c": "marshal", "n": 2}', '{"order:start": 2, "crew:dmg": 0.2, "banner:dmg": 0.01, "hi:dmg": 0.1}')`)).x, { 'order:start': 2, 'crew:dmg': 0.2, 'banner:dmg': 0.01 });
});

test('Strike!: one more action for you, or everybody who follows you goes at once; it takes no turn, and one order a turn is enough', async () => {
  const p = await marshal('Striker', { level: 7 });
  await solo(p); await again(p);
  const t = (await fight(p)).turn;
  let b = await act(p, 'order:strike@me');
  assert.deepEqual([b.turn, b.swings_left, b.swings_total, cm(b).n, cm(b).og], [t, 2, 2, 2, t]);
  await assert.rejects(act(p, 'order:shields'), /given an order this turn/);
  assert.equal(orderRefuse(cm(b), 'shields', 'me', t, 7, false, false), 'once');
  b = await act(p, 'attack'); assert.deepEqual([b.turn, b.swings_left], [t, 1], 'the turn goes on');
  b = await act(p, 'attack'); assert.equal(b.turn, t + 1);
  await again(p); await assert.rejects(act(p, 'order:strike@pet'), /nobody at your side/);
  await assert.rejects(act(p, 'order:strike@all'), /only by your banner/);
  await assert.rejects(act(p, 'order:focus'), /level 8/);
  await again(p, { n: 2 }); await assert.rejects(act(p, 'order:strike@me'), /needs 3 Command/);
  // A companion strikes on the spot. A summon does not lose a turn for it.
  await put(p, 'pets = $2', [JSON.stringify([PET, { id: 'summon_x', kind: 'summon', name: 'Test Imp', power: 0.4, turns: 3 }])]);
  b = await act(p, 'order:strike');
  assert.deepEqual([b.turn, b.swings_left, cm(b).n, b.pets.length, b.pets[1].turns], [b.turn, 1, 0, 2, 3]); assert.ok(dealt(b) > 0);
  assert.equal(b.log.filter((l) => l.k === 'l_for_2').length, 2); assert.equal(b.m_state.ox, undefined);
  // The bonus of the tree is there for this turn only.
  await again(p, { x: { 'order:strike': 0.5 } }); await put(p, `pets = '[]'`);
  b = await act(p, 'order:strike@me'); assert.equal(cm(b).sx, 0.5);
  assert.equal(Number((await one(`select public.cm_hit($1::jsonb, '{}')`, [JSON.stringify(cm(b))])).m), 1.5);
  await act(p, 'attack'); b = await act(p, 'attack'); assert.equal(cm(b).sx, undefined);
  // An order that costs nothing.
  await again(p, { n: 3, x: { 'order:free': 1 } }); b = await act(p, 'order:strike@me'); assert.deepEqual([cm(b).n, count(b, 'l_order_free')], [3, 1]);
  const o = await Player.create('Nobodyx'); await o.moveTo('mossy_hollow'); await o.call('start_fight', { p_monster: 'bramble_wolf' });
  await assert.rejects(act(o, 'order:strike@me'), /Unknown action/);
});

test('Shields up! halves every blow of the turn and leaves you free to act; Focus! makes every new hand count', async () => {
  const p = await marshal('Shielder', { level: 40, skills: ['pointed_remark', 'left_right_left'] });
  await solo(p); await again(p);
  let b = await act(p, 'order:shields@me');
  assert.deepEqual([b.guarding, b.swings_left, b.shield, cm(b).n], [true, 1, 200, 4]); assert.equal(shieldPct(cm(b)), 5);
  b = await act(p, 'attack'); assert.equal(b.guarding, false, 'only this turn');
  await again(p); b = await act(p, 'order:focus');
  assert.deepEqual([b.m_state.fo.by, b.m_state.fo.t, b.m_state.fo.x], [[], b.turn + 2, 0.08]);
  await put(p, `swings_left = 9, swings_total = 9, pets = $2`, [JSON.stringify([PET])]);
  b = await act(p, 'attack'); assert.equal(b.m_state.fo.by.length, 1);
  b = await act(p, 'attack'); assert.equal(b.m_state.fo.by.length, 1, 'the same hand');
  b = await use(p, 'pointed_remark'); b = await use(p, 'left_right_left'); assert.equal(b.m_state.fo.by.length, 3);
  assert.deepEqual(focusNow(b.m_state.fo, b.turn), { hands: 3, pct: 24, left: 3 });
  assert.equal(Number(await one(`select public.foe_marked($1::jsonb, $2)`, [JSON.stringify(b.m_state), b.turn])), 1.24);
  await put(p, 'swings_left = 1'); b = await act(p, 'attack'); assert.equal(b.m_state.fo.by.length, 4, 'the dog is a hand too');
  // Given again, it goes on; it is over by itself.
  const by = b.m_state.fo.by; b = await act(p, 'order:focus'); assert.deepEqual(b.m_state.fo.by, by);
  assert.equal(focusNow({ ...b.m_state.fo, t: b.turn - 1 }, b.turn), null);
  assert.equal(Number(await one(`select public.foe_marked('{"fo": {"t": 3, "x": 0.1, "by": ["a", "b"]}}', 4)`)), 1);
  assert.equal(Number(await one(`select public.foe_marked('{"fo": {"t": 5, "x": 0.1, "by": ["a", "b"]}, "ba": {"t": 1, "m": 5, "d": 0.04, "g": 0.03}, "mk": {"p": 0.5, "u": 4}}', 4)`)), 1.5 * 1.2 * 1.12);
  // Six hands are as good as five.
  assert.equal((await one(`select public.focus_hand('{"t": 9, "x": 0.1, "by": ["a", "b", "c", "d", "e"]}', 'f', 1)`)).by.length, 5);
});

test('a banner stands and grows; it falls when you step back or a heavy blow gets through; or you charge with it', async () => {
  const p = await marshal('Flagger', { role: 'linebreaker', skills: ['stand_here', 'shoulder_to_shoulder'] });
  await solo(p); await again(p);
  let b = await use(p, 'plant_the_banner'); const t = b.turn;
  assert.deepEqual([b.swings_left, cm(b).n, b.m_state.ba], [1, 4, { t, by: p.heroId, m: 5, d: 0.04, g: 0.03 }]);
  await assert.rejects(use(p, 'plant_the_banner'), /stands here already/); await assert.rejects(use(p, 'charge_with_it'), /only just gone/);
  for (let i = 0; i < 3; i++) b = await act(p, 'skip');
  assert.equal(bannerTurns(b.m_state.ba, b.turn), 3); assert.deepEqual([bannerDmg(b.m_state.ba, 3), bannerGuard(b.m_state.ba, 3)], [12, 9]);
  for (const n of [0, 1, 4, 5, 9]) assert.equal(await one(`select public.banner_n($1::jsonb, $2)`, [JSON.stringify(b.m_state.ba), t + n]), bannerTurns(b.m_state.ba, t + n));
  // By the banner everybody hears you, and Strike! costs four for all.
  await put(p, 'pets = $2, h_state = jsonb_set(h_state, \'{cm,n}\', \'5\')', [JSON.stringify([PET])]); b = await act(p, 'order:strike@all');
  assert.deepEqual([cm(b).n, b.swings_left], [1, 2]); assert.equal(orderCost('strike', 'all'), 4); assert.ok(b.log.some((l) => l.k === 'l_for_2'));
  // What it takes off a blow, and what brings it down.
  const taken = {};
  for (const n of [0, 5]) { await again(p, {}, { ba: { t: b.turn - n, by: p.heroId, m: 5, d: 0.04, g: 0.03 } }); const r = (await sql(`select public.battle_hurt(b, 1000, 'arcane', false) h from public.battles b where id = $1`, [b.id]))[0].h; taken[n] = 4000 - Number(String(r).match(/./) && (await one(`select (public.battle_hurt(b, 1000, 'arcane', false)).hero_hp from public.battles b where id = $1`, [b.id]))); }
  assert.ok(Math.abs(taken[5] / taken[0] - 0.85) < 0.01, JSON.stringify(taken));
  const ba = { ba: { t: b.turn - 3, by: p.heroId, m: 5, d: 0.04, g: 0.03 } };
  await again(p, {}, ba); await put(p, `monster_atk = 300, stunned = false, monster_heavy = 1`); b = await act(p, 'guard');
  assert.ok(b.m_state.ba, 'you were ready for it');
  await again(p, {}, ba); await put(p, `stunned = false`); b = await act(p, 'attack');
  assert.deepEqual([b.m_state.ba, count(b, 'l_banner_down'), b.skill_cds.plant_the_banner], [undefined, 1, 2]);
  await assert.rejects(use(p, 'plant_the_banner'), /ready in/);
  await put(p, `monster_atk = 0, monster_heavy = null`);
  await again(p, {}, { ba: { ...ba.ba, t: b.turn - 3 } }); b = await act(p, 'retreat'); assert.deepEqual([b.m_state.ba, count(b, 'l_banner_left')], [undefined, 1]);
  // The charge: so much for every turn, from any distance, and the banner is gone.
  const hit = {}, sk = (await sql(`select * from public.skills where id = 'charge_with_it'`))[0];
  for (const n of [1, 5]) { await again(p, {}, { ba: { t: b.turn - n, by: p.heroId, m: 5, d: 0, g: 0 } }); await put(p, 'distance = 4'); b = await use(p, 'charge_with_it'); hit[n] = dealt(b); assert.deepEqual([b.m_state.ba, b.swings_left, b.distance <= 2], [undefined, 1, true]); }
  assert.ok(hit[5] / hit[1] > 3.6 && hit[5] / hit[1] < 6.8, JSON.stringify(hit)); assert.equal(chargeBlow(cm(b), sk, 5), 200);
  await again(p); await assert.rejects(use(p, 'charge_with_it'), /no banner/);
  // Skills: a banner where there was none, an older one, and one that hits harder by it.
  b = await use(p, 'stand_here'); assert.equal(b.m_state.ba.by, p.heroId); assert.equal(cm(b).n, 5);
  await again(p, {}, { ba: { ...b.m_state.ba, t: b.turn - 1 } }); const t1 = b.turn; b = await use(p, 'stand_here'); assert.equal(b.m_state.ba.t, t1 - 2);
  const h2 = {}; for (const n of [0, 5]) { await again(p, {}, { ba: { t: b.turn - n, by: p.heroId, m: 5, d: 0, g: 0 } }); b = await use(p, 'shoulder_to_shoulder'); h2[n] = dealt(b); }
  assert.ok(h2[5] / h2[0] > 1.25 && h2[5] / h2[0] < 1.8, JSON.stringify(h2));
  assert.deepEqual(commandNote({ c: 'marshal', n: 3 }, { flag: 0.14 }, 5), { k: 'flag', n: 70 });
  // The next of a pack finds it standing; the mark of Focus! was about the one that fell.
  const pk = await one(`select public.m_pack_next('{"ba": {"t": 1}, "fo": {"t": 9}, "pack": [{"name": "x"}]}', 'a', 1)`); assert.deepEqual([pk.ba, pk.fo], [{ t: 1 }, undefined]);
});

test('a plan: three steps in advance, stronger when it goes as planned, torn when it does not', async () => {
  const p = await marshal('Planner', { role: 'tactician', skills: ['pointed_remark', 'as_the_map_says', 'second_opinion'] });
  await solo(p); await again(p);
  let b = await act(p, 'plan:asg');
  assert.deepEqual([b.swings_left, cm(b).pl, cm(b).ps, cm(b).n], [1, 'asg', 0, 5]);
  await assert.rejects(act(p, 'plan:aaa'), /There is a plan already/); await assert.rejects(act(p, 'plan:xyz'), /Unknown action/);
  assert.deepEqual([planNext(cm(b), b.turn), planFits(cm(b), 'attack', true, null, b.turn), planFits(cm(b), 'attack', false, null, b.turn), planFits(cm(b), 'guard', true, null, b.turn)], ['a', true, null, false]);
  // A second action of the same turn does not count.
  await put(p, 'swings_left = 2, swings_total = 2');
  b = await act(p, 'attack'); assert.deepEqual([cm(b).ps, cm(b).px, planNext(cm(b), b.turn)], [1, undefined, null]);
  b = await act(p, 'attack'); assert.deepEqual([cm(b).ps, count(b, 'l_plan_torn')], [1, 0]);
  b = await use(p, 'pointed_remark'); assert.equal(cm(b).ps, 2);
  await put(p, `h_state = jsonb_set(h_state, '{cm,n}', '0'), hero_hp = 2000`);
  b = await act(p, 'guard');
  assert.deepEqual([cm(b).pl, count(b, 'l_plan_done'), count(b, 'l_plan_guard'), cm(b).n], [undefined, 1, 1, 2], 'one for the plan, one for the turn');
  assert.equal(b.hero_hp, 2000 + 4000 * 0.09); assert.ok(Math.abs(b.shield - 4000 * 0.24) <= 1, `${b.shield}`); assert.deepEqual(planEnd(cm(b), 'asg'), { k: 'g', n: 18, m: 9, command: 1 });
  // Something else: it is torn. Waiting and walking are not judged.
  await again(p, { pl: 'gas', ps: 0 }); b = await act(p, 'skip'); assert.equal(cm(b).pl, 'gas');
  await again(p, { pl: 'gas', ps: 0 }); b = await act(p, 'attack'); assert.deepEqual([cm(b).pl, count(b, 'l_plan_torn')], [undefined, 1]);
  // As the Map Says fits any step. The step hits harder.
  await again(p, { pl: 'gas', ps: 0 }); b = await use(p, 'as_the_map_says'); assert.equal(cm(b).ps, 1);
  assert.equal(Number((await one(`select public.cm_hit('{"k": "plan", "c": "marshal", "n": 0, "px": 0.15}', '{}')`)).m), 1.15); assert.equal(stepPct({}), 20);
  // An attack at the end: one more blow. A skill at the end: mana and cooldowns.
  await again(p, { pl: 'ssa', ps: 2 }); b = await act(p, 'attack'); assert.ok(b.log.some((l) => /last line of the plan strikes/.test(l.x)));
  await again(p, { pl: 'gas', ps: 2 }); await put(p, `mana = 100, skill_cds = '{"pointed_remark": 4}'`); b = await use(p, 'second_opinion');
  assert.deepEqual([b.skill_cds.pointed_remark ?? 0, count(b, 'l_plan_skill')], [0, 1]);
  for (const pl of ['aaa', 'asa', 'gas', 'ggs']) for (const x of [{}, { 'plan:end': 0.3 }]) {
    assert.equal(await one(`select public.plan_kinds($1)`, [pl]), planKinds(pl)); assert.ok(Math.abs(Number(await one(`select public.plan_worth($1::jsonb)`, [JSON.stringify({ pl, x })])) - planWorth({ x }, pl)) < 1e-9);
  }
  for (const a of ['attack', 'guard', 'defend', 'skip', 'skill:countermand', 'skill:pointed_remark', 'advance']) for (const near of [true, false]) assert.equal(await one(`select public.plan_letter($1, $2)`, [a, near]), planLetter(a, near), a);
  await again(p, { pl: 'gas', ps: 1 }); b = await act(p, 'plan:off'); assert.equal(cm(b).pl, undefined);
});

test('a blow that was in the plan does next to nothing; Countermand takes the move away', async () => {
  const p = await marshal('Seer', { role: 'tactician', skills: ['the_letter_was_false'] });
  await solo(p, { monster_atk: 500, stunned: false }); const lost = {};
  for (const pl of [undefined, 'gas']) {
    await again(p, { n: 0, ...(pl ? { pl, ps: 0 } : {}) }); await put(p, `monster_heavy = 1, stunned = false`);
    const b = await act(p, 'guard'); lost[pl ?? '-'] = 4000 + (pl ? 240 : 0) - b.hero_hp - b.shield;
    if (pl) { assert.equal(cm(b).n, 3, 'two for it, one for the turn'); assert.ok(b.m_state.cs?.offbalance); assert.equal(count(b, 'l_plan_foreseen'), 1); assert.equal(cm(b).fs, undefined); }
  }
  assert.ok(lost.gas < lost['-'] * 0.6, JSON.stringify(lost));
  await again(p); await put(p, `monster_heavy = 1, stunned = false`);
  let b = await use(p, 'countermand'); assert.deepEqual([b.swings_left, cm(b).n, b.skill_cds.countermand, b.m_state.cl], [1, 2, 5, b.turn]);
  b = await act(p, 'attack'); assert.equal(b.hero_hp, 4000); assert.equal(count(b, 'l_clash_lost'), 1);
  await again(p, { n: 2 }); await assert.rejects(use(p, 'countermand'), /needs 3 Command/);
  await assert.rejects(use(p, 'plant_the_banner'), /not equipped/); const l = await marshal('Lower', { level: 9, role: 'tactician' }); await solo(l); await assert.rejects(act(l, 'plan:asg'), /Unknown action/);
});

test('skills that are orders, soldiers who come along, and what Command in hand is worth', async () => {
  const p = await marshal('Bidder', { level: 70, role: 'linebreaker', spec: 'drillmaster', skills: ['nobody_said_stop', 'everybody_push', 'said_loudly', 'push_ups'] });
  await solo(p); await again(p, { n: 0 });
  const t = (await fight(p)).turn; let b = await use(p, 'nobody_said_stop');
  assert.deepEqual([b.turn, b.swings_left, cm(b).n], [t, 1, 0], 'one more action, no Command, and the turn goes on');
  await again(p, { n: 0 }); b = await use(p, 'everybody_push'); assert.ok(b.log.some((l) => /soldiers run past/.test(l.x)), JSON.stringify(b.log.slice(-4)));
  const hit = {}; for (const n of [0, 5]) { await again(p, { n }); hit[n] = dealt(await use(p, 'said_loudly')); }
  assert.ok(hit[5] / hit[0] > 1.35 && hit[5] / hit[0] < 2.2, JSON.stringify(hit)); assert.deepEqual(commandNote({ c: 'marshal', n: 5 }, { held: 0.24 }, 0), { k: 'held', n: 120 });
});

test('in a party the orders reach the others: another action, a shield, and the same foe', async () => {
  const p = await marshal('Leader', { role: 'linebreaker' }), a = await marshal('Follower', { role: 'tactician' });
  await p.call('party_invite', { p_name: 'Follower' }); await a.call('party_accept', { p_party: (await a.call('party_state')).invites[0].party_id });
  await p.moveTo('mossy_hollow'); await a.moveTo('mossy_hollow');
  await p.call('party_start_fight', { p_monster: 'bramble_wolf' });
  const gid = (await fight(p)).group_id; assert.ok(gid, 'a fight of two');
  await sql(`update public.party_fights set monster_hp = ${BIG}, monster_max_hp = ${BIG}, turn_ends_at = now() + interval '1 hour', m_state = '{}' where id = $1`, [gid]);
  await sql(`update public.battles set swings_left = 1, swings_total = 1, hero_hp = 4000, hero_max_hp = 4000, shield = 0, hero = hero || '{"heal_pow": 0}', h_state = jsonb_set(h_state - 'an', '{cm,n}', '5') where group_id = $1`, [gid]);
  await act(p, `order:strike@a:${a.heroId}`);
  let b = await fight(a); assert.deepEqual([b.swings_left, b.swings_total], [2, 2]); assert.equal(cm(await fight(p)).n, 3);
  await assert.rejects(act(p, 'order:strike@a:00000000-0000-0000-0000-000000000000'), /given an order|not in this fight/);
  await sql(`update public.battles set h_state = h_state #- '{cm,og}' where group_id = $1`, [gid]);
  await use(p, 'plant_the_banner'); await act(p, 'order:shields'); b = await fight(a);
  assert.deepEqual([b.guarding, b.shield], [true, 200]); assert.equal((await sql(`select m_state from public.party_fights where id = $1`, [gid]))[0].m_state.ba.by, p.heroId);
  await assert.rejects(act(a, 'skill:charge_with_it'), /not equipped/);
  await act(a, 'order:focus'); const fo = (await sql(`select m_state from public.party_fights where id = $1`, [gid]))[0].m_state.fo; assert.deepEqual(fo.by, []);
});

test('Auto-Battle gives orders, plants and charges, writes plans and keeps to them', async () => {
  for (const role of ['linebreaker', 'tactician']) {
    const p = await marshal(`Robot_${role.slice(0, 5)}`, { role, skills: ['pointed_remark', 'left_right_left', 'lead_by_example', role === 'tactician' ? 'as_the_map_says' : 'shoulder_to_shoulder'] });
    await solo(p, { monster_atk: 20, stunned: false, monster_heavy: 4 });
    await put(p, `mode = 'auto'`);
    let b = await fight(p); const seen = {};
    const step = async (more = {}) => {
      const [{ r }] = await sql(`select to_jsonb(public.battle_act(b, public.battle_auto_pick(b, public.auto_style(b.character_id, b.monster_id)))) r from public.battles b where b.id = $1`, [b.id]);
      const q = { ...r, mana: 300, hero_hp: Math.max(r.hero_hp, 3000), monster_hp: BIG, distance: 0, stunned: false, ...more };
      await sql(`update public.battles b set turn = r.turn, swings_left = r.swings_left, h_state = r.h_state, m_state = r.m_state, skill_cds = r.skill_cds, mana = r.mana, hero_hp = r.hero_hp, monster_hp = r.monster_hp, log = r.log, distance = r.distance, swings_total = r.swings_total, stunned = r.stunned, shield = r.shield, guarding = r.guarding
        from jsonb_populate_record(null::public.battles, $2::jsonb) r where b.id = $1`, [b.id, JSON.stringify(q)]);
      return r;
    };
    for (let i = 0; i < 26; i++) { const r = await step(); for (const l of r.log.slice(-8)) seen[l.k] = (seen[l.k] ?? 0) + 1; }
    for (const k of ['l_order_focus', 'l_order_strike_me', ...(role === 'linebreaker' ? ['l_banner_up', 'l_order_shields'] : ['l_plan_new', 'l_plan_done', 'l_plan_foreseen'])]) assert.ok(seen[k], `${role} ${k} ${Object.keys(seen)}`);
    if (role === 'tactician') assert.ok((seen.l_plan_done ?? 0) > 2 * (seen.l_plan_torn ?? 0), JSON.stringify(seen));
    else { await put(p, `m_state = $2, swings_left = 1, monster_hp = round((hero ->> 'atk')::numeric)`, [JSON.stringify({ ba: { t: (await fight(p)).turn - 5, by: p.heroId, m: 5, d: 0.04, g: 0.03 } })]); const r = await step(); assert.ok(r.log.some((l) => /charge with the banner/.test(l.x))); }
  }
});

test('the ring: orders, the banner, the plan and Countermand; a rival sees the paper, not the words', async () => {
  const a = await marshal('Ringline', { role: 'linebreaker', skills: ['pointed_remark', 'left_right_left'] });
  const c = await marshal('Ringplan', { role: 'tactician', skills: ['pointed_remark', 'as_the_map_says'] });
  const [{ f }] = await sql(`select jsonb_build_array(public.pvp_fighter_live($1, 'a'), public.pvp_fighter_live($2, 'b')) f`, [a.heroId, c.heroId]);
  assert.deepEqual([f[0].cm.k, f[1].cm.k, f[0].cm.n], ['banner', 'plan', 2]);
  const plain = { hp: BIG, max: BIG, mana: 500, atk: 2000, dodge: 0, block: 0, crit: 0, swings: 1, swings_total: 1, cds: {}, pets: [], shield: 0 };
  const st = (x = {}, y = {}, cx = {}, cy = {}, more = {}) => ({ f: [{ ...f[0], ...plain, cm: { ...f[0].cm, n: 5, ...cx }, ...x }, { ...f[1], ...plain, cm: { ...f[1].cm, n: 5, ...cy }, ...y }], order: [0, 1], pos: 0, round: 3, actor: 0, dist: 1, ...more });
  const [{ id }] = await sql(`insert into public.pvp_fights (location, challenger, target, side_a, side_b, kind, stake, status, live, started_at, state, log)
    values ((select location from public.characters where id = $1), $1, $2, array[$1::uuid], array[$2::uuid], 'duel', 0, 'active', true, now(), $3::jsonb, '[]') returning id`, [a.heroId, c.heroId, JSON.stringify(st())]);
  const run = async (state, call) => (await sql(`select (x).state st, (x).log log, (x).status from (select ${call} x from public.pvp_fights p where p.id = $1) q`, [id, JSON.stringify(state)]))[0];
  const P = `jsonb_populate_record(p, jsonb_build_object('state', $2::jsonb))`;
  const go = (state, who, deed) => run(state, `public.pvp_do(${P}, ${who}, '${deed}', ${1 - who})`);
  let r = await go(st(), 0, 'order:strike@me'); assert.deepEqual([r.st.f[0].swings, r.st.f[0].cm.n, r.st.f[0].cm.og], [2, 2, 3]);
  r = await go(st(), 0, 'order:shields'); assert.deepEqual([r.st.f[0].guard, r.st.f[0].swings], [true, 1]); assert.ok(r.st.f[0].shield > 0);
  r = await go(st({ pets: [{ id: 'dog', name: 'Dog', power: 0.5, verb: 'bites' }] }), 0, 'order:strike@pet'); assert.ok(r.st.f[1].hp < BIG); assert.equal(r.st.f[0].swings, 1);
  r = await go(st(), 0, 'order:focus'); r = await go(r.st, 0, 'attack'); assert.equal(r.st.f[1].fo.by.length, 1);
  // The banner: it stands for the side, it adds and takes off, a charge spends it, a step back drops it.
  r = await go(st(), 0, 'skill:plant_the_banner'); assert.deepEqual([r.st.ba.a, r.st.f[0].cm.n], [{ t: 3, by: '0', m: 5, d: 0.04, g: 0.03 }, 4]);
  const ba = { ba: { a: { t: -2, by: '0', m: 5, d: 0.04, g: 0.03 } } };
  const mul = async (s, i) => Number(await one(`select public.banner_ring(jsonb_populate_record(p, jsonb_build_object('state', $2::jsonb)), $3, $4) from public.pvp_fights p where id = $1`, [id, JSON.stringify(s), i, 1 - i]));
  assert.deepEqual([await mul(st({}, {}, {}, {}, ba), 0), await mul(st({}, {}, {}, {}, ba), 1)], [1.2, 0.85]);
  r = await go(st({}, {}, {}, {}, ba), 0, 'skill:charge_with_it'); assert.deepEqual([r.st.ba.a, r.st.f[0].cds.plant_the_banner, r.st.f[0].swings], [undefined, 3, 1]); assert.ok(r.st.f[1].hp < BIG);
  r = await go(st({}, {}, {}, {}, ba), 0, 'retreat'); assert.equal(r.st.ba.a, undefined);
  r = await run(st({}, {}, {}, {}, ba), `public.pvp_hit(${P}, 1, 0, 2, false, 'x hits', 'physical')`); assert.equal(r.st.ba.a, undefined, 'a heavy blow');
  r = await run(st({ guard: true }, {}, {}, {}, ba), `public.pvp_hit(${P}, 1, 0, 2, false, 'x hits', 'physical')`); assert.ok(r.st.ba.a);
  // The plan.
  r = await go(st(), 1, 'plan:gas'); assert.equal(r.st.f[1].cm.pl, 'gas'); r = await go(r.st, 1, 'guard'); assert.deepEqual([r.st.f[1].cm.ps, r.st.f[1].cm.fs], [1, 0.6]);
  r = await go(st({}, {}, {}, { pl: 'gsa', ps: 2 }), 1, 'attack'); assert.equal(r.st.f[1].cm.pl, undefined); assert.match(JSON.stringify(r.log), /plan strikes/);
  r = await go(st({}, {}, {}, { pl: 'gsa', ps: 0 }), 1, 'attack'); assert.match(JSON.stringify(r.log), /tears up/);
  r = await go(st(), 1, 'skill:countermand'); assert.deepEqual([r.st.f[0].weak, r.st.f[1].cm.n], [{ p: 0.4, t: 1 }, 2]);
  const j = await one(`select public.pvp_live_json(jsonb_populate_record(p, jsonb_build_object('state', $2::jsonb)), $3) from public.pvp_fights p where id = $1`, [id, JSON.stringify(st({}, {}, {}, { pl: 'gsa', ps: 1 }, ba)), a.heroId]);
  assert.deepEqual([j.fighters[1].cm.pl, j.fighters[1].cm.ps, j.ba.a.by], ['???', 1, '0']);
  // An ally who heard Strike! has one action more in their own turn, and what lasted for a turn is gone.
  r = await run(st({}, { xs: 1 }, {}, { fs: 0.6 }, { pos: 1 }), `public.pvp_begin(${P}, now())`); assert.ok(r.st.f[1].swings >= 2); assert.deepEqual([r.st.f[1].xs, r.st.f[1].cm.fs], [0, undefined]);
  await sql(`delete from public.pvp_fights where id = $1`, [id]);
});
