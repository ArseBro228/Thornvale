// v0.22.29: every monster killed in a fight counts on its own (records, quests, the hero's tally), and
// monsters come to help while the first one still stands.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql, playFight, monsterAid } from './helpers.mjs';

useDb();

const rec = async (p, m) => (await sql(`select * from public.monster_records where character_id = $1 and monster_id = $2`, [p.heroId, m]))[0];
const quest = async (p, id) => (await sql(`select * from public.character_quests where character_id = $1 and quest_id = $2`, [p.heroId, id]))[0];
const take = (p, id) => sql(`insert into public.character_quests (character_id, quest_id, status, progress, accepted_at)
                             values ($1, $2, 'active', 0, now()) on conflict (character_id, quest_id) do update set status = 'active', progress = 0`, [p.heroId, id]);

async function hero(name, level = 8) {
  const p = await Player.create(name);
  await sql(`update public.characters set class = 'warden', level = $2, str = 30, agi = 20, intellect = 15, vit = 30 where id = $1`, [p.heroId, level]);
  await sql(`update public.characters set hp = (select max_hp from public.char_stats($1)), hp_updated_at = now() where id = $1`, [p.heroId]);
  await p.moveTo('mossy_hollow');
  return p;
}
// Puts monsters at the flank of the hero's open fight.
async function addPack(p, ids, hp = 0.05) {
  for (const id of ids) {
    await sql(`update public.battles set distance = 0,
                 m_state = public.m_add_member(coalesce(nullif(m_state, '{}'::jsonb), '{"phase":1,"phases":1,"traits":[],"moves":[],"every":0}'::jsonb),
                   public.m_member((select m from public.monsters m where id = $2), $3::numeric, 0) || '{"in": true}'::jsonb, 0.6)
               where character_id = $1 and status = 'active'`, [p.heroId, id, hp]);
  }
}

test('two of the same kind killed in one fight count two for the quest, the record and the tally', async () => {
  const p = await hero('Twofer');
  await take(p, 'cap_rats');
  await take(p, 'bounty_hollow');
  const k0 = (await p.hero()).kills;
  await p.call('start_fight', { p_monster: 'thornrat' });
  await addPack(p, ['thornrat']);
  const { battle } = await playFight(p);
  assert.equal(battle.status, 'won');
  assert.deepEqual(battle.m_state.slain, { thornrat: 2 });
  assert.equal((await quest(p, 'cap_rats')).progress, 2, 'kill quest: 2');
  assert.equal((await quest(p, 'bounty_hollow')).progress, 2, 'place quest: 2');
  const r = await rec(p, 'thornrat');
  assert.equal(r.kills, 2);
  assert.equal(r.fights, 1, 'still one fight');
  assert.equal((await p.hero()).kills, k0 + 2);
});

test('every kind killed is tracked, quest or not, even when the fight is lost afterwards', async () => {
  const p = await hero('Brave');
  await take(p, 'cap_wolves');
  await p.call('start_fight', { p_monster: 'thornrat' });
  await addPack(p, ['bramble_wolf', 'moss_beetle'], 3);
  // The rat and the wolf fall, then the beetle wins.
  await sql(`update public.battles set monster_hp = 1 where character_id = $1 and status = 'active'`, [p.heroId]);
  let b = await p.call('fight_action', { p_action: 'attack' });
  assert.equal(b.monster_name, 'Bramble Wolf');
  await sql(`update public.battles set monster_hp = 1 where character_id = $1 and status = 'active'`, [p.heroId]);
  b = await p.call('fight_action', { p_action: 'attack' });
  assert.equal(b.monster_name, 'Moss Beetle');
  await sql(`update public.battles set hero_hp = 1, monster_atk = monster_atk * 1000 where character_id = $1 and status = 'active'`, [p.heroId]);
  const { battle } = await playFight(p, 'skip');
  assert.equal(battle.status, 'lost');
  assert.deepEqual(battle.m_state.slain, { thornrat: 1, bramble_wolf: 1 });
  assert.equal((await rec(p, 'thornrat')).kills, 1);
  assert.equal((await rec(p, 'thornrat')).deaths, 1);
  assert.equal((await rec(p, 'bramble_wolf')).kills, 1, 'the wolf has a record of its own');
  assert.equal((await quest(p, 'cap_wolves')).progress, 1);
  assert.equal(await rec(p, 'moss_beetle'), undefined, 'the beetle was never killed');
});

test('the halves of a monster that splits are not extra kills', async () => {
  const p = await hero('Halver');
  await p.call('start_fight', { p_monster: 'thornrat' });
  await sql(`update public.battles set distance = 0, monster_hp = 1,
               m_state = coalesce(nullif(m_state, '{}'::jsonb), '{"phase":1,"phases":1,"moves":[],"every":0}'::jsonb) || '{"traits":["splitter"]}'::jsonb
             where character_id = $1 and status = 'active'`, [p.heroId]);
  await sql(`update public.battles set m_state = jsonb_set(m_state, '{traits}', '["splitter"]') where character_id = $1 and status = 'active'`, [p.heroId]);
  const b = await p.call('fight_action', { p_action: 'attack' });
  assert.ok(b.log.some((l) => l.k === 'l_comes_apart_into_two'));
  const { battle } = await playFight(p);
  assert.equal(battle.status, 'won');
  assert.deepEqual(battle.m_state.slain, { thornrat: 1 });
  assert.equal((await rec(p, 'thornrat')).kills, 1);
});

test('a monster comes to help while the first still stands, and its kill counts', async () => {
  const p = await hero('Crowded');
  await monsterAid(1);
  await take(p, 'bounty_hollow');
  await p.call('start_fight', { p_monster: 'thornrat' });
  await sql(`update public.battles set monster_hp = monster_max_hp * 40, monster_max_hp = monster_max_hp * 40, distance = 0
             where character_id = $1 and status = 'active'`, [p.heroId]);
  let b = await p.call('fight_action', { p_action: 'guard' });
  b = await p.call('fight_action', { p_action: 'guard' });
  const heard = b.log.filter((l) => l.k === 'l_aid_hears_fight');
  assert.equal(heard[0]?.t, 2, 'the first helper is heard in turn 2');
  assert.ok(b.monster_hp > 0 && b.monster_name === 'Thornrat', 'the rat still stands');
  for (let i = 0; i < 6; i++) b = await p.call('fight_action', { p_action: 'guard' });
  assert.ok(b.m_state.aid >= 1 && b.m_state.aid <= 2, `${b.m_state.aid} helpers, at most 2`);
  assert.ok(b.log.some((l) => l.k === 'l_flanks_for' || l.k === 'l_lunges_from_flank_dodge'), 'helpers strike while the rat stands');
  // Finish everyone.
  await sql(`update public.battles set monster_hp = 1, m_state = jsonb_set(m_state, '{pack}',
               (select jsonb_agg(e || '{"hp": 1}'::jsonb) from jsonb_array_elements(m_state -> 'pack') e)) where character_id = $1 and status = 'active'`, [p.heroId]);
  const { battle } = await playFight(p);
  assert.equal(battle.status, 'won');
  const total = Object.values(battle.m_state.slain).reduce((a, n) => a + n, 0);
  assert.equal(total, 1 + b.m_state.aid);
  assert.equal((await quest(p, 'bounty_hollow')).progress, total, 'the place quest counts every one');
});

test('Auto-Battle and its fast-forward count packmates too', async () => {
  const p = await hero('Herder', 12);
  await take(p, 'bounty_hollow');
  await sql(`insert into public.monster_records (character_id, monster_id, kills) values ($1, 'thornrat', 100)
             on conflict (character_id, monster_id) do update set kills = 100`, [p.heroId]);
  await p.call('start_auto', { p_monster: 'thornrat' });
  // One real fight gives a sample; then every sampled fight gets a wolf slain beside the rat.
  await sql(`update public.characters set action_ends_at = now() - interval '1 second' where id = $1`, [p.heroId]);
  const [s] = await sql(`select * from public.auto_sessions where character_id = $1 order by id desc limit 1`, [p.heroId]);
  await p.call('sync');
  const [s1] = await sql(`select sample from public.auto_sessions where id = $1`, [s.id]);
  assert.ok(s1.sample.length >= 1, 'a real fight was sampled');
  await sql(`update public.auto_sessions set sample = (select jsonb_agg(x || '{"x": {"bramble_wolf": 1}}'::jsonb)
               from jsonb_array_elements(sample) x, generate_series(1, 12)) where id = $1`, [s.id]);
  const k0 = (await p.hero()).kills;
  const q0 = (await quest(p, 'bounty_hollow')).progress;
  await sql(`update public.characters set action_ends_at = action_ends_at - interval '30 minutes' where id = $1`, [p.heroId]);
  let r; let calls = 0;
  do { r = await p.call('sync'); calls++; } while (r?.catching_up && calls < 10);
  const [s2] = await sql(`select * from public.auto_sessions where id = $1`, [s.id]);
  assert.ok(s2.est > 0, 'fights were worked out');
  const wolf = await rec(p, 'bramble_wolf');
  assert.ok(wolf && wolf.kills >= s2.est / 2, `${wolf?.kills} wolves for ${s2.est} worked-out fights`);
  const h = await p.hero();
  const [all] = await sql(`select sum(kills)::int k from public.monster_records where character_id = $1`, [p.heroId]);
  assert.equal(all.k - 100, h.kills, 'the tally and the records agree');
  assert.ok(h.kills - k0 >= s2.est + wolf.kills, 'rat and wolf both count');
  const q = await quest(p, 'bounty_hollow');
  assert.equal(q.status, 'ready', 'the place quest filled up');
});
