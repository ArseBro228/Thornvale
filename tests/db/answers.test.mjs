// v0.34.6: answers, the skill that fires by itself on the enemy's turn.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const BIG = 100000;
const ROLE = { warden: 'warlord', arcanist: 'elementalist', ranger: null, priest: null, monk: null, necromancer: null, druid: null, bard: null };

async function hero(name, cls, { level = 24, answer = null } = {}) {
  const p = await Player.create(name);
  const role = ROLE[cls] ?? (await sql(`select role from public.subclasses where class = $1 order by role limit 1`, [cls]))[0].role;
  await sql(`update public.characters set level = $2, class = $3, role = $4 where id = $1`, [p.heroId, level, cls, role]);
  if (answer) await p.call('set_answer', { p_answer: answer });
  return p;
}
/** A foe that does not die, right in front of you, with a known blow. */
const calm = (p, over = {}) => {
  const o = { monster_hp: BIG, monster_max_hp: BIG, monster_atk: 60, distance: 0, m_reach: 1, swings_left: 1, swings_total: 1, monster_heavy: null, mana: 300, max_mana: 500,
    hero_hp: 2000, hero_max_hp: 2000, shield: 0, m_state: '{"x": 1}', m_weak_turns: 0, m_res: '{}', pets: '[]', stunned: false, ...over };
  const keys = Object.keys(o);
  return sql(`update public.battles set ${keys.map((k, i) => `${k} = $${i + 2}`).join(', ')}, hero = hero || '{"dodge": 0, "block": 0, "thorns": 0, "regen": 0, "crit": 0}'
    where character_id = $1 and status = 'active'`, [p.heroId, ...keys.map((k) => o[k])]);
};
async function solo(p, over) {
  await p.moveTo('mossy_hollow');
  await p.call('start_fight', { p_monster: 'bramble_wolf' });
  await calm(p, over);
}
const set = (p, q, v = []) => sql(`update public.battles set ${q} where character_id = $1 and status = 'active'`, [p.heroId, ...v]);
const codes = (b, k) => b.log.map((l) => l.k).filter((x) => x === k).length;
const wait = (p) => p.call('fight_action', { p_action: 'skip' });
const heavy = '{"next": "heavy"}';

test('three answers for every class, at levels 12, 18 and 24, each with something to do', async () => {
  const rows = await sql(`select * from public.answers order by class, sort`);
  const classes = [...new Set(rows.map((r) => r.class))];
  assert.equal(rows.length, 3 * classes.length);
  assert.equal(new Set(rows.map((r) => r.name)).size, rows.length);
  assert.deepEqual(classes, (await sql(`select distinct class c from public.subclasses order by 1`)).map((r) => r.c));
  for (const c of classes) assert.deepEqual(rows.filter((r) => r.class === c).map((r) => r.min_level), [12, 18, 24], c);
  const states = (await sql(`select id from public.combo_states`)).map((r) => r.id);
  for (const r of rows) {
    assert.ok(Object.keys(r.fx).length > 0 && r.trig.length > 0, r.id);
    assert.ok(!r.fx.opens || states.includes(r.fx.opens), r.id);
    assert.equal(!!r.fx.brace, r.trig.includes('heavy'), `${r.id}: an answer to an announced blow braces`);
    assert.equal(!!r.fx.save, r.trig.includes('death'), r.id);
    assert.ok(!r.ally || !r.fx.hit, `${r.id}: a friend's answer helps, it does not strike`);
  }
  assert.deepEqual(rows.filter((r) => /\byou/i.test(r.line)).map((r) => r.id), [], 'the log line also reads right in a party');
  assert.deepEqual(await sql(`select name from public.answers where name in (select name from public.skills union select name from public.perks)`), []);
});

test('readying an answer: from level 12, only your class, only what your level allows, not in a fight', async () => {
  const p = await hero('Novice', 'warden', { level: 11 });
  assert.equal((await p.call('get_my_state')).answer, null);
  await solo(p);
  assert.equal((await sql(`select h_state -> 'an' a from public.battles where character_id = $1`, [p.heroId]))[0].a, null);
  await sql(`delete from public.battles where character_id = $1`, [p.heroId]);
  await assert.rejects(p.call('set_answer', { p_answer: 'shield_catch' }), /You need level 12 for Shield Catch/);
  await sql(`update public.characters set level = 18 where id = $1`, [p.heroId]);
  assert.equal((await p.call('get_my_state')).answer, 'shield_catch', 'the first one is ready without a choice');
  await assert.rejects(p.call('set_answer', { p_answer: 'last_wall' }), /You need level 24/);
  await assert.rejects(p.call('set_answer', { p_answer: 'mercy' }), /does not know that answer/);
  await p.call('set_answer', { p_answer: 'blood_debt' });
  assert.equal((await p.call('get_my_state')).answer, 'blood_debt');
  await solo(p);
  await assert.rejects(p.call('set_answer', { p_answer: 'shield_catch' }), /Finish your fight first/);
});

test('an announced blow: Shield Catch halves it, strikes back, opens Off balance and rests for 6 turns', async () => {
  const p = await hero('Catcher', 'warden', { answer: 'shield_catch' });
  await solo(p, { m_state: heavy });
  const t0 = (await sql(`select turn from public.battles where character_id = $1 and status = 'active'`, [p.heroId]))[0].turn;
  let b = await wait(p);
  assert.equal(codes(b, 'l_answer'), 1, JSON.stringify(b.log));
  assert.match(b.log.find((l) => l.k === 'l_for').x, /defended, half/);
  assert.ok(b.monster_hp < BIG, 'it hit back');
  assert.equal(b.m_state.cs.offbalance.by, p.heroId);
  assert.deepEqual([b.h_state.an.id, b.h_state.an.r], ['shield_catch', t0 + 6]);
  // Not again until it is ready.
  await calm(p, { m_state: heavy });
  b = await wait(p);
  assert.equal(codes(b, 'l_answer'), 1);
  await set(p, `turn = $2, m_state = '${heavy}'`, [t0 + 6]);
  b = await wait(p);
  assert.equal(codes(b, 'l_answer'), 2);
  // A plain blow does not call it.
  await set(p, `turn = $2, m_state = '{"x": 1}'`, [t0 + 20]);
  b = await wait(p);
  assert.equal(codes(b, 'l_answer'), 2);
});

test('defending yourself saves the answer for later', async () => {
  const p = await hero('Careful', 'warden', { answer: 'shield_catch' });
  await solo(p, { m_state: heavy });
  const b = await p.call('fight_action', { p_action: 'guard' });
  assert.equal(codes(b, 'l_answer'), 0);
  assert.equal(b.h_state.an.r, 0);
});

test('what an answer opened can be cashed in on your own turn', async () => {
  const p = await hero('Chilly', 'arcanist', { answer: 'ice_skin' });
  await sql(`insert into public.character_skills (character_id, skill_id, equipped) values ($1, 'r_flame_lance', true)`, [p.heroId]);
  await solo(p);
  let b = await wait(p);
  assert.ok(b.m_state.cs.chilled && b.m_weak_turns === 2 && Number(b.m_weak_pct) === 0.25, JSON.stringify(b.m_state));
  b = await p.call('fight_action', { p_action: 'skill:r_flame_lance' });
  assert.equal(b.log.find((l) => l.k === 'l_combo').p[0], 'Meltdown');
});

test('a foe that steps up: Blink sets it on fire and takes you 3 steps away', async () => {
  const p = await hero('Blinker', 'arcanist', { answer: 'blink' });
  await solo(p, { distance: 3, m_reach: 1, m_move: 2 });
  const b = await wait(p);
  assert.equal(codes(b, 'l_closes_in_can_reach'), 1, JSON.stringify(b.log));
  assert.equal(b.distance, 4);
  assert.ok(b.m_state.cs.burning && b.monster_hp < BIG);
  assert.equal(b.hero_hp, 2000);
});

test('a slipped blow, a wound, little health: Open Palm, Iron Breath and Second Spring', async () => {
  const monk = await hero('Palmer', 'monk', { answer: 'open_palm' });
  await solo(monk);
  await set(monk, `hero = hero || '{"dodge": 1}'`);
  let b = await wait(monk);
  assert.ok(codes(b, 'l_answer') === 1 && b.m_state.cs.offbalance && b.monster_hp < BIG, JSON.stringify(b.log));
  const m2 = await hero('Breather', 'monk', { answer: 'iron_breath' });
  await solo(m2);
  b = await wait(m2);
  assert.ok(b.shield > 0 && b.mana > 340, `${b.shield} ${b.mana}`);
  const d = await hero('Springer', 'druid', { answer: 'second_spring' });
  await solo(d);
  b = await wait(d);
  assert.equal(codes(b, 'l_answer'), 0, 'a scratch does not call it');
  await set(d, `hero_hp = 650`);
  b = await wait(d);
  assert.equal(b.log.find((l) => l.k === 'l_answer_heal').p[0], 500);
});

test('Turn the River breaks a foe that is one crack short, and the blow never lands', async () => {
  const p = await hero('River', 'monk', { answer: 'turn_the_river' });
  await solo(p, { m_state: '{"next": "heavy", "po": {"m": 3, "n": 2}}' });
  const b = await wait(p);
  assert.equal(codes(b, 'l_poise_break'), 1);
  assert.equal(codes(b, 'l_for'), 0);
  assert.equal(b.hero_hp, 2000);
});

test('a killing blow: Not Yet, once a fight; Borrowed Breath also strikes, and the foe can fall to it', async () => {
  const p = await hero('Stubborn', 'priest', { answer: 'not_yet' });
  await solo(p, { monster_atk: 99999 });
  let b = await wait(p);
  assert.equal(b.status, 'active');
  assert.deepEqual([b.hero_hp, b.shield], [100, 400]);
  b = await wait(p);
  assert.equal(b.status, 'lost', 'only once');
  const n = await hero('Gasper', 'necromancer', { answer: 'borrowed_breath' });
  await solo(n, { monster_atk: 99999, monster_hp: 5, m_state: '{"cs": {}, "x": 1}' });
  b = await wait(n);
  assert.equal(b.status, 'won', JSON.stringify(b.log.slice(-6)));
});

test('a death answer to a blow from the flank keeps the pack in order', async () => {
  const n = await hero('Flanked', 'necromancer', { answer: 'borrowed_breath' });
  const rat = { id: 'thornrat', name: 'Thornrat', level: 5, hp: 500, mx: 500, atk: 99999, dtype: 'physical', res: {}, kind: 'normal', traits: [], moves: [], every: 0, arrive: 0, in: true };
  await solo(n, { monster_atk: 1, monster_hp: 5, monster_max_hp: 50, m_state: JSON.stringify({ pack: [rat], pack_n: 1 }) });
  await set(n, `m_state = m_state || '{"x": 2}'`);
  const b = await wait(n);
  assert.equal(b.status, 'active', JSON.stringify(b.log.slice(-6)));
  assert.equal(b.monster_name, 'Thornrat', 'the wolf fell to the answer and the rat stepped up');
  assert.equal((b.m_state.pack ?? []).length, 0);
});

test('a party: the healer answers for a friend, and a weakening stays on the shared foe', async () => {
  const lead = await hero('Frontman', 'necromancer', { answer: 'grave_grasp' }), mate = await hero('Nurse', 'priest', { answer: 'mercy' });
  await lead.call('party_invite', { p_name: 'Nurse' });
  await mate.call('party_accept', { p_party: (await mate.call('party_state')).invites[0].party_id });
  await lead.moveTo('mossy_hollow'); await mate.moveTo('mossy_hollow');
  await lead.call('party_start_fight', { p_monster: 'bramble_wolf' });
  const [{ id }] = await sql(`select group_id id from public.battles where character_id = $1 and status = 'active'`, [lead.heroId]);
  await sql(`update public.party_fights set monster_hp = ${BIG}, monster_max_hp = ${BIG}, strikes = 1, m_state = '{"x": 1}' where id = $1`, [id]);
  for (const p of [lead, mate]) await calm(p);
  // Only the leader stands where it can be hit.
  const strike = async () => {
    await sql(`do $$ declare g public.party_fights; begin select * into g from public.party_fights where id = ${id}; g := public.party_monster_turn(g); perform public.party_fight_save(g); end $$`);
    return (await sql(`select * from public.party_fights where id = $1`, [id]))[0];
  };
  let g, tries = 0;
  do { await sql(`update public.battles set h_state = h_state || '{"an": {"id": "grave_grasp", "r": 0}}' where character_id = $1`, [lead.heroId]); g = await strike(); } while (!g.log.some((l) => /Grave Grasp/.test(l.x)) && ++tries < 30);
  assert.match(g.log.find((l) => /Grave Grasp/.test(l.x)).x, /^Frontman answers: Grave Grasp!/);
  assert.ok(g.m_weak_turns >= 2, `weakened for ${g.m_weak_turns}`);
  assert.ok(g.m_state.cs.cursed);
  // The friend is close to falling: Mercy.
  tries = 0;
  do {
    await sql(`update public.battles set hero_hp = 400, h_state = h_state - 'an' where character_id = $1 and status = 'active'`, [lead.heroId]);
    await sql(`update public.battles set hero_hp = 2000, h_state = h_state || '{"an": {"id": "mercy", "r": 0}}' where character_id = $1 and status = 'active'`, [mate.heroId]);
    g = await strike();
  } while (!g.log.some((l) => /Nurse answers for/.test(l.x)) && ++tries < 30);
  const line = g.log.find((l) => /Nurse answers for/.test(l.x));
  assert.ok(line, 'Mercy came');
  assert.match(line.x, /Nurse answers for Frontman: Mercy!/);
  const [{ an, turn }] = await sql(`select h_state -> 'an' an, turn from public.battles where character_id = $1 and status = 'active'`, [mate.heroId]);
  assert.ok(an.r > turn, 'it rests now');
});

test('the ring: answers come weaker, never answer each other, and a rival cannot see what you have ready', async () => {
  const a = await hero('Attacker', 'warden', { answer: 'blood_debt' }), c = await hero('Defender', 'arcanist', { answer: 'ice_skin' }), n = await hero('Healer', 'priest', { answer: 'not_yet' });
  const [{ f }] = await sql(`select jsonb_build_array(public.pvp_fighter_live($1, 'a'), public.pvp_fighter_live($2, 'b'), public.pvp_fighter_live($3, 'b')) f`, [a.heroId, c.heroId, n.heroId]);
  assert.equal(f[1].an.id, 'ice_skin');
  for (const x of f) { x.hp = x.max = 2000; x.dodge = 0; x.block = 0; x.thorns = 0; x.crit = 0; x.shield = 0; }
  const mk = async (over, mult = 1) => {
    const g = f.map((x, i) => ({ ...x, ...(over[i] ?? {}) }));
    const [{ id }] = await sql(`insert into public.pvp_fights (location, challenger, target, side_a, side_b, kind, stake, status, live, started_at, state, log)
      values ('hearthmoor', $1, $2, array[$1]::uuid[], array[$2, $3]::uuid[], 'duel', 0, 'active', true, now(), $4, '[]') returning id`,
      [a.heroId, c.heroId, n.heroId, JSON.stringify({ f: g, order: [0, 1, 2], pos: 0, round: 2, dist: 1, actor: 0 })]);
    const [{ st, log }] = await sql(`select (x).state st, (x).log log from (select public.pvp_hit(p, 0, 1, ${mult}, false, 'Test hits') x from public.pvp_fights p where id = $1) q`, [id]);
    const seen = async (who) => (await sql(`select public.pvp_live_json(p, $2) j from public.pvp_fights p where id = $1`, [id, who.heroId]))[0].j;
    const out = { st, log: log.map((l) => l.x), mine: await seen(c), rival: await seen(a) };
    await sql(`delete from public.pvp_fights where id = $1`, [id]);
    return out;
  };
  let r = await mk({});
  assert.ok(r.log.some((x) => /^Defender answers: Ice Skin!/.test(x)), r.log.join('\n'));
  assert.ok(r.st.f[0].cs.chilled && r.st.f[0].weak.p === 0.25);
  assert.ok(!r.log.some((x) => /Blood Debt/.test(x)), 'no answer to an answer');
  assert.equal(r.mine.me.an.id, 'ice_skin');
  assert.ok(!JSON.stringify(r.rival).includes('ice_skin'), 'hidden');
  // A blow back.
  r = await mk({ 1: { an: { id: 'bramble_skin', r: 0 } } });
  assert.ok(r.st.f[0].hp < 2000 && !r.log.some((x) => /Blood Debt/.test(x)), r.log.join('\n'));
  // A big blow is halved.
  const full = await mk({ 1: { an: null } }, 3), half = await mk({ 1: { an: { id: 'bark_up', r: 0 } } }, 3);
  const lost = (x) => 2000 - x.st.f[1].hp;
  assert.ok(lost(half) < lost(full) * 0.75, `${lost(full)} -> ${lost(half)}`);
  // An ally does not let you fall.
  r = await mk({ 1: { hp: 1, an: null } });
  assert.ok(r.log.some((x) => /^Healer answers for Defender: Not Yet!/.test(x)), r.log.join('\n'));
  assert.equal(r.st.f[1].out ?? null, null);
  assert.equal(r.st.f[1].hp, 100);
});

test('Auto-Battle uses answers too', async () => {
  const p = await hero('Sleeper', 'warden', { answer: 'blood_debt' });
  await p.moveTo('mossy_hollow');
  await sql(`select set_config('request.jwt.claim.sub', $1, true)`, [p.userId]);
  const [{ log }] = await sql(`select (public.battle_autoplay(public.battle_new($1, (select id from public.monsters where level = 24 and kind = 'normal' order by id limit 1), 'auto'), public.default_auto_style())).log`, [p.heroId]);
  assert.ok(log.some((l) => l.k === 'l_answer'), JSON.stringify(log.map((l) => l.k)));
});
