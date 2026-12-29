// v0.42.0 (migration 0322): the same answers for less work. The stat sheet and what a piece gives when it is dismantled are compared with the old,
// slow way (reference/sheet_v0416.sql); state_flat.test.mjs compares the sheet and the state of many more heroes.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { useDb, sql, Player } from './helpers.mjs';

useDb();
const reference = readFileSync(new URL('./reference/sheet_v0416.sql', import.meta.url), 'utf8');
const one = async (q, p) => Object.values((await sql(q, p))[0] ?? {})[0];

/** What a hero can hold. A name is a type of weapon, or a slot; '~' in front = worn out (durability 0). */
const HANDS = {
  'nothing at all': [], 'a sword and a shield': ['slash1', 'shield'], 'two shields': ['shield', 'shield'], 'one shield': [null, 'shield'], 'two grimoires': ['grimoire', 'grimoire'],
  'a grimoire and a shield': ['grimoire', 'shield'], 'a wand and a grimoire': ['wand', 'grimoire'], 'one grimoire': ['grimoire'], 'two wands': ['wand', 'wand'], 'a staff': ['staff'], 'a quarterstaff': ['qstaff'],
  'two two-handed swords': ['slash2', 'blunt2'], 'two axes': ['blunt1', 'pierce1'], 'knuckles': ['knuckles', 'knuckles'], 'one gauntlet': [null, 'gauntlet'], 'a gauntlet and a knife': ['gauntlet', 'pierce1'],
  'a bow': ['bow'], 'a bow and arrows in the other hand': ['bow', 'arrows'], 'a sword and arrows': ['slash1', 'arrows'], 'a crossbow': ['crossbow'], 'a quill': ['quill'], 'a trident': ['trident'], 'a deck': ['deck'], 'a scythe': ['scythe'],
  'a broken sword and a shield': ['~slash1', 'shield'], 'a sword and a broken shield': ['slash1', '~shield'], 'a broken bow': ['~bow'], 'a broken quarterstaff': ['~qstaff'],
};
const PLACES = { head: 'head', shoulders: 'shoulders', chest: 'chest', hands: 'hands', legs: 'legs', feet: 'feet', belt: 'belt', ring1: 'ring', ring2: 'ring', necklace: 'necklace', artifact: 'artifact' };
const EXTRAS = [{}, { atk: 7, crit: 0.03 }, { str: 4, res_fire: 0.1, res_magic: 0.05 }, { 'grand:red_harvest': 40, hp_pct: 0.04 }, { 'word:sun': 3, dodge: 0.02 }, { living: 0.01, spen: 0.1, mregen: 0.01 }];

test('the look of the gear is what gear_info() says of it, and the sheet made from it is the one of before', { timeout: 300_000 }, async () => {
  await sql(reference);
  const classes = (await sql('select distinct class from public.class_roles order by 1')).map((r) => r.class), races = (await sql('select id from public.races order by 1')).map((r) => r.id), sides = (await sql('select id from public.sides order by 1')).map((r) => r.id);
  const p = await Player.create('Lookalike'), id = p.heroId;
  const grips = new Set(), wrong = [];
  let n = 0;
  const wear = async (slot, what, i) => {
    const broken = what.startsWith('~'), kind = what.replace('~', '');
    const inv = await one(`select public.roll_item($1, (select id from public.item_templates where (wtype = $2 or slot = $2) and (slot <> 'weapon' or wtype = $2) and min_level <= 70 order by md5(id || $3::text) limit 1))`, [id, kind, String(i)]);
    await sql(`update public.inventory set equipped = true, equip_slot = $2, durability = case when $3 then 0 else durability end, quality = $4, quality_mult = $5, bonus = coalesce(bonus, '{}') || $6::jsonb, upgrade = $7, enchanted = $8, rarity = $9,
                 reforged = case when $8 then (select id from public.item_templates where slot = 'chest' order by md5(id || $10::text) limit 1) end where id = $1`,
      [inv, slot, broken || i % 11 === 10, ['normal', 'fine', 'superior', 'masterwork'][i % 4], [1, 1.07, 1.15, 1.3][i % 4], JSON.stringify(EXTRAS[i % EXTRAS.length]), i % 7, i % 5 === 1, [null, 'rare', 'legendary'][i % 3], String(i)]);
  };
  for (const [k, cl] of classes.entries()) for (const [h, hands] of Object.entries(HANDS).filter((_, i) => (i + k) % 3 === 0)) {
    await sql('savepoint hero');
    n++;
    await sql(`update public.characters set class = $2, role = (select id from public.class_roles where class = $2 order by md5(id || $3::text) limit 1), race = $4, side = $5, level = $6, str = 40, agi = 33, intellect = 51, vit = 60, dex = 27, spirit = 38, resolve = 21 where id = $1`,
      [id, cl, String(n), races[n % races.length], sides[n % sides.length], [1, 12, 35, 70][n % 4]]);
    await sql('delete from public.inventory where character_id = $1', [id]);
    for (const [i, w] of hands.entries()) if (w) await wear(`hand${i + 1}`, w, n * 3 + i);
    for (const [i, [slot, kind]] of Object.entries(PLACES).entries()) if ((n + i) % 4) await wear(slot, kind, n * 5 + i);
    if (n % 2) await sql(`insert into public.character_arrows (character_id, item_id, qty) select $1, id, 12 from public.item_templates where slot = 'arrows' order by md5(id || $2::text) limit 3 on conflict do nothing`, [id, String(n)]);
    if (n % 4 === 1) await sql(`update public.characters set arrow_pick = (select item_id from public.character_arrows where character_id = $1 order by item_id limit 1) where id = $1`, [id]);
    if (n % 3 === 0) await sql(`insert into public.character_perks (character_id, perk_id, rank) select $1, id, 1 from public.perks where id = 'w_titans_grip' or (class in ('web', 'branch') and md5(id || $2::text) < '08') on conflict do nothing`, [id, String(n)]);
    if (n % 2) await sql(`insert into public.character_proficiencies (character_id, prof_id, xp) select $1, id, 900 * (1 + length(id)) from public.proficiencies on conflict (character_id, prof_id) do update set xp = excluded.xp`, [id]);
    const [r] = await sql(`select public.gear_look($1) -> 'g' look, public.gear_info($1) info, (select to_jsonb(s) from public.char_stats($1) s) sheet, (select to_jsonb(s) from pg_temp.ref_char_stats_calc($1) s) before,
        public.perk_bonus_sheet($1) sums, pg_temp.ref_perk_bonus_sheet($1) sums_before`, [id]);
    grips.add(r.info.grip);
    const what = `${cl} with ${h}`;
    for (const [a, b, w] of [[r.look, r.info, 'look'], [r.sheet, r.before, 'sheet'], [r.sums, r.sums_before, 'bonuses']]) {
      try { assert.deepEqual(a, b); } catch (e) { wrong.push(`${what}, ${w}: ${e.message.slice(0, 300)}`); }
    }
    await sql('rollback to savepoint hero');
  }
  assert.deepEqual(wrong, []);
  assert.ok(n > 150, `${n} heroes`);
  for (const g of ['none', 'one', 'two', 'dual', 'titan', 'bow', 'bow_empty', 'grimoires', 'tome_shield', 'shields', 'one_grimoire', 'none_grimoire']) assert.ok(grips.has(g), `nobody fought with: ${g} (${[...grips]})`);
});

test('dismantling gives what it always gave, for every template and all sorts of pieces', { timeout: 300_000 }, async () => {
  await sql(reference);
  // v0.44.1: a quiver, bolt pouch or shot bag is newer than the old way and has a rule of its own: always two leathers.
  const [r] = await sql(`with t as (select t.*, row_number() over (order by t.id) n from public.item_templates t where t.slot <> 'holder'),
      i as (select t.id, jsonb_populate_record(null::public.inventory, jsonb_build_object('id', t.n, 'item_id', t.id, 'quality_mult', 1, 'enchanted', (t.n + v) % 3 = 0,
              'quality', (array['crude', 'normal', 'fine', 'superior', 'masterwork'])[1 + (t.n + v) % 5], 'upgrade', (t.n * 3 + v * 5) % 13,
              'rarity', (array[null, 'trash', 'common', 'uncommon', 'rare', 'epic', 'legendary', 'mythical'])[1 + (t.n + v * 3) % 8],
              'ench', (array[null, '{}', '{"fire": 1}', '{"fire": 1, "str": 2}', '[]'])[1 + (t.n * 2 + v) % 5]::jsonb,
              'temper', (array[null, null, 'ingot_3', 'plank_12', 'leather_7', 'essence_4', 'cutgem_9'])[1 + (t.n + v * 2) % 7])) as i from t, generate_series(1, 2) v),
      y as materialized (select public.dismantle_yield(i.i, x) now, pg_temp.ref_dismantle_yield(i.i, x) before from i join public.item_templates x on x.id = i.id)
    select count(*)::int n, count(*) filter (where now is distinct from before)::int off, count(distinct now)::int kinds from y`);
  assert.equal(r.off, 0);
  assert.ok(r.n > 10000 && r.kinds > 1000, `${r.n} pieces, ${r.kinds} answers`);
  // a piece that is asked for without being one (what the shop shows)
  assert.equal(await one(`select count(*)::int from public.item_templates t where t.slot <> 'holder' and public.dismantle_yield(null::public.inventory, t) is distinct from pg_temp.ref_dismantle_yield(null::public.inventory, t)`), 0);
  const storages = await sql(`select t.id, public.dismantle_yield(null::public.inventory, t) y from public.item_templates t where t.slot = 'holder'`);
  assert.equal(storages.length, 54);
  for (const s of storages) assert.deepEqual([Object.keys(s.y).length, Object.keys(s.y)[0].startsWith('leather_'), Object.values(s.y)[0]], [1, true, 2], `${s.id}: ${JSON.stringify(s.y)}`);
});

test('the connections of the Data API plan once for everybody', async () => {
  const set = (await one(`select setconfig from pg_db_role_setting s join pg_roles r on r.oid = s.setrole where r.rolname = 'authenticator' and s.setdatabase = 0`)) ?? [];
  assert.ok(set.includes('plan_cache_mode=force_generic_plan') && set.includes('random_page_cost=1.1'), set.join(', '));
  assert.ok(set.includes('pgrst.db_pre_request=public.before_request'), 'the queue is still there');
});
