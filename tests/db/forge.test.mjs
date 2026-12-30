// v0.44.3: the Free Forge (0378). An admin designs a piece, gives it away, changes it and takes it back; nobody else can.
// Also the front page of the admin panel.
import { test, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { useDb, Player, GameError, sql } from './helpers.mjs';

useDb();

const one = async (q, a = []) => (await sql(q, a))[0];
const val = async (q, a = []) => Object.values((await one(q, a)) ?? {})[0];
const num = async (q, a = []) => Number(await val(q, a));
const code = (e) => { assert.ok(e instanceof GameError, String(e)); try { return JSON.parse(e.details ?? '{}').k; } catch { return `no words of the game: ${e.message}`; } };
const fails = (promise, k) => assert.rejects(promise, (e) => { assert.equal(code(e), k, e.message); return true; }, `not refused: ${k}`);

let boss, p, q;
beforeEach(async () => {
  // The gift of v0.45.2 is a design too (0388, first_players.test.mjs): these tests start at an empty anvil.
  await sql('delete from public.forge_designs');
  await sql(`delete from public.item_templates where id like 'forge~%'`);
  boss = await Player.create('Keeperone'); p = await Player.create('Playerone'); q = await Player.create('Playertwo');
  await sql(`insert into public.admins (user_id, added_by) values ($1, 'test')`, [boss.userId]);
  await sql(`update public.characters set level = 30, gold = 1000 where id = any($1)`, [[p.heroId, q.heroId]]);
});

const blade = (more = {}) => ({ base: 'shop_heavy_chest_5', name: 'Coat of the First Keeper', flavor: 'Nobody else has one.', rarity: 'mythical', min_level: 5, def: 250, str: 40, bonus: { crit: 0.1, str: 3 }, ...more });
const save = (design, id = null) => boss.call('admin_forge_save', { p_design: design, p_id: id });
const give = (d, more) => boss.call('admin_forge_give', { p_design: d.id, p_count: 1, ...more });
const copies = (who, d) => sql('select * from public.inventory where character_id = $1 and item_id = $2 order by id', [who.heroId, d.item.id]);
const stat = (who, k) => num(`select ${k} from public.char_stats($1)`, [who.heroId]);

test('only an administrator may use the forge and the front page', async () => {
  for (const [fn, args] of [['admin_forge_list', {}], ['admin_forge_save', { p_design: blade() }], ['admin_forge_give', { p_design: 1, p_group: 'all' }],
    ['admin_forge_holders', { p_design: 1 }], ['admin_forge_take', { p_design: 1 }], ['admin_forge_retire', { p_design: 1, p_retired: true }],
    ['admin_forge_delete', { p_design: 1 }], ['admin_forge_defaults', { p_base: 'shop_heavy_chest_5' }], ['admin_dashboard', {}]]) await fails(p.call(fn, args), 'e_admins_only');
  assert.equal(await num('select count(*) from public.forge_designs'), 0);
});

test('a design is a piece of its own, left out of the catalogue of the game, with the numbers the admin chose', async () => {
  const d = await save(blade({ look: 'wingedcuirass', color: '#aa2233' }));
  assert.match(d.item.id, /^forge~\d+$/);
  assert.equal(d.item.base_id, 'shop_heavy_chest_5');
  assert.deepEqual([d.item.name, d.item.rarity, d.item.def, d.item.str, d.item.slot, d.item.armor_type], ['Coat of the First Keeper', 'mythical', 250, 40, 'chest', 'heavy']);
  assert.deepEqual(d.item.forge, { bound: true, look: 'wingedcuirass', color: '#aa2233' });
  assert.deepEqual(d.bonus, { crit: 0.1, str: 3 });
  assert.equal(d.made, 0);
  const list = await boss.call('admin_forge_list');
  assert.deepEqual(list.map((x) => x.id), [d.id]);
  assert.equal(await num(`select count(*) from public.tr_content_rows() where txt = 'Coat of the First Keeper'`), 0);
});

test('a design with a bad part is refused and nothing is made', async () => {
  for (const [design, k] of [
    [blade({ base: 'arrows_oak' }), 'e_forge_base'], [blade({ base: 'nothing' }), 'e_forge_base'], [blade({ name: 'x' }), 'e_forge_name'],
    [blade({ rarity: 'divine' }), 'e_unknown_rarity'], [blade({ min_level: 91 }), 'e_forge_range'], [blade({ def: 20000000 }), 'e_forge_range'],
    [blade({ def: 1.5 }), 'e_forge_range'], [blade({ bonus: { flying: 1 } }), 'e_unknown_bonus'], [blade({ bonus: { crit: 5000 } }), 'e_bonus_must_be_between'],
    [blade({ color: 'red' }), 'e_forge_look'], [blade({ look: '<svg>' }), 'e_forge_look']]) await fails(save(design), k);
  assert.equal(await num(`select count(*) from public.item_templates where id like 'forge~%'`), 0);
});

test('a gift lands in the bag, bound and unbreakable, and worn it gives exactly what was designed', async () => {
  const d = await save(blade());
  const r = await give(d, { p_heroes: [p.heroId], p_note: 'For the first winter' });
  assert.deepEqual([r.heroes, r.copies, r.design.made, r.design.holders], [1, 1, 1, 1]);
  const [i] = await copies(p, d);
  assert.deepEqual([i.locked, i.rarity, i.durability, i.max_durability, i.quality, Number(i.quality_mult)], [true, 'mythical', null, null, 'normal', 1]);
  assert.deepEqual(i.bonus, { crit: 0.1, str: 3 });
  assert.match(await val('select body from public.adventure_log where character_id = $1 order by id desc limit 1', [p.heroId]), /forged Coat of the First Keeper for you: “For the first winter”/);

  const str = await stat(p, 'str'), def = await stat(p, 'def');
  await p.call('equip_item', { p_inventory_id: i.id });
  assert.equal(await stat(p, 'str') - str, 43);
  assert.ok(await stat(p, 'def') - def >= 250);

  await fails(p.call('lock_item', { p_inventory_id: i.id, p_locked: false }), 'e_forge_bound');
  await p.call('unequip_item', { p_inventory_id: i.id });
  await fails(p.call('drop_item', { p_inv: i.id }), 'e_locked_2');
  await assert.rejects(p.call('sell_item', { p_inventory_id: i.id }), GameError);
  assert.equal((await copies(p, d)).length, 1);
});

test('a piece that is not bound can be unlocked and dropped, and a breakable one wears', async () => {
  const d = await save(blade({ bound: false, unbreakable: false }));
  await give(d, { p_heroes: [p.heroId] });
  const [i] = await copies(p, d);
  assert.deepEqual([i.locked, i.durability, i.max_durability], [false, 60, 60]);
  await p.call('drop_item', { p_inv: i.id });
  assert.equal((await copies(p, d)).length, 0);
});

test('a shield is given as designed: no spikes are rolled on top', async () => {
  const base = await val(`select id from public.item_templates where slot = 'shield' and base_id is null and spikes = 0 order by min_level, id limit 1`);
  const d = await save({ base, name: 'Smooth Wall', rarity: 'mythical', bonus: {} });
  await give(d, { p_heroes: [p.heroId], p_count: 20 });
  assert.equal(await num(`select count(*) from public.inventory where character_id = $1 and item_id = $2 and bonus ? 'spikes'`, [p.heroId, d.item.id]), 0);
});

test('a change reaches the copies that are out, and keeps what was added to them', async () => {
  const d = await save(blade());
  await give(d, { p_heroes: [p.heroId, q.heroId] });
  const [i] = await copies(p, d);
  await sql(`update public.inventory set bonus = bonus || '{"vit": 7, "str": 8}' where id = $1`, [i.id]);   // a rune or an enchantment since
  const str = await stat(p, 'str');
  await p.call('equip_item', { p_inventory_id: i.id });
  const after = await save(blade({ def: 300, str: 50, rarity: 'legendary', bound: true, bonus: { crit: 0.2 } }), d.id);
  assert.equal(after.item.def, 300);
  const [j] = await copies(p, d);
  assert.deepEqual(j.bonus, { crit: 0.2, str: 5, vit: 7 });   // the design's 3 strength came off, the 5 added later stayed
  assert.equal(j.rarity, 'legendary');
  assert.equal(await stat(p, 'str') - str, 55);
  const [k] = await copies(q, d);
  assert.deepEqual(k.bonus, { crit: 0.2 });
});

test('an edition is made no more times than it says', async () => {
  const d = await save(blade({ max_copies: 2 }));
  await fails(give(d, { p_heroes: [p.heroId], p_count: 3 }), 'e_forge_edition');
  await give(d, { p_heroes: [p.heroId, q.heroId] });
  await fails(give(d, { p_heroes: [p.heroId] }), 'e_forge_edition');
  await fails(give(d, { p_heroes: ['00000000-0000-0000-0000-000000000000'] }), 'e_forge_no_hero');
  await boss.call('admin_forge_take', { p_design: d.id, p_char: q.heroId });
  await give(d, { p_heroes: [p.heroId] });
  assert.equal((await copies(p, d)).length, 2);
});

test('a gift to everyone, or everyone online, leaves out the test lab heroes', async () => {
  await sql(`insert into public.lab_bots (character_id, user_id, n) values ($1, $2, 1)`, [q.heroId, q.userId]);
  await sql(`update public.characters set seen_at = now() - interval '1 hour'`);
  await sql(`update public.characters set seen_at = now() where id = any($1)`, [[p.heroId, q.heroId]]);
  const d = await save(blade());
  const online = await give(d, { p_group: 'online' });
  assert.deepEqual([online.heroes, online.copies], [1, 1]);
  const all = await give(d, { p_group: 'all' });
  assert.equal(all.heroes, await num('select count(*) - 1 from public.characters'));
  assert.equal((await copies(q, d)).length, 0);
  assert.equal(await val(`select target_name from public.admin_actions where action = 'forge_give' order by id desc limit 1`), `everyone (${all.heroes})`);
});

test('copies are taken back from the body, the bag and the bank, and the design can then be deleted', async () => {
  const d = await save(blade());
  await give(d, { p_heroes: [p.heroId], p_count: 3 });
  const [a, b] = await copies(p, d);
  await p.call('equip_item', { p_inventory_id: a.id });
  await sql(`insert into public.bank_items (id, owner_id, item) select id, character_id, to_jsonb(i) from public.inventory i where id = $1`, [b.id]);
  await sql('delete from public.inventory where id = $1', [b.id]);
  const holders = await boss.call('admin_forge_holders', { p_design: d.id });
  assert.deepEqual(holders.map((h) => [h.name, h.copies, h.worn, h.away]), [['Playerone', 3, 1, 1]]);
  await fails(boss.call('admin_forge_delete', { p_design: d.id }), 'e_forge_in_use');
  const r = await boss.call('admin_forge_take', { p_design: d.id });
  assert.deepEqual([r.heroes, r.copies, r.design.made, r.design.holders], [1, 3, 0, 0]);
  assert.equal((await copies(p, d)).length, 0);
  assert.equal(await num(`select count(*) from public.bank_items where item ->> 'item_id' = $1`, [d.item.id]), 0);
  await fails(boss.call('admin_forge_take', { p_design: d.id }), 'e_forge_none');
  await boss.call('admin_forge_delete', { p_design: d.id });
  assert.equal(await num(`select count(*) from public.item_templates where id = $1`, [d.item.id]), 0);
  assert.equal(await num('select count(*) from public.forge_designs'), 0);
});

test('a design put away is not given until it is brought back', async () => {
  const d = await save(blade());
  assert.equal((await boss.call('admin_forge_retire', { p_design: d.id, p_retired: true })).retired, true);
  await fails(give(d, { p_heroes: [p.heroId] }), 'e_forge_retired');
  await boss.call('admin_forge_retire', { p_design: d.id, p_retired: false });
  await give(d, { p_heroes: [p.heroId] });
});

test('a forged piece is not reforged, so it never turns back into the piece it was built on', async () => {
  const d = await save(blade());
  assert.equal(await val('select (public.reforge_recipe(t)).id from public.item_templates t where t.id = $1', [d.item.id]), null);
  assert.ok(await val(`select (public.reforge_recipe(t)).id from public.item_templates t where t.id = 'shop_heavy_chest_5'`));
});

test('a storage for ammunition can be forged, with what it holds and what it adds to the shot', async () => {
  const d = await save({ base: 'quiver_1', name: 'Endless Quiver', holds: 50000, perk: 0.25, bonus: {} });
  assert.deepEqual([d.item.slot, d.item.ammo_kind, d.item.holds, Number(d.item.perk)], ['holder', 'arrow', 50000, 0.25]);
  await give(d, { p_heroes: [p.heroId] });
  const [i] = await copies(p, d);
  await p.call('equip_item', { p_inventory_id: i.id });
  assert.equal(await num(`select public.ammo_holds($1, 'arrow')`, [p.heroId]), 50000);
});

test('the front page counts what is going on and what waits', async () => {
  await sql(`update public.characters set seen_at = now() where id = $1`, [p.heroId]);
  const d = await boss.call('admin_dashboard');
  assert.ok(d.heroes >= 3 && d.online >= 1 && d.size > 0);
  assert.deepEqual([d.support, d.reports, d.errors, d.designs], [0, 0, 0, 0]);
  assert.ok(Array.isArray(d.recent) && Array.isArray(d.trouble) && d.newest.some((x) => x.name === 'Playerone'));
});

test('every extra line the forge allows is one the client can name', async () => {
  const src = readFileSync(new URL('../../src/lib/types.ts', import.meta.url), 'utf8');
  const body = src.slice(src.indexOf('export const BONUS_INFO'), src.indexOf('\n};', src.indexOf('export const BONUS_INFO')));
  const client = [...body.matchAll(/^\s{2}(?:'([^']+)'|([a-z_0-9]+)):/gm)].map((m) => m[1] ?? m[2]).filter((k) => !k.startsWith('c_'));
  const server = await val('select public.forge_keys()');
  assert.deepEqual([...server].sort(), client.sort());
});

test('the file of one\'s data names a gift without its giver, and a hero who leaves takes the name out of the ledger', async () => {
  const d = await save(blade());
  await give(d, { p_heroes: [p.heroId], p_note: 'For Playerone' });
  const file = await p.call('export_my_data');
  assert.deepEqual(file.gifts.map((g) => [g.item, g.copies, g.note]), [['Coat of the First Keeper', 1, 'For Playerone']]);
  assert.ok(!JSON.stringify(file.gifts).includes('Keeperone'));
  await p.call('delete_my_account', { p_name: 'Playerone' });
  assert.deepEqual(await one('select hero_name, note, character_id from public.forge_gifts'), { hero_name: 'a hero who left', note: 'For a hero who left', character_id: null });
  assert.equal((await boss.call('admin_forge_list'))[0].made, 1);
});

// v0.44.4 (0379): the forge starts from the piece the game itself would make.
const made = (base, more = {}) => boss.call('admin_forge_defaults', { p_base: base, ...more });
const piece = (id) => one('select * from public.item_templates where id = $1', [id]);

test('left as it is, a piece comes out with the game\'s own numbers, requirements and price', async () => {
  const d = await made('shop_blunderbuss_2'), t = await piece('shop_blunderbuss_2');
  assert.deepEqual([d.rarity, d.level, d.quality], ['trash', 5, 'normal']);
  for (const k of ['atk', 'def', 'str', 'dex', 'agi', 'intellect', 'spirit', 'vit', 'resolve', 'value', 'req_str', 'req_agi', 'req_int', 'req_dex', 'prof_level']) assert.equal(d.nums[k], t[k], k);
  assert.deepEqual([d.lines, d.fixed], [{}, {}]);
});

test('rarity and quality multiply the numbers as for a drop, and the rarity rolls its lines', async () => {
  const t = await piece('shop_blunderbuss_2');
  const d = await made(t.id, { p_rarity: 'mythical', p_quality: 'masterwork' });
  const m = 1.3 * Number(await val(`select public.rarity_stat_mult('mythical', 'trash')`));
  assert.equal(d.nums.atk, Math.round(t.atk * m));
  assert.equal(d.nums.dex, Math.round(t.dex * m));
  assert.equal(Object.keys(d.lines).length, 4);
  const keys = await val('select public.forge_keys()');
  for (const k of Object.keys(d.lines)) assert.ok(keys.includes(k), k);
  assert.equal(Object.keys((await made(t.id, { p_rarity: 'epic' })).lines).length, 2);
  assert.equal(Object.keys((await made('tool_pick_1', { p_rarity: 'mythical', p_tool_tier: 9 })).lines).filter((k) => k.startsWith('w_')).length, 4);
});

test('another item level takes the numbers of the game\'s piece at that level', async () => {
  const d = await made('shop_blunderbuss_2', { p_level: 42 }), t = await piece('shop_blunderbuss_8');
  assert.equal(t.min_level, 40);
  assert.equal(d.name, t.name);
  assert.deepEqual([d.level, d.nums.atk, d.nums.dex, d.nums.req_dex, d.nums.prof_level], [42, t.atk, t.dex, t.req_dex, t.prof_level]);
  // A piece of its own grows as the plain ladder of its kind does.
  const own = await piece('sig_starfall_golem'), at = await made(own.id, { p_level: 70 }), lad = await piece('shop_blunt2_15');
  const was = await one(`select * from public.item_templates where id = 'shop_blunt2_8'`);
  assert.equal(at.nums.atk, Math.round(own.atk * lad.atk / was.atk));
  assert.ok(at.nums.str > own.str);
  assert.equal((await made(own.id)).nums.atk, own.atk);
});

test('a piece of the top levels is saved, and its copies carry the chosen quality', async () => {
  const b = await piece('shop_blunderbuss_18');
  assert.equal(b.min_level, 90);
  const d = await save({ base: b.id, name: 'Last Word', rarity: 'mythical', min_level: 90, quality: 'masterwork', typed: ['atk'], rolled: ['crit', 'bad key!'], atk: 999, bonus: { crit: 0.1 } });
  assert.deepEqual([d.item.min_level, d.item.atk, d.item.forge.quality, d.item.forge.typed, d.item.forge.rolled], [90, 999, 'masterwork', ['atk'], ['crit']]);
  await give(d, { p_heroes: [p.heroId] });
  const [i] = await copies(p, d);
  assert.deepEqual([i.quality, Number(i.quality_mult)], ['masterwork', 1]);
  await save({ name: 'Last Word', rarity: 'mythical', min_level: 90, quality: 'fine', bonus: {} }, d.id);
  assert.equal((await copies(p, d))[0].quality, 'fine');
  await fails(save({ base: b.id, name: 'Odd', quality: 'best', bonus: {} }), 'e_unknown_quality');
});

test('the forge rolls lines from the same pool and sizes as a drop', async () => {
  const src = async (f) => (await val('select pg_get_functiondef($1::regprocedure)', [f])).replace(/\/\*.*?\*\//g, '').replace(/\s+/g, ' ').replace(/ ;/g, ';');
  const drop = await src('public.roll_item(uuid,text)'), forge = await src('public.forge_roll_lines(public.item_templates,text,integer)');
  for (const [from, to] of [['pool := array[', "if t.slot = 'tool' then"], ['v := case k', "if position(':' in k) > 0"]]) {
    const cut = (s) => s.slice(s.indexOf(from), s.indexOf(to, s.indexOf(from))).trim();
    assert.ok(cut(drop).length > 200, from);
    assert.equal(cut(forge), cut(drop));
  }
});

// v0.44.5 (0380): the choices of the anvil: a shape, a temper and a heart.
test('in a shape of the workshops a piece has its name, its plus and its minus', async () => {
  const t = await piece('shop_blunderbuss_2');
  const plain = await made(t.id), d = await made(t.id, { p_shape: 'dragongun' });
  const want = await one(`select (public.shape_numbers(b, s)).* from public.item_templates b, public.shapes s where b.id = $1 and s.id = 'dragongun'`, [t.id]);
  assert.equal(d.name, want.name);
  assert.match(d.name, / Dragon$/);
  assert.equal(d.nums.atk, want.atk);
  assert.ok(d.nums.atk !== plain.nums.atk || d.fixed.crit_dmg > 0);
  for (const [k, v] of Object.entries(want.mods)) assert.equal(d.fixed[k], Number(v), k);
  // At another level and rarity it is the same shape of the game's piece there.
  const high = await made(t.id, { p_shape: 'dragongun', p_level: 42, p_rarity: 'mythical' });
  assert.match(high.name, / Dragon$/);
  assert.notEqual(high.name, d.name);
  // A shape of another kind is not to be had.
  await fails(made(t.id, { p_shape: 'sabre' }), 'e_shape_none');
  await fails(save({ base: t.id, name: 'Odd', shape: 'sabre', bonus: {} }), 'e_shape_none');
  await fails(save({ base: t.id, name: 'Odd', temper: 'plank_2', bonus: {} }), 'e_temper_none');
  await fails(save({ base: 'tool_pick_1', name: 'Odd', heart: 'heart_fire', bonus: {} }), 'e_heart_none');
});

test('every shape of every kind can be asked for', async () => {
  // One piece of each family of shapes that a design may be built on.
  const rows = await sql(`select distinct on (s.id) s.id shape, t.id base from public.shapes s join public.item_templates t on public.shape_family(t) = s.family
    where t.base_id is null and t.id not like '%~%' and t.slot = any(public.forge_slots()) order by s.id, t.min_level, t.id`);
  assert.ok(rows.length > 200, String(rows.length));
  for (const r of rows) {
    const d = await made(r.base, { p_shape: r.shape });
    assert.ok(d.name.length > 2, r.shape);
  }
});

test('a temper and a heart lie on every copy, as on a crafted piece', async () => {
  const d = await save({ base: 'shop_heavy_chest_5', name: 'Warm Coat', rarity: 'epic', min_level: 5, def: 40, shape: 'lamellar', temper: 'ingot_2', heart: 'heart_frost', bonus: { crit: 0.1 } });
  assert.deepEqual([d.item.forge.shape, d.item.forge.temper, d.item.forge.heart, d.item.shape], ['lamellar', 'ingot_2', 'heart_frost', null]);
  assert.deepEqual(d.bonus, { crit: 0.1 });
  await give(d, { p_heroes: [p.heroId] });
  const [i] = await copies(p, d);
  const line = (fn, id) => val(`select public.${fn}($1, t) from public.item_templates t where t.id = $2`, [id, d.item.id]);
  const temper = await line('temper_line', 'ingot_2'), heart = await line('heart_line', 'heart_frost');
  assert.deepEqual([i.temper, i.heart], ['ingot_2', 'heart_frost']);
  assert.deepEqual([i.temper_bonus, i.heart_bonus], [temper, heart]);
  assert.deepEqual(i.bonus, { crit: 0.1, ...temper, ...heart });
});

test('a change of temper or heart reaches the copies, and leaves what a hero set into theirs', async () => {
  const b = { base: 'shop_heavy_chest_5', name: 'Warm Coat', rarity: 'epic', min_level: 5, def: 40, temper: 'ingot_2', heart: 'heart_frost', bonus: { crit: 0.1 } };
  const d = await save(b);
  await give(d, { p_heroes: [p.heroId, q.heroId] });
  const [mine] = await copies(q, d);
  await sql(`update public.inventory set temper = 'ingot_3' where id = $1`, [mine.id]);   // set at the workshop since
  await sql('select public.temper_sync($1)', [mine.id]);
  // One copy lies in the bank meanwhile.
  await sql(`insert into public.bank_items (id, owner_id, item) select id, character_id, to_jsonb(i) from public.inventory i where i.character_id = $1 and i.item_id = $2`, [p.heroId, d.item.id]);
  await sql('delete from public.inventory where character_id = $1 and item_id = $2', [p.heroId, d.item.id]);

  await save({ ...b, temper: 'ingot_5', heart: '', min_level: 40 }, d.id);
  const line = (id) => val(`select public.temper_line($1, t) from public.item_templates t where t.id = $2`, [id, d.item.id]);
  const [k] = await copies(q, d);
  assert.deepEqual([k.temper, k.heart, k.heart_bonus], ['ingot_3', null, null]);
  assert.deepEqual(k.temper_bonus, await line('ingot_3'));   // theirs, counted for the new level
  assert.deepEqual(k.bonus, { crit: 0.1, ...await line('ingot_3') });
  const stored = (await one(`select item from public.bank_items where owner_id = $1`, [p.heroId])).item;
  assert.deepEqual([stored.temper, stored.heart, stored.heart_bonus], ['ingot_5', null, null]);
  assert.deepEqual(stored.bonus, { crit: 0.1, ...await line('ingot_5') });
});
