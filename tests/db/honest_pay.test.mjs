// v0.36.4: gathering pays like fighting, refining and crafting earn more than they cost, monsters leave materials instead of coins, quests pay the gold.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const one = async (q, v = []) => Object.values((await sql(q, v))[0])[0];
const COST = `(r.gold + (select sum(x.value * q.value::int) from jsonb_each_text(r.inputs) q join public.resources x on x.id = q.key))::float`;

test('an hour of gathering is worth a little more than an hour of fights, at every tier', async () => {
  // A hero with the skill and the tool of the tier; 50 wins an hour; gems of a mine included. An hour of fights also brings XP.
  const rows = await sql(`
    with t as (select g tier, public.prof_need(g) sk, public.tier_level(g) lv from generate_series(1, 18) g),
    c as (select *, greatest(4, public.gather_secs(tier) / public.gather_speed(sk, tier)) secs, least(0.97, public.gather_chance(tier, tier) + 0.004 * sk) p from t)
    select c.tier, (3600 / secs * p * (1 + public.gather_tool_extra(c.tier)) * o.value / (50 * public.fight_income(lv)))::float raw,
           (3600 / secs * p * ((1 + public.gather_tool_extra(c.tier)) * o.value + public.gather_gem_chance(c.tier) * g.value) / (50 * public.fight_income(lv)))::float mine
      from c join public.resources o on o.id = 'ore_' || public.mat_no(c.tier) join public.resources g on g.id = 'gem_' || public.mat_no(c.tier) order by 1`);
  assert.equal(rows.length, 18);
  // The three tiers from under the deepest dungeons are worth more an hour than anything up here.
  for (const r of rows.slice(15)) assert.ok(r.raw > 1 && r.raw < 1.45 && r.mine < 2, `tier ${r.tier}: ${r.raw.toFixed(2)}, ${r.mine.toFixed(2)}`);
  for (const r of rows.slice(0, 15)) {
    assert.ok(r.raw > 0.65 && r.raw < 1, `tier ${r.tier}, logs and herbs: ${r.raw.toFixed(2)}`);
    assert.ok(r.mine > 0.95 && r.mine < 1.3, `tier ${r.tier}, a mine: ${r.mine.toFixed(2)}`);
  }
});

test('an ordinary fight brings about the same as before, but in materials, whatever kind of monster it is', async () => {
  // v0.37.4: what it leaves follows from its kind (kin_spoils). A trade without its tool; the skill counts at the level its tier asks for.
  const rows = await sql(`
    select g tier, s.kin, public.fight_income(public.tier_level(g))::float e, 1.5 * public.tier_level(g) + 2 coins,
           sum((s.base + case when s.prof is null then 0 else 0.003 * public.prof_need(g) end) * s.mult * public.spoil_amount(s.res_kind, g, 'normal') * r.value)::float goods
      from generate_series(1, 18) g cross join public.kin_spoils s join public.resources r on r.id = s.res_kind || '_' || public.mat_no(g)
     where s.kin <> 'magic' group by 1, 2 order by 1, 2`);
  assert.equal(rows.length, 18 * 7);
  for (const r of rows) {
    assert.ok(r.coins / r.e < 0.33, `tier ${r.tier}: ${r.coins} coins`);
    assert.ok(r.goods / r.e > 0.15 && r.goods / r.e < 0.85, `tier ${r.tier}, ${r.kin}: ${r.goods} of ${r.e}`);
  }
  const m = Number(await one(`select avg(public.kill_coins(40)) from generate_series(1, 4000)`));
  assert.ok(Math.abs(m - 62) < 1.5, `${m}`);
});

test('every ingot, plank, leather, cloth and cut gem sells for a fifth more than it costs; no essence is worth splitting for gold', async () => {
  const rows = await sql(`select r.id, (o.value * r.out_qty / ${COST})::float gain from public.recipes r join public.resources o on o.id = r.out_id where r.kind = 'material'`);
  assert.ok(rows.length > 60);
  for (const r of rows) {
    if (/^r_(ingot|plank|leather|cloth|cutgem)_/.test(r.id)) assert.ok(r.gain > 1.13 && r.gain < 1.28, `${r.id}: ${r.gain}`);
    else assert.ok(r.gain <= 1, `${r.id}: ${r.gain}`);
  }
});

test('a piece a hero makes sells for more than it cost, at every bench and tier, and the fee is a tenth of its materials', async () => {
  const rows = await sql(`select r.id, r.kind, r.tier, r.gold, ${COST} cost, t.made_value from public.recipes r join public.item_templates t on t.id = r.out_id where r.out_kind = 'item' and r.kind <> 'ammo'`);
  assert.ok(rows.length > 900, `${rows.length}`);
  for (const r of rows) {
    const g = r.made_value / r.cost;
    assert.ok(g > 1.1 && g < 1.22, `${r.id}: pays ${r.made_value} for ${r.cost}`);
    assert.ok(r.gold <= Math.ceil((r.cost - r.gold) * 0.1), `${r.id}: fee ${r.gold}`);
  }
  // The better the tier, the more of its material a piece takes.
  const bars = await sql(`select tier, (select sum(value::int) from jsonb_each_text(inputs))::int n from public.recipes where id like 'r\\_shop\\_heavy\\_chest\\_%' order by tier`);
  for (let i = 1; i < 10; i++) assert.ok(bars[i].n >= bars[i - 1].n, JSON.stringify(bars));
  assert.ok(bars[9].n >= 3 * bars[2].n, JSON.stringify(bars));
});

test('a bottle or a bundle of arrows is cheaper to make than to buy', async () => {
  const rows = await sql(`select r.id, (coalesce((select min(s.price) from public.shop_stock s where s.item_id = r.out_id), c.price * r.out_qty) / ${COST})::float gain
    from public.recipes r left join public.consumables c on c.id = r.out_id and r.out_kind = 'consumable' where r.kind in ('ammo', 'medicine')`);
  for (const r of rows) if (r.gain) assert.ok(r.gain > 1, `${r.id}: ${r.gain}`);
});

test('the Junk Dealer pays in full for what a hero made and half for what was found; the bag shows his price', async () => {
  const p = await Player.create('Seller');
  await p.moveTo('hearthmoor');
  await sql(`update public.characters set city_spot = 'hm_junk' where id = $1`, [p.heroId]);
  const give = (maker, rarity, bonus = {}) => one(`insert into public.inventory (character_id, item_id, rarity, quality, quality_mult, bonus, maker_id, maker) values ($1, 'shop_heavy_chest_7', $3, 'normal', 1, $4, case when $2 then $1::uuid end, case when $2 then 'Seller' end) returning id`, [p.heroId, maker, rarity, bonus]).then(Number);
  const [t] = await sql(`select * from public.item_templates where id = 'shop_heavy_chest_7'`);
  const pay = (id) => one(`select public.junk_pay(i, t) from public.inventory i join public.item_templates t on t.id = i.item_id where i.id = $1`, [id]);
  const found = await give(false, t.rarity), made = await give(true, t.rarity), fine = await give(true, 'uncommon', { str: 3 });
  assert.equal(await pay(found), Math.round(t.value * (t.rarity === 'trash' ? 0.5 : 1) * 0.5));
  assert.equal(await pay(made), t.made_value);
  assert.ok(Math.abs((await pay(fine)) - t.made_value * 1.25 * 1.5 ** (['trash', 'common', 'uncommon'].indexOf('uncommon') - ['trash', 'common', 'uncommon'].indexOf(t.rarity))) <= 1);
  const bag = Object.fromEntries((await p.call('get_my_state')).inventory.map((e) => [e.id, e.value]));
  assert.equal(bag[made], t.made_value); assert.equal(bag[found], await pay(found));
  const g0 = (await p.hero()).gold;
  assert.equal(await p.call('sell_item', { p_inventory_id: made }), t.made_value);
  assert.equal((await p.hero()).gold, g0 + t.made_value);
});

test('a beast leaves several hides and a boss many', async () => {
  const p = await Player.create('Skinner');
  const win = async (mid) => {
    await sql(`delete from public.character_resources where character_id = $1`, [p.heroId]);
    await sql(`insert into public.character_proficiencies (character_id, prof_id, xp) values ($1, 'skinning', public.prof_xp_for(100)) on conflict (character_id, prof_id) do update set xp = excluded.xp`, [p.heroId]);
    let n = 0, hits = 0;
    for (let i = 0; i < 30; i++) {
      const id = await one(`select (public.battle_new($1, $2, 'manual', now(), true)).id`, [p.heroId, mid]);
      const before = Number(await one(`select coalesce(sum(qty), 0) from public.character_resources where character_id = $1 and resource_id like 'hide%'`, [p.heroId]));
      await sql(`update public.battles set status = 'won' where id = $1`, [id]);
      const got = Number(await one(`select coalesce(sum(qty), 0) from public.character_resources where character_id = $1 and resource_id like 'hide%'`, [p.heroId])) - before;
      if (got) { hits++; n += got; }
    }
    return { hits, each: n / hits };
  };
  const mid = await one(`select id from public.monsters where kind = 'normal' and kin = 'beast' and level between 30 and 39 and coalesce(dmg_type, 'physical') = 'physical' order by level, id limit 1`);
  const beast = await win(mid);
  assert.ok(beast.hits >= 10, `${beast.hits} of 30`);
  assert.ok(beast.each >= 4 && beast.each <= 4.5, `${beast.each} hides each time`);
  const boss = await win(await one(`select id from public.monsters where kind = 'boss' and kin = 'beast' and level between 30 and 39 and coalesce(dmg_type, 'physical') = 'physical' order by level, id limit 1`));
  assert.ok(boss.each >= 18 && boss.each <= 22, `${boss.each} hides from a boss`);
});

test('quests pay two thirds more, once, and the Court with them', async () => {
  assert.equal(await one(`select public.quest_gold('kill', 10, 20, false)`), 1250);
  assert.equal(await one(`select public.quest_gold('kill', 1, 20, true)`), 3125);
  assert.ok(Number(await one(`select val from public.combat_tune where key = 'quest_pay'`)) > 1.6);
  // Fifteen kills for the board of a land: the reward is worth as much as the fights themselves.
  const [r] = await sql(`select count(*)::int n, avg(q.reward_gold / (public.fight_income(q.min_level) * q.need))::float share from public.quests q where q.kind = 'land' and q.need > 1 and q.land not like 'wf\\_%' and q.land not like 'sl\\_%' and q.land not like 'we\\_%'`);
  assert.ok(r.n > 100 && r.share > 0.8 && r.share < 1.3, JSON.stringify(r));
});

test('the client counts with the same numbers', async () => {
  const types = readFileSync(new URL('../../src/lib/types.ts', import.meta.url), 'utf8'), info = readFileSync(new URL('../../src/components/MonsterInfo.svelte', import.meta.url), 'utf8');
  const bulk = JSON.parse(/tierBulk = .*?(\[[\d, ]+\])/.exec(types)[1]);
  assert.deepEqual(bulk, (await sql(`select public.tier_bulk(g) b from generate_series(1, 18) g order by g`)).map((r) => r.b));
  const pows = JSON.parse(/TIER_POW = (\[[\d., ]+\])/.exec(types)[1]), pow = (t) => pows[t - 1], spoil = (t, k) => Function('tier', 'kind', 'tierPow', `return ${/spoilUnits = .*?=> (.*);/.exec(types)[1]}`)(t, k, pow);
  for (let t = 1; t <= 18; t++) assert.ok(Math.abs(pow(t) - Number(await one(`select public.tier_pow($1::int)`, [t]))) < 1e-6, `tier ${t}`);
  for (const k of ['normal', 'aggressive', 'boss']) for (const t of [1, 4, 10, 18]) assert.ok(Math.abs(spoil(t, k) - Number(await one(`select public.spoil_units($1, $2)`, [t, k]))) < 1e-9);
  assert.match(info, /goldMin: Math\.round\(\(L \+ 1\) \* g\), goldMax: Math\.round\(\(L \* 2 \+ 3\) \* g\)/);
});
