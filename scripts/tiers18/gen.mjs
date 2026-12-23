// v0.36.8: writes the second half of 0277 (the eight new tiers: materials, gear, recipes, shop prices, tempers and their Ukrainian) from words.mjs.
// node scripts/tiers18/gen.mjs > part-b.sql
import { TIERS, FAMILIES, MATERIALS, TEMPERS } from './words.mjs';
const q = (s) => (s === null || s === undefined ? 'null' : typeof s === 'number' ? String(s) : `'${String(s).replace(/'/g, "''")}'`);
const row = (...v) => '  (' + v.map(q).join(', ') + ')';
const KINDS = Object.keys(MATERIALS);
const word = (t, cls) => ({ metal: t.metal, plate: t.plate, scale: t.scale, robe: t.robe, wood: t.wood, beast: t.beast, gem: t.gem, lens: t.gem })[cls];
// "of the material" in Ukrainian: a hide is "зі шкіри мамута", a gem on a ring "з рубіном", a ground lens "з рубіна".
const uk = (t, cls) => ({ metal: t.uk.ofMetal, plate: t.uk.ofMetal, scale: t.uk.ofMetal, robe: t.uk.robe, wood: t.uk.ofWood, beast: `зі шкіри ${t.uk.beastG}`, gem: t.uk.withGem, lens: t.uk.withGem })[cls];
// The words of the ten tempers of 0273, by the number in the id.
const WORDS10 = {
  ingot: ['Lively', 'Honest', 'Pure', 'Heavy', 'True', 'Angry', 'Barbed', 'Hungry', 'Swift', 'Living'],
  plank: ['Light', 'Stout', 'Springy', 'Patient', 'Stubborn', 'Warm', 'Wild', 'Pale', 'Deep', 'Kind'],
  leather: ['Patched', 'Nimble', 'Weathered', 'Padded', 'Scaly', 'Hot', 'Bristly', 'Sated', 'Towering', 'Faithful'],
};
const CLS = ['metal', 'plate', 'scale', 'robe', 'wood', 'beast', 'gem', 'lens'];

const out = [];
const p = (s) => out.push(s);
p(`-- ---------------------------------------------------------------------------
-- The eight new tiers themselves. Written by scripts/tiers18/gen.mjs from scripts/tiers18/words.mjs.
-- An id ends in the NUMBER of the material (11 to 18), because the numbers 8, 9 and 10 were taken long ago; mat_no() and no_tier() translate.
-- ---------------------------------------------------------------------------
drop table if exists pg_temp.t18_word; drop table if exists pg_temp.t18_fam; drop table if exists pg_temp.t18_mat; drop table if exists pg_temp.t18_new; drop table if exists pg_temp.t18_old;
create temp table t18_old (en text, uk text);
insert into t18_old values ('Void Essence', 'Есенція порожнечі'), ('Celestial Essence', 'Небесна есенція'), ('Heartstone Essence', 'Есенція серцекаменю');
create temp table t18_word (no int, lv int, cls text, en text, uk text);
insert into t18_word values
${TIERS.flatMap((t) => CLS.map((c) => row(t.no, t.lv, c, word(t, c), uk(t, c)))).join(',\n')};
create temp table t18_fam (fam text, cls text, en text, uk text);
insert into t18_fam values
${Object.entries(FAMILIES).map(([f, v]) => row(f, ...v)).join(',\n')};
create temp table t18_mat (no int, kind text, en text, uk text);
insert into t18_mat values
${TIERS.flatMap((t) => KINDS.map((k) => row(t.no, k, ...MATERIALS[k](t)))).join(',\n')};
create temp table t18_new (no int, lv int, arrow text, arrow_en text, arrow_uk text, flavor text, flavor_uk text);
insert into t18_new values
${TIERS.map((t) => row(t.no, t.lv, 'arrows_' + t.arrow, `Quiver of ${t.metal} Arrows`, `Сагайдак стріл ${t.uk.ofMetal}`, t.flavor, t.uk.flavor)).join(',\n')};
`);
p(`-- Materials.
insert into public.resources (id, name, kind, tier, value, sort, trade_grp)
select m.kind || '_' || m.no, m.en, m.kind, public.no_tier(m.no), public.material_worth(m.kind, public.no_tier(m.no)), 0, o.trade_grp
  from t18_mat m join public.resources o on o.id = m.kind || '_10'
on conflict (id) do nothing;
-- In every list a kind stands together and climbs by tier.
update public.resources r set sort = s.sort
  from (select id, 11 + 18 * (array_position(array['ore', 'gem', 'wood', 'herb', 'hide', 'ingot', 'cutgem', 'plank', 'leather', 'essence'], kind) - 1) + tier - 1 sort
          from public.resources where kind in ('ore', 'gem', 'wood', 'herb', 'hide', 'ingot', 'cutgem', 'plank', 'leather', 'essence')) s
 where s.id = r.id and r.sort is distinct from s.sort;

-- Gear: every number stands on the line through its two neighbours (30, 40, 50 and 60), and past 60 the line goes on.
-- lo and hi are the numbers of the two known pieces, x how far from the first to the second.
drop table if exists pg_temp.t18_line;
create temp table t18_line as
select no, lv, public.no_tier(no) rank,
       case when lv < 40 then 7 when lv < 50 then 8 else 9 end lo,
       case when lv < 40 then 8 when lv < 50 then 9 else 10 end hi,
       case when lv < 40 then (lv - 30) / 10.0 when lv < 50 then (lv - 40) / 10.0 else (lv - 50) / 10.0 end x
  from t18_new;
create or replace function pg_temp.t18_mix(a jsonb, b jsonb, x numeric) returns jsonb language sql as $f$
  select jsonb_object_agg(k, case
    when jsonb_typeof(b -> k) = 'number' and jsonb_typeof(a -> k) = 'number' then
      to_jsonb(trim_scale(round((a ->> k)::numeric + ((b ->> k)::numeric - (a ->> k)::numeric) * x, case when k in ('speed', 'spikes', 'spell_power', 'mount_speed') then 3 else 0 end)))
    when jsonb_typeof(b -> k) = 'object' and jsonb_typeof(a -> k) = 'object' then coalesce((select jsonb_object_agg(e.key, round(coalesce((a -> k ->> e.key)::numeric, 0) + (e.value::numeric - coalesce((a -> k ->> e.key)::numeric, 0)) * x, 3)::float8) from jsonb_each_text(b -> k) e), '{}')
    else b -> k end) from jsonb_object_keys(b) k
$f$;
insert into public.item_templates
select n.*
  from t18_line l
  cross join t18_fam f
  join t18_word w on w.no = l.no and w.cls = f.cls
  join t18_new t on t.no = l.no
  join public.item_templates a on a.id = f.fam || '_' || l.lo
  join public.item_templates b on b.id = f.fam || '_' || l.hi
  cross join lateral jsonb_populate_record(null::public.item_templates, pg_temp.t18_mix(to_jsonb(a), to_jsonb(b), l.x) || jsonb_build_object(
    'id', f.fam || '_' || l.no, 'name', replace(f.en, '#', w.en),
    'flavor', case when b.flavor like 'Market-made%' then t.flavor else b.flavor end,
    'min_level', case when b.min_level > 1 then l.lv else b.min_level end,
    'prof_level', case when b.prof_level > 0 then public.prof_need(l.rank) else 0 end,
    'tool_tier', case when b.tool_tier is null then null else l.rank end, 'made_value', 0)) n
on conflict (id) do nothing;
insert into public.item_templates
select n.*
  from t18_line l
  join t18_new t on t.no = l.no
  join public.item_templates a on a.id = (array['arrows_thorn', 'arrows_dusk', 'arrows_sky'])[l.lo - 6]
  join public.item_templates b on b.id = (array['arrows_dusk', 'arrows_sky', 'arrows_heart'])[l.hi - 7]
  cross join lateral jsonb_populate_record(null::public.item_templates, pg_temp.t18_mix(to_jsonb(a), to_jsonb(b), l.x) || jsonb_build_object(
    'id', t.arrow, 'name', t.arrow_en, 'flavor', t.flavor, 'min_level', l.lv)) n
on conflict (id) do nothing;

-- The shops sell what a hero of level 35 to 70 wears; the three highest tiers are only made by hand.
insert into public.shop_stock (npc, item_id, price, sort)
select b.npc, regexp_replace(b.item_id, '_10$', '_' || l.no), round(a.price + (b1.price - a.price) * l.x)::int, 0
  from t18_line l
  join public.shop_stock b on b.item_id like 'shop\\_%\\_10'
  join public.shop_stock a on a.npc = b.npc and a.item_id = regexp_replace(b.item_id, '_10$', '_' || l.lo)
  join public.shop_stock b1 on b1.npc = b.npc and b1.item_id = regexp_replace(b.item_id, '_10$', '_' || l.hi)
 where l.no <= 15
on conflict (npc, item_id) do nothing;
insert into public.shop_stock (npc, item_id, price, sort)
select 'fletcher', t.arrow, round(a.price + (b.price - a.price) * l.x)::int, 0
  from t18_line l join t18_new t on t.no = l.no
  join public.shop_stock a on a.npc = 'fletcher' and a.item_id = (array['arrows_thorn', 'arrows_dusk', 'arrows_sky'])[l.lo - 6]
  join public.shop_stock b on b.npc = 'fletcher' and b.item_id = (array['arrows_dusk', 'arrows_sky', 'arrows_heart'])[l.hi - 7]
 where l.no <= 15
on conflict (npc, item_id) do nothing;
-- From tier 8 on the shelves are 500 apart again, like below it.
update public.shop_stock s set sort = q.sort
  from (select x.npc, x.item_id, b.sort + 500 * (public.no_tier(substring(x.item_id from '_(\\d+)$')::int) - 7) sort
          from public.shop_stock x join public.shop_stock b on b.npc = x.npc and b.item_id = regexp_replace(x.item_id, '_\\d+$', '_7')
         where x.item_id ~ '^shop_.*_(8|9|1\\d)$'
        union all
        select x.npc, x.item_id, 3250 + 500 * (public.level_tier(t.min_level) - 7) from public.shop_stock x join public.item_templates t on t.id = x.item_id
         where x.npc = 'fletcher' and t.slot = 'arrows' and t.min_level > 30) q
 where s.npc = q.npc and s.item_id = q.item_id and s.sort is distinct from q.sort;

-- Recipes, on the pattern of number 10. Making a piece needs the skill of its tier; refining about 0.6 of it (and 75, 80, 85 for the three highest).
create or replace function pg_temp.t18_refine(rank int) returns int language sql as $f$ select case when rank > 15 then 75 + 5 * (rank - 16) else round(0.6 * public.prof_need(rank))::int end $f$;
update public.recipes set sort = sort * 100 where (select max(sort) from public.recipes) < 5000;   -- room for 18 tiers in every family
insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station, pattern)
select regexp_replace(b.id, '_10$', '_' || l.no),
       case when b.out_kind = 'item' then i.name when b.id like 'r\\_transmute%' then 'Transmute ' || o.name when b.id like 'r\\_essence%' then 'Fuse ' || o.name else o.name end,
       b.kind, b.out_kind, regexp_replace(b.out_id, '_10$', '_' || l.no), b.out_qty,
       replace(b.inputs::text, '_10"', '_' || l.no || '"')::jsonb, b.gold, l.rank, b.sort, b.prof,
       case when b.kind = 'material' then pg_temp.t18_refine(l.rank) else public.prof_need(l.rank) end, b.station,
       replace(b.pattern::text, '_10"', '_' || l.no || '"')::jsonb
  from t18_line l
  join public.recipes b on b.id ~ '_10$' and b.out_id ~ '_10$' and b.id not like 'r\\_essence\\_down%'
  left join public.item_templates i on b.out_kind = 'item' and i.id = regexp_replace(b.out_id, '_10$', '_' || l.no)
  left join public.resources o on b.out_kind = 'resource' and o.id = regexp_replace(b.out_id, '_10$', '_' || l.no)
on conflict (id) do nothing;
insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station, pattern)
select 'r_' || t.arrow, t.arrow_en, b.kind, b.out_kind, t.arrow, b.out_qty,
       replace(b.inputs::text, '_10"', '_' || l.no || '"')::jsonb, b.gold, l.rank, b.sort, b.prof, public.prof_need(l.rank), b.station, replace(b.pattern::text, '_10"', '_' || l.no || '"')::jsonb
  from t18_line l join t18_new t on t.no = l.no join public.recipes b on b.id = 'r_arrows_heart'
on conflict (id) do nothing;
insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station, pattern)
select 'r_essence_down_' || r.id_no, 'Split', b.kind, 'resource', 'essence_' || r.id_no, 2, '{}', 1, r.tier, b.sort, b.prof, 0, b.station, '{}'
  from (select substring(id from 9)::int id_no, tier from public.resources where kind = 'essence') r join public.recipes b on b.id = 'r_essence_down_9'
 where r.id_no >= 10 and r.tier < 18
on conflict (id) do nothing;
-- Fusing, splitting and transmuting go from tier to tier, so the chain runs through the new ones: 7, 11, 8, 12, 9, 13, 10, 14 ... by number.
update public.recipes x set inputs = q.inp, name = q.name, pattern = jsonb_build_object('in', q.inp, 'gold', x.pattern -> 'gold')
  from (select x.id, jsonb_build_object(k.id, k.qty) inp, k.word || (select name from public.resources where id = case when x.id like 'r\\_essence\\_down%' then k.id else x.out_id end) as name
          from public.recipes x
          cross join lateral (select case when x.id like 'r\\_transmute%' then 'herb_' || public.mat_no(x.tier - 1) when x.id like '%\\_up\\_%' then 'essence_' || public.mat_no(x.tier - 1) else 'essence_' || public.mat_no(x.tier + 1) end id,
                                     case when x.id like '%\\_down\\_%' then 1 else 3 end qty,
                                     case when x.id like 'r\\_transmute%' then 'Transmute ' when x.id like '%\\_up\\_%' then 'Fuse ' else 'Split ' end word) k
         where x.id ~ '^r_(essence_(up|down)|transmute_herb)_\\d+$') q
 where x.id = q.id and (x.name is distinct from q.name or not (x.pattern -> 'in') @> q.inp);
-- In every family the recipes climb by tier.
update public.recipes x set sort = q.sort
  from (select id, 100 * (min(sort) over (partition by case when id like 'r\\_arrows%' then 'r_arrows' else regexp_replace(id, '_\\d+$', '') end) / 100) + tier sort
          from public.recipes where id ~ '_\\d+$' or id like 'r\\_arrows%') q
 where x.id = q.id and x.sort is distinct from q.sort;
do $$ begin perform public.recipes_price(); end $$;

-- A temper for every new metal, wood and leather.
insert into public.tempers (id, family, tier, word, w_key, w_lo, w_hi, a_key, a_lo, a_hi, s_key, s_lo, s_hi) values
${TEMPERS.map(([id, w, wk, ak, sk]) => { const [f, n] = id.split('_'); return `  (${q(id)}, ${q(f)}, public.no_tier(${n}), ${q(w)}, ${[wk, ak, sk].flatMap((x) => x ?? [null, null, null]).map(q).join(', ')})`; }).join(',\n')}
on conflict (id) do nothing;

-- The word itself, for the names of items (temper_word of 0273).
create or replace function public.temper_word(p_temper text) returns text language sql immutable set search_path to 'public' as $$
${['ingot', 'plank', 'leather'].map((f, i) => `  ${i ? 'union all ' : ''}select (array[${WORDS10[f].concat(TEMPERS.filter(([id]) => id.startsWith(f + '_')).sort((a, b) => +a[0].split('_')[1] - +b[0].split('_')[1]).map((t) => t[1])).map(q).join(', ')}])[substr(p_temper, ${f.length + 2})::int] where p_temper like '${f}\\_%'`).join('\n')}
$$;
revoke all on function public.temper_word(text) from public, anon, authenticated;

-- Their names in Ukrainian, built from the same words.
with t(en, uk) as (
  select replace(f.en, '#', w.en), replace(f.uk, '#', w.uk) from t18_fam f join t18_word w on w.cls = f.cls
  union select en, uk from t18_mat
  union select arrow_en, arrow_uk from t18_new
  union select flavor, flavor_uk from t18_new
  union select 'Fuse ' || r.name, 'Сплавити: ' || coalesce(m.uk, o.uk) from public.resources r left join t18_mat m on m.kind = r.kind and m.en = r.name left join t18_old o on o.en = r.name where r.kind = 'essence' and coalesce(m.uk, o.uk) is not null
  union select 'Split ' || r.name, 'Розділити: ' || coalesce(m.uk, o.uk) from public.resources r left join t18_mat m on m.kind = r.kind and m.en = r.name left join t18_old o on o.en = r.name where r.kind = 'essence' and coalesce(m.uk, o.uk) is not null
  union select 'Transmute ' || en, 'Трансмутація: ' || uk from t18_mat where kind = 'herb'
), langs(code) as (
  select code from public.languages where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.en, t.uk, t.en, 'v0.36.8 migration' from t cross join langs l
  on conflict (lang, section, key) do update set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);
drop table if exists pg_temp.t18_word; drop table if exists pg_temp.t18_fam; drop table if exists pg_temp.t18_mat; drop table if exists pg_temp.t18_new; drop table if exists pg_temp.t18_line; drop table if exists pg_temp.t18_old;
`);
process.stdout.write(out.join('\n'));
