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

test('the outer ring is part of the one web and needs level 41+', async () => {
  const [{ n, low }] = await sql(`select count(*)::int n, min(req_level)::int low from public.perks where id like 'w\\_o\\_%'`);
  assert.ok(n > 250, `${n} outer nodes`);
  assert.equal(low, 41);
  const [{ k }] = await sql(`select count(*)::int k from public.perks where id like 'w\\_o\\_key\\_%' and req_level = 60`);
  assert.equal(k, 15);   // v0.34.7: one for every place on the ring that has a crest
  // Every outer node connects back to the old web.
  const [{ total, reach }] = await sql(`
    with recursive e as (
      select p.id a, l b from public.perks p, unnest(p.links) l where p.class = 'web'
      union all select l, p.id from public.perks p, unnest(p.links) l where p.class = 'web'
    ), r(id) as (select 'w_heavy_hand'::text union select e.b from r join e on e.a = r.id where e.b not like 'w_start_%')
    select (select count(*)::int from public.perks where id like 'w\\_o\\_%') total,
           (select count(*)::int from r where id like 'w\\_o\\_%') reach`);
  assert.equal(reach, total);
});

test('a level 70 subclass fills its trunk and twig with 21 branch points; the Pinnacle needs 65', async () => {
  const branch = await sql(`
    with recursive e as (
      select p.id a, l b from public.perks p, unnest(p.links) l where p.class = 'branch'
      union all select l, p.id from public.perks p, unnest(p.links) l where p.class = 'branch'
    ), r(id, d) as (select 'b_guardian_root'::text, 0 union select e.b, r.d + 1 from r join e on e.a = r.id
                    join public.perks x on x.id = e.b where x.req_role = 'guardian' and coalesce(x.req_subclass, 'bulwark') = 'bulwark' and r.d < 40)
    select id, min(d) d from r where id <> 'b_guardian_root' group by id order by min(d), id`);
  assert.ok(branch.length <= 21, `${branch.length} nodes`);
  assert.ok(branch.some((b) => b.id === 'bulwark_x6'));
  const low = await warden('Pinnacle64', 64);
  let refused = null;
  for (const b of branch) {
    try { await low.call('learn_perk', { p_perk: b.id }); } catch (e) { refused ??= [b.id, e.message]; }
  }
  assert.equal(refused?.[0], 'bulwark_x6', JSON.stringify(refused));
  const p = await warden('Pinnacle70', 70);
  for (const b of branch) await p.call('learn_perk', { p_perk: b.id });
  const me = await p.call('get_my_state');
  assert.equal(me.branch_points, 21 - branch.length);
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
