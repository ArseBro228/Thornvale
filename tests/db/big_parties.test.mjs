// v0.38.4: parties of up to 20 heroes. Up to four nothing changes; past that the monster grows faster and everybody gets less.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';
import { PARTY, harderBlows, partyHp, partyShare, strikesNow } from '../../src/lib/bigparty.ts';

useDb();

const one = async (q, v = []) => Object.values((await sql(q, v))[0])[0];
const code = (re) => (e) => re.test(`${typeof e.details === 'string' ? e.details : JSON.stringify(e.details)} ${e.message}`);
const near = (a, b, msg) => assert.ok(Math.abs(Number(a) - Number(b)) < 0.0002, `${msg ?? ''} ${a} is not ${b}`);
const WOLF = 'bramble_wolf', PLACE = 'mossy_hollow';

/** n heroes of level 3 with a lot of health, in one party. */
async function band(prefix, n, zone = PLACE) {
  const ps = [];
  for (let i = 0; i < n; i++) ps.push(await Player.create(`${prefix}${String.fromCharCode(97 + i)}`));
  const ids = ps.map((p) => p.heroId);
  await sql(`update public.characters set level = 3, str = 80, vit = 400, location = $2, city_spot = null where id = any($1)`, [ids, zone]);
  await sql(`select public.set_hp(id, 1000000000) from unnest($1::uuid[]) id`, [ids]);
  const [{ id }] = await sql(`insert into public.parties (leader_id) values ($1) returning id`, [ids[0]]);
  await sql(`insert into public.party_members (party_id, character_id, joined_at) select $1, x.id, now() + x.o * interval '1 second' from unnest($2::uuid[]) with ordinality x(id, o)`, [id, ids]);
  return { ps, ids, id };
}
const fightOf = async (p) => (await sql(`select g.* from public.party_fights g join public.battles b on b.group_id = g.id where b.character_id = $1 order by g.id desc limit 1`, [p.heroId]))[0];
/** One blow ends it. */
async function win(b) {
  const g = await fightOf(b.ps[0]);
  await sql(`update public.party_fights set monster_hp = 1, m_state = '{}' where id = $1`, [g.id]);
  await sql(`update public.battles set monster_hp = 1, m_state = '{}', distance = 0, turn_at = now() - interval '10 seconds' where group_id = $1`, [g.id]);
  await sql(`update public.party_fights set turn_ends_at = now() + interval '20 seconds' where id = $1`, [g.id]);
  for (const p of b.ps) {
    if ((await fightOf(b.ps[0])).status !== 'active') break;
    for (let i = 0; i < 3 && (await fightOf(b.ps[0])).status === 'active'; i++) await p.call('fight_action', { p_action: 'attack' }).catch(() => {});
  }
  assert.equal((await fightOf(b.ps[0])).status, 'won');
  return sql(`select * from public.battles where group_id = $1 order by id`, [g.id]);
}

test('the client shows the numbers of the server', async () => {
  assert.equal(await one('select public.party_max()'), PARTY.max);
  assert.equal(await one('select public.help_max()'), PARTY.max);
  for (const [k, v] of [['party_full', PARTY.full], ['party_eff', PARTY.eff], ['party_hp_more', PARTY.hpMore], ['party_atk_more', PARTY.atkMore]]) near(await one('select public.ct($1)', [k]), v, k);
  const rows = await sql(`select n, public.party_share(n)::float8 share, (public.group_hp(m, n)::float8 / m.hp) hp, public.group_strikes(m, n) strikes, public.group_atk(n)::float8 atk
      from public.monsters m, generate_series(1, 20) n where m.id = $1 order by n`, [WOLF]);
  for (const r of rows) {
    near(r.share, partyShare(r.n), `share of ${r.n}`);
    assert.ok(Math.abs(r.hp - partyHp(r.n)) < 0.01, `health for ${r.n}: ${r.hp}, ${partyHp(r.n)}`);
    assert.equal(r.strikes, Math.max(r.n >= 3 ? 2 : 1, Math.trunc(r.n / 2)), `strikes for ${r.n}`);
    assert.equal(Math.round((r.atk - 1) * 100), harderBlows(r.n));
  }
  assert.deepEqual(rows.slice(0, 4).map((r) => [r.share, r.strikes, r.atk]), [[1, 1, 1], [1, 1, 1], [1, 2, 1], [1, 2, 1]], 'up to four heroes everything is as before');
  assert.deepEqual([5, 8, 10, 20].map((n) => Math.round(partyShare(n) * 100)), [95, 81, 74, 44]);
});

test('twenty heroes fit into a party and into a fight, the next one does not', async () => {
  const b = await band('Bigg', 20);
  const late = await Player.create('Biglate');
  await assert.rejects(b.ps[0].call('party_invite', { p_name: 'Biglate' }), code(/e_party_full/));
  await b.ps[0].call('party_start_fight', { p_monster: WOLF });
  const g = await fightOf(b.ps[0]);
  assert.equal(g.strikes, 10);
  assert.equal(g.monster_max_hp, await one(`select public.group_hp(m, 20) from public.monsters m where id = $1`, [WOLF]));
  const bs = await sql(`select xp_share, gold_share from public.battles where group_id = $1`, [g.id]);
  assert.equal(bs.length, 20);
  for (const x of bs) { near(x.xp_share, 0.4401); near(x.gold_share, 0.3301); }
  // The full party calls for help: nobody can join.
  await late.moveTo(PLACE);
  await sql(`update public.party_fights set open_help = true, zone_id = $2 where id = $1`, [g.id, PLACE]);
  await assert.rejects(late.call('join_fight', { p_fight: g.id }), code(/e_that_fight_full/));

  // What the fight window asks for, again and again.
  const s0 = await b.ps[3].call('party_state');
  assert.equal(s0.party.members.length, 20);
  assert.equal(s0.stamp, undefined, 'an old client gets the answer of before');
  const s1 = await b.ps[3].call('party_state', { p_fight: Number(g.id), p_since: s0.fight.log.length, p_stamp: '' });
  assert.equal(s1.party.members.length, 20);
  assert.ok(s1.stamp);
  assert.equal(s1.fight.heroes.length, 20);
  assert.deepEqual([s1.fight.log, s1.fight.log_from, s1.fight.mine.log, s1.fight.mine.log_omitted], [[], s0.fight.log.length, undefined, true]);
  const again = await b.ps[3].call('party_state', { p_fight: Number(g.id), p_since: s0.fight.log.length, p_stamp: s1.stamp });
  assert.deepEqual([again.same, again.stamp, again.fight], [true, s1.stamp, undefined], 'nothing happened since');
  await sql(`update public.battles set turn_at = now() - interval '10 seconds' where group_id = $1`, [g.id]);
  await sql(`update public.party_fights set turn_ends_at = now() + interval '20 seconds' where id = $1`, [g.id]);
  await b.ps[0].call('fight_action', { p_action: 'guard' });
  const s2 = await b.ps[3].call('party_state', { p_fight: Number(g.id), p_since: s0.fight.log.length, p_stamp: s1.stamp });
  assert.equal(s2.same, undefined);
  assert.deepEqual(s2.party, { id: Number(b.id), keep: true }, 'the members did not change');
  assert.ok(s2.fight.heroes.find((h) => h.character_id === b.ids[0]).guarding);
  // Somebody leaves the party: the members travel again.
  await sql(`delete from public.party_members where character_id = $1`, [b.ids[19]]);
  const s3 = await b.ps[3].call('party_state', { p_fight: Number(g.id), p_since: 0, p_stamp: s2.stamp });
  assert.equal(s3.party.members.length, 19);
});

test('five heroes get 95% each, four the whole of it', async () => {
  const xp = {};
  for (const n of [4, 5]) {
    const b = await band(`Share${n}`, n);
    await b.ps[0].call('party_start_fight', { p_monster: WOLF });
    const rows = await win(b);
    assert.equal(rows.length, n);
    for (const r of rows) { near(r.xp_share, n === 4 ? 1 : 0.95); near(r.gold_share, n === 4 ? 0.75 : 0.7125); assert.equal(r.status, 'won'); }
    xp[n] = rows[0].xp;
    near(await one(`select public.loot_share(b) from public.battles b where id = $1`, [rows[0].id]), n === 4 ? 1 : 0.95);
  }
  assert.ok(Math.abs(xp[5] / xp[4] - 0.95) < 0.02, JSON.stringify(xp));
});

test('whoever joins a fight of four makes the shares smaller and the monster stronger', async () => {
  const b = await band('Joiner', 4);
  const fifth = await Player.create('Joinfifth');
  await sql(`update public.characters set level = 3 where id = $1`, [fifth.heroId]);
  await fifth.moveTo(PLACE);
  await b.ps[0].call('party_start_fight', { p_monster: WOLF });
  const g = await fightOf(b.ps[0]);
  await sql(`update public.party_fights set open_help = true, zone_id = $2 where id = $1`, [g.id, PLACE]);
  await fifth.call('join_fight', { p_fight: g.id });
  const g2 = await fightOf(b.ps[0]);
  assert.equal(g2.monster_max_hp, await one(`select public.group_hp(m, 5) from public.monsters m where id = $1`, [WOLF]));
  for (const r of await sql(`select xp_share, gold_share from public.battles where group_id = $1`, [g.id])) { near(r.xp_share, 0.95); near(r.gold_share, 0.7125); }
});

test('spoils and finds follow the share: whole for four, about 44% of the rolls for twenty', async () => {
  const b = await band('Rolls', 5);
  await b.ps[0].call('party_start_fight', { p_monster: WOLF });
  const g = await fightOf(b.ps[0]);
  assert.equal(await one(`select public.loot_rolls(b, 3) from public.battles b where group_id is null limit 1`).catch(() => 3), 3);
  await sql(`update public.combat_tune set val = 1 where key = 'party_full'`);   // five heroes count as four too many
  const mean = Number(await one(`select avg(public.loot_rolls(b, 1)) from (select b.* from public.battles b where group_id = $1 limit 1) b, generate_series(1, 4000)`, [g.id]));
  assert.ok(Math.abs(mean - 0.95 ** 4) < 0.03, `${mean}`);
  await sql(`update public.combat_tune set val = 4 where key = 'party_full'`);
  // Everything a won fight gives per hero asks for the share.
  for (const [fn, re] of [['battle_conclude(public.battles)', /loot_rolls\(b, 1\)[\s\S]*loot_share\(b\)/], ['battle_material_drop()', /loot_share\(new\)[\s\S]*loot_rolls\(new/], ['battle_unarmed_xp()', /loot_share/],
    ['battle_rune_drop()', /loot_share/], ['battle_oath_drop()', /loot_rolls/], ['battle_charter_drop()', /loot_rolls/]])
    assert.match(await one(`select pg_get_functiondef(('public.' || $1)::regprocedure)`, [fn]), re, fn);
});

test('the strikes follow the heroes who stand', async () => {
  for (const [strikes, standing, want] of [[10, 20, 10], [10, 19, 10], [10, 9, 5], [10, 6, 3], [10, 2, 2], [10, 1, 2], [2, 1, 2], [1, 2, 1]]) assert.equal(strikesNow(strikes, standing), want, `${strikes} ${standing}`);
  const b = await band('Fallen', 12);
  await b.ps[0].call('party_start_fight', { p_monster: WOLF });
  const g = await fightOf(b.ps[0]);
  assert.equal(g.strikes, 6);
  const blows = async (standing) => {
    await sql(`update public.battles set status = 'active', ended_at = null where group_id = $1`, [g.id]);
    await sql(`update public.battles set status = 'lost' where group_id = $1 and character_id = any($2)`, [g.id, b.ids.slice(standing)]);
    await sql(`update public.battles set turn = 5, hero_hp = 1000000, hero_max_hp = 1000000, shield = 0, distance = 0, guarding = false, swings_left = 0, m_state = '{}', h_state = '{}', pets = '[]' where group_id = $1 and status = 'active'`, [g.id]);
    await sql(`update public.party_fights set turn = 5, stunned = false, m_weak_turns = 0, monster_heavy = null, m_state = '{}', log = '[]' where id = $1`, [g.id]);
    const log = await one(`select (public.party_monster_turn(g)).log from public.party_fights g where id = $1`, [g.id]);
    return log.filter((l) => l.w === 'monster' && l.t === 5 && l.n).length;
  };
  const twelve = await blows(12), five = await blows(5);
  assert.ok(twelve >= 6, `${twelve} lines for six strikes`);
  assert.ok(five >= 3 && five < twelve, `${five} lines for three strikes, ${twelve} for six`);
});

test('a big fight leaves a short log with each hero, and its shared row goes away', async () => {
  const b = await band('Logs', 5);
  await b.ps[0].call('party_start_fight', { p_monster: WOLF });
  const g = await fightOf(b.ps[0]);
  await sql(`update public.party_fights set log = (select jsonb_agg(jsonb_build_object('t', 1, 'w', 'info', 'x', 'line ' || i) order by i) from generate_series(1, 200) i) where id = $1`, [g.id]);
  const rows = await win(b);
  for (const r of rows) assert.equal(r.log.length, 40);
  const shared = (await fightOf(b.ps[0])).log;
  assert.ok(shared.length >= 200);
  assert.deepEqual(rows[0].log.at(-1), shared.at(-1), 'the end of it');
  // The window of a client that followed the fight shows the shared log.
  const s = await b.ps[1].call('party_state', { p_fight: Number(g.id), p_since: 10, p_stamp: '' });
  assert.deepEqual([s.fight.status, s.fight.mine.log_shared, s.fight.log.length], ['won', true, shared.length - 10]);

  await sql(`update public.party_fights set ended_at = now() - interval '2 hours' where id = $1`, [g.id]);
  await sql('select public.party_fights_sweep()');
  assert.ok(await fightOf(b.ps[0]), 'the heroes still have it in their list');
  await sql(`delete from public.battles where group_id = $1`, [g.id]);
  await sql('select public.party_fights_sweep()');
  assert.equal((await sql('select 1 from public.party_fights where id = $1', [g.id])).length, 0);
});

test('the full health of others is remembered for a few seconds', async () => {
  const b = await band('Vital', 2);
  const s = await b.ps[0].call('party_state');
  const other = s.party.members.find((m) => m.id === b.ids[1]);
  assert.equal(other.max_hp, await one('select max_hp from public.char_stats($1)', [b.ids[1]]));
  await sql(`update public.characters set vit = vit + 100 where id = $1`, [b.ids[1]]);
  assert.equal((await b.ps[0].call('party_state')).party.members.find((m) => m.id === b.ids[1]).max_hp, other.max_hp);
  await sql(`update public.hero_vitals set at = at - interval '1 minute' where character_id = $1`, [b.ids[1]]);
  assert.ok((await b.ps[0].call('party_state')).party.members.find((m) => m.id === b.ids[1]).max_hp > other.max_hp);
});

test('two heroes in one transaction: remembered numbers are the fresh ones, and a change is seen at once', async () => {
  const b = await band('Drawer', 2);
  await sql(`update public.characters set str = 200 where id = $1`, [b.ids[1]]);
  const sheet = (id) => sql('select * from public.char_stats($1)', [id]);
  const fresh = [await sheet(b.ids[0]), await sheet(b.ids[1])];
  assert.notDeepEqual(fresh[0], fresh[1]);
  await sql(`select public.stats_keep(true)`);
  for (let i = 0; i < 2; i++) { assert.deepEqual(await sheet(b.ids[0]), fresh[0]); assert.deepEqual(await sheet(b.ids[1]), fresh[1]); }
  await sql(`update public.characters set vit = vit + 50 where id = $1`, [b.ids[0]]);
  assert.ok((await sheet(b.ids[0]))[0].max_hp > fresh[0][0].max_hp);
  assert.deepEqual(await sheet(b.ids[1]), fresh[1]);
  await sql(`select public.stats_keep(false)`);
});

test('a Group Auto-Battle of more than six is not fought in the call of a player', async () => {
  const b = await band('Clock', 7);
  const [{ id }] = await sql(`insert into public.party_autos (party_id, leader_id, monster_id, monster_name, zone_id, next_at) values ($1, $2, $3, 'Bramble Wolf', $4, now() - interval '5 seconds') returning id`, [b.id, b.ids[0], WOLF, PLACE]);
  await sql(`update public.characters set group_auto = $1, action = 'group', seen_at = now() where id = any($2)`, [id, b.ids]);
  await b.ps[0].call('party_auto_state');
  assert.equal(await one('select fights from public.party_autos where id = $1', [id]), 0);
  await sql('select public.party_auto_tick()');
  assert.ok((await one('select fights from public.party_autos where id = $1', [id])) >= 1, 'the clock of the server does it');
  await sql(`update public.characters set group_auto = null where id = $1`, [b.ids[6]]);
  const n = await one('select fights from public.party_autos where id = $1', [id]);
  await sql(`update public.party_autos set next_at = now() - interval '1 second', status = 'active' where id = $1`, [id]);
  await b.ps[0].call('party_auto_state');
  assert.ok((await one('select fights from public.party_autos where id = $1', [id])) > n, 'six are fought when somebody looks');
});
