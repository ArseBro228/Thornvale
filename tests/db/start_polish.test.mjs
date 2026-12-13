// v0.21.5: leaving Hearthmoor Isle only by the Harbourmaster's ship, border writs, story keepsakes.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const at = (p, spot) => sql(`update public.characters set city_spot = $2 where id = $1`, [p.heroId, spot]);
const done = (p, id) => sql(`insert into public.character_quests (character_id, quest_id, status, progress, accepted_at, claimed_at, times_done)
  values ($1, $2, 'claimed', 1, now(), now(), 1) on conflict (character_id, quest_id) do update set status = 'claimed', times_done = 1`, [p.heroId, id]);
const cq = async (p, id) => (await sql(`select * from public.character_quests where character_id = $1 and quest_id = $2`, [p.heroId, id]))[0];

test('a new hero wakes on the isle, and the wreck gives something to wear', async () => {
  const p = await Player.create('Washed');
  const h = await p.hero();
  assert.equal(h.location, 'hearthmoor');
  const [q] = await sql(`select reward_item, reward_relic from public.quests where id = 'story_wreck'`);
  assert.equal(q.reward_item, 'shop_light_chest_1');
  assert.equal(q.reward_relic, 'relic_locket');
  const [log] = await sql(`select body as text from public.adventure_log where character_id = $1 order by id limit 1`, [p.heroId]);
  assert.match(log.text, /shore of Hearthmoor Isle/);
});

test('no road or sea lane leaves the isle; a planned route is refused whole', async () => {
  const p = await Player.create('Stowaway');
  await sql(`update public.characters set level = 6, gold = 100000 where id = $1`, [p.heroId]);
  await p.moveTo('hearthmoor');
  await assert.rejects(p.call('journey', { p_region: 'skarnhold_land' }), /Harbourmaster/);
  await assert.rejects(p.call('plan_route', { p_regions: ['ashcross_land'] }), /Harbourmaster/);
  // Roads inside the isle still work.
  await p.call('journey', { p_region: 'millbrook' });
});

test('the banner is chosen only at the harbour, after the Moot, and the ship sails at once', async () => {
  const p = await Player.create('Passenger');
  await sql(`update public.characters set level = 6 where id = $1`, [p.heroId]);
  await p.moveTo('hearthmoor');
  await at(p, 'hm_watch');
  await assert.rejects(p.call('choose_side', { p_side: 'sunreach' }), /harbour/);
  await at(p, 'hm_harbour');
  await assert.rejects(p.call('choose_side', { p_side: 'sunreach' }), /Hearth Moot/);
  await done(p, 'story_moot');
  await p.call('accept_quest', { p_id: 'story_banner' });
  await p.call('choose_side', { p_side: 'sunreach' });
  const h = await p.hero();
  assert.equal(h.side, 'sunreach');
  assert.equal(h.location, 'aurelis');
  assert.equal((await cq(p, 'story_banner')).status, 'claimed');
  const st = await p.call('get_my_state');
  assert.ok(st.relics.some((r) => r.id === 'relic_seal' && !r.used_at));
});

test('veterans from level 10 may board without the story; heroes off the isle choose anywhere', async () => {
  const v = await Player.create('Oldhand');
  await sql(`update public.characters set level = 10 where id = $1`, [v.heroId]);
  await v.moveTo('hearthmoor'); await at(v, 'hm_harbour');
  await v.call('choose_side', { p_side: 'ashcross' });
  assert.equal((await v.hero()).location, 'ashcross');
  const m = await Player.create('Mainlander');
  await sql(`update public.characters set level = 7 where id = $1`, [m.heroId]);
  await m.moveTo('ashcross');
  await m.call('choose_side', { p_side: 'varnholt' });
  assert.equal((await m.hero()).location, 'ashcross');
});

test('keepsakes: given once on hand-in, used once, cannot be traded or sold', async () => {
  const p = await Player.create('Keeper');
  await p.moveTo('hearthmoor'); await at(p, 'hm_watch');
  await p.call('accept_quest', { p_id: 'story_wreck' });
  await sql(`update public.character_quests set status = 'ready', progress = need from public.quests q
              where q.id = quest_id and character_id = $1 and quest_id = 'story_wreck'`, [p.heroId]);
  await p.call('claim_quest', { p_id: 'story_wreck' });
  let st = await p.call('get_my_state');
  const loc = st.relics.find((r) => r.id === 'relic_locket');
  assert.ok(loc && !loc.used_at);
  const before = (await p.hero()).stat_points;
  const r = await p.call('use_relic', { p_relic: 'relic_locket' });
  assert.deepEqual(r, { kind: 'stat', amount: 2 });
  assert.equal((await p.hero()).stat_points, before + 2);
  await assert.rejects(p.call('use_relic', { p_relic: 'relic_locket' }), /already used/);
  await assert.rejects(p.call('use_relic', { p_relic: 'relic_codex' }), /do not have/);
  // Thornweb points from a keepsake add to the budget.
  await sql(`insert into public.character_relics (character_id, relic_id) values ($1, 'relic_codex')`, [p.heroId]);
  const pp = (await p.call('get_my_state')).perk_points;
  await p.call('use_relic', { p_relic: 'relic_codex' });
  assert.equal((await p.call('get_my_state')).perk_points, pp + 1);
  // Keepsakes are not inventory: players cannot read or write their table.
  await assert.rejects(p.call('relic_grant', { cid: p.heroId, p_relic: 'relic_heartwood' }), /permission denied/);
});

test('border writs: a foreign kingdom charges once per 24 hours, own lands and Ashcross are free', async () => {
  const p = await Player.create('Pilgrim');
  await sql(`update public.characters set level = 20, side = 'kaldmark', gold = 5000 where id = $1`, [p.heroId]);
  // Find a road from a land of one side into a land of a foreign kingdom.
  const [road] = await sql(`select rr.a, rr.b, rb.side from public.region_roads rr
      join public.regions ra on ra.id = rr.a join public.regions rb on rb.id = rr.b
      join public.sides s on s.id = rb.side and s.kind = 'kingdom'
     where ra.side = 'ashcross' and rb.side <> 'kaldmark' and rr.kind = 'road' and rb.open and rb.entry is not null
       and exists (select 1 from public.zones z where z.region = rr.a) limit 1`);
  assert.ok(road, 'a road from Ashcross into a kingdom');
  const [z] = await sql(`select id from public.zones where region = $1 order by city desc nulls last limit 1`, [road.a]);
  await p.moveTo(z.id);
  await sql(`update public.characters set gold = 100 where id = $1`, [p.heroId]);
  await assert.rejects(p.call('journey', { p_region: road.b }), /border writ: 2000 gold/);
  await sql(`update public.characters set gold = 5000 where id = $1`, [p.heroId]);
  await p.call('journey', { p_region: road.b });
  assert.equal((await p.hero()).gold, 3000);
  const st = await p.call('get_my_state');
  assert.ok(st.border_writs[road.side]);
  assert.equal(st.border_fee, 2000);
  // With the writ, coming back in is free.
  await sql(`update public.characters set action = null, action_ends_at = null, location = $2 where id = $1`, [p.heroId, z.id]);
  await p.call('journey', { p_region: road.b });
  assert.equal((await p.hero()).gold, 3000);
  assert.equal((await sql(`select public.border_fee(3) f`))[0].f, 600);
});
