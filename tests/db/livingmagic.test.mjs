// v0.34.8: living lines, grand enchantments, 24 runes and the words they spell, Sigils bound from runes, bargains.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { clime, db, useDb, Player, sql } from './helpers.mjs';

useDb();

const BIG = 100000;
async function hero(name, cls = 'warden', level = 60) {
  const p = await Player.create(name);
  const role = (await sql(`select role from public.subclasses where class = $1 order by role limit 1`, [cls]))[0].role;
  await sql(`update public.characters set class = $2, role = $3, level = $4, str = 60, agi = 40, intellect = 40, vit = 60, gold = 1000000 where id = $1`, [p.heroId, cls, role, level]);
  return p;
}
const one = async (q, v = []) => Object.values((await sql(q, v))[0])[0];
const prof = (p, id, lvl) => sql(`insert into public.character_proficiencies (character_id, prof_id, xp) values ($1, $2, public.prof_xp_for($3)) on conflict (character_id, prof_id) do update set xp = excluded.xp`, [p.heroId, id, lvl]);
const stock = (p, res, n) => sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, $2, $3) on conflict (character_id, resource_id) do update set qty = excluded.qty`, [p.heroId, res, n]);
const purse = async (p) => { for (const { id } of await sql(`select id from public.resources where id ~ '^(essence|cutgem)_'`)) await stock(p, id, 500); };
const asPlayer = async (q) => { await db.query('savepoint s'); await db.query('set local role authenticated'); try { return (await db.query(q)).rows; } finally { await db.query('rollback to savepoint s'); await db.query('set local role postgres'); } };
/** A thing on the hero, worn or not. */
async function gear(p, slot, { rarity = 'epic', bonus = {}, worn = null, level = 30 } = {}) {
  const t = await one(`select id from public.item_templates where slot = $1 and min_level <= $2 and not (coalesce(mods, '{}') ? 'summon_dmg') order by min_level desc, id limit 1`, [slot, level]);
  if (worn) await sql(`update public.inventory set equip_slot = null, equipped = false where character_id = $1 and equip_slot = $2`, [p.heroId, worn]);
  return Number(await one(`insert into public.inventory (character_id, item_id, rarity, quality_mult, bonus, equip_slot, equipped, durability, max_durability) values ($1, $2, $3, 1, $4, $5::text, $5::text is not null, 60, 60) returning id`, [p.heroId, t, rarity, bonus, worn]));
}
const bonus = (id) => one(`select bonus from public.inventory where id = $1`, [id]);
const magic = (p) => one(`select public.gear_magic($1)`, [p.heroId]);
const near = (a, b, m = '') => assert.ok(Math.abs(Number(a) - b) < 1e-6, `${m} ${a} is not ${b}`);
const rune = async (p, kind, rank = 1) => Number(await one(`insert into public.character_runes (character_id, kind, rank) values ($1, $2, $3) returning id`, [p.heroId, kind, rank]));
async function smith(name, cls) {
  const p = await hero(name, cls);
  await purse(p);
  await sql(`update public.characters set location = 'hearthmoor', city_spot = (select id from public.city_spots where kind = 'smith' and city = 'hearthmoor' limit 1) where id = $1`, [p.heroId]);
  return p;
}

test('living lines stand in every pool and roll with the sign they need', async () => {
  for (const [slot, n] of [['weapon', 5], ['chest', 4], ['shield', 4], ['ring', 5], ['belt', 5], ['tool', 0]]) {
    assert.equal((await one(`select public.ench_living($1)`, [slot])).length, n, slot);
  }
  const all = await sql(`select s, k from unnest(array['weapon', 'head', 'necklace']) s, unnest(public.ench_living(s)) k`);
  assert.equal(new Set(all.map((x) => x.k)).size, 14);
  for (const { s, k } of all) {
    assert.ok((await one(`select public.ench_pool($1)`, [s])).includes(k));
    const max = Number(await one(`select public.ench_max($1, 40, 50)`, [k])), roll = Number(await one(`select public.ench_roll($1, 40, 50, 0.75)`, [k]));
    assert.equal(max < 0, k.endsWith(':taken'), k);
    assert.ok(Math.abs(roll) <= Math.abs(max) + 1e-4 && Math.abs(roll) >= Math.abs(max) * 0.74, `${k} ${roll} of ${max}`);
  }
  const p = await smith('Livingline');
  await prof(p, 'enchanting', 60);
  const w = await gear(p, 'weapon', { worn: 'hand1' });
  const e = await p.call('enchant_targeted', { p_inv: w, p_stats: ['night:dmg', 'combo:dmg', 'atk'] });
  assert.ok(e['night:dmg'] > 0.05 && e['combo:dmg'] > 0.06);
  const m = await one(`select public.when_map($1)`, [p.heroId]);
  assert.ok(Math.abs(m['night:dmg'] - e['night:dmg']) < 0.001);
  await assert.rejects(p.call('enchant_targeted', { p_inv: w, p_stats: ['day:taken'] }), /cannot go on/);
});

test('a grand enchantment: who may lay it, one on an item, beside its lines', async () => {
  const p = await smith('Grandhand');
  const w = await gear(p, 'weapon', { worn: 'hand1', bonus: { atk: 5 } }), poor = await gear(p, 'weapon', { rarity: 'common' }), ring = await gear(p, 'ring');
  await prof(p, 'enchanting', 49);
  await assert.rejects(p.call('enchant_grand', { p_inv: w, p_grand: 'fifth_bell' }), /needs Enchanting 50/);
  await prof(p, 'enchanting', 80);
  await assert.rejects(p.call('enchant_grand', { p_inv: poor, p_grand: 'fifth_bell' }), /Only rare gear/);
  await assert.rejects(p.call('enchant_grand', { p_inv: ring, p_grand: 'fifth_bell' }), /does not fit/);
  const gold = await one(`select gold from public.characters where id = $1`, [p.heroId]);
  await p.call('enchant_grand', { p_inv: w, p_grand: 'fifth_bell' });
  assert.ok((await one(`select gold from public.characters where id = $1`, [p.heroId])) < gold);
  await assert.rejects(p.call('enchant_grand', { p_inv: w, p_grand: 'fifth_bell' }), /already carries/);
  await p.call('enchant_random', { p_inv: w });
  assert.equal((await bonus(w))['grand:fifth_bell'], 1, 'lines come and go beside it');
  await p.call('enchant_grand', { p_inv: w, p_grand: 'red_harvest' });
  const b = await bonus(w);
  assert.ok(b['grand:red_harvest'] && !b['grand:fifth_bell']);
  assert.deepEqual(await magic(p), { 'broke:dmg': 0.25, 'broke:cds': 2 });
  const info = await p.call('enchant_info');
  assert.equal(info.items.find((i) => i.id === w).grand.id, 'red_harvest');
  assert.ok(info.items.find((i) => i.id === ring).cost_grand.gold > 0);
});

test('of one kind only the harder one works, and nothing in the bag or broken does', async () => {
  const p = await hero('Twicelaid');
  await gear(p, 'chest', { worn: 'chest', bonus: { 'grand:last_breath': 1 } });
  const head = await gear(p, 'head', { worn: 'head', bonus: { 'grand:answering_briar': 1 } });
  await gear(p, 'ring', { bonus: { 'grand:second_voice': 1 } });
  assert.deepEqual(Object.keys(await magic(p)).sort(), ['ans:shield', 'hurt:taken']);
  await sql(`update public.inventory set durability = 0 where id = $1`, [head]);
  assert.deepEqual(await magic(p), { 'save:once': 0.15 });
  // It reaches the fighter, and the markers do not.
  const w = (await one(`select public.web_dmg($1)`, [p.heroId])).w;
  assert.deepEqual(w, { 'save:once': 0.15 });
});

test('Old Hunger is fed by fights and grows in steps', async () => {
  const p = await hero('Feeder');
  const w = await gear(p, 'weapon', { worn: 'hand1', bonus: { 'grand:old_hunger': 1 } });
  assert.equal((await magic(p))['any:dmg'], 0);
  await sql(`select public.gear_feed($1, 40)`, [p.heroId]);
  near((await magic(p))['any:dmg'], 0.01);
  assert.equal((await bonus(w))['grand:old_hunger'], 41);
  await sql(`select public.gear_feed($1, 5000)`, [p.heroId]);
  near((await magic(p))['any:dmg'], 0.2);
});

test('there are 24 runes with a letter and a meaning, and every word can be spelled', async () => {
  const kinds = await sql(`select id, letter, means from public.rune_kinds order by sort`);
  assert.equal(kinds.length, 24);
  assert.equal(new Set(kinds.map((k) => k.letter)).size, 24);
  assert.ok(kinds.every((k) => k.means));
  const words = await sql(`select w.id, w.kind, w.secret, w.runes, w.riddle, s.runes hidden from public.rune_words w left join public.rune_word_secrets s on s.word = w.id order by sort`);
  assert.equal(words.length, 16);
  const seen = new Set();
  for (const w of words) {
    const r = w.runes ?? w.hidden;
    assert.equal(!!w.hidden, w.secret); assert.equal(!!w.runes, !w.secret); assert.equal(!!w.riddle, w.secret);
    assert.equal(r.length, 3); assert.ok(r.every((x) => kinds.some((k) => k.id === x)), w.id);
    seen.add(`${w.kind}:${r}`);
  }
  assert.equal(seen.size, 16);
  const shown = await asPlayer(`select * from public.rune_words`);
  assert.equal(shown.length, 16);
  assert.ok(shown.every((w) => !w.secret || !w.runes));
  await assert.rejects(asPlayer(`select * from public.rune_word_secrets`), /permission denied/);
  await assert.rejects(asPlayer(`select public.rune_word_of('{uruz,raido,dagaz}', 'ring')`), /permission denied/);
});

test('three runes in the right order spell a word; the wrong order does not', async () => {
  const p = await smith('Runespell');
  const w = await gear(p, 'weapon', { worn: 'hand1' });
  const [s, o, l] = [await rune(p, 'sowilo', 3), await rune(p, 'othala', 4), await rune(p, 'laguz', 3)];
  assert.equal(await p.call('rune_socket', { p_rune: l, p_inv: w }), null);
  await p.call('rune_socket', { p_rune: o, p_inv: w });
  assert.equal(await p.call('rune_socket', { p_rune: s, p_inv: w }), null, 'L O S is no word');
  await p.call('rune_unsocket', { p_rune: s }); await p.call('rune_unsocket', { p_rune: l });
  await p.call('rune_socket', { p_rune: s, p_inv: w });   // the first free socket
  assert.equal(await p.call('rune_socket', { p_rune: l, p_inv: w }), 'sun');
  const b = await bonus(w);
  assert.equal(b['word:sun'], 3, 'as strong as the weakest rune');
  assert.ok(b['ans:pow'] > 0 && b.hp_pct > 0, 'and the runes still give what they give');
  const m = await magic(p);
  near(m['day:dmg'], 0.12 * 1.1); near(m.crit, 0.02 * 1.1);
  const a = Number(await one(`select public.perk_bonus($1, 'crit')`, [p.heroId]));
  await p.call('rune_unsocket', { p_rune: o });
  assert.equal((await bonus(w))['word:sun'], undefined);
  near(a - Number(await one(`select public.perk_bonus($1, 'crit')`, [p.heroId])), 0.022, 'the word reaches the stats');
  assert.deepEqual((await p.call('rune_state')).found, { sun: ['sowilo', 'othala', 'laguz'] });
});

test('secret words: told to nobody before they are spelled, the first hero is named, copies count once', async () => {
  const p = await smith('Skaldling'), q = await smith('Latecomer');
  assert.deepEqual((await p.call('rune_state')).found, {});
  const spell = async (h, slot, worn, runes, rank) => { const i = await gear(h, slot, { worn }); let w; for (const k of runes) w = await h.call('rune_socket', { p_rune: await rune(h, k, rank), p_inv: i }); return w; };
  assert.equal(await spell(p, 'ring', 'ring1', ['uruz', 'raido', 'dagaz'], 2), 'eldest');
  assert.equal((await magic(p))['ans:rest'], undefined, 'the fixed half sleeps below rank III');
  assert.equal(await spell(p, 'ring', 'ring2', ['uruz', 'raido', 'dagaz'], 3), 'eldest');
  const m = await magic(p);
  assert.equal(m['ans:rest'], 1); near(m['ans:pow'], 0.15 * 1.1, 'once, at its best');
  assert.equal(await spell(q, 'ring', 'ring1', ['uruz', 'raido', 'dagaz'], 1), 'eldest');
  assert.equal(await spell(q, 'weapon', 'hand1', ['uruz', 'raido', 'dagaz'], 1), null, 'a word belongs to one kind of gear');
  assert.equal((await q.call('rune_state')).firsts.eldest.hero_name, 'Skaldling');
  assert.equal(await one(`select count(*)::int from public.chat_messages where body like 'Skaldling is the first hero of Thornvale to spell%'`), 1);
});

test('a Sigil is bound from two loose runes and then belongs to the hero', async () => {
  const p = await smith('Bindrune');
  await prof(p, 'runecrafting', 9);
  const a = await rune(p, 'thurisaz', 2); await rune(p, 'thurisaz', 5); await rune(p, 'uruz', 1);
  await assert.rejects(p.call('sigil_bind', { p_sigil: 'breaker' }), /needs Runecrafting 10/);
  await prof(p, 'runecrafting', 10);
  await assert.rejects(p.call('sigil_bind', { p_sigil: 'breaker' }), /loose Uruz rune of rank 2/);
  await rune(p, 'uruz', 2);
  await p.call('sigil_bind', { p_sigil: 'breaker' });
  assert.deepEqual((await sql(`select kind, rank from public.character_runes where character_id = $1 order by 1`, [p.heroId])).map((r) => `${r.kind}${r.rank}`), ['thurisaz5', 'uruz1'], `the weakest that will do (not ${a})`);
  assert.ok((await p.call('get_my_state')).sigils_owned.includes('breaker'));
  await assert.rejects(p.call('sigil_bind', { p_sigil: 'breaker' }), /know that Sigil/);
  await assert.rejects(p.call('sigil_bind', { p_sigil: 'ember' }), /cannot be bound/);
});

test('what the eight bound Sigils make of a skill', async () => {
  const S = (sig, cond, extra = '') => one(`select to_jsonb(public.skill_sigiled(s, $1, $1, 60)) || jsonb_build_object('m0', s.mult, 'op', public.combo_opens(public.skill_sigiled(s, $1, $1, 60)), 'op0', public.combo_opens(s)) from public.skills s where s.summon is null and s.mult > 0 and ${cond} order by s.id limit 1 ${extra}`, [sig]);
  const hits = `not s.stun and s.dot_turns = 0 and s.weak_turns = 0 and s.exec_below = 0 and not coalesce(s.fx, '{}') ?| array['opens', 'blight']`;
  const k = await S(['kindler', 'ember'], hits);
  assert.deepEqual([k.op0, k.op], [null, 'burning']); near(k.mult, k.m0 * 0.9);
  const c = await S(['closing'], `s.dot_turns > 0`);
  assert.ok(c.op0); assert.equal(c.op, null);
  assert.equal((await S(['closing'], hits)).fx.opens, undefined, 'does not fit a skill that opens nothing');
  const r = await S(['reaper'], hits);
  near(r.exec_mult, r.m0 * 1.5); assert.equal(Number(r.exec_below), 0.3); near(r.mult, r.m0 * 0.9);
  const b = await S(['overcharge', 'blood'], `s.kind = 'magic' and s.mana > 0`);
  assert.equal(b.mana, 0); assert.ok(b.fx.hp_cost >= 0.04);
  assert.equal((await S(['breaker'], hits)).fx.crack, 2);
  const mo = (sig, tn, last) => one(`select (public.skill_moment(public.skill_sigiled(s, $1, $1, 60), $2, $3)).mult / s.mult from public.skills s where s.id = $4`, [sig, tn, last, r.id]);
  near(await mo(['patience'], 5, 2), 1.15); near(await mo(['patience'], 30, null), 1.4);
  await clime({ on: true, night: true }); near(await mo(['moon'], 1, null), 1.2);
  await clime({ on: true, night: false }); near(await mo(['moon'], 1, null), 0.95);
});

// ---- in fights
const calm = (p, over = {}) => {
  const o = { monster_hp: BIG, monster_max_hp: BIG, monster_atk: 60, distance: 0, m_reach: 1, swings_left: 1, swings_total: 1, monster_heavy: null, mana: 300, max_mana: 500, turn: 4,
    hero_hp: 1000, hero_max_hp: 2000, shield: 0, m_state: '{"x": 1}', h_state: '{}', m_weak_turns: 0, m_res: '{}', pets: '[]', stunned: false, skill_cds: '{}', ...over };
  const keys = Object.keys(o);
  return sql(`update public.battles set ${keys.map((k, i) => `${k} = $${i + 2}`).join(', ')}, hero = hero || '{"dodge": 0, "block": 0, "thorns": 0, "regen": 0, "crit": 0}'
    where character_id = $1 and status = 'active'`, [p.heroId, ...keys.map((k) => o[k])]);
};
async function fight(p, over) {
  await p.moveTo('mossy_hollow');
  await p.call('start_fight', { p_monster: 'bramble_wolf' });
  await calm(p, over);
}
const withWeb = async (p, w, expr, over = {}) => {
  await calm(p, over); await sql(`select setseed(0.3)`);
  return one(`select to_jsonb(${expr}) from (select (jsonb_populate_record(b, jsonb_build_object('hero', b.hero || jsonb_build_object('web', jsonb_build_object('w', $2::jsonb))))) b from public.battles b where character_id = $1 and status = 'active') q`, [p.heroId, w]);
};

test('the fifth blow, the first blow, the last breath, and skills readied by a broken Poise', async () => {
  const p = await hero('Moments');
  await fight(p);
  const hit = `public.battle_hit(q.b, 1, false, 'Test', 'physical')`;
  const base = (await withWeb(p, {}, hit)).dmg_dealt, w = { 'fifth:dmg': 1 };
  const four = await withWeb(p, w, hit, { h_state: '{"n5": 3}' }), five = await withWeb(p, w, hit, { h_state: '{"n5": 4}' });
  assert.equal(four.dmg_dealt, base); assert.equal(four.h_state.n5, 4);
  assert.ok(Math.abs(five.dmg_dealt / base - 2) < 0.05, `${five.dmg_dealt / base}`); assert.equal(five.h_state.n5, 0);
  assert.ok(five.log.some((l) => l.k === 'l_magic_fifth'));
  const hurt = `public.battle_hurt(q.b, 400, 'fire', true)`;
  const plain = (await withWeb(p, {}, hurt)).dmg_taken, first = await withWeb(p, { 'first:taken': -0.5 }, hurt);
  assert.ok(first.dmg_taken < plain * 0.6); assert.equal(first.h_state.fst, true);
  assert.equal((await withWeb(p, { 'first:taken': -0.5 }, hurt, { h_state: '{"fst": true}' })).dmg_taken, plain);
  const save = await withWeb(p, { 'save:once': 0.15 }, hurt, { hero_hp: 5 });
  assert.equal(save.hero_hp, 300); assert.equal(save.h_state.sv, true);
  assert.ok((await withWeb(p, { 'save:once': 0.15 }, hurt, { hero_hp: 5, h_state: '{"sv": true}' })).hero_hp <= 0);
  const crack = await withWeb(p, { 'broke:cds': 2 }, `public.battle_crack(q.b, 99)`, { skill_cds: '{"a": 5, "b": 1}' });
  assert.deepEqual(crack.skill_cds, { a: 3, b: 0 });
  assert.equal((await one(`select public.when_answer('{"w": {"ans:shield": 0.08}}', '{"hit": 0.8}')`)).shield, 0.08);
  assert.equal((await one(`select public.when_answer('{"w": {"ans:pow": -0.2}}', '{"hit": 0.8}')`)).hit, 0.64);
});

test('Sigils at work: waiting, more Poise, a readier answer', async () => {
  const p = await hero('Patient');
  await fight(p);
  const id = await one(`select id from public.skills where class = 'warden' and scope = 'class' and mult > 0 and not stun and dot_turns = 0 and weak_turns = 0 and not coalesce(fx, '{}') ? 'opens' order by min_level limit 1`);
  const use = (sig, over) => withWeb(p, {}, `(select public.battle_use_skill(q.b, public.skill_sigiled(s, '{${sig}}', '{${sig}}', 60)) from public.skills s where s.id = '${id}')`, over);
  const base = await use('', {}), late = await use('patience', { h_state: '{}', turn: 8 }), soon = await use('patience', { h_state: `{"lu": {"${id}": 6}}`, turn: 8 });
  assert.ok(Math.abs(late.dmg_dealt / base.dmg_dealt - 1.4) < 0.03); assert.ok(Math.abs(soon.dmg_dealt / base.dmg_dealt - 1.1) < 0.03);
  assert.equal(late.h_state.lu[id], 8);
  assert.equal((await use('bell', { h_state: '{"an": {"id": "shield_catch", "r": 9}}' })).h_state.an.r, 8);
  const cs = { m_state: '{"cs": {"bleeding": {"t": 9, "by": "x"}}, "po": {"m": 9, "n": 9}}' };
  assert.equal((await use('', cs)).m_state.po.n - (await use('breaker', cs)).m_state.po.n, 2);
});

test('bargains give and take, and say so', async () => {
  const b = await sql(`select id, fx, stats from public.curses where bargain`);
  assert.equal(b.length, 6);
  const bad = (k, v) => (k === 'skill:hp' ? true : k.endsWith(':taken') ? v > 0 : v < 0);
  for (const c of b) { const e = Object.entries(c.fx); assert.ok(e.some(([k, v]) => bad(k, v)) && e.some(([k, v]) => !bad(k, v)), c.id); }
  const p = await hero('Dealmaker');
  const i = await gear(p, 'ring', { worn: 'ring1' });
  await sql(`update public.curses set weight = case when id = 'glass' then 1000000 else 1 end where true`);
  const c = await one(`select public.curse_item($1)`, [i]);
  assert.deepEqual([c.id, c.bargain], ['glass', true]);
  assert.ok((await one(`select public.when_map($1)`, [p.heroId]))['any:dmg'] > 0);
  await fight(p, { monster_hp: 1 });
  await p.call('fight_action', { p_action: 'attack' });
  assert.ok((await sql(`select body from public.adventure_log where character_id = $1`, [p.heroId])).some((l) => /offers you a deal: Bargain of Glass/.test(l.body)));
});

test('the ring knows the new moments too', async () => {
  const a = await hero('Ropeside'), c = await hero('Cornerpost');
  const [{ f }] = await sql(`select jsonb_build_array(public.pvp_fighter_live($1, 'a'), public.pvp_fighter_live($2, 'b')) f`, [a.heroId, c.heroId]);
  const hit = async (wa, wb, over = {}, m = 0.3) => {
    const st = { f: [{ ...f[0], web: { w: wa }, crit: 0, ...over.a }, { ...f[1], web: { w: wb }, dodge: 0, block: 0, ...over.b }], round: 4, actor: 0, turn: 0, dist: 1 };
    const [{ id }] = await sql(`insert into public.pvp_fights (location, challenger, target, side_a, side_b, kind, stake, status, live, started_at, state, log)
      values ('hearthmoor', $1, $2, array[$1]::uuid[], array[$2]::uuid[], 'duel', 0, 'active', true, now(), $3, '[]') returning id`, [a.heroId, c.heroId, JSON.stringify(st)]);
    await sql(`select setseed(0.3)`);
    const r = await one(`select (public.pvp_hit_v0345(p, 0, 1, $2, false, 'Test hits')).state -> 'f' from public.pvp_fights p where id = $1`, [id, m]);
    await sql(`delete from public.pvp_fights where id = $1`, [id]);
    return r;
  };
  const base = (await hit({ x: 1 }, {}))[0].dealt;
  assert.ok(Math.abs((await hit({ 'fifth:dmg': 1 }, {}, { a: { n5: 4 } }))[0].dealt / base - 2) < 0.06);
  assert.equal((await hit({ 'fifth:dmg': 1 }, {}, { a: { n5: 1 } }))[0].dealt, base);
  const first = await hit({ x: 1 }, { 'first:taken': -0.5 });
  assert.ok(first[0].dealt < base * 0.6 && first[1].fst);
  const saved = (await hit({ x: 1 }, { 'save:once': 0.2 }, { b: { hp: 1 } }, 3))[1];
  assert.ok(saved.out == null && saved.hp > 1 && saved.sv, JSON.stringify([saved.out, saved.hp]));
});

test('loot of level 10 and up can roll a living line, tools and beginner gear never do', async () => {
  const p = await Player.create('Lootliver');
  const lines = async (where, n) => (await sql(`with t as (select id from public.item_templates where ${where} order by id limit 1), r as (
      select public.roll_item($1, (select id from t)) i from generate_series(1, $2)) select count(*)::int n from r`, [p.heroId, n]))[0].n;
  const seen = async () => (await sql(`select distinct k from public.inventory i cross join lateral jsonb_object_keys(i.bonus) k where i.character_id = $1 and k like '%:%'`, [p.heroId])).map((x) => x.k);
  await lines(`slot = 'weapon' and rarity = 'rare' and min_level < 10`, 60);
  await lines(`slot = 'tool' and tool_tier >= 4`, 30);
  assert.deepEqual(await seen(), []);
  await lines(`slot = 'weapon' and rarity = 'rare' and min_level >= 30`, 150);
  const got = await seen();
  assert.ok(got.length >= 2 && got.every((k) => ['combo:dmg', 'hi:dmg', 'lo:dmg', 'broke:dmg', 'night:dmg'].includes(k)), got.join());
});
