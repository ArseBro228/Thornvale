// v0.42.6: fair scales (0351). A trade post counts piece by piece, the Junk Dealer pays for the piece itself, his cart costs hours of fights,
// every land drops armour of all four kinds, and the machines of a Siegewright hit as hard as the client says.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const one = async (q, p = []) => Object.values((await sql(q, p))[0] ?? { x: null })[0];
const src = (f) => readFileSync(new URL('../../src/lib/' + f, import.meta.url), 'utf8');
const KINDS = ['heavy', 'light', 'robe'], SLOTS = ['head', 'shoulders', 'hands', 'legs', 'feet'];
const calm = async () => {
  await sql(`delete from public.trade_events`);
  await sql(`update public.trade_nation set mult = base where base is not null`);
};
/** One dear and one cheap good of posts of every size, at lands of several levels. */
const goods = (n = 6) => sql(`select * from (
    select tp.zone, tp.size, x.res, x.rel, r.value::int as value, row_number() over (partition by tp.size order by md5(tp.zone || x.res)) n
      from public.trade_posts tp cross join lateral public.trade_goods(tp.zone) x join public.resources r on r.id = x.res where r.value >= 4) g
   where n <= $1 order by size, n`, [n]);
const shelf = (zone, res, pressure) => sql(`insert into public.trade_stock (zone, res, pressure, at) values ($1, $2, $3, now())
    on conflict (zone, res) do update set pressure = excluded.pressure, at = now()`, [zone, res, pressure]);
const quote = async (zone, res, n, spread = 0.12) => (await sql(`select ask, bid from public.trade_quote($1, $2, $3, $4)`, [zone, res, n, spread]))[0];

test('the price of a load is the average of its pieces, one after the other', async () => {
  const rows = await sql(`with c as (select g, (public.rnd() * 900 - 300)::int::numeric x, 1 + floor(public.rnd() * 300)::int n,
        (12 + public.rnd() * 230)::numeric a, (0.02 + public.rnd() * 0.9)::numeric low from generate_series(1, 300) g)
      select c.*, public.trade_run(x, n, a, low)::float run,
        (select avg(greatest(low, least(2, power(2::float8, -(x + i) / a))))::float from generate_series(0, n - 1) i) each from c`);
  assert.equal(rows.length, 300);
  for (const r of rows) assert.ok(Math.abs(r.run / r.each - 1) < 1e-9, JSON.stringify(r));
});

test('one deal costs and brings what the same pieces would in many deals', async () => {
  await calm();
  for (const g of await goods()) {
    for (const p of [0, 60, -40]) {
      await shelf(g.zone, g.res, p);
      const all = await quote(g.zone, g.res, 120);
      let ask = 0, bid = 0;
      for (let i = 0; i < 4; i++) {
        await shelf(g.zone, g.res, p - 30 * i); ask += (await quote(g.zone, g.res, 30)).ask;
        await shelf(g.zone, g.res, p + 30 * i); bid += (await quote(g.zone, g.res, 30)).bid;
      }
      // every quote is rounded to whole gold against the hero: at most one gold a piece
      assert.ok(Math.abs(all.ask - ask / 4) <= 1, `${g.zone} ${g.res} ${p}: ${all.ask} at once, ${ask / 4} in four deals`);
      assert.ok(Math.abs(all.bid - bid / 4) <= 1, `${g.zone} ${g.res} ${p}: ${all.bid} at once, ${bid / 4} in four deals`);
    }
  }
});

test('buying and selling in one place loses for every merchant, however the load is split', async () => {
  await calm();
  const p = await Player.create('Roundtrip');
  await sql(`update public.characters set level = 40, gold = 2000000000, action = null where id = $1`, [p.heroId]);
  await sql(`insert into public.merchants (character_id, embassy, volume) select $1, 'aurelis', max(volume) from public.merchant_ranks`, [p.heroId]);
  const spread = Number(await one(`select public.trade_my_spread($1)`, [p.heroId]));
  assert.ok(spread <= 0.07, `${spread}`);
  // with real deals: a full load at once and back in small lots, and the other way round
  const gold = async () => Number(await one(`select gold from public.characters where id = $1`, [p.heroId]));
  for (const size of ['hamlet', 'village', 'town']) for (const rel of ['needs', 'makes']) {
    const [g] = await sql(`select tp.zone, x.res from public.trade_posts tp cross join lateral public.trade_goods(tp.zone) x where tp.size = $1 and x.rel = $2 order by x.value desc, tp.zone limit 1`, [size, rel]);
    await sql(`update public.characters set location = $2 where id = $1`, [p.heroId, g.zone]);
    await shelf(g.zone, g.res, 500);
    const g0 = await gold();
    await p.call('trade_buy', { p_res: g.res, p_qty: 1000 });
    for (let i = 0; i < 20; i++) await p.call('trade_sell', { p_res: g.res, p_qty: 50 });
    const g1 = await gold();
    assert.ok(g1 < g0, `${g.zone} ${g.res}: ${g1 - g0} gold with one load bought at once`);
    for (let i = 0; i < 20; i++) await p.call('trade_buy', { p_res: g.res, p_qty: 50 });
    await p.call('trade_sell', { p_res: g.res, p_qty: 1000 });
    assert.ok(await gold() < g1, `${g.zone} ${g.res}: ${await gold() - g1} gold with one load sold at once`);
  }
  // and by the quotes: every size of post, a full, a usual and an empty shelf
  for (const x of (await goods(8)).filter((g) => g.rel !== 'makes').slice(0, 10)) for (const at of [600, 0]) for (const [buy, sell] of [[600, 25], [25, 600], [600, 600]]) {
    let paid = 0, got = 0;
    for (let n = 0; n < 600; n += buy) { await shelf(x.zone, x.res, at - n); paid += buy * (await quote(x.zone, x.res, buy, spread)).ask; }
    for (let n = 0; n < 600; n += sell) { await shelf(x.zone, x.res, at - 600 + n); got += sell * (await quote(x.zone, x.res, sell, spread)).bid; }
    assert.ok(got < paid, `${x.zone} ${x.res} from ${at}: bought by ${buy} for ${paid}, sold by ${sell} for ${got}`);
  }
});

test('one piece bought and sold again loses at every post and with every good, for a merchant of any rank', async () => {
  await calm();
  const spread = 0.04;   // the narrowest spread a rank can bring (trade_my_spread)
  assert.match(await one(`select prosrc from pg_proc where oid = 'public.trade_my_spread(uuid)'::regprocedure`), /greatest\(0\.04, public\.trade_spread\(\)/);
  const all = async (at, what) => {
    await sql(`insert into public.trade_stock (zone, res, pressure, at) select tp.zone, x.res, $1, now() from public.trade_posts tp cross join lateral public.trade_goods(tp.zone) x
        on conflict (zone, res) do update set pressure = excluded.pressure, at = now()`, [at]);
    return sql(`select tp.zone, x.res, q.${what} price from public.trade_posts tp cross join lateral public.trade_goods(tp.zone) x cross join lateral public.trade_quote(tp.zone, x.res, 1, $1) q order by 1, 2`, [spread]);
  };
  const paid = await all(4, 'ask'), got = await all(3, 'bid');
  assert.ok(paid.length > 2000, `${paid.length} goods`);
  assert.deepEqual(paid.flatMap((p, i) => (got[i].price < p.price ? [] : [`${p.zone} ${p.res}: bought for ${p.price}, sold for ${got[i].price}`])), []);
});

test('a post never sells below 1.1 times the value, and once it has had enough it pays no more than the value', async () => {
  await calm();
  const worst = () => sql(`select tp.zone, x.res, r.value::int as value, q.ask, q.bid, b.ask big_ask, b.bid big_bid
      from public.trade_posts tp cross join lateral public.trade_goods(tp.zone) x join public.resources r on r.id = x.res
     cross join lateral public.trade_quote(tp.zone, x.res, 1, 0.07) q cross join lateral public.trade_quote(tp.zone, x.res, 400, 0.07) b
     where r.value > 1 and (q.ask < 1.1 * r.value or b.ask < 1.1 * r.value or q.bid > r.value or b.bid > r.value or q.bid >= q.ask or b.bid >= b.ask)`);
  await sql(`insert into public.trade_stock (zone, res, pressure, at) select tp.zone, x.res, 3000, now() from public.trade_posts tp cross join lateral public.trade_goods(tp.zone) x
      on conflict (zone, res) do update set pressure = 3000, at = now()`);
  assert.deepEqual(await worst(), []);
  // the same while an event trebles or more than halves the prices
  await sql(`create or replace function public.trade_event_mult(p_zone text, p_grp text) returns numeric language sql stable as 'select case when length(p_zone) % 2 = 0 then 3 else 0.4 end::numeric'`);
  assert.deepEqual(await worst(), []);
});

test('a post is itself again half as much every three hours', async () => {
  await calm();
  const [g] = await goods();
  await shelf(g.zone, g.res, 80);
  await sql(`update public.trade_stock set at = now() - interval '3 hours' where zone = $1 and res = $2`, [g.zone, g.res]);
  assert.ok(Math.abs(Number(await one(`select public.trade_pressure($1, $2)`, [g.zone, g.res])) - 40) < 0.01);
});

test('a delivery contract pays by the price of the day, whatever changed hands at its post lately', async () => {
  await calm();
  const p = await Player.create('Contractor');
  await sql(`update public.characters set level = 35 where id = $1`, [p.heroId]);
  await sql(`insert into public.merchants (character_id, embassy) values ($1, 'aurelis')`, [p.heroId]);
  const offers = () => sql(`select offer, zone, res, qty, reward from public.contract_offers($1) order by offer`, [p.heroId]);
  const usual = await offers();
  assert.equal(usual.length, 3);
  for (const o of usual) assert.equal(o.reward, Math.ceil(Number(await one(`select public.trade_mid($1, $2, 0) * 1.3 * $3`, [o.zone, o.res, o.qty])) - 1e-9), 'about 1.3 times the price there');
  for (const at of [-90, 90]) {
    for (const o of usual) await shelf(o.zone, o.res, at);
    assert.deepEqual(await offers(), usual, `the same with ${at} on the shelf`);
  }
});

test('the Junk Dealer pays for the piece itself: runes, enchantments, a temper and a heart change nothing', async () => {
  const p = await Player.create('Pieceprice');
  const give = async (tpl, more = {}) => {
    const cols = { character_id: p.heroId, item_id: tpl, rarity: 'rare', quality: 'fine', quality_mult: 1.1, ...more };
    const k = Object.keys(cols);
    return Number(await one(`insert into public.inventory (${k}) values (${k.map((_, i) => '$' + (i + 1))}) returning id`, Object.values(cols)));
  };
  const pay = async (id) => Number(await one(`select public.junk_pay(i, t) from public.inventory i join public.item_templates t on t.id = i.item_id where i.id = $1`, [id]));
  for (const maker of [{}, { maker_id: p.heroId, maker: 'Pieceprice' }]) {
    const tpl = 'shop_heavy_chest_7';
    const bare = await pay(await give(tpl, { ...maker, bonus: { str: 5, vit: 3 } }));
    const none = await pay(await give(tpl, maker));
    assert.ok(Math.abs(bare / none - 1.5) < 0.01, `two lines of its own: ${bare} against ${none}`);
    const lent = {
      'a rune': { bonus: { str: 5, vit: 3, crit: 0.02 }, rune_bonus: { crit: 0.02 } },
      'an enchantment': { bonus: { str: 5, vit: 3, atk: 9, agi: 4 }, ench: { atk: 9, agi: 4 } },
      'a temper': { bonus: { str: 5, vit: 3, fire_res: 0.04 }, temper: 'essence_3', temper_bonus: { fire_res: 0.04 } },
      'a heart': { bonus: { str: 5, vit: 3, resolve: 6 }, heart_bonus: { resolve: 6 } },
      'a grand enchantment': { bonus: { str: 5, vit: 3, 'grand:grief': 1 } },
      'more of its own lines': { bonus: { str: 12, vit: 8 }, ench: { str: 7 }, rune_bonus: { vit: 5 } },
      'all of them': { bonus: { str: 12, vit: 3, crit: 0.02, fire_res: 0.04, resolve: 6, 'grand:grief': 40 }, ench: { str: 7 }, rune_bonus: { crit: 0.02 }, temper_bonus: { fire_res: 0.04 }, heart_bonus: { resolve: 6 } },
    };
    for (const [what, more] of Object.entries(lent)) assert.equal(await pay(await give(tpl, { ...maker, ...more })), bare, `${maker.maker ? 'made' : 'found'}, with ${what}`);
    // the bag shows the same price, and the sale pays it
    const id = await give(tpl, { ...maker, ...lent['all of them'] });
    assert.equal((await p.call('get_my_state')).inventory.find((e) => e.id === id).value, bare);
    await sql(`update public.characters set location = 'hearthmoor', city_spot = 'hm_junk', action = null where id = $1`, [p.heroId]);
    assert.equal(await p.call('sell_item', { p_inventory_id: id }), bare);
  }
});

test('a lot of the cart costs hours of fights by its rarity, more than it brings elsewhere, and never more than before', async () => {
  const HOURS = { trash: 0.15, common: 0.3, uncommon: 0.7, rare: 1.5, epic: 4, legendary: 10, mythical: 25 };
  const rows = await sql(`select t.id, t.rarity, t.min_level lv, t.value::int as value, k.kind, public.junk_item_price(k.kind, t) price, public.fight_income(t.min_level) * 60 as hour,
        public.junk_start_bid(public.junk_item_price(k.kind, t), t.min_level) start,
        round(case when k.kind = 'oddity' then t.value * 3 * (1 + t.min_level / 10.0) else t.value * 4 * (1 + t.min_level / 20.0) end * public.rarity_price_mult(t.rarity) * public.price_scale(t.min_level))::float before,
        public.junk_pay(jsonb_populate_record(null::public.inventory, jsonb_build_object('item_id', t.id, 'rarity', t.rarity, 'quality', 'normal', 'quality_mult', 1, 'bonus', '{}'::jsonb)), t) pays,
        (select sum(x.value * q.value::int) from jsonb_each_text(public.dismantle_yield(null::public.inventory, t)) q join public.resources x on x.id = q.key)::float parts
      from public.item_templates t cross join (values ('oddity'), ('find')) k(kind)
     where t.base_id is null and t.min_level <= 70 and t.slot not in ('tome', 'mount', 'arrows') and (k.kind = 'oddity') = (t.id like 'junk\\_%')`);
  assert.ok(rows.length > 3000, `${rows.length} pieces`);
  for (const r of rows) {
    const hours = HOURS[r.rarity] * (r.kind === 'oddity' ? 1.5 : 1);
    assert.ok(r.price <= Math.max(10, Math.min(r.before, Math.max(3.4 * r.value, hours * r.hour))) + 1, `${r.id}: ${r.price} gold is more than ${hours} hours of ${r.hour}`);
    assert.ok(r.price >= Math.min(r.before, 3.4 * r.value) - 1, `${r.id}: ${r.price} for a value of ${r.value}`);
    assert.ok(r.start <= r.price || r.price < 10, `${r.id}: starts at ${r.start} of ${r.price}`);
    assert.ok(r.start > r.pays, `${r.id}: starts at ${r.start}, the dealer pays ${r.pays}`);
    if (r.lv >= 5) assert.ok(r.start > (r.parts ?? 0), `${r.id}: starts at ${r.start}, its parts are worth ${r.parts}`);
  }
  // a hero of its level can afford a good piece: at most ten hours for a legendary, unless it is worth more
  const dear = rows.filter((r) => r.rarity === 'legendary' && r.price > 10.1 * r.hour && r.price > 3.5 * r.value && r.kind === 'find');
  assert.deepEqual(dear, []);
});

test('plain armour of levels 6 to 36 comes in all four kinds, each fitting its set and its level', async () => {
  const rows = await sql(`select n.*, m.value mvalue, m.min_level mlevel, m.rarity mrarity, m.prof_level mprof, m.res_capacity mcap
      from public.item_templates n join public.item_templates m on m.id = substring(n.id from '^[a-z]+_t[2-7]') where n.id ~ '^(head|shoulders|hands|legs|feet)_t[2-7]_(heavy|light|robe)$'`);
  assert.equal(rows.length, 90);
  const by = Object.fromEntries(rows.map((r) => [r.id, r]));
  for (const t of [2, 3, 4, 5, 6, 7]) for (const k of KINDS) {
    const set = SLOTS.map((s) => by[`${s}_t${t}_${k}`]);
    for (const x of set) {
      assert.deepEqual([x.value, x.min_level, x.rarity, x.prof_level], [x.mvalue, x.mlevel, x.mrarity, x.mprof], `${x.id} is worth its medium sister`);
      assert.deepEqual([x.armor_type, x.prof], { heavy: ['heavy', 'heavy_armor'], light: ['light', 'light_armor'], robe: ['robe', 'robes'] }[k], x.id);
      assert.deepEqual([x.req_str, x.req_dex, x.req_agi, x.req_int], [set[2].req_str, set[2].req_dex, set[2].req_agi, set[2].req_int], `${x.id} asks what its set asks`);
      const main = { heavy: x.str + x.vit, light: x.dex + x.agi, robe: x.intellect + x.spirit }[k];
      assert.ok(main >= 1 && main >= 0.6 * (x.str + x.dex + x.agi + x.intellect + x.spirit + x.vit + x.resolve), `${x.id} helps those who wear ${k}`);
    }
    // heavy armour is the thickest, robes the thinnest, as everywhere
    if (k !== 'heavy') for (const s of SLOTS) assert.ok(by[`${s}_t${t}_heavy`].def > by[`${s}_t${t}_${k}`].def, `${s} ${t} ${k}`);
  }
});

test('their names are their own, say nothing of another material, and are in Ukrainian', async () => {
  const words = Function(`return ${/WORDS: Record<string, string\[\]> = (\{[\s\S]*?\n\});/.exec(src('shapesdata.ts'))[1]}`)();
  const s = src('temper.ts'), a = s.indexOf('const WOODEN ='), fn = s.indexOf('export function bodyFamily'), b = s.indexOf('\n}\n', fn) + 3;
  const bodyFamily = Function(stripTypeScriptTypes(s.slice(a, b)).replace(/export /g, '') + '\nreturn bodyFamily;')();
  const OF = { ingot: ['metal', 'plate', 'tool'], plank: ['wood'], leather: ['hide'], cloth: ['cloth'], cutgem: ['gem'] };
  const spoken = (name) => Object.entries(OF).flatMap(([fam, mats]) => mats.flatMap((m) => words[m].flatMap((w) => (new RegExp(`(^|[^\\w])${w}(?!\\w)`, 'i').test(name) ? [fam] : []))));
  const rows = await sql(`select t.*, (select count(*)::int from public.item_templates o where lower(o.name) = lower(t.name)) same
      from public.item_templates t where t.id ~ '^(head|shoulders|hands|legs|feet)_t[2-7]_(heavy|light|robe)$'`);
  assert.equal(rows.length, 90);
  // the test database has no Ukrainian; its words come with the migration
  const dir = new URL('../../supabase/migrations/', import.meta.url);
  const lines = readFileSync(new URL(readdirSync(dir).find((f) => f.endsWith('_fair_scales.sql')), dir), 'utf8');
  for (const t of rows) {
    const en = t.name.replaceAll("'", "''"), at = lines.indexOf(`\n  ('${en}', '`);
    t.ua = at < 0 ? '' : lines.slice(at + en.length + 9, lines.indexOf(`', '${en}')`, at));
    assert.equal(t.same, 1, `${t.name} is the name of one piece`);
    for (const fam of spoken(t.name)) assert.equal(fam, bodyFamily(t), `${t.name} is made of ${bodyFamily(t)}`);
    assert.match(t.ua, /^[А-ЩЬЮЯЄІЇҐ][А-ЩЬЮЯЄІЇҐа-щьюяєіїґ’' -]+$/, `${t.name}: ${t.ua}`);
  }
  assert.equal(new Set(rows.map((r) => r.ua)).size, 90, 'no two share a Ukrainian name');
});

test('every place drops as many plain pieces as ever, now of all kinds, and each of them lies in many places', async () => {
  const lines = await sql(`select l.zone_id, l.item_id, l.chance::float chance, z.min_level, coalesce(t.armor_type, '') kind from public.zone_loot l join public.item_templates t on t.id = l.item_id
      join public.zones z on z.id = l.zone_id where l.item_id ~ '^(head|shoulders|hands|legs|feet)_t[2-7](_|$)'`);
  const places = {}, sets = {};
  for (const l of lines) {
    const [, slot, tier] = /^([a-z]+)_t(\d)/.exec(l.item_id);
    (places[l.item_id] ??= new Set()).add(l.zone_id);
    const set = (sets[l.zone_id + ' ' + tier] ??= { slots: [], kinds: new Set() });
    set.slots.push(slot); set.kinds.add(l.kind);
  }
  for (const t of [2, 3, 4, 5, 6, 7]) for (const s of SLOTS) for (const k of ['', '_heavy', '_light', '_robe'])
    assert.ok((places[`${s}_t${t}${k}`]?.size ?? 0) >= 5, `${s}_t${t}${k} lies in ${places[`${s}_t${t}${k}`]?.size ?? 0} places`);
  for (const [where, set] of Object.entries(sets)) {
    assert.equal(new Set(set.slots).size, set.slots.length, `${where}: one piece for every part of the body`);
    assert.ok(set.kinds.size >= Math.min(4, set.slots.length - (set.slots.length < 5 ? 1 : 0)), `${where}: ${set.slots} of ${[...set.kinds]}`);
  }
});

test('the medium pieces that heroes already own keep their numbers', async () => {
  const old = await sql(`select id, name, value::int as value, def, min_level lv, str, dex, vit, req_str, req_agi, armor_type kind from public.item_templates where id in ('head_t2', 'legs_t4', 'shoulders_t7') order by id`);
  assert.deepEqual(old, [
    { id: 'head_t2', name: 'Boiled Hide Cap', value: 21, def: 3, lv: 6, str: 0, dex: 0, vit: 1, req_str: 2, req_agi: 2, kind: 'medium' },
    { id: 'legs_t4', name: 'Fenwalker Greaves', value: 160, def: 13, lv: 18, str: 0, dex: 1, vit: 3, req_str: 8, req_agi: 8, kind: 'medium' },
    { id: 'shoulders_t7', name: 'Throne-root Pauldrons', value: 741, def: 17, lv: 36, str: 9, dex: 1, vit: 3, req_str: 15, req_agi: 15, kind: 'medium' },
  ]);
  assert.equal(await one(`select count(*)::int from public.item_templates where id ~ '^(head|shoulders|hands|legs|feet)_t[1-7]$' and armor_type = 'medium' and prof = 'medium_armor'`), 35);
});

test('the client tells how hard the machines of a Siegewright hit', async () => {
  const says = Number(/SIEGE_MACHINES = ([\d.]+);/.exec(src('skillfacts.ts'))[1]);
  assert.equal(says, 1 + Number(await one(`select public.ct('mach_siege')`)));
  assert.equal(says, 2.5);
  assert.match(src('classmech.ts'), /machines hit two and a half times as hard as those of other Artificers/);
});
