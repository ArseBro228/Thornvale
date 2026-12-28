// v0.42.0 (migration 0347): duels above level 20 last longer, rulers are as strong as the creatures of their level, 53 blessings also strike and stay support skills,
// notices about rulers pay 12 wins, Oath relics a fifth at the Junk Dealer, the embassy sells the Pack Mule only.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const one = async (q, v = []) => Object.values((await sql(q, v))[0] ?? { x: undefined })[0];
const CRY = 'r_battle_cry', PSALM = 'blessing_of_courage';   // +25% attack for the Warlord or one ally; +15% for a Priest and the whole party
const BLESSINGS = `kind = 'support' and mult > 0`;

async function hero(name, { cls, role = null, level = 30, skills = [] }) {
  const p = await Player.create(name);
  await sql(`update public.characters set class = $2, role = $3, level = $4, str = 80, spirit = 80, vit = 80 where id = $1`, [p.heroId, cls, role, level]);
  await sql(`insert into public.character_skills (character_id, skill_id, equipped) select $1, s, true from unnest($2::text[]) s
             on conflict (character_id, skill_id) do update set equipped = true`, [p.heroId, skills]);
  return p;
}
const row = async (p) => (await sql(`select * from public.battles where character_id = $1 order by id desc limit 1`, [p.heroId]))[0];

/** Two heroes against one tough wolf that does not end by accident. */
async function pair(lead, mate) {
  await lead.call('party_invite', { p_name: await one('select name from public.characters where id = $1', [mate.heroId]) });
  await mate.call('party_accept', { p_party: (await mate.call('party_state')).invites[0].party_id });
  for (const p of [lead, mate]) await p.moveTo('mossy_hollow');
  await lead.call('party_start_fight', { p_monster: 'bramble_wolf' });
  const gid = await one(`select group_id from public.battles where character_id = $1 and status = 'active'`, [lead.heroId]);
  await sql(`update public.party_fights set monster_hp = 100000, monster_max_hp = 100000 where id = $1`, [gid]);
  await sql(`update public.battles set monster_hp = 100000, monster_max_hp = 100000, mana = 500, max_mana = 500, distance = 0, swings_left = 3, swings_total = 3 where group_id = $1`, [gid]);
  return gid;
}

test('the 53 blessings of attack and critical hits strike for 70%, and say so in both languages', async () => {
  const rows = await sql(`select s.id, s.mult::float mult, s.hits, s.description d, t.text ua from public.skills s
      left join public.translations t on t.lang = 'ua' and t.section = 'content' and t.key = s.description where ${BLESSINGS}`);
  assert.equal(rows.length, 53);
  for (const r of rows) {
    assert.deepEqual([r.mult, r.hits], [0.7, 1], r.id);
    assert.match(r.d, /\. It also strikes for 70% damage\.$/, r.id);
    if (r.ua != null) assert.match(r.ua, / Також завдає 70% шкоди\.$/, r.id);   // a fresh database has no dictionary yet
  }
  assert.equal(await one(`select count(*)::int from public.skills where mult = 0 and buff_k in ('atk', 'crit') and heal_pct = 0 and shield_pct = 0 and summon is null and not guard`), 0);
});

test('a blessing strikes and blesses; given to an ally, the foe takes the blow and the ally has the blessing', async () => {
  const lead = await hero('Crier', { cls: 'warden', role: 'warlord', skills: [CRY] }), mate = await hero('Listener', { cls: 'warden' });
  await pair(lead, mate);
  const blessed = (b) => (b.hero.buffs ?? []).filter((x) => x.k === 'atk' && !(x.until < b.turn)).length;
  const before = await row(lead);
  await lead.call('fight_action', { p_action: `skill:${CRY}` });
  const own = await row(lead);
  assert.equal(blessed(own), 1);
  assert.ok(own.dmg_dealt > before.dmg_dealt, `${before.dmg_dealt} -> ${own.dmg_dealt}`);

  await sql(`update public.battles set hero = jsonb_set(hero, '{buffs}', '[]'), skill_cds = '{}', mana = 500, swings_left = 3 where group_id = $1`, [own.group_id]);
  const l0 = await row(lead);
  await lead.call('fight_action', { p_action: `skill:${CRY}@a:${mate.heroId}` });
  const l1 = await row(lead), m1 = await row(mate);
  assert.ok(l1.dmg_dealt > l0.dmg_dealt, 'the foe takes the blow');
  assert.deepEqual([blessed(l1), blessed(m1)], [0, 1], 'the ally has the blessing, the caster has not');
  assert.ok(l1.log.some((x) => x.k === 'l_ally_bless'));
});

test('in the ring a blessing can be given to an ally as well', async () => {
  const a = await hero('Ringcrier', { cls: 'warden', role: 'warlord', skills: [CRY] }), b = await hero('Ringmate', { cls: 'warden' }), c = await hero('Ringfoe', { cls: 'warden' });
  const f = await one(`select jsonb_build_array(public.pvp_fighter_live($1, 'a'), public.pvp_fighter_live($2, 'a'), public.pvp_fighter_live($3, 'b'))`, [a.heroId, b.heroId, c.heroId]);
  Object.assign(f[0], { swings: 2, swings_total: 2, mana: 1000, mmax: 1000 });
  const id = await one(`insert into public.pvp_fights (location, challenger, target, side_a, side_b, kind, stake, status, live, started_at, state, log)
      values ('hearthmoor', $1, $3, array[$1, $2]::uuid[], array[$3]::uuid[], 'group', 0, 'active', true, now(), $4, '[]') returning id`,
    [a.heroId, b.heroId, c.heroId, JSON.stringify({ f, order: [0, 1, 2], pos: 0, round: 2, dist: 0, actor: 0 })]);
  const st = await one(`select (public.pvp_do(p, 0, 'skill:${CRY}', 1)).state from public.pvp_fights p where id = $1`, [id]);
  assert.deepEqual(st.f.map((x) => (x.buffs ?? []).filter((y) => y.k === 'atk').length), [0, 1, 0]);
});

test('on Group Auto-Battle a supporter keeps a blessing of the party up, and once is enough', async () => {
  const lead = await hero('Psalmist', { cls: 'priest', skills: [PSALM] }), mate = await hero('Choir', { cls: 'warden' });
  const gid = await pair(lead, mate);
  const pick = () => one(`select public.party_auto_pick(b, g, '{"role": "support", "heal_ally_below": 60}') from public.battles b, public.party_fights g
      where b.character_id = $1 and b.status = 'active' and g.id = $2`, [lead.heroId, gid]);
  assert.equal(await pick(), `skill:${PSALM}`);
  await lead.call('fight_action', { p_action: `skill:${PSALM}` });
  const m = await row(mate);
  assert.equal(m.hero.buffs.filter((x) => x.k === 'atk').length, 1, 'it reaches the party');
  await sql(`update public.battles set skill_cds = '{}', mana = 500, swings_left = 3 where character_id = $1 and status = 'active'`, [lead.heroId]);
  assert.notEqual(await pick(), `skill:${PSALM}`, 'while it lasts something else is more useful');
});

test('for a Monk in harmony a stance is his support, also with a strike in it', async () => {
  const after = await one(`select public.cm_after('{"c": "monk", "k": "harmony", "n": 0, "h": "atk"}', 'skill', s, 1) -> 'cm' ->> 'h' from public.skills s where id = 'mantra_of_strength'`);
  assert.equal(after, 'sup');
  const p = await one(`select array[public.cm_priority('{"c": "monk", "k": "harmony", "h": "atk"}', s), public.cm_priority('{"c": "monk", "k": "harmony", "h": "sup"}', s)]::int[] from public.skills s where id = 'mantra_of_strength'`);
  assert.ok(p[0] > p[1], String(p));
});

test('a blow between heroes: as before up to level 20, then lighter with the root of the level', async () => {
  const [r] = await sql(`select array(select round(public.pvp_dmg_scale(l), 3)::float from unnest(array[1, 4, 7, 20, 30, 40, 50, 70]::numeric[]) l) a`);
  assert.deepEqual(r.a, [1, 0.7, 0.45, 0.45, 0.367, 0.318, 0.285, 0.241]);
});

test('rulers of level 30 to 70 have at least the health of the creatures of their level, and the step is taken once', async () => {
  const rows = await sql(`select l.lv, b.hp / n.hp r from unnest(array[30, 40, 50, 60, 70]) l(lv)
      cross join lateral (select avg(hp)::float hp from public.monsters where kind = 'boss' and level = l.lv) b
      cross join lateral (select avg(hp)::float hp from public.monsters where kind = 'normal' and level between l.lv - 1 and l.lv + 1) n`);
  for (const r of rows) assert.ok(r.r > 1 && r.r < 1.6, `level ${r.lv}: ${r.r}`);
  assert.equal(Number(await one(`select val from public.combat_tune where key = 'rulers_step'`)), 1);
});

test('a notice about a ruler pays 12 wins of its level or a little more, never 25', async () => {
  const [r] = await sql(`select count(*)::int n, min(q.reward_gold / public.fight_income(m.level)::float) lo, avg(q.reward_gold / public.fight_income(m.level)::float) av
      from public.quests q join public.monsters m on m.id = q.target where m.kind = 'boss' and q.kind = 'kill' and q.npc = 'board' and q.repeatable`);
  assert.ok(r.n > 900 && r.lo > 11.9 && r.av < 16, JSON.stringify(r));
});

test('Oath relics: a fifth at the Junk Dealer, and his cart asks what it always asked', async () => {
  const rows = await sql(`select id, value from public.resources where kind = 'oath' order by id`);
  assert.deepEqual(rows.map((r) => r.value), [20, 30, 100, 300, 1000]);
  assert.match(await one(`select prosrc from pg_proc where oid = 'public.junk_refresh(text)'::regprocedure`), /r\.value \* case when r\.id like 'oath%' then 5 else 1 end \* q \* 2/);
});

test('the embassy sells the Pack Mule only; whoever owns a wagon sees it there and drives it', async () => {
  const p = await Player.create('Wagoner');
  const [e] = await sql(`select id, city from public.city_spots where kind = 'embassy' order by id limit 1`);
  await sql(`update public.characters set level = 40, gold = 5000000, location = $2, action = null where id = $1`, [p.heroId, e.city]);
  await sql(`update public.characters set city_spot = $2 where id = $1`, [p.heroId, e.id]);
  await p.call('embassy_register');
  await sql(`update public.merchants set volume = 1000000000 where character_id = $1`, [p.heroId]);
  const shelf = async () => (await p.call('embassy_state')).mounts.map((m) => m.id);
  assert.deepEqual(await shelf(), ['pack_mule']);
  for (const id of ['ox_cart', 'cov_wagon', 'caravan']) await assert.rejects(p.call('embassy_buy_mount', { p_id: id }), /no such pack beast/);
  const cap = Number(await one('select public.res_cap($1)', [p.heroId]));
  await sql(`insert into public.inventory (character_id, item_id, equipped, equip_slot) values ($1, 'caravan', true, 'mount')`, [p.heroId]);
  assert.deepEqual(await shelf(), ['pack_mule', 'caravan']);
  assert.equal(Number(await one('select public.res_cap($1)', [p.heroId])) - cap, 60000);
});
