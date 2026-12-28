// "Old bones, young legs" and "Learn a form", two quests of the isle that ask to spend a point. What is spent already counts.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const ID = 'story_points';
const quest = async (p) => (await sql('select status, progress from public.character_quests where character_id = $1 and quest_id = $2', [p.heroId, ID]))[0];
/** A hero of level 2 at the City gate, with the five points of that level. */
async function atGate(name) {
  const p = await Player.create(name);
  await sql(`update public.characters set level = 2, stat_points = 5, location = 'hearthmoor', city_spot = 'hm_gate' where id = $1`, [p.heroId]);
  return p;
}
const spend = (p, n) => p.call('allocate_stat', { p_stat: 'vit', p_amount: n });
const take = (p) => p.call('accept_quest', { p_id: ID });

test('whoever has spent their points before they take it is done with it', async () => {
  const p = await atGate('Quickhand');
  await spend(p, 5);
  await take(p);
  assert.deepEqual(await quest(p), { status: 'ready', progress: 1 });
  const { gold } = await p.hero();
  await p.call('claim_quest', { p_id: ID });
  assert.equal((await p.hero()).gold, gold + 17);
});

test('whoever has spent none yet is asked to spend one', async () => {
  const p = await atGate('Slowhand');
  await take(p);
  assert.deepEqual(await quest(p), { status: 'active', progress: 0 });
  await spend(p, 1);
  assert.equal((await quest(p)).status, 'ready');
});

test('a class counts by what it starts with: its attributes are no points that somebody spent', async () => {
  const classes = (await sql(`select distinct class from public.skills where scope = 'class' order by 1`)).map((r) => r.class);
  assert.ok(classes.length >= 16, `${classes.length} classes`);
  const p = await atGate('Prentice');
  await take(p);
  for (const c of classes) {
    await sql('select public.initiate_class($1, $2)', [p.heroId, c]);
    await sql('select public.quest_state_check($1)', [p.heroId]);
    assert.equal((await quest(p)).status, 'active', c);
  }
  await spend(p, 1);
  assert.equal((await quest(p)).status, 'ready');
});

test('a hero who waits with it already is done at the next thing they do', async () => {
  const p = await atGate('Waiting');
  await spend(p, 5);
  await sql(`insert into public.character_quests (character_id, quest_id, status, progress, accepted_at) values ($1, $2, 'active', 0, now())`, [p.heroId, ID]);
  await sql(`insert into public.character_quests (character_id, quest_id, status, progress, accepted_at) values ($1, 'story_teller', 'ready', 1, now())`, [p.heroId]);
  await sql(`update public.characters set city_spot = 'hm_chapel' where id = $1`, [p.heroId]);
  await p.call('claim_quest', { p_id: 'story_teller' });
  assert.equal((await quest(p)).status, 'ready');
});

test('the same for the skill tree: whoever has learned a perk before is done with "Learn a form"', async () => {
  const p = await atGate('Formed'), ID2 = 'story_skill';
  const state = async () => (await sql('select status from public.character_quests where character_id = $1 and quest_id = $2', [p.heroId, ID2]))[0]?.status;
  await sql(`insert into public.character_quests (character_id, quest_id, status, progress, accepted_at) values ($1, $2, 'active', 0, now())`, [p.heroId, ID2]);
  await sql('select public.quest_state_check($1)', [p.heroId]);
  assert.equal(await state(), 'active');
  await sql(`insert into public.character_perks (character_id, perk_id, rank) select $1, id, 1 from public.perks where class = 'web' order by id limit 1`, [p.heroId]);
  await sql('select public.quest_state_check($1)', [p.heroId]);
  assert.equal(await state(), 'ready');
});
