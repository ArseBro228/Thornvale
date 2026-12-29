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

// v0.43.8 (0373): tempered and hearted pieces are protections that can be switched off, tools can be kept as a kind,
// "Possible upgrades" looks at tools too, and a rule can ask for the tier of a tool.
const ALL = ['trash', 'common', 'uncommon', 'rare', 'epic', 'legendary', 'mythical'];
const RULE = [{ name: 'All', on: true, rarities: ALL }];
async function give(p, item, set = {}) {
  const [{ id }] = await sql(`insert into public.inventory (character_id, item_id, rarity) values ($1, $2, 'common') returning id`, [p.heroId, item]);
  for (const [col, v] of Object.entries(set)) await sql(`update public.inventory set ${col} = $2 where id = $1`, [id, v]);
  return Number(id);
}
async function verdicts(p, keep, rules = RULE) {
  const r = await p.call('auto_salvage_explain', { p_cfg: { on: true, keep, rules } });
  return Object.fromEntries(r.map((x) => [x.id, x.rule ? 'goes' : x.keep]));
}

test('tempered and hearted pieces stay until their protection is switched off', async () => {
  const p = await Player.create('Temperer');
  const pick = await give(p, 'tool_pick_1', { temper: 'plank_1' });
  const ring = await give(p, 'craft_might_1', { heart: 'heart_fire' });
  let v = await verdicts(p, {});
  assert.equal(v[pick], 'tempered');
  assert.equal(v[ring], 'hearted');
  v = await verdicts(p, { tempered: false, hearted: false });
  assert.equal(v[pick], 'goes');
  assert.equal(v[ring], 'goes');
  // ... and the pickaxe can really be taken apart, with half of what went into its handle.
  await p.call('set_auto_salvage', { p_cfg: { on: true, keep: { tempered: false }, rules: RULE } });
  await p.call('dismantle_items', { p_ids: [pick] });
  assert.equal((await sql(`select 1 from public.inventory where id = $1`, [pick])).length, 0);
});

test('every tool can be kept, and a rule can ask for the tier of a tool', async () => {
  const p = await Player.create('Collector');
  const one = await give(p, 'tool_pick_1'), two = await give(p, 'tool_pick_2'), ring = await give(p, 'craft_might_1');
  let v = await verdicts(p, { tools: true });
  assert.deepEqual([v[one], v[two], v[ring]], ['tool', 'tool', 'goes']);
  v = await verdicts(p, {}, [{ name: 'Old', on: true, rarities: ALL, tool_tier_max: 1 }]);
  assert.deepEqual([v[one], v[two], v[ring]], ['goes', 'no rule matched', 'no rule matched']);
});

test('possible upgrades: a tool stays unless one at hand is at least as good in every way', async () => {
  const p = await Player.create('Miner');
  const keep = { better: true, tempered: false };
  const worse = await give(p, 'tool_pick_1'), twin = await give(p, 'tool_pick_2'), twin2 = await give(p, 'tool_pick_2');
  // Nothing in the hand: the best of the bag stays (one of two equal ones).
  let v = await verdicts(p, keep);
  assert.deepEqual([v[worse], v[twin], v[twin2]], ['goes', 'empty slot', 'goes']);
  // Worn: an equal or lower one goes, a higher tier or a line the worn one lacks stays.
  await give(p, 'tool_pick_2', { equip_slot: 'tool_pick' });
  const higher = await give(p, 'tool_pick_3'), lined = await give(p, 'tool_pick_1', { bonus: '{"w_speed": 0.05}' });
  v = await verdicts(p, keep);
  assert.deepEqual([v[worse], v[twin], v[twin2], v[higher], v[lined]], ['goes', 'goes', 'goes', 'better', 'better']);
  // Another kind of tool has a slot of its own.
  const axe = await give(p, 'tool_axe_1');
  assert.equal((await verdicts(p, keep))[axe], 'empty slot');
});

test('a tool that is found goes through Auto-Dismantle like any other loot', async () => {
  const p = await Player.create('Finder');
  const count = async () => Number((await sql(`select count(*)::int n from public.inventory i join public.item_templates t on t.id = i.item_id
                                                where i.character_id = $1 and t.slot = 'tool'`, [p.heroId]))[0].n);
  await sql(`update public.combat_tune set val = 1 where key = 'tool_find_chest'`);
  await sql(`select public.tool_find_chest($1, 1, 0)`, [p.heroId]);
  assert.equal(await count(), 1, 'with Auto-Dismantle off a found tool stays');
  await p.call('set_auto_salvage', { p_cfg: { on: true, keep: {}, rules: RULE } });
  await sql(`select public.tool_find_chest($1, 1, 0)`, [p.heroId]);
  assert.equal(await count(), 1, 'with it on the new one is taken apart');
  const [{ n }] = await sql(`select count(*)::int n from public.adventure_log where character_id = $1 and body like 'Auto-dismantled %'`, [p.heroId]);
  assert.equal(n, 1);
  await sql(`update public.combat_tune set val = 1 where key = 'tool_find_gather'`);
  await sql(`select public.tool_find_gather($1, 1, 5, 0)`, [p.heroId]);
  assert.equal(await count(), 1);
});
