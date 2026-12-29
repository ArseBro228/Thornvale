// v0.25.2: the Royal Court in every capital: daily, hard and weekly tasks, Royal Reputation and charter relics.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql, playFight } from './helpers.mjs';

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

// Until 0326 the Court heard only of packmates and helpers: the monster a hero fought was never counted.
const taskRow = async (p, id) => (await sql(`select status, progress, need from public.character_court where character_id = $1 and task_id = $2`, [p.heroId, id]))[0];
const giveTask = (p, id) => sql(`insert into public.character_court (character_id, task_id, pkey, side, status, progress, need)
    select c.id, t.id, public.court_key(t.period), c.side, 'active', 0, t.need from public.characters c, public.court_tasks t where c.id = $1 and t.id = $2`, [p.heroId, id]);
/** A strong hero of the side at one of its own places. */
async function hunter(name, side, zone, level = 8) {
  const p = await Player.create(name);
  await sql(`update public.characters set class = 'warden', level = $2, side = $3, str = 60, agi = 30, intellect = 25, vit = 60 where id = $1`, [p.heroId, level, side]);
  await sql(`update public.characters set hp = (select max_hp from public.char_stats($1)), hp_updated_at = now() where id = $1`, [p.heroId]);
  await p.moveTo(zone);
  return p;
}

test('the monster a hero fights counts for the Court: by hand, once per win, and not when the fight is lost', async () => {
  const p = await hunter('Roadwarden', 'varnholt', 'hh_emberdeep');
  for (const t of ['d_roads', 'h_purge', 'w_campaign', 'h_ruler']) await giveTask(p, t);
  await p.call('start_fight', { p_monster: 'slag_beetle' });
  const { battle } = await playFight(p);
  assert.equal(battle.status, 'won');
  for (const t of ['d_roads', 'h_purge', 'w_campaign']) assert.equal((await taskRow(p, t)).progress, 1, t);
  assert.equal((await taskRow(p, 'h_ruler')).progress, 0, 'an ordinary monster is no ruler');
  await p.call('start_fight', { p_monster: 'slag_beetle' });
  await sql(`update public.battles set hero_hp = 1, monster_atk = monster_atk * 1000, distance = 0 where character_id = $1 and status = 'active'`, [p.heroId]);
  assert.equal((await playFight(p, 'skip')).battle.status, 'lost');
  assert.equal((await taskRow(p, 'd_roads')).progress, 1, 'a lost fight is no win');
});

test('the ruler of a land and the guardians of a dungeon count when the hero beats them', async () => {
  const p = await hunter('Gatekeeper', 'varnholt', 'hh_emberdeep', 30);
  for (const t of ['h_ruler', 'h_guardians', 'w_depths']) await giveTask(p, t);
  const beat = async (m) => {
    const [z] = await sql(`select zone_id from public.monsters where id = $1`, [m]);
    await p.moveTo(z.zone_id);
    await sql(`select public.battle_new($1, $2, 'manual', now(), false)`, [p.heroId, m]);
    await sql(`update public.battles set monster_hp = 1, distance = 0, m_state = '{}' where character_id = $1 and status = 'active'`, [p.heroId]);
    assert.equal((await playFight(p)).battle.status, 'won', m);
  };
  const [ruler] = await sql(`select m.id from public.monsters m join public.zones z on z.id = m.zone_id join public.regions r on r.id = z.region
      where m.kind = 'boss' and z.dungeon is null and r.side = 'varnholt' and m.level between 24 and 32 order by m.level limit 1`);
  await beat(ruler.id);
  assert.equal((await taskRow(p, 'h_ruler')).status, 'ready');
  assert.equal((await taskRow(p, 'h_guardians')).progress, 0);
  const deep = await sql(`select m.id from public.monsters m join public.zones z on z.id = m.zone_id where z.dungeon = 'cinder_stair' and m.kind = 'boss' order by z.floor`);
  await beat(deep[0].id);
  assert.equal((await taskRow(p, 'h_guardians')).progress, 1);
  assert.equal((await taskRow(p, 'w_depths')).status, 'active', 'the first floor is not the bottom');
  await beat(deep.at(-1).id);
  assert.equal((await taskRow(p, 'h_guardians')).status, 'ready');
  assert.equal((await taskRow(p, 'w_depths')).status, 'ready');
});

test('worked-out Auto-Battle tells the Court of every win', async () => {
  const p = await hunter('Nightwarden', 'varnholt', 'hh_emberdeep');
  await sql(`update public.court_tasks set need = 100000 where id = 'w_campaign'`);
  await giveTask(p, 'w_campaign');
  await sql(`insert into public.monster_records (character_id, monster_id, kills) values ($1, 'slag_beetle', 100)`, [p.heroId]);
  await p.call('start_auto', { p_monster: 'slag_beetle' });
  await sql(`update public.characters set action_ends_at = action_ends_at - interval '90 minutes' where id = $1`, [p.heroId]);
  let calls = 0, r;
  do { r = await p.call('sync'); calls++; } while (r?.catching_up && calls < 40);
  const [s] = await sql(`select won, est from public.auto_sessions where character_id = $1 order by id desc limit 1`, [p.heroId]);
  assert.ok(s.est > 50, `${s.est} fights worked out`);
  // What fell at home and is not more than 5 levels below the hero, helpers and ambushers among it.
  const [{ n }] = await sql(`select sum(mr.kills)::int - 100 n from public.monster_records mr join public.monsters m on m.id = mr.monster_id join public.zones z on z.id = m.zone_id
      join public.regions g on g.id = z.region join public.characters c on c.id = mr.character_id where c.id = $1 and g.side = c.side and m.level >= c.level - 5`, [p.heroId]);
  const got = (await taskRow(p, 'w_campaign')).progress;
  assert.ok(got >= s.won * 0.9, `${got} counted of ${s.won} wins`);
  assert.equal(got, n);
});

test('every hero of a party gets the win at the Court', async () => {
  const a = await hunter('Bandlead', 'varnholt', 'hh_emberdeep'), b = await hunter('Bandmate', 'varnholt', 'hh_emberdeep');
  for (const p of [a, b]) await giveTask(p, 'd_roads');
  const [{ id }] = await sql(`insert into public.parties (leader_id) values ($1) returning id`, [a.heroId]);
  await sql(`insert into public.party_members (party_id, character_id) values ($1, $2), ($1, $3)`, [id, a.heroId, b.heroId]);
  await a.call('party_start_fight', { p_monster: 'slag_beetle' });
  const [g] = await sql(`select group_id id from public.battles where character_id = $1 and status = 'active'`, [a.heroId]);
  await sql(`update public.party_fights set monster_hp = 1, m_state = '{}', turn_ends_at = now() + interval '20 seconds' where id = $1`, [g.id]);
  await sql(`update public.battles set monster_hp = 1, m_state = '{}', distance = 0, turn_at = now() - interval '10 seconds' where group_id = $1`, [g.id]);
  for (let i = 0; i < 6 && (await sql(`select status from public.party_fights where id = $1`, [g.id]))[0].status === 'active'; i++)
    await (i % 2 ? b : a).call('fight_action', { p_action: 'attack' }).catch(() => {});
  assert.equal((await sql(`select status from public.party_fights where id = $1`, [g.id]))[0].status, 'won');
  for (const p of [a, b]) assert.equal((await taskRow(p, 'd_roads')).progress, 1);
});

test('a heap taken apart in one press counts every piece, an empty one counts nothing', async () => {
  const p = await Player.create('Scrapper');
  await sql(`update public.characters set level = 10, side = 'varnholt' where id = $1`, [p.heroId]);
  await giveTask(p, 'd_scrap');
  const [tpl] = await sql(`select id from public.item_templates where slot = 'weapon' and wtype is not null order by min_level, id limit 1`);
  const piece = async () => (await sql(`insert into public.inventory (character_id, item_id) values ($1, $2) returning id`, [p.heroId, tpl.id]))[0].id;
  await p.call('dismantle_items', { p_ids: [] });
  assert.equal((await taskRow(p, 'd_scrap')).progress, 0);
  await p.call('dismantle_items', { p_ids: [await piece(), await piece(), await piece()] });
  assert.equal((await taskRow(p, 'd_scrap')).progress, 3);
  await p.call('dismantle_items', { p_ids: [await piece()] });
  assert.equal((await taskRow(p, 'd_scrap')).progress, 4, 'one piece counts once');
  await p.call('dismantle_items', { p_ids: [await piece(), await piece()] });
  assert.deepEqual(await taskRow(p, 'd_scrap'), { status: 'ready', progress: 5, need: 5 });
});

test('the Court offers only what the hero can do: a dungeon from the first one of the own crown on, monsters near the hero\'s level at every level', async () => {
  const p = await Player.create('Ladder');
  await sql(`create or replace function public.court_offer_count(p_period text) returns int language sql immutable as $$ select 99 $$`);   // the whole list instead of today's pick (rolled back)
  const offers = async (side, level) => {
    await sql(`update public.characters set side = $2, level = $3 where id = $1`, [p.heroId, side, level]);
    return (await sql(`select act from public.court_offers($1)`, [p.heroId])).map((r) => r.act);
  };
  const first = Object.fromEntries((await sql(`select r.side, min(d.min_level) l from public.dungeons d join public.regions r on r.id = d.region where r.side is not null group by 1`)).map((r) => [r.side, r.l]));
  assert.equal(Object.keys(first).length, 7);
  for (const [side, l] of Object.entries(first)) {
    const before = await offers(side, Math.max(1, l - 1)), from = await offers(side, Math.max(8, l));
    assert.ok(!before.some((a) => ['guardian', 'dungeon_bottom'].includes(a)), `${side} level ${l - 1}`);
    assert.equal(from.filter((a) => ['guardian', 'dungeon_bottom'].includes(a)).length, 3, `${side} level ${l}`);
    assert.ok(before.length >= 9, `${side}: ${before.length} tasks left`);
  }
  // "Clear the king's roads" and its sisters are offered at every level, so something must live at home (or, from 41 on, in the lands without a crown).
  const bare = await sql(`select s.id, l from public.sides s cross join generate_series(6, 70) l
     where s.kind in ('kingdom', 'neutral') and not exists (select 1 from public.monsters m join public.zones z on z.id = m.zone_id join public.regions r on r.id = z.region
       where m.kind in ('normal', 'aggressive') and r.open and z.dungeon is null and m.level between l - 5 and l + 3
         and (r.side = s.id or (r.side is null and l >= public.ct('court_free_from') and not public.on_isle(r.id)))) order by 1, 2`);
  assert.deepEqual(bare, []);
});

test('from level 41 on the lands without a crown count like the own ones, before that they do not', async () => {
  const p = await hunter('Farwarden', 'valdremar', 'hh_crownwatch', 60);
  const [far] = await sql(`select m.id from public.monsters m join public.zones z on z.id = m.zone_id join public.regions r on r.id = z.region
      where r.continent = 'cradle' and r.side is null and m.kind = 'normal' and m.level between 58 and 61 order by m.id limit 1`);
  const [free] = await sql(`select m.id from public.monsters m join public.zones z on z.id = m.zone_id join public.regions r on r.id = z.region
      where r.continent is null and r.side is null and not public.on_isle(r.id) and m.kind = 'normal' and m.level between 36 and 38 order by m.id limit 1`);
  await giveTask(p, 'h_purge');
  await sql(`select public.court_kills($1, jsonb_build_object($2::text, 15))`, [p.heroId, far.id]);
  assert.equal((await taskRow(p, 'h_purge')).progress, 15);
  await sql(`select public.court_kills($1, jsonb_build_object($2::text, 15))`, [p.heroId, free.id]);
  assert.equal((await taskRow(p, 'h_purge')).progress, 15, 'more than 5 levels below');
  await sql(`update public.characters set level = 40 where id = $1`, [p.heroId]);
  await sql(`select public.court_kills($1, jsonb_build_object($2::text, 15))`, [p.heroId, free.id]);
  assert.equal((await taskRow(p, 'h_purge')).progress, 15, 'at 40 the own lands still have enough');
  await sql(`update public.characters set level = 41 where id = $1`, [p.heroId]);
  await sql(`select public.court_kills($1, jsonb_build_object($2::text, 15))`, [p.heroId, free.id]);
  assert.equal((await taskRow(p, 'h_purge')).progress, 30);
});

test('a task taken today stays on the list when the hero outgrows the draw of the day, and takes the place of another', async () => {
  const p = await courtier('Riser', 'varnholt', 4);
  const s0 = await p.call('court_state');
  const hard = s0.tasks.filter((t) => t.period === 'hard');
  assert.deepEqual(hard.map((t) => t.id), ['h_purge'], 'at level 4 there is one hard task only');
  await p.call('court_take', { p_task: 'h_purge' });
  for (const level of [5, 15, 16, 45]) {
    await sql(`update public.characters set level = $2 where id = $1`, [p.heroId, level]);
    const s = await p.call('court_state');
    assert.deepEqual(s.tasks.filter((t) => t.period === 'hard').map((t) => [t.id, t.status]), [['h_purge', 'active']], `level ${level}`);
  }
});

test('nine halls of the envoys: every city with an embassy settles tasks, for whoever is sworn to a side', async () => {
  const halls = await sql(`select s.id, s.city, s.x, s.y, z.name from public.city_spots s join public.zones z on z.id = s.city where s.kind = 'court' and s.npc = 'envoys' order by s.city`);
  assert.deepEqual(halls.map((h) => h.city), ['bannerhaven', 'bellquay', 'cindermouth', 'dustwater', 'kaldhavn', 'last_wharf', 'lionhaven', 'mosshithe', 'varrow_landing']);
  const [{ n }] = await sql(`select count(*)::int n from public.city_spots e where e.kind = 'embassy' and not exists (select 1 from public.city_spots c where c.city = e.city and c.kind = 'court')`);
  assert.equal(n, 0);
  for (const h of halls) assert.equal((await sql(`select count(*)::int n from public.city_spots where city = $1 and area = 'town' and id <> $2 and abs(x - $3) < 3 and abs(y - $4) < 3`, [h.city, h.id, h.x, h.y]))[0].n, 0, `${h.name}: nothing else stands there`);

  const p = await courtier('Farserver', 'kaldmark', 60);
  const goTo = async (spot) => {
    await sql(`update public.characters set location = (select city from public.city_spots where id = $2), action = null where id = $1`, [p.heroId, spot]);
    await sql(`update public.characters set city_spot = $2 where id = $1`, [p.heroId, spot]);
  };
  await goTo('last_wharf_envoys');
  const st = await p.call('court_state');
  assert.equal(st.here, true);
  assert.equal(st.city, 'skarnhold', 'the own Court stays in the capital');
  const t = st.tasks.find((x) => x.period === 'daily');
  await p.call('court_take', { p_task: t.id });
  await sql(`update public.character_court set progress = need, status = 'ready' where character_id = $1`, [p.heroId]);
  // Settled in another hall of theirs.
  await goTo('bellquay_envoys');
  const gold = Number((await p.hero()).gold);
  const after = await p.call('court_claim', { p_task: t.id });
  assert.equal(after.tasks.find((x) => x.id === t.id).status, 'claimed');
  assert.ok(Number((await p.hero()).gold) > gold);
  assert.equal(after.rep, 10, 'the reputation goes to the own side');
  // A walk that has just ended counts as arrived.
  await goTo('last_wharf_gate');
  await sql(`update public.characters set action = 'walk', walk_to = 'last_wharf_envoys', action_ends_at = now() - interval '1 second' where id = $1`, [p.heroId]);
  await p.call('court_take', { p_task: st.tasks.find((x) => x.period === 'weekly').id });
  // The seal for a charter stays at home, the Court of another crown stays closed, and who is sworn to nobody finds no envoy.
  await assert.rejects(p.call('charter_unlock', { p_prof: 'mining' }), (e) => JSON.parse(e.details).k === 'e_charter_at_home');
  await goTo((await sql(`select id from public.city_spots where kind = 'court' and npc = 'sunreach'`))[0].id);
  await assert.rejects(p.call('court_take', { p_task: 'd_stores' }), /serves another side/);
  await goTo('last_wharf_envoys');
  await sql(`update public.characters set side = null where id = $1`, [p.heroId]);
  await assert.rejects(p.call('court_take', { p_task: 'd_stores' }), /sworn to a side/);
});
