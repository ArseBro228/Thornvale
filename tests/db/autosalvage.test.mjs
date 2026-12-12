// v0.18.1: auto_salvage_explain gives one verdict per bag item, for draft or saved settings.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

test('auto_salvage_explain explains every bag item', async () => {
  const p = await Player.create('Explainer');
  await sql(`update public.characters set level = 20 where id = $1`, [p.heroId]);
  const ids = (await sql(`select id from public.item_templates where slot in ('ring', 'chest', 'feet') and id not like 'craft_%' and min_level <= 10 order by id limit 6`)).map((r) => r.id);
  for (const t of ids) await sql(`select public.roll_item($1, $2)`, [p.heroId, t]);
  const bag = await sql(`select id from public.inventory where character_id = $1 and not equipped and equip_slot is null`, [p.heroId]);

  // Saved settings have no rules: every item is kept for that reason.
  const saved = await p.call('auto_salvage_explain', {});
  assert.equal(saved.length, bag.length);
  assert.ok(saved.every((x) => x.keep === 'no rules'), JSON.stringify(saved));

  // A draft rule that takes everything low level; one item locked stays.
  await sql(`update public.inventory set locked = true where id = $1`, [bag[0].id]);
  const draft = { on: true, keep: { enchanted: true }, rules: [{ name: 'Low', on: true, rarities: ['trash', 'common', 'uncommon', 'rare', 'epic', 'legendary', 'mythical'], below: 5 }] };
  const r = await p.call('auto_salvage_explain', { p_cfg: draft });
  const byId = Object.fromEntries(r.map((x) => [x.id, x]));
  assert.equal(byId[bag[0].id].keep, 'locked');
  assert.ok(r.some((x) => x.rule === 'Low' || x.keep === 'cannot be dismantled'), JSON.stringify(r));

  // Nothing was saved by explaining.
  const cfg = (await sql(`select auto_salvage from public.characters where id = $1`, [p.heroId]))[0].auto_salvage;
  assert.equal((cfg.rules ?? []).length, 0);
});
