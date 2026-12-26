// v0.41.4: every monster of a group acts in every round, alone and in a party.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const STRIKES = ['l_flanks_for', 'l_lunges_from_flank_dodge'];
const row = async (p) => (await sql(`select * from public.battles where character_id = $1 order by id desc limit 1`, [p.heroId]))[0];
const at = (log, t, ...ks) => log.filter((l) => l.t === t && ks.includes(l.k));

async function hero(name) {
  const p = await Player.create(name);
  await sql(`update public.characters set class = 'warden', level = 12, str = 30, agi = 20, intellect = 15, vit = 30 where id = $1`, [p.heroId]);
  await sql(`update public.characters set hp = (select max_hp from public.char_stats($1)), hp_updated_at = now() where id = $1`, [p.heroId]);
  await p.moveTo('mossy_hollow');
  return p;
}
/** The Bramble Wolf leads a pack: two of the others of its place always come with it. */
const packs = (n) => sql(`update public.monsters set pack = 'canine', pack_max = $1, pack_chance = 1, level = 5, traits = '{pack_leader}' where id = 'bramble_wolf'`, [n]);
/** Nobody falls by accident, and nobody dodges. */
const tough = (p, dist = 0) => sql(`update public.battles set monster_hp = 1000000, monster_max_hp = 1000000, hero_hp = 1000000, hero_max_hp = 1000000, distance = $2,
    hero = hero || '{"dodge": 0}'::jsonb where character_id = $1 and status = 'active'`, [p.heroId, dist]);

test('the whole pack is there in turn 1, and each of them strikes in every turn after it', async () => {
  const p = await hero('Surrounded');
  await packs(2);
  await p.call('start_fight', { p_monster: 'bramble_wolf' });
  await tough(p);
  const n = (await row(p)).m_state.pack.length;
  assert.equal(n, 2, 'a leader brings two');
  let b;
  for (let i = 0; i < 6; i++) b = await p.call('fight_action', { p_action: 'guard' });
  assert.equal(at(b.log, 1, 'l_lv_answers_call_circles').length, n, 'all of them come in turn 1');
  for (let t = 2; t <= 6; t++) assert.equal(at(b.log, t, ...STRIKES).length, n, `turn ${t}: every one of them strikes`);
});

test('out of reach they come closer together, and strike once they are there', async () => {
  const p = await hero('Farsight');
  await packs(2);
  await p.call('start_fight', { p_monster: 'bramble_wolf' });
  await tough(p, 8);
  await sql(`update public.battles set m_move = 2 where character_id = $1 and status = 'active'`, [p.heroId]);
  let b;
  for (let i = 0; i < 7; i++) b = await p.call('fight_action', { p_action: 'guard' });
  const near = b.log.find((l) => l.k === 'l_closes_in_can_reach').t;
  assert.ok(near >= 2, `it took ${near} turns`);
  assert.equal(at(b.log, 1, 'l_lv_answers_call_circles').length, 2, 'they take their places while the first one walks');
  for (let t = 2; t <= near; t++) {
    assert.equal(at(b.log, t, 'l_pack_keeps_step').length, 1, `turn ${t}: they walk with it`);
    assert.equal(at(b.log, t, ...STRIKES).length, 0, `turn ${t}: nobody strikes from afar`);
  }
  assert.equal(at(b.log, near + 1, ...STRIKES).length, 2);
});

test('in the turn of a kill the one that steps up and the rest of them all strike', async () => {
  const p = await hero('Reaper');
  await packs(2);
  await p.call('start_fight', { p_monster: 'bramble_wolf' });
  await tough(p);
  await p.call('fight_action', { p_action: 'guard' });
  await sql(`update public.battles set monster_hp = 1 where character_id = $1 and status = 'active'`, [p.heroId]);
  const b = await p.call('fight_action', { p_action: 'attack' });
  assert.equal(at(b.log, 2, 'l_falls_lv').length, 1);
  assert.equal(at(b.log, 2, ...STRIKES).length, 2);
  assert.equal(at(b.log, 2, 'l_breath_sizes_up').length, 0);
});

test('one that bursts out of cover to take the place of the last does not strike in that turn', async () => {
  const p = await hero('Coverless');
  await p.call('start_fight', { p_monster: 'thornrat' });
  await tough(p);
  await sql(`update public.battles set monster_hp = 1, m_state = public.m_add_member('{"phase":1,"phases":1,"traits":[],"moves":[],"every":0}'::jsonb,
      public.m_member((select m from public.monsters m where id = 'bramble_wolf'), 1, 9), 0.6) where character_id = $1 and status = 'active'`, [p.heroId]);
  const b = await p.call('fight_action', { p_action: 'attack' });
  assert.equal(at(b.log, 1, 'l_breath_sizes_up').length, 1);
  assert.equal(at(b.log, 1, ...STRIKES, 'l_for').length, 0);
});

test('a party: each of the pack strikes one hero every turn, also in the turn of a kill, which knocks nobody out', async () => {
  const lead = await hero('Vanguard'), mate = await hero('Rearguard');
  await lead.call('party_invite', { p_name: 'Rearguard' });
  await mate.call('party_accept', { p_party: (await mate.call('party_state')).invites[0].party_id });
  await packs(2);
  await lead.call('party_start_fight', { p_monster: 'bramble_wolf' });
  const gid = (await row(lead)).group_id;
  assert.ok(gid, 'they fight together');
  await sql(`update public.party_fights set monster_hp = 1000000, monster_max_hp = 1000000 where id = $1`, [gid]);
  await tough(lead); await tough(mate);
  const round = async (a = 'guard') => { await lead.call('fight_action', { p_action: a }); await mate.call('fight_action', { p_action: 'guard' }); };
  const fight = async () => (await sql(`select * from public.party_fights where id = $1`, [gid]))[0];
  const n = (await fight()).m_state.pack.length, t0 = (await fight()).turn;
  for (let i = 0; i < 4; i++) await round();
  let g = await fight();
  assert.equal(at(g.log, t0, 'l_lv_answers_call_circles').length, n);
  for (let t = t0 + 1; t < g.turn; t++) assert.equal(at(g.log, t, ...STRIKES).length, n, `turn ${t}`);
  // The kill: blows that would fell anybody leave them at 1.
  await sql(`update public.party_fights set monster_hp = 1, m_state = jsonb_set(m_state, '{pack}', (select jsonb_agg(e || '{"atk": 100000000}'::jsonb) from jsonb_array_elements(m_state -> 'pack') e)) where id = $1`, [gid]);
  await sql(`update public.battles set hero_hp = 500, monster_hp = 1 where group_id = $1`, [gid]);
  const t = g.turn;
  await round('attack');
  g = await fight();
  assert.equal(at(g.log, t, 'l_falls_lv', 'l_falls_lv_takes_its').length, 1, 'the first one fell');
  assert.equal(at(g.log, t, ...STRIKES).length, n, 'the others struck');
  assert.deepEqual((await sql(`select status from public.battles where group_id = $1`, [gid])).map((b) => b.status), ['active', 'active']);
});

test('the client knows the same strength of a blow from the flank', async () => {
  const [{ f, l, blurb }] = await sql(`select public.pack_flank()::float f, public.pack_flank_led()::float l, (select blurb from public.monster_traits where id = 'pack_leader') blurb`);
  const src = readFileSync(new URL('../../src/lib/types.ts', import.meta.url), 'utf8');
  assert.match(src, new RegExp(`PACK = \\{ flank: ${f}, flankLed: ${l},`));
  assert.ok(blurb.includes(`${l * 100}% strength instead of ${f * 100}%`), blurb);
});
