-- v0.21.7: Fishing and ingredients (level 70 plan, stage 5).
-- 1. Fishing, a fifth gathering profession: fishing spots by the water in about half the lands (sea shores, lakes and
--    rivers, fen pools, ice holes), fishing rods (tool slot, tiers 1-10), a Master Angler in every city with masters.
-- 2. Ingredients: 103 food resources of 10 tiers from six sources: fishing, monsters (meat and more from beasts),
--    herb glades (culinary herbs, spices, berries), timberwoods (nuts, mushrooms, fruit, sap, honey), mines (salt) and
--    farms (the new Grocer in every city). Each carries 8 virtues and 6 tastes for the Cooking formula of the next
--    update, and nourishment, hydration, toxicity and spoil time for a later survival system (not used yet).
-- Re-runnable.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- Checks that list every kind
-- ---------------------------------------------------------------------------------------------------------------
alter table public.zones drop constraint if exists zones_gather_check;
alter table public.zones add constraint zones_gather_check check (gather = any (array['mine', 'forest', 'herbs', 'water']));
alter table public.zones add column if not exists water text check (water in ('sea', 'lake', 'river', 'marsh', 'ice'));
comment on column public.zones.water is 'v0.21.7: the kind of water at a fishing spot (gather = water): sea, lake, river, marsh or ice';
alter table public.item_templates drop constraint if exists item_templates_tool_kind_check;
alter table public.item_templates add constraint item_templates_tool_kind_check check (tool_kind = any (array['pick', 'axe', 'sickle', 'skinknife',
  'hammer', 'saw', 'knife', 'needle', 'mortar', 'chisel', 'rod', 'fishrod']));
alter table public.inventory drop constraint if exists inventory_equip_slot_check;
alter table public.inventory add constraint inventory_equip_slot_check check (equip_slot = any (array['head', 'shoulders', 'chest', 'hands', 'legs',
  'feet', 'ring1', 'ring2', 'necklace', 'artifact', 'hand1', 'hand2', 'backpack', 'belt', 'mount', 'tool_pick', 'tool_axe', 'tool_sickle',
  'tool_skinknife', 'tool_hammer', 'tool_saw', 'tool_knife', 'tool_needle', 'tool_mortar', 'tool_chisel', 'tool_rod', 'tool_fishrod']));
do $$
declare cn text;
begin
  select conname into cn from pg_constraint where conrelid = 'public.resources'::regclass and contype = 'c' and pg_get_constraintdef(oid) like '%kind%';
  if cn is not null then execute format('alter table public.resources drop constraint %I', cn); end if;
  select conname into cn from pg_constraint where conrelid = 'public.city_spots'::regclass and contype = 'c' and pg_get_constraintdef(oid) like '%kind%';
  if cn is not null then execute format('alter table public.city_spots drop constraint %I', cn); end if;
end $$;
alter table public.resources add constraint resources_kind_check check (kind = any (array['ore', 'gem', 'wood', 'herb', 'hide', 'ingot',
  'cutgem', 'plank', 'leather', 'essence', 'food']));
alter table public.city_spots add constraint city_spots_kind_check check (kind = any (array['gate', 'quests', 'apothecary', 'smith', 'auction',
  'trainer', 'guild', 'stable', 'shop', 'craft', 'tavern', 'junk', 'master', 'grocer']));

-- ---------------------------------------------------------------------------------------------------------------
-- The profession and its tool
-- ---------------------------------------------------------------------------------------------------------------
insert into public.proficiencies (id, name, kind, blurb, sort)
values ('fishing', 'Fishing', 'gathering', 'Fish, shellfish, roe and seaweed from shores, lakes, fens and ice. Needed for better rods.', 5)
on conflict (id) do nothing;

create or replace function public.gather_kind_tool(p_gather text) returns text language sql immutable as $$
  select case p_gather when 'mine' then 'pick' when 'forest' then 'axe' when 'water' then 'fishrod' else 'sickle' end
$$;
create or replace function public.gather_prof(p_gather text) returns text language sql immutable as $$
  select case p_gather when 'mine' then 'mining' when 'forest' then 'woodcutting' when 'water' then 'fishing' else 'herbalism' end
$$;
create or replace function public.prof_tool(p_prof text) returns text language sql immutable as $$
  select case p_prof when 'mining' then 'pick' when 'woodcutting' then 'axe' when 'herbalism' then 'sickle'
    when 'skinning' then 'skinknife' when 'smithing' then 'hammer' when 'woodworking' then 'saw' when 'leatherworking' then 'knife'
    when 'tailoring' then 'needle' when 'alchemy' then 'mortar' when 'gemcutting' then 'chisel' when 'enchanting' then 'rod'
    when 'fishing' then 'fishrod' end
$$;
create or replace function public.tool_prof(p_kind text) returns text language sql immutable as $$
  select case p_kind when 'pick' then 'mining' when 'axe' then 'woodcutting' when 'sickle' then 'herbalism'
    when 'skinknife' then 'skinning' when 'hammer' then 'smithing' when 'saw' then 'woodworking' when 'knife' then 'leatherworking'
    when 'needle' then 'tailoring' when 'mortar' then 'alchemy' when 'chisel' then 'gemcutting' when 'rod' then 'enchanting'
    when 'fishrod' then 'fishing' end
$$;

-- Fishing rods: copied from the sickles (same tiers, levels, needs and value), made of wood at the General Workshop.
insert into public.item_templates
select (jsonb_populate_record(t, jsonb_build_object(
          'id', 'tool_fishrod_' || t.tool_tier,
          'name', replace(p.name, ' Plank', '') || ' Fishing Rod',
          'tool_kind', 'fishrod', 'prof', 'fishing',
          'flavor', 'Patience on a stick. The line is the easy part; waiting is the craft.'))).*
  from public.item_templates t join public.resources p on p.id = 'plank_' || t.tool_tier
 where t.tool_kind = 'sickle'
on conflict (id) do nothing;
insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station)
select 'r_tool_fishrod_' || r.tier, i.name, r.kind, r.out_kind, 'tool_fishrod_' || r.tier, r.out_qty,
       jsonb_build_object('plank_' || r.tier, 2, 'leather_' || r.tier, 1), r.gold, r.tier, r.sort + 1, 'woodworking', r.prof_level, r.station
  from public.recipes r join public.item_templates i on i.id = 'tool_fishrod_' || r.tier
 where r.out_id = 'tool_sickle_' || r.tier
on conflict (id) do nothing;
insert into public.shop_stock (npc, item_id, price, sort)
select s.npc, replace(s.item_id, 'sickle', 'fishrod'), s.price, s.sort + 1 from public.shop_stock s where s.item_id like 'tool\_sickle\_%'
on conflict do nothing;

-- Masters: three lessons like every gathering trade, and a Master Angler next to the other masters.
insert into public.trainings (id, master, kind, name, blurb, effect, per_rank, max_rank, cost, req_level, req_step, role, mastery, sort)
select replace(t.id, 'herbalism', 'fishing'), 'fishing', t.kind, t.name, t.blurb, t.effect, t.per_rank, t.max_rank, t.cost, t.req_level,
       t.req_step, t.role, t.mastery, t.sort
  from public.trainings t where t.master = 'herbalism'
on conflict (id) do nothing;
insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort, station)
select s.city || '_master_fishing', s.city, 'Master Angler', 'master', 'fishing', s.area, s.x + 18, s.y, 'Brina Saltline can feel a bite through a mile of line and a bad mood.', 43, null
  from public.city_spots s where s.kind = 'master' and s.npc = 'mining'
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------------------------------------------
-- Ingredients
-- ---------------------------------------------------------------------------------------------------------------
create table if not exists public.ingredients (
  id text primary key references public.resources (id) on delete cascade,
  family text not null,          -- fish, shellfish, roe, seaweed, meat, fat, egg, honey, bone, venom, spice, greens, fruit, nut, mushroom, sap, salt, grain, veg, dairy, legume, water
  source text not null check (source in ('fishing', 'monster', 'herbs', 'forest', 'mine', 'farm')),
  waters text[],                 -- fishing: sea, fresh, marsh, ice
  virtues jsonb not null default '{}',   -- hearty vigor bright fiery stony keen swift lucky
  tastes jsonb not null default '{}',    -- savory sweet sour bitter spicy salty
  nourish int not null default 0,        -- for a later hunger meter (not used yet)
  hydrate int not null default 0,        -- for a later thirst meter (not used yet)
  toxicity int not null default 0,       -- for later food sickness (not used yet)
  spoil_hours int not null default 999   -- for later spoilage (not used yet)
);
comment on table public.ingredients is 'v0.21.7: cooking ingredients (resources of kind food) and their numbers for the Cooking formula';
alter table public.ingredients enable row level security;
drop policy if exists "content is public" on public.ingredients;
create policy "content is public" on public.ingredients for select using (true);
grant select on public.ingredients to anon, authenticated;

create temp table tv_ing (id text, name text, tier int, value int, family text, source text, waters text[], virtues jsonb, tastes jsonb,
                          nourish int, hydrate int, toxicity int, spoil_hours int) on commit drop;
insert into tv_ing values
('ing_mud_minnow', 'Mud Minnow', 1, 1, 'fish', 'fishing', array['fresh'], '{"hearty": 3, "vigor": 1.5}', '{"savory": 2}', 30, 5, 0, 24),
('ing_shore_sprat', 'Shore Sprat', 1, 1, 'fish', 'fishing', array['sea'], '{"vigor": 3, "hearty": 1.5}', '{"savory": 2, "salty": 1}', 30, 5, 0, 24),
('ing_bog_loach', 'Bog Loach', 1, 1, 'fish', 'fishing', array['marsh'], '{"stony": 3, "hearty": 1.5}', '{"savory": 2, "bitter": 1}', 30, 5, 0, 24),
('ing_kelp_strand', 'Kelp Strand', 1, 1, 'seaweed', 'fishing', array['sea'], '{"vigor": 3, "bright": 1.5}', '{"salty": 2, "bitter": 1}', 18, 10, 0, 72),
('ing_brook_perch', 'Brook Perch', 2, 2, 'fish', 'fishing', array['fresh'], '{"keen": 3, "hearty": 1.5}', '{"savory": 2}', 30, 5, 0, 24),
('ing_silver_herring', 'Silver Herring', 2, 2, 'fish', 'fishing', array['sea'], '{"bright": 3, "vigor": 1.5}', '{"savory": 2, "salty": 1}', 30, 5, 0, 24),
('ing_reed_eel', 'Reed Eel', 2, 2, 'fish', 'fishing', array['marsh'], '{"swift": 3, "hearty": 1.5}', '{"savory": 2, "sweet": 1}', 30, 5, 0, 24),
('ing_rock_mussel', 'Rock Mussel', 2, 2, 'shellfish', 'fishing', array['sea'], '{"stony": 3, "vigor": 1.5}', '{"savory": 2, "salty": 1}', 18, 5, 1, 24),
('ing_stream_trout', 'Stream Trout', 3, 4, 'fish', 'fishing', array['fresh'], '{"swift": 3, "keen": 1.5}', '{"savory": 2}', 30, 5, 0, 24),
('ing_striped_mackerel', 'Striped Mackerel', 3, 4, 'fish', 'fishing', array['sea'], '{"fiery": 3, "hearty": 1.5}', '{"savory": 2, "salty": 1}', 30, 5, 0, 24),
('ing_frost_smelt', 'Frost Smelt', 3, 4, 'fish', 'fishing', array['ice'], '{"bright": 3, "swift": 1.5}', '{"savory": 2, "salty": 1}', 30, 5, 0, 24),
('ing_pond_crayfish', 'Pond Crayfish', 3, 4, 'shellfish', 'fishing', array['fresh'], '{"keen": 3, "stony": 1.5}', '{"savory": 2, "sweet": 1}', 18, 5, 1, 24),
('ing_greenback_pike', 'Greenback Pike', 4, 8, 'fish', 'fishing', array['fresh'], '{"fiery": 3, "keen": 1.5}', '{"savory": 2}', 30, 5, 0, 24),
('ing_red_bream', 'Red Bream', 4, 8, 'fish', 'fishing', array['sea'], '{"hearty": 3, "lucky": 1.5}', '{"savory": 2, "sweet": 1}', 30, 5, 0, 24),
('ing_ice_char', 'Ice Char', 4, 8, 'fish', 'fishing', array['ice'], '{"stony": 3, "bright": 1.5}', '{"savory": 2}', 30, 5, 0, 24),
('ing_herring_roe', 'Herring Roe', 4, 8, 'roe', 'fishing', array['sea'], '{"lucky": 3, "bright": 1.5}', '{"salty": 2}', 18, 5, 0, 24),
('ing_golden_carp', 'Golden Carp', 5, 16, 'fish', 'fishing', array['fresh'], '{"lucky": 3, "hearty": 1.5}', '{"savory": 2, "sweet": 1}', 30, 5, 0, 24),
('ing_saltcod', 'Saltcod', 5, 16, 'fish', 'fishing', array['sea'], '{"hearty": 3, "stony": 1.5}', '{"salty": 2}', 30, 5, 0, 24),
('ing_fen_catfish', 'Fen Catfish', 5, 16, 'fish', 'fishing', array['marsh'], '{"vigor": 3, "stony": 1.5}', '{"savory": 2, "bitter": 1}', 30, 5, 0, 24),
('ing_tide_crab', 'Tide Crab', 5, 16, 'shellfish', 'fishing', array['sea'], '{"stony": 3, "keen": 1.5}', '{"savory": 2, "sweet": 1, "salty": 1}', 18, 5, 1, 24),
('ing_lantern_eel', 'Lantern Eel', 6, 32, 'fish', 'fishing', array['fresh'], '{"bright": 3, "swift": 1.5}', '{"savory": 2}', 30, 5, 0, 24),
('ing_bluefin_tunny', 'Bluefin Tunny', 6, 32, 'fish', 'fishing', array['sea'], '{"fiery": 3, "hearty": 1.5}', '{"savory": 2}', 30, 5, 0, 24),
('ing_glacier_salmon', 'Glacier Salmon', 6, 32, 'fish', 'fishing', array['ice'], '{"vigor": 3, "bright": 1.5}', '{"savory": 2, "salty": 1}', 30, 5, 0, 24),
('ing_pearl_oyster', 'Pearl Oyster', 6, 32, 'shellfish', 'fishing', array['sea'], '{"lucky": 3, "stony": 1.5}', '{"salty": 2, "sour": 1}', 18, 5, 1, 24),
('ing_thornback_ray', 'Thornback Ray', 7, 64, 'fish', 'fishing', array['sea'], '{"keen": 3, "fiery": 1.5}', '{"savory": 2, "salty": 1}', 30, 5, 0, 24),
('ing_moonscale_carp', 'Moonscale Carp', 7, 64, 'fish', 'fishing', array['fresh'], '{"bright": 3, "lucky": 1.5}', '{"savory": 2, "sweet": 1}', 30, 5, 0, 24),
('ing_bog_lamprey', 'Bog Lamprey', 7, 64, 'fish', 'fishing', array['marsh'], '{"fiery": 3, "vigor": 1.5}', '{"savory": 2, "bitter": 1}', 30, 5, 0, 24),
('ing_sunken_kelp', 'Sunken Kelp', 7, 64, 'seaweed', 'fishing', array['sea'], '{"vigor": 3, "stony": 1.5}', '{"salty": 2, "bitter": 1}', 18, 10, 0, 72),
('ing_duskfin_grouper', 'Duskfin Grouper', 8, 128, 'fish', 'fishing', array['sea'], '{"hearty": 3, "keen": 1.5}', '{"savory": 2}', 30, 5, 0, 24),
('ing_drowned_sturgeon', 'Drowned Sturgeon', 8, 128, 'fish', 'fishing', array['fresh'], '{"stony": 3, "hearty": 1.5}', '{"savory": 2}', 30, 5, 0, 24),
('ing_black_roe', 'Black Roe', 8, 128, 'roe', 'fishing', array['fresh'], '{"lucky": 3, "bright": 1.5}', '{"salty": 2}', 18, 5, 0, 24),
('ing_varrow_lobster', 'Varrow Lobster', 8, 128, 'shellfish', 'fishing', array['sea'], '{"keen": 3, "hearty": 1.5}', '{"savory": 2, "sweet": 1}', 18, 5, 1, 24),
('ing_dune_pearlfish', 'Dune Pearlfish', 9, 256, 'fish', 'fishing', array['fresh'], '{"swift": 3, "lucky": 1.5}', '{"savory": 2, "sweet": 1}', 30, 5, 0, 24),
('ing_storm_marlin', 'Storm Marlin', 9, 256, 'fish', 'fishing', array['sea'], '{"swift": 3, "fiery": 1.5}', '{"savory": 2}', 30, 5, 0, 24),
('ing_saltflat_shrimp', 'Saltflat Shrimp', 9, 256, 'shellfish', 'fishing', array['sea'], '{"keen": 3, "swift": 1.5}', '{"savory": 2, "salty": 1}', 18, 5, 1, 24),
('ing_glass_eel', 'Glass Eel', 9, 256, 'fish', 'fishing', array['marsh'], '{"bright": 3, "keen": 1.5}', '{"savory": 2, "sweet": 1}', 30, 5, 0, 24),
('ing_thornheart_koi', 'Thornheart Koi', 10, 512, 'fish', 'fishing', array['fresh'], '{"lucky": 3, "bright": 1.5}', '{"savory": 2, "sweet": 1}', 30, 5, 0, 24),
('ing_abyssal_angler', 'Abyssal Angler', 10, 512, 'fish', 'fishing', array['sea'], '{"fiery": 3, "stony": 1.5}', '{"savory": 2, "salty": 1}', 30, 5, 0, 24),
('ing_briar_crab', 'Briar Crab', 10, 512, 'shellfish', 'fishing', array['sea'], '{"stony": 3, "hearty": 1.5}', '{"savory": 2, "spicy": 1}', 18, 5, 1, 24),
('ing_heartstone_caviar', 'Heartstone Caviar', 10, 512, 'roe', 'fishing', array['sea'], '{"bright": 3, "lucky": 1.5}', '{"salty": 2}', 18, 5, 0, 24),
('ing_stringy_meat', 'Stringy Meat', 1, 1, 'meat', 'monster', null, '{"hearty": 3, "stony": 1.5}', '{"savory": 2}', 40, 0, 1, 24),
('ing_lean_game', 'Lean Game', 2, 2, 'meat', 'monster', null, '{"swift": 3, "hearty": 1.5}', '{"savory": 2}', 40, 0, 1, 24),
('ing_venison_cut', 'Venison Cut', 3, 4, 'meat', 'monster', null, '{"vigor": 3, "swift": 1.5}', '{"savory": 2}', 40, 0, 1, 24),
('ing_boar_haunch', 'Boar Haunch', 4, 8, 'meat', 'monster', null, '{"hearty": 3, "fiery": 1.5}', '{"savory": 2}', 40, 0, 1, 24),
('ing_bear_steak', 'Bear Steak', 5, 16, 'meat', 'monster', null, '{"stony": 3, "hearty": 1.5}', '{"savory": 2}', 40, 0, 1, 24),
('ing_wyrm_tail', 'Wyrm Tail', 6, 32, 'meat', 'monster', null, '{"fiery": 3, "stony": 1.5}', '{"savory": 2}', 40, 0, 1, 24),
('ing_thornbeast_loin', 'Thornbeast Loin', 7, 64, 'meat', 'monster', null, '{"hearty": 3, "keen": 1.5}', '{"savory": 2}', 40, 0, 1, 24),
('ing_duskhorn_flank', 'Duskhorn Flank', 8, 128, 'meat', 'monster', null, '{"stony": 3, "vigor": 1.5}', '{"savory": 2}', 40, 0, 1, 24),
('ing_sandstrider_rump', 'Sandstrider Rump', 9, 256, 'meat', 'monster', null, '{"swift": 3, "fiery": 1.5}', '{"savory": 2}', 40, 0, 1, 24),
('ing_briarbeast_heart', 'Briarbeast Heart', 10, 512, 'meat', 'monster', null, '{"fiery": 3, "hearty": 1.5}', '{"savory": 2}', 40, 0, 1, 24),
('ing_tallow', 'Tallow', 2, 2, 'fat', 'monster', null, '{"hearty": 3, "vigor": 1.5}', '{"savory": 2}', 30, 0, 0, 240),
('ing_wild_eggs', 'Wild Eggs', 3, 4, 'egg', 'monster', null, '{"vigor": 3, "keen": 1.5}', '{"savory": 2, "sweet": 1}', 20, 2, 0, 96),
('ing_honeycomb', 'Honeycomb', 3, 4, 'honey', 'monster', null, '{"lucky": 3, "vigor": 1.5}', '{"sweet": 2}', 20, 2, 0, 999),
('ing_marrow_bones', 'Marrow Bones', 5, 16, 'bone', 'monster', null, '{"stony": 3, "hearty": 1.5}', '{"savory": 2}', 25, 5, 0, 72),
('ing_venom_gland', 'Venom Gland', 6, 32, 'venom', 'monster', null, '{"fiery": 3, "keen": 1.5}', '{"spicy": 2, "bitter": 1}', 2, 0, 6, 48),
('ing_roc_egg', 'Roc Egg', 8, 128, 'egg', 'monster', null, '{"hearty": 3, "lucky": 1.5}', '{"savory": 2, "sweet": 1}', 45, 4, 0, 96),
('ing_wyrm_fat', 'Wyrm Fat', 9, 256, 'fat', 'monster', null, '{"fiery": 3, "hearty": 1.5}', '{"savory": 2}', 40, 0, 1, 240),
('ing_wild_garlic', 'Wild Garlic', 1, 1, 'spice', 'herbs', null, '{"vigor": 3, "stony": 1.5}', '{"spicy": 2, "savory": 1}', 5, 2, 0, 120),
('ing_bramble_berries', 'Bramble Berries', 2, 2, 'fruit', 'herbs', null, '{"lucky": 3, "swift": 1.5}', '{"sweet": 2, "sour": 1}', 12, 8, 0, 48),
('ing_thyme_sprig', 'Thyme Sprig', 3, 4, 'spice', 'herbs', null, '{"keen": 3, "vigor": 1.5}', '{"bitter": 2}', 5, 2, 0, 120),
('ing_bitter_greens', 'Bitter Greens', 4, 8, 'greens', 'herbs', null, '{"vigor": 3, "bright": 1.5}', '{"bitter": 2}', 12, 8, 0, 48),
('ing_firepepper', 'Firepepper', 5, 16, 'spice', 'herbs', null, '{"fiery": 3, "swift": 1.5}', '{"spicy": 2}', 5, 2, 0, 120),
('ing_saffron_thread', 'Saffron Thread', 6, 32, 'spice', 'herbs', null, '{"bright": 3, "lucky": 1.5}', '{"sweet": 2, "bitter": 1}', 5, 2, 0, 120),
('ing_thornberry', 'Thornberry', 7, 64, 'fruit', 'herbs', null, '{"keen": 3, "fiery": 1.5}', '{"sour": 2, "spicy": 1}', 12, 8, 0, 48),
('ing_duskmint', 'Duskmint', 8, 128, 'spice', 'herbs', null, '{"bright": 3, "swift": 1.5}', '{"sweet": 2, "bitter": 1}', 5, 2, 0, 120),
('ing_sand_cumin', 'Sand Cumin', 9, 256, 'spice', 'herbs', null, '{"fiery": 3, "keen": 1.5}', '{"spicy": 2, "bitter": 1}', 5, 2, 0, 120),
('ing_heartbloom_petal', 'Heartbloom Petal', 10, 512, 'greens', 'herbs', null, '{"lucky": 3, "hearty": 1.5}', '{"sweet": 2}', 12, 8, 0, 48),
('ing_hazelnuts', 'Hazelnuts', 1, 1, 'nut', 'forest', null, '{"hearty": 3, "keen": 1.5}', '{"savory": 2, "sweet": 1}', 25, 2, 0, 240),
('ing_field_mushrooms', 'Field Mushrooms', 2, 2, 'mushroom', 'forest', null, '{"vigor": 3, "stony": 1.5}', '{"savory": 2}', 12, 2, 1, 48),
('ing_crab_apples', 'Crab Apples', 3, 4, 'fruit', 'forest', null, '{"swift": 3, "vigor": 1.5}', '{"sour": 2, "sweet": 1}', 15, 12, 0, 72),
('ing_maple_sap', 'Maple Sap', 4, 8, 'sap', 'forest', null, '{"lucky": 3, "vigor": 1.5}', '{"sweet": 2}', 10, 8, 0, 240),
('ing_wild_honey', 'Wild Honey', 5, 16, 'honey', 'forest', null, '{"vigor": 3, "lucky": 1.5}', '{"sweet": 2}', 20, 2, 0, 999),
('ing_chestnuts', 'Chestnuts', 6, 32, 'nut', 'forest', null, '{"stony": 3, "hearty": 1.5}', '{"savory": 2, "sweet": 1}', 25, 2, 0, 240),
('ing_thorn_truffle', 'Thorn Truffle', 7, 64, 'mushroom', 'forest', null, '{"bright": 3, "keen": 1.5}', '{"savory": 2, "bitter": 1}', 12, 2, 1, 48),
('ing_dusk_plums', 'Dusk Plums', 8, 128, 'fruit', 'forest', null, '{"swift": 3, "bright": 1.5}', '{"sweet": 2, "sour": 1}', 15, 12, 0, 72),
('ing_date_clusters', 'Date Clusters', 9, 256, 'fruit', 'forest', null, '{"hearty": 3, "swift": 1.5}', '{"sweet": 2}', 15, 12, 0, 72),
('ing_heartwood_figs', 'Heartwood Figs', 10, 512, 'fruit', 'forest', null, '{"lucky": 3, "bright": 1.5}', '{"sweet": 2}', 15, 12, 0, 72),
('ing_rock_salt', 'Rock Salt', 1, 1, 'salt', 'mine', null, '{"stony": 3, "hearty": 1.5}', '{"salty": 2}', 0, -4, 0, 999),
('ing_rose_salt', 'Rose Salt', 4, 8, 'salt', 'mine', null, '{"lucky": 3, "stony": 1.5}', '{"salty": 2}', 0, -4, 0, 999),
('ing_ember_salt', 'Ember Salt', 7, 64, 'salt', 'mine', null, '{"fiery": 3, "stony": 1.5}', '{"salty": 2}', 0, -4, 0, 999),
('ing_heartstone_salt', 'Heartstone Salt', 10, 512, 'salt', 'mine', null, '{"bright": 3, "stony": 1.5}', '{"salty": 2}', 0, -4, 0, 999),
('ing_well_water', 'Well Water', 1, 0, 'water', 'farm', null, '{"vigor": 3}', '{}', 0, 30, 0, 999),
('ing_barley', 'Barley', 1, 1, 'grain', 'farm', null, '{"hearty": 3, "stony": 1.5}', '{"savory": 2}', 25, 0, 0, 999),
('ing_turnips', 'Turnips', 1, 1, 'veg', 'farm', null, '{"hearty": 3, "vigor": 1.5}', '{"savory": 2, "bitter": 1}', 15, 6, 0, 240),
('ing_fresh_milk', 'Fresh Milk', 1, 1, 'dairy', 'farm', null, '{"vigor": 3, "hearty": 1.5}', '{"sweet": 2}', 12, 20, 0, 24),
('ing_hen_eggs', 'Hen Eggs', 1, 1, 'egg', 'farm', null, '{"hearty": 3, "keen": 1.5}', '{"savory": 2}', 18, 2, 0, 96),
('ing_onions', 'Onions', 2, 2, 'veg', 'farm', null, '{"keen": 3, "vigor": 1.5}', '{"spicy": 2, "sour": 1}', 8, 6, 0, 240),
('ing_oats', 'Oats', 2, 2, 'grain', 'farm', null, '{"vigor": 3, "hearty": 1.5}', '{"sweet": 2}', 22, 0, 0, 999),
('ing_wheat_flour', 'Wheat Flour', 3, 4, 'grain', 'farm', null, '{"hearty": 3, "vigor": 1.5}', '{"sweet": 2}', 25, 0, 0, 999),
('ing_cabbage', 'Cabbage', 3, 4, 'veg', 'farm', null, '{"stony": 3, "vigor": 1.5}', '{"savory": 2, "bitter": 1}', 10, 10, 0, 168),
('ing_butter', 'Butter', 4, 8, 'dairy', 'farm', null, '{"hearty": 3, "bright": 1.5}', '{"savory": 2, "salty": 1}', 30, 0, 0, 120),
('ing_carrots', 'Carrots', 4, 8, 'veg', 'farm', null, '{"keen": 3, "swift": 1.5}', '{"sweet": 2}', 12, 8, 0, 240),
('ing_rye', 'Rye', 5, 16, 'grain', 'farm', null, '{"stony": 3, "hearty": 1.5}', '{"sour": 2}', 24, 0, 0, 999),
('ing_leeks', 'Leeks', 5, 16, 'veg', 'farm', null, '{"vigor": 3, "keen": 1.5}', '{"savory": 2}', 10, 8, 0, 168),
('ing_cheese_wheel', 'Cheese Wheel', 6, 32, 'dairy', 'farm', null, '{"stony": 3, "hearty": 1.5}', '{"savory": 2, "salty": 1}', 35, 0, 0, 720),
('ing_pumpkin', 'Pumpkin', 6, 32, 'veg', 'farm', null, '{"hearty": 3, "lucky": 1.5}', '{"sweet": 2}', 18, 10, 0, 336),
('ing_goat_cheese', 'Goat Cheese', 7, 64, 'dairy', 'farm', null, '{"keen": 3, "stony": 1.5}', '{"sour": 2, "salty": 1}', 30, 0, 0, 480),
('ing_red_beans', 'Red Beans', 7, 64, 'legume', 'farm', null, '{"hearty": 3, "stony": 1.5}', '{"savory": 2}', 28, 0, 0, 999),
('ing_bog_potatoes', 'Bog Potatoes', 8, 128, 'veg', 'farm', null, '{"hearty": 3, "vigor": 1.5}', '{"savory": 2}', 30, 4, 0, 480),
('ing_millet', 'Millet', 9, 256, 'grain', 'farm', null, '{"swift": 3, "hearty": 1.5}', '{"sweet": 2}', 26, 0, 0, 999),
('ing_camel_milk', 'Camel Milk', 9, 256, 'dairy', 'farm', null, '{"vigor": 3, "swift": 1.5}', '{"sweet": 2, "sour": 1}', 16, 22, 0, 24),
('ing_thorn_wheat', 'Thorn Wheat', 10, 512, 'grain', 'farm', null, '{"hearty": 3, "fiery": 1.5}', '{"sweet": 2}', 32, 0, 0, 999),
('ing_cradle_beans', 'Cradle Beans', 10, 512, 'legume', 'farm', null, '{"lucky": 3, "hearty": 1.5}', '{"savory": 2}', 30, 0, 0, 999);
insert into public.resources (id, name, kind, tier, value, sort)
select id, name, 'food', tier, value, 300 + row_number() over (order by source, tier, id) from tv_ing
on conflict (id) do update set name = excluded.name, tier = excluded.tier, value = excluded.value;
insert into public.ingredients (id, family, source, waters, virtues, tastes, nourish, hydrate, toxicity, spoil_hours)
select id, family, source, waters, virtues, tastes, nourish, hydrate, toxicity, spoil_hours from tv_ing
on conflict (id) do update set family = excluded.family, source = excluded.source, waters = excluded.waters, virtues = excluded.virtues,
  tastes = excluded.tastes, nourish = excluded.nourish, hydrate = excluded.hydrate, toxicity = excluded.toxicity, spoil_hours = excluded.spoil_hours;

-- ---------------------------------------------------------------------------------------------------------------
-- Fishing spots: by the sea on coasts, fen pools in fens, ice holes on the ice, the sea around the isle and on half
-- of the continent lands, and a lake or river in about a third of the other lands.
-- ---------------------------------------------------------------------------------------------------------------
create temp table tv_fish on commit drop as
select r.id region, r.name, r.min_level,
       coalesce((select max(z.gather_tier) from public.zones z where z.region = r.id and z.gather is not null), public.level_tier(r.min_level)) tier,
       case when r.id = 'hearthmoor_vale' then 'sea'
            when public.on_isle(r.id) then case when abs(hashtext(r.id)) % 2 = 0 then 'river' else 'lake' end
            when r.terrain = 'coast' then 'sea' when r.terrain = 'fen' then 'marsh' when r.terrain = 'ice' then 'ice'
            when r.continent is not null and abs(hashtext(r.id || 'sea')) % 2 = 0 then 'sea'
            when abs(hashtext(r.id || 'fish')) % 3 = 0 then case when abs(hashtext(r.id)) % 2 = 0 then 'river' else 'lake' end end water,
       coalesce(r.entry, (select p.a from public.zone_paths p join public.zones g on g.id = p.b where g.region = r.id and g.gather is not null limit 1)) entry
  from public.regions r
 where r.open and not coalesce(r.water, false)
   and exists (select 1 from public.zones z where z.region = r.id and not z.city and z.gather is null);
delete from tv_fish where water is null or entry is null;

insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region, gather, gather_tier, water)
select 'g_water_' || f.region,
       regexp_replace(f.name, '^The ', '') || case f.water when 'sea' then ' Shore' when 'lake' then ' Lake' when 'river' then ' River'
                                                       when 'marsh' then ' Fen Pools' else ' Ice Holes' end,
       case f.water when 'sea' then 'Rocks and shingle where the sea comes in. Bring a fishing rod: sea fish, shellfish, roe and kelp.'
                    when 'lake' then 'Still water under the reeds. Bring a fishing rod: lake fish and crayfish.'
                    when 'river' then 'A cold, quick river. Bring a fishing rod: river fish, and roe in season.'
                    when 'marsh' then 'Black pools between the tussocks. Bring a fishing rod: eels, loaches and things with whiskers.'
                    else 'Holes cut through the ice. Bring a fishing rod and warm gloves: cold-water fish.' end,
       f.min_level, 60, 3900 + row_number() over (order by f.min_level, f.region), false, f.region, 'water', f.tier, f.water
  from tv_fish f
on conflict (id) do update set water = excluded.water, gather_tier = excluded.gather_tier;
insert into public.zone_paths (a, b, seconds)
select f.entry, 'g_water_' || f.region, 75 from tv_fish f
 where not exists (select 1 from public.zone_paths p where (p.a = f.entry and p.b = 'g_water_' || f.region) or (p.b = f.entry and p.a = 'g_water_' || f.region));

-- ---------------------------------------------------------------------------------------------------------------
-- What a gathering run brings home besides its main resource: the catch at a fishing spot, and now and then
-- something for the pot at the other spots (herbs and berries, nuts and mushrooms, salt).
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.gather_food(cid uuid, z public.zones, p_main int, p_hits int, res jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare pool text[]; grp text; pick text; n int; got int; i int; bag jsonb := '{}'::jsonb; k text; v int; extra numeric; src text;
begin
  if z.gather = 'water' then
    grp := case when z.water in ('lake', 'river') then 'fresh' else coalesce(z.water, 'fresh') end;
    -- fish come three times as often as shellfish, roe and seaweed
    select array_agg(g.id) into pool from public.ingredients g join public.resources r on r.id = g.id
      cross join lateral generate_series(1, case when g.family = 'fish' then 3 else 1 end)
     where g.source = 'fishing' and r.tier = z.gather_tier and grp = any (g.waters);
    if pool is null then
      select array_agg(g.id) into pool from public.ingredients g join public.resources r on r.id = g.id
        cross join lateral generate_series(1, case when g.family = 'fish' then 3 else 1 end)
       where g.source = 'fishing' and r.tier = z.gather_tier and 'fresh' = any (g.waters);
    end if;
    if pool is not null then
      for i in 1 .. coalesce(p_main, 0) loop
        pick := pool[1 + floor(random() * array_length(pool, 1))::int];
        bag := jsonb_set(bag, array[pick], to_jsonb(coalesce((bag ->> pick)::int, 0) + 1));
      end loop;
    end if;
    -- now and then a gem on the hook
    n := 0;
    for i in 1 .. coalesce(p_hits, 0) loop if random() < 0.02 then n := n + 1; end if; end loop;
    if n > 0 then bag := bag || jsonb_build_object('gem_' || z.gather_tier, n); end if;
  else
    src := case z.gather when 'mine' then 'mine' when 'forest' then 'forest' else 'herbs' end;
    extra := case z.gather when 'mine' then 0.06 else 0.12 end;
    select g.id into pick from public.ingredients g join public.resources r on r.id = g.id
     where g.source = src and r.tier <= z.gather_tier order by r.tier desc, g.id limit 1;
    if pick is not null then
      n := 0;
      for i in 1 .. coalesce(p_hits, 0) loop if random() < extra then n := n + 1; end if; end loop;
      if n > 0 then bag := jsonb_build_object(pick, n); end if;
    end if;
  end if;
  for k, v in select key, value::int from jsonb_each_text(bag) loop
    got := public.res_add(cid, k, v);
    if got > 0 then res := jsonb_set(res, array[k], to_jsonb(coalesce((res ->> k)::int, 0) + got)); end if;
  end loop;
  return res;
end $$;
revoke all on function public.gather_food(uuid, public.zones, int, int, jsonb) from public, anon, authenticated;

select pg_temp.patch('public.gather_finish_v0206(uuid)'::regprocedure,
  $a$  if main > 0 then
    got := public.res_add(cid, rk || '_' || tier, main);$a$,
  $b$  if main > 0 and z.gather <> 'water' then
    got := public.res_add(cid, rk || '_' || tier, main);$b$);
select pg_temp.patch('public.gather_finish_v0206(uuid)'::regprocedure,
  $a$  if xp > xp0 then perform public.prof_gain(cid, pr, xp - xp0); end if;$a$,
  $b$  res := public.gather_food(cid, z, main, hits, res);  /* v0217 food */
  if xp > xp0 then perform public.prof_gain(cid, pr, xp - xp0); end if;$b$);

-- The sheet lists every gathering trade, and every tier you can work (it stopped at tier 6).
select pg_temp.patch('public.profession_sheet()'::regprocedure,
  $a$array['mine', 'forest', 'herbs']$a$, $b$array['mine', 'forest', 'herbs', 'water']$b$);
select pg_temp.patch('public.profession_sheet()'::regprocedure,
  $a$generate_series(1, 6)$a$, $b$generate_series(1, 10)$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- Beasts leave meat (and sometimes eggs, honey, fat, bones or a venom gland). People, the dead, spirits and
-- constructs leave none.
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.monster_food_kind(p_name text) returns text language sql immutable as $$
  select case
    when p_name ~* '(ghost|ghoul|ghast|grave|skelet|bone|wight|wraith|zombie|shade|spectr|phantom|husk|revenant|lich|golem|construct|sentinel|elemental|wisp|sprite|spirit|imp\M|horror)' then null
    when p_name ~* '(spider|scorpion|serpent|snake|viper|adder|basilisk|widow|asp\M)' then 'venom'
    when p_name ~* '(\mbee|wasp|hornet)' then 'honey'
    when p_name ~* '(bird|hawk|crow|raven|harpy|\mroc\M|griffin|gryphon|owl|vulture|cockatrice|magpie|heron|gull|eagle)' then 'egg'
    when p_name ~* '(wyrm|wurm|drake|dragon|wyvern)' then 'wyrm'
    when p_name ~* '(wolf|hound|mastiff|boar|bear|lynx|jackal|stag|hart|\mram\M|rat\M|snapper|toad|frog|lizard|beast|elk|moose|\mox\M|bull|goat|yak|cat\M|panther|tiger|lion|leopard|\mbat\M|eel\M|shark|mammoth|rhino|hyena|fox|badger|weasel|scarab|beetle|crab|hog|swine|buck|doe|horse|mare|stallion|camel|tortoise|turtle|slug|worm|leech|mole|vole|hare|rabbit)' then 'beast'
  end
$$;

create or replace function public.monster_food(b public.battles) returns void language plpgsql security definer set search_path = public as $$
declare kind text := public.monster_food_kind(b.monster_name); mt int := public.level_tier(coalesce(b.monster_level, 1));
  sk int; rid text; fam text;
begin
  if kind is null then return; end if;
  sk := public.prof_level(b.character_id, 'skinning');
  if random() < 0.30 + 0.002 * sk then
    select g.id into rid from public.ingredients g join public.resources r on r.id = g.id
     where g.source = 'monster' and g.family = 'meat' and r.tier <= mt order by r.tier desc limit 1;
  elsif random() < 0.25 then
    fam := case kind when 'venom' then 'venom' when 'honey' then 'honey' when 'egg' then 'egg' when 'wyrm' then 'fat'
                     else (array['fat', 'bone'])[1 + floor(random() * 2)::int] end;
    select g.id into rid from public.ingredients g join public.resources r on r.id = g.id
     where g.source = 'monster' and g.family = fam
     order by (r.tier <= mt) desc, case when r.tier <= mt then -r.tier else r.tier end limit 1;
  end if;
  if rid is not null and public.res_add(b.character_id, rid, 1) > 0 and b.mode <> 'auto' then
    perform public.write_log(b.character_id, 'loot', format('You take %s from the %s.', (select name from public.resources where id = rid), b.monster_name));
  end if;
end $$;
revoke all on function public.monster_food(public.battles) from public, anon, authenticated;

select pg_temp.patch('public.battle_material_drop()'::regprocedure,
  $a$  if new.settlement_id is not null then return new; end if;$a$,
  $b$  if new.settlement_id is not null then return new; end if;
  perform public.monster_food(new);  /* v0217 food */$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- The Grocer: farm goods in every city (tiers 1-7 in the kingdoms, 1-3 on the isle, up to the continent's tier in
-- the three ports), and well water for nothing.
-- ---------------------------------------------------------------------------------------------------------------
insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort, station)
select s.city || '_grocer', s.city, 'Grocer', 'grocer', 'grocer', 'market', s.x + 3, s.y - 3,
       'Sacks of grain, strings of onions, crocks of butter and a well out back. Farm goods by the sack, water for nothing.', 19, null
  from public.city_spots s where s.kind = 'junk'
on conflict (id) do nothing;

create or replace function public.grocer_tier(p_city text) returns int language sql immutable as $$
  select case p_city when 'hearthmoor' then 3 when 'varrow_landing' then 8 when 'dustwater' then 9 when 'last_wharf' then 10 else 7 end
$$;

create or replace function public.grocer_goods() returns json
language plpgsql stable security definer set search_path = public as $$
declare c public.characters := public.my_character(); t int;
begin
  if c.id is null then return null; end if;
  t := public.grocer_tier(c.location);
  return json_build_object('tier', t, 'free', greatest(0, public.res_cap(c.id) - public.res_used(c.id)),
    'goods', coalesce((select json_agg(json_build_object('id', r.id, 'name', r.name, 'tier', r.tier, 'family', g.family, 'price', r.value * 2,
                                                         'have', coalesce((select cr.qty from public.character_resources cr where cr.character_id = c.id and cr.resource_id = r.id), 0))
                                       order by r.tier, r.sort)
                         from public.ingredients g join public.resources r on r.id = g.id
                        where g.source = 'farm' and r.tier <= t), '[]'::json));
end $$;

create or replace function public.buy_food(p_res text, p_qty int) returns int
language plpgsql security definer set search_path = public as $$
declare c public.characters; r public.resources; g public.ingredients; cost bigint; got int; n int := least(greatest(coalesce(p_qty, 0), 0), 500);
begin
  c := public.city_require('grocer', 'grocer');
  perform public.city_gate_check(c.id);
  select * into r from public.resources where id = p_res;
  select * into g from public.ingredients where id = p_res;
  if r.id is null or g.source is distinct from 'farm' or r.tier > public.grocer_tier(c.location) then
    raise exception 'The Grocer does not sell that here' using detail = public.err_ev('e_grocer_not_here', '[]'::jsonb);
  end if;
  if n <= 0 then return 0; end if;
  n := least(n, greatest(0, public.res_cap(c.id) - public.res_used(c.id)));
  if n <= 0 then raise exception 'Your Resource Bag is full' using detail = public.err_ev('e_resource_bag_full', '[]'::jsonb); end if;
  cost := (r.value * 2)::bigint * n;
  if c.gold < cost then raise exception 'It costs % gold', cost using detail = public.err_ev('e_costs_gold', jsonb_build_array(cost)); end if;
  update public.characters set gold = gold - cost where id = c.id;
  got := public.res_add(c.id, r.id, n);
  if cost > 0 then
    perform public.side_shop(c.id, cost);
    perform public.city_tax(c.id, cost, 'shop_tax');
  end if;
  perform public.quest_do(c.id, 'buy');
  return got;
end $$;
revoke all on function public.grocer_goods(), public.buy_food(text, int) from public, anon;
grant execute on function public.grocer_goods(), public.buy_food(text, int) to authenticated;
