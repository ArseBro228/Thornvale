// v0.35.1: the Artificer. The boiler and its Pressure, machines that get parts, mixtures of two reagents, and the same in the ring.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';
import { mixReady, pressTop, machParts, REAGENTS, vialTop } from '../../src/lib/boiler.ts';
import * as A from '../../scripts/newclass/artificer.mjs';

useDb();

const BIG = 1000000;
const one = async (q, v = []) => Object.values((await sql(q, v))[0])[0];
async function artificer(name, { level = 30, role = null, spec = null, skills = [], cls = 'artificer' } = {}) {
  const p = await Player.create(name);
  await sql(`update public.characters set class = $5, role = $2, subclass = $3, level = $4, dex = 80, intellect = 20, vit = 60, gold = 100000 where id = $1`, [p.heroId, role, spec, level, cls]);
  for (const s of skills) await sql(`insert into public.character_skills (character_id, skill_id, equipped) values ($1, $2, true)`, [p.heroId, s]);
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
  await put(p, `h_state = h_state - 'an'`);   // an answer would strike on its own
  return fight(p);
}
const fight = async (p) => (await sql(`select * from public.battles where character_id = $1 order by started_at desc, id desc limit 1`, [p.heroId]))[0];
const put = (p, q, v = []) => sql(`update public.battles set ${q} where character_id = $1 and status = 'active'`, [p.heroId, ...v]);
/** The same turn again: a fresh swing, no cooldowns. */
const again = (p, n) => put(p, `swings_left = 1, swings_total = 1, distance = 0, skill_cds = '{}', mana = 300, hero_hp = 4000, monster_hp = ${BIG}, m_state = '{}', stunned = false${n === undefined ? '' : `, h_state = jsonb_set(h_state, '{cm,n}', '${n}')`}`);
const use = (p, id) => p.call('fight_action', { p_action: `skill:${id}` });
const count = (b, k) => b.log.filter((l) => l.k === k).length;
const press = (b) => b.h_state.cm.n;
const machine = (b, id) => b.pets.find((x) => x.id === `summon_${id}`);

test('the class is complete: skills, ten mixtures, two trees, a trainer in every city that has trainers', async () => {
  const n = Object.fromEntries((await sql(`select scope, count(*)::int n from public.skills k where class = 'artificer' or subclass in (select id from public.subclasses where class = 'artificer') group by 1`)).map((r) => [r.scope, r.n]));
  assert.deepEqual(n, { class: 10, role: 8, subclass: 40, kit: 11 });
  assert.equal(await one(`select count(*)::int from public.subclasses where class = 'artificer'`), 10);
  assert.equal(await one(`select count(*)::int from public.perks where class = 'branch' and req_role in ('siegewright', 'flaskmaster')`), 2 * 142);
  assert.equal(await one(`select count(*)::int from public.city_spots a where a.npc = 'bard' and not exists (select 1 from public.city_spots b where b.city = a.city and b.npc = 'artificer')`), 0);
  assert.deepEqual(await sql(`select name from public.skills group by name having count(*) > 1 and bool_or(class = 'artificer')`), []);
  // Every pair of the four reagents is a mixture, and no two are the same.
  const want = REAGENTS.flatMap((a, i) => REAGENTS.slice(i).map((b) => a.id + b.id));
  assert.deepEqual((await sql(`select fx ->> 'mix' m from public.skills where class = 'artificer' and fx ? 'mix'`)).map((r) => r.m).sort(), [...want].sort());
  assert.equal(A.MIXES.length, 10);
  // A machine is a creature with a body of its own.
  assert.deepEqual(await sql(`select id from public.skills where fx ? 'machine' and (summon is null or dot_turns = 0 or public.summon_shape(summon) is null)`), []);
});

test('the boiler heats up every turn and with every skill, and defending lets some out', async () => {
  const p = await artificer('Stoker', { level: 5, skills: ['bolt_turret'] });
  let b = await solo(p);
  assert.equal(b.h_state.cm.k, 'steam', 'before any subclass');
  const n0 = press(b);
  b = await p.call('fight_action', { p_action: 'skip' });
  assert.equal(press(b), n0 + 1);
  await again(p, 4);
  b = await p.call('fight_action', { p_action: 'guard' });
  assert.equal(press(b), 3, 'four, minus two, plus one for the new turn');
  await again(p, 4);
  b = await use(p, 'bolt_turret');
  assert.equal(press(b), 6, 'one for the skill, one for the turn');
  // The label the fight shows.
  assert.deepEqual(await one(`select public.cm_label($1::jsonb)`, [JSON.stringify(b.h_state.cm)]), { name: 'Pressure', n: 6, max: 10 });
  assert.equal(pressTop({ k: 'steam', c: 'artificer', x: { 'press:cap': 2 } }), await one(`select public.cm_top('{"k": "steam", "x": {"press:cap": 2}}')`));
});

test('at the top the boiler bursts: over the foe, over you, never to death', async () => {
  const p = await artificer('Careless');
  await solo(p, { monster_atk: 0 });
  await again(p, 9);
  let b = await p.call('fight_action', { p_action: 'skip' });
  assert.equal(count(b, 'l_boiler_bursts'), 1, JSON.stringify(b.log.slice(-4)));
  assert.equal(press(b), 0);
  assert.ok(b.monster_hp < BIG);
  assert.ok(b.hero_hp <= 4000 - 700 && b.hero_hp >= 3000, `${b.hero_hp}`);
  await again(p, 9);
  await put(p, `hero_hp = 200, stunned = true`);   // the foe is out, so only the boiler could do it
  b = await p.call('fight_action', { p_action: 'skip' });
  assert.deepEqual([b.status, b.hero_hp], ['active', 1]);
});

test('Vent the Boiler: needs 3 Pressure, lets it all out, hits harder the more there was', async () => {
  const p = await artificer('Valve');
  await solo(p, { monster_atk: 0 });
  await again(p, 2);
  await assert.rejects(use(p, 'vent'), /needs 3 Pressure/);
  const hit = {};
  for (const n of [3, 9]) {
    await again(p, n);
    const b = await use(p, 'vent');
    hit[n] = BIG - b.monster_hp;
    assert.equal(press(b), 1, 'only the new turn');
    assert.equal(count(b, 'l_boiler_bursts'), 0);
  }
  assert.ok(hit[9] > hit[3] * 2.2 && hit[9] < hit[3] * 3.9, JSON.stringify(hit));
  assert.ok((await fight(p)).mana >= 300, 'it costs nothing');
});

test('kit skills belong to the class: nobody learns them, wears them or finds them in another class', async () => {
  const p = await artificer('Owner', { role: 'flaskmaster' }), s = await artificer('Smith', { role: 'siegewright' }), w = await artificer('Outsider', { cls: 'warden' });
  await assert.rejects(p.call('learn_skill', { p_skill: 'vent' }), /carry this one already/);
  await assert.rejects(p.call('equip_skill', { p_skill: 'vent', p_equip: true }));
  const kit = async (h) => (await sql(`select id from public.pvp_skills($1) where scope = 'kit' order by id`, [h.heroId])).map((r) => r.id);
  assert.equal((await kit(p)).length, 11);
  assert.deepEqual(await kit(s), ['vent']);
  assert.deepEqual(await kit(w), []);
  await solo(s); await assert.rejects(use(s, 'mix_ee'), /not equipped/);
  await solo(w); await assert.rejects(use(w, 'vent'), /not equipped/);
});

test('machines: the same skill again adds a part, a Siegewright\'s stay, two stand at once', async () => {
  const p = await artificer('Mason', { level: 45, role: 'siegewright', skills: ['bolt_turret', 'folding_wall', 'lightning_coil'] });
  await solo(p, { monster_atk: 0 });
  const seen = [];
  for (let i = 1; i <= 4; i++) {
    await again(p, 0);
    const m = machine(await use(p, 'bolt_turret'), 'bolt_turret');
    seen.push([m.part, m.power, m.max_hp]);
    assert.equal(m.turns, undefined, 'it does not run down');
    assert.ok(m.hp >= m.max_hp - 5, 'fresh, but for one blow of the foe');
  }
  assert.deepEqual(seen.map((x) => x[0]), [1, 2, 3, 3]);
  assert.ok(Math.abs(seen[1][1] / seen[0][1] - 1.5) < 0.01 && Math.abs(seen[2][1] / seen[0][1] - 2) < 0.01, JSON.stringify(seen));
  assert.ok(seen[2][2] > seen[1][2] && seen[1][2] > seen[0][2]);
  // Pressure drives it.
  const work = async (n) => { let d = 0; for (let i = 0; i < 6; i++) { await again(p, n); d += BIG - (await p.call('fight_action', { p_action: 'skip' })).monster_hp; } return d; };
  const cold = await work(0), hot = await work(8);
  assert.ok(hot > cold * 1.35, `${cold} ${hot}`);
  await again(p, 0); await use(p, 'folding_wall');
  await again(p, 0);
  const b = await use(p, 'lightning_coil');
  assert.deepEqual(b.pets.map((x) => x.name), ['Folding Wall', 'Lightning Coil'], 'the oldest makes room');
  assert.equal(count(b, 'l_machine_room'), 1);
  assert.equal(machParts(b.pets, 'lightning_coil'), 1);

  // Without the subclass it runs down, and it says so.
  const q = await artificer('Novice', { level: 8, skills: ['bolt_turret'] });
  await solo(q, { monster_atk: 0 });
  await again(q, 0);
  assert.ok(machine(await use(q, 'bolt_turret'), 'bolt_turret').turns > 0);
  await put(q, `pets = jsonb_set(pets, '{0,turns}', '1')`);
  await again(q, 0);
  const z = await q.call('fight_action', { p_action: 'skip' });
  assert.equal(count(z, 'l_machine_stops'), 1, JSON.stringify(z.log.slice(-4)));
  assert.equal(z.pets.length, 0);
});

test('Spare Parts, Double Shift, Noble Sacrifice', async () => {
  const p = await artificer('Foreman', { role: 'siegewright', skills: ['bolt_turret', 'spare_parts', 'double_shift', 'noble_sacrifice'] });
  await solo(p, { monster_atk: 0 });
  await again(p, 0); await use(p, 'bolt_turret');
  await again(p, 0);
  await put(p, `pets = jsonb_set(pets, '{0,hp}', '1')`);
  let b = await use(p, 'spare_parts');
  const m = machine(b, 'bolt_turret');
  assert.ok(m.part === 2 && m.hp >= m.max_hp - 5, JSON.stringify(m));
  const hits = (x) => x.log.filter((l) => l.t === x.log.at(-1).t || true).filter((l) => /Bolt Turret/.test(l.x ?? '') && /damage|for \d/.test(l.x ?? '')).length;
  await again(p, 0);
  const h0 = hits(await fight(p));
  b = await use(p, 'double_shift');
  assert.ok(hits(b) - h0 >= 2, 'it works now, and again when the turn ends');
  await again(p, 0);
  await put(p, `pets = '[]'`);
  const bare = BIG - (await use(p, 'noble_sacrifice')).monster_hp;
  await again(p, 0); await use(p, 'bolt_turret'); await again(p, 0); await use(p, 'bolt_turret'); await again(p, 0);
  b = await use(p, 'noble_sacrifice');
  assert.equal(b.pets.length, 0);
  assert.equal(count(b, 'l_machine_scrap'), 1);
  assert.ok(BIG - b.monster_hp > bare * 1.4, `${bare} ${BIG - b.monster_hp}`);
});

test('mixtures: two vials make one, an empty vial stops it, one fills up every turn, Pressure helps', async () => {
  const p = await artificer('Brewer', { role: 'flaskmaster', skills: ['shake_well'] });
  let b = await solo(p, { monster_atk: 0 });
  assert.equal(b.h_state.cm.k, 'flask');
  assert.deepEqual(Object.keys(b.h_state.cm.v).sort(), ['b', 'e', 'h', 'q']);
  const vials = (v) => put(p, `h_state = jsonb_set(h_state, '{cm,v}', $2)`, [JSON.stringify(v)]);
  await again(p, 0); await vials({ e: 3, h: 3, b: 3, q: 1 });
  b = await use(p, 'mix_ee');
  assert.deepEqual(b.h_state.cm.v, { e: 2, h: 3, b: 3, q: 1 }, 'the emptiest fills up, the first of two alike');
  assert.ok(b.mana >= 300);
  await again(p, 0); await vials({ e: 1, h: 0, b: 3, q: 3 });
  await assert.rejects(use(p, 'mix_ee'), /not enough left in your vials/);
  await assert.rejects(use(p, 'mix_eh'), /not enough left in your vials/);
  for (const v of [{ e: 1, h: 0, b: 3, q: 3 }, { e: 2, h: 1, b: 0, q: 0 }]) for (const [m] of A.MIXES) {
    assert.equal(mixReady({ k: 'flask', v }, m), await one(`select public.vial_has($1::jsonb, $2)`, [JSON.stringify({ v }), m]), `${m} ${JSON.stringify(v)}`);
  }
  assert.equal(vialTop({ x: { 'vial:cap': 1 } }), 4);
  const dmg = {};
  for (const n of [0, 8]) { await again(p, n); await vials({ e: 3, h: 3, b: 3, q: 3 }); dmg[n] = BIG - (await use(p, 'mix_ee')).monster_hp; }
  assert.ok(dmg[8] > dmg[0] * 1.2, JSON.stringify(dmg));
  await again(p, 0); await vials({ e: 0, h: 1, b: 2, q: 0 });
  b = await use(p, 'shake_well');
  assert.equal(Object.values(b.h_state.cm.v).reduce((a, x) => a + x, 0), 7, 'three from the skill, one from the turn');
  // Quicksilver and frost: a shield, no blow.
  await again(p, 0); await vials({ e: 3, h: 3, b: 3, q: 3 });
  b = await use(p, 'mix_hq');
  assert.ok(b.shield > 0);
  await again(p, 0); await vials({ e: 3, h: 3, b: 3, q: 3 });
  b = await use(p, 'mix_bq');
  assert.ok(b.monster_hp < BIG);
});

test('the recipe book keeps what you threw, once the fight is over', async () => {
  const p = await artificer('Reader', { role: 'flaskmaster' });
  await solo(p, { monster_atk: 0 });
  assert.deepEqual((await p.call('get_my_state')).character.mixes, []);
  await again(p, 0); await use(p, 'mix_ee');
  await again(p, 0); await put(p, `monster_hp = 1`);
  const b = await use(p, 'mix_qq');
  assert.equal(b.status, 'won', JSON.stringify(b.log.slice(-3)));
  assert.deepEqual((await p.call('get_my_state')).character.mixes.sort(), ['ee', 'qq']);
  assert.equal(await one(`select count(*)::int from public.adventure_log where character_id = $1 and body like 'A new page in your recipe book%'`, [p.heroId]), 2);
});

test('Auto-Battle builds, mixes and lets the steam out in time', async () => {
  for (const role of ['siegewright', 'flaskmaster']) {
    const p = await artificer(`Robot_${role.slice(0, 5)}`, { role, skills: ['bolt_turret', 'glowing_rivet', 'pull_the_lever', ...(role === 'siegewright' ? ['battering_ram'] : ['rag_and_bottle'])] });
    await solo(p, { monster_atk: 5, monster_hp: 60000, monster_max_hp: 60000 });
    let bursts = 0, vents = 0, machines = 0, mixes = 0;
    for (let i = 0; i < 40; i++) {
      const b = await fight(p);
      if (b.status !== 'active') break;
      await put(p, `mana = 300, hero_hp = 4000, distance = 0`);
      const act = await one(`select public.battle_auto_pick(b, public.default_auto_style()) from public.battles b where character_id = $1 and status = 'active'`, [p.heroId]);
      if (act === 'skill:vent') vents++;
      if (/^skill:mix_/.test(act)) mixes++;
      const r = await p.call('fight_action', { p_action: act });
      bursts += r.log.filter((l) => l.k === 'l_boiler_bursts').length > 0 ? 1 : 0;
      machines = Math.max(machines, ...r.pets.map((x) => x.part ?? 0), 0);
    }
    assert.ok(vents > 0, `${role}: vents`);
    if (role === 'siegewright') assert.ok(machines >= 2, `a machine with parts (${machines})`);
    else assert.ok(mixes > 3, `mixes ${mixes}`);
  }
});

test('the ring: machines, mixtures, the burst and the vent work there too', async () => {
  const a = await artificer('Ringer', { role: 'siegewright', skills: ['bolt_turret', 'spare_parts', 'double_shift', 'noble_sacrifice'] }), f2 = await artificer('Shelf', { role: 'flaskmaster' });
  const c = await Player.create('Rival');
  await sql(`update public.characters set class = 'arcanist', role = 'elementalist', level = 30, intellect = 60, vit = 60 where id = $1`, [c.heroId]);
  const [{ f }] = await sql(`select jsonb_build_array(public.pvp_fighter_live($1, 'a'), public.pvp_fighter_live($2, 'b'), public.pvp_fighter_live($3, 'a')) f`, [a.heroId, c.heroId, f2.heroId]);
  assert.equal(f[0].cm.k, 'steam'); assert.equal(f[2].cm.k, 'flask'); assert.ok(f[2].cm.v.e >= 2);
  const fresh = (extra = {}, me = 0) => JSON.stringify({ f: [{ ...f[me], hp: BIG, max: BIG, mana: 500, dodge: 0, block: 0, crit: 0, swings: 1, cds: {}, ...extra }, { ...f[1], hp: BIG, max: BIG, mana: 500, dodge: 0, block: 0, crit: 0, swings: 1, cds: {} }], round: 3, actor: 0, order: [0, 1], pos: 0, dist: 1 });
  const [{ id }] = await sql(`insert into public.pvp_fights (location, challenger, target, side_a, side_b, kind, stake, status, live, started_at, state, log)
    values ('mossy_hollow', $1, $2, array[$1::uuid], array[$2::uuid], 'duel', 0, 'active', true, now(), $3, '[]') returning id`, [a.heroId, c.heroId, fresh()]);
  const go = async (s, state) => (await sql(`select (x).state st, (x).log log from (select public.pvp_use_skill(jsonb_populate_record(p, jsonb_build_object('state', $2::jsonb)), 0, 1, k) x from public.pvp_fights p, public.skills k where p.id = $1 and k.id = $3) q`, [id, typeof state === 'string' ? state : JSON.stringify(state), s]))[0];
  const text = (r) => r.log.map((l) => l.x ?? l).join('\n'), mine = (r) => machine(r.st.f[0], 'bolt_turret');
  let r = await go('bolt_turret', fresh());
  assert.equal(mine(r).part, 1);
  assert.match(text(r), /Bolt Turret is built/);
  assert.equal(mine(r).turns, undefined);
  r = await go('bolt_turret', r.st);
  assert.equal(mine(r).part, 2);
  r = await go('spare_parts', r.st);
  assert.equal(mine(r).part, 3);
  const before = r.st.f[1].hp;
  const w = await go('double_shift', r.st);
  assert.match(text(w), /Bolt Turret/);
  assert.ok(w.st.f[1].hp < before);
  const s = await go('noble_sacrifice', r.st);
  assert.equal(mine(s), undefined);
  // The burst, at the start of a turn.
  const hot = JSON.parse(fresh()); hot.f[0].cm = { ...hot.f[0].cm, n: 10 };
  const b = (await sql(`select (x).state st, (x).log log from (select public.boiler_burst_p(jsonb_populate_record(p, jsonb_build_object('state', $2::jsonb)), 0, 1, 10) x from public.pvp_fights p where p.id = $1) q`, [id, JSON.stringify(hot)]))[0];
  assert.ok(b.st.f[1].hp < BIG && b.st.f[0].hp < BIG);
  assert.equal(b.st.f[0].cm.n, 0);
  r = await go('vent', JSON.stringify(hot));
  assert.ok(r.st.f[1].hp < BIG);
  assert.equal(r.st.f[0].cm.n, 0);
  const cold = await go('mix_ee', fresh({}, 2));
  assert.ok(cold.st.f[1].hp < BIG);
  assert.equal(cold.st.f[0].cm.v.e, f[2].cm.v.e - 2);
  await sql(`delete from public.pvp_fights where id = $1`, [id]);
});
