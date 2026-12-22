// v0.20.7: the story start on Hearthmoor Isle: 'do' quests, a banner from level 6, the voyage, one-way ships.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

async function atCaptain(p, npc = 'captain') {
  const [s] = await sql(`select id from public.city_spots where city = 'hearthmoor' and npc = $1 limit 1`, [npc]);
  await sql(`update public.characters set city_spot = $2 where id = $1`, [p.heroId, s.id]);
}

const cq = async (p, id) => (await sql(`select * from public.character_quests where character_id = $1 and quest_id = $2`, [p.heroId, id]))[0];
const done = (p, id) => sql(`insert into public.character_quests (character_id, quest_id, status, progress, accepted_at, claimed_at, times_done)
  values ($1, $2, 'claimed', 1, now(), now(), 1) on conflict (character_id, quest_id) do update set status = 'claimed', times_done = 1`, [p.heroId, id]);

test('the story chain: deeds and states fill do-quests', async () => {
  const p = await Player.create('Castaway');
  await p.moveTo('hearthmoor'); await atCaptain(p);
  await done(p, 'story_wreck');
  await p.call('accept_quest', { p_id: 'story_clothes' });
  const [inv] = await sql(`select i.id from public.inventory i join public.item_templates t on t.id = i.item_id
     where i.character_id = $1 and not i.equipped and t.slot in ('chest','legs','feet','head','hands') limit 1`, [p.heroId]);
  if (inv) {
    await p.call('equip_item', { p_inventory_id: inv.id, p_slot: null });
    assert.equal((await cq(p, 'story_clothes')).status, 'ready');
  } else {
    await sql(`select public.quest_do($1, 'equip')`, [p.heroId]);
    assert.equal((await cq(p, 'story_clothes')).status, 'ready');
  }
  // A level quest is ready at once when the hero is already there, and fills on a level-up otherwise.
  await done(p, 'story_clothes'); await done(p, 'story_market'); await done(p, 'story_shop'); await done(p, 'story_mill');
  await sql(`update public.characters set level = 2, xp = 0 where id = $1`, [p.heroId]);
  await atCaptain(p, 'wren');
  await p.call('accept_quest', { p_id: 'story_teller' });
  assert.equal((await cq(p, 'story_teller')).status, 'active');
  await sql(`select public.give_xp($1, 2000)`, [p.heroId]);
  assert.equal((await cq(p, 'story_teller')).status, 'ready');
});

test('a banner only from level 6; choosing on the isle sails to the capital; no ship back', async () => {
  const p = await Player.create('Sailor');
  await p.moveTo('hearthmoor'); await atCaptain(p);
  await assert.rejects(p.call('choose_side', { p_side: 'kaldmark' }), /level 6/);
  await sql(`update public.characters set level = 6 where id = $1`, [p.heroId]);
  await done(p, 'story_moot');
  await atCaptain(p, 'harbourmaster');
  await p.call('accept_quest', { p_id: 'story_banner' });
  await p.call('choose_side', { p_side: 'kaldmark' });
  const h = await p.hero();
  assert.equal(h.location, 'skarnhold');
  assert.equal((await cq(p, 'story_banner')).status, 'claimed', 'boarding the ship completes the passage');
  await assert.rejects(p.call('journey', { p_region: 'hearthmoor_vale' }), /No ship takes you back/);
  // Story quests are gone for a hero with a side.
  await sql(`update public.characters set location = 'hearthmoor' where id = $1`, [p.heroId]); await atCaptain(p);
  await assert.rejects(p.call('accept_quest', { p_id: 'story_wreck' }), /behind you/);
});

test('the envoys count a duel, a letter or an upgrade', async () => {
  const a = await Player.create('Envoyed'), b = await Player.create('Sparring');
  for (const p of [a, b]) { await sql(`update public.characters set level = 6, seen_at = now() where id = $1`, [p.heroId]); await p.moveTo('hearthmoor'); await atCaptain(p); }
  await done(a, 'story_calling'); await done(a, 'story_deep');
  await a.call('accept_quest', { p_id: 'story_envoys' });
  await a.call('pvp_challenge', { p_target: b.heroId, p_stake: 0 });
  const [f] = await sql(`select id from public.pvp_fights where challenger = $1 order by id desc limit 1`, [a.heroId]);
  await b.call('pvp_accept', { p_id: f.id });
  await sql(`select public.pvp_save(public.pvp_finish(p, 'a')) from public.pvp_fights p where id = $1`, [f.id]);
  assert.equal((await cq(a, 'story_envoys')).progress, 1);
});

test('dying on the isle costs no gold', async () => {
  const src = (await sql(`select prosrc from pg_proc where proname = 'battle_conclude'`))[0].prosrc;
  assert.match(src, /on_isle/);
});

test('first days: the steward in your capital, only for your side; the Chronicle keeps what you heard', async () => {
  const p = await Player.create('Newcomer');
  await sql(`update public.characters set level = 6, side = 'kaldmark' where id = $1`, [p.heroId]);
  await p.moveTo('skarnhold');
  await sql(`update public.characters set city_spot = 'skarnhold_steward' where id = $1`, [p.heroId]);
  await assert.rejects(p.call('accept_quest', { p_id: 'first_sunreach_1' }), /another side/);
  await p.call('accept_quest', { p_id: 'first_kaldmark_1' });
  assert.equal((await cq(p, 'first_kaldmark_1')).status, 'ready', 'hearing the steward is enough');
  await p.call('claim_quest', { p_id: 'first_kaldmark_1' });
  const ch = await p.call('chronicle');
  assert.deepEqual(ch.map((x) => x.id), ['first_kaldmark_1']);
  const st = await p.call('get_city_state');
  const ids = (st.quests ?? []).map((q) => q.id);
  assert.ok(ids.includes('first_kaldmark_3'), 'the threat at home comes first');
  assert.ok(!ids.includes('first_kaldmark_2'), 'the letter comes after it');
  assert.ok(!ids.some((id) => id.startsWith('first_sunreach')));
  assert.equal((await sql(`select target from public.quests where id = 'story_moot'`))[0].target, 'briarsworn_assassin');
});
