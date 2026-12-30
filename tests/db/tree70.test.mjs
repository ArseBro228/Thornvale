// v0.21.3: the tree, the subclass branches, skills and Masters past level 40.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql, playFight } from './helpers.mjs';

useDb();

async function warden(name, level) {
  const p = await Player.create(name);
  await sql(`update public.characters set class = 'warden', role = 'guardian', subclass = 'bulwark', level = $2,
               str = 200, agi = 60, intellect = 20, vit = 200, gold = 10000000 where id = $1`, [p.heroId, level]);
  return p;
}

/** Points from `from` to every node of a tree a hero may walk: a node 1, a pair of gates 3. */
async function prices(where, from) {
  const rows = await sql(`select id, kind, gate, links from public.perks where ${where}`), by = new Map(rows.map((p) => [p.id, { ...p, near: new Set() }]));
  for (const p of by.values()) for (const l of p.links) if (by.has(l)) { p.near.add(l); by.get(l).near.add(p.id); }
  const cost = new Map([[from, 0]]), back = new Map(), rings = [[from]];
  for (let c = 0; c < rings.length; c++) for (const id of rings[c] ?? []) {
    if (cost.get(id) !== c) continue;
    for (const l of by.get(id).near) {
      const n = by.get(l), to = c + (n.kind === 'gate' ? 3 : 1);
      if (n.kind === 'start' || to >= (cost.get(l) ?? Infinity)) continue;
      cost.set(l, to); back.set(l, id); (rings[to] ??= []).push(l);
    }
  }
  const road = (to) => { const r = []; for (let k = to; k !== from; k = back.get(k)) r.unshift(k); return r; };
  return { rows, cost, road };
}

test('v0.45.0: no node asks for a level; what is strong stands far out, equally far for every class', async () => {
  const [{ top }] = await sql(`select max(req_level)::int top from public.perks where class in ('web', 'branch')`);
  assert.equal(top, 1);
  const crests = (await sql(`select id from public.perks where class = 'web' and kind = 'start' and start_class <> 'wanderer' and start_class <> all (public.hidden_classes())`)).map((r) => r.id);
  assert.equal(crests.length, 15);
  const least = {}, all = [];
  for (const c of crests) {
    const { rows, cost } = await prices(`class = 'web' and req_start is null`, c);
    assert.deepEqual(rows.filter((p) => p.kind !== 'start' && !cost.has(p.id)).map((p) => p.id), [], `${c} reaches everything`);
    for (const [id, n] of cost) least[id] = Math.min(least[id] ?? Infinity, n);
    const own = [...cost].filter(([id]) => id.startsWith('w2_elder_')).map(([, n]) => n);
    assert.equal(own.length, 16); all.push(Math.min(...own));
  }
  const of = (re) => Object.keys(least).filter((id) => re.test(id)).map((id) => least[id]);
  assert.ok(Object.keys(least).length > 4000);
  assert.equal(of(/^w_o_key_/).length, 15); assert.ok(Math.min(...of(/^w_o_key_/)) >= 40);
  assert.ok(Math.min(...of(/^w2_elder_/)) >= 45 && Math.max(...all) <= 60, `the last keystones: ${all}`);
  assert.ok(Math.min(...of(/^w_key_/)) >= 12);
});

test('the points of level 50 reach the top of a crown, those of level 45 do not, and level 70 leaves a choice', async () => {
  const { rows, road: to } = await prices(`class = 'branch' and req_role = 'guardian' and coalesce(req_subclass, 'bulwark') = 'bulwark'`, 'b_guardian_root');
  const road = to('bulwark_x6');
  assert.ok(road.length === 17 && rows.length > 50, `${road.length} steps, ${rows.length} nodes`);
  const low = await warden('Crown45', 45);
  for (const id of road.slice(0, 15)) await low.call('learn_perk', { p_perk: id });
  await assert.rejects(low.call('learn_perk', { p_perk: road[15] }), /No subclass points/);
  const p = await warden('Crown50', 50);
  for (const id of road) await p.call('learn_perk', { p_perk: id });
  assert.equal((await p.call('get_my_state')).branch_points, 0);
  await sql(`update public.characters set level = 70 where id = $1`, [p.heroId]);
  assert.equal((await p.call('get_my_state')).branch_points, 25 - road.length);
});

test('a new level 65 class skill is learned and used in a fight', async () => {
  const p = await warden('Earthsunder', 66);
  await assert.rejects((await warden('TooYoung', 60)).call('learn_skill', { p_skill: 'earthsunder' }), /level 65/);
  await p.call('learn_skill', { p_skill: 'earthsunder' });
  await sql(`update public.character_skills set equipped = true where character_id = $1 and skill_id = 'earthsunder'`, [p.heroId]);
  await p.moveTo('mossy_hollow');
  await p.call('start_fight', { p_monster: 'thornrat' });
  // Big skills start a fight cooling down (v0.22.5): make this one ready now.
  await sql(`update public.battles set skill_cds = '{}'::jsonb where character_id = $1 and status = 'active'`, [p.heroId]);
  let b = null;
  for (let i = 0; i < 6 && !b; i++) {
    try { b = await p.call('fight_action', { p_action: 'skill:earthsunder' }); } catch (e) {
      if (!/out of reach/.test(e.message)) throw e;
      const s = await p.call('fight_action', { p_action: 'advance' });
      if (s.status !== 'active') return;   // the fight ended while closing in
    }
  }
  assert.ok(b, 'the skill was used');
  assert.ok(b.status === 'won' || b.monster_hp < b.monster_max_hp);
  if (b.status === 'active') await playFight(p);
});

test('Masters teach three more ranks', async () => {
  const [{ five, eight }] = await sql(`select count(*) filter (where max_rank = 5)::int five, count(*) filter (where max_rank = 8)::int eight from public.trainings`);
  assert.ok(eight > 100 && five > 0);
});
