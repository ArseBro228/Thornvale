// v0.25.7: every fighter picks whom to strike and whom to help, in every kind of fight.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql, monsterAid } from './helpers.mjs';

useDb();

const HEAL = 'patch_up';   // a classless heal for one: 20% HP, no damage, not a party skill

async function hero(name, level = 10) {
  const p = await Player.create(name);
  await sql(`update public.characters set level = $2 where id = $1`, [p.heroId, level]);
  return p;
}
async function learn(p, skill) {
  await sql(`insert into public.character_skills (character_id, skill_id, equipped) values ($1, $2, true)
             on conflict (character_id, skill_id) do update set equipped = true`, [p.heroId, skill]);
}
const codes = (b) => b.log.map((l) => l.k).filter(Boolean);

test('a heal for one is a support skill for one; damage and party skills are not', async () => {
  const rows = await sql(`select id, public.skill_for_one(s) one from public.skills s where id in ($1, 'heavy_blow')`, [HEAL]);
  const one = Object.fromEntries(rows.map((r) => [r.id, r.one]));
  assert.equal(one[HEAL], true);
  const [{ n }] = await sql(`select count(*)::int n from public.skills s where s.party and public.skill_for_one(s)`);
  assert.equal(n, 0);
});

test('the ring and the land battle: a heal aimed at an ally lands on the ally, not on the caster', async () => {
  const a = await hero('Mender'), b = await hero('Wounded'), c = await hero('Foe');
  await learn(a, HEAL);
  const [{ f }] = await sql(`select jsonb_build_array(public.pvp_fighter_live($1, 'a'), public.pvp_fighter_live($2, 'a'), public.pvp_fighter_live($3, 'b')) f`,
    [a.heroId, b.heroId, c.heroId]);
  f[0].hp = Math.round(f[0].max / 2);
  f[1].hp = Math.round(f[1].max / 4);
  f[0].swings = 1; f[0].swings_total = 1; f[0].mana = 1000; f[0].mmax = 1000;
  const state = { f, order: [0, 1, 2], pos: 0, round: 2, dist: 0, actor: 0 };
  const [{ id }] = await sql(`insert into public.pvp_fights (location, challenger, target, side_a, side_b, kind, stake, status, live, started_at, state, log)
      values ('hearthmoor', $1, $3, array[$1, $2]::uuid[], array[$3]::uuid[], 'group', 0, 'active', true, now(), $4, '[]') returning id`,
    [a.heroId, b.heroId, c.heroId, JSON.stringify(state)]);
  const [{ st, log }] = await sql(`select (x).state st, (x).log log from (select public.pvp_do(p, 0, 'skill:${HEAL}', 1) x from public.pvp_fights p where id = $1) q`, [id]);
  assert.equal(st.f[0].hp, f[0].hp, 'the caster gains nothing');
  assert.ok(st.f[1].hp > f[1].hp, 'the ally is healed');
  assert.equal(st.f[2].hp, f[2].hp, 'the foe is untouched');
  assert.ok(log.some((l) => / heals Wounded for \d+ HP/.test(l.x)), JSON.stringify(log));
  // The tv.ally setting does not leak into the next action.
  const [{ v }] = await sql(`select coalesce(current_setting('tv.ally', true), '') v`);
  assert.equal(v, '');
  // Aimed at a fallen ally: refused.
  state.f[1].out = 'ko';
  await sql(`update public.pvp_fights set state = $2 where id = $1`, [id, JSON.stringify(state)]);
  await assert.rejects(sql(`select public.pvp_do(p, 0, 'skill:${HEAL}', 1) from public.pvp_fights p where id = $1`, [id]), /not standing/);
});

async function partyFight() {
  const lead = await hero('Leader'), mate = await hero('Mate');
  await lead.call('party_invite', { p_name: 'Mate' });
  const invites = (await mate.call('party_state')).invites;
  await mate.call('party_accept', { p_party: invites[0].party_id });
  await lead.moveTo('mossy_hollow');
  await mate.moveTo('mossy_hollow');
  await lead.call('party_start_fight', { p_monster: 'bramble_wolf' });
  const [g] = await sql(`select * from public.party_fights where id = (select group_id from public.battles where character_id = $1 and status = 'active')`, [lead.heroId]);
  // A slow, tough wolf so nothing ends by accident.
  await sql(`update public.party_fights set monster_hp = 100000, monster_max_hp = 100000 where id = $1`, [g.id]);
  await sql(`update public.battles set monster_hp = 100000, monster_max_hp = 100000, mana = 500, max_mana = 500 where group_id = $1`, [g.id]);
  return { lead, mate, gid: g.id };
}
const row = async (p) => (await sql(`select * from public.battles where character_id = $1 order by id desc limit 1`, [p.heroId]))[0];

test('party fight: a heal for one aimed at a party member heals them; yourself, nothing', async () => {
  const { lead, mate } = await partyFight();
  await learn(lead, HEAL);
  await sql(`update public.battles set hero_hp = hero_max_hp / 4 where character_id = $1 and status = 'active'`, [mate.heroId]);
  await sql(`update public.battles set hero_hp = hero_max_hp / 2 where character_id = $1 and status = 'active'`, [lead.heroId]);
  const l0 = await row(lead), m0 = await row(mate);
  await lead.call('fight_action', { p_action: `skill:${HEAL}@a:${mate.heroId}` });
  const l1 = await row(lead), m1 = await row(mate);
  assert.ok(m1.hero_hp > m0.hero_hp, `mate ${m0.hero_hp} -> ${m1.hero_hp}`);
  assert.equal(l1.hero_hp <= l0.hero_hp, true, 'the caster is not healed');
  assert.ok(codes(l1).includes('l_ally_heal'));
  assert.ok(!l1.log.slice(l0.log.length).some((l) => /^You recover/.test(l.x ?? '')), 'no "you recover" line');
  assert.ok(Number(l1.skill_cds[HEAL]) > 0, 'it went on cooldown');
  // Aimed at someone who is not in the fight: refused.
  await sql(`update public.battles set swings_left = swings_total, skill_cds = '{}' where id = $1`, [l1.id]);
  await assert.rejects(lead.call('fight_action', { p_action: `skill:${HEAL}@a:00000000-0000-0000-0000-000000000000` }), /not standing/);
});

test('party fight: each hero turns on their own foe; the party front follows whoever acts', async () => {
  // Borrow a helper monster from a solo fight to stand at the party's flank.
  await monsterAid(0);
  const { lead, mate, gid } = await partyFight();
  const [g] = await sql(`select m_state, monster_id, monster_name from public.party_fights where id = $1`, [gid]);
  const [{ m }] = await sql(`select row_to_json(x) m from public.monsters x where id = 'thornrat'`);
  const flank = { id: 'thornrat', name: m.name, level: m.level, hp: 50000, mx: 50000, atk: m.atk, dtype: 'physical', res: {}, kind: m.kind,
    traits: [], moves: [], every: 0, arrive: 0, in: true };
  const ms = { ...(g.m_state ?? {}), pack: [flank], pack_n: 1 };
  await sql(`update public.party_fights set m_state = $2 where id = $1`, [gid, JSON.stringify(ms)]);
  await sql(`update public.battles set m_state = $2 where group_id = $1`, [gid, JSON.stringify(ms)]);

  const t = await lead.call('fight_action', { p_action: 'target:0' });
  assert.equal(t.monster_name, m.name, 'the leader turned on the rat');
  assert.equal((await row(lead)).h_state.tg, 'thornrat');
  // The mate never picked: they attack whatever the party faces. Pick the wolf back for the mate.
  const [pf] = await sql(`select m_state from public.party_fights where id = $1`, [gid]);
  const wolfAt = pf.m_state.pack.findIndex((e) => e.id === 'bramble_wolf');
  assert.ok(wolfAt >= 0, JSON.stringify(pf.m_state.pack));
  const back = await mate.call('fight_action', { p_action: `target:${wolfAt}` });
  assert.equal(back.monster_id ?? 'bramble_wolf', 'bramble_wolf');
  // The leader attacks next: the front swings back to the rat for them.
  const before = (await sql(`select m_state from public.party_fights where id = $1`, [gid]))[0].m_state;
  const ratHp0 = before.pack.find((e) => e.id === 'thornrat').hp;
  await lead.call('fight_action', { p_action: 'attack' });
  const [after] = await sql(`select monster_hp, m_state from public.party_fights where id = $1`, [gid]);
  assert.equal(public_cur(after.m_state), 'thornrat');
  assert.ok(Number(after.monster_hp) < ratHp0, 'the rat took the blow');
});
const public_cur = (ms) => ms?.cur?.id;

test('solo fight: a heal aimed at a summon heals it', async () => {
  const p = await hero('Summoner');
  await learn(p, HEAL);
  await p.moveTo('mossy_hollow');
  await p.call('start_fight', { p_monster: 'bramble_wolf' });
  const pet = { id: 'summon_x', name: 'Skeleton', kind: 'summon', power: 0.2, dtype: 'physical', turns: 5, max_turns: 5, hp: 10, max_hp: 200, def: 0, reach: 1 };
  await sql(`update public.battles set pets = $2, monster_hp = 100000, monster_max_hp = 100000, mana = 500, max_mana = 500, distance = 0
             where character_id = $1 and status = 'active'`, [p.heroId, JSON.stringify([pet])]);
  const b = await p.call('fight_action', { p_action: `skill:${HEAL}@p:0` });
  const healed = b.pets.find((x) => x.id === 'summon_x');
  assert.ok(healed.hp > 10, JSON.stringify(b.pets));
  assert.ok(codes(b).includes('l_ally_heal'));
});

test('Group Auto-Battle healers aim a heal for one at the most wounded ally', async () => {
  const { lead, mate, gid } = await partyFight();
  await learn(lead, HEAL);
  await sql(`update public.battles set hero_hp = hero_max_hp / 5 where character_id = $1 and status = 'active'`, [mate.heroId]);
  const [{ act }] = await sql(`select public.party_auto_pick(b, g, '{"role": "support", "heal_ally_below": 60}') act
      from public.battles b, public.party_fights g where b.character_id = $1 and b.status = 'active' and g.id = $2`, [lead.heroId, gid]);
  assert.equal(act, `skill:${HEAL}@a:${mate.heroId}`);
});
