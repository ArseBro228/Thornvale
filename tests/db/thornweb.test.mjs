// v0.18.6: the shared passive tree (Thornweb) and the subclass branches.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql, playFight } from './helpers.mjs';

useDb();

async function warden(name, level = 20) {
  const p = await Player.create(name);
  await sql(`update public.characters set class = 'warden', role = 'guardian', subclass = 'bulwark', level = $2,
               str = 30, agi = 20, intellect = 10, vit = 40, gold = 100000 where id = $1`, [p.heroId, level]);
  return p;
}
const nb = async (id) => (await sql(`select links from public.perks where id = $1`, [id]))[0].links;

test('the web is one connected tree with a start per class', async () => {
  const starts = await sql(`select start_class from public.perks where class = 'web' and kind = 'start' and not start_class = any(public.hidden_classes()) order by 1`);
  assert.deepEqual(starts.map((r) => r.start_class).sort(),
    ['arcanist', 'artificer', 'augur', 'bard', 'druid', 'hourkeeper', 'marshal', 'mimic', 'monk', 'necromancer', 'oathsworn', 'priest', 'ranger', 'twinsoul', 'wanderer', 'warden']);
  const [{ n }] = await sql(`select count(*)::int n from public.perks p, unnest(p.links) l where not exists (select 1 from public.perks x where x.id = l)`);
  assert.equal(n, 0, 'no link points at a missing node');
  // Everything is reachable from the Warden start without walking through another start.
  const [{ total, reach }] = await sql(`
    with recursive e as (
      select p.id a, l b from public.perks p, unnest(p.links) l where p.class = 'web'
      union all select l, p.id from public.perks p, unnest(p.links) l where p.class = 'web'
    ), r(id) as (
      select 'w_start_warden'::text
      union select e.b from r join e on e.a = r.id join public.perks x on x.id = e.b where x.kind <> 'start' or x.id = 'w_start_warden'
    ) select (select count(*)::int from public.perks where class = 'web' and kind <> 'start' and req_start is null) total, (select count(*)::int - 1 from r) reach`);
  assert.equal(reach, total);
});

test('learning walks from your own start, and points are counted per tree', async () => {
  const p = await warden('Webwalker');
  const st = 'w_start_warden';
  const first = (await sql(`select id from public.perks where class = 'web' and $1 = any(links) limit 1`, [st]))[0].id;
  // A node far away is refused, one next to the start is fine.
  await assert.rejects(p.call('learn_perk', { p_perk: 'w_key_glass_lantern' }), /Connect/);
  await assert.rejects(p.call('learn_perk', { p_perk: st }), /starting point/);
  await p.call('learn_perk', { p_perk: first });
  await assert.rejects(p.call('learn_perk', { p_perk: first }), /max rank/);
  const me = await p.call('get_my_state');
  assert.equal(me.perk_points, 20 + 4 - 1);
  assert.equal(me.branch_points, 1 + 4);
  assert.equal(me.web_start, st);
  // Another class's start is not a way through.
  await assert.rejects(p.call('learn_perk', { p_perk: 'w_start_druid' }), /starting point/);
});

test('travel nodes give attributes and notables reach the stat sheet', async () => {
  const p = await warden('Statwatch');
  const before = (await sql(`select * from public.char_stats($1)`, [p.heroId]))[0];
  // Walk to the Iron Hide notable (inward cluster) one connected step at a time.
  const path = await sql(`
    with recursive e as (
      select p.id a, l b from public.perks p, unnest(p.links) l where p.class = 'web'
      union all select l, p.id from public.perks p, unnest(p.links) l where p.class = 'web'
    ), r(id, path) as (
      select 'w_start_warden'::text, array[]::text[]
      union all select e.b, r.path || e.b from r join e on e.a = r.id where not e.b = any(r.path) and cardinality(r.path) < 6 and e.b not like 'w_start_%'
    ) select path from r where id = 'w_iron_hide' order by cardinality(path) limit 1`);
  for (const id of path[0].path) await p.call('learn_perk', { p_perk: id });
  const after = (await sql(`select * from public.char_stats($1)`, [p.heroId]))[0];
  assert.ok(after.def > before.def, 'Iron Hide raises armor');
  const attrs = (await sql(`select sum(coalesce((fx ->> 'a_str')::numeric, 0) + coalesce((fx ->> 'a_vit')::numeric, 0))::int s from public.perks where id = any($1)`, [path[0].path]))[0].s;
  assert.equal(after.str + after.vit - before.str - before.vit, attrs);
});

test('refunds keep the tree connected and the subclass branch follows the specialization', async () => {
  const p = await warden('Branchling', 25);
  await p.moveTo('hearthmoor');
  await sql(`update public.characters set city_spot = 'hm_warden' where id = $1`, [p.heroId]).catch(() => {});
  const a = (await sql(`select id from public.perks where class = 'web' and 'w_start_warden' = any(links) limit 1`))[0].id;
  const b = (await sql(`select id from public.perks where class = 'web' and $1 = any(links) and kind <> 'start' limit 1`, [a]))[0]?.id
    ?? (await nb(a)).find((x) => !x.startsWith('w_start'));
  await p.call('learn_perk', { p_perk: a });
  await p.call('learn_perk', { p_perk: b });
  const cut = await sql(`select public.perk_tree_connected($1, 'web', $2) ok`, [p.heroId, a]);
  assert.equal(cut[0].ok, false, 'taking the first node away would strand the second');
  const leaf = await sql(`select public.perk_tree_connected($1, 'web', $2) ok`, [p.heroId, b]);
  assert.equal(leaf[0].ok, true);
  // Branch: trunk, one side of its fork, then only the Bulwark's bough.
  for (const id of ['b_guardian_t1', 'b_guardian_t2', 'b_guardian_fork_a', 'b_guardian_fork', 'bulwark_fork_a', 'bulwark_n0']) await p.call('learn_perk', { p_perk: id });
  await assert.rejects(p.call('learn_perk', { p_perk: 'sentinel_fork_a' }), /specialization/);
  await assert.rejects(p.call('learn_perk', { p_perk: 'b_warlord_t1' }), /path/);
  // Switching specialization drops the bough but keeps trunk and web.
  await sql(`update public.characters set subclass = 'sentinel' where id = $1`, [p.heroId]);
  await sql(`select public.spec_cleanup($1)`, [p.heroId]);
  const owned = (await sql(`select perk_id from public.character_perks where character_id = $1 order by 1`, [p.heroId])).map((r) => r.perk_id);
  assert.ok(owned.includes('b_guardian_fork') && owned.includes(a) && !owned.some((id) => id.startsWith('bulwark')));
});

test('a fight carries the web damage bonuses and still plays', async () => {
  const p = await warden('Emberfist', 12);
  await sql(`insert into public.character_perks (character_id, perk_id, rank)
             select $1, id, 1 from public.perks where id in ('w_heavy_hand', 'w_earthen_might')`, [p.heroId]);
  await p.moveTo('mossy_hollow');
  await p.call('start_fight', { p_monster: 'thornrat' }).catch(async () => {
    const m = (await sql(`select id from public.monsters where zone = 'mossy_hollow' limit 1`))[0].id;
    await p.call('start_fight', { p_monster: m });
  });
  const b = (await sql(`select hero from public.battles where character_id = $1 order by id desc limit 1`, [p.heroId]))[0];
  assert.ok(Number(b.hero.web.el.physical) > 0.1);
  assert.ok(Number(b.hero.web.melee) > 0.09);
  const { battle } = await playFight(p);
  assert.ok(battle.status !== 'active');
});

test('a hero can still pick a subclass at 10 and a specialization at 20', async () => {
  const p = await Player.create('Pathfinder');
  await sql(`update public.characters set class = 'warden', level = 10 where id = $1`, [p.heroId]);
  await p.call('choose_role', { p_role: 'guardian' });
  await assert.rejects(p.call('choose_subclass', { p_subclass: 'bulwark' }), /20/);
  await sql(`update public.characters set level = 20 where id = $1`, [p.heroId]);
  await p.call('choose_subclass', { p_subclass: 'bulwark' });
  const h = await p.hero();
  assert.equal(h.role, 'guardian');
  assert.equal(h.subclass, 'bulwark');
  await p.call('learn_perk', { p_perk: 'b_guardian_t1' });
});
