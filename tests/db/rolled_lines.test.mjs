// v0.43.1: the item card is told which lines a piece was rolled with.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

test('an epic or better piece says its own lines, without what was added to it', async () => {
  const p = await Player.create('Roller');
  const [a] = await sql(`insert into public.inventory (character_id, item_id, rarity, bonus, ench, temper_bonus, heart_bonus)
    values ($1, (select id from public.item_templates where slot = 'weapon' order by min_level, id limit 1), 'legendary',
            '{"str": 9, "crit": 0.045, "dex": 2, "atk": 4, "grand:old_hunger": 1}', '{"dex": 2, "crit": 0.02}', '{"atk": 3}', '{"atk": 1, "str": 1}') returning id`, [p.heroId]);
  const [b] = await sql(`insert into public.inventory (character_id, item_id, rarity, bonus)
    values ($1, (select id from public.item_templates where slot = 'weapon' order by min_level, id limit 1), 'rare', '{"str": 2}') returning id`, [p.heroId]);
  const rows = await sql(`select i.id, public.inv_row(i, t, null)::jsonb -> 'rolled' r from public.inventory i join public.item_templates t on t.id = i.item_id where i.character_id = $1`, [p.heroId]);
  const of = (id) => rows.find((x) => Number(x.id) === Number(id)).r;
  assert.deepEqual(of(a.id), { str: 8, crit: 0.025 });
  assert.equal(of(b.id), null);
});

test('players cannot call the helper', async () => {
  const [r] = await sql(`select has_function_privilege('authenticated', 'public.rolled_lines(public.inventory)', 'execute') a, has_function_privilege('anon', 'public.rolled_lines(public.inventory)', 'execute') b`);
  assert.deepEqual([r.a, r.b], [false, false]);
});
