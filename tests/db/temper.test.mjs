// v0.36.4: temper. A piece takes the nature of a second material while it is made or later; the client counts the same way.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const one = async (q, v = []) => Object.values((await sql(q, v))[0])[0];
const stock = (p, res, n) => sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, $2, $3) on conflict (character_id, resource_id) do update set qty = excluded.qty`, [p.heroId, res, n]);
const res = async (p, id) => Number((await sql(`select coalesce(sum(qty), 0) q from public.character_resources where character_id = $1 and resource_id = $2`, [p.heroId, id]))[0].q);
const prof = (p, id, lvl) => sql(`insert into public.character_proficiencies (character_id, prof_id, xp) values ($1, $2, public.prof_xp_for($3)) on conflict (character_id, prof_id) do update set xp = excluded.xp`, [p.heroId, id, lvl]);
/** A hero at a workshop of Hearthmoor with every skill and a purse. */
async function smith(name, { station = 'melee', level = 60, skill = 100 } = {}) {
  const p = await Player.create(name);
  const spot = await one(`select id from public.city_spots where station = $1 and city = 'hearthmoor' limit 1`, [station]);
  await sql(`update public.characters set level = $2, class = 'warden', role = (select role from public.subclasses where class = 'warden' order by role limit 1), gold = 1000000, str = 400, dex = 400, agi = 400, vit = 60, city_spot = $3 where id = $1`, [p.heroId, level, spot]);
  for (const t of ['smithing', 'woodworking', 'leatherworking', 'tailoring', 'gemcutting', 'enchanting']) await prof(p, t, skill);
  for (const { id } of await sql(`select id from public.resources where kind in ('ingot', 'plank', 'leather', 'cloth', 'cutgem')`)) await stock(p, id, 100);
  return p;
}
async function piece(p, item, { bonus = {}, worn = null } = {}) {
  return Number(await one(`insert into public.inventory (character_id, item_id, rarity, quality_mult, bonus, equip_slot, equipped, durability, max_durability) values ($1, $2, 'common', 1, $3, $4::text, $4::text is not null, 60, 60) returning id`, [p.heroId, item, bonus, worn]));
}
const row = async (id) => (await sql(`select * from public.inventory where id = $1`, [id]))[0];
const finish = async (p) => {
  await sql(`update public.characters set action_started_at = now() - interval '2 days', action_ends_at = now() - interval '1 second' where id = $1`, [p.heroId]);
  await sql(`select public.craft_finish($1)`, [p.heroId]);
  return p.hero();
};
const near = (a, b, m = '') => assert.ok(Math.abs(Number(a) - b) < 1e-6, `${m} ${a} is not ${b}`);

test('the client has the same natures, families, units, fees and numbers', async () => {
  const src = readFileSync(new URL('../../src/lib/temper.ts', import.meta.url), 'utf8');
  const client = [...src.matchAll(/^ {2}(\{ id: '\w+', family: .*\}),$/gm)].map((m) => Function(`return ${m[1]}`)());
  const server = await sql(`select id, family, tier, word, w_key, w_lo::float, w_hi::float, a_key, a_lo::float, a_hi::float, s_key, s_lo::float, s_hi::float, work from public.tempers order by family, tier`);
  const line = (k, lo, hi) => (k ? [k, lo, hi] : undefined);
  const key = (x) => x.sort((a, b) => a.id.localeCompare(b.id));
  assert.deepEqual(key(client), key(server.map((r) => JSON.parse(JSON.stringify({ id: r.id, family: r.family, tier: r.tier, word: r.word, w: line(r.w_key, r.w_lo, r.w_hi), a: line(r.a_key, r.a_lo, r.a_hi), s: line(r.s_key, r.s_lo, r.s_hi), work: r.work ?? undefined })))));
  const wooden = JSON.parse(/WOODEN = (\[.*?\])/.exec(src)[1].replace(/'/g, '"')), fee = JSON.parse(/FEE = (\[.*?\])/.exec(src)[1]);
  const pows = JSON.parse(/TIER_POW = (\[[\d., ]+\])/.exec(readFileSync(new URL('../../src/lib/types.ts', import.meta.url), 'utf8'))[1]);
  const big = (s) => ['weapon', 'shield', 'chest', 'legs'].includes(s), starts = [5, 10, 15, 20, 25, 30, 35, 40, 45, 50, 55, 60, 65, 70, 75, 80, 90];
  const rows = await sql(`select t.id, t.slot, t.wtype, t.armor_type, t.min_level, t.tool_tier, w.hands, public.temper_family(t) fam, public.temper_units(t) units, public.temper_fee(t) fee,
      public.temper_line(x.id, t) line, x.id temper from public.item_templates t left join public.weapon_types w on w.id = t.wtype left join public.tempers x on x.family = public.temper_family(t)
     where (t.id like 'shop\\_%' or t.id like 'craft\\_%' or t.slot in ('tool', 'camp', 'arrows')) and (t.slot in ('weapon', 'shield', 'head', 'shoulders', 'chest', 'hands', 'legs', 'feet', 'ring', 'necklace', 'artifact', 'tool', 'belt', 'backpack', 'camp', 'arrows'))`);
  const base = Function(`return ${/WORK_BASE: .*? = (\{ w_speed.*?\});/.exec(src)[1]}`)();
  assert.ok(rows.filter((r) => r.slot === 'tool').length > 2000);
  const jewel = (s) => ['ring', 'necklace', 'artifact'].includes(s);
  assert.ok(rows.filter((r) => jewel(r.slot)).length > 2000);
  assert.ok(rows.length > 2000, `${rows.length}`);
  const by = Object.fromEntries(client.map((c) => [c.id, c]));
  for (const r of rows) {
    const fam = r.slot === 'weapon' ? (!r.wtype ? null : wooden.includes(r.wtype) ? 'plank' : r.wtype === 'grimoire' ? 'leather' : 'ingot') : r.slot === 'shield' ? 'ingot' : r.armor_type === 'heavy' ? 'ingot' : ['light', 'medium'].includes(r.armor_type) ? 'leather' : r.armor_type === 'robe' ? 'cloth' : jewel(r.slot) ? 'cutgem' : r.slot === 'tool' ? 'plank' : ['belt', 'backpack'].includes(r.slot) ? 'leather' : null;
    const tier = r.tool_tier ?? 1 + starts.filter((x) => r.min_level >= x).length;
    assert.equal(r.fam, fam, r.id);
    assert.equal(r.units, Math.ceil(pows[tier - 1] * (big(r.slot) ? 2 : jewel(r.slot) || r.slot === 'tool' ? 0.5 : 1)), r.id);
    assert.equal(r.fee, Math.ceil(fee[tier - 1] * (big(r.slot) ? 1 : 0.5)), r.id);
    if (!r.temper) continue;
    const m = by[r.temper], l = r.slot === 'weapon' ? m.w : r.slot === 'shield' ? m.s ?? m.a : m.a;
    const x = r.slot === 'weapon' ? (r.hands === 2 ? 1 : 0.6) : big(r.slot) ? 1 : r.slot === 'ring' ? 0.4 : jewel(r.slot) ? 0.6 : ['belt', 'backpack'].includes(r.slot) ? 0.35 : 0.5;
    const want = r.slot === 'tool' ? Object.fromEntries(Object.entries(m.work).map(([k, part]) => [k, Math.round((base[k][0] + base[k][1] * pows[tier - 1]) * part * 1000 + 1e-6) / 1000])) : l ? { [l[0]]: Math.round((l[1] + ((l[2] - l[1]) * (pows[tier - 1] - 1)) / 9) * x * 10000) / 10000 } : {};
    assert.deepEqual(Object.keys(r.line).sort(), Object.keys(want).sort(), `${r.id} ${r.temper}`);
    for (const k in want) assert.ok(Math.abs(r.line[k] - want[k]) < 0.00011, `${r.id} ${r.temper} ${k}: ${r.line[k]} is not ${want[k]}`);
  }
});

test('the names of the natures are the same in the table, in the item names and in the client', async () => {
  const bad = await sql(`select id from public.tempers where word is distinct from public.temper_word(id)`);
  assert.deepEqual(bad, []);
  const re = /TEMPERED = \/\^\((.*?)\)/.exec(readFileSync(new URL('../../src/lib/i18n/index.svelte.ts', import.meta.url), 'utf8'))[1].split('|');
  assert.deepEqual(re.sort(), (await sql(`select word from public.tempers`)).map((r) => r.word).sort());
});

test('a piece is tempered while it is made: only what comes out uses the material', async () => {
  const p = await smith('Forger');
  await p.call('craft_start', { p_recipe: 'r_shop_slash2_6', p_times: 3, p_aim: null, p_temper: 'ingot_3' });
  assert.equal((await p.hero()).craft_job.temper, 'ingot_3');
  const h = await finish(p);
  assert.equal(h.craft_last.n, 3); assert.equal(h.craft_last.temper, 'ingot_3');
  const made = await sql(`select * from public.inventory where character_id = $1 and item_id = 'shop_slash2_6'`, [p.heroId]);
  assert.equal(made.length, h.craft_last.ok + (h.craft_last.junk ?? 0));
  const good = made.filter((i) => i.temper);
  assert.equal(good.length, h.craft_last.ok);
  assert.equal(await res(p, 'ingot_3'), 100 - 12 * h.craft_last.ok);
  for (const i of good) { near(i.temper_bonus['undead:dmg'], 0.1467); near(i.bonus['undead:dmg'], 0.1467); }
  const [{ n }] = await sql(`select public.inv_name(i, t) n from public.inventory i join public.item_templates t on t.id = i.item_id where i.id = $1`, [good[0].id]);
  assert.match(n, /Pure (Stormsteel|\w+) Greatsword$/);
});

test('a temper of the metal the body is made of is added to what the body takes', async () => {
  const p = await smith('Doubler');
  await stock(p, 'ingot_6', 16);
  await assert.rejects(p.call('craft_start', { p_recipe: 'r_shop_slash2_6', p_times: 1, p_aim: null, p_temper: 'ingot_6' }), /You need 17 × Emberite Ingot \(you have 16\)/);
  await stock(p, 'ingot_6', 17);
  await p.call('craft_start', { p_recipe: 'r_shop_slash2_6', p_times: 1, p_aim: null, p_temper: 'ingot_6' });
});

test('crafting refuses what cannot be tempered, and works as before without a temper', async () => {
  const p = await smith('Refused', { station: 'arcane' });
  await sql(`insert into public.character_resources (character_id, resource_id, qty) select $1, id, 50 from public.resources where kind in ('herb', 'cutgem', 'essence', 'rag') on conflict (character_id, resource_id) do update set qty = 50`, [p.heroId]);
  await prof(p, 'enchanting', 100);
  await assert.rejects(p.call('craft_start', { p_recipe: 'r_cloth_1', p_times: 1, p_aim: null, p_temper: 'cloth_1' }), (e) => /takes no temper/.test(e.message) && /e_temper_none/.test(e.details));
  // v0.37.4: a robe is cloth, so it takes a cloth and no leather.
  await assert.rejects(p.call('craft_start', { p_recipe: 'r_shop_robe_chest_1', p_times: 1, p_aim: null, p_temper: 'leather_1' }), (e) => /e_temper_other/.test(e.details));
  await assert.rejects(p.call('craft_start', { p_recipe: 'r_shop_wand_1', p_times: 1, p_aim: null, p_temper: 'ingot_1' }), (e) => /e_temper_other/.test(e.details));
  await p.call('craft', { p_recipe: 'r_shop_wand_1', p_times: 1 });
  const h = await finish(p);
  assert.equal(h.craft_last.temper ?? null, null);
  const made = await sql(`select temper, temper_bonus from public.inventory where character_id = $1 and item_id = 'shop_wand_1'`, [p.heroId]);
  assert.deepEqual(made, [{ temper: null, temper_bonus: null }]);
});

test('a finished piece takes a temper at any of the three benches; a new one takes the place of the old', async () => {
  const p = await smith('Later', { station: 'ranged' });
  const id = await piece(p, 'shop_heavy_chest_6', { bonus: { dodge: 0.02, vit: 3 }, worn: 'chest' });
  assert.equal(await p.call('temper_item', { p_inv: id, p_temper: 'ingot_5', p_station: 'ranged' }), 'True');
  let i = await row(id);
  near(i.temper_bonus.dodge, 0.0162); near(i.bonus.dodge, 0.0362, 'next to the line it had'); assert.equal(Number(i.bonus.vit), 3);
  assert.equal(await res(p, 'ingot_5'), 88);
  assert.equal(Number((await p.hero()).gold), 1000000 - 150);
  await assert.rejects(p.call('temper_item', { p_inv: id, p_temper: 'ingot_5', p_station: 'ranged' }), (e) => /e_temper_same/.test(e.details));
  await p.call('temper_item', { p_inv: id, p_temper: 'ingot_2', p_station: 'ranged' });
  i = await row(id);
  near(i.bonus.dodge, 0.02, 'the old one is gone'); near(i.bonus.def_pct, 0.0356);
  assert.deepEqual(Object.keys(i.temper_bonus), ['def_pct']);
});

test('skill, material, gold, place: each refusal has its reason and takes nothing', async () => {
  const p = await smith('Beginner', { skill: 9 });
  const id = await piece(p, 'shop_slash1_1');
  await assert.rejects(p.call('temper_item', { p_inv: id, p_temper: 'ingot_3', p_station: 'melee' }), (e) => /you need Smithing 10 \(you have 9\)/.test(e.message));
  await assert.rejects(p.call('temper_item', { p_inv: id, p_temper: 'plank_1', p_station: 'melee' }), (e) => /e_temper_other/.test(e.details));
  await assert.rejects(p.call('temper_item', { p_inv: id, p_temper: 'ingot_1', p_station: 'ranged' }));
  await assert.rejects(p.call('temper_item', { p_inv: id, p_temper: 'ingot_1', p_station: 'general' }));
  await stock(p, 'ingot_1', 1);
  await assert.rejects(p.call('temper_item', { p_inv: id, p_temper: 'ingot_1', p_station: 'melee' }), /You need 2 × Copper Ingot \(you have 1\)/);
  await stock(p, 'ingot_1', 2); await sql(`update public.characters set gold = 3 where id = $1`, [p.heroId]);
  await assert.rejects(p.call('temper_item', { p_inv: id, p_temper: 'ingot_1', p_station: 'melee' }), /4 gold/);
  const q = await smith('Thief');
  await assert.rejects(q.call('temper_item', { p_inv: id, p_temper: 'ingot_1', p_station: 'melee' }), /not in your bag/);
  assert.equal((await row(id)).temper, null); assert.equal(await res(p, 'ingot_1'), 2);
});

test('an enchantment and a temper on the same line keep apart', async () => {
  const p = await smith('Mixed');
  const id = await piece(p, 'shop_slash2_6');
  await p.call('temper_item', { p_inv: id, p_temper: 'ingot_5', p_station: 'melee' });   // crit 0.0422
  await sql(`select public.ench_apply($1, '{"crit": 0.031}')`, [id]);
  near((await row(id)).bonus.crit, 0.0732);
  await p.call('temper_item', { p_inv: id, p_temper: 'ingot_1', p_station: 'melee' });
  let i = await row(id);
  near(i.bonus.crit, 0.031); near(i.bonus.speed, 0.0733);
  await sql(`select public.ench_apply($1, '{}')`, [id]);
  i = await row(id);
  assert.deepEqual(Object.keys(i.bonus), ['speed']);
});

test('the sheet counts what tempers give: armor, mana, attack that grows, dodge', async () => {
  const p = await smith('Sheet');
  await sql(`update public.inventory set equipped = false, equip_slot = null where character_id = $1`, [p.heroId]);
  const st = async () => one(`select to_jsonb(public.char_stats($1))`, [p.heroId]);
  const w = await piece(p, 'shop_slash2_10', { worn: 'hand1' }), c = await piece(p, 'shop_heavy_chest_10', { worn: 'chest' });
  const a = await st();
  await p.call('temper_item', { p_inv: c, p_temper: 'ingot_2', p_station: 'melee' });
  const b = await st();
  assert.ok(Number(b.def) > Number(a.def), `armor ${a.def} -> ${b.def}`);
  await p.call('temper_item', { p_inv: w, p_temper: 'ingot_10', p_station: 'melee' });
  const d = await st();
  const up = Number(d.atk) / Number(b.atk) - 1;
  assert.ok(up > 0.04 && up < 0.1, `six tens of levels at 1.4%: +${(up * 100).toFixed(1)}%`);
  await p.call('temper_item', { p_inv: c, p_temper: 'ingot_5', p_station: 'melee' });
  assert.ok(Number((await st()).dodge) > Number(d.dodge));
});

test('Pure metal knows undead and spirits, Heavy metal cracks Poise now and then', async () => {
  const p = await smith('Hunter', { level: 10 });
  await sql(`update public.inventory set equipped = false, equip_slot = null where character_id = $1`, [p.heroId]);
  const w = await piece(p, 'shop_slash2_3', { worn: 'hand1' });
  await p.call('temper_item', { p_inv: w, p_temper: 'ingot_3', p_station: 'melee' });
  await p.moveTo('mossy_hollow');
  await p.call('start_fight', { p_monster: 'bramble_wolf' });
  const cond = async (kin) => {
    await sql(`update public.monsters set kin = $1 where id = 'bramble_wolf'`, [kin]);
    return one(`select public.when_battle(b) from public.battles b where character_id = $1 and status = 'active'`, [p.heroId]);
  };
  assert.ok((await cond('undead')).includes('undead')); assert.ok((await cond('spirit')).includes('undead')); assert.ok(!(await cond('beast')).includes('undead'));
  const [{ c }] = await sql(`select avg((public.when_combo('{"w": {"combo:crack": 0.4}}', '{"b": 0.3, "crack": 1}') ->> 'crack')::int)::float c from generate_series(1, 4000)`);
  assert.ok(c > 1.35 && c < 1.45, `${c}`);
  assert.equal(await one(`select (public.when_combo('{"w": {"combo:crack": 1}}', '{"b": 0.3, "crack": 1}') ->> 'crack')::int`), 2, 'a whole one is sure, as before');
});

test('every monster is of some kind, and a new one gets its kind by itself', async () => {
  assert.equal(await one(`select count(*)::int from public.monsters where kin is null or kin not in ('beast', 'folk', 'undead', 'spirit', 'stone', 'plant', 'horror')`), 0);
  const kin = async (n) => one(`select public.monster_kin($1)`, [n]);
  for (const [n, k] of [['Bramble Wolf', 'beast'], ['Barrow Skeleton', 'undead'], ['Weeping Ghost', 'spirit'], ['Granite Golem', 'stone'], ['Road Bandit', 'folk']]) assert.equal(await kin(n), k, n);
});

test('half of the temper comes back, auto-dismantle leaves the piece alone, and its price stays', async () => {
  const p = await smith('Breaker');
  const id = await piece(p, 'shop_slash2_6'), t = `(select t from public.item_templates t where t.id = 'shop_slash2_6')`;
  const value = () => one(`select public.inv_value(i, ${t}) from public.inventory i where id = $1`, [id]), plain = await value();
  const cfg = JSON.stringify({ rules: [{ on: true, name: 'all' }], keep: {} });
  const check = () => one(`select public.auto_salvage_check($1, i, $3) from public.inventory i where id = $2`, [p.heroId, id, cfg]);
  assert.equal((await check()).rule, 'all');
  await p.call('temper_item', { p_inv: id, p_temper: 'ingot_9', p_station: 'melee' });
  assert.equal((await check()).keep, 'tempered');
  assert.equal(await value(), plain);
  const y = await one(`select public.dismantle_yield(i, ${t}) from public.inventory i where id = $1`, [id]);
  assert.equal(y.ingot_9, 6);
});

test('everybody who sees the piece sees the temper: the hero, a buyer, a partner in a trade', async () => {
  const p = await smith('Shown');
  const id = await piece(p, 'shop_slash2_6');
  await p.call('temper_item', { p_inv: id, p_temper: 'ingot_7', p_station: 'melee' });
  const me = await p.call('get_my_state');
  const mine = me.inventory.find((x) => Number(x.id) === id);
  assert.equal(mine.temper, 'ingot_7'); near(mine.temper_bonus.pen, 0.0578); assert.match(mine.name, /^Barbed /);
  const tr = await one(`select public.trade_item_json(i) from public.inventory i where id = $1`, [id]);
  assert.equal(tr.temper, 'ingot_7');
});

test('v0.38.3: jewelry takes a second stone, at its own workshop and nowhere else', async () => {
  const p = await smith('Setter', { station: 'jewelry' });
  await stock(p, 'cutgem_7', 20);
  const ring = await piece(p, 'craft_might_9', { bonus: { crit: 0.01 }, worn: 'ring1' }), sword = await piece(p, 'shop_slash1_9');
  assert.equal(await p.call('temper_item', { p_inv: ring, p_temper: 'cutgem_7', p_station: 'jewelry' }), 'Keen');
  let i = await row(ring);
  const own = Number(await one(`select public.temper_line('cutgem_7', t)->>'crit' from public.item_templates t where id = 'craft_might_9'`));
  assert.ok(own > 0.003 && own < 0.009, `${own}`);
  near(i.temper_bonus.crit, own); near(i.bonus.crit, 0.01 + own, 'next to the line it had');
  const units = Number(await one(`select public.temper_units(t) from public.item_templates t where id = 'craft_might_9'`));
  assert.equal(await res(p, 'cutgem_7'), 20 - units);
  assert.equal(await one(`select public.inv_name(i, t) from public.inventory i join public.item_templates t on t.id = i.item_id where i.id = $1`, [ring]), `Keen ${await one(`select name from public.item_templates where id = 'craft_might_9'`)}`);
  // Metal is no stone, a sword has no place for one, and the smiths leave jewelry to the jeweler.
  await assert.rejects(p.call('temper_item', { p_inv: ring, p_temper: 'ingot_3', p_station: 'jewelry' }), (e) => /e_temper_other/.test(e.details));
  await assert.rejects(p.call('temper_item', { p_inv: sword, p_temper: 'ingot_3', p_station: 'jewelry' }), /workshop/i);
  await sql(`update public.characters set city_spot = (select id from public.city_spots where station = 'melee' and city = 'hearthmoor' limit 1) where id = $1`, [p.heroId]);
  await assert.rejects(p.call('temper_item', { p_inv: ring, p_temper: 'cutgem_1', p_station: 'melee' }), /workshop/i);
  assert.deepEqual((await row(ring)).temper_bonus, i.temper_bonus);
  // Taken apart, it gives half of its stones back.
  if (units > 1) assert.equal(Number((await one(`select public.dismantle_yield(i, t) from public.inventory i join public.item_templates t on t.id = i.item_id where i.id = $1`, [ring])).cutgem_7 ?? 0) >= Math.floor(units / 2), true);
});

test('v0.38.3: a second stone can be set while the piece is made, and a hero without the skill is told so', async () => {
  const p = await smith('Jeweller', { station: 'jewelry' });
  await sql(`insert into public.character_resources (character_id, resource_id, qty) select distinct $1::uuid, k, 100 from public.recipes r, jsonb_object_keys(r.inputs) k where r.kind = 'jewelry' on conflict (character_id, resource_id) do update set qty = 100`, [p.heroId]);
  await p.call('craft_start', { p_recipe: 'r_craft_idol_5', p_times: 2, p_temper: 'cutgem_3' });
  const h = await finish(p);
  assert.equal(h.craft_last.temper, 'cutgem_3');
  const made = await sql(`select * from public.inventory where character_id = $1 and item_id = 'craft_idol_5' and temper is not null`, [p.heroId]);
  assert.equal(made.length, h.craft_last.ok); assert.ok(made.length > 0 && made.every((x) => x.bonus.gold_pct > 0));
  await sql(`delete from public.character_proficiencies where character_id = $1 and prof_id = 'gemcutting'`, [p.heroId]);
  await assert.rejects(p.call('craft_start', { p_recipe: 'r_craft_idol_5', p_times: 1, p_temper: 'cutgem_9' }), /Gemcutting/);
});
