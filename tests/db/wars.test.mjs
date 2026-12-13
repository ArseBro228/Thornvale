// v0.20.6: kingdom wars: fronts, meters, the 6-hour tick, flips, war contracts and the war board.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const front = async (id) => (await sql(`select * from public.war_fronts where id = $1`, [id]))[0];
async function hero(name, side, zone, level = 20) {
  const p = await Player.create(name);
  await sql(`update public.characters set level = $2, side = $3, gold = 1000 where id = $1`, [p.heroId, level, side]);
  await p.moveTo(zone);
  return p;
}

test('seven fronts, each with lands on both sides and none in cities or on the isle', async () => {
  const rows = await sql(`select f.id, count(*) filter (where public.war_land_side(r) = f.a)::int na,
      count(*) filter (where public.war_land_side(r) = f.b)::int nb,
      count(*) filter (where exists (select 1 from public.zones z where z.region = r.id and z.city) or public.on_isle(r.id))::int bad
    from public.war_fronts f join public.war_front_lands l on l.front = f.id join public.regions r on r.id = l.region group by f.id`);
  assert.equal(rows.length, 7);
  for (const r of rows) {
    assert.ok(r.na > 0 && r.nb > 0, `${r.id} has lands on both sides`);
    assert.equal(r.bad, 0);
  }
});

test('a full meter flips the loser\'s front land, resets the meter and tells world chat', async () => {
  const f = await front('crown_war');
  await sql(`update public.war_fronts set meter = 95, pending = 30 where id = 'crown_war'`);
  await sql(`select public.war_tick()`);
  const [flip] = await sql(`select * from public.war_flips where front = 'crown_war' order by id desc limit 1`);
  assert.equal(flip.to_side, f.a);
  assert.equal(flip.from_side, f.b);
  assert.equal((await sql(`select side from public.regions where id = $1`, [flip.region]))[0].side, f.a);
  assert.equal((await front('crown_war')).meter, 0);
  const [msg] = await sql(`select body from public.chat_messages where kind = 'system' order by id desc limit 1`);
  assert.match(msg.body, /War news from The Crown War/);
  // The Thornwild can win land back from a kingdom: the land loses its side.
  await sql(`update public.war_fronts set meter = -99, pending = -30 where id = 'ember_line'`);
  await sql(`select public.war_tick()`);
  const [t] = await sql(`select * from public.war_flips where front = 'ember_line' order by id desc limit 1`);
  assert.equal(t.to_side, 'thornwild');
  assert.equal((await sql(`select side from public.regions where id = $1`, [t.region]))[0].side, null);
});

test('kills in front lands push the meter and fill a war contract taken in the capital', async () => {
  const f = await front('drowned_raids');
  const [land] = await sql(`select z.id from public.war_front_lands l join public.regions r on r.id = l.region
      join public.zones z on z.region = r.id where l.front = 'drowned_raids' and r.side = $1 and not z.city order by z.id limit 1`, [f.a]);
  const p = await hero('Shieldmaid', f.a, 'skarnhold');
  await assert.rejects(p.call('war_take', { p_front: 'pearl_war' }), /does not fight on that front/);
  const elsewhere = await hero('Wanderer', f.a, land.id);
  await assert.rejects(elsewhere.call('war_take', { p_front: 'drowned_raids' }), /war board in your capital/);
  await p.call('war_take', { p_front: 'drowned_raids' });
  await assert.rejects(p.call('war_take', { p_front: 'drowned_raids' }), /already have a war contract/);
  const board = await p.call('war_board');
  assert.equal(board.at_capital, true);
  assert.equal(board.contract.front, 'drowned_raids');
  assert.equal(board.fronts.length, 7);
  await p.moveTo(land.id);
  for (let i = 0; i < 25; i++) await sql(`select public.war_kill($1, $2)`, [p.heroId, land.id]);
  const after = await front('drowned_raids');
  assert.ok(Number(after.pending) > 5, 'kills and the finished contract push for side a');
  assert.equal((await p.hero()).gold, 1000 + 20 * 20);
  assert.equal((await sql(`select count(*)::int n from public.war_contracts where character_id = $1`, [p.heroId]))[0].n, 0);
});

test('an open-world PvP win pushes the front between the two sides', async () => {
  const f = await front('pearl_war');
  const [land] = await sql(`select z.id from public.zones z join public.regions r on r.id = z.region
     where r.side = 'ashcross' and not z.city and z.settlement is null order by z.id limit 1`);
  const a = await hero('Pearler', f.a, land.id), b = await hero('Sunman', f.b, land.id);
  await sql(`update public.characters set seen_at = now() where id in ($1, $2)`, [a.heroId, b.heroId]);
  await a.call('pvp_attack', { p_target: b.heroId });
  const [pf] = await sql(`select id from public.pvp_fights where challenger = $1 order by id desc limit 1`, [a.heroId]);
  await sql(`select public.pvp_save(public.pvp_finish(p, 'a')) from public.pvp_fights p where id = $1`, [pf.id]);
  assert.equal(Number((await front('pearl_war')).pending), 2);
});
