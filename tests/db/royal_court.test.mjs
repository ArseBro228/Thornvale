// v0.25.2: the Royal Court in every capital: daily, hard and weekly tasks, Royal Reputation and charter relics.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

async function courtier(name, side, level = 30) {
  const p = await Player.create(name);
  const [s] = await sql(`select id, city from public.city_spots where kind = 'court' and npc = $1`, [side]);
  await sql(`update public.characters set level = $2, side = $3, location = $4, action = null where id = $1`, [p.heroId, level, side, s.city]);
  // A move resets the place in town, so the spot goes in its own update.
  await sql(`update public.characters set city_spot = $2 where id = $1`, [p.heroId, s.id]);
  return p;
}

test('every side has one Court in its capital, beside the Steward', async () => {
  const rows = await sql(`select s.id, count(cs.*)::int n, min(z.name) city from public.sides s
      left join public.city_spots cs on cs.kind = 'court' and cs.npc = s.id left join public.zones z on z.id = cs.city group by s.id`);
  assert.equal(rows.length, 7);
  for (const r of rows) assert.equal(r.n, 1, r.id);
  const [{ bad }] = await sql(`select count(*)::int bad from public.city_spots cs join public.sides s on s.id = cs.npc
      join public.zones z on z.id = cs.city where cs.kind = 'court' and z.name <> s.capital`);
  assert.equal(bad, 0);
});

test('the Herald offers 3 daily, 1 hard and 2 weekly tasks, the same all day', async () => {
  const p = await courtier('Courtly', 'sunreach');
  const a = await p.call('court_state');
  assert.equal(a.here, true);
  const by = (k) => a.tasks.filter((t) => t.period === k).length;
  assert.deepEqual([by('daily'), by('hard'), by('weekly')], [3, 1, 2]);
  const b = await p.call('court_state');
  assert.deepEqual(b.tasks.map((t) => t.id), a.tasks.map((t) => t.id));
  for (const t of a.tasks) assert.ok(t.reward.gold > 0 && t.reward.xp > 0 && t.reward.rep > 0, t.id);
  assert.ok(new Date(a.day_ends) > new Date() && new Date(a.week_ends) >= new Date(a.day_ends));
});

test('tasks are only taken at your own side\'s Court', async () => {
  const p = await courtier('Wrongcourt', 'kaldmark');
  const [s] = await sql(`select id, city from public.city_spots where kind = 'court' and npc = 'sunreach'`);
  await sql(`update public.characters set location = $2 where id = $1`, [p.heroId, s.city]);
  await sql(`update public.characters set city_spot = $2 where id = $1`, [p.heroId, s.id]);
  const st = await p.call('court_state');
  await assert.rejects(p.call('court_take', { p_task: st.tasks[0].id }), /serves another side/);
  const iso = await Player.create('Isleborn');
  await assert.rejects(iso.call('court_take', { p_task: 'd_stores' }), /sworn to a side/);
});

test('a task counts deeds and kills, pays gold, XP, reputation and relics, and is done for the day', async () => {
  const p = await courtier('Herald', 'varnholt', 30);
  await sql(`update public.court_tasks set min_level = 999 where period = 'hard' and id <> 'h_purge'`);
  // Force a known hard task for this test: the land-ruler hunt is easiest to count.
  await sql(`insert into public.character_court (character_id, task_id, pkey, side, status, progress, need)
             values ($1, 'h_purge', public.court_key('hard'), 'varnholt', 'active', 0, 40)`, [p.heroId]);
  // Kills in a varnholt land at the hero's level count; kills far below do not.
  const [m] = await sql(`select m.id from public.monsters m join public.zones z on z.id = m.zone_id join public.regions r on r.id = z.region
      where r.side = 'varnholt' and m.kind = 'normal' and m.level between 26 and 34 and z.dungeon is null limit 1`);
  const [low] = await sql(`select m.id from public.monsters m join public.zones z on z.id = m.zone_id join public.regions r on r.id = z.region
      where r.side = 'varnholt' and m.kind = 'normal' and m.level < 20 limit 1`);
  await sql(`select public.kill_credit($1, jsonb_build_object($2::text, 30, $3::text, 50))`, [p.heroId, m.id, low.id]);
  let [row] = await sql(`select * from public.character_court where character_id = $1 and task_id = 'h_purge'`, [p.heroId]);
  assert.equal(row.progress, 30);
  await sql(`select public.kill_credit($1, jsonb_build_object($2::text, 15))`, [p.heroId, m.id]);
  [row] = await sql(`select * from public.character_court where character_id = $1 and task_id = 'h_purge'`, [p.heroId]);
  assert.equal(row.status, 'ready');
  assert.equal(row.progress, 40);

  // A deed task: gathering counts through quest_do.
  await sql(`insert into public.character_court (character_id, task_id, pkey, side, status, progress, need)
             values ($1, 'd_stores', public.court_key('daily'), 'varnholt', 'active', 0, 12)`, [p.heroId]);
  await sql(`select public.quest_do($1, 'gather', 12)`, [p.heroId]);
  [row] = await sql(`select * from public.character_court where character_id = $1 and task_id = 'd_stores'`, [p.heroId]);
  assert.equal(row.status, 'ready');

  const before = await p.hero();
  await p.call('court_claim', { p_task: 'h_purge' });
  const after = await p.hero();
  assert.ok(after.gold > before.gold);
  const s2 = await p.call('court_state');
  assert.equal(s2.rep, 25);
  assert.equal(s2.relics.charter_1, 1);
  assert.equal((await sql(`select status from public.character_court where character_id = $1 and task_id = 'h_purge'`, [p.heroId]))[0].status, 'claimed');
  await assert.rejects(p.call('court_take', { p_task: 'h_purge' }), /already done that task/);
  const [{ body }] = await sql(`select body from public.adventure_log where character_id = $1 order by id desc limit 1`, [p.heroId]);
  assert.match(body, /Royal task done: Purge the marches/);
});

test('taking, dropping and handing in early', async () => {
  const p = await courtier('Dropper', 'sylvarran', 12);
  const st = await p.call('court_state');
  const t = st.tasks.find((x) => x.period === 'daily');
  const s1 = await p.call('court_take', { p_task: t.id });
  assert.equal(s1.tasks.find((x) => x.id === t.id).status, 'active');
  await assert.rejects(p.call('court_take', { p_task: t.id }), /already have that/);
  await assert.rejects(p.call('court_claim', { p_task: t.id }), /not finished/);
  const s2 = await p.call('court_drop', { p_task: t.id });
  assert.equal(s2.tasks.find((x) => x.id === t.id).status, null);
  await assert.rejects(p.call('court_take', { p_task: 'nope' }), /no such task/);
});

test('dungeon guardians drop charter relics, ordinary monsters outside dungeons never do', async () => {
  const p = await Player.create('Delver');
  const [g] = await sql(`select m.id from public.monsters m join public.zones z on z.id = m.zone_id join public.dungeons d on d.id = z.dungeon
      where m.kind = 'boss' and m.level >= 45 and z.floor = d.floors limit 1`);
  const got = (await sql(`select public.charter_drop_many($1, $2, 400) n`, [p.heroId, g.id]))[0].n;
  assert.ok(got > 100, `got ${got}`);
  const res = await sql(`select resource_id, qty from public.character_resources where character_id = $1 and resource_id like 'charter%'`, [p.heroId]);
  assert.deepEqual(res.map((r) => r.resource_id).sort(), ['charter_1', 'charter_2', 'charter_3']);
  const [out] = await sql(`select m.id from public.monsters m join public.zones z on z.id = m.zone_id where z.dungeon is null and m.level > 30 limit 1`);
  assert.equal((await sql(`select public.charter_drop_many($1, $2, 400) n`, [p.heroId, out.id]))[0].n, 0);
});

test('players cannot call the inner court functions', async () => {
  const p = await Player.create('Sneaky');
  for (const [fn, args] of [['court_rep_add', { cid: p.heroId, p_side: 'sunreach', n: 9999 }], ['court_do', { cid: p.heroId, acts: '{gather}', n: 9 }]]) {
    await assert.rejects(p.call(fn, args), /permission denied/);
  }
});
