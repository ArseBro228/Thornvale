// v0.31.8: tools work for their trade. Rarity rolls work lines (never combat lines), quality and Smith upgrades scale a
// tool's power, and the lines speed up gathering and crafting, add finds and pieces, keep materials and teach more.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const COMBAT = ['str', 'dex', 'agi', 'intellect', 'spirit', 'vit', 'resolve', 'hp_pct', 'crit', 'dodge', 'speed', 'double', 'lifesteal'];

async function give(p, item, extra = {}) {
  const cols = ['character_id', 'item_id', ...Object.keys(extra)];
  const vals = [p.heroId, item, ...Object.values(extra)];
  const [row] = await sql(`insert into public.inventory (${cols.join(', ')}) values (${cols.map((_, i) => `$${i + 1}`).join(', ')}) returning id`, vals);
  return row.id;
}
const work = async (p, prof) => (await sql(`select public.tool_work($1, $2) w`, [p.heroId, prof]))[0].w;

test('rolled tools get work lines only, as many as their rarity gives', async () => {
  const p = await Player.create('Toolroller');
  const rows = await sql(`select public.roll_item($1, 'tool_pick_5') id from generate_series(1, 4000)`, [p.heroId]);
  const inv = await sql(`select rarity, bonus from public.inventory where id = any ($1)`, [rows.map((r) => r.id)]);
  const lines = { trash: 0, common: 0, uncommon: 1, rare: 2, epic: 2, legendary: 3, mythical: 4 };
  let withLines = 0;
  for (const i of inv) {
    const keys = Object.keys(i.bonus ?? {});
    assert.ok(keys.every((k) => k.startsWith('w_')), `combat line on a tool: ${JSON.stringify(i.bonus)}`);
    assert.ok(!keys.includes('w_thrift'), 'a pickaxe never rolls Thrift');
    assert.ok(keys.length >= lines[i.rarity], `${i.rarity} tool with ${keys.length} lines`);
    if (keys.length) withLines++;
  }
  assert.ok(withLines > 0, 'no tool rolled any line');
});

test('jewelry may roll the wide work lines, weaker than a tool line', async () => {
  const p = await Player.create('Ringroller');
  const rows = await sql(`select public.roll_item($1, t.id) id from public.item_templates t, generate_series(1, 40)
                           where t.slot = 'ring' and t.min_level between 20 and 30 limit 1200`, [p.heroId]);
  const inv = await sql(`select bonus from public.inventory where id = any ($1)`, [rows.map((r) => r.id)]);
  const w = inv.flatMap((i) => Object.entries(i.bonus ?? {}).filter(([k]) => /^w[gca]?_/.test(k)));
  assert.ok(w.length > 0, 'no ring rolled a work line');
  assert.ok(w.every(([k]) => ['wa_speed', 'wa_yield', 'wa_learn'].includes(k)), 'only the lines that help every trade');
  assert.ok(w.every(([, v]) => Number(v) < 0.1), 'jewelry lines are small');
});

test('tool_work: quality and upgrades give power, worn lines and jewelry add up, missing tools give zeros', async () => {
  const p = await Player.create('Powerful');
  const none = await work(p, 'mining');
  assert.equal(none.tier, 0);
  assert.equal(Number(none.power), 1);
  for (const k of ['speed', 'yield', 'finesse', 'steady', 'thrift', 'learn']) assert.equal(Number(none[k]), 0, k);
  const cook = await work(p, 'cooking');
  assert.equal(cook.kind, 'cookpot', 'Cooking has its own tool now');
  assert.equal(Number((await work(p, 'blades')).power), 1, 'weapon skills have no tool');

  const pick = await give(p, 'tool_pick_1', { quality: 'masterwork', upgrade: 15, bonus: { w_speed: 0.05, w_yield: 0.04 } });
  await p.call('equip_item', { p_inventory_id: pick });
  const ring = await give(p, 'craft_might_1', { bonus: { wa_speed: 0.01, wg_yield: 0.02, wc_thrift: 0.03, crit: 0.02 } });
  const w = await work(p, 'mining');
  assert.equal(w.tier, 1);
  assert.equal(Number(w.up_bonus), 0.25, '10 levels at 2% + 5 at 1%');
  assert.equal(Number(w.power), 1.625, 'masterwork 1.3 x 1.25');
  assert.equal(Number(w.speed), 0.05, 'a ring in the bag adds nothing');
  await p.call('equip_item', { p_inventory_id: ring });
  assert.equal(Number((await work(p, 'mining')).speed), 0.06, 'a worn ring adds its line');
  const wood = await work(p, 'woodcutting');
  assert.equal(Number(wood.speed), 0.01, 'jewelry helps every trade, the pick only mining');
  assert.equal(Number(wood.yield), 0.02, 'a gathering line helps woodcutting');
  assert.equal(Number(wood.thrift), 0, 'a crafting line does not');
  assert.equal(Number((await work(p, 'cooking')).thrift), 0.03, 'it helps Cooking, a crafting trade');
  assert.equal(Number((await work(p, 'mining')).yield), 0.04 + 0.02);
});

test('gathering: a better tool of the same tier is faster and finds more', async () => {
  const [{ secs: plain }] = await sql(`select public.gather_time(1, 10, 1) secs`);
  const p = await Player.create('Quickpick');
  const pick = await give(p, 'tool_pick_1', { quality: 'masterwork', upgrade: 10, bonus: { w_speed: 0.10, w_yield: 0.2 } });
  await p.call('equip_item', { p_inventory_id: pick });
  const [{ secs }] = await sql(`select public.gather_time_for($1, 'mining', 1, 10, 1) secs`, [p.heroId]);
  assert.ok(Number(secs) < Number(plain) * 0.9, `${secs} vs ${plain}`);
  const [{ i }] = await sql(`select public.gather_info($1, 'mine', 1) i`, [p.heroId]);
  assert.ok(Number(i.work.yield) === 0.2 && Number(i.extra_chance) > 0);
  const q = await Player.create('Plainpick');
  await q.call('equip_item', { p_inventory_id: await give(q, 'tool_pick_1') });
  const [{ i: j }] = await sql(`select public.gather_info($1, 'mine', 1) i`, [q.heroId]);
  assert.ok(Number(i.yield_avg) > Number(j.yield_avg) + 0.25, `${i.yield_avg} vs ${j.yield_avg}`);
});

test('crafting: tool lines add quality, speed, safety and Thrift keeps materials', async () => {
  const p = await Player.create('Thrifty');
  const [ws] = await sql(`select id, city from public.city_spots where station = 'general' and city = 'hearthmoor' limit 1`);
  await sql(`update public.characters set location = $2, city_spot = $3, gold = 10000000 where id = $1`, [p.heroId, ws.city, ws.id]);
  await sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, 'ore_1', 3000)`, [p.heroId]);
  const [{ q0 }] = await sql(`select public.craft_quality_parts($1, 'smithing') q0`, [p.heroId]);
  const hammer = await give(p, 'tool_hammer_1', { quality: 'superior', bonus: { w_finesse: 0.1, w_thrift: 0.3, w_speed: 0.5 } });
  await p.call('equip_item', { p_inventory_id: hammer });
  const [{ q1 }] = await sql(`select public.craft_quality_parts($1, 'smithing') q1`, [p.heroId]);
  assert.ok(Number(q1.base) >= Number(q0.base) + 0.1 + 0.04 * 1.2 - 0.0001, `${JSON.stringify(q0)} -> ${JSON.stringify(q1)}`);

  await p.call('craft', { p_recipe: 'r_ingot_1', p_times: 1000 });
  const h = await p.hero();
  const [{ base }] = await sql(`select public.craft_secs('material', 1, 0, 0) base`);
  assert.ok(Number(h.craft_job.secs) < Number(base), 'Speed shortens each piece');
  await sql(`update public.characters set action_started_at = now() - interval '2 days', action_ends_at = now() - interval '1 second' where id = $1`, [p.heroId]);
  await sql(`select public.craft_finish($1)`, [p.heroId]);
  const done = await p.hero();
  assert.ok(done.craft_last.kept > 150, `Thrift kept ${done.craft_last.kept} of 1000`);
  const [{ ore }] = await sql(`select qty ore from public.character_resources where character_id = $1 and resource_id = 'ore_1'`, [p.heroId]);
  assert.equal(Number(ore), 3 * (done.craft_last.kept + done.craft_last.saved), 'the kept pieces cost nothing');
});

test('Learning lines teach more of the tool\'s profession only', async () => {
  const p = await Player.create('Learner');
  await p.call('equip_item', { p_inventory_id: await give(p, 'tool_sickle_1', { bonus: { w_learn: 0.5 } }) });
  await sql(`select public.prof_gain($1, 'herbalism', 100), public.prof_gain($1, 'mining', 100)`, [p.heroId]);
  const xp = Object.fromEntries((await sql(`select prof_id, xp from public.character_proficiencies where character_id = $1`, [p.heroId])).map((r) => [r.prof_id, Number(r.xp)]));
  assert.ok(xp.herbalism >= 150 && xp.mining < 150, JSON.stringify(xp));
});

test('Chef\'s Pots exist at every tier, are forged by smiths and sold with the hammers', async () => {
  const pots = await sql(`select tool_tier, prof from public.item_templates where tool_kind = 'cookpot' order by tool_tier`);
  assert.deepEqual(pots.map((t) => t.tool_tier), Array.from({ length: 18 }, (_, i) => i + 1));
  assert.ok(pots.every((t) => t.prof === 'cooking'));
  const [{ n }] = await sql(`select count(*)::int n from public.recipes where out_id like 'tool\\_cookpot\\_%' and prof = 'smithing'`);
  assert.equal(n, 18);
  const p = await Player.create('Cook');
  await p.call('equip_item', { p_inventory_id: await give(p, 'tool_cookpot_1') });
  assert.equal((await work(p, 'cooking')).tier, 1);
});

test('old tools: combat lines turn into work lines', async () => {
  const p = await Player.create('Oldtools');
  const id = await give(p, 'tool_axe_3', { rarity: 'rare', bonus: { str: 3, crit: 0.02 } });
  const mig = (await import('node:fs')).readFileSync(new URL('../../supabase/migrations/0227_tool_work_stats.sql', import.meta.url), 'utf8');
  const from = mig.indexOf('do $$', mig.indexOf('-- Tools already owned'));
  const conv = mig.slice(from, mig.indexOf('end $$;', from) + 'end $$;'.length);
  await sql(conv);
  const [{ bonus }] = await sql(`select bonus from public.inventory where id = $1`, [id]);
  const keys = Object.keys(bonus);
  assert.equal(keys.length, 2, JSON.stringify(bonus));
  assert.ok(keys.every((k) => k.startsWith('w_')), JSON.stringify(bonus));
  assert.ok(keys.every((k) => k.startsWith('w_')) && !keys.some((k) => COMBAT.includes(k)));
});

async function enchanter(name) {
  const p = await Player.create(name);
  const [sp] = await sql(`select id, city from public.city_spots where kind = 'smith' and city = 'hearthmoor' limit 1`);
  await sql(`update public.characters set location = $2, city_spot = $3, gold = 10000000 where id = $1`, [p.heroId, sp.city, sp.id]);
  await sql(`insert into public.character_proficiencies (character_id, prof_id, xp) values ($1, 'enchanting', public.prof_xp_for(60))`, [p.heroId]);
  for (let t = 1; t <= 10; t++) {
    await sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, $2, 500), ($1, $3, 500)
               on conflict (character_id, resource_id) do update set qty = 500`, [p.heroId, `essence_${t}`, `cutgem_${t}`]);
  }
  return p;
}

test('tools take work enchantments only, and a ring can be enchanted for work', async () => {
  const p = await enchanter('Runeworker');
  const pick = await give(p, 'tool_pick_3');
  const info = await p.call('enchant_info');
  const it = info.items.find((i) => String(i.id) === String(pick));
  assert.ok(it, 'tools are on the enchanting list');
  assert.ok(it.pool.every((k) => /^w[gca]?_/.test(k)), `combat line in a tool's pool: ${it.pool}`);
  assert.ok(!it.pool.includes('wc_thrift') && it.pool.includes('wg_yield') && it.pool.includes('wa_learn'), String(it.pool));
  assert.equal(it.level, 10, 'a tier 3 tool enchants as level 10');
  await assert.rejects(p.call('enchant_targeted', { p_inv: pick, p_stats: ['crit'] }), /cannot go on/);
  const e = await p.call('enchant_targeted', { p_inv: pick, p_stats: ['w_yield', 'wg_speed'] });
  assert.ok(Number(e.w_yield) > 0 && Number(e.wg_speed) > 0, JSON.stringify(e));
  await sql(`update public.inventory set equip_slot = 'tool_pick', equipped = true where id = $1`, [pick]);
  const w = await work(p, 'mining');
  assert.ok(Math.abs(Number(w.yield) - Number(e.w_yield)) < 0.001, JSON.stringify([w, e]));
  assert.ok(Number((await work(p, 'herbalism')).speed) > 0, 'the family line helps another gathering trade');

  const ring = await give(p, 'craft_might_1');
  const r = await p.call('enchant_targeted', { p_inv: ring, p_stats: ['wc_thrift'] });
  await p.call('equip_item', { p_inventory_id: ring });
  assert.ok(Math.abs(Number((await work(p, 'smithing')).thrift) - Number(r.wc_thrift)) < 0.001, JSON.stringify([await work(p, 'smithing'), r]));
  const rand = await p.call('enchant_random', { p_inv: pick });
  assert.ok(Object.keys(rand).every((k) => /^w[gca]?_/.test(k)), JSON.stringify(rand));
});
