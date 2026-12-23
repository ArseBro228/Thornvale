// v0.34.5: skill combos, duets, chains, Poise, grand combos and the Combo book.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import pg from 'pg';
import { useDb, Player, sql } from './helpers.mjs';
import { opens, plan, STATES, TYPES } from '../../src/lib/combos.ts';

useDb();

const NOVA = 'r_frost_nova', LANCE = 'r_flame_lance', SHOCK = 'r_thunderclap', ROT = 'r_withering_curse', SIPHON = 'r_soul_siphon';
const BIG = 100000;

async function hero(name, { cls = 'arcanist', role = 'elementalist', level = 20, skills = [] } = {}) {
  const p = await Player.create(name);
  await sql(`update public.characters set level = $2, class = $3, role = $4 where id = $1`, [p.heroId, level, cls, role]);
  for (const s of skills) await sql(`insert into public.character_skills (character_id, skill_id, equipped) values ($1, $2, true)`, [p.heroId, s]);
  return p;
}
async function solo(p, extra = {}) {
  await p.moveTo('mossy_hollow');
  await p.call('start_fight', { p_monster: 'bramble_wolf' });
  await calm(p, extra);
}
/** A foe that neither dies nor hurts much, everything in reach and ready. */
const calm = (p, { ms = null } = {}) => sql(`update public.battles set monster_hp = ${BIG}, monster_max_hp = ${BIG}, monster_atk = 1, hero_hp = hero_max_hp, mana = 500, max_mana = 500,
    distance = 0, swings_left = 1, swings_total = 1, skill_cds = '{}', m_res = '{}', m_state = coalesce($2::jsonb, m_state) where character_id = $1 and status = 'active'`, [p.heroId, ms && JSON.stringify(ms)]);
const row = async (p) => (await sql(`select * from public.battles where character_id = $1 order by id desc limit 1`, [p.heroId]))[0];
const codes = (b) => b.log.map((l) => l.k).filter(Boolean);
const cast = async (p, s) => {
  await sql(`update public.battles set skill_cds = '{}', mana = 500, swings_left = greatest(1, swings_left) where character_id = $1 and status = 'active'`, [p.heroId]);
  return p.call('fight_action', { p_action: `skill:${s}` });
};
const book = async (p) => (await p.call('combo_book'));

test('the client reads every skill the way the server does', async () => {
  const rows = await sql(`select to_jsonb(s) j, public.combo_opens(s) op from public.skills s`);
  assert.deepEqual(rows.filter((r) => opens(r.j) !== r.op).map((r) => [r.j.id, opens(r.j), r.op]), []);
  assert.ok(rows.filter((r) => r.op).length > 200 && rows.filter((r) => !r.op && r.j.mult > 0).length > 250);
  for (const st of STATES) for (const ty of TYPES) for (const alone of [true, false]) for (const venom of [true, false]) {
    const [{ j }] = await sql(`select public.combo_plan($1, $2, 0.5, $3, $4, 1, false, 0) j`, [st.id, ty, alone, venom]);
    assert.deepEqual(plan(st.id, ty, { hp: 0.5, alone, venom }), j, `${st.id} + ${ty}`);
  }
});

test('49 named combos, and every subclass can both open and cash in', async () => {
  const [{ n, d }] = await sql(`select count(*)::int n, count(distinct name)::int d from public.combos`);
  assert.deepEqual([n, d], [49, 49]);
  const rows = await sql(`select u.id,
      count(*) filter (where public.combo_opens(s) is not null)::int o, count(*) filter (where public.combo_opens(s) is null and s.mult > 0)::int c
    from public.subclasses u join public.skills s on (s.scope = 'class' and s.class = u.class) or (s.scope = 'role' and s.role = u.role) or (s.scope = 'subclass' and s.subclass = u.id)
    where u.class <> 'unwritten'   -- they write their own skills, and each one does both
    group by 1`);
  assert.deepEqual(rows.filter((r) => r.o < 2 || r.c < 2), []);
});

test('Frost Nova opens Chilled, Flame Lance cashes it in: more damage, Burning is left behind, the book is written', async () => {
  const p = await hero('Icefire', { skills: [NOVA, LANCE] });
  await solo(p);
  let b = await cast(p, NOVA);
  assert.ok(b.m_state.cs.chilled, JSON.stringify(b.m_state));
  assert.equal(b.m_state.cs.chilled.by, p.heroId);
  assert.ok(!codes(b).includes('l_combo'));
  b = await cast(p, LANCE);
  const line = b.log.find((l) => l.k === 'l_combo');
  assert.deepEqual(line.p.slice(0, 3), ['Meltdown', 'Flame Lance', 'Chilled']);
  assert.equal(Number(line.p[3]), 50);
  assert.ok(!b.m_state.cs.chilled && b.m_state.cs.burning, 'fire leaves it burning');
  assert.deepEqual([b.m_state.po.m, b.m_state.po.n], [3, 2]);
  const bk = await book(p);
  assert.deepEqual(bk.combos.map((c) => [c.id, c.first]), [['chilled_fire', 'Icefire']]);
  assert.equal(Number(bk.mastery), 0.005);
  assert.ok(codes(b).includes('l_combo_new') && codes(b).includes('l_combo_first'));
});

test('the extra damage is real', async () => {
  const p = await hero('Measure', { skills: [NOVA, LANCE] });
  const blow = async (ms) => {
    let sum = 0;
    for (let i = 0; i < 12; i++) {
      await calm(p, { ms: { ...ms } });
      await sql(`update public.battles set hero = hero || '{"crit": 0}', dot_turns = 0 where character_id = $1 and status = 'active'`, [p.heroId]);
      await cast(p, LANCE);
      sum += (await row(p)).log.filter((l) => l.k === 'l_hit' && String(l.p[0]).startsWith('Flame Lance')).at(-1).p[1];
    }
    return sum / 12;
  };
  await solo(p);
  const plain = await blow({ x: 1 }), chilled = await blow({ cs: { chilled: { t: 999, by: p.heroId } } });
  assert.ok(chilled / plain > 1.35 && chilled / plain < 1.7, `${plain} -> ${chilled}`);
});

test('a state closes by itself after 3 turns', async () => {
  const p = await hero('Slowpoke', { skills: [NOVA, LANCE] });
  await solo(p);
  const b0 = await cast(p, NOVA);
  assert.equal(b0.m_state.cs.chilled.t, b0.turn - 1 + 3, 'open for the next three turns');
  for (let i = 0; i < 3; i++) await p.call('fight_action', { p_action: 'guard' });
  const b = await cast(p, LANCE);
  assert.ok(!codes(b).includes('l_combo'));
});

test('a damaging opener used on its own state cashes it in instead of opening it again', async () => {
  const p = await hero('Shocker', { skills: [SHOCK] });
  await solo(p);
  let b = await cast(p, SHOCK);
  assert.ok(b.m_state.cs.offbalance);
  b = await cast(p, SHOCK);
  assert.equal(b.log.find((l) => l.k === 'l_combo').p[0], 'Skyfall');
  assert.ok(!b.m_state.cs.offbalance);
  assert.ok(codes(b).includes('l_combo_swing'), 'lightning gives one more attack');
});

test('Poise breaks: the foe drops its move, does not strike, takes more damage, then holds one longer', async () => {
  const p = await hero('Breaker', { skills: [NOVA, LANCE] });
  await solo(p);
  await calm(p, { ms: { cs: { chilled: { t: 99, by: p.heroId } }, po: { m: 3, n: 1 }, next: 'unleash', traits: [], moves: ['windup'], every: 99 } });
  await sql(`update public.battles set monster_atk = 50 where character_id = $1 and status = 'active'`, [p.heroId]);
  const hp0 = (await row(p)).hero_hp, t0 = (await row(p)).turn;
  let b = await cast(p, LANCE);
  while (b.turn === t0) b = await p.call('fight_action', { p_action: 'skip' });
  assert.ok(codes(b).includes('l_poise_break') && codes(b).includes('l_poise_reels'));
  assert.equal(b.hero_hp, hp0, 'no blow came');
  assert.deepEqual([b.m_state.po.m, b.m_state.po.n, b.m_state.po.b], [4, 4, t0 + 1]);
  assert.notEqual(b.m_state.next, 'unleash');
  const [{ on, off }] = await sql(`select public.poise_broken(m_state, turn) as on, public.poise_broken(m_state, turn + 1) as off from public.battles where character_id = $1 and status = 'active'`, [p.heroId]);
  assert.deepEqual([on, off], [true, false]);
});

test('Shift of the front: states stay with the foe they were put on', async () => {
  const p = await hero('Juggler', { skills: [NOVA, LANCE] });
  await solo(p);
  const [{ m }] = await sql(`select row_to_json(x) m from public.monsters x where id = 'thornrat'`);
  const rat = { id: 'thornrat', name: m.name, level: m.level, hp: 50000, mx: 50000, atk: 1, dtype: 'physical', res: {}, kind: m.kind, traits: [], moves: [], every: 0, arrive: 0, in: true };
  await sql(`update public.battles set m_state = coalesce(m_state, '{}') || $2 where character_id = $1 and status = 'active'`, [p.heroId, JSON.stringify({ pack: [rat], pack_n: 1 })]);
  let b = await cast(p, NOVA);
  assert.ok(b.m_state.cs.chilled);
  b = await p.call('fight_action', { p_action: 'target:0' });
  assert.equal(b.monster_name, m.name);
  assert.ok(!b.m_state.cs?.chilled, 'the rat is not chilled');
  b = await p.call('fight_action', { p_action: `target:${b.m_state.pack.findIndex((e) => e.id === 'bramble_wolf')}` });
  assert.ok(b.m_state.cs.chilled, 'the wolf still is');
  // Burning cashed in with company: the fire leaps to the rat.
  await sql(`update public.battles set m_state = m_state || $2 where character_id = $1 and status = 'active'`, [p.heroId, JSON.stringify({ cs: { burning: { t: 99, by: p.heroId } } })]);
  b = await cast(p, LANCE);
  const r = b.m_state.pack.find((e) => e.id === 'thornrat');
  assert.ok(r.hp < 50000 && r.st.ms.cs.burning, JSON.stringify(r));
});

test('a grand combo: three states in the right order, kept secret until it is landed', async () => {
  const p = await hero('Secret', { skills: [NOVA, LANCE, SHOCK] });
  await solo(p);
  const before = await book(p);
  assert.equal(before.grand.length, 12);
  assert.ok(before.grand.every((g) => g.riddle && !g.name && !g.recipe && !g.id), 'nothing given away');
  await assert.rejects(sqlAs(p, `select * from public.grand_combos`), /permission denied/);
  const put = (st) => sql(`update public.battles set m_state = m_state || jsonb_build_object('cs', jsonb_build_object($2::text, '{"t": 99}'::jsonb)) where character_id = $1 and status = 'active'`, [p.heroId, st]);
  let b;
  for (const st of ['burning', 'chilled', 'burning']) { await put(st); b = await cast(p, LANCE); }
  const line = b.log.find((l) => l.k === 'l_combo_grand');
  assert.equal(line.p[0], 'The Long Burn');
  assert.ok(b.log.some((l) => l.k === 'l_combo_chain' && l.p[0] === 3));
  const g = (await book(p)).grand.find((x) => x.name);
  assert.deepEqual([g.id, g.recipe, g.first], ['the_long_burn', ['burning', 'chilled', 'burning'], 'Secret']);
  const [{ body }] = await sql(`select body from public.chat_messages where kind = 'system' order by id desc limit 1`);
  assert.equal(body, 'Secret is the first hero of Thornvale to land the grand combo The Long Burn!');
});
async function sqlAs(p, q) {
  const { db } = await import('./helpers.mjs');
  await db.query('savepoint s'); await db.query('set local role authenticated');
  try { return await db.query(q); } finally { await db.query('rollback to savepoint s'); await db.query('set local role postgres'); }
}

test('a duet: one hero opens, the other cashes in; both write it down', async () => {
  const lead = await hero('Leader', { skills: [NOVA] }), mate = await hero('Mate', { skills: [LANCE] });
  await lead.call('party_invite', { p_name: 'Mate' });
  await mate.call('party_accept', { p_party: (await mate.call('party_state')).invites[0].party_id });
  await lead.moveTo('mossy_hollow'); await mate.moveTo('mossy_hollow');
  await lead.call('party_start_fight', { p_monster: 'bramble_wolf' });
  const [{ id }] = await sql(`select group_id id from public.battles where character_id = $1 and status = 'active'`, [lead.heroId]);
  await sql(`update public.party_fights set monster_hp = ${BIG}, monster_max_hp = ${BIG} where id = $1`, [id]);
  for (const p of [lead, mate]) await sql(`update public.battles set mana = 100, max_mana = 500, swings_left = 2, swings_total = 2, skill_cds = '{}' where character_id = $1 and status = 'active'`, [p.heroId]);
  await lead.call('fight_action', { p_action: `skill:${NOVA}` });
  const m0 = (await row(lead)).mana;
  const b = await mate.call('fight_action', { p_action: `skill:${LANCE}` });
  assert.ok(codes(b).includes('l_combo_duet'), JSON.stringify(b.log.slice(-6)));
  assert.equal(Number(b.log.find((l) => l.k === 'l_combo').p[3]), 65);
  assert.equal((await row(lead)).mana, m0 + 25, 'the opener gets 5% mana');
  const [{ m_state: ms }] = await sql(`select m_state from public.party_fights where id = $1`, [id]);
  assert.deepEqual([ms.po.m, ms.po.n], [4, 2], 'two heroes: 4 Poise, a duet cracks two');
  assert.equal((await book(lead)).combos.length, 1);
  assert.equal((await book(mate)).combos.length, 1);
});

test('Auto-Battle opens when nothing is open and cashes in when something is', async () => {
  const p = await hero('Autopilot', { skills: [NOVA, LANCE] });
  await sql(`delete from public.character_skills where character_id = $1 and skill_id not in ($2, $3)`, [p.heroId, NOVA, LANCE]);
  await solo(p, { ms: {} });
  const pick = async () => (await sql(`select public.pick_skill(b) s from public.battles b where character_id = $1 and status = 'active'`, [p.heroId]))[0].s;
  assert.equal(await pick(), NOVA);
  await cast(p, NOVA);
  await sql(`update public.battles set skill_cds = '{}', mana = 500 where character_id = $1 and status = 'active'`, [p.heroId]);
  assert.equal(await pick(), LANCE);
});

test('the ring: states, a combo, venom that surges and a Poise that breaks without costing a turn', async () => {
  const a = await hero('Duelist', { role: 'occultist', skills: [ROT, SIPHON] }), c = await hero('Rival');
  const [{ f }] = await sql(`select jsonb_build_array(public.pvp_fighter_live($1, 'a'), public.pvp_fighter_live($2, 'b')) f`, [a.heroId, c.heroId]);
  f[1].hp = f[1].max = BIG; f[1].dodge = 0;
  for (const x of f) { x.swings = 1; x.swings_total = 1; x.mana = x.mmax = 1000; }
  f[0].hp = Math.round(f[0].max / 2);
  const [{ id }] = await sql(`insert into public.pvp_fights (location, challenger, target, side_a, side_b, kind, stake, status, live, started_at, state, log)
      values ('hearthmoor', $1, $2, array[$1]::uuid[], array[$2]::uuid[], 'duel', 0, 'active', true, now(), $3, '[]') returning id`,
    [a.heroId, c.heroId, JSON.stringify({ f, order: [0, 1], pos: 0, round: 2, dist: 1, actor: 0 })]);
  const act = async (s) => {
    const [{ st, log }] = await sql(`select (x).state st, (x).log log from (select public.pvp_do(p, 0, 'skill:${s}', 1) x from public.pvp_fights p where id = $1) q`, [id]);
    st.f[0].cds = {}; st.f[0].swings = 1; st.f[0].mana = 1000;
    await sql(`update public.pvp_fights set state = $2, log = $3 where id = $1`, [id, JSON.stringify(st), JSON.stringify(log)]);
    return { st, log };
  };
  let r = await act(ROT);
  assert.ok(r.st.f[1].cs.cursed);
  r = await act(SIPHON);
  assert.ok(r.log.some((l) => /^Combo: Nightfall! Duelist cashes in Cursed for \+\d+% damage\.$/.test(l.x)), JSON.stringify(r.log));
  assert.equal(r.st.f[1].cs.cursed, undefined);
  assert.equal(r.st.f[1].po.n, 3);
  // Poison waiting on the rival strikes at once.
  r.st.f[1].cs = { poisoned: { t: 9, by: a.heroId } }; r.st.f[1].dots = [{ id: 'x', name: 'Venom', d: 40, t: 3, ty: 'poison', side: 'a' }]; r.st.f[1].po = { m: 4, n: 1 };
  await sql(`update public.pvp_fights set state = $2 where id = $1`, [id, JSON.stringify(r.st)]);
  r = await act(SIPHON);
  assert.ok(r.log.some((l) => /strikes at once for 120\./.test(l.x)));
  assert.deepEqual(r.st.f[1].dots, []);
  assert.equal(r.st.f[1].po.b, 3);
  assert.equal(Number(r.st.f[1].stun ?? 0), 0, 'no lost turn');
  assert.equal(r.st.f[0].pen, f[0].pen, 'nothing sticks');
  assert.ok((await a.call('combo_book')).combos.length === 2);
});

test('two heroes landing the same first combos at once never wait for each other', async () => {
  const p = await hero('Firstling');
  const other = new pg.Client({ connectionString: process.env.TEST_DB_URL });
  await other.connect();
  try {
    await other.query('begin');
    await other.query(`select pg_advisory_xact_lock(hashtext('combo_firsts'), hashtext('chilled_fire'))`);   // someone is claiming it
    await sql(`set local lock_timeout = '500ms'`);
    const [{ a, b }] = await sql(`select public.combo_note($1, 'chilled_fire', null, 'Firstling') a, public.combo_note($1, 'chilled_frost', null, 'Firstling') b`, [p.heroId]);
    assert.deepEqual([a.new, a.first, b.new, b.first], [true, false, true, true]);
  } finally { await other.end(); }
});
