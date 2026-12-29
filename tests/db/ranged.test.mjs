// v0.43.6: crossbows shoot bolts, three guns shoot shot, and ammunition counts in the attack (before, an arrow's attack cancelled out).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { useDb, Player, GameError, sql } from './helpers.mjs';
import { bundlesThatFit, forgeLine, isHolderId, NO_HOLDER } from '../../src/lib/ammo.ts';

useDb();

const code = (e) => { assert.ok(e instanceof GameError, String(e)); return JSON.parse(e.details ?? '{}').k; };
const fails = (promise, k) => assert.rejects(promise, (e) => { assert.equal(code(e), k, e.message); return true; });
const one = async (q, a = []) => Object.values((await sql(q, a))[0] ?? { x: null })[0];
const tpl = async (id) => (await sql(`select * from public.item_templates where id = $1`, [id]))[0];
const set = (p, what, ...a) => sql(`update public.characters set ${what} where id = $1`, [p.heroId, ...a]);
const near = (a, b, m) => assert.ok(Math.abs(a - b) <= 1, `${m}: ${a} is not about ${b}`);

/** A hero who can hold anything, with a level. */
async function shooter(name, level = 30) {
  const p = await Player.create(name);
  await set(p, `level = $2, class = 'warden', role = (select role from public.subclasses where class = 'warden' order by role limit 1), str = 500, dex = 500, agi = 500, intellect = 500`, level);
  await sql(`insert into public.character_proficiencies (character_id, prof_id, xp) select $1, id, public.prof_xp_for(100) from public.proficiencies on conflict (character_id, prof_id) do update set xp = excluded.xp`, [p.heroId]);
  return p;
}
/** Puts a new piece into the bag and, unless told not to, on. */
async function wear(p, item, { slot = null, quality = 1 } = {}) {
  const [{ id }] = await sql(`insert into public.inventory (character_id, item_id, quality_mult) values ($1, $2, $3) returning id`, [p.heroId, item, quality]);
  await p.call('equip_item', { p_inventory_id: id, p_slot: slot });
  return id;
}
const hands = async (p) => Object.fromEntries((await sql(`select equip_slot, item_id from public.inventory where character_id = $1 and equip_slot in ('hand1', 'hand2')`, [p.heroId])).map((x) => [x.equip_slot, x.item_id]));
const bare = (p) => sql(`update public.inventory set equip_slot = null where character_id = $1`, [p.heroId]);
const gear = async (p) => (await sql(`select public.gear_info($1) g`, [p.heroId]))[0].g;
const attack = async (p) => Number((await sql(`select (public.char_stats($1)).atk a`, [p.heroId]))[0].a);
const load = (p, item, n = 100) => sql(`select public.arrows_add($1, $2, $3)`, [p.heroId, item, n]);
const unload = (p) => sql(`delete from public.character_arrows where character_id = $1`, [p.heroId]);
const plain = (level) => one(`select public.plain_ammo_atk($1)`, [level]);

test('nineteen bolts and nineteen shot mirror the arrows, and each is made at the Ranged Workshop', async () => {
  for (const [kind, prefix, prof] of [['bolt', 'bolts', 'woodworking'], ['shot', 'shot', 'smithing']]) {
    const rows = await sql(`select t.id, t.atk, t.atk_type, t.min_level, a.atk arrow_atk, a.atk_type arrow_type, a.min_level arrow_level, r.prof, r.station, r.inputs,
        public.recipe_station(r) where_, public.shape_family(t) shape
        from public.item_templates t join public.item_templates a on a.id = 'arrows_' || substr(t.id, $2) join public.recipes r on r.out_id = t.id where t.ammo_kind = $1`, [kind, prefix.length + 2]);
    assert.equal(rows.length, 19, kind);
    for (const r of rows) {
      assert.deepEqual([r.atk, r.atk_type, r.min_level], [r.arrow_atk, r.arrow_type, r.arrow_level], r.id);
      assert.deepEqual([r.prof, r.station, r.where_, r.shape], [prof, 'ranged', 'ranged', null], r.id);
      assert.ok(Object.keys(r.inputs).length > 0, r.id);
    }
  }
  // v0.44.2: the Fletcher sells them as it sells arrows, one for one and at the same price.
  for (const prefix of ['bolts', 'shot']) {
    assert.deepEqual(await sql(`select count(*)::int n, count(*) filter (where s.price is distinct from a.price)::int off from public.shop_stock a
        left join public.shop_stock s on s.npc = a.npc and s.item_id = replace(a.item_id, 'arrows_', $1) where a.item_id like 'arrows\\_%'`, [`${prefix}_`]),
      [{ n: 16, off: 0 }], prefix);
  }
  for (const w of ['pistol', 'musket', 'blunderbuss']) {
    assert.equal(await one(`select count(*)::int from public.item_templates t join public.recipes r on r.out_id = t.id
        where t.wtype = $1 and t.base_id is null and t.prof = 'firearms' and public.recipe_station(r) = 'ranged'`, [w]), 18, w);
    // As with crossbows, the Fletcher sells the first fifteen tiers.
    assert.equal(await one(`select count(*)::int from public.shop_stock s join public.item_templates t on t.id = s.item_id where t.wtype = $1`, [w]), 15, w);
  }
});

test('with plain ammunition of its level a bow and a crossbow hit as hard as before; better made, too', async () => {
  const p = await shooter('Archer');
  // What the sheet takes of one weapon (char_stats_calc): the grip's attack, without the pieces' own, plus the pieces' own.
  const weapon = async (id, quality) => { const g = await gear(p); return Number(g.atk) - Number(g.raw_atk) + Math.round((await tpl(id)).atk * quality); };
  for (const [id, ammo, was] of [['shop_bow_7', 'arrows_bodkin', 61], ['shop_crossbow_7', 'bolts_bodkin', 74]]) {
    const t = await tpl(id), atk = Number(await plain(t.min_level));
    assert.equal(t.atk + atk, was, `${id} gave up the attack of its plain ammunition`);
    for (const quality of [1, 1.2]) {
      await bare(p); await unload(p);
      await wear(p, id, { quality });
      const empty = await attack(p);
      await load(p, ammo);
      near(await weapon(id, quality), was * quality, `${id} at quality ${quality}`);
      assert.ok(await attack(p) > empty, 'the sheet counts it');
      const g = await gear(p);
      assert.deepEqual([g.grip, g.ammo_kind, g.arrow_id, g.arrows], ['bow', ammo.startsWith('bolts') ? 'bolt' : 'arrow', ammo, 100]);
    }
  }
});

test('stronger ammunition hits harder, the wrong kind does not fit, and an empty slot leaves 60%', async () => {
  const p = await shooter('Bolter');
  await wear(p, 'shop_crossbow_7');
  const own = (await tpl('shop_crossbow_7')).atk;
  let g = await gear(p);
  assert.deepEqual([g.grip, g.ammo_kind, g.arrows, g.atk], ['bow_empty', 'bolt', 0, Math.round(own * 0.6)]);
  await load(p, 'arrows_thorn'); await load(p, 'shot_thorn');
  g = await gear(p);
  assert.equal(g.grip, 'bow_empty', 'arrows and shot do not feed a crossbow');
  await load(p, 'bolts_rough', 5);
  const weak = await attack(p);
  await load(p, 'bolts_bodkin', 5); await load(p, 'bolts_thorn', 5);
  assert.ok(await attack(p) > weak);
  assert.equal((await gear(p)).arrow_id, 'bolts_bodkin', 'the strongest usable: Thornheart asks level 32');
  await p.call('set_arrows', { p_item: 'bolts_rough' });
  assert.equal((await gear(p)).arrow_id, 'bolts_rough');
  assert.deepEqual([(await p.hero()).bolt_pick, (await p.hero()).arrow_pick], ['bolts_rough', null]);
  await p.call('set_arrows', { p_item: 'arrows_rough' });
  assert.equal((await gear(p)).arrow_id, 'bolts_rough', 'a pick of one kind leaves the others');
  await p.call('set_arrows', { p_item: null, p_kind: 'bolt' });
  assert.deepEqual([(await p.hero()).bolt_pick, (await p.hero()).arrow_pick, (await gear(p)).arrow_id], [null, 'arrows_rough', 'bolts_bodkin']);
  const state = await p.call('get_my_state');
  // the client reads them on the hero's own row
  assert.ok('bolt_pick' in state.character && 'shot_pick' in state.character);
});

test('a fight spends the bolts, and the words say what was shot', async () => {
  const p = await shooter('Hunter');
  await p.moveTo('mossy_hollow');
  await wear(p, 'shop_crossbow_1');
  await load(p, 'bolts_rough', 50);
  await p.call('start_fight', { p_monster: 'thornrat' });
  const words = [];
  for (let i = 0; i < 5; i++) {
    const b = await p.call('fight_action', { p_action: 'attack' });
    words.push(JSON.stringify(b.log ?? b));
    if (b.status !== 'active') break;
  }
  assert.match(words.join(), /You shoot a bolt/);
  assert.ok(await one(`select qty from public.character_arrows where character_id = $1 and item_id = 'bolts_rough'`, [p.heroId]) < 50);
});

test('pistols go in pairs or beside a shield; a musket takes both hands', async () => {
  const p = await shooter('Gunner');
  await wear(p, 'shop_slash1_1');
  await wear(p, 'shop_pistol_7');
  assert.deepEqual(Object.values(await hands(p)), ['shop_pistol_7'], 'a pistol does not go beside a sword');
  await wear(p, 'shop_pistol_1');
  assert.deepEqual(Object.values(await hands(p)).sort(), ['shop_pistol_1', 'shop_pistol_7']);
  await load(p, 'shot_rough');
  let g = await gear(p);
  assert.deepEqual([g.grip, g.ammo_kind], ['bow', 'shot']);
  const [a, b, s] = [(await tpl('shop_pistol_7')).atk, (await tpl('shop_pistol_1')).atk, (await tpl('shot_rough')).atk];
  near(g.atk, (a + b + 2 * s) / 2 * 1.05, 'two pistols');
  const shield = await one(`select id from public.item_templates where slot = 'shield' and id like 'shop\\_%' order by min_level limit 1`);
  await wear(p, shield, { slot: 'hand2' });
  assert.equal(Object.values(await hands(p)).filter((x) => x === 'shop_pistol_7' || x === 'shop_pistol_1').length, 1);
  await wear(p, 'shop_musket_7');
  assert.deepEqual(Object.values(await hands(p)), ['shop_musket_7']);
  g = await gear(p);
  assert.equal(g.grip, 'bow');
  near(g.atk, (await tpl('shop_musket_7')).atk + s, 'musket');
});

test('a shape of a shooting weapon takes its share of the loaded shot', async () => {
  for (const [base, shape] of [['shop_bow_7', 'longbow'], ['shop_crossbow_7', 'lightcrossbow'], ['shop_musket_7', 'carbine']]) {
    const id = await one(`select public.shape_template($1, $2)`, [base, shape]);
    const [made, t, k] = [await tpl(id), await tpl(base), Number(await one(`select k from public.shapes where id = $1`, [shape]))];
    const p = await plain(t.min_level);
    near(made.atk + p, (t.atk + p) * k, id);
  }
});

test('an Artificer begins with bolts, and whoever had a crossbow was given some', async () => {
  const p = await Player.create('Tinker');
  await sql(`select public.initiate_class($1, 'artificer')`, [p.heroId]);
  assert.equal(await one(`select qty from public.character_arrows where character_id = $1 and item_id = 'bolts_rough'`, [p.heroId]), 1000);
  // The one-time gift of the migration, run again here as it stands: by the best crossbow held anywhere.
  const q = await shooter('Owner'), r = await shooter('Banker', 3), s = await shooter('Archer2');
  await sql(`insert into public.inventory (character_id, item_id) values ($1, 'shop_crossbow_7')`, [q.heroId]);
  await sql(`insert into public.bank_items (id, owner_id, item) values (990001, $1, jsonb_build_object('item_id', 'shop_crossbow_7'))`, [r.heroId]);
  await sql(`insert into public.inventory (character_id, item_id) values ($1, 'shop_bow_7')`, [s.heroId]);
  const text = readFileSync(new URL('../../supabase/migrations/0371_bolts_and_shot.sql', import.meta.url), 'utf8');
  const gift = /\nwith held as \([\s\S]*?where \(select first from ranged_first\);/.exec(text)[0].replace('(select first from ranged_first)', 'true');
  await sql(gift);
  const got = async (x) => sql(`select item_id, qty from public.character_arrows where character_id = $1`, [x.heroId]);
  assert.deepEqual(await got(q), [{ item_id: 'bolts_bodkin', qty: 5000 }]);
  assert.deepEqual(await got(r), [{ item_id: 'bolts_rough', qty: 5000 }], 'no better than the hero may use');
  assert.deepEqual(await got(s), []);
});

test('the client knows the same ladder of plain ammunition and what each weapon shoots', async () => {
  const src = readFileSync(new URL('../../src/lib/ammo.ts', import.meta.url), 'utf8');
  const ladder = Function(`return ${/LADDER[^=]*= (\[[\s\S]*?\]);/.exec(src)[1]}`)();
  const shoots = Function(`return ${/WEAPON_AMMO[^=]*= (\{[\s\S]*?\});/.exec(src)[1]}`)();
  for (let level = 1; level <= 100; level++) assert.equal([...ladder].reverse().find(([min]) => min <= level)[1], Number(await plain(level)), `level ${level}`);
  assert.deepEqual(shoots, Object.fromEntries((await sql(`select id, ammo_kind from public.weapon_types where ammo_kind is not null`)).map((r) => [r.id, r.ammo_kind])));
});

// v0.43.9: bolts and shot stood in the arrows' line, three recipes a tier, and the Ranged Workshop did not open.
test('no line of the forge has two recipes of one tier: its list of bodies is keyed by the tier', async () => {
  const rows = await sql(`select r.id, r.out_id, r.kind, r.station, r.tier, t.atk_type from public.recipes r join public.item_templates t on t.id = r.out_id
    where r.out_kind = 'item' and r.kind not in ('material', 'medicine')`);
  const seen = new Map();
  for (const r of rows) {
    const k = `${r.station} ${r.kind} ${forgeLine(r.kind, r, r.atk_type)} ${r.tier}`;
    assert.equal(seen.get(k), undefined, `${k}: ${seen.get(k)} and ${r.id}`);
    seen.set(k, r.id);
  }
  for (const kind of ['arrow', 'bolt', 'shot']) assert.ok(rows.some((r) => r.kind === 'ammo' && forgeLine('ammo', r, r.atk_type) === `${kind}:plain`), kind);
});

// v0.44.1: a quiver for arrows, a bolt pouch and a shot bag. Without one a hero carries 500 of a kind. v0.44.2: one of them at a time.
const worn = async (p) => Object.fromEntries((await sql(`select equip_slot, item_id from public.inventory where character_id = $1 and equip_slot like 'holder%'`, [p.heroId])).map((x) => [x.equip_slot, x.item_id]));
const at = async (p, npcOrStation, column) => {
  const [s] = await sql(`select id from public.city_spots where ${column} = $1 and city = 'hearthmoor' limit 1`, [npcOrStation]);
  await set(p, `city_spot = $2, gold = 10000000`, s.id);
};
const held = async (p, id) => Number(await one(`select coalesce(sum(qty), 0) from public.character_arrows where character_id = $1 and item_id = $2`, [p.heroId, id]) ?? 0);

test('eighteen quivers, bolt pouches and shot bags, made at the Ranged Workshop and priced by what goes in', async () => {
  const rows = await sql(`select t.id, t.name, t.ammo_kind, t.holds, t.perk::float perk, t.made_value, r.prof, r.station, public.recipe_station(r) where_, r.gold,
      (select sum(y.value * e.v::int)::int from jsonb_each_text(r.inputs) e(k, v) join public.resources y on y.id = e.k) mats
      from public.item_templates t join public.recipes r on r.out_id = t.id where t.slot = 'holder' order by t.ammo_kind, t.holds`);
  assert.equal(rows.length, 54);
  for (const kind of ['arrow', 'bolt', 'shot']) {
    const k = rows.filter((r) => r.ammo_kind === kind);
    assert.deepEqual([k.length, k[0].holds, k.at(-1).holds], [18, 1000, 10000], kind);
    assert.ok(k.every((r, i) => !i || r.perk >= k[i - 1].perk), `${kind}: a better one gives no less`);
  }
  for (const r of rows) {
    assert.deepEqual([r.prof, r.station, r.where_], ['leatherworking', 'ranged', 'ranged'], r.id);
    assert.equal(r.made_value, Math.round(r.mats / 0.78), `${r.id}: made for ${r.mats + r.gold}, sold for ${r.made_value}`);
  }
  assert.equal(await one(`select count(*)::int from public.item_templates where slot = 'arrows' and name ~ ' of '  and name ~ '^(Quiver|Case|Pouch)'`), 0);
  assert.equal((await tpl('arrows_rough')).name, 'Rough Arrows');
});

test('without a quiver a hero carries 500 arrows; with one, what it holds', async () => {
  const p = await shooter('Carrier');
  await at(p, 'fletcher', 'npc');
  await p.call('buy_item', { p_item: 'arrows_rough', p_count: 2 });   // the last bundle may go over
  assert.equal(await held(p, 'arrows_rough'), 800);
  await fails(p.call('buy_item', { p_item: 'arrows_rough', p_count: 1 }), 'e_arrows_full');
  await wear(p, 'quiver_1');
  assert.deepEqual(await worn(p), { holder: 'quiver_1' });
  await fails(p.call('buy_item', { p_item: 'arrows_rough', p_count: 2 }), 'e_ammo_room');
  await p.call('buy_item', { p_item: 'arrows_rough', p_count: 1 });
  assert.equal(await held(p, 'arrows_rough'), 1200);
  // Taken off, nothing is lost: there is only no room for more.
  await sql(`update public.inventory set equipped = false where character_id = $1 and equip_slot = 'holder'`, [p.heroId]);
  assert.equal(await held(p, 'arrows_rough'), 1200);
  await fails(p.call('buy_item', { p_item: 'arrows_rough', p_count: 1 }), 'e_arrows_full');
});

test('bolts and shot stop at the workbench too, each by its own storage', async () => {
  const p = await shooter('Loader');
  await at(p, 'ranged', 'station');
  await sql(`insert into public.character_resources (character_id, resource_id, qty) select $1, id, 1000 from public.resources on conflict (character_id, resource_id) do update set qty = 1000`, [p.heroId]);
  await load(p, 'bolts_rough', 500);
  await fails(p.call('craft_start', { p_recipe: 'r_bolts_rough', p_times: 1, p_aim: null }), 'e_bolts_full');
  await load(p, 'shot_rough', 200);
  await fails(p.call('craft_start', { p_recipe: 'r_shot_rough', p_times: 2, p_aim: null }), 'e_ammo_room');
  await wear(p, 'shotbag_1');   // a shot bag does nothing for bolts
  await fails(p.call('craft_start', { p_recipe: 'r_bolts_rough', p_times: 1, p_aim: null }), 'e_bolts_full');
  await p.call('craft_start', { p_recipe: 'r_shot_rough', p_times: 2, p_aim: null });
});

test('one storage is worn at a time: it raises its own kind, and helps only while that kind is shot', async () => {
  const p = await shooter('Marksman', 70);
  await wear(p, 'shop_crossbow_7'); await load(p, 'bolts_bodkin');
  const before = await gear(p);
  const holds = (kind) => one(`select public.ammo_holds($1, $2)`, [p.heroId, kind]);
  const quiver = await wear(p, 'quiver_18');
  assert.equal((await gear(p)).crit, before.crit, 'a quiver does nothing for bolts');
  assert.deepEqual([await holds('arrow'), await holds('bolt'), await holds('shot')], [10000, 500, 500]);
  await wear(p, 'boltpouch_18');
  assert.deepEqual(await worn(p), { holder: 'boltpouch_18' }, 'the quiver went back to the bag');
  assert.equal(await one(`select equipped from public.inventory where id = $1`, [quiver]), false);
  assert.deepEqual([await holds('arrow'), await holds('bolt'), await holds('shot')], [500, 10000, 500]);
  near(Number((await gear(p)).pierce) * 100, (Number(before.pierce) + 0.1) * 100, 'the best bolt pouch');
  await wear(p, 'shotbag_1');
  assert.deepEqual(await worn(p), { holder: 'shotbag_1' });
  near(Number((await gear(p)).pierce) * 100, Number(before.pierce) * 100, 'a shot bag does nothing for bolts');
  await at(p, 'smith', 'kind');
  await fails(p.call('upgrade_item', { p_inventory_id: quiver }), 'e_holder_no_upgrade');
  const [y] = await sql(`select public.dismantle_yield(i, t) y from public.inventory i join public.item_templates t on t.id = i.item_id where i.id = $1`, [quiver]);
  assert.deepEqual(y.y, { leather_18: 2 }, 'less than went in');
});

test('the Fletcher sells storages up to level 70, for more than making one costs', async () => {
  const rows = await sql(`select t.id, t.ammo_kind, t.min_level, s.npc, s.price, r.gold,
      (select sum(y.value * e.v::int)::int from jsonb_each_text(r.inputs) e(k, v) join public.resources y on y.id = e.k) mats
      from public.shop_stock s join public.item_templates t on t.id = s.item_id join public.recipes r on r.out_id = t.id where t.slot = 'holder'`);
  assert.equal(rows.length, 45);
  for (const kind of ['arrow', 'bolt', 'shot']) assert.equal(rows.filter((r) => r.ammo_kind === kind && r.npc === 'fletcher').length, 15, kind);
  for (const r of rows) {
    assert.ok(r.min_level <= 70, r.id);
    assert.ok(r.price > r.mats + r.gold, `${r.id}: ${r.price} against ${r.mats + r.gold}`);
  }
  const p = await shooter('Buyer', 70);
  await at(p, 'fletcher', 'npc');
  await p.call('buy_item', { p_item: 'shotbag_15', p_count: 1 });
  const [bag] = await sql(`select id from public.inventory where character_id = $1 and item_id = 'shotbag_15'`, [p.heroId]);
  await p.call('equip_item', { p_inventory_id: bag.id, p_slot: null });
  await p.call('buy_item', { p_item: 'shot_vael', p_count: 10 });
  assert.equal(await held(p, 'shot_vael'), 4000);
  await p.call('buy_item', { p_item: 'bolts_vael', p_count: 2 });
  await fails(p.call('buy_item', { p_item: 'bolts_vael', p_count: 1 }), 'e_bolts_full');
});

test('an Artificer begins with a bolt pouch, and keeps what is worn', async () => {
  const p = await Player.create('Tinker2');
  await sql(`select public.initiate_class($1, 'artificer')`, [p.heroId]);
  assert.deepEqual(await worn(p), { holder: 'boltpouch_1' });
  const q = await shooter('Turncoat');
  await wear(q, 'quiver_1');
  await sql(`select public.initiate_class($1, 'artificer')`, [q.heroId]);
  assert.deepEqual(await worn(q), { holder: 'quiver_1' });
  assert.equal(await one(`select count(*)::int from public.inventory where character_id = $1 and item_id = 'boltpouch_1'`, [q.heroId]), 1, 'the pouch waits in the bag');
});

test('the client counts room for bundles as the server does', () => {
  for (const [holds, carried, bundle, fits] of [[500, 0, 400, 2], [500, 400, 400, 1], [500, 500, 400, 0], [1000, 800, 400, 1], [500, 1200, 400, 0]]) assert.equal(bundlesThatFit(holds, carried, bundle), fits, `${holds} ${carried}`);
  assert.equal(NO_HOLDER, 500);
  assert.ok(['quiver_1', 'boltpouch_18', 'shotbag_3'].every(isHolderId) && !isHolderId('arrows_rough'));
});
