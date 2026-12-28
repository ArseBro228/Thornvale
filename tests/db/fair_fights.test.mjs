// v0.42.0 (migration 0347): duels above level 20 last longer, rulers are as strong as the creatures of their level, 53 blessings also strike and stay support skills,
// notices about rulers pay 12 wins, Oath relics a fifth at the Junk Dealer, the embassy sells the Pack Mule only.
// Migration 0350: where a blessing strikes and where it only blesses; the companies of a siege take every blow at their own scale.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const one = async (q, v = []) => Object.values((await sql(q, v))[0] ?? { x: undefined })[0];
const CRY = 'r_battle_cry', PSALM = 'blessing_of_courage';   // +25% attack for the Warlord or one ally; +15% for a Priest and the whole party
const BLESSINGS = `s.kind = 'support' and s.mult > 0`;

async function hero(name, { cls, role = null, level = 30, skills = [] }) {
  const p = await Player.create(name);
  await sql(`update public.characters set class = $2, role = $3, level = $4, str = 80, spirit = 80, vit = 80 where id = $1`, [p.heroId, cls, role, level]);
  await sql(`insert into public.character_skills (character_id, skill_id, equipped) select $1, s, true from unnest($2::text[]) s
             on conflict (character_id, skill_id) do update set equipped = true`, [p.heroId, skills]);
  return p;
}
const row = async (p) => (await sql(`select * from public.battles where character_id = $1 order by id desc limit 1`, [p.heroId]))[0];

/** Two heroes against one tough wolf that does not end by accident. */
async function pair(lead, mate) {
  await lead.call('party_invite', { p_name: await one('select name from public.characters where id = $1', [mate.heroId]) });
  await mate.call('party_accept', { p_party: (await mate.call('party_state')).invites[0].party_id });
  for (const p of [lead, mate]) await p.moveTo('mossy_hollow');
  await lead.call('party_start_fight', { p_monster: 'bramble_wolf' });
  const gid = await one(`select group_id from public.battles where character_id = $1 and status = 'active'`, [lead.heroId]);
  await sql(`update public.party_fights set monster_hp = 100000, monster_max_hp = 100000 where id = $1`, [gid]);
  await sql(`update public.battles set monster_hp = 100000, monster_max_hp = 100000, mana = 500, max_mana = 500, distance = 0, swings_left = 3, swings_total = 3 where group_id = $1`, [gid]);
  return gid;
}

test('the 53 blessings of attack and critical hits strike for 70%, and say so in both languages', async () => {
  const rows = await sql(`select s.id, s.mult::float mult, s.hits, s.description d, t.text ua from public.skills s
      left join public.translations t on t.lang = 'ua' and t.section = 'content' and t.key = s.description where ${BLESSINGS}`);
  assert.equal(rows.length, 53);
  for (const r of rows) {
    assert.deepEqual([r.mult, r.hits], [0.7, 1], r.id);
    assert.match(r.d, /\. It also strikes for 70% damage\.$/, r.id);
    if (r.ua != null) assert.match(r.ua, / Також завдає 70% шкоди\.$/, r.id);   // a fresh database has no dictionary yet
  }
  assert.equal(await one(`select count(*)::int from public.skills where mult = 0 and buff_k in ('atk', 'crit') and heal_pct = 0 and shield_pct = 0 and summon is null and not guard`), 0);
});

test('a blessing strikes and blesses; given to an ally, the foe takes the blow and the ally has the blessing', async () => {
  const lead = await hero('Crier', { cls: 'warden', role: 'warlord', skills: [CRY] }), mate = await hero('Listener', { cls: 'warden' });
  await pair(lead, mate);
  const blessed = (b) => (b.hero.buffs ?? []).filter((x) => x.k === 'atk' && !(x.until < b.turn)).length;
  const before = await row(lead);
  await lead.call('fight_action', { p_action: `skill:${CRY}` });
  const own = await row(lead);
  assert.equal(blessed(own), 1);
  assert.ok(own.dmg_dealt > before.dmg_dealt, `${before.dmg_dealt} -> ${own.dmg_dealt}`);

  await sql(`update public.battles set hero = jsonb_set(hero, '{buffs}', '[]'), skill_cds = '{}', mana = 500, swings_left = 3 where group_id = $1`, [own.group_id]);
  const l0 = await row(lead);
  await lead.call('fight_action', { p_action: `skill:${CRY}@a:${mate.heroId}` });
  const l1 = await row(lead), m1 = await row(mate);
  assert.ok(l1.dmg_dealt > l0.dmg_dealt, 'the foe takes the blow');
  assert.deepEqual([blessed(l1), blessed(m1)], [0, 1], 'the ally has the blessing, the caster has not');
  assert.ok(l1.log.some((x) => x.k === 'l_ally_bless'));
});

test('in the ring a blessing can be given to an ally as well', async () => {
  const a = await hero('Ringcrier', { cls: 'warden', role: 'warlord', skills: [CRY] }), b = await hero('Ringmate', { cls: 'warden' }), c = await hero('Ringfoe', { cls: 'warden' });
  const f = await one(`select jsonb_build_array(public.pvp_fighter_live($1, 'a'), public.pvp_fighter_live($2, 'a'), public.pvp_fighter_live($3, 'b'))`, [a.heroId, b.heroId, c.heroId]);
  Object.assign(f[0], { swings: 2, swings_total: 2, mana: 1000, mmax: 1000 });
  const id = await one(`insert into public.pvp_fights (location, challenger, target, side_a, side_b, kind, stake, status, live, started_at, state, log)
      values ('hearthmoor', $1, $3, array[$1, $2]::uuid[], array[$3]::uuid[], 'group', 0, 'active', true, now(), $4, '[]') returning id`,
    [a.heroId, b.heroId, c.heroId, JSON.stringify({ f, order: [0, 1, 2], pos: 0, round: 2, dist: 0, actor: 0 })]);
  const st = await one(`select (public.pvp_do(p, 0, 'skill:${CRY}', 1)).state from public.pvp_fights p where id = $1`, [id]);
  assert.deepEqual(st.f.map((x) => (x.buffs ?? []).filter((y) => y.k === 'atk').length), [0, 1, 0]);
  assert.ok(st.f[2].hp < f[2].hp, 'the blow goes to the first foe who still stands');
});

test('on Group Auto-Battle a supporter keeps a blessing of the party up, and once is enough', async () => {
  const lead = await hero('Psalmist', { cls: 'priest', skills: [PSALM] }), mate = await hero('Choir', { cls: 'warden' });
  const gid = await pair(lead, mate);
  const pick = () => one(`select public.party_auto_pick(b, g, '{"role": "support", "heal_ally_below": 60}') from public.battles b, public.party_fights g
      where b.character_id = $1 and b.status = 'active' and g.id = $2`, [lead.heroId, gid]);
  assert.equal(await pick(), `skill:${PSALM}`);
  await lead.call('fight_action', { p_action: `skill:${PSALM}` });
  const m = await row(mate);
  assert.equal(m.hero.buffs.filter((x) => x.k === 'atk').length, 1, 'it reaches the party');
  await sql(`update public.battles set skill_cds = '{}', mana = 500, swings_left = 3 where character_id = $1 and status = 'active'`, [lead.heroId]);
  assert.notEqual(await pick(), `skill:${PSALM}`, 'while it lasts something else is more useful');
});

test('for a Monk in harmony a stance is his support, also with a strike in it', async () => {
  const after = await one(`select public.cm_after('{"c": "monk", "k": "harmony", "n": 0, "h": "atk"}', 'skill', s, 1) -> 'cm' ->> 'h' from public.skills s where id = 'mantra_of_strength'`);
  assert.equal(after, 'sup');
  const p = await one(`select array[public.cm_priority('{"c": "monk", "k": "harmony", "h": "atk"}', s), public.cm_priority('{"c": "monk", "k": "harmony", "h": "sup"}', s)]::int[] from public.skills s where id = 'mantra_of_strength'`);
  assert.ok(p[0] > p[1], String(p));
});

// ---------------------------------------------------------------- 0350: a blessing with a strike stays a blessing

const blessed = (f, k = 'atk') => (f.buffs ?? []).filter((x) => x.k === k).length;
const TOUGH = 100000;
/** The hero's own fight, so many steps from a wolf that does not end by accident; every time a fresh turn without a blessing. */
async function facing(p, distance, over = {}) {
  if ((await row(p))?.status !== 'active') { await p.moveTo('mossy_hollow'); await p.call('start_fight', { p_monster: 'bramble_wolf' }); }
  const o = { distance, monster_hp: TOUGH, monster_max_hp: TOUGH, monster_atk: 0, monster_heavy: null, m_state: '{}', m_weak_turns: 0, mana: 500, max_mana: 500, swings_left: 3, swings_total: 3, skill_cds: '{}', shield: 0, ...over };
  await sql(`update public.battles set ${Object.keys(o).map((k, i) => `${k} = $${i + 2}`).join(', ')}, hero = jsonb_set(hero, '{buffs}', '[]') where character_id = $1 and status = 'active'`, [p.heroId, ...Object.values(o)]);
  return row(p);
}
/** Two heroes in the ring, so many steps apart; the first has the turn. */
async function ring(a, foe, dist) {
  const f = await one(`select jsonb_build_array(public.pvp_fighter_live($1, 'a'), public.pvp_fighter_live($2, 'b'))`, [a.heroId, foe.heroId]);
  Object.assign(f[0], { swings: 2, swings_total: 2, mana: 1000, mmax: 1000 });
  Object.assign(f[1], { hp: TOUGH, max: TOUGH, dodge: 0, block: 0 });
  return one(`insert into public.pvp_fights (location, challenger, target, side_a, side_b, kind, stake, status, live, started_at, state, log)
    values ('hearthmoor', $1, $2, array[$1]::uuid[], array[$2]::uuid[], 'duel', 0, 'active', true, now(), $3, '[]') returning id`, [a.heroId, foe.heroId, JSON.stringify({ f, order: [0, 1], pos: 0, round: 2, dist, actor: 0 })]);
}
const inRing = async (id, action) => (await sql(`select x.state -> 'f' f, x.log from public.pvp_fights p, lateral public.pvp_do(p, 0, $2, 1) x where p.id = $1`, [id, action]))[0];

test('against the king a blessing raises the strike of its hero', async () => {
  const p = await hero('Kingcrier', { cls: 'warden', role: 'warlord', level: 40, skills: [CRY] });
  await sql(`update public.world_boss set max_hp = 1e12, hp = 1e12, fitted_at = now() where id = 1`);
  const strike = async (skill) => {
    await sql(`update public.characters set last_boss_hit = null, boss_cds = '{}', mana = 1000, mana_updated_at = now() where id = $1`, [p.heroId]);
    await sql('select public.set_hp($1, 1000000), setseed(0.2)', [p.heroId]);   // the same dice for both
    return Number((await p.call('attack_boss', { p_skill: skill })).damage);
  };
  const plain = await strike(null), cried = await strike(CRY);
  assert.ok(Math.abs(cried / plain - 1.25) < 0.01, `${plain}, with the blessing ${cried}`);
});

test('a blessing strikes what its hero can reach; from further away it only blesses, and the log says so', async () => {
  const p = await hero('Farcrier', { cls: 'warden', role: 'warlord', skills: [CRY] }), foe = await hero('Farfoe', { cls: 'warden' });
  for (const [distance, near] of [[1, true], [6, false]]) {
    const n = (await facing(p, distance)).log.length;
    await p.call('fight_action', { p_action: `skill:${CRY}` });
    const b = await row(p), said = b.log.slice(n).filter((l) => l.w === 'hero').map((l) => l.x);
    assert.deepEqual([b.monster_hp < TOUGH, blessed(b.hero)], [near, 1], `${distance} steps: ${said}`);
    if (!near) assert.deepEqual(said, ['Battle Cry!', 'Battle Cry: +25% attack for 3 turns.']);
  }
  for (const [dist, near] of [[0, true], [8, false]]) {
    const r = await inRing(await ring(p, foe, dist), `skill:${CRY}`), said = r.log.map((l) => l.x);
    assert.deepEqual([r.f[1].hp < TOUGH, blessed(r.f[0])], [near, 1], `${dist} steps: ${said}`);
    if (!near) assert.deepEqual(said, ['Farcrier uses Battle Cry.', 'Farcrier gains +25% attack for 3 turns.']);
  }
});

test('in the fight of a group nobody stands far away: there a blessing always strikes', async () => {
  const lead = await hero('Groupcrier', { cls: 'warden', role: 'warlord', skills: [CRY] }), mate = await hero('Groupmate', { cls: 'warden' });
  await pair(lead, mate);
  await sql(`update public.battles set distance = 6 where character_id = $1 and status = 'active'`, [lead.heroId]);
  const before = await row(lead);
  await lead.call('fight_action', { p_action: `skill:${CRY}` });
  assert.ok((await row(lead)).dmg_dealt > before.dmg_dealt);
});

test('what hangs on the strike of a blessing stays away with it, the blessing does not', async () => {
  const more = JSON.stringify({ stun: true, dot_pct: 0.2, dot_turns: 3, weak_pct: 0.1, weak_turns: 2, drain_pct: 0.1, shield_pct: 0.1 });
  const rows = await sql(`select s.id, s.weak_turns own, to_jsonb(k) was, to_jsonb(public.skill_no_blow(k)) far from public.skills s, lateral jsonb_populate_record(s, $1::jsonb) k where ${BLESSINGS} order by s.id`, [more]);
  for (const r of rows) {
    const gone = { mult: 0, stun: false, dot_pct: 0, dot_turns: 0, drain_pct: 0, ...(r.own ? {} : { weak_pct: 0, weak_turns: 0 }) };   // two of them weaken by themselves: a roar is heard from everywhere
    assert.deepEqual(r.far, { ...r.was, ...gone }, r.id);
  }
  assert.deepEqual(rows.filter((r) => r.own).map((r) => r.id).sort(), ['primal_roar', 'read_the_foe']);
});

test('a blessing that gives mana can be cast outside a fight, a blow cannot', async () => {
  const p = await hero('Hymnist', { cls: 'priest', skills: ['heavy_blow'] });
  await p.moveTo('mossy_hollow');
  const ids = (await sql(`select s.id from public.skills s where ${BLESSINGS} and s.mana_pct > 0 order by s.id`)).map((r) => r.id);
  assert.equal(ids.length, 10);
  for (const id of ids) {
    await sql(`insert into public.character_skills (character_id, skill_id, equipped) values ($1, $2, true) on conflict (character_id, skill_id) do update set equipped = true`, [p.heroId, id]);
    await sql(`update public.characters set mana = 60, mana_updated_at = now(), field_cd = '{}' where id = $1`, [p.heroId]);
    await p.call('field_cast', { p_skill: id });
  }
  await sql(`update public.characters set field_cd = '{}' where id = $1`, [p.heroId]);
  await assert.rejects(p.call('field_cast', { p_skill: 'heavy_blow' }), /fight/);
});

test('for whoever watches a hero a blessing is a rally, for a plan it is a step that shields, and an echo of blows leaves it out', async () => {
  const moves = await sql(`select public.skill_move(s) mv, count(*)::int n, array_agg(id order by id) ids from public.skills s where ${BLESSINGS} and not s.fx ? 'echo' group by 1 order by 1`);
  assert.deepEqual(moves.map((m) => m.mv), ['enfeeble', 'rally']);
  assert.deepEqual(moves[0].ids, ['primal_roar', 'read_the_foe']);
  const step = (skill) => one(`select public.plan_judge('{"k": "plan", "pl": "sas", "ps": 0}', 's', s, 3) from public.skills s where id = $1`, [skill]);
  const [note, blow] = [await step('second_opinion'), await step('heavy_blow')];
  assert.deepEqual([note.o, 'px' in note.cm, blow.o, 'px' in blow.cm], ['ok', false, 'ok', true]);   // px: a step with a blow makes the next one stronger, the other one shields
  const p = await hero('Watched', { cls: 'warden', role: 'warlord', skills: [CRY, 'heavy_blow'] }), foe = await hero('Watcher', { cls: 'mimic' });
  const id = await ring(p, foe, 0);
  await sql(`update public.pvp_fights set state = (public.pvp_do(p, 0, 'skill:heavy_blow', 1)).state from public.pvp_fights p where p.id = $1 and pvp_fights.id = p.id`, [id]);
  const r = await inRing(id, `skill:${CRY}`);
  assert.deepEqual([r.f[0].lmv.id, r.f[0].lmv.mv, r.f[0].lmv.a], [CRY, 'rally', 'heavy_blow']);
});

test('on Auto-Battle a blessing is given while the foe defends, and whatever waits for a blow waits for a real one', async () => {
  const p = await hero('Autocrier', { cls: 'warden', role: 'warlord', skills: [CRY] });
  await sql(`update public.character_skills set equipped = false where character_id = $1 and skill_id <> $2`, [p.heroId, CRY]);
  await facing(p, 0, { m_state: '{"next": "guard"}' });
  assert.equal(await one(`select public.battle_auto_pick(b, '{"skill": true}') from public.battles b where character_id = $1 and status = 'active'`, [p.heroId]), `skill:${CRY}`);

  const pri = (cm, skill, fn = 'cm_priority') => one(`select public.${fn}($1::jsonb, s)::float from public.skills s where id = $2`, [JSON.stringify(cm), skill]);
  const cuffs = 'look_at_these_cuffs', luck = { k: 'luck', c: 'augur', n: 5 };
  const suit = await one(`select public.card_suit(s) from public.skills s where id = $1`, [cuffs]);
  assert.equal(await pri({ ...luck, rw: suit + suit }, cuffs), 0, 'the third card of a row is a blow');
  assert.equal(await pri({ ...luck, n: 0 }, cuffs), 40, 'little Certainty: gather some');
  assert.equal(await pri({ cm: { ...luck, n: 0 } }, cuffs, 'cm_ai_pri'), 0);
  for (const cm of [{ k: 'hunger', c: 'mimic', n: 5 }, { k: 'likeness', c: 'mimic', n: 99 }]) assert.equal(await pri(cm, 'ec_windup'), 0, 'an Echo that hits');
  assert.equal(Number(await one(`select max(public.tide_gain(jsonb_build_object('k', 'tide', 'wa', w), s)) from public.skills s, unnest(array['l', 'h']) w where s.id = 'one_long_breath'`)), 1, 'the tide adds nothing to it');
});

test('bottles are filled when there is room for them, and a lost toss is followed by a blessing', async () => {
  const shaker = await hero('Shaker', { cls: 'artificer', role: 'flaskmaster', skills: ['shake_well'] });
  await facing(shaker, 0);
  const wise = (e) => one(`select public.mach_wise(jsonb_populate_record(b, jsonb_build_object('h_state', jsonb_set(b.h_state, '{cm,v}', $2::jsonb))), s) from public.battles b, public.skills s
    where b.character_id = $1 and b.status = 'active' and s.id = 'shake_well'`, [shaker.heroId, JSON.stringify({ e })]);
  assert.deepEqual([await wise(2), await wise(9)], [true, false]);

  const binder = await hero('Tosser', { cls: 'augur', role: 'fatebinder', level: 40, skills: ['cut_the_deck', 'look_at_these_cuffs'] });
  await sql(`update public.characters set subclass = (select subclass from public.skills where id = 'look_at_these_cuffs') where id = $1`, [binder.heroId]);
  await facing(binder, 0);
  await sql(`update public.battles set h_state = jsonb_set(h_state, '{cm}', (h_state -> 'cm') || '{"n": 5, "hd": ["cut_the_deck", "look_at_these_cuffs"], "dk": [], "dc": []}' || jsonb_build_object('ot', turn)) where character_id = $1 and status = 'active'`, [binder.heroId]);   // ot: this turn has its omen
  await sql(`create or replace function public.rnd() returns double precision language sql volatile as 'select 0.99::double precision'`);   // every toss is lost
  assert.equal(await one(`select (public.omen_instinct(b, 'skill:cut_the_deck')).act from public.battles b where character_id = $1 and status = 'active'`, [binder.heroId]), 'skill:look_at_these_cuffs');
});

test('a blessing with a shield counts as a prayer that shields: in harmony it is stronger, and Atonement answers it', async () => {
  const p = await hero('Shielded', { cls: 'monk', role: 'lotus', level: 40 });
  await facing(p, 0);
  const shield = async (cm, mult) => (await sql(`select x.shield, x.log::text like '%Atonement%' atones from public.battles b, public.skills s,
      lateral public.battle_use_skill_v0188(jsonb_populate_record(b, jsonb_build_object('h_state', jsonb_build_object('cm', $2::jsonb))), jsonb_populate_record(s, jsonb_build_object('shield_pct', 0.1, 'mult', $3::numeric))) x
      where b.character_id = $1 and b.status = 'active' and s.id = 'blessing_of_courage'`, [p.heroId, JSON.stringify(cm), mult]))[0];
  const harmony = { k: 'harmony', c: 'monk', n: 3, h: 'atk' };
  assert.deepEqual(await shield(harmony, 0.7), await shield(harmony, 0));
  assert.ok((await shield(harmony, 0.7)).shield > (await shield({ ...harmony, h: 'sup' }, 0.7)).shield);
  const grace = { k: 'grace', c: 'priest', n: 0 };
  assert.deepEqual([(await shield(grace, 0.7)).atones, (await shield(grace, 0)).atones], [true, true]);
  assert.equal(await one(`select public.cm_priority($1::jsonb, jsonb_populate_record(s, '{"shield_pct": 0.1}'))::int from public.skills s where id = 'blessing_of_courage'`, [JSON.stringify(grace)]), 30);
});

test('in the battle for a land a company takes the effects of a class at its own scale, like every other blow', async () => {
  const p = await hero('Besieger', { cls: 'arcanist', role: 'elementalist', level: 40 }), foe = await hero('Besieged', { cls: 'warden', level: 40 });
  const id = await ring(p, foe, 0);
  const cm = { k: 'tide', c: 'tidecaller', wa: 'l', n: 0, bc: ['powder'], mem: [{ t: 1, h: 1, s: 0, d: 0, m: 2 }] };
  /** What it does to the second fighter, a hero or a company of the garrison: a burn, or a blow. */
  const takes = async (call, more) => {
    const t = await one(`select (${call}).state #> '{f,1}' from public.pvp_fights q, lateral jsonb_populate_record(q, jsonb_build_object('state',
      jsonb_set(jsonb_set(q.state, '{f,0}', (q.state #> '{f,0}') || jsonb_build_object('atk', 1000, 'cm', $2::jsonb)), '{f,1}', (q.state #> '{f,1}') || '{"res": {}}' || $3::jsonb))) p where q.id = $1`, [id, JSON.stringify(cm), JSON.stringify(more)]);
    return t.dots.at(-1)?.d ?? t.taken;
  };
  const company = { id: 'stl:1', company: 1, men: 10 };
  const [vs, duel] = await one(`select array[public.pvp_scale_vs('{"level": 40}', '{"level": 40, "company": 1}'), public.pvp_scale_vs('{"level": 40}', '{"level": 40}')]::float[]`);
  assert.ok(vs > duel * 1.2, `${vs} against ${duel}`);
  for (const call of [`public.cm_apply_p(p, 0, 1, '[{"t": "react", "from": "frost", "to": "fire"}]')`, `public.beach_take_p(p, 0, 1, 'powder')`, 'public.hour_back_p(p, 0, 1, 1)']) {
    const [troop, rival] = [await takes(call, company), await takes(call, {})];
    assert.ok(Math.abs(troop / rival / (vs / duel) - 1) < 0.03, `${call}: ${troop} and ${rival}`);
  }
});

test('a blow between heroes: as before up to level 20, then lighter with the root of the level', async () => {
  const [r] = await sql(`select array(select round(public.pvp_dmg_scale(l), 3)::float from unnest(array[1, 4, 7, 20, 30, 40, 50, 70]::numeric[]) l) a`);
  assert.deepEqual(r.a, [1, 0.7, 0.45, 0.45, 0.367, 0.318, 0.285, 0.241]);
});

test('rulers of level 30 to 70 have at least the health of the creatures of their level, and the step is taken once', async () => {
  const rows = await sql(`select l.lv, b.hp / n.hp r from unnest(array[30, 40, 50, 60, 70]) l(lv)
      cross join lateral (select avg(hp)::float hp from public.monsters where kind = 'boss' and level = l.lv) b
      cross join lateral (select avg(hp)::float hp from public.monsters where kind = 'normal' and level between l.lv - 1 and l.lv + 1) n`);
  for (const r of rows) assert.ok(r.r > 1 && r.r < 1.6, `level ${r.lv}: ${r.r}`);
  assert.equal(Number(await one(`select val from public.combat_tune where key = 'rulers_step'`)), 1);
});

test('a notice about a ruler pays 12 wins of its level or a little more, never 25', async () => {
  const [r] = await sql(`select count(*)::int n, min(q.reward_gold / public.fight_income(m.level)::float) lo, avg(q.reward_gold / public.fight_income(m.level)::float) av
      from public.quests q join public.monsters m on m.id = q.target where m.kind = 'boss' and q.kind = 'kill' and q.npc = 'board' and q.repeatable`);
  assert.ok(r.n > 900 && r.lo > 11.9 && r.av < 16, JSON.stringify(r));
});

test('Oath relics: a fifth at the Junk Dealer, and his cart asks what it always asked', async () => {
  const rows = await sql(`select id, value from public.resources where kind = 'oath' order by id`);
  assert.deepEqual(rows.map((r) => r.value), [20, 30, 100, 300, 1000]);
  const was = { oath_1: 40, oath_2: 150, oath_3: 500, oath_4: 1500, oath_5: 5000 }, seen = new Set();
  await sql(`update public.resources set tier = 18 where kind <> 'oath'`);   // so that nothing but relics comes on the cart
  for (let i = 0; i < 80 && seen.size < 5; i++) {
    await sql(`delete from public.junk_stock where city = 'hearthmoor'`);
    await sql(`select public.junk_refresh('hearthmoor')`);
    const [c] = await sql(`select j.ref, j.price::float price, public.junk_start_bid(($1::jsonb ->> j.ref)::numeric * j.qty * 2, public.tier_level(r.tier))::float asked
      from public.junk_stock j join public.resources r on r.id = j.ref where j.city = 'hearthmoor' and j.kind = 'resource'`, [JSON.stringify(was)]);
    assert.equal(c.price, c.asked, c.ref);
    seen.add(c.ref);
  }
  assert.equal(seen.size, 5);
});

test('the embassy sells the Pack Mule only; whoever owns a wagon sees it there and drives it', async () => {
  const p = await Player.create('Wagoner');
  const [e] = await sql(`select id, city from public.city_spots where kind = 'embassy' order by id limit 1`);
  await sql(`update public.characters set level = 40, gold = 5000000, location = $2, action = null where id = $1`, [p.heroId, e.city]);
  await sql(`update public.characters set city_spot = $2 where id = $1`, [p.heroId, e.id]);
  await p.call('embassy_register');
  await sql(`update public.merchants set volume = 1000000000 where character_id = $1`, [p.heroId]);
  const shelf = async () => (await p.call('embassy_state')).mounts.map((m) => m.id);
  assert.deepEqual(await shelf(), ['pack_mule']);
  for (const id of ['ox_cart', 'cov_wagon', 'caravan']) await assert.rejects(p.call('embassy_buy_mount', { p_id: id }), /no such pack beast/);
  const cap = Number(await one('select public.res_cap($1)', [p.heroId]));
  await sql(`insert into public.inventory (character_id, item_id, equipped, equip_slot) values ($1, 'caravan', true, 'mount')`, [p.heroId]);
  assert.deepEqual(await shelf(), ['pack_mule', 'caravan']);
  assert.equal(Number(await one('select public.res_cap($1)', [p.heroId])) - cap, 60000);
});
