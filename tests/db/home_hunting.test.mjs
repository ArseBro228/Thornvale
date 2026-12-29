// v0.34.2: hunting grounds at the gates of the capitals, and the steward's quests about them (migration 0250).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

test('a level 6 hero finds fair fights a short walk from every capital', async () => {
  const lands = await sql(`
    select s.id, h.id zone, p.seconds, array_agg(m.level order by m.level) levels, bool_or(m.pack_max > 0) packs
      from public.sides s
      join public.city_spots cs on cs.id = lower(s.capital) || '_steward'
      join public.zones c on c.id = cs.city
      join public.zones h on h.region = c.region and h.id = 'hh_' || c.id
      join public.zone_paths p on (p.a = c.id and p.b = h.id) or (p.b = c.id and p.a = h.id)
      join public.monsters m on m.zone_id = h.id
     group by 1, 2, 3`);
  assert.equal(lands.length, 7, 'six kingdoms and the free city');
  for (const l of lands) {
    assert.deepEqual(l.levels, [6, 7, 8, 10], l.id);
    assert.ok(l.seconds <= 60 && !l.packs, l.id);
  }
});

test('the steward asks for the field at the gate first and for the land next door later', async () => {
  const qs = await sql(`select q.*, (select min(m.level) from public.monsters m join public.zones z on z.id = m.zone_id
      where m.kind = 'normal' and case q.kind when 'zone' then z.id = q.target when 'land' then z.region = q.target else m.id = q.target end) easiest
    from public.quests q where q.id like 'first\\_%\\_3' or q.id like 'first\\_%\\_4'`);
  assert.equal(qs.length, 16);   // seven sides and the kingdoms of players (0357)
  for (const q of qs) assert.ok(q.easiest <= q.min_level + 2, `${q.id}: level ${q.min_level} against ${q.easiest}`);
  const [{ n }] = await sql(`select count(*)::int n from public.quests where id like 'first\\_%\\_2' and requires = replace(id, '_2', '_3')`);
  assert.equal(n, 8);
});

test('wins at the wells count, and the steward pays for them', async () => {
  const p = await Player.create('Settler');
  await sql(`update public.characters set level = 6, side = 'sunreach' where id = $1`, [p.heroId]);
  const toSteward = async () => {
    await p.moveTo('aurelis');
    await sql(`update public.characters set city_spot = 'aurelis_steward' where id = $1`, [p.heroId]);
  };
  await toSteward();
  const status = async (id) => (await sql('select status, progress from public.character_quests where character_id = $1 and quest_id = $2', [p.heroId, id]))[0];
  await assert.rejects(p.call('accept_quest', { p_id: 'first_sunreach_3' }), /first|before|after/i);
  await p.call('accept_quest', { p_id: 'first_sunreach_1' });
  await p.call('claim_quest', { p_id: 'first_sunreach_1' });
  await p.call('accept_quest', { p_id: 'first_sunreach_3' });
  await sql(`update public.characters set level = 40, str = 900, vit = 900 where id = $1`, [p.heroId]);
  await p.moveTo('hh_aurelis');
  for (let i = 0; i < 5; i++) {
    await sql(`update public.characters set action = null, hp = 9999, hp_updated_at = now() where id = $1`, [p.heroId]);
    await sql(`select public.battle_conclude(public.battle_autoplay(public.battle_new($1, 'well_jackal', 'auto', now(), false), public.auto_style($1, 'well_jackal')))`, [p.heroId]);
  }
  assert.equal((await status('first_sunreach_3')).status, 'ready');
  await toSteward();
  await p.call('claim_quest', { p_id: 'first_sunreach_3' });
  assert.equal((await status('first_sunreach_3')).status, 'claimed');
});

test('a second place lies behind the field at every gate: two minutes from the city, for the levels its lands had nothing for', async () => {
  const doors = await sql(`
    select h.id field, z.id, z.min_level, p1.seconds + p2.seconds walk, array_agg(m.level order by m.level) levels, bool_or(m.kind <> 'normal' or m.pack_max > 0) odd
      from public.sides s
      join public.city_spots cs on cs.id = lower(s.capital) || '_steward'
      join public.zones h on h.id = 'hh_' || cs.city
      join public.zone_paths p1 on p1.a = cs.city and p1.b = h.id
      join public.zone_paths p2 on p2.a = h.id
      join public.zones z on z.id = p2.b and z.region = h.region and z.gather is null
      join public.monsters m on m.zone_id = z.id
     group by 1, 2, 3, 4 order by 3`);
  assert.equal(doors.length, 7, 'six kingdoms and the free city');
  for (const d of doors) {
    assert.ok(d.walk <= 120 && !d.odd && d.levels.length === 4 && d.levels[0] === d.min_level, d.id);
    // Whoever is between two of them has one at most three levels below or one above.
    for (let i = 1; i < 4; i++) assert.ok(d.levels[i] - d.levels[i - 1] <= 5, `${d.id}: ${d.levels}`);
  }
});

test('the board of the capital has a notice for the second place, a hero walks there through the field, and a win counts', async () => {
  const p = await Player.create('Keeper');
  await sql(`update public.characters set level = 25, side = 'valdremar', class = 'warden', str = 900, vit = 900 where id = $1`, [p.heroId]);
  await p.moveTo('crownwatch');
  await sql(`update public.characters set city_spot = 'crownwatch_board' where id = $1`, [p.heroId]);
  assert.ok((await p.call('get_city_state')).quests.some((q) => q.id === 'hunt_hh_val_menagerie'));
  await p.call('accept_quest', { p_id: 'hunt_hh_val_menagerie' });
  await p.call('plan_walk', { p_zones: ['hh_crownwatch', 'hh_val_menagerie'] });
  for (let i = 0; i < 4; i++) {
    await sql(`update public.characters set action_ends_at = now() - interval '1 second' where id = $1 and action is not null`, [p.heroId]);
    await p.call('sync');
  }
  assert.equal((await p.hero()).location, 'hh_val_menagerie');
  await sql(`update public.characters set action = null, hp = 9999, hp_updated_at = now() where id = $1`, [p.heroId]);
  await sql(`select public.battle_conclude(public.battle_autoplay(public.battle_new($1, 'court_panther', 'auto', now(), false), public.auto_style($1, 'court_panther')))`, [p.heroId]);
  const [q] = await sql(`select progress from public.character_quests where character_id = $1 and quest_id = 'hunt_hh_val_menagerie'`, [p.heroId]);
  assert.equal(q.progress, 1);
});
