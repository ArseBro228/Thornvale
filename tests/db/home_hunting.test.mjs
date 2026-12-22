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
  assert.equal(qs.length, 14);
  for (const q of qs) assert.ok(q.easiest <= q.min_level + 2, `${q.id}: level ${q.min_level} against ${q.easiest}`);
  const [{ n }] = await sql(`select count(*)::int n from public.quests where id like 'first\\_%\\_2' and requires = replace(id, '_2', '_3')`);
  assert.equal(n, 7);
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
