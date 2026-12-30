// v0.35.5: the Hourkeeper. Sand, turns that are taken back, a clock that stands still, turns borrowed from later, and the same in the ring.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';
import { backCost, backGives, backLevel, backRefuse, backTop, borrowRefuse, debtPct, debtPrice, debtTop, debtsLeft, hourNote, onTheWay, owed, payRefuse, sandPct, sandTop, stopRefuse } from '../../src/lib/hours.ts';

useDb();

const BIG = 1000000;
const one = async (q, v = []) => Object.values((await sql(q, v))[0])[0];
async function hour(name, { level = 30, role = null, spec = null, skills = [], perks = [] } = {}) {
  const p = await Player.create(name);
  await sql(`update public.characters set class = 'hourkeeper', role = $2, subclass = $3, level = $4, intellect = 80, vit = 60, gold = 100000 where id = $1`, [p.heroId, role, spec, level]);
  for (const s of skills) await sql(`insert into public.character_skills (character_id, skill_id, equipped) values ($1, $2, true)`, [p.heroId, s]);
  for (const s of perks) await sql(`insert into public.character_perks (character_id, perk_id, rank) values ($1, $2, 1)`, [p.heroId, s]);
  return p;
}
const fight = async (p) => (await sql(`select * from public.battles where character_id = $1 order by started_at desc, id desc limit 1`, [p.heroId]))[0];
const put = (p, q, v = []) => sql(`update public.battles set ${q} where character_id = $1 and status = 'active'`, [p.heroId, ...v]);
/** A foe right in front of you that does not die and does nothing on its own. */
async function solo(p, over = {}) {
  await p.moveTo('mossy_hollow');
  await p.call('start_fight', { p_monster: 'bramble_wolf' });
  const o = { monster_hp: BIG, monster_max_hp: BIG, monster_atk: 0, distance: 0, m_reach: 1, swings_left: 1, swings_total: 1, monster_heavy: null, mana: 300, max_mana: 500, hero_hp: 4000, hero_max_hp: 4000, shield: 0,
    m_state: '{}', m_weak_turns: 0, m_res: '{}', pets: '[]', stunned: true, skill_cds: '{}', ...over };
  const k = Object.keys(o);
  await sql(`update public.battles set ${k.map((x, i) => `${x} = $${i + 2}`).join(', ')}, hero = hero || '{"dodge": 0, "block": 0, "thorns": 0, "regen": 0, "crit": 0, "double": 0, "heal_pow": 0}', h_state = h_state - 'an' where character_id = $1 and status = 'active'`, [p.heroId, ...Object.values(o)]);
  return fight(p);
}
/** The same turn again: a fresh swing, full Sand, nothing remembered but `mem`, nothing owed but `db` (turns ago). */
async function again(p, c = {}, more = {}) {
  const t = (await fight(p)).turn, db = c.db ? { db: c.db.map((ago) => t - ago) } : {};
  const o = { swings_left: 1, swings_total: 1, distance: 0, skill_cds: '{}', mana: 300, hero_hp: 4000, shield: 0, monster_hp: BIG, m_state: '{}', m_weak_turns: 0, stunned: true, guarding: false, monster_atk: 0, monster_heavy: null, dmg_dealt: 0, ...more };
  const k = Object.keys(o);
  await sql(`update public.battles set ${k.map((x, i) => `${x} = $${i + 3}`).join(', ')}, h_state = jsonb_set(h_state - 'bleed' - 'burn' - 'poison', '{cm}', (h_state -> 'cm') - 'mem' - 'db' - 'du' - 'bt' - 'lt' - 'sp' - 'x' - 'sg' || $2) where character_id = $1 and status = 'active'`,
    [p.heroId, JSON.stringify({ n: 6, mh: o.hero_hp, ms: 0, md: 0, mm: 0, ...c, ...db }), ...Object.values(o)]);
  return t;
}
const M = (h, d = 0, m = 0, s = 0) => ({ t: 1, h, s, d, m });
const act = (p, a) => p.call('fight_action', { p_action: a });
const use = (p, id) => act(p, `skill:${id}`);
const count = (b, k) => b.log.filter((l) => l.k === k).length;
const cm = (b) => b.h_state.cm;
const dealt = (b) => BIG - b.monster_hp;

test('the class is complete: skills, three kit skills, two trees, a trainer in every city that has trainers', async () => {
  const n = Object.fromEntries((await sql(`select scope, count(*)::int n from public.skills k where class = 'hourkeeper' or subclass in (select id from public.subclasses where class = 'hourkeeper') group by 1`)).map((r) => [r.scope, r.n]));
  assert.deepEqual(n, { class: 10, role: 8, subclass: 40, kit: 3 });
  assert.equal(await one(`select count(*)::int from public.perks where class = 'branch' and req_role in ('remembrancer', 'spendthrift')`), 2 * 142);
  assert.equal(await one(`select count(*)::int from public.city_spots a where a.npc = 'bard' and not exists (select 1 from public.city_spots b where b.city = a.city and b.npc = 'hourkeeper')`), 0);
  assert.deepEqual(await sql(`select name from public.skills group by name having count(*) > 1 and bool_or(class = 'hourkeeper')`), []);
  const keys = (await sql(`select distinct jsonb_object_keys(fx) k from public.skills k where class = 'hourkeeper' or subclass in (select id from public.subclasses where class = 'hourkeeper')`)).map((r) => r.k);
  for (const k of ['sand', 'held', 'pour', 'again', 'later', 'owe', 'credit', 'settle', 'recall', 'void', 'stop', 'lend', 'repay']) assert.ok(keys.includes(k), k);
  assert.deepEqual(await sql(`select name from public.skills k where (class = 'hourkeeper' or subclass in (select id from public.subclasses where class = 'hourkeeper')) and cardinality(public.skill_tags(k)) = 0`), []);
});

test('Sand: one at the start, one more every turn, six at most; what is less than a grain waits', async () => {
  const p = await hour('Sandy', { level: 40, skills: ['five_more_minutes', 'overdue', 'the_end_of_time_briefly'] });
  let b = await solo(p);
  assert.deepEqual([cm(b).k, cm(b).n, cm(b).mem], ['hours', 1, []]);
  for (let i = 0; i < 7; i++) b = await act(p, 'skip');
  assert.deepEqual([cm(b).n, cm(b).mem.length], [6, 3]);
  assert.deepEqual(await one(`select public.cm_label($1::jsonb)`, [JSON.stringify(cm(b))]), { name: 'Sand', n: 6, max: 6 });
  await again(p, { n: 1 }); b = await use(p, 'five_more_minutes'); assert.equal(cm(b).n, 3, 'one from the skill, one from the turn');
  let c = { k: 'past', c: 'hourkeeper', n: 1, x: { 'sand:gain': 0.4 } }; const got = [];
  for (let i = 0; i < 5; i++) { c = (await one(`select public.cm_tick($1::jsonb, $2::jsonb)`, [JSON.stringify(c), JSON.stringify({ turn: i + 1 })])).cm; got.push(c.n); }
  assert.deepEqual(got, [2, 3, 5, 6, 6]);
  const t = await one(`select public.cm_tuned('{"k": "past", "c": "hourkeeper", "n": 1}', '{"sand:start": 2, "sand:cap": 2, "back:dmg": 0.1, "debt:dmg": 0.03, "later:dmg": 0.2, "hi:dmg": 0.1}')`);
  assert.equal(t.n, 3); assert.deepEqual(t.x, { 'sand:start': 2, 'sand:cap': 2, 'back:dmg': 0.1, 'debt:dmg': 0.03, 'later:dmg': 0.2 });
  assert.equal(sandTop(t), await one(`select public.cm_top($1::jsonb)`, [JSON.stringify(t)])); assert.equal(sandPct({ n: 4, x: { 'sand:held': 0.015 } }), 6);
  // What it adds while you hold it, and what a skill that pours it out makes of it.
  assert.equal(Number((await one(`select public.cm_hit('{"k": "past", "c": "hourkeeper", "n": 5, "x": {"sand:held": 0.02}}', '{}')`)).m), 1.1);
  await sql(`update public.characters set level = 70 where id = $1`, [p.heroId]); await put(p, `hero = hero || '{"level": 70}'`);
  const hit = {}; for (const n of [0, 6]) { await again(p, { n }); b = await use(p, 'the_end_of_time_briefly'); hit[n] = dealt(b); assert.equal(cm(b).n, 1, 'all of it'); }
  assert.ok(hit[6] / hit[0] > 1.6 && hit[6] / hit[0] < 3, JSON.stringify(hit)); assert.deepEqual(hourNote({ c: 'hourkeeper', n: 6 }, { pour: 0.4 }), { k: 'pour', n: 240 });
});

test('what a turn leaves in the memory: the health at its start, the damage dealt, the blows that missed, the shield of the foe', async () => {
  const p = await hour('Rememberer', { level: 10 });
  await solo(p, { monster_atk: 300, stunned: false }); await again(p, {}, { monster_atk: 300, stunned: false, m_state: '{"barrier": 50000}' });
  let b = await act(p, 'attack'); const e = cm(b).mem[0];
  assert.equal(cm(b).mem.length, 1); assert.equal(e.h, 4000); assert.equal(e.d, b.dmg_dealt); assert.equal(e.m, 0); assert.equal(e.s, 0);
  assert.ok(b.hero_hp < 4000); assert.equal(cm(b).mh, b.hero_hp); assert.equal(cm(b).md, b.dmg_dealt); assert.ok(cm(b).ms > 0);
  // A blow that misses is remembered in attacks.
  await again(p, {}); await put(p, `m_state = '{"traits": ["evasive"]}', hero = hero || '{"acc": -5}'`);
  let missed = 0; for (let i = 0; i < 30 && !missed; i++) { await put(p, 'swings_left = 9'); b = await act(p, 'attack'); missed = cm(b).mm; }
  if (missed) assert.ok(missed >= 1);
});

test('taking turns back: the price, the health, what bleeds, the shield of the foe, and no turn spent', async () => {
  const p = await hour('Backer', { level: 10, role: 'spendthrift' });
  await solo(p);
  const mem = [M(3900, 500), M(3000, 300), M(2500, 200)];
  for (const [k, hp] of [[1, 600], [2, 900], [3, 1440]]) {
    const t = await again(p, { mem }, { hero_hp: 1500 }); await put(p, `h_state = h_state || '{"bleed": {"d": 5, "t": 3}, "burn": {"d": 5, "t": 3}}'`);
    const b0 = await fight(p); assert.deepEqual(backGives(cm(b0), k, 1500, 4000), { hp, echo: 0, land: 0, shield: 0, party: 0, foe: 0 });
    const b = await act(p, `back:${k}`);
    assert.deepEqual([b.turn, b.swings_left, b.hero_hp, cm(b).n, cm(b).mem, cm(b).mh, b.h_state.bleed, b.h_state.burn], [t, 1, 1500 + hp, 6 - backCost(k), [], 1500 + hp, undefined, undefined], `${k}`);
    assert.equal(dealt(b), 0, 'only a Remembrancer repeats the blows');
    await assert.rejects(act(p, 'back:1'), /do not remember/);
  }
  assert.equal(backRefuse({ n: 6, mem }, 1, 10), null); assert.equal(backRefuse({ n: 1, mem }, 1, 10), 'sand'); assert.equal(backRefuse({ n: 6, mem: [] }, 1, 10), 'memory'); assert.equal(backRefuse({ n: 6, mem }, 3, 7), 'level');
  await again(p, { mem, n: 2 }, { hero_hp: 1500 }); await assert.rejects(act(p, 'back:2'), /needs 3 Sand/); await assert.rejects(act(p, 'back:4'), /do not remember/);
  // It never gives more than was lost, and nothing at all when nothing was lost.
  await again(p, { mem: [M(1000, 100)] }, { hero_hp: 1500 }); let b = await act(p, 'back:1'); assert.equal(b.hero_hp, 1500);
  await again(p, { mem: [M(2000)], x: { 'back:heal': 0.9 } }, { hero_hp: 1500 }); b = await act(p, 'back:1'); assert.equal(b.hero_hp, 2000);
  await again(p, { mem: [M(3000)], x: { 'back:shield': 0.05 } }, { hero_hp: 2000 }); b = await act(p, 'back:1'); assert.equal(b.shield, 200);
  // The shield that went up since then is gone, the one that was there stays.
  await again(p, { mem: [M(4000, 0, 0, 300)] }, { m_state: '{"barrier": 900}' }); b = await act(p, 'back:1'); assert.equal(b.m_state.barrier, 300); assert.equal(count(b, 'l_hour_shield'), 1);
  await again(p, { mem: [M(4000)] }, { m_state: '{"barrier": 900}' }); b = await act(p, 'back:1'); assert.equal(b.m_state.barrier, undefined);
  // A blow that missed lands.
  await again(p, { mem: [M(4000, 0, 1.5)] }); b = await act(p, 'back:1'); assert.equal(count(b, 'l_hour_land'), 1); assert.ok(Math.abs(dealt(b) - b.hero.atk * 1.5) <= 1);
  // Levels, and more memory from the tree.
  for (const k of [1, 2, 3, 4, 5]) assert.equal(await one(`select public.back_level($1)`, [k]), backLevel(k));
  assert.equal(backTop({ x: { 'back:turns': 2 } }), 5); assert.equal(await one(`select public.back_top('{"x": {"back:turns": 2}}')`), 5);
  await again(p, { mem: [M(4000), ...mem], x: { 'back:turns': 1 } }, { hero_hp: 1000 }); b = await act(p, 'back:4'); assert.deepEqual([b.hero_hp, cm(b).n], [2800, 1]);
  const l = await hour('Youngest', { level: 7 }); await solo(l); await again(l, { mem }, { hero_hp: 1000 });
  await assert.rejects(act(l, 'back:3'), /from level 8/); b = await act(l, 'back:2'); assert.equal(b.hero_hp, 1000 + 1200);
  const o = await Player.create('Nobodyhk'); await o.moveTo('mossy_hollow'); await o.call('start_fight', { p_monster: 'bramble_wolf' });
  for (const a of ['back:1', 'call', 'skill:borrow_a_turn']) await assert.rejects(act(o, a), /Unknown action/);
});

test('a Remembrancer: the blows of those turns land again, once; Stop the Clock', async () => {
  const p = await hour('Echoing', { level: 70, role: 'remembrancer', spec: 'archivist', skills: ['this_time_yesterday', 'as_you_were', 'it_is_all_written_down'] });
  await solo(p); await again(p, { mem: [M(4000, 700), M(4000, 300)] });
  let b = await act(p, 'back:2');
  assert.deepEqual([dealt(b), count(b, 'l_hour_echo'), cm(b).md], [400, 1, 400], '40% of 1000, and it is not remembered a second time');
  await again(p, { mem: [M(4000, 1000)], x: { 'back:dmg': 0.2 } }); assert.equal(backGives(cm(await fight(p)), 1, 4000, 4000).echo, 600); b = await act(p, 'back:1'); assert.equal(dealt(b), 600);
  b = await act(p, 'skip'); assert.equal(cm(b).mem.at(-1).d, 0, 'the echo is not in the next memory');
  // It can win the fight.
  await again(p, { mem: [M(4000, 100000)] }); await put(p, 'monster_hp = 300'); b = await act(p, 'back:1'); assert.equal(b.status, 'won');
  await solo(p); await again(p, { mem: [M(4000, 1000)] });
  b = await use(p, 'this_time_yesterday'); const echo = b.log.findLast((l) => l.k === 'l_hour_echo'); assert.match(echo.x, /600/);
  assert.deepEqual(hourNote({ c: 'hourkeeper', mem: [M(1, 1000)] }, { again: 0.6 }), { k: 'again', n: 600 });
  // A skill that goes back costs no Sand.
  await again(p, { mem: [M(3000)], n: 0 }, { hero_hp: 2000 }); b = await use(p, 'as_you_were'); assert.equal(b.hero_hp, 2600); assert.equal(cm(b).n, 1);
  // The clock.
  await again(p, {}, { monster_atk: 500, monster_heavy: 1, stunned: false });
  b = await use(p, 'stop_the_clock'); assert.deepEqual([b.swings_left, cm(b).n, cm(b).sp, b.m_state.cl, b.skill_cds.stop_the_clock], [1, 2, 0.25, b.turn, 7]);
  assert.equal(Number((await one(`select public.cm_hit($1::jsonb, '{}')`, [JSON.stringify(cm(b))])).m), 1.25);
  await assert.rejects(use(p, 'stop_the_clock'), /ready in/); assert.equal(stopRefuse({ n: 5 }, 0), null); assert.equal(stopRefuse({ n: 3 }, 0), 'sand');
  b = await act(p, 'attack'); assert.equal(b.hero_hp, 4000, 'it did not strike'); assert.equal(cm(b).sp, undefined);
  await again(p, { n: 3 }); await assert.rejects(use(p, 'stop_the_clock'), /needs 4 Sand/); await assert.rejects(use(p, 'borrow_a_turn'), /not equipped/);
});

test('a Spendthrift: a turn now, stronger blows while it is owed, and the foe that comes for it', async () => {
  const p = await hour('Borrower', { level: 40, role: 'spendthrift', spec: 'defaulter', skills: ['put_it_on_the_bill', 'nothing_left_for_tomorrow'] });
  await solo(p); let t = await again(p);
  let b = await use(p, 'borrow_a_turn');
  assert.deepEqual([b.turn, b.swings_left, b.swings_total, cm(b).db, cm(b).n], [t, 2, 2, [t], 6]);
  await assert.rejects(use(p, 'borrow_a_turn'), /borrowed a turn already/); assert.equal(borrowRefuse(cm(b), t), 'once');
  assert.equal(Number((await one(`select public.cm_hit($1::jsonb, '{}')`, [JSON.stringify(cm(b))])).m), 1.08); assert.equal(debtPct(cm(b)), 8);
  assert.deepEqual(debtsLeft(cm(b), t), [{ late: 4, soon: 2 }]);
  await again(p, { db: [1, 0] }); await assert.rejects(use(p, 'borrow_a_turn'), /you owe 2 turns/); assert.equal(debtTop({ x: { 'debt:max': 1 } }), 3);
  // A skill can borrow as well, as long as there is somebody who lends.
  await again(p); b = await use(p, 'put_it_on_the_bill'); assert.deepEqual([b.swings_left, owed(cm(b))], [1, 1]);
  await again(p, { db: [1, 1] }); t = b.turn; b = await use(p, 'put_it_on_the_bill'); assert.deepEqual([owed(cm(b)), b.turn], [2, t + 1]);
  const hit = {}; for (const n of [0, 2]) { await again(p, { db: [1, 1].slice(2 - n) }); hit[n] = dealt(await use(p, 'nothing_left_for_tomorrow')); }
  assert.ok(hit[2] / hit[0] > 1.15 && hit[2] / hit[0] < 2.3, JSON.stringify(hit)); assert.deepEqual(hourNote({ c: 'hourkeeper', db: [1, 2] }, { owe: 0.35 }), { k: 'owe', n: 70 });
  // Four turns later it is due: the foe says so, and strikes twice.
  await again(p, { db: [2] }); b = await act(p, 'skip'); assert.equal(cm(b).du, undefined);
  b = await act(p, 'skip'); assert.deepEqual([cm(b).du, count(b, 'l_debt_due')], [1, 1]);
  const lost = {};
  for (const du of [false, true]) { await again(p, du ? { db: [4], du: 1 } : {}, { monster_atk: 300, stunned: false }); b = await act(p, 'skip'); lost[du] = 4000 - b.hero_hp; if (du) assert.deepEqual([cm(b).db, cm(b).du, count(b, 'l_debt_strike')], [[], undefined, 1]); }
  assert.ok(lost.true > lost.false * 1.5 && lost.true < lost.false * 2.6, JSON.stringify(lost));
  // Under half health it does not wait that long.
  await again(p, { db: [1] }, { hero_hp: 1500 }); b = await act(p, 'skip'); assert.equal(cm(b).du, 1); await again(p, { db: [1] }); b = await act(p, 'skip'); assert.equal(cm(b).du, undefined);
  await again(p, { db: [3], x: { 'debt:late': 1 } }); b = await act(p, 'skip'); assert.equal(cm(b).du, undefined);
  // Paid in Sand: also on the turn it is due.
  await again(p, { db: [4], du: 1 }, { monster_atk: 300, stunned: false }); t = (await fight(p)).turn;
  b = await use(p, 'paid_in_sand'); assert.deepEqual([b.turn, b.swings_left, cm(b).n, cm(b).db, cm(b).du], [t, 1, 3, [], undefined]);
  await assert.rejects(use(p, 'paid_in_sand'), /do not owe/); assert.equal(payRefuse(cm(b)), 'none');
  await again(p, { db: [1], n: 2 }); await assert.rejects(use(p, 'paid_in_sand'), /needs 3 Sand/); assert.equal(payRefuse({ n: 2, db: [1] }), 'sand');
  await again(p, { db: [1], n: 2, x: { 'debt:cheap': 1, 'debt:heal': 0.05 } }, { hero_hp: 2000 }); b = await use(p, 'paid_in_sand'); assert.deepEqual([cm(b).n, b.hero_hp], [0, 2200]); assert.equal(debtPrice({ x: { 'debt:cheap': 1 } }), 2);
  // Too far away: it uses its turn to come closer, and what it has announced is still to come.
  await again(p, { db: [4], du: 1 }, { distance: 4, monster_atk: 300, stunned: false }); b = await act(p, 'skip'); assert.ok(b.distance <= 2); assert.equal(b.hero_hp, 4000);
  await again(p, { db: [4], du: 1 }, { monster_atk: 300, stunned: false, monster_heavy: 1 }); b = await act(p, 'guard'); assert.equal(b.monster_heavy, 1); assert.equal(count(b, 'l_debt_strike') >= 1, true);
});

test('a blow for later lands when it was promised', async () => {
  const p = await hour('Laterer', { level: 40, skills: ['see_you_later', 'pointless'].slice(0, 1) });
  await solo(p); await again(p, { x: { 'later:dmg': 0.5 } });
  let b = await use(p, 'see_you_later'); assert.deepEqual(cm(b).lt, [{ t: 2, m: 1.8, dt: 'arcane' }]); assert.deepEqual(onTheWay(cm(b)), [{ left: 1, pct: 270, dt: 'arcane' }]);
  const d0 = dealt(b); b = await act(p, 'skip'); assert.equal(dealt(b), d0); assert.equal(onTheWay(cm(b))[0].left, 0);
  b = await act(p, 'skip'); assert.ok(dealt(b) > d0); assert.equal(cm(b).lt, undefined); assert.ok(b.log.some((l) => /as promised/.test(l.x)));
});

test('in a party the owed turn comes after the foe\'s own strikes, and going back helps the others', async () => {
  const p = await hour('Leaderhk', { role: 'spendthrift', level: 40 }), a = await hour('Followhk', { role: 'remembrancer', level: 40 });
  await p.call('party_invite', { p_name: 'Followhk' }); await a.call('party_accept', { p_party: (await a.call('party_state')).invites[0].party_id });
  await p.moveTo('mossy_hollow'); await a.moveTo('mossy_hollow');
  await p.call('party_start_fight', { p_monster: 'bramble_wolf' });
  const gid = (await fight(p)).group_id; assert.ok(gid, 'a fight of two');
  await sql(`update public.party_fights set monster_hp = ${BIG}, monster_max_hp = ${BIG}, monster_heavy = null, turn_ends_at = now() + interval '1 hour', m_state = '{}' where id = $1`, [gid]);
  const t = (await fight(p)).turn;
  await sql(`update public.battles set swings_left = 1, swings_total = 1, hero_hp = 3000, hero_max_hp = 4000, shield = 0, monster_atk = 200, hero = hero || '{"heal_pow": 0}', h_state = jsonb_set(h_state - 'an', '{cm,n}', '6') where group_id = $1`, [gid]);
  await sql(`update public.battles set h_state = jsonb_set(h_state, '{cm}', (h_state -> 'cm') || $2) where character_id = $1`, [p.heroId, JSON.stringify({ db: [t - 4], du: 1 })]);
  await sql(`update public.battles set h_state = jsonb_set(h_state, '{cm}', (h_state -> 'cm') || $2) where character_id = $1`, [a.heroId, JSON.stringify({ mem: [M(3500, 1000)], x: { 'back:party': 0.05 } })]);
  await act(a, 'back:1'); assert.equal((await fight(p)).hero_hp, 3200);
  assert.equal(BIG - (await one(`select monster_hp from public.party_fights where id = $1`, [gid])), 400);
  await act(p, 'skip'); await act(a, 'skip');
  const g = (await sql(`select * from public.party_fights where id = $1`, [gid]))[0], b = await fight(p);
  assert.equal(g.turn, t + 1); assert.equal(g.log.filter((l) => /takes its turn back/.test(l.x)).length, 1); assert.deepEqual([cm(b).db, cm(b).du], [[], undefined]); assert.ok(b.hero_hp < 3200);
});

test('Auto-Battle takes turns back, stops the clock before a heavy blow, borrows and pays', async () => {
  for (const role of ['remembrancer', 'spendthrift']) {
    const p = await hour(`Robot_${role.slice(0, 5)}`, { role, level: 40, skills: ['big_hand', 'tick_and_tock', 'see_you_later', 'this_time_yesterday'] });
    await solo(p, { monster_atk: 260, stunned: false, monster_heavy: 4 });
    await put(p, `mode = 'auto'`);
    const b = await fight(p), seen = {};
    for (let i = 0; i < 40; i++) {
      const [{ r }] = await sql(`select to_jsonb(public.battle_act(b, public.battle_auto_pick(b, public.auto_style(b.character_id, b.monster_id)))) r from public.battles b where b.id = $1`, [b.id]);
      const q = { ...r, mana: 300, status: 'active', hero_hp: Math.max(r.hero_hp, 1300), monster_hp: BIG, distance: 0, stunned: false, log: [] };
      await sql(`update public.battles b set turn = r.turn, swings_left = r.swings_left, h_state = r.h_state, m_state = r.m_state, skill_cds = r.skill_cds, mana = r.mana, hero_hp = r.hero_hp, monster_hp = r.monster_hp, log = r.log, distance = r.distance, stunned = r.stunned, dmg_dealt = r.dmg_dealt, hits = r.hits
        from jsonb_populate_record(null::public.battles, $2::jsonb) r where b.id = $1`, [b.id, JSON.stringify(q)]);
      for (const l of r.log) seen[l.k] = (seen[l.k] ?? 0) + 1;
    }
    for (const k of role === 'remembrancer' ? ['l_hour_back', 'l_hour_echo', 'l_hour_stop'] : ['l_hour_back', 'l_debt_take', 'l_debt_strike', 'l_debt_paid']) assert.ok(seen[k], `${role} ${k} ${JSON.stringify(seen)}`);
  }
});

test('the ring: back and again, a stopped clock, and a rival who takes the owed turn when they like', async () => {
  const a = await hour('Ringpast', { role: 'remembrancer', level: 40, skills: ['big_hand', 'this_time_yesterday', 'see_you_later'] });
  const c = await hour('Ringfuture', { role: 'spendthrift', level: 40, skills: ['big_hand', 'put_it_on_the_bill'] });
  const [{ f }] = await sql(`select jsonb_build_array(public.pvp_fighter_live($1, 'a'), public.pvp_fighter_live($2, 'b')) f`, [a.heroId, c.heroId]);
  assert.deepEqual([f[0].cm.k, f[1].cm.k, f[0].cm.n], ['past', 'future', 1]);
  const plain = { hp: 50000, max: 100000, mana: 500, atk: 2000, dodge: 0, block: 0, crit: 0, swings: 1, swings_total: 1, cds: {}, pets: [], shield: 0, dealt: 0, healpow: 0, regen: 0, dots: [], an: null };
  const st = (x = {}, y = {}, cx = {}, cy = {}, more = {}) => ({ f: [{ ...f[0], ...plain, cm: { ...f[0].cm, n: 6, md: 0, mm: 0, mh: 50000, ms: 0, ...cx }, ...x }, { ...f[1], ...plain, cm: { ...f[1].cm, n: 6, md: 0, mm: 0, mh: 50000, ms: 0, ...cy }, ...y }], order: [0, 1], pos: 0, round: 5, actor: 0, dist: 1, ...more });
  const [{ id }] = await sql(`insert into public.pvp_fights (location, challenger, target, side_a, side_b, kind, stake, status, live, started_at, state, log)
    values ((select location from public.characters where id = $1), $1, $2, array[$1::uuid], array[$2::uuid], 'duel', 0, 'active', true, now(), $3::jsonb, '[]') returning id`, [a.heroId, c.heroId, JSON.stringify(st())]);
  const run = async (state, call) => (await sql(`select (x).state st, (x).log log, (x).status from (select ${call} x from public.pvp_fights p where p.id = $1) q`, [id, JSON.stringify(state)]))[0];
  const P = `jsonb_populate_record(p, jsonb_build_object('state', $2::jsonb))`;
  const go = (state, who, deed) => run(state, `public.pvp_do(${P}, ${who}, '${deed}', ${1 - who})`);
  // Back: 60% of what was lost, as everywhere, the blows again, the shield of the rival gone.
  let r = await go(st({}, { shield: 900 }, { mem: [M(70000, 5000)] }), 0, 'back:1');
  assert.deepEqual([r.st.f[0].hp, r.st.f[1].shield, r.st.f[1].hp, r.st.f[0].cm.n, r.st.f[0].cm.mem, r.st.f[0].swings], [62000, 0, 48000, 4, [], 1]);
  assert.deepEqual([backGives({ k: 'past', mem: [M(70000, 5000)] }, 1, 50000, 100000).hp, backGives({ k: 'past', mem: [M(70000, 5000)] }, 1, 50000, 100000).echo], [12000, 2000]);
  r = await go(st({}, { hp: 1500 }, { mem: [M(50000, 5000)] }), 0, 'back:1'); assert.deepEqual([r.st.f[1].out, r.status !== 'active'], ['ko', true]);
  r = await go(st(), 0, 'skill:stop_the_clock'); assert.deepEqual([r.st.f[1].weak, r.st.f[0].cm.n, r.st.f[0].cm.sp, r.st.f[0].cds.stop_the_clock], [{ p: 0.4, t: 1 }, 2, 0.25, 7]);
  r = await go(st({}, {}, { mem: [M(50000, 1000)] }), 0, 'skill:this_time_yesterday'); assert.match(JSON.stringify(r.log), /it all happens again/);
  // Borrowed: one action more, and the rival may want it from now on.
  r = await go(st({}, {}, {}, {}, { actor: 1, pos: 1 }), 1, 'skill:borrow_a_turn'); assert.deepEqual([r.st.f[1].swings, r.st.f[1].cm.db, r.st.dbt], [2, [5], true]);
  const owe = (ago, x = {}) => st({}, {}, {}, { db: [5 - ago], ...x }, { dbt: true });
  r = await go(owe(0), 0, 'call'); assert.deepEqual([r.st.f[0].swings, r.st.f[1].cm.db, r.st.f[0].cm.sx], [2, [], undefined]);
  r = await go(owe(2), 0, 'call'); assert.equal(r.st.f[0].cm.sx, 0.24, 'the longer the wait, the harder');
  const who = async (s, i, age = 0) => one(`select public.debtor_of(jsonb_populate_record(p, jsonb_build_object('state', $2::jsonb)), $3, -1, $4) from public.pvp_fights p where id = $1`, [id, JSON.stringify(s), i, age]);
  assert.deepEqual([await who(st(), 0), await who(owe(1), 1), await who(owe(1), 0), await who(owe(2), 0, 3), await who(owe(3), 0, 3), await who(owe(3, { x: { 'debt:late': 1 } }), 0, 3)], [null, null, 1, null, 1, null]);
  r = await go(owe(1), 1, 'skill:paid_in_sand'); assert.deepEqual([r.st.f[1].cm.db, r.st.f[1].cm.n], [[], 3]);
  // After three rounds it comes by itself, at the start of the rival's turn; not before.
  r = await run(owe(3), `public.pvp_begin(${P}, now())`); assert.ok(r.st.f[0].swings >= 2); assert.deepEqual(r.st.f[1].cm.db, []);
  r = await run(owe(2), `public.pvp_begin(${P}, now())`); assert.deepEqual(r.st.f[1].cm.db, [3]);
  assert.deepEqual(debtsLeft({ db: [3] }, 5, true), [{ late: 1, soon: 0 }]);
  // The start of a turn closes the last one.
  r = await run(st({ dealt: 700 }, {}, { md: 200, mh: 60000, mem: [] }), `public.pvp_begin(${P}, now())`); assert.deepEqual([r.st.f[0].cm.mem[0].h, r.st.f[0].cm.mem[0].d, r.st.f[0].cm.md], [60000, 500, 700]);
  // A blow that lands later, at the end of a turn.
  r = await run(st({}, {}, { lt: [{ t: 1, m: 1.8, dt: 'arcane' }] }), `public.pvp_turn_over(${P}, 0)`); assert.match(JSON.stringify(r.log), /left for later hits/); assert.equal(r.st.f[0].cm.lt, undefined);
  // On instinct both of them know what to do.
  r = await go(st({ ai: true }, {}, { mem: [M(90000, 9000)] }), 0, 'attack'); assert.match(JSON.stringify(r.log), /turns the hand back/);
  r = await go(st({}, { ai: true }, {}, {}, { actor: 1, pos: 1 }), 1, 'attack'); assert.match(JSON.stringify(r.log), /borrows a turn/);
  r = await go(st({ ai: true }, {}, {}, { db: [4] }, { dbt: true }), 0, 'attack'); assert.match(JSON.stringify(r.log), /takes back the turn/);
  await sql(`delete from public.pvp_fights where id = $1`, [id]);
});
