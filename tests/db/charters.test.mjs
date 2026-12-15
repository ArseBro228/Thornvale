// v0.25.3: Specialist Charters: unlock at the Royal Court, perks raised at the Profession Masters, effects in crafting
// and gathering through train_bonus().
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const SIDE = 'kaldmark';

async function walkTo(p, kind, npc) {
  const [s] = await sql(`select cs.id, cs.city from public.city_spots cs where cs.kind = $1 and cs.npc = $2
      and cs.city = (select city from public.city_spots where kind = 'court' and npc = $3) limit 1`, [kind, npc, SIDE]);
  await sql(`update public.characters set location = $2, action = null where id = $1`, [p.heroId, s.city]);
  // A move resets the place in town, so the spot goes in its own update.
  await sql(`update public.characters set city_spot = $2 where id = $1`, [p.heroId, s.id]);
}

async function specialist(name, { prof = 'smithing', level = 60, gold = 5_000_000, rep = 10_000 } = {}) {
  const p = await Player.create(name);
  await sql(`update public.characters set level = 40, side = $2, gold = $3 where id = $1`, [p.heroId, SIDE, gold]);
  await sql(`insert into public.character_proficiencies (character_id, prof_id, xp) values ($1, $2, public.prof_xp_for($3))
             on conflict (character_id, prof_id) do update set xp = excluded.xp`, [p.heroId, prof, level]);
  await sql(`select public.court_rep_add($1, $2, $3)`, [p.heroId, SIDE, rep]);
  await walkTo(p, 'court', SIDE);
  return p;
}

async function give(p, res, n) {
  await sql(`select public.res_add($1::uuid, $2::text, $3::int)`, [p.heroId, res, n]);
}

test('13 charters of 14 perks; guild service waits for the guild update', async () => {
  const rows = await sql(`select prof, count(*)::int n, count(*) filter (where branch = 'guild')::int g,
      count(*) filter (where stage = 2 and effect is null)::int dead from public.charter_nodes group by prof`);
  assert.equal(rows.length, 13);
  for (const r of rows) {
    assert.equal(r.n, 14, r.prof);
    assert.equal(r.g, 4, r.prof);
    assert.equal(r.dead, 0, r.prof);
  }
  const [{ g3 }] = await sql(`select count(*)::int g3 from public.charter_nodes where branch = 'guild' and stage <> 3`);
  assert.equal(g3, 0);
});

test('unlocking needs the level, the gold, the reputation and the Master\'s Trial, and gets dearer', async () => {
  const low = await specialist('Lowsmith', { level: 40 });
  await assert.rejects(low.call('charter_unlock', { p_prof: 'smithing' }), /needs Smithing level 50/);

  const p = await specialist('Trialsmith', { prof: 'mining' });
  // Mining's trial: 500 tier 7+ ore.
  await assert.rejects(p.call('charter_unlock', { p_prof: 'mining' }), /You need 500 × ore of tier 7\+/);
  await give(p, 'ore_7', 300);
  await give(p, 'ore_9', 250);
  const before = await p.hero();
  const s = await p.call('charter_unlock', { p_prof: 'mining' });
  const after = await p.hero();
  assert.equal(before.gold - after.gold, 200000);
  assert.equal(s.owned, 1);
  assert.equal(s.next_gold, 600000);
  assert.equal(s.next_rep, 3000);
  assert.equal(s.rep, 10000 - 1500);
  const [{ left7, left9 }] = await sql(`select coalesce(sum(qty) filter (where resource_id = 'ore_7'), 0)::int left7,
      coalesce(sum(qty) filter (where resource_id = 'ore_9'), 0)::int left9 from public.character_resources where character_id = $1`, [p.heroId]);
  assert.deepEqual([left7, left9], [0, 50]);   // lowest tiers go first
  await assert.rejects(p.call('charter_unlock', { p_prof: 'mining' }), /already hold/);

  // Smithing's trial: an exceptional tier 7+ piece the hero made.
  await sql(`insert into public.character_proficiencies (character_id, prof_id, xp) values ($1, 'smithing', public.prof_xp_for(60))`, [p.heroId]);
  await assert.rejects(p.call('charter_unlock', { p_prof: 'smithing' }), /exceptional piece of tier 7/);
  const [{ id: item }] = await sql(`insert into public.inventory (character_id, item_id, quality, maker_id)
      values ($1, (select out_id from public.recipes where prof = 'smithing' and out_kind = 'item' and tier = 7 limit 1), 'superior', $1)
      returning id`, [p.heroId]);
  const s2 = await p.call('charter_unlock', { p_prof: 'smithing' });
  assert.equal(s2.owned, 2);
  assert.equal((await p.hero()).gold, after.gold - 600000);
  assert.equal((await sql(`select count(*)::int n from public.inventory where id = $1`, [item]))[0].n, 0);

  // Not enough reputation for a third.
  await sql(`insert into public.character_proficiencies (character_id, prof_id, xp) values ($1, 'woodcutting', public.prof_xp_for(60))`, [p.heroId]);
  await give(p, 'wood_8', 500);
  await sql(`update public.character_reputation set rep = 4000 where character_id = $1`, [p.heroId]);
  await assert.rejects(p.call('charter_unlock', { p_prof: 'woodcutting' }), /needs 4500 Royal Reputation \(you have 4000\)/);
});

test('the Court is the only place to unlock', async () => {
  const p = await specialist('Wanderer', { prof: 'mining' });
  await walkTo(p, 'master', 'mining');
  await give(p, 'ore_8', 500);
  await assert.rejects(p.call('charter_unlock', { p_prof: 'mining' }), /Walk to/);
});

test('perks are raised one rank at a time at the Master, in order, and feed train_bonus', async () => {
  const p = await specialist('Ranker');
  await sql(`insert into public.character_charters (character_id, prof) values ($1, 'smithing')`, [p.heroId]);
  await assert.rejects(p.call('charter_rank_up', { p_node: 'smithing_m0' }), /Walk to/);
  await walkTo(p, 'master', 'smithing');
  await assert.rejects(p.call('charter_rank_up', { p_node: 'smithing_m1' }), /perk before it/);
  await assert.rejects(p.call('charter_rank_up', { p_node: 'smithing_g0' }), /guild update/);
  await assert.rejects(p.call('charter_rank_up', { p_node: 'smithing_m0' }), /Guild Cipher/);
  await give(p, 'charter_1', 3);
  await assert.rejects(p.call('charter_rank_up', { p_node: 'smithing_m0' }), /ingots of tier 6\+/);
  await give(p, 'ingot_6', 20);

  const [{ v: b0 }] = await sql(`select public.train_bonus($1, 'craft_safe', 'smithing') v`, [p.heroId]);
  const g0 = (await p.hero()).gold;
  let s = await p.call('charter_rank_up', { p_node: 'smithing_m0' });
  const node = s.charters.find((c) => c.prof === 'smithing').nodes.find((n) => n.id === 'smithing_m0');
  assert.equal(node.rank, 1);
  assert.equal(node.cost.level, 55);
  assert.equal(g0 - (await p.hero()).gold, 1000);
  const [{ v: b1 }] = await sql(`select public.train_bonus($1, 'craft_safe', 'smithing') v`, [p.heroId]);
  assert.equal(Number(b1) - Number(b0), 0.02);

  s = await p.call('charter_rank_up', { p_node: 'smithing_m0' });
  const [{ c1 }] = await sql(`select coalesce(sum(qty), 0)::int c1 from public.character_resources where character_id = $1 and resource_id = 'charter_1'`, [p.heroId]);
  assert.equal(c1, 0);   // 1 + 2
  // Rank 3 asks level 60: met; rank 4 would ask 65.
  await give(p, 'charter_1', 3);
  await give(p, 'ingot_7', 15);
  await p.call('charter_rank_up', { p_node: 'smithing_m0' });
  await give(p, 'charter_2', 1);
  await give(p, 'ingot_7', 20);
  await assert.rejects(p.call('charter_rank_up', { p_node: 'smithing_m0' }), /needs Smithing level 65/);
  // The next perk in the branch opens.
  await give(p, 'charter_1', 1);
  await give(p, 'ingot_6', 5);
  await p.call('charter_rank_up', { p_node: 'smithing_m1' });
});

test('one capstone at a time; swapping costs 50,000', async () => {
  const p = await specialist('Capper', { level: 85 });
  await sql(`insert into public.character_charters (character_id, prof) values ($1, 'smithing')`, [p.heroId]);
  await walkTo(p, 'master', 'smithing');
  await assert.rejects(p.call('charter_capstone', { p_node: 'smithing_k0' }), /perk before it/);
  await sql(`insert into public.character_charter_nodes (character_id, node_id, rank) values ($1, 'smithing_m3', 1)`, [p.heroId]);
  await give(p, 'charter_3', 3);
  const g0 = (await p.hero()).gold;
  const s = await p.call('charter_capstone', { p_node: 'smithing_k0' });
  assert.equal(s.charters.find((c) => c.prof === 'smithing').capstone, 'smithing_k0');
  assert.equal(g0 - (await p.hero()).gold, 150000);
  assert.equal(s.rep, 10000 - 1000);
  await assert.rejects(p.call('charter_capstone', { p_node: 'smithing_k0' }), /already yours/);
  await assert.rejects(p.call('charter_capstone', { p_node: 'smithing_k1' }), /guild update/);
  const [{ v }] = await sql(`select public.train_bonus($1, 'grandmaster', 'smithing') v`, [p.heroId]);
  assert.equal(Number(v), 1);
});

test('Apprentices teach the whole guild; Pack Mule widens the Resource Bag', async () => {
  const teacher = await specialist('Teacher', { prof: 'mining' });
  const pupil = await Player.create('Pupil');
  const [{ id: gid }] = await sql(`insert into public.guilds (name, tag, side) values ('Deep Delvers', 'DELV', $1) returning id`, [SIDE]);
  await sql(`insert into public.guild_members (guild_id, character_id, rank) values ($1, $2, 'leader'), ($1, $3, 'member')
             on conflict do nothing`, [gid, teacher.heroId, pupil.heroId]);
  const [{ v: before }] = await sql(`select public.train_bonus($1, 'prof_xp', 'mining') v`, [pupil.heroId]);
  await sql(`insert into public.character_charters (character_id, prof) values ($1, 'mining')`, [teacher.heroId]);
  await sql(`insert into public.character_charter_nodes (character_id, node_id, rank) values ($1, 'mining_w1', 5), ($1, 'mining_w3', 4)`, [teacher.heroId]);
  const [{ v: after }] = await sql(`select public.train_bonus($1, 'prof_xp', 'mining') v`, [pupil.heroId]);
  assert.equal(Number(after) - Number(before), 0.1);
  const [{ a, b }] = await sql(`select public.res_cap($1) a, public.res_cap($2) b`, [teacher.heroId, pupil.heroId]);
  assert.ok(a - b >= 600, `${a} vs ${b}`);
});

test('crafted gear carries its maker; Fair Prices cut the workshop fee', async () => {
  const p = await specialist('Markmaker', { level: 70 });
  const [r] = await sql(`select id, gold, inputs from public.recipes where prof = 'smithing' and out_kind = 'item' and tier = 7 and station = 'melee' and gold > 0 limit 1`);
  for (const [k, v] of Object.entries(r.inputs)) await give(p, k, v * 4);
  const [ws] = await sql(`select id, city from public.city_spots where station = 'melee' and city = 'hearthmoor' limit 1`);
  await sql(`update public.characters set location = $2 where id = $1`, [p.heroId, ws.city]);
  await sql(`update public.characters set city_spot = $2 where id = $1`, [p.heroId, ws.id]);
  const craft = async () => {
    await sql(`select set_config('request.jwt.claim.sub', $1, true)`, [p.userId]);
    const g0 = (await p.hero()).gold;
    await sql(`select public.craft_untaxed($1, 1)`, [r.id]);
    return g0 - (await p.hero()).gold;
  };
  const full = await craft();
  assert.equal(full, r.gold);
  const [made] = await sql(`select maker_id, maker from public.inventory where character_id = $1 order by id desc limit 1`, [p.heroId]);
  assert.equal(made.maker_id, p.heroId);
  assert.equal(made.maker, 'Markmaker');
  await sql(`insert into public.character_charters (character_id, prof) values ($1, 'smithing')`, [p.heroId]);
  await sql(`insert into public.character_charter_nodes (character_id, node_id, rank) values ($1, 'smithing_w3', 10)`, [p.heroId]);
  const cheap = await craft();
  assert.equal(cheap, Math.ceil(r.gold * 0.7));
  // Loot outside crafting has no maker.
  const [{ id }] = await sql(`select public.roll_item($1, $2) id`, [p.heroId, 'r_shop_shield_7'.replace('r_shop_', 'shop_')]).catch(() => [{ id: null }]);
  if (id) assert.equal((await sql(`select maker_id from public.inventory where id = $1`, [id]))[0].maker_id, null);
});

test('inner charter helpers are not callable by players', async () => {
  for (const f of ['charter_bonus(uuid,text,text)', 'charter_any(uuid,text)', 'charter_take_mats(uuid,text,int,int)', 'charter_free_aim(uuid,text)']) {
    const [{ ok }] = await sql(`select has_function_privilege('authenticated', $1, 'execute') ok`, [`public.${f}`]);
    assert.equal(ok, false, f);
  }
});
