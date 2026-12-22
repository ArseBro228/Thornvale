// v0.18.7: skill tags, sockets and Sigils.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql, playFight } from './helpers.mjs';

useDb();

async function warden(name, level = 20) {
  const p = await Player.create(name);
  await sql(`update public.characters set class = 'warden', role = 'guardian', subclass = 'bulwark', level = $2,
               str = 30, agi = 20, intellect = 10, vit = 40, gold = 100000 where id = $1`, [p.heroId, level]);
  await sql(`insert into public.character_skills (character_id, skill_id, equipped) values ($1, 'bash', true), ($1, 'rally', true)
             on conflict (character_id, skill_id) do update set equipped = true`, [p.heroId]);
  return p;
}
const own = (p, ...ids) => sql(`insert into public.character_perks (character_id, perk_id, rank)
  select $1, 'w_sigil_' || x, 1 from unnest($2::text[]) x on conflict do nothing`, [p.heroId, ids]);
const fightSkill = async (p, id) => (await sql(`select s.* from public.characters c, lateral public.pvp_skills(c.id) s where c.id = $1 and s.id = $2`, [p.heroId, id]))[0];

test('every skill has tags from the Thornweb list', async () => {
  const [{ n }] = await sql(`select count(*)::int n from public.skills where cardinality(tags) = 0`);
  assert.equal(n, 0);
  const bash = (await sql(`select tags from public.skills where id = 'bash'`))[0].tags;
  assert.deepEqual(bash, ['Melee', 'Physical']);
  const [{ n: s }] = await sql(`select count(*)::int n from public.perks where sigil is not null and rule like 'Unlocks the %'`);
  assert.equal(s, 16);
});

test('sockets follow level and Sigils must be unlocked and fit', async () => {
  const p = await warden('Sigilsmith', 20);
  await assert.rejects(p.call('set_skill_sigils', { p_skill: 'bash', p_sigils: ['split'] }), /do not know that Sigil/);
  await own(p, 'split', 'echo', 'ember', 'frost', 'mending', 'overcharge');
  await assert.rejects(p.call('set_skill_sigils', { p_skill: 'bash', p_sigils: ['mending'] }), /does not fit/);
  await assert.rejects(p.call('set_skill_sigils', { p_skill: 'bash', p_sigils: ['overcharge'] }), /does not fit/);
  await assert.rejects(p.call('set_skill_sigils', { p_skill: 'bash', p_sigils: ['ember', 'frost'] }), /one Sigil/);
  await assert.rejects(p.call('set_skill_sigils', { p_skill: 'bash', p_sigils: ['split', 'echo', 'ember'] }), /only 2 sockets/);
  await p.call('set_skill_sigils', { p_skill: 'bash', p_sigils: ['split', 'ember'] });
  const base = (await sql(`select * from public.skills where id = 'bash'`))[0];
  const sk = await fightSkill(p, 'bash');
  assert.equal(sk.hits, base.hits * 2);
  assert.equal(Number(sk.mult), Math.round(Number(base.mult) * 0.6 * 10000) / 10000);
  assert.equal(sk.dmg_type, 'fire');
  assert.ok(Number(sk.dot_pct) > 0 && sk.dot_turns >= 2);
  const me = await p.call('get_my_state');
  assert.equal(me.sockets, 2);
  assert.deepEqual(me.skill_sigils.bash, ['split', 'ember']);
  assert.ok(me.sigils_owned.includes('echo'));
  // Losing the node switches the Sigil off; losing levels closes a socket.
  await sql(`delete from public.character_perks where character_id = $1 and perk_id = 'w_sigil_split'`, [p.heroId]);
  assert.equal((await fightSkill(p, 'bash')).hits, base.hits);
  await sql(`update public.characters set level = 12 where id = $1`, [p.heroId]);
  await own(p, 'split');
  const one = await fightSkill(p, 'bash');
  assert.equal(one.hits, base.hits * 2);
  assert.equal(one.dmg_type, 'physical', 'the second socket is closed below level 20');
  // Healing skills take Mending.
  await p.call('set_skill_sigils', { p_skill: 'rally', p_sigils: ['mending'] });
  const rally = await fightSkill(p, 'rally');
  assert.ok(Number(rally.shield_pct) >= 0.05);
});

test('a fight uses the Sigil-changed skill', async () => {
  const p = await warden('Echofist', 12);
  await own(p, 'storm');
  await p.call('set_skill_sigils', { p_skill: 'bash', p_sigils: ['storm'] });
  await p.moveTo('mossy_hollow');
  const m = (await sql(`select id from public.monsters where zone_id = 'mossy_hollow' order by level limit 1`))[0].id;
  await p.call('start_fight', { p_monster: m });
  // Big skills start a fight cooling down (v0.22.5): make this one ready now.
  await sql(`update public.battles set skill_cds = '{}'::jsonb where character_id = $1 and status = 'active'`, [p.heroId]);
  // Close the distance first (attack walks in when out of reach), then use the skill.
  let used = null;
  for (let i = 0; i < 8 && !used; i++) {
    used = await p.call('fight_action', { p_action: 'skill:bash' }).catch(async (e) => {
      if (!/reach/.test(e.message)) throw e;
      const b = await p.call('fight_action', { p_action: 'attack' });
      return b.status !== 'active' ? b : null;
    });
  }
  const text = JSON.stringify(used.log ?? used);
  assert.match(text, /miss its next attack|lightning/i);
  // Low-level monsters are soft (v0.22.9): the skill itself may end the fight.
  const battle = used.status === 'active' ? (await playFight(p)).battle : used;
  assert.ok(battle.status !== 'active');
});
