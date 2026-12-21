// v0.32.5: where better tools come from. Crafted tools get extra chances at a higher rarity (more with skill),
// gatherers now and then find a forgotten tool, and dungeon guardians' chests often hold one.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const RANK = { trash: 0, common: 1, uncommon: 2, rare: 3, epic: 4, legendary: 5, mythical: 6 };
const LINES = { trash: 0, common: 0, uncommon: 1, rare: 2, epic: 2, legendary: 3, mythical: 4 };
const tune = (k, v) => sql(`update public.combat_tune set val = $2 where key = $1`, [k, v]);

async function bumped(p, above, n = 3000) {
  const rows = await sql(`select public.roll_item($1, 'tool_hammer_3') id from generate_series(1, $2)`, [p.heroId, n]);
  const ids = rows.map((r) => r.id);
  await sql(`select public.tool_rarity_bump(id, $2) from unnest($1::bigint[]) id`, [ids, above]);
  const inv = await sql(`select rarity, bonus from public.inventory where id = any ($1)`, [ids]);
  await sql(`delete from public.inventory where id = any ($1)`, [ids]);
  return inv;
}

test('crafted tools come out rarer, and more so with skill above the recipe', async () => {
  const p = await Player.create('Toolwright');
  const low = await bumped(p, 0);
  const high = await bumped(p, 30);
  const share = (inv, r) => inv.filter((i) => RANK[i.rarity] >= RANK[r]).length / inv.length;
  assert.ok(share(low, 'uncommon') > 0.1, `uncommon+ at the recipe's level: ${share(low, 'uncommon')}`);
  assert.ok(share(high, 'uncommon') > share(low, 'uncommon') * 2, `skill helps: ${share(low, 'uncommon')} -> ${share(high, 'uncommon')}`);
  assert.ok(share(high, 'rare') > 0.05, `rare+ for a skilled smith: ${share(high, 'rare')}`);
  for (const i of high) {
    const keys = Object.keys(i.bonus ?? {});
    assert.ok(keys.every((k) => k.startsWith('w_')), `combat line: ${JSON.stringify(i.bonus)}`);
    assert.ok(keys.length >= LINES[i.rarity], `${i.rarity} tool with ${keys.length} lines`);
  }
});

test('the bump runs inside crafting, for tools only', async () => {
  const p = await Player.create('Forgehand');
  const [ws] = await sql(`select id, city from public.city_spots where station = 'general' and city = 'hearthmoor' limit 1`);
  await sql(`update public.characters set location = $2, city_spot = $3, gold = 10000000 where id = $1`, [p.heroId, ws.city, ws.id]);
  await sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, 'ingot_1', 3000)`, [p.heroId]);
  await tune('tool_up_base', 1); await tune('tool_up_cap', 1); await tune('tool_up_decay', 0);
  try {
    await p.call('craft', { p_recipe: 'r_tool_cookpot_1', p_times: 5 });
    await sql(`update public.characters set action_started_at = now() - interval '2 days', action_ends_at = now() - interval '1 second' where id = $1`, [p.heroId]);
    await sql(`select public.craft_finish($1)`, [p.heroId]);
  } finally {
    await tune('tool_up_base', 0.12); await tune('tool_up_cap', 0.45); await tune('tool_up_decay', 0.75);
  }
  const pots = await sql(`select rarity from public.inventory where character_id = $1 and item_id = 'tool_cookpot_1'`, [p.heroId]);
  assert.ok(pots.length > 0, 'no pot was made');
  assert.ok(pots.some((x) => RANK[x.rarity] >= RANK.uncommon), JSON.stringify(pots));
});

test('gatherers now and then find a tool, at least Uncommon', async () => {
  const p = await Player.create('Digger');
  const [pick] = await sql(`insert into public.inventory (character_id, item_id) values ($1, 'tool_fishrod_1') returning id`, [p.heroId]);
  await p.call('equip_item', { p_inventory_id: pick.id });
  await p.moveTo('g_water_hearthmoor_vale');
  await tune('tool_find_gather', 1);
  try {
    await p.call('gather', { p_times: 10 });
    await sql(`update public.characters set action_started_at = now() - interval '2 hours' where id = $1`, [p.heroId]);
    await sql('select public.gather_finish($1)', [p.heroId]);
  } finally {
    await tune('tool_find_gather', 0.002);
  }
  const found = await sql(`select i.rarity, t.slot from public.inventory i join public.item_templates t on t.id = i.item_id
                            where i.character_id = $1 and i.id <> $2 and t.slot = 'tool'`, [p.heroId, pick.id]);
  assert.ok(found.length > 0, 'found no tool');
  assert.ok(found.every((f) => RANK[f.rarity] >= RANK.uncommon), JSON.stringify(found));
  const [{ n }] = await sql(`select count(*)::int n from public.adventure_log where character_id = $1 and body like 'Half buried where you worked%'`, [p.heroId]);
  assert.ok(n > 0, 'no journal line');
});

test("a dungeon guardian's chest can hold a tool", async () => {
  const p = await Player.create('Delver');
  const [g] = await sql(`select m.id from public.monsters m join public.zones z on z.id = m.zone_id
                          join public.dungeons d on d.id = z.dungeon where m.kind = 'boss' and z.floor < d.floors limit 1`);
  await tune('tool_find_chest', 1);
  try {
    await sql(`select public.dungeon_floor_cleared($1, $2)`, [p.heroId, g.id]);
  } finally {
    await tune('tool_find_chest', 0.3);
  }
  const tools = await sql(`select i.rarity from public.inventory i join public.item_templates t on t.id = i.item_id
                            where i.character_id = $1 and t.slot = 'tool'`, [p.heroId]);
  assert.equal(tools.length, 1);
  assert.ok(RANK[tools[0].rarity] >= RANK.uncommon, tools[0].rarity);
});

test('only tools are touched', async () => {
  const p = await Player.create('Ringkeeper');
  const [{ id }] = await sql(`select public.roll_item($1, 'craft_might_1') id`, [p.heroId]);
  const [before] = await sql(`select rarity, bonus from public.inventory where id = $1`, [id]);
  await sql(`select public.tool_rarity_bump($1, 1000)`, [id]);
  await sql(`select public.tool_set_rarity($1, 'mythical')`, [id]);
  const [after] = await sql(`select rarity, bonus from public.inventory where id = $1`, [id]);
  assert.deepEqual(after, before);
});
