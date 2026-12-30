// The six hearts (0285): rare finds of the lands without a tier. Every blow of a weapon with one also lands its element (0381), armor resists it.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { clime, useDb, Player, sql } from './helpers.mjs';

useDb();

const one = async (q, v = []) => Object.values((await sql(q, v))[0] ?? { x: null })[0];
const stock = (p, res, n) => sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, $2, $3) on conflict (character_id, resource_id) do update set qty = excluded.qty`, [p.heroId, res, n]);
const res = async (p, id) => Number(await one(`select coalesce(sum(qty), 0) q from public.character_resources where character_id = $1 and resource_id = $2`, [p.heroId, id]));
const prof = (p, id, lvl) => sql(`insert into public.character_proficiencies (character_id, prof_id, xp) values ($1, $2, public.prof_xp_for($3)) on conflict (character_id, prof_id) do update set xp = excluded.xp`, [p.heroId, id, lvl]);
const near = (a, b, m = '') => assert.ok(Math.abs(Number(a) - b) < 1e-6, `${m} ${a} is not ${b}`);
/** One kind of weather over every open land that can have it. */
async function weather(id) {
  await clime({ on: true, night: false });
  await sql(`update public.weather_kinds set weight = case when id = $1 then 1 else 0 end, terrain_w = '{}', season_w = '{}' where true`, [id]);
}
const HEARTS = ['fire', 'frost', 'lightning', 'poison', 'shadow', 'arcane'];
/** A hero at a workshop of Hearthmoor with every skill, a purse and ten of each heart. */
async function smith(name, { station = 'melee', level = 60 } = {}) {
  const p = await Player.create(name);
  const spot = await one(`select id from public.city_spots where station = $1 and city = 'hearthmoor' limit 1`, [station]);
  await sql(`update public.characters set level = $2, class = 'warden', role = (select role from public.subclasses where class = 'warden' order by role limit 1), gold = 1000000, str = 400, dex = 400, agi = 400, vit = 60, city_spot = $3 where id = $1`, [p.heroId, level, spot]);
  for (const t of ['smithing', 'woodworking', 'leatherworking', 'tailoring', 'gemcutting', 'enchanting']) await prof(p, t, 100);
  for (const { id } of await sql(`select id from public.resources where kind in ('ingot', 'plank', 'leather', 'cloth')`)) await stock(p, id, 100);
  for (const e of HEARTS) await stock(p, `heart_${e}`, 10);
  return p;
}
async function piece(p, item, { bonus = {}, worn = null, heart = null } = {}) {
  const id = Number(await one(`insert into public.inventory (character_id, item_id, rarity, quality_mult, bonus, equip_slot, equipped, durability, max_durability, heart) values ($1, $2, 'common', 1, $3, $4::text, $4::text is not null, 60, 60, $5) returning id`, [p.heroId, item, JSON.stringify(bonus), worn, heart]));
  if (heart) await sql(`select public.heart_sync($1)`, [id]);
  return id;
}
const row = async (id) => (await sql(`select * from public.inventory where id = $1`, [id]))[0];
const finish = async (p) => {
  await sql(`update public.characters set action_started_at = now() - interval '2 days', action_ends_at = now() - interval '1 second' where id = $1`, [p.heroId]);
  await sql(`select public.craft_finish($1)`, [p.heroId]);
  return p.hero();
};
const BIG = 100000000;

test('the client knows the same hearts, with the same lands, weather, words and numbers', async () => {
  const src = readFileSync(new URL('../../src/lib/hearts.ts', import.meta.url), 'utf8');
  const client = [...src.matchAll(/^ {2}(\{ id: 'heart_\w+', .*\}),$/gm)].map((m) => Function(`return ${m[1]}`)());
  const server = await sql(`select h.id, h.element, r.name, public.heart_word(h.id) word, h.lands, h.weather from public.hearts h join public.resources r on r.id = h.id order by r.sort`);
  assert.deepEqual(client.map(({ id, element, name, word, lands, weather }) => ({ id, element, name, word, lands, weather })), server);
  const n = (k) => JSON.parse(new RegExp(`${k} = (\\[[\\d., ]+\\])`).exec(src)[1]);
  const pows = JSON.parse(/TIER_POW = (\[[\d., ]+\])/.exec(readFileSync(new URL('../../src/lib/types.ts', import.meta.url), 'utf8'))[1]);
  const at = ([lo, hi], t, x) => Math.round((lo + ((hi - lo) * (pows[t - 1] - 1)) / 9) * x * 10000) / 10000;
  for (const [id, x] of [['shop_slash2_9', 1], ['shop_slash1_9', 0.6]]) near((await one(`select public.heart_line('heart_frost', t) from public.item_templates t where id = $1`, [id]))['strike:frost'], at(n('STRIKE'), await one(`select public.level_tier(min_level) from public.item_templates where id = $1`, [id]), x), id);
  for (const [id, x] of [['shop_heavy_chest_18', 1], ['shop_heavy_head_18', 0.5]]) {
    const l = await one(`select public.heart_line('heart_fire', t) from public.item_templates t where id = $1`, [id]);
    near(l.res_fire, at(n('RESIST'), 18, x), id); near(l.dmg_fire, at(n('FEED'), 18, x), id);
  }
});

test('every land but the meadows has one heart, and the open sea has pearls', async () => {
  const rows = await sql(`select r.terrain, (select count(*)::int from public.hearts h where r.terrain = any (h.lands)) n from (select distinct terrain from public.regions) r`);
  for (const r of rows) assert.equal(r.n, r.terrain === 'meadow' ? 0 : 1, r.terrain);
  assert.equal(await one(`select (public.heart_of(z)).id from public.zones z where z.id like 'sea\\_%' limit 1`), 'heart_shadow');
  const kinds = new Set((await sql(`select id from public.weather_kinds`)).map((x) => x.id));
  for (const { weather: w } of await sql(`select weather from public.hearts`)) for (const x of w) assert.ok(kinds.has(x), x);
});

test('gathering finds the heart of the land, about one in 40 finds, twice as often in its own weather, and no more for a faster hand', async () => {
  const p = await Player.create('Gatherer');
  const zone = await one(`select z.id from public.zones z join public.regions r on r.id = z.region where r.terrain = 'ice' and z.gather is not null and z.dungeon is null limit 1`);
  const found = async (secs, n = 8000) => {
    await stock(p, 'heart_frost', 0);
    await sql(`update public.characters set level = 70, str = 100000 where id = $1`, [p.heroId]);
    const r = await one(`select public.heart_gather($1, z, $3, $4, '{"ore_1": 5}'::jsonb) from public.zones z where z.id = $2`, [p.heroId, zone, n, secs]);
    assert.equal(r.ore_1, 5);
    assert.equal(r.heart_frost, await res(p, 'heart_frost'));
    return r.heart_frost;
  };
  await weather('clear');
  const usual = await found(20), quick = await found(4);
  await weather('snow');
  const snow = await found(20);
  assert.ok(usual > 140 && usual < 260, `${usual} of 8000`);
  assert.ok(quick > 22 && quick < 75, `${quick} of 8000 at 4 seconds a try`);
  assert.ok(snow > 320 && snow < 480, `${snow} of 8000 in snow`);
  const [{ x }] = await sql(`select public.heart_gather($1, z, 5000, 20, '{}'::jsonb) x from public.zones z join public.regions r on r.id = z.region where r.terrain = 'meadow' limit 1`, [p.heroId]);
  assert.deepEqual(x, {}, 'nothing in the meadows');
});

test('a night of gathering brings a few of them, and the summary counts them', async () => {
  const p = await Player.create('Nightworker');
  await sql(`create or replace function public.site_ambush_secs() returns numeric language sql immutable as 'select 1000000000000::numeric'`);
  await sql(`update public.characters set level = 70, str = 5000 where id = $1`, [p.heroId]);
  const zone = await one(`select z.id from public.zones z join public.regions r on r.id = z.region where r.terrain in ('volcano', 'ash') and z.gather = 'mine' and r.open and public.zone_safe(z) and z.min_level <= 20 order by z.min_level, z.id limit 1`)
    ?? await one(`select z.id from public.zones z join public.regions r on r.id = z.region where r.terrain in ('volcano', 'ash') and z.gather = 'mine' and r.open order by z.min_level, z.id limit 1`);
  await prof(p, 'mining', 40);
  await p.moveTo(zone);
  await p.call('gather', { p_times: 0 });
  await sql(`update public.characters set action_started_at = now() - interval '11 hours', action_ends_at = now() - interval '10 hours', location = location where id = $1`, [p.heroId]);
  for (let i = 0; i < 6; i++) await sql('select public.gather_finish($1)', [p.heroId]);
  const h = await p.hero();
  const n = Number(h.gather_run?.res?.heart_fire ?? 0);
  assert.ok(n >= 3, JSON.stringify(h.gather_run));
  assert.equal(await res(p, 'heart_fire'), n);
});

test('monsters of the land carry it too: one in 100, bosses one in four, and hardly any far below the hero', async () => {
  await weather('clear');
  const p = await Player.create('Slayer');
  const m = async (kind) => one(`select m.id from public.monsters m join public.zones z on z.id = m.zone_id join public.regions r on r.id = z.region where r.terrain = 'storm' and m.kind = $1 and m.level between 40 and 60 and z.dungeon is null order by m.level, m.id limit 1`, [kind]);
  const kills = async (mid, n, kind, level) => {
    await sql(`update public.characters set level = $2, str = 100000 where id = $1`, [p.heroId, level]);
    await stock(p, 'heart_lightning', 0);
    const r = await one(`select public.spoils_take($1, $2, 'physical', 5, $3, $4)`, [p.heroId, mid, kind, n]);
    const got = r.find((x) => x.id === 'heart_lightning')?.n ?? 0;
    assert.equal(await res(p, 'heart_lightning'), got);
    return got;
  };
  const a = await kills(await m('normal'), 4000, 'normal', 50), b = await kills(await m('boss'), 400, 'boss', 50);
  assert.ok(a > 18 && a < 68, `${a} of 4000`);
  assert.ok(b > 65 && b < 140, `${b} of 400`);
  const weak = await one(`select m.id from public.monsters m join public.zones z on z.id = m.zone_id join public.regions r on r.id = z.region where r.terrain = 'highland' and m.level <= 12 and m.kind = 'normal' limit 1`);
  assert.ok((await kills(weak, 4000, 'normal', 70)) < 0.6 * 40, 'far below the hero');
});

test('a finished piece takes a heart at any of the three benches: name, line, fee; a new one takes the place of the old', async () => {
  const p = await smith('Setter');
  const id = await piece(p, 'shop_slash2_6', { bonus: { crit: 0.02 } });
  const fee = Number(await one(`select public.temper_fee(t) from public.item_templates t where id = 'shop_slash2_6'`));
  assert.equal(await p.call('heart_item', { p_inv: id, p_heart: 'heart_frost', p_station: 'melee' }), 'Rime');
  let i = await row(id);
  const v = i.heart_bonus['strike:frost'];
  assert.deepEqual(i.bonus, { crit: 0.02, 'strike:frost': v });
  assert.equal(await one(`select public.inv_name(i, t) from public.inventory i join public.item_templates t on t.id = i.item_id where i.id = $1`, [id]), `${await one(`select name from public.item_templates where id = 'shop_slash2_6'`)} of Rime`);
  assert.equal(await res(p, 'heart_frost'), 9);
  assert.equal(Number((await p.hero()).gold), 1000000 - fee);
  await p.call('heart_item', { p_inv: id, p_heart: 'heart_shadow', p_station: 'melee' });
  i = await row(id);
  assert.deepEqual(i.bonus, { crit: 0.02, 'strike:shadow': v });
  assert.equal(i.heart, 'heart_shadow');
  assert.equal(await res(p, 'heart_frost'), 9, 'the old one is lost');
  const xp = Number(await one(`select xp from public.character_proficiencies where character_id = $1 and prof_id = 'enchanting'`, [p.heroId]));
  assert.ok(xp > 0, 'it teaches Enchanting');
  // A temper and a heart live side by side, and "Crown of Thorns" goes on with "and".
  await p.call('temper_item', { p_inv: id, p_temper: 'ingot_5', p_station: 'melee' });
  i = await row(id);
  near(i.bonus.crit, 0.02 + i.temper_bonus.crit); near(i.bonus['strike:shadow'], v);
  assert.match(await one(`select public.inv_name(i, t) from public.inventory i join public.item_templates t on t.id = i.item_id where i.id = $1`, [id]), /^True .* of Night$/);
  const of = await one(`select t.id from public.item_templates t where t.name like '% of %' and t.slot = 'weapon' and t.wtype is not null limit 1`);
  const x = await piece(p, of, { heart: 'heart_arcane' });
  assert.match(await one(`select public.inv_name(i, t) from public.inventory i join public.item_templates t on t.id = i.item_id where i.id = $1`, [x]), / of .* and Prisms$/);
});

test('each refusal has its reason and takes nothing', async () => {
  const p = await smith('Refused');
  const id = await piece(p, 'shop_slash2_6'), belt = await piece(p, await one(`select id from public.item_templates where slot = 'belt' limit 1`)), ring = await piece(p, 'craft_swift_6');
  const no = async (args, k) => assert.rejects(p.call('heart_item', args), (e) => { assert.match(JSON.stringify([e.message, e.detail ?? e.details ?? '']), k); return true; });
  await no({ p_inv: belt, p_heart: 'heart_fire', p_station: 'melee' }, /takes no heart/);
  // v0.38.3: jewelry has its own workshop, and the others have nothing to do with it.
  await no({ p_inv: ring, p_heart: 'heart_fire', p_station: 'melee' }, /Jewelry Workshop|workshop/i);
  await no({ p_inv: id, p_heart: 'heart_fire', p_station: 'jewelry' }, /workshop/i);
  await no({ p_inv: id, p_heart: 'ingot_1', p_station: 'melee' }, /takes no heart/);
  await no({ p_inv: id, p_heart: 'heart_fire', p_station: 'general' }, /No workshop/);
  await stock(p, 'heart_fire', 0);
  await no({ p_inv: id, p_heart: 'heart_fire', p_station: 'melee' }, /You need 1 × Live Coal \(you have 0\)/);
  await sql(`update public.characters set gold = 1 where id = $1`, [p.heroId]);
  await no({ p_inv: id, p_heart: 'heart_frost', p_station: 'melee' }, /asks \d+ gold/);
  await sql(`update public.characters set gold = 10000 where id = $1`, [p.heroId]);
  await p.call('heart_item', { p_inv: id, p_heart: 'heart_frost', p_station: 'melee' });
  await no({ p_inv: id, p_heart: 'heart_frost', p_station: 'melee' }, /has that heart already/);
  assert.equal(await res(p, 'heart_frost'), 9);
});

test('a heart goes in while the piece is made: one for each that comes out, together with a temper', async () => {
  const p = await smith('Maker');
  await p.call('craft_start', { p_recipe: 'r_shop_slash2_3', p_times: 4, p_temper: 'ingot_2', p_heart: 'heart_fire' });
  assert.equal((await p.hero()).craft_job.heart, 'heart_fire');
  const h = await finish(p), l = h.craft_last;
  assert.equal(l.heart, 'heart_fire');
  const made = await sql(`select * from public.inventory where character_id = $1 and item_id = 'shop_slash2_3'`, [p.heroId]);
  assert.equal(made.length, Number(l.units));
  assert.equal(await res(p, 'heart_fire'), 10 - made.filter((x) => x.heart).length);
  assert.ok(made.length > 0 && made.every((x) => x.heart === 'heart_fire' && x.temper === 'ingot_2' && x.bonus['strike:fire'] >= 0.04));
  // Not enough for every piece, or a thing that takes none: refused. The next job has no heart by itself.
  await assert.rejects(p.call('craft_start', { p_recipe: 'r_shop_slash2_3', p_times: 20, p_heart: 'heart_arcane' }), /You need 20 × Prism Splinter \(you have 10\)/);
  await p.call('craft_start', { p_recipe: 'r_shop_slash2_3', p_times: 1 });
  assert.equal((await finish(p)).craft_last.heart, null);
  const w = await smith('Weaver', { station: 'arcane' });
  await stock(w, 'rag_1', 50);
  await assert.rejects(w.call('craft_start', { p_recipe: 'r_cloth_1', p_times: 1, p_heart: 'heart_arcane' }), /takes no heart/);
});

/** A hero with this weapon and a monster that neither dies nor hits back; every blow is one battle_hit. */
async function duel(name, item, heart, { dmg = 'physical', mres = {} } = {}) {
  const p = await smith(name);
  await sql(`update public.inventory set equipped = false, equip_slot = null where character_id = $1`, [p.heroId]);
  await piece(p, item, { worn: 'hand1', heart });
  await p.moveTo('mossy_hollow');
  await p.call('start_fight', { p_monster: 'bramble_wolf' });
  await sql(`update public.battles set monster_hp = $2, monster_max_hp = $2, m_state = '{}', m_res = $3, variant = null where character_id = $1 and status = 'active'`, [p.heroId, BIG, JSON.stringify(mres)]);
  await sql(`create or replace function pg_temp.blows(p_cid uuid, n int, p_open boolean) returns table (total bigint, plain bigint, hits int, flares int, opened int, st jsonb) language plpgsql as $f$
    declare b public.battles; k int; h0 int; h1 int; o int; begin
      select * into b from public.battles where character_id = p_cid and status = 'active';
      total := 0; plain := 0; hits := 0; flares := 0; opened := 0;
      for k in 1 .. n loop
        b.log := '[]'; if not p_open then b.m_state := b.m_state - 'cs'; end if; h0 := b.monster_hp;
        b := public.battle_hit(b, 1, false, 'You hit', '${dmg}');
        total := total + h0 - b.monster_hp;
        plain := plain + coalesce((select sum((e -> 'p' ->> 1)::int) from jsonb_array_elements(b.log) e where e ->> 'k' = 'l_hit'), 0);
        hits := hits + (select count(*) from jsonb_array_elements(b.log) e where e ->> 'k' = 'l_hit');
        flares := flares + (select count(*) from jsonb_array_elements(b.log) e where e ->> 'k' in ('l_heart', 'l_heart_opens'));
        opened := opened + (select count(*) from jsonb_array_elements(b.log) e where e ->> 'k' = 'l_heart_opens');
        b.monster_hp := b.monster_max_hp;
      end loop; st := b.m_state -> 'cs'; return next; end $f$`);
  return { p, blows: async (n = 3000, open = false) => (await sql(`select total::float, plain::float, hits, flares, opened, st from pg_temp.blows($1, $2, $3)`, [p.heroId, n, open]))[0] };
}

const lineOf = async (heart) => Number(Object.values(await one(`select public.heart_line($1, t) from public.item_templates t where id = 'shop_slash2_9'`, [heart]))[0]);
const share = (v, want, m = '') => assert.ok(Math.abs(v - want) < 0.1 * want, `${m} ${v}, expected about ${want}`);

test('every blow of a weapon with a heart deals a part of its damage again with the element, and one in five leaves the foe open', async () => {
  await weather('clear');
  const { blows } = await duel('Frostblade', 'shop_slash2_9', 'heart_frost');
  const r = await blows();
  const v = await lineOf('heart_frost');
  assert.equal(r.flares, r.hits, 'no chance about it');
  share(r.total / r.plain - 1, v, 'the part');
  assert.ok(r.opened > 0.16 * r.hits && r.opened < 0.24 * r.hits, `${r.opened} of ${r.hits} opened`);
  const held = await blows(400, true);
  assert.ok(held.st.chilled && Object.keys(held.st).length === 1, JSON.stringify(held.st));
  assert.ok(held.opened <= 2, 'an open state is left as it is');
});

test('its element meets the resistance of the foe, and a plain weapon does nothing new', async () => {
  await weather('clear');
  const v = await lineOf('heart_fire');
  const a = await (await duel('Emberblade', 'shop_slash2_9', 'heart_fire', { mres: { fire: 0.9 } })).blows(), b = await (await duel('Plainblade', 'shop_slash2_9', null)).blows(500);
  share(a.total / a.plain - 1, 0.1 * v, 'nine tenths resisted');
  assert.equal(b.flares, 0); assert.equal(b.total, b.plain);
});

test('in its own weather a heart deals twice as much and opens twice as often, but not underground', async () => {
  await weather('storm');
  const { p, blows } = await duel('Stormblade', 'shop_slash2_9', 'heart_lightning');
  const r = await blows(2000);
  assert.equal(r.flares, r.hits);
  share(r.total / r.plain - 1, 2 * await lineOf('heart_lightning'), 'in a storm');
  assert.ok(r.opened > 0.35 * r.hits && r.opened < 0.45 * r.hits, `${r.opened} of ${r.hits} opened in a storm`);
  const cave = await one(`select z.id from public.zones z where z.dungeon is not null limit 1`);
  await sql(`update public.characters set location = $2 where id = $1`, [p.heroId, cave]);
  assert.deepEqual(await one(`select public.heart_sky($1, '{"strike:lightning": 0.06}')`, [p.heroId]), {});
});

test('Strike It Out of the skill tree (strike:dmg) is no heart and gets no blow of its own', async () => {
  await weather('clear');
  const { p, blows } = await duel('Redpencil', 'shop_slash2_9', 'heart_fire');
  await sql(`update public.battles set hero = jsonb_set(hero, '{web,w,strike:dmg}', '0.5') where character_id = $1 and status = 'active'`, [p.heroId]);
  const r = await blows(300);
  assert.equal(r.flares, r.hits);
  share(r.total / r.plain - 1, await lineOf('heart_fire'));
});

/** A duel in the ring between a hero with a heart of night in the weapon and one who never falls. `set` changes the defender. */
async function ring(name, set = {}) {
  const a = await smith(`${name}A`), c = await smith(`${name}B`);
  await sql(`update public.inventory set equipped = false, equip_slot = null where character_id = $1`, [a.heroId]);
  await piece(a, 'shop_slash2_9', { worn: 'hand1', heart: 'heart_shadow' });
  const [{ f }] = await sql(`select jsonb_build_array(public.pvp_fighter_live($1, 'a'), public.pvp_fighter_live($2, 'b')) f`, [a.heroId, c.heroId]);
  Object.assign(f[1], { hp: BIG, max: BIG, dodge: 0, block: 0, def: 0, shield: 0, res: {}, cm: null }, set);
  const [{ id }] = await sql(`insert into public.pvp_fights (location, challenger, target, side_a, side_b, kind, stake, status, live, started_at, state, log)
      values ('hearthmoor', $1, $2, array[$1]::uuid[], array[$2]::uuid[], 'duel', 0, 'active', true, now(), $3, '[]') returning id`,
    [a.heroId, c.heroId, JSON.stringify({ f, order: [0, 1], pos: 0, round: 2, dist: 1, actor: 0 })]);
  const dmg = (log, re) => log.map((l) => re.exec(l.x)?.[1]).filter(Boolean).map(Number);
  /** One blow from the same start every time: what the blow did, what the heart did, and the state after it. */
  return async () => {
    const [{ st, log }] = await sql(`select (x).state st, (x).log log from (select public.pvp_hit(p, 0, 1, 1, false, 'Duelist hits', 'physical', false) x from public.pvp_fights p where id = $1) q`, [id]);
    return { st, blow: dmg(log, /^Duelist hits .* for (\d+)/), heart: dmg(log, /^Night Pearl strikes .* for (\d+)/) };
  };
}

test('the ring: the heart lands with every blow that lands, is not dodged apart from it, and leaves the foe open one time in five', async () => {
  await weather('clear');
  const hit = await ring('Duel', { dodge: 0.4 });
  let landed = 0, dodged = 0, opened = 0;
  for (let i = 0; i < 100; i++) {
    const { st, blow, heart } = await hit();
    assert.equal(heart.length, blow.length, 'both or neither');
    if (!blow.length) { dodged++; continue; }
    landed++;
    assert.equal(st.f[0].hsh, null, 'the mark is taken off again');
    if (st.f[1].cs?.cursed) opened++;
  }
  assert.ok(dodged > 3 && landed > 40, `${landed} landed, ${dodged} dodged`);
  assert.ok(opened > 0.08 * landed && opened < 0.35 * landed, `${opened} of ${landed} opened`);
});

test('the ring: the flat defense counts only for the share of the blow that the heart is', async () => {
  await weather('clear');
  const mean = async (hit) => { let n = 0; for (let i = 0; i < 40; i++) n += (await hit()).heart[0]; return n / 40; };
  const bare = await ring('Bare');
  // the defense that would take half of a whole blow of this striker (the ring scales both)
  const { st, blow } = await bare();
  const scale = Number(await one(`select public.pvp_scale_vs($1::jsonb, $2::jsonb)`, [JSON.stringify(st.f[0]), JSON.stringify(st.f[1])]));
  const a = await mean(bare), b = await mean(await ring('Mail', { def: 2 * blow[0] / scale }));
  assert.ok(a > 5 && b > 0.35 * a && b < 0.65 * a, `${a} without defense, ${b} with`);
});

test("the ring: the heart is not a second blow for the other hero's Grit", async () => {
  await weather('clear');
  const hit = await ring('Grit', { cm: { k: 'grit', n: 0 } });
  const { st, heart } = await hit();
  assert.equal(heart.length, 1);
  assert.equal(st.f[1].cm.n, 1);
});

test('armor with a heart resists the element and feeds blows of it', async () => {
  const p = await smith('Armored');
  await sql(`update public.inventory set equipped = false, equip_slot = null where character_id = $1`, [p.heroId]);
  const sheet = () => one(`select jsonb_build_object('res', to_jsonb(s) -> 'res', 'el', public.web_dmg($1) -> 'el') from public.char_stats($1) s`, [p.heroId]);
  const id = await piece(p, 'shop_heavy_chest_9', { worn: 'chest' });
  await sql(`select public.stats_forget()`);
  const a = await sheet();
  await p.call('heart_item', { p_inv: id, p_heart: 'heart_poison', p_station: 'melee' });
  await sql(`select public.stats_forget()`);
  const b = await sheet(), line = (await row(id)).heart_bonus;
  assert.ok(b.res.poison > a.res.poison + 0.04, `${a.res.poison} -> ${b.res.poison}`);
  assert.equal(b.res.fire, a.res.fire);
  near(b.el.poison - a.el.poison, line.dmg_poison); near(b.el.fire, a.el.fire);
});

test('a piece from a boss has a heart one time in four: of the boss, or of its land', async () => {
  const p = await smith('Raider');
  const go = async (mid, n = 240) => {
    const ids = (await sql(`insert into public.inventory (character_id, item_id, rarity, quality_mult, bonus) select $1, 'shop_slash2_9', 'common', 1, '{}' from generate_series(1, $2::int) returning id`, [p.heroId, n])).map((x) => x.id);
    await sql(`select public.heart_luck(id, $2) from public.inventory where id = any ($1::bigint[])`, [ids, mid]);
    return (await sql(`select heart, count(*)::int n from public.inventory where id = any ($1::bigint[]) group by 1`, [ids])).reduce((a, x) => ({ ...a, [x.heart ?? 'none']: x.n }), {});
  };
  const fire = await go(await one(`select id from public.monsters where kind = 'boss' and dmg_type = 'fire' limit 1`));
  assert.deepEqual(Object.keys(fire).sort(), ['heart_fire', 'none']);
  assert.ok(fire.heart_fire > 35 && fire.heart_fire < 90, JSON.stringify(fire));
  const land = await go(await one(`select m.id from public.monsters m join public.zones z on z.id = m.zone_id join public.regions r on r.id = z.region where m.kind = 'boss' and coalesce(m.dmg_type, 'physical') = 'physical' and r.terrain = 'fen' limit 1`), 60);
  assert.ok(land.heart_poison > 3, JSON.stringify(land));
  // The whole way: a boss that falls and drops its piece. Belts stay plain.
  const belt = await piece(p, await one(`select id from public.item_templates where slot = 'belt' limit 1`));
  for (let i = 0; i < 12; i++) await sql(`select public.heart_luck($1, (select id from public.monsters where kind = 'boss' and dmg_type = 'fire' limit 1))`, [belt]);
  assert.equal((await row(belt)).heart, null);
  const [boss] = await sql(`select m.id, z.id zone from public.monsters m join public.zones z on z.id = m.zone_id where m.kind = 'boss' and m.dmg_type = 'fire' and z.dungeon is null and exists (select 1 from public.monster_loot l join public.item_templates t on t.id = l.item_id where l.monster_id = m.id and l.chance is null and public.temper_family(t) is not null) limit 1`);
  await sql(`delete from public.inventory where character_id = $1`, [p.heroId]);
  let n = 0;
  for (let i = 0; i < 25 && !n; i++) {
    const id = await one(`select (public.battle_new($1, $2, 'manual', now(), true)).id`, [p.heroId, boss.id]);
    await sql(`select public.battle_conclude(b) from (select (jsonb_populate_record(b, '{"status": "won"}')).* from public.battles b where id = $1) b`, [id]);
    n = Number(await one(`select count(*) from public.inventory where character_id = $1 and heart is not null and item_id <> 'shop_slash2_9'`, [p.heroId]));
  }
  assert.ok(n > 0, 'a boss dropped a piece with a heart');
});

test('taking a piece apart saves its heart half the time; auto-dismantle leaves it alone; its price stays', async () => {
  const p = await smith('Breaker');
  await sql(`update public.characters set str = 100000 where id = $1`, [p.heroId]);
  const before = Number(await one(`select public.inv_value(i, t) from public.inventory i join public.item_templates t on t.id = i.item_id where i.id = $1`, [await piece(p, 'shop_slash2_6', { bonus: { crit: 0.02 } })]));
  const x = await piece(p, 'shop_slash2_6', { bonus: { crit: 0.02 }, heart: 'heart_fire' });
  assert.equal(Number(await one(`select public.inv_value(i, t) from public.inventory i join public.item_templates t on t.id = i.item_id where i.id = $1`, [x])), before);
  // the Junk Dealer pays the same for a hero's own work, too
  const pays = async (id) => Number(await one(`select public.junk_pay(i, t) from (select (jsonb_populate_record(i, '{"maker": "Breaker"}')).* from public.inventory i where i.id = $1) i join public.item_templates t on t.id = i.item_id`, [id]));
  assert.equal(await pays(await piece(p, 'shop_robe_chest_9', { heart: 'heart_fire' })), await pays(await piece(p, 'shop_robe_chest_9')));
  assert.deepEqual(await one(`select public.auto_salvage_check($1, i, '{"on": true, "max_rarity": "mythical"}') from public.inventory i where id = $2`, [p.heroId, x]), { keep: 'hearted' });
  await stock(p, 'heart_fire', 0);
  for (let i = 0; i < 60; i++) await sql(`select public.dismantle_core($1, $2, true)`, [p.heroId, await piece(p, 'shop_slash2_6', { heart: 'heart_fire' })]);
  const back = await res(p, 'heart_fire');
  assert.ok(back > 15 && back < 45, `${back} of 60`);
});

test('everybody who sees the piece sees the heart, and it survives a sale', async () => {
  const p = await smith('Shown'), q = await smith('Buyer');
  const id = await piece(p, 'shop_slash2_6', { heart: 'heart_arcane' });
  const mine = (await p.call('get_my_state')).inventory.find((x) => Number(x.id) === id);
  assert.equal(mine.heart, 'heart_arcane'); assert.ok(mine.heart_bonus['strike:arcane'] > 0); assert.match(mine.name, / of Prisms$/);
  const tr = await one(`select public.trade_item_json(i) from public.inventory i where id = $1`, [id]);
  assert.equal(tr.heart, 'heart_arcane');
  const cols = (await sql(`select column_name c from information_schema.columns where table_name = 'inventory' and table_schema = 'public'`)).map((x) => x.c);
  assert.ok(cols.includes('heart') && cols.includes('heart_bonus'));
  assert.ok(q.heroId);
});

test('v0.38.3: hearts in jewelry: a ring feeds the blows, a necklace resists, an artifact does a little of both', async () => {
  const p = await smith('Jewelheart', { station: 'jewelry' });
  await stock(p, 'heart_fire', 5);
  const src = readFileSync(new URL('../../src/lib/hearts.ts', import.meta.url), 'utf8');
  const n = (k) => JSON.parse(new RegExp(`${k} = (\\[[\\d., ]+\\])`).exec(src)[1]), part = Function(`return ${/JEWEL: Record<string, \[number, number\]> = (\{.*?\});/.exec(src)[1]}`)();
  const round = (x) => Math.round(x * 10000) / 10000;
  for (const [id, slot, worn] of [['craft_sage_18', 'ring', 'ring2'], ['craft_focus_18', 'necklace', 'necklace'], ['craft_lens_18', 'artifact', 'artifact']]) {
    const x = await piece(p, id, { worn });
    await p.call('heart_item', { p_inv: x, p_heart: 'heart_fire', p_station: 'jewelry' });
    const { heart, bonus } = await row(x), [r, d] = part[slot];
    assert.equal(heart, 'heart_fire');
    assert.deepEqual(Object.keys(bonus).sort(), [...(d ? ['dmg_fire'] : []), ...(r ? ['res_fire'] : [])]);
    if (r) near(bonus.res_fire, round((n('RESIST')[0] + (n('RESIST')[1] - n('RESIST')[0]) * 12 / 9) * r), id);
    if (d) near(bonus.dmg_fire, round((n('FEED')[0] + (n('FEED')[1] - n('FEED')[0]) * 12 / 9) * d), id);
  }
  const s = (await sql(`select * from public.char_stats_calc($1)`, [p.heroId]))[0];
  assert.ok(Number(s.res.fire) > 0.1, JSON.stringify(s.res));
});
