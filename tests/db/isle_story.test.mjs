// v0.22.15: the longer isle story and the beginner errands: new goals, the chain order, Auto-Battle after 5 wins on the isle.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const cq = async (p, id) => (await sql(`select * from public.character_quests where character_id = $1 and quest_id = $2`, [p.heroId, id]))[0];
const done = (p, id) => sql(`insert into public.character_quests (character_id, quest_id, status, progress, accepted_at, claimed_at, times_done)
  values ($1, $2, 'claimed', 1, now(), now(), 1) on conflict (character_id, quest_id) do update set status = 'claimed', times_done = 1`, [p.heroId, id]);
const take = (p, id) => sql(`insert into public.character_quests (character_id, quest_id, status, progress, accepted_at)
  values ($1, $2, 'active', 0, now()) on conflict (character_id, quest_id) do update set status = 'active', progress = 0`, [p.heroId, id]);

test('the story chain runs through the new quests, one after another', async () => {
  const chain = ['story_wreck', 'story_clothes', 'story_people', 'story_calling', 'story_market', 'story_shop', 'story_mill', 'story_teller', 'story_seal',
    'story_gather', 'story_craft', 'story_deep', 'story_envoys', 'story_moot', 'story_banner'];
  const rows = await sql(`select id, requires, sort from public.quests where id = any($1)`, [chain]);
  const by = Object.fromEntries(rows.map((r) => [r.id, r]));
  chain.forEach((id, i) => {
    assert.ok(by[id], id);
    assert.equal(by[id].requires, i === 0 ? null : chain[i - 1], id);
    if (i) assert.ok(by[id].sort > by[chain[i - 1]].sort, id);
  });
  // Every errand and story quest is a beginner quest: it ends with the isle, and its goal exists.
  const [{ n }] = await sql(`select count(*)::int n from public.quests where id like 'story\\_%'`);
  assert.equal(n, 27);
  const kills = await sql(`select q.id from public.quests q where q.id like 'story\\_%' and q.kind = 'kill'
                             and not exists (select 1 from public.monsters m where m.id = q.target)`);
  assert.deepEqual(kills, []);
});

test('v0.34.2: a level 1 hero is offered the class right after the townsfolk, and the isle has short roads', async () => {
  const p = await Player.create('Newcomer');
  for (const id of ['story_wreck', 'story_clothes', 'story_people']) await done(p, id);
  await sql(`update public.characters set location = 'hearthmoor', city_spot = 'hm_watch' where id = $1`, [p.heroId]);
  await assert.rejects(p.call('accept_quest', { p_id: 'story_market' }), 'the market waits for the calling');
  await p.call('accept_quest', { p_id: 'story_calling' });
  assert.ok(await cq(p, 'story_calling'));
  const isle = ['hearthmoor_vale', 'millbrook', 'eastmarch', 'hollin_farm', 'quarry_road'];
  const roads = await sql(`select seconds from public.region_roads where kind = 'road' and a = any($1) and b = any($1)`, [isle]);
  assert.equal(roads.length, 7);
  assert.ok(roads.every((r) => r.seconds <= 180));
  // The big world keeps its long roads.
  const [{ n }] = await sql(`select min(seconds)::int n from public.region_roads where kind = 'road' and not (public.on_isle(a) and public.on_isle(b))`, []);
  assert.ok(n >= 600, `shortest road elsewhere ${n}`);   // v0.45.4: ten minutes around a capital
});

test('v0.34.2: a hero already past the townsfolk keeps going and is still offered the calling', async () => {
  const p = await Player.create('Midway');
  for (const id of ['story_wreck', 'story_clothes', 'story_people', 'story_market', 'story_shop', 'story_mill', 'story_teller', 'story_seal', 'story_gather', 'story_craft']) await done(p, id);
  await sql(`update public.characters set level = 4, location = 'hearthmoor', city_spot = 'hm_watch' where id = $1`, [p.heroId]);
  await p.call('accept_quest', { p_id: 'story_deep' });
  await p.call('accept_quest', { p_id: 'story_calling' });
  assert.equal((await cq(p, 'story_deep')).status, 'active');
});

test('v0.34.2: on the isle nothing far above the hero ambushes; elsewhere it still may', async () => {
  const p = await Player.create('Wanderer');
  await sql(`update public.characters set level = 4 where id = $1`, [p.heroId]);
  const hits = async (zone) => (await sql(`select count(x)::int n from (select public.ambush_pick_at($1, $2, 1.0, now()) x from generate_series(1, 1500)) q`, [p.heroId, zone]))[0].n;
  assert.equal(await hits('whisperwood'), 0, 'the lynx is level 6');
  await sql(`update public.characters set level = 5 where id = $1`, [p.heroId]);
  assert.ok(await hits('whisperwood') > 0, 'from level 5 it hunts');
  const [far] = await sql(`select m.zone_id, m.level from public.monsters m join public.zones z on z.id = m.zone_id
    where m.kind = 'aggressive' and not public.on_isle(z.region) and m.level between 8 and 20 limit 1`);
  assert.ok(await hits(far.zone_id) > 0);
});

test('v0.34.2: nor on the roads of the isle, where a level 1 or 2 hero walks in peace', async () => {
  const p = await Player.create('Roadwalker');
  await sql(`update public.characters set location = 'hearthmoor' where id = $1`, [p.heroId]);
  // Every ambusher a hero of this level meets on 150 walks from Hearthmoor to the Quarry Road.
  const met = async (level) => {
    await sql(`update public.characters set level = $2 where id = $1`, [p.heroId, level]);
    const seen = [];
    for (let i = 0; i < 150; i++) {
      await sql(`select public.journey_leg_untolled($1, 'quarry_road', now())`, [p.heroId]);
      const [r] = await sql(`select m.level from public.characters c left join public.monsters m on m.id = c.road_ambush_monster where c.id = $1`, [p.heroId]);
      if (r.level) seen.push(r.level);
    }
    return seen;
  };
  assert.deepEqual(await met(2), []);
  assert.ok((await met(4)).every((l) => l <= 5));
  assert.ok((await met(7)).length > 0, 'later there is somebody at the roadside again');
});

test('talking counts each person once, and only while a talk quest is open', async () => {
  const p = await Player.create('Listener');
  await p.call('story_talk', { p_npc: 'tobin' });            // nothing open: not remembered
  await take(p, 'story_people');
  await p.call('story_talk', { p_npc: 'tobin' });
  await p.call('story_talk', { p_npc: 'tobin' });
  await p.call('story_talk', { p_npc: 'Robert); drop table x;--' });
  assert.equal((await cq(p, 'story_people')).progress, 1);
  await p.call('story_talk', { p_npc: 'pell' });
  await p.call('story_talk', { p_npc: 'jory' });
  assert.equal((await cq(p, 'story_people')).status, 'ready');
});

test('v0.34.2: every finished try of gathering counts, one press at a time or ten', async () => {
  const p = await Player.create('Picker');
  await take(p, 'story_gather');
  await p.moveTo('g_herbs_hearthmoor_vale');
  const later = (secs) => sql(`update public.characters set action_started_at = action_started_at - make_interval(secs => $2),
    action_ends_at = action_ends_at - make_interval(secs => $2) where id = $1`, [p.heroId, secs]);
  await p.call('gather', { p_times: 1 });
  await sql('select public.gather_finish($1)', [p.heroId]);
  assert.equal((await cq(p, 'story_gather')).progress, 0, 'nothing is done yet');
  await later(60);
  await sql('select public.gather_finish($1)', [p.heroId]);
  assert.equal((await cq(p, 'story_gather')).progress, 1);
  await sql('select public.gather_finish($1)', [p.heroId]);
  assert.equal((await cq(p, 'story_gather')).progress, 1, 'looking again adds nothing');
  await p.call('gather', { p_times: 10 });
  await later(30);
  await sql('select public.gather_finish($1)', [p.heroId]);
  assert.equal((await cq(p, 'story_gather')).progress, 2, 'one try of the ten is done');
  await later(300);
  await sql('select public.gather_finish($1)', [p.heroId]);
  assert.equal((await cq(p, 'story_gather')).status, 'ready');
});

test('v0.34.2: an ordinary craft counts when the bench is done with it, aimed or not', async () => {
  const p = await Player.create('Maker');
  await take(p, 'story_craft');
  await sql(`update public.characters set city_spot = 'hm_herbs', gold = 500 where id = $1`, [p.heroId]);
  await sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, 'herb_1', 20)`, [p.heroId]);
  await p.call('craft', { p_recipe: 'r_bandage', p_times: 1 });
  assert.equal((await cq(p, 'story_craft')).status, 'active', 'not before it is made');
  const finish = async () => {
    await sql(`update public.characters set action_started_at = now() - interval '1 hour', action_ends_at = now() - interval '1 second' where id = $1`, [p.heroId]);
    await sql('select public.craft_finish($1)', [p.heroId]);
  };
  await finish();
  assert.equal((await cq(p, 'story_craft')).status, 'ready');
  await take(p, 'story_craft');
  await p.call('craft_start', { p_recipe: 'r_bandage', p_times: 1, p_aim: null });
  assert.equal((await cq(p, 'story_craft')).status, 'active');
  await finish();
  assert.equal((await cq(p, 'story_craft')).status, 'ready');
});

test('fishing on the Shore counts as gathering and as fishing; wild sites count as wild', async () => {
  const p = await Player.create('Angler');
  await take(p, 'story_fish'); await take(p, 'story_wild'); await take(p, 'story_gather');
  await p.moveTo('g_water_hearthmoor_vale');
  await sql(`select public.quest_do($1, 'gather')`, [p.heroId]);
  assert.equal((await cq(p, 'story_fish')).progress, 1);
  assert.equal((await cq(p, 'story_gather')).progress, 1);
  assert.equal((await cq(p, 'story_wild')).progress, 0, 'the Shore is a safe site');
  await p.moveTo('g_herbs_hollin_farm');
  await sql(`select public.quest_do($1, 'gather')`, [p.heroId]);
  assert.equal((await cq(p, 'story_wild')).progress, 1);
  assert.equal((await cq(p, 'story_fish')).progress, 1);
});

test('attributes, the skill tree, a bounty: the errands fill from the real actions', async () => {
  const p = await Player.create('Apprentice');
  await take(p, 'story_points'); await take(p, 'story_bounty');
  await sql(`update public.characters set stat_points = 5 where id = $1`, [p.heroId]);
  await p.call('allocate_stat', { p_stat: 'str', p_amount: 1 });
  assert.equal((await cq(p, 'story_points')).status, 'ready');
  // A board bounty handed in.
  const [b] = await sql(`select id from public.quests where npc = 'board' and reward_item is null order by min_level limit 1`);
  await sql(`insert into public.character_quests (character_id, quest_id, status, progress, accepted_at) values ($1, $2, 'ready', 1, now())`, [p.heroId, b.id]);
  await sql(`update public.characters set city_spot = 'hm_board' where id = $1`, [p.heroId]);
  await p.call('claim_quest', { p_id: b.id });
  assert.equal((await cq(p, 'story_bounty')).status, 'ready');
  // The wrappers are in place for the rest. (v0.31.9: cooking counts when the pots are done, in cook_core.)
  for (const fn of ['learn_perk', 'start_auto', 'party_auto_start', 'party_start_fight', 'join_fight', 'cook_core', 'dismantle_items', 'auction_list', 'auction_list_resource']) {
    const [{ src }] = await sql(`select prosrc src from pg_proc where proname = $1 and pronamespace = 'public'::regnamespace`, [fn]);
    assert.match(src, /quest_do/, fn);
  }
  // Every piece taken apart counts once, alone or with others.
  await sql(`update public.quests set need = 9 where id = 'story_salvage'`);
  await take(p, 'story_salvage');
  const pieces = (await sql(`insert into public.inventory (character_id, item_id) select $1, 'pale_cleaver' from generate_series(1, 3) returning id`, [p.heroId])).map((r) => r.id);
  await p.call('dismantle_items', { p_ids: [pieces[0]] });
  assert.equal((await cq(p, 'story_salvage')).progress, 1);
  await p.call('dismantle_items', { p_ids: pieces.slice(1) });
  assert.equal((await cq(p, 'story_salvage')).progress, 3);
});

test('Auto-Battle unlocks after 5 wins on the isle, 20 elsewhere and in dungeons', async () => {
  const [r] = await sql(`select public.auto_unlock_kills('gull_thornrat') a, public.auto_unlock_kills('thornrat') b,
    public.auto_unlock_kills('dg_gnawed_deep_1_1') c, public.auto_unlock_kills((select m.id from public.monsters m join public.zones z on z.id = m.zone_id
      where not public.on_isle(z.region) and m.kind = 'normal' limit 1)) d`);
  assert.deepEqual([r.a, r.b, r.c, r.d], [5, 5, 20, 20]);
  const p = await Player.create('Idler');
  await p.moveTo('gull_wreck');
  await take(p, 'story_auto');
  await sql(`insert into public.monster_records (character_id, monster_id, kills, fights) values ($1, 'gull_thornrat', 5, 5)`, [p.heroId]);
  await sql(`update public.characters set hp = 9999 where id = $1`, [p.heroId]);
  await p.call('start_auto', { p_monster: 'gull_thornrat' });
  assert.equal((await cq(p, 'story_auto')).status, 'ready');
});

test('the new keepsakes come with the seal and the deep', async () => {
  const rows = await sql(`select id, reward_relic from public.quests where id in ('story_seal', 'story_deep') order by id`);
  assert.deepEqual(rows.map((r) => r.reward_relic), ['relic_broodtoken', 'relic_waxseal']);
  const p = await Player.create('Keeper');
  await done(p, 'story_teller');
  await sql(`update public.characters set level = 3, city_spot = 'hm_chapel' where id = $1`, [p.heroId]);
  await p.call('accept_quest', { p_id: 'story_seal' });
  await sql(`update public.character_quests set status = 'ready', progress = 4 where character_id = $1 and quest_id = 'story_seal'`, [p.heroId]);
  await p.call('claim_quest', { p_id: 'story_seal' });
  const [{ n }] = await sql(`select count(*)::int n from public.character_relics where character_id = $1 and relic_id = 'relic_waxseal'`, [p.heroId]);
  assert.equal(n, 1);
});

test('quest givers out in the world: take the errand where they stand', async () => {
  const p = await Player.create('Beachcomber', { wreck: true });
  await p.call('accept_quest', { p_id: 'story_flotsam' });
  assert.equal((await cq(p, 'story_flotsam')).status, 'active');
  await p.moveTo('hearthmoor');
  await sql(`update public.characters set city_spot = 'hm_gate' where id = $1`, [p.heroId]);
  await assert.rejects(p.call('accept_quest', { p_id: 'story_fish' }), /Walk to Hearthmoor Isle Shore first/);
  await sql(`update public.characters set level = 2 where id = $1`, [p.heroId]);
  await assert.rejects(p.call('accept_quest', { p_id: 'story_salvage' }), /Walk to the Enhancement Center first/);
  await sql(`update public.characters set city_spot = 'hm_smithy' where id = $1`, [p.heroId]);
  await p.call('accept_quest', { p_id: 'story_salvage' });
  // Every errand giver stands somewhere real.
  const [{ n }] = await sql(`select count(*)::int n from public.quests q where q.id like 'story\\_%'
     and not exists (select 1 from public.quest_posts p where p.npc = q.npc)
     and not exists (select 1 from public.city_spots s where s.npc = q.npc and s.kind = 'quests')`);
  assert.equal(n, 0);
});
