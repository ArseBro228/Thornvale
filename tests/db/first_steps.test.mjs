// v0.40.9: the first evening (migration 0316): the isle's roads, the steward's quests from the quest log, bounties at the gate,
// the news of a night in the dark, and Auto-Battle in the story.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const secs = async (p) => Number((await sql(`select extract(epoch from action_ends_at - action_started_at) s from public.characters where id = $1`, [p.heroId]))[0].s);
const stop = (p) => sql(`update public.characters set action = null, action_zone = null, action_ends_at = null, walk_route = '{}', route = '{}' where id = $1`, [p.heroId]);
const quest = async (p, id) => (await sql('select status, progress from public.character_quests where character_id = $1 and quest_id = $2', [p.heroId, id]))[0];
const give = (p, id, status = 'ready') => sql(`insert into public.character_quests (character_id, quest_id, status, progress, accepted_at, times_done)
  select $1, id, $3, case when $3 = 'active' then 0 else need end, now(), case when $3 = 'claimed' then 1 else 0 end from public.quests where id = $2`, [p.heroId, id, status]);
const settle = async (p, side, level) => sql(`update public.characters set level = $3, side = $2 where id = $1`, [p.heroId, side, level]);

test('a newcomer walks the isle in half the time, on paths and on roads; a hero with a side does not', async () => {
  const p = await Player.create('IsleWalker');
  const [path] = await sql(`select b, seconds from public.zone_paths where a = 'hearthmoor' order by seconds desc limit 1`);
  for (const go of [() => p.call('travel', { p_zone: path.b }), () => p.call('plan_walk', { p_zones: [path.b] })]) {
    await go();
    assert.ok(Math.abs((await secs(p)) - path.seconds / 2) <= 0.5);   // a planned walk counts whole seconds
    await stop(p);
  }
  await p.call('plan_route', { p_regions: ['millbrook'] });
  assert.equal(await secs(p), 75);
  await stop(p);
  await settle(p, 'sunreach', 6);
  await p.call('travel', { p_zone: path.b });
  assert.equal(await secs(p), path.seconds);
});

test("a steward's quest in another land is paid where the hero stands, once, and not in the middle of a fight", async () => {
  const p = await Player.create('FarSettler');
  await settle(p, 'sunreach', 10);
  await give(p, 'first_sunreach_4', 'active');
  await p.moveTo((await sql(`select entry from public.regions where id = 'kl_brightdune'`))[0].entry);
  const seen = (await p.call('get_city_state')).quests.find((q) => q.id === 'first_sunreach_4');
  assert.equal(seen.afar, true);
  await assert.rejects(p.call('claim_quest', { p_id: 'first_sunreach_4' }), /not finished yet/);
  await sql(`update public.character_quests set status = 'ready', progress = 5 where character_id = $1`, [p.heroId]);
  await sql(`update public.characters set action = 'fight' where id = $1`, [p.heroId]);
  await assert.rejects(p.call('claim_quest', { p_id: 'first_sunreach_4' }), /in a fight/);
  await stop(p);
  const [a] = await sql('select gold, xp from public.characters where id = $1', [p.heroId]);
  await p.call('claim_quest', { p_id: 'first_sunreach_4' });
  const [b] = await sql('select gold, xp from public.characters where id = $1', [p.heroId]);
  assert.equal(b.gold - a.gold, 417);
  assert.equal((await quest(p, 'first_sunreach_4')).status, 'claimed');
  await assert.rejects(p.call('claim_quest', { p_id: 'first_sunreach_4' }), /not finished yet/);
});

test('work at home is still handed in to the steward, and so is every quest that is no steward\'s', async () => {
  const p = await Player.create('HomeSettler');
  await settle(p, 'sunreach', 10);
  await give(p, 'first_sunreach_3');
  await give(p, 'gate_aurelis_1');
  await p.moveTo('hh_aurelis');
  const qs = (await p.call('get_city_state')).quests;
  for (const id of ['first_sunreach_3', 'gate_aurelis_1']) {
    assert.equal(qs.find((q) => q.id === id).afar, false, id);
    await assert.rejects(p.call('claim_quest', { p_id: id }));
  }
  const near = await sql(`select id from public.quests q where public.quest_afar(q) and (q.id like 'first\\_ashcross%' or q.kind = 'do' or q.npc <> 'steward') and q.npc <> 'surveyor' and q.id not like 'rivers\\_%'`);   // hers are all handed in from afar: unfinished.test.mjs; v0390: so are the two about the rivers
  assert.deepEqual(near, []);
});

test('every capital has two bounties for the field at its gate, paid like the others of their level', async () => {
  const rows = await sql(`select g.*, o.reward_gold og, o.reward_xp ox from public.quests g
      join lateral (select * from public.quests x where x.id like 'land\\_%' and x.min_level = g.min_level limit 1) o on true
     where g.id like 'gate\\_%' order by g.id`);
  assert.equal(rows.length, 14);
  for (const q of rows) {
    assert.deepEqual([q.reward_gold, q.reward_xp, q.need, q.repeatable], [q.og, q.ox, 15, true], q.id);
    const [{ lv }] = await sql(`select min(m.level) lv from public.monsters m where ($1 = 'zone' and m.zone_id = $2) or ($1 = 'kill' and m.id = $2)`, [q.kind, q.target]);
    assert.equal(lv, q.min_level, q.id);
  }
});

test('the bounties at the gate hang on the board of a level 6 hero, and wins at the place count', async () => {
  for (const [side, city, mob] of [['sunreach', 'aurelis', 'well_jackal'], ['ashcross', 'ashcross', 'field_crow'], ['kaldmark', 'skarnhold', 'fold_wolf']]) {
    const p = await Player.create(`Gate_${side}`);
    await settle(p, side, 6);
    await p.moveTo(city);
    await sql(`update public.characters set city_spot = (select id from public.city_spots where city = $2 and npc = 'board' limit 1) where id = $1`, [p.heroId, city]);
    const board = (await p.call('get_city_state')).quests.filter((q) => q.id.startsWith('gate_'));
    assert.deepEqual(board.map((q) => q.id).sort(), [`gate_${city}_1`, `gate_${city}_2`]);
    await p.call('accept_quest', { p_id: `gate_${city}_1` });
    await assert.rejects(p.call('accept_quest', { p_id: `gate_${city}_2` }), /level 8/);
    await sql(`select public.kill_credit($1, $2)`, [p.heroId, JSON.stringify({ [mob]: 15 })]);
    assert.equal((await quest(p, `gate_${city}_1`)).status, 'ready');
    await p.call('claim_quest', { p_id: `gate_${city}_1` });
    assert.equal((await quest(p, `gate_${city}_1`)).status, 'claimed');
  }
});

test('whoever was carried home in the dark while away reads it in the news; other defeats stay in the journal', async () => {
  const p = await Player.create('NightSleeper');
  await sql(`insert into public.hero_visits (character_id, last_at, away_from, back_at) values ($1, now(), now() - interval '10 hours', now())
    on conflict (character_id) do update set last_at = excluded.last_at, away_from = excluded.away_from, back_at = excluded.back_at`, [p.heroId]);
  await sql(`select public.write_log($1, 'loss', 'The Water Thief beat you.'), public.write_log($1, 'loss', 'While you were away the dark beyond the hearth-light took the last of your strength. Lamp-wardens found you and carried you to the hearth of Aurelis.')`, [p.heroId]);
  const { news } = await p.call('while_away');
  const lost = news.filter((n) => n.kind === 'loss');
  assert.equal(lost.length, 1);
  assert.match(lost[0].body, /^While you were away the dark/);
});

test('the texts say what is true', async () => {
  assert.deepEqual(await sql(`select id from public.quests where intro ~ 'read, craft|eight trainers|of (Free City|Sunreach Dominion|Sylvarran Covenant) needs'`), []);
  const [{ n }] = await sql(`select count(*)::int n from public.quests q where id like 'first\\_%\\_4' and intro like '%hand it in from your quest log%' and public.quest_afar(q)`);
  assert.equal(n, 6);
});

test('Auto-Battle comes after Millbrook, where the five wins are won', async () => {
  const p = await Player.create('Swinger');
  await give(p, 'story_shop', 'claimed');
  await sql(`update public.characters set level = 3, city_spot = 'hm_board' where id = $1`, [p.heroId]);
  await assert.rejects(p.call('accept_quest', { p_id: 'story_auto' }), /earlier quest/);
  await give(p, 'story_mill', 'claimed');
  await p.call('accept_quest', { p_id: 'story_auto' });
  assert.equal((await quest(p, 'story_auto')).status, 'active');
});
