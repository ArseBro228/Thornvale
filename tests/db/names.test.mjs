// v0.39.2: the name of a piece from the workshops says what its body is made of: oak planks make an Oak Quarterstaff, not a Yew one. The badge beside it and the "Body" tiles of the workshop ask the same function.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const src = (f) => readFileSync(new URL('../../src/lib/' + f, import.meta.url), 'utf8');
const words = Function(`return ${/WORDS: Record<string, string\[\]> = (\{[\s\S]*?\n\});/.exec(src('shapesdata.ts'))[1]}`)();
/** bodyFamily() of the client, with what it needs. */
const bodyFamily = (() => {
  const s = src('temper.ts'), a = s.indexOf('const WOODEN ='), fn = s.indexOf('export function bodyFamily'), b = s.indexOf('\n}\n', fn) + 3;
  return Function(stripTypeScriptTypes(s.slice(a, b)).replace(/export /g, '') + '\nreturn bodyFamily;')();
})();
const OF = { ingot: ['metal', 'plate', 'tool'], plank: ['wood'], leather: ['hide'], cloth: ['cloth'], cutgem: ['gem'] };
/** The materials a name speaks of: [family, tier]. "Ironwood" is a wood, not iron, and "Thornheart" no heart. */
const spoken = (name) => Object.entries(OF).flatMap(([fam, mats]) => mats.flatMap((m) => words[m].flatMap((w, i) => (new RegExp(`(^|[^\\w])${w}(?!\\w)`, 'i').test(name) ? [[fam, i + 1, w]] : []))));

test('no name of the workshops speaks of a material the piece is not made of', async () => {
  const rows = await sql(`select t.*, r.tier, r.name rname, r.inputs from public.recipes r join public.item_templates t on t.id = r.out_id where r.out_kind = 'item' order by t.id`);
  assert.ok(rows.length > 1700, `${rows.length}`);
  const wrong = [], other = [];
  let told = 0;
  for (const t of rows) {
    assert.equal(t.rname, t.name, `${t.id}: the recipe and the piece have one name`);
    const fam = bodyFamily(t), says = spoken(t.name);
    if (!says.length) continue;
    told++;
    if (!says.some(([f, n]) => f === fam && n === t.tier)) wrong.push(`${t.id} "${t.name}" is made of ${fam} ${t.tier}, but speaks of ${says.map(([f, n, w]) => `${w} (${f} ${n})`)}`);
    if (!Object.keys(t.inputs).some((k) => k.startsWith(fam + '_')) && !['hide', 'cloth', 'ingot'].includes(fam)) other.push(`${t.id}: ${fam} is not in the recipe ${JSON.stringify(t.inputs)}`);
  }
  assert.deepEqual(wrong, []);
  assert.deepEqual(other, []);
  assert.ok(told > 1500, `${told} names speak of a material`);
});

test('a shape carries the word of the same material as its pattern', async () => {
  const mats = { ingot: ['metal', 'plate', 'tool', 'arrow'], plank: ['wood', 'carved'], leather: ['hide'], cloth: ['cloth'], cutgem: ['gem'] };
  for (const { t, family, mats: m } of await sql(`select to_jsonb(t) t, public.shape_family(t) family, (select array_agg(distinct s.mat) from public.shapes s where s.family = public.shape_family(t)) mats
      from (select distinct on (public.shape_family(x)) x.* from public.item_templates x join public.recipes r on r.out_id = x.id where r.out_kind = 'item' and public.shape_family(x) is not null order by public.shape_family(x), x.id) t`))
    assert.ok(m.every((x) => mats[bodyFamily(t)].includes(x)), `${family}: the body is ${bodyFamily(t)}, the names take ${m}`);
});

test('an oak quarterstaff: made of oak, and called so in any shape', async () => {
  const p = await Player.create('Naming');
  const [r] = await sql(`select r.id, r.inputs, t.name from public.recipes r join public.item_templates t on t.id = r.out_id where t.wtype = 'qstaff' and r.tier = 2`);
  assert.equal(r.name, 'Oak Quarterstaff');
  assert.ok('plank_2' in r.inputs);
  const id = Object.values((await sql(`select public.shape_template('shop_qstaff_2', 'longstaff')`))[0])[0];
  assert.equal((await sql(`select name from public.item_templates where id = $1`, [id]))[0].name, 'Oak Long Staff');
  assert.ok(p.heroId);
});

test('the towns pay about twice as much as before for their orders', async () => {
  const p = await Player.create('Wellpaid');
  await sql(`insert into public.character_proficiencies (character_id, prof_id, xp) select $1, x, public.prof_xp_for(100) from unnest(array['smithing', 'woodworking', 'leatherworking']) x on conflict (character_id, prof_id) do update set xp = excluded.xp`, [p.heroId]);
  let n = 0;
  for (const slot of [1, 2, 3]) for (let i = 0; i < 12; i++) {
    await sql(`delete from public.town_orders where character_id = $1`, [p.heroId]);
    await sql(`select public.town_order_roll(c, 'hearthmoor', 'melee', $2, 0) from public.characters c where c.id = $1`, [p.heroId, slot]);
    const [o] = await sql(`select o.gold::int gold, o.qty * public.town_order_worth(r, o.temper, o.rarity, o.quality)::float worth, public.fight_income(public.tier_level(o.tier))::float fight from public.town_orders o join public.recipes r on r.id = o.recipe where o.character_id = $1`, [p.heroId]);
    if (!o) continue;
    n++;
    const fights = [24, 36, 54][slot - 1] * o.fight;
    assert.ok(o.gold >= 1.25 * o.worth + 0.9 * fights - 6 && o.gold <= 1.25 * o.worth + 1.1 * fights + 6, `slot ${slot}: ${o.gold} gold for ${o.worth} of worth and ${fights} of fights`);
  }
  assert.ok(n >= 30, `${n} orders`);
});
