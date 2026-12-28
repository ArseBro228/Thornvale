// v0.29.9: every place inside a land has a saved spot, so the region map never has to make one up from the
// world map (which reshuffled every place whenever the world map changed).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, sql } from './helpers.mjs';

useDb();

// The keys the client draws (areasOf in src/lib/areas.ts): a place, a hunting ground's lair, a dungeon.
const KEYS = `
  select z.region, case when z.dungeon is not null then 'dungeon:' || z.dungeon else z.id end as key
    from public.zones z
   where z.region is not null and z.settlement is null and coalesce(z.floor, 1) = 1
  union all
  select z.region, z.id || ':lair'
    from public.zones z
   where z.region is not null and z.settlement is null and z.dungeon is null and not coalesce(z.city, false)
     and z.trade is null and z.gather is null
     and exists (select 1 from public.monsters m where m.zone_id = z.id and m.kind = 'boss')`;

test('every place has a saved spot in its own land', async () => {
  const missing = await sql(`select k.key from (${KEYS}) k left join public.place_spots s on s.key = k.key where s.key is null order by 1 limit 20`);
  assert.deepEqual(missing.map((r) => r.key), [], 'new places need spots: run scripts/placegen.ts into a migration');
  const wrong = await sql(`select k.key from (${KEYS}) k join public.place_spots s on s.key = k.key where s.region <> k.region order by 1 limit 20`);
  assert.deepEqual(wrong.map((r) => r.key), []);
});

test('players can read the spots; a visitor gets them with the world (world_page)', async () => {
  const [r] = await sql(`select has_table_privilege('anon', 'public.place_spots', 'select') a, has_table_privilege('authenticated', 'public.place_spots', 'select') b,
                                has_table_privilege('authenticated', 'public.place_spots', 'insert') w`);
  assert.deepEqual(r, { a: false, b: true, w: false });
});

test('a guild building moves with its land', async () => {
  await sql('begin');
  try {
    const [g] = await sql(`insert into public.guilds (name, tag) values ('Spot Testers', 'SPOT') returning id`);
    const [r] = await sql(`select id, x::float8 x, y::float8 y from public.regions where open and not coalesce(water, false) order by id limit 1`);
    await sql(`insert into public.settlements (region, guild_id, type, name, x, y) values ($1, $2, 'camp', 'Spot Camp', $3, $4)`, [r.id, g.id, r.x + 0.1, r.y - 0.1]);
    await sql(`update public.regions set x = x + 2, y = y - 1 where id = $1`, [r.id]);
    const [s] = await sql(`select x::float8 x, y::float8 y from public.settlements where name = 'Spot Camp'`);
    assert.ok(Math.abs(s.x - (r.x + 2.1)) < 1e-6 && Math.abs(s.y - (r.y - 1.1)) < 1e-6, JSON.stringify(s));
  } finally {
    await sql('rollback');
  }
});
