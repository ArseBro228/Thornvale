// v0.25.8: Group Auto-Battle draws bigger packs for bigger groups and pays 0.95^n per hero.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

async function group(names, level = 20) {
  const heroes = [];
  for (const n of names) {
    const p = await Player.create(n);
    await sql(`update public.characters set level = $2 where id = $1`, [p.heroId, level]);
    heroes.push(p);
  }
  const [lead, ...rest] = heroes;
  for (const p of rest) {
    await lead.call('party_invite', { p_name: names[heroes.indexOf(p)] });
    const invites = (await p.call('party_state')).invites;
    await p.call('party_accept', { p_party: invites[0].party_id });
  }
  for (const p of heroes) await p.moveTo('mossy_hollow');
  const [{ pid }] = await sql(`select party_id pid from public.party_members where character_id = $1`, [lead.heroId]);
  const [{ id }] = await sql(`insert into public.party_autos (party_id, leader_id, monster_id, monster_name, zone_id)
      values ($1, $2, 'bramble_wolf', 'Bramble Wolf', 'mossy_hollow') returning id`, [pid, lead.heroId]);
  await sql(`update public.characters set group_auto = $1, action = 'group' where id = any($2::uuid[])`, [id, heroes.map((h) => h.heroId)]);
  return { heroes, rid: id };
}

async function fight(rid) {
  await sql(`select public.party_auto_fight(r, now()) from public.party_autos r where id = $1`, [rid]);
  const [g] = await sql(`select * from public.party_fights where id = (select last_fight from public.party_autos where id = $1)`, [rid]);
  const bs = await sql(`select xp_share, gold_share, status, xp, gold from public.battles where group_id = $1`, [g.id]);
  return { g, bs };
}

test('farming efficiency is 0.95 per hero', async () => {
  const rows = await sql(`select n, public.group_farm_mult(n)::float m from generate_series(1, 5) n`);
  assert.deepEqual(rows.map((r) => r.m), [0.95, 0.9025, 0.8574, 0.8145, 0.7738]);
});

test('a group of three draws two more pack monsters and gets 0.95^3 of the rewards', async () => {
  const { rid } = await group(['Gfalda', 'Gfborn', 'Gfcara']);
  const { g, bs } = await fight(rid);
  const extra = g.log.find((l) => l.k === 'l_group_pack_more');
  assert.ok(extra, JSON.stringify(g.log.slice(0, 4)));
  assert.deepEqual(extra.p, [3, 2]);
  // The wolf may bring a pack of its own on top; at least the two extra were added and fought.
  assert.ok(Number(g.m_state.pack_n) >= 2, JSON.stringify(g.m_state));
  assert.equal(bs.length, 3);
  for (const b of bs) {
    assert.equal(Number(b.xp_share), 0.8574);
    assert.equal(Number(b.gold_share), 0.6431);
  }
  const [{ v }] = await sql(`select coalesce(current_setting('tv.farm_eff', true), '') v`);
  assert.equal(v, '', 'the efficiency setting does not leak past the fight');
});

test('a group of two draws one more; the share follows the number of heroes', async () => {
  const { rid } = await group(['Gfdane', 'Gfedda']);
  const { g, bs } = await fight(rid);
  assert.deepEqual(g.log.find((l) => l.k === 'l_group_pack_more')?.p, [2, 1]);
  for (const b of bs) assert.equal(Number(b.xp_share), 0.9025);
});

test('the item drop chance follows the farming efficiency', async () => {
  const [{ src }] = await sql(`select pg_get_functiondef('public.battle_conclude(public.battles)'::regprocedure) src`);
  assert.match(src, /tv\.farm_eff/);
});
