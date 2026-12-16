-- v0.26.6: villages and trade posts. Re-runnable.
--
-- * About one open land in three gets a village (a hamlet, a village or a market town): a place inside the land,
--   a short walk from its way in, with a trade post. Every city gets a Market beside its Grocer.
-- * Each post buys and sells a handful of goods: materials, food and sixteen new bulk cargo goods. What a
--   settlement makes is cheap there; what it lacks is dear.
-- * A price is worked out when someone looks, never on a timer:
--     base (value x 1.5) x local (makes 0.55 / needs 1.6) x nation (per kingdom and goods group)
--     x events (1 until world events arrive in v0.26.7) x stock (players' own trading, fading back)
--   The post sells 12% above that and buys 12% below it, so buying and selling in one place always loses.
-- * Selling many of one good to one post pushes its price down (and buying pushes it up); the push halves
--   every 6 hours. Big hauls must be spread over several towns.
-- * Safeguards: a post never sells below 1.1 x the Junk Dealer's price, and in a city it never buys farm goods
--   for more than 1.8 x their value (the Grocer next door sells them at 2 x).
-- * Each hero keeps a price ledger: the prices of every post they have stood at, with the time they saw them.
--
-- Where the villages are and what they are called comes from scripts/tradegen.mjs (the data block below).
-- All numbers are first guesses.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- Goods: every material and food gets a trade group; sixteen bulk cargo goods join them
-- ---------------------------------------------------------------------------------------------------------------
alter table public.resources drop constraint if exists resources_kind_check;
alter table public.resources add constraint resources_kind_check check (kind = any (array['ore', 'gem', 'wood', 'herb', 'hide',
  'ingot', 'cutgem', 'plank', 'leather', 'essence', 'food', 'oath', 'charter', 'cargo']));
alter table public.resources add column if not exists trade_grp text
  check (trade_grp in ('farm', 'beast', 'sea', 'mine', 'timber', 'herbal', 'craft', 'drink', 'fuel', 'luxury'));

insert into public.resources (id, name, kind, tier, value, sort, trade_grp) values
  ('cargo_grain',    'Grain Sacks',     'cargo', 1,   3, 1201, 'farm'),
  ('cargo_salt',     'Salt Barrels',    'cargo', 1,   4, 1202, 'sea'),
  ('cargo_wool',     'Wool Bales',      'cargo', 2,   6, 1203, 'beast'),
  ('cargo_coal',     'Coal Sacks',      'cargo', 2,   6, 1204, 'fuel'),
  ('cargo_ale',      'Ale Kegs',        'cargo', 2,   8, 1205, 'drink'),
  ('cargo_pottery',  'Pottery Crates',  'cargo', 2,   8, 1206, 'craft'),
  ('cargo_oil',      'Lamp Oil Jars',   'cargo', 3,  12, 1207, 'fuel'),
  ('cargo_beams',    'Timber Beams',    'cargo', 3,  12, 1208, 'timber'),
  ('cargo_cloth',    'Cloth Bolts',     'cargo', 3,  16, 1209, 'craft'),
  ('cargo_tools',    'Tool Crates',     'cargo', 4,  30, 1210, 'craft'),
  ('cargo_wine',     'Wine Casks',      'cargo', 4,  32, 1211, 'drink'),
  ('cargo_dyes',     'Dye Pots',        'cargo', 4,  36, 1212, 'luxury'),
  ('cargo_medicine', 'Medicine Crates', 'cargo', 5,  60, 1213, 'herbal'),
  ('cargo_glass',    'Glassware',       'cargo', 5,  70, 1214, 'luxury'),
  ('cargo_spice',    'Spice Chests',    'cargo', 6, 120, 1215, 'luxury'),
  ('cargo_silk',     'Silk Bolts',      'cargo', 7, 240, 1216, 'luxury')
on conflict (id) do nothing;

update public.resources r set trade_grp = case
    when r.kind in ('ore', 'ingot', 'gem', 'cutgem') then 'mine'
    when r.kind in ('wood', 'plank') then 'timber'
    when r.kind in ('hide', 'leather') then 'beast'
    when r.kind = 'herb' then 'herbal'
    when r.kind = 'food' then (select case
        when g.family in ('grain', 'veg', 'dairy', 'egg', 'legume', 'greens', 'fruit', 'nut') then 'farm'
        when g.family in ('meat', 'fat', 'bone') then 'beast'
        when g.family in ('fish', 'shellfish', 'roe', 'seaweed', 'salt') then 'sea'
        when g.family in ('herb', 'mushroom', 'honey', 'sap', 'venom') then 'herbal'
        when g.family = 'spice' then 'luxury' end
      from public.ingredients g where g.id = r.id)
  end
 where r.kind <> 'cargo' and r.trade_grp is null and r.value > 0;

-- ---------------------------------------------------------------------------------------------------------------
-- Tables
-- ---------------------------------------------------------------------------------------------------------------
alter table public.zones add column if not exists trade text check (trade in ('hamlet', 'village', 'town'));

-- One row per place that trades: every village and every city.
create table if not exists public.trade_posts (
  zone   text primary key references public.zones(id) on delete cascade,
  size   text not null check (size in ('hamlet', 'village', 'town', 'city')),
  makes  text[] not null default '{}',
  needs  text[] not null default '{}'
);
alter table public.trade_posts enable row level security;
drop policy if exists "content is public" on public.trade_posts;
create policy "content is public" on public.trade_posts for select using (true);
grant select on public.trade_posts to anon, authenticated;

-- How dear each goods group is in each kingdom ('free' = lands under no crown). Drifts from v0.26.7.
create table if not exists public.trade_nation (
  side  text not null,
  grp   text not null,
  mult  numeric not null default 1,
  primary key (side, grp)
);
alter table public.trade_nation enable row level security;
drop policy if exists "content is public" on public.trade_nation;
create policy "content is public" on public.trade_nation for select using (true);
grant select on public.trade_nation to anon, authenticated;

-- Players' own trading at a post: + sold to it, - bought from it. Fades by half every trade_fade_hours().
-- Only goods someone traded have a row.
create table if not exists public.trade_stock (
  zone      text not null references public.zones(id) on delete cascade,
  res       text not null references public.resources(id) on delete cascade,
  pressure  numeric not null default 0,
  at        timestamptz not null default now(),
  primary key (zone, res)
);
alter table public.trade_stock enable row level security;

-- The price ledger: what each hero last saw at each post.
create table if not exists public.trade_ledger (
  character_id uuid not null references public.characters(id) on delete cascade,
  zone         text not null references public.zones(id) on delete cascade,
  prices       jsonb not null,          -- {res: [post sells at, post buys at]}
  seen_at      timestamptz not null default now(),
  primary key (character_id, zone)
);
alter table public.trade_ledger enable row level security;

-- ---------------------------------------------------------------------------------------------------------------
-- The villages
-- ---------------------------------------------------------------------------------------------------------------
-- ---- tradegen: villages (written by scripts/tradegen.mjs) ----
-- 161 villages: 89 hamlets, 52 villages, 20 towns
create temp table tv_villages (id text, region text, entry text, name text, size text, makes text[], needs text[]) on commit drop;
insert into tv_villages values
  ('v_ashen_cauldron', 'ashen_cauldron', 'ashen_cauldron_place', 'Highford', 'village', array['mine', 'fuel']::text[], array['sea', 'drink']::text[]),
  ('v_ashfall_ridge', 'ashfall_ridge', 'ashfall_ridge_place', 'Saltcross', 'hamlet', array['mine', 'fuel']::text[], array['sea', 'drink']::text[]),
  ('v_bone_wadi', 'bone_wadi', 'bone_wadi_place', 'Ravendale', 'hamlet', array['luxury']::text[], array['drink', 'farm']::text[]),
  ('v_cl_bleakpulse', 'cl_bleakpulse', 'cp_bleakpulse', 'Amberford', 'town', array['mine', 'luxury', 'craft']::text[], array['farm', 'fuel']::text[]),
  ('v_cl_bonedeep', 'cl_bonedeep', 'cp_bonedeep', 'Brighthollow', 'hamlet', array['mine']::text[], array['farm', 'herbal']::text[]),
  ('v_cl_brackmarch', 'cl_brackmarch', 'cp_brackmarch', 'Ashdale', 'village', array['beast', 'timber']::text[], array['farm', 'luxury']::text[]),
  ('v_cl_brambleholt', 'cl_brambleholt', 'cp_brambleholt', 'Mosshollow', 'village', array['beast', 'sea']::text[], array['fuel', 'farm']::text[]),
  ('v_cl_briarvein', 'cl_briarvein', 'cp_briarvein', 'Wolfcote', 'hamlet', array['mine', 'luxury']::text[], array['farm', 'fuel']::text[]),
  ('v_cl_cairncrag', 'cl_cairncrag', 'cp_cairncrag', 'Goldmere', 'hamlet', array['mine']::text[], array['farm', 'timber']::text[]),
  ('v_cl_cairnvia', 'cl_cairnvia', 'cp_cairnvia', 'Goldthorpe', 'hamlet', array['beast', 'timber']::text[], array['farm', 'luxury']::text[]),
  ('v_cl_cairn_wreck_coast', 'cl_cairn_wreck_coast', 'cp_cairn_wreck_coast', 'Stonebrook', 'hamlet', array['sea']::text[], array['timber', 'farm']::text[]),
  ('v_cl_cinderpeak', 'cl_cinderpeak', 'cp_cinderpeak', 'Windstead', 'hamlet', array['timber', 'beast']::text[], array['craft', 'luxury']::text[]),
  ('v_cl_cinder_slag_fields', 'cl_cinder_slag_fields', 'cp_cinder_slag_fields', 'Frostcross', 'hamlet', array['mine', 'fuel']::text[], array['sea', 'drink']::text[]),
  ('v_cl_crown_drowned_woods', 'cl_crown_drowned_woods', 'cp_crown_drowned_woods', 'Blackhollow', 'hamlet', array['herbal', 'sea']::text[], array['timber', 'craft']::text[]),
  ('v_cl_drowncove', 'cl_drowncove', 'cp_drowncove', 'Drymill', 'hamlet', array['sea']::text[], array['timber', 'farm']::text[]),
  ('v_cl_drownglen', 'cl_drownglen', 'cp_drownglen', 'Highhollow', 'village', array['herbal', 'beast']::text[], array['fuel', 'craft']::text[]),
  ('v_cl_dunehollow', 'cl_dunehollow', 'cp_dunehollow', 'Saltcrag', 'village', array['mine']::text[], array['farm', 'herbal']::text[]),
  ('v_cl_elder_briar_wastes', 'cl_elder_briar_wastes', 'cp_elder_briar_wastes', 'Ironwick', 'hamlet', array['herbal']::text[], array['farm', 'craft']::text[]),
  ('v_cl_elder_thorn_sea', 'cl_elder_thorn_sea', 'cp_elder_thorn_sea', 'Sunford', 'village', array['herbal']::text[], array['farm', 'craft']::text[]),
  ('v_cl_ember_barrows', 'cl_ember_barrows', 'cp_ember_barrows', 'Greystead', 'hamlet', array['beast', 'timber']::text[], array['farm', 'luxury']::text[]),
  ('v_cl_ember_grey_wood', 'cl_ember_grey_wood', 'cp_ember_grey_wood', 'Ironbridge', 'town', array['herbal', 'beast', 'craft']::text[], array['fuel']::text[]),
  ('v_cl_ember_reefs', 'cl_ember_reefs', 'cp_ember_reefs', 'Duskcross', 'village', array['sea']::text[], array['timber', 'farm']::text[]),
  ('v_cl_ember_talons', 'cl_ember_talons', 'cp_ember_talons', 'Silverham', 'village', array['mine']::text[], array['farm', 'timber']::text[]),
  ('v_cl_firstheart', 'cl_firstheart', 'cp_firstheart', 'Copperford', 'hamlet', array['mine', 'luxury']::text[], array['farm', 'fuel']::text[]),
  ('v_cl_firstholt', 'cl_firstholt', 'cp_firstholt', 'Whitewick', 'hamlet', array['beast', 'sea']::text[], array['fuel', 'farm']::text[]),
  ('v_cl_gallfrost', 'cl_gallfrost', 'cp_gallfrost', 'Ravengate', 'village', array['beast', 'sea']::text[], array['fuel', 'farm']::text[]),
  ('v_cl_gall_spore_fields', 'cl_gall_spore_fields', 'cp_gall_spore_fields', 'Ravenhollow', 'hamlet', array['herbal', 'farm']::text[], array['timber', 'mine']::text[]),
  ('v_cl_glass_burnt_plain', 'cl_glass_burnt_plain', 'cp_glass_burnt_plain', 'Barleybridge', 'hamlet', array['fuel', 'mine']::text[], array['farm', 'drink']::text[]),
  ('v_cl_glasscrater', 'cl_glasscrater', 'cp_glasscrater', 'Lowcross', 'town', array['mine', 'fuel', 'craft']::text[], array['sea', 'drink']::text[]),
  ('v_cl_glass_salt_pans', 'cl_glass_salt_pans', 'cp_glass_salt_pans', 'Brightcote', 'hamlet', array['luxury']::text[], array['drink', 'farm']::text[]),
  ('v_cl_glass_thunder_mesas', 'cl_glass_thunder_mesas', 'cp_glass_thunder_mesas', 'Faircrag', 'hamlet', array['timber', 'beast']::text[], array['craft', 'luxury']::text[]),
  ('v_cl_gravecrag', 'cl_gravecrag', 'cp_gravecrag', 'Elderhollow', 'town', array['mine', 'craft']::text[], array['farm', 'timber']::text[]),
  ('v_cl_grave_old_road', 'cl_grave_old_road', 'cp_grave_old_road', 'Copperbrook', 'hamlet', array['beast', 'timber']::text[], array['farm', 'luxury']::text[]),
  ('v_cl_gravespire', 'cl_gravespire', 'cp_gravespire', 'Wolfford', 'hamlet', array['mine']::text[], array['farm', 'timber']::text[]),
  ('v_cl_gravevia', 'cl_gravevia', 'cp_gravevia', 'Ironham', 'town', array['beast', 'timber', 'craft']::text[], array['farm', 'luxury']::text[]),
  ('v_cl_grave_wreck_coast', 'cl_grave_wreck_coast', 'cp_grave_wreck_coast', 'Honeycote', 'town', array['sea', 'craft']::text[], array['timber', 'farm']::text[]),
  ('v_cl_heartgore', 'cl_heartgore', 'cp_heartgore', 'Stoneham', 'hamlet', array['beast', 'timber']::text[], array['farm', 'luxury']::text[]),
  ('v_cl_heart_hollow_courts', 'cl_heart_hollow_courts', 'cp_heart_hollow_courts', 'Barleywick', 'hamlet', array['herbal', 'beast']::text[], array['fuel', 'craft']::text[]),
  ('v_cl_heartrime', 'cl_heartrime', 'cp_heartrime', 'Silvercross', 'hamlet', array['beast', 'sea']::text[], array['fuel', 'farm']::text[]),
  ('v_cl_heartwild', 'cl_heartwild', 'cp_heartwild', 'Greydale', 'hamlet', array['beast', 'timber']::text[], array['farm', 'luxury']::text[]),
  ('v_cl_hollowvia', 'cl_hollowvia', 'cp_hollowvia', 'Hazelcross', 'village', array['beast', 'timber']::text[], array['farm', 'luxury']::text[]),
  ('v_cl_kesh_fire_pits', 'cl_kesh_fire_pits', 'cp_kesh_fire_pits', 'Ironfield', 'village', array['mine', 'fuel']::text[], array['sea', 'drink']::text[]),
  ('v_cl_kharpeak', 'cl_kharpeak', 'cp_kharpeak', 'Honeycross', 'hamlet', array['timber', 'beast']::text[], array['craft', 'luxury']::text[]),
  ('v_cl_kharsands', 'cl_kharsands', 'cp_kharsands', 'Silverbridge', 'hamlet', array['luxury']::text[], array['drink', 'farm']::text[]),
  ('v_cl_miragepit', 'cl_miragepit', 'cp_miragepit', 'Greyhollow', 'hamlet', array['mine']::text[], array['farm', 'herbal']::text[]),
  ('v_cl_mirage_salt_pans', 'cl_mirage_salt_pans', 'cp_mirage_salt_pans', 'Duskfield', 'hamlet', array['luxury']::text[], array['drink', 'farm']::text[]),
  ('v_cl_mistvia', 'cl_mistvia', 'cp_mistvia', 'Whiteham', 'village', array['beast', 'timber']::text[], array['farm', 'luxury']::text[]),
  ('v_cl_moor_old_road', 'cl_moor_old_road', 'cp_moor_old_road', 'Brightford', 'village', array['beast', 'timber']::text[], array['farm', 'luxury']::text[]),
  ('v_cl_obsidglim', 'cl_obsidglim', 'cp_obsidglim', 'Deepdale', 'town', array['mine', 'luxury', 'craft']::text[], array['farm', 'fuel']::text[]),
  ('v_cl_old_mistlands', 'cl_old_mistlands', 'cp_old_mistlands', 'Bramblefield', 'village', array['herbal', 'beast']::text[], array['fuel', 'craft']::text[]),
  ('v_cl_palecrag', 'cl_palecrag', 'cp_palecrag', 'Ravenbrook', 'hamlet', array['mine']::text[], array['farm', 'timber']::text[]),
  ('v_cl_reed_cliffs', 'cl_reed_cliffs', 'cp_reed_cliffs', 'Mossbarrow', 'village', array['mine']::text[], array['farm', 'timber']::text[]),
  ('v_cl_reedspire', 'cl_reedspire', 'cp_reedspire', 'Whitefield', 'hamlet', array['mine']::text[], array['farm', 'timber']::text[]),
  ('v_cl_reedveil', 'cl_reedveil', 'cp_reedveil', 'Ashgate', 'town', array['herbal', 'beast', 'craft']::text[], array['fuel']::text[]),
  ('v_cl_root_grey_halls', 'cl_root_grey_halls', 'cp_root_grey_halls', 'Ironmere', 'hamlet', array['herbal', 'beast']::text[], array['fuel', 'craft']::text[]),
  ('v_cl_ruin_thunder_mesas', 'cl_ruin_thunder_mesas', 'cp_ruin_thunder_mesas', 'Frostham', 'village', array['timber', 'beast']::text[], array['craft', 'luxury']::text[]),
  ('v_cl_salt_ash_steppe', 'cl_salt_ash_steppe', 'cp_salt_ash_steppe', 'Drybridge', 'hamlet', array['fuel', 'mine']::text[], array['farm', 'drink']::text[]),
  ('v_cl_saltsteppe', 'cl_saltsteppe', 'cp_saltsteppe', 'Silverthorpe', 'village', array['fuel', 'mine']::text[], array['farm', 'drink']::text[]),
  ('v_cl_scorchcamp', 'cl_scorchcamp', 'cp_scorchcamp', 'Oakbrook', 'village', array['fuel', 'mine']::text[], array['farm', 'drink']::text[]),
  ('v_cl_scorchcrater', 'cl_scorchcrater', 'cp_scorchcrater', 'Ironmill', 'village', array['mine', 'fuel']::text[], array['sea', 'drink']::text[]),
  ('v_cl_scorchprism', 'cl_scorchprism', 'cp_scorchprism', 'Frostmill', 'town', array['mine', 'luxury', 'craft']::text[], array['farm', 'fuel']::text[]),
  ('v_cl_spore_red_glass', 'cl_spore_red_glass', 'cp_spore_red_glass', 'Highcote', 'town', array['mine', 'luxury', 'craft']::text[], array['farm', 'fuel']::text[]),
  ('v_cl_storm_fire_pits', 'cl_storm_fire_pits', 'cp_storm_fire_pits', 'Coldham', 'hamlet', array['mine', 'fuel']::text[], array['sea', 'drink']::text[]),
  ('v_cl_thornholt', 'cl_thornholt', 'cp_thornholt', 'Longhollow', 'village', array['beast', 'sea']::text[], array['fuel', 'farm']::text[]),
  ('v_cl_thornmould', 'cl_thornmould', 'cp_thornmould', 'Silvercrag', 'hamlet', array['herbal', 'farm']::text[], array['timber', 'mine']::text[]),
  ('v_cl_thornrot', 'cl_thornrot', 'cp_thornrot', 'Windford', 'town', array['herbal', 'farm', 'craft']::text[], array['timber', 'mine']::text[]),
  ('v_cl_thunder_underways', 'cl_thunder_underways', 'cp_thunder_underways', 'Lowbridge', 'village', array['mine']::text[], array['farm', 'herbal']::text[]),
  ('v_cl_tidehowe', 'cl_tidehowe', 'cp_tidehowe', 'Lowmill', 'hamlet', array['farm', 'drink']::text[], array['mine', 'fuel']::text[]),
  ('v_cl_withercrown', 'cl_withercrown', 'cp_withercrown', 'Silvermill', 'town', array['herbal', 'beast', 'craft']::text[], array['fuel']::text[]),
  ('v_cl_witherweep', 'cl_witherweep', 'cp_witherweep', 'Eldercote', 'village', array['herbal', 'beast']::text[], array['fuel', 'craft']::text[]),
  ('v_cl_wyrmfort', 'cl_wyrmfort', 'cp_wyrmfort', 'Blackstead', 'village', array['beast', 'timber']::text[], array['farm', 'luxury']::text[]),
  ('v_cl_wyrmhowe', 'cl_wyrmhowe', 'cp_wyrmhowe', 'Highgate', 'hamlet', array['farm', 'drink']::text[], array['mine', 'fuel']::text[]),
  ('v_cl_zulforge', 'cl_zulforge', 'cp_zulforge', 'Longgate', 'village', array['mine', 'fuel']::text[], array['sea', 'drink']::text[]),
  ('v_cl_zulsands', 'cl_zulsands', 'cp_zulsands', 'Greenwell', 'hamlet', array['luxury']::text[], array['drink', 'farm']::text[]),
  ('v_crystal_wastes', 'crystal_wastes', 'shard_fields', 'Elderford', 'hamlet', array['mine', 'luxury']::text[], array['farm', 'fuel']::text[]),
  ('v_deepdelve', 'deepdelve', 'deepdelve_place', 'Greenbrook', 'hamlet', array['mine']::text[], array['farm', 'herbal']::text[]),
  ('v_ember_deeps', 'ember_deeps', 'burning_stair', 'Frostfield', 'hamlet', array['mine', 'fuel']::text[], array['sea', 'drink']::text[]),
  ('v_emberfall_caldera', 'emberfall_caldera', 'cinder_slopes', 'Amberwell', 'hamlet', array['mine', 'fuel']::text[], array['sea', 'drink']::text[]),
  ('v_geode_hollow', 'geode_hollow', 'geode_hollow_place', 'Hazelfield', 'hamlet', array['mine', 'luxury']::text[], array['farm', 'fuel']::text[]),
  ('v_gull_isles', 'gull_isles', 'gull_isles_place', 'Blackmere', 'hamlet', array['sea']::text[], array['timber', 'farm']::text[]),
  ('v_hoarfrost_fjord', 'hoarfrost_fjord', 'hoarfrost_fjord_place', 'Deepbarrow', 'village', array['beast', 'sea']::text[], array['fuel', 'farm']::text[]),
  ('v_iceworm_holes', 'iceworm_holes', 'iceworm_holes_place', 'Duskthorpe', 'village', array['beast', 'sea']::text[], array['fuel', 'farm']::text[]),
  ('v_khans_road', 'khans_road', 'khans_road_place', 'Amberbarrow', 'village', array['fuel', 'mine']::text[], array['farm', 'drink']::text[]),
  ('v_kl_banner_ruined_keeps', 'kl_banner_ruined_keeps', 'kp_banner_ruined_keeps', 'Frostmere', 'village', array['beast', 'timber']::text[], array['farm', 'luxury']::text[]),
  ('v_kl_barb_thornwastes', 'kl_barb_thornwastes', 'kp_barb_thornwastes', 'Lowcrag', 'hamlet', array['herbal']::text[], array['farm', 'craft']::text[]),
  ('v_kl_bramblethorn', 'kl_bramblethorn', 'kp_bramblethorn', 'Sundale', 'village', array['herbal']::text[], array['farm', 'craft']::text[]),
  ('v_kl_brightdune', 'kl_brightdune', 'kp_brightdune', 'Wolfhollow', 'village', array['luxury']::text[], array['drink', 'farm']::text[]),
  ('v_kl_brine_drownings', 'kl_brine_drownings', 'kp_brine_drownings', 'Blackholm', 'hamlet', array['sea']::text[], array['timber', 'farm']::text[]),
  ('v_kl_brinesump', 'kl_brinesump', 'kp_brinesump', 'Stonethorpe', 'hamlet', array['herbal', 'farm']::text[], array['timber', 'mine']::text[]),
  ('v_kl_brine_tidepools', 'kl_brine_tidepools', 'kp_brine_tidepools', 'Mossholm', 'village', array['sea']::text[], array['timber', 'farm']::text[]),
  ('v_kl_clinkerslag', 'kl_clinkerslag', 'kp_clinkerslag', 'Redbridge', 'village', array['mine', 'fuel']::text[], array['sea', 'drink']::text[]),
  ('v_kl_crook_lost_halls', 'kl_crook_lost_halls', 'kp_crook_lost_halls', 'Brightstead', 'hamlet', array['herbal']::text[], array['farm', 'craft']::text[]),
  ('v_kl_crookwild', 'kl_crookwild', 'kp_crookwild', 'Redfield', 'village', array['beast', 'timber']::text[], array['farm', 'luxury']::text[]),
  ('v_kl_crownbarrow', 'kl_crownbarrow', 'kp_crownbarrow', 'Suncote', 'hamlet', array['herbal']::text[], array['farm', 'craft']::text[]),
  ('v_kl_crowngrave', 'kl_crowngrave', 'kp_crowngrave', 'Highdale', 'village', array['herbal']::text[], array['farm', 'craft']::text[]),
  ('v_kl_dawn_sunspires', 'kl_dawn_sunspires', 'kp_dawn_sunspires', 'Drycrag', 'hamlet', array['mine', 'luxury']::text[], array['farm', 'fuel']::text[]),
  ('v_kl_drownhithe', 'kl_drownhithe', 'kp_drownhithe', 'Deepbridge', 'town', array['sea', 'craft']::text[], array['timber', 'farm']::text[]),
  ('v_kl_drownmist', 'kl_drownmist', 'kp_drownmist', 'Whitebridge', 'hamlet', array['herbal', 'sea']::text[], array['timber', 'craft']::text[]),
  ('v_kl_dunewell', 'kl_dunewell', 'kp_dunewell', 'Greendale', 'hamlet', array['luxury']::text[], array['drink', 'farm']::text[]),
  ('v_kl_elder_old_groves', 'kl_elder_old_groves', 'kp_elder_old_groves', 'Oldfield', 'hamlet', array['herbal', 'farm']::text[], array['timber', 'mine']::text[]),
  ('v_kl_ember_lavafields', 'kl_ember_lavafields', 'kp_ember_lavafields', 'Hazelbridge', 'village', array['mine', 'fuel']::text[], array['sea', 'drink']::text[]),
  ('v_kl_fogmist', 'kl_fogmist', 'kp_fogmist', 'Hazelmill', 'village', array['herbal', 'beast']::text[], array['fuel', 'craft']::text[]),
  ('v_kl_fogshard', 'kl_fogshard', 'kp_fogshard', 'Highstead', 'hamlet', array['mine', 'luxury']::text[], array['farm', 'fuel']::text[]),
  ('v_kl_glim_freelands', 'kl_glim_freelands', 'kp_glim_freelands', 'Coppercote', 'hamlet', array['fuel', 'mine']::text[], array['farm', 'drink']::text[]),
  ('v_kl_gorsethorn', 'kl_gorsethorn', 'kp_gorsethorn', 'Stonecrag', 'hamlet', array['herbal']::text[], array['farm', 'craft']::text[]),
  ('v_kl_grave_thornwastes', 'kl_grave_thornwastes', 'kp_grave_thornwastes', 'Greybrook', 'village', array['herbal']::text[], array['farm', 'craft']::text[]),
  ('v_kl_grey_marches', 'kl_grey_marches', 'kp_grey_marches', 'Coldthorpe', 'village', array['beast', 'timber']::text[], array['farm', 'luxury']::text[]),
  ('v_kl_greymoor', 'kl_greymoor', 'kp_greymoor', 'Copperhollow', 'hamlet', array['beast', 'timber']::text[], array['farm', 'luxury']::text[]),
  ('v_kl_greypeak', 'kl_greypeak', 'kp_greypeak', 'Deephollow', 'hamlet', array['timber', 'beast']::text[], array['craft', 'luxury']::text[]),
  ('v_kl_heart_ashroads', 'kl_heart_ashroads', 'kp_heart_ashroads', 'Redwick', 'hamlet', array['fuel', 'mine']::text[], array['farm', 'drink']::text[]),
  ('v_kl_heath_downs', 'kl_heath_downs', 'kp_heath_downs', 'Greygate', 'hamlet', array['farm', 'drink']::text[], array['mine', 'fuel']::text[]),
  ('v_kl_heathley', 'kl_heathley', 'kp_heathley', 'Duskmere', 'hamlet', array['farm', 'drink']::text[], array['mine', 'fuel']::text[]),
  ('v_kl_high_firesands', 'kl_high_firesands', 'kp_high_firesands', 'Blackford', 'hamlet', array['luxury']::text[], array['drink', 'farm']::text[]),
  ('v_kl_hollow_wildlands', 'kl_hollow_wildlands', 'kp_hollow_wildlands', 'Thornbarrow', 'village', array['beast', 'timber']::text[], array['farm', 'luxury']::text[]),
  ('v_kl_holy_shrines', 'kl_holy_shrines', 'kp_holy_shrines', 'Ravenwell', 'town', array['beast', 'timber', 'craft']::text[], array['farm', 'luxury']::text[]),
  ('v_kl_honey_burning_sands', 'kl_honey_burning_sands', 'kp_honey_burning_sands', 'Hazelmere', 'hamlet', array['luxury']::text[], array['drink', 'farm']::text[]),
  ('v_kl_hookwild', 'kl_hookwild', 'kp_hookwild', 'Coldbridge', 'hamlet', array['beast', 'timber']::text[], array['farm', 'luxury']::text[]),
  ('v_kl_hvit_pinewood', 'kl_hvit_pinewood', 'kp_hvit_pinewood', 'Coppergate', 'hamlet', array['beast', 'sea']::text[], array['fuel', 'farm']::text[]),
  ('v_kl_hvit_snowfields', 'kl_hvit_snowfields', 'kp_hvit_snowfields', 'Mossford', 'town', array['beast', 'sea', 'craft']::text[], array['fuel', 'farm']::text[]),
  ('v_kl_ivy_glimmerwood', 'kl_ivy_glimmerwood', 'kp_ivy_glimmerwood', 'Whitecross', 'hamlet', array['herbal', 'farm']::text[], array['timber', 'mine']::text[]),
  ('v_kl_ivy_sedgemarsh', 'kl_ivy_sedgemarsh', 'kp_ivy_sedgemarsh', 'Sunhollow', 'village', array['herbal', 'sea']::text[], array['timber', 'craft']::text[]),
  ('v_kl_kald_glaciers', 'kl_kald_glaciers', 'kp_kald_glaciers', 'Whitemere', 'hamlet', array['beast', 'sea']::text[], array['fuel', 'farm']::text[]),
  ('v_kl_kaldjokul', 'kl_kaldjokul', 'kp_kaldjokul', 'Coldfield', 'village', array['timber', 'beast']::text[], array['craft', 'luxury']::text[]),
  ('v_kl_knight_gravefields', 'kl_knight_gravefields', 'kp_knight_gravefields', 'Oakstead', 'town', array['herbal', 'craft']::text[], array['farm']::text[]),
  ('v_kl_lanceaerie', 'kl_lanceaerie', 'kp_lanceaerie', 'Oakdale', 'hamlet', array['timber', 'beast']::text[], array['craft', 'luxury']::text[]),
  ('v_kl_lantern_mistmoors', 'kl_lantern_mistmoors', 'kp_lantern_mistmoors', 'Duskmill', 'hamlet', array['herbal', 'sea']::text[], array['timber', 'craft']::text[]),
  ('v_kl_marlford', 'kl_marlford', 'kp_marlford', 'Oldmill', 'village', array['farm', 'drink']::text[], array['mine', 'fuel']::text[]),
  ('v_kl_mossring', 'kl_mossring', 'kp_mossring', 'Oakbarrow', 'village', array['herbal', 'farm']::text[], array['timber', 'mine']::text[]),
  ('v_kl_moss_sedgemarsh', 'kl_moss_sedgemarsh', 'kp_moss_sedgemarsh', 'Windhollow', 'village', array['herbal', 'sea']::text[], array['timber', 'craft']::text[]),
  ('v_kl_myrrhglass', 'kl_myrrhglass', 'kp_myrrhglass', 'Greengate', 'hamlet', array['mine', 'luxury']::text[], array['farm', 'fuel']::text[]),
  ('v_kl_paleglow', 'kl_paleglow', 'kp_paleglow', 'Lowwick', 'hamlet', array['mine', 'luxury']::text[], array['farm', 'fuel']::text[]),
  ('v_kl_reed_withered_groves', 'kl_reed_withered_groves', 'kp_reed_withered_groves', 'Elderstead', 'village', array['herbal']::text[], array['farm', 'craft']::text[]),
  ('v_kl_rim_craterlands', 'kl_rim_craterlands', 'kp_rim_craterlands', 'Ironcross', 'hamlet', array['mine', 'luxury']::text[], array['farm', 'fuel']::text[]),
  ('v_kl_ruin_thornwastes', 'kl_ruin_thornwastes', 'kp_ruin_thornwastes', 'Coldmill', 'hamlet', array['herbal']::text[], array['farm', 'craft']::text[]),
  ('v_kl_saintcliff', 'kl_saintcliff', 'kp_saintcliff', 'Stonewick', 'hamlet', array['timber', 'beast']::text[], array['craft', 'luxury']::text[]),
  ('v_kl_silvergloom', 'kl_silvergloom', 'kp_silvergloom', 'Elderdale', 'village', array['herbal', 'farm']::text[], array['timber', 'mine']::text[]),
  ('v_kl_sleet_crags', 'kl_sleet_crags', 'kp_sleet_crags', 'Lowthorpe', 'hamlet', array['beast', 'sea']::text[], array['fuel', 'farm']::text[]),
  ('v_kl_stagheath', 'kl_stagheath', 'kp_stagheath', 'Saltmere', 'town', array['beast', 'timber', 'craft']::text[], array['farm', 'luxury']::text[]),
  ('v_kl_star_greywaste', 'kl_star_greywaste', 'kp_star_greywaste', 'Greenbarrow', 'hamlet', array['herbal', 'beast']::text[], array['fuel', 'craft']::text[]),
  ('v_kl_starmist', 'kl_starmist', 'kp_starmist', 'Whitemill', 'hamlet', array['herbal', 'beast']::text[], array['fuel', 'craft']::text[]),
  ('v_kl_sun_glasslands', 'kl_sun_glasslands', 'kp_sun_glasslands', 'Goldham', 'hamlet', array['mine', 'luxury']::text[], array['farm', 'fuel']::text[]),
  ('v_kl_topaz_oasis', 'kl_topaz_oasis', 'kp_topaz_oasis', 'Highwell', 'hamlet', array['luxury']::text[], array['drink', 'farm']::text[]),
  ('v_kl_voidreach', 'kl_voidreach', 'kp_voidreach', 'Oldcrag', 'village', array['fuel', 'mine']::text[], array['farm', 'drink']::text[]),
  ('v_kl_voidrim', 'kl_voidrim', 'kp_voidrim', 'Bramblecross', 'village', array['mine', 'luxury']::text[], array['farm', 'fuel']::text[]),
  ('v_kl_waste_freelands', 'kl_waste_freelands', 'kp_waste_freelands', 'Drythorpe', 'hamlet', array['fuel', 'mine']::text[], array['farm', 'drink']::text[]),
  ('v_kl_weep_shallows', 'kl_weep_shallows', 'kp_weep_shallows', 'Sunbarrow', 'hamlet', array['sea']::text[], array['timber', 'farm']::text[]),
  ('v_kl_wispwither', 'kl_wispwither', 'kp_wispwither', 'Ravenbarrow', 'town', array['herbal', 'craft']::text[], array['farm']::text[]),
  ('v_kl_wither_lost_halls', 'kl_wither_lost_halls', 'kp_wither_lost_halls', 'Longdale', 'hamlet', array['herbal']::text[], array['farm', 'craft']::text[]),
  ('v_kl_yewgloam', 'kl_yewgloam', 'kp_yewgloam', 'Goldcrag', 'village', array['herbal']::text[], array['farm', 'craft']::text[]),
  ('v_mirage_oasis', 'mirage_oasis', 'mirage_oasis_place', 'Bramblemere', 'town', array['luxury', 'craft']::text[], array['drink', 'farm']::text[]),
  ('v_mossdeep', 'mossdeep', 'mossdeep_place', 'Blackwell', 'hamlet', array['herbal', 'farm']::text[], array['timber', 'mine']::text[]),
  ('v_prism_fields', 'prism_fields', 'prism_fields_place', 'Barleymere', 'village', array['mine', 'luxury']::text[], array['farm', 'fuel']::text[]),
  ('v_rotmire', 'rotmire', 'rotmire_place', 'Fairwick', 'hamlet', array['herbal', 'farm']::text[], array['timber', 'mine']::text[]),
  ('v_scorpion_flats', 'scorpion_flats', 'scorpion_flats_place', 'Greenhollow', 'hamlet', array['luxury']::text[], array['drink', 'farm']::text[]),
  ('v_seal_rocks', 'seal_rocks', 'seal_rocks_place', 'Amberstead', 'town', array['sea', 'craft']::text[], array['timber', 'farm']::text[]),
  ('v_sporefall', 'sporefall', 'sporefall_place', 'Mossbrook', 'hamlet', array['herbal', 'farm']::text[], array['timber', 'mine']::text[]),
  ('v_stag_ridge', 'stag_ridge', 'stag_ridge_place', 'Stonemere', 'village', array['beast', 'timber']::text[], array['farm', 'luxury']::text[]),
  ('v_stormcrag_peaks', 'stormcrag_peaks', 'thunder_steps', 'Saltthorpe', 'hamlet', array['timber', 'beast']::text[], array['craft', 'luxury']::text[]),
  ('v_thornspire_heights', 'thornspire_heights', 'thornspire', 'Goldmill', 'village', array['beast', 'timber']::text[], array['farm', 'luxury']::text[]),
  ('v_webhollow', 'webhollow', 'webhollow_place', 'Frostthorpe', 'hamlet', array['herbal', 'farm']::text[], array['timber', 'mine']::text[]),
  ('v_witchwood', 'witchwood', 'witchwood_place', 'Greywell', 'hamlet', array['herbal', 'farm']::text[], array['timber', 'mine']::text[]);
-- ---- tradegen end ----

insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region, trade)
select v.id, v.name,
       case v.size
         when 'hamlet' then 'A handful of farmsteads round a well, and a trader''s shed where the road comes in.'
         when 'village' then 'A village with a green, a smithy and an inn, and a trade post that deals with anyone passing through.'
         else 'A walled market town with warehouses and a busy trade hall. Carters and merchants come and go all day.' end,
       r.min_level, 60, 4800 + row_number() over (order by v.id)::int, false, v.region, v.size
  from tv_villages v join public.regions r on r.id = v.region
on conflict (id) do nothing;

insert into public.zone_paths (a, b, seconds)
select v.entry, v.id, 90 from tv_villages v
 where not exists (select 1 from public.zone_paths p where (p.a = v.entry and p.b = v.id) or (p.a = v.id and p.b = v.entry));

insert into public.trade_posts (zone, size, makes, needs)
select v.id, v.size, v.makes, v.needs from tv_villages v
on conflict (zone) do nothing;

-- The cities' markets: what their land makes, plus crafted goods.
insert into public.trade_posts (zone, size, makes, needs)
select z.id, 'city',
       t.makes || case when 'craft' = any (t.makes) then '{}'::text[] else array['craft'] end,
       (select coalesce(array_agg(x), '{}') from unnest(t.needs) x where x <> 'farm')
  from public.zones z join public.regions r on r.id = z.region
  cross join lateral (select case r.terrain
      when 'meadow' then array['farm','drink'] when 'fen' then array['herbal','sea'] when 'highland' then array['beast','timber']
      when 'ash' then array['fuel','mine'] when 'wither' then array['herbal'] when 'mountain' then array['mine']
      when 'fog' then array['herbal','beast'] when 'fungal' then array['herbal','farm'] when 'coast' then array['sea']
      when 'volcano' then array['mine','fuel'] when 'desert' then array['luxury'] when 'ice' then array['beast','sea']
      when 'cavern' then array['mine'] when 'storm' then array['timber','beast'] else array['mine','luxury'] end makes,
    case r.terrain
      when 'meadow' then array['mine','fuel'] when 'fen' then array['timber','luxury'] when 'highland' then array['luxury','drink']
      when 'ash' then array['drink','sea'] when 'wither' then array['luxury','timber'] when 'mountain' then array['timber','drink']
      when 'fog' then array['fuel','luxury'] when 'fungal' then array['timber','mine'] when 'coast' then array['timber','luxury']
      when 'volcano' then array['sea','drink'] when 'desert' then array['drink','timber'] when 'ice' then array['fuel','luxury']
      when 'cavern' then array['herbal','drink'] when 'storm' then array['luxury','drink'] else array['fuel','drink'] end needs) t
 where z.city
on conflict (zone) do nothing;

-- Kingdom price levels: each crown has its own cheap and dear goods (0.85 to 1.20).
insert into public.trade_nation (side, grp, mult)
select s.side, g.grp, round(0.85 + (abs(hashtext(s.side || ':' || g.grp)) % 36) / 100.0, 2)
  from (select id side from public.sides union select 'free') s
  cross join unnest(array['farm', 'beast', 'sea', 'mine', 'timber', 'herbal', 'craft', 'drink', 'fuel', 'luxury']) g(grp)
on conflict (side, grp) do nothing;

-- Every city's Market stands in its market square, beside the Grocer.
alter table public.city_spots drop constraint if exists city_spots_kind_check;
alter table public.city_spots add constraint city_spots_kind_check check (kind = any (array['gate', 'quests', 'apothecary', 'smith', 'auction',
  'trainer', 'guild', 'stable', 'shop', 'craft', 'tavern', 'junk', 'master', 'grocer', 'kitchen', 'court', 'market']));
insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort, station)
select s.city || '_trade', s.city, 'Market', 'market', 'market', 'market', s.x - 3, s.y - 3,
       'Carts, crates and a chalked board of prices. The market factor buys and sells goods by the load, at this town''s own prices.', 20, null
  from public.city_spots s where s.kind = 'grocer'
on conflict (id) do nothing;

-- The client keeps these tables on the device, so their changes are noted like the other content tables.
do $$
declare t text;
begin
  if to_regprocedure('public.content_note_ins()') is null then return; end if;
  foreach t in array array['trade_posts', 'trade_nation'] loop
    execute format('drop trigger if exists content_note_ins on public.%I', t);
    execute format('drop trigger if exists content_note_upd on public.%I', t);
    execute format('drop trigger if exists content_note_del on public.%I', t);
    execute format('drop trigger if exists content_note_trunc on public.%I', t);
    execute format('create trigger content_note_ins after insert on public.%I referencing new table as n for each statement execute function public.content_note_ins()', t);
    execute format('create trigger content_note_upd after update on public.%I referencing old table as o new table as n for each statement execute function public.content_note_upd()', t);
    execute format('create trigger content_note_del after delete on public.%I referencing old table as o for each statement execute function public.content_note_del()', t);
    execute format('create trigger content_note_trunc after truncate on public.%I for each statement execute function public.content_note_trunc()', t);
    insert into public.content_changes (name) values (t);
  end loop;
  insert into public.content_changes (name) values ('zones'), ('resources'), ('city_spots');
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- The dials
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.trade_spread() returns numeric language sql immutable as $$ select 0.12::numeric $$;
create or replace function public.trade_fade_hours() returns numeric language sql immutable as $$ select 6::numeric $$;
create or replace function public.trade_local(p_rel text) returns numeric language sql immutable as $$
  select case p_rel when 'makes' then 0.55 when 'needs' then 1.6 else 1.0 end::numeric
$$;
-- How many units a post takes before its price halves (or doubles, buying).
create or replace function public.trade_appetite(p_size text, p_rel text, p_tier int) returns numeric language sql immutable as $$
  select (case p_size when 'hamlet' then 40 when 'village' then 80 when 'town' then 150 else 300 end
          * case p_rel when 'makes' then 2 when 'needs' then 1.5 else 1 end
          / (1 + 0.1 * greatest(0, p_tier - 1)))::numeric
$$;
create or replace function public.trade_slots(p_size text) returns int language sql immutable as $$
  select case p_size when 'hamlet' then 8 when 'village' then 14 when 'town' then 20 else 30 end
$$;
-- World events (v0.26.7) multiply prices here. Until then: no effect.
create or replace function public.trade_event_mult(p_zone text, p_grp text) returns numeric
language sql stable security definer set search_path = public as $$ select 1::numeric $$;

-- ---------------------------------------------------------------------------------------------------------------
-- Prices
-- ---------------------------------------------------------------------------------------------------------------
-- The goods a post deals in: about 40% of what it makes, 40% of what it lacks, the rest other cargo.
create or replace function public.trade_goods(p_zone text)
returns table (res text, grp text, rel text, tier int, value int)
language sql stable security definer set search_path = public as $$
  with p as (
    select tp.*, public.level_tier(z.min_level) t from public.trade_posts tp join public.zones z on z.id = tp.zone where tp.zone = p_zone
  ), c as (
    select r.id, r.trade_grp, r.tier, r.value,
           case when r.trade_grp = any (p.makes) then 'makes' when r.trade_grp = any (p.needs) then 'needs' else 'other' end rel,
           p.size, p.t
      from public.resources r cross join p
     where r.trade_grp is not null and r.value > 0
       and ((r.kind <> 'cargo' and r.tier between p.t - 2 and p.t + 1 and r.trade_grp = any (p.makes || p.needs))
            or (r.kind = 'cargo' and r.tier <= p.t + 1))
  ), ranked as (
    select c.*, row_number() over (partition by c.rel order by abs(hashtext(p_zone || ':' || c.id)), c.id) rn from c
  )
  select id, trade_grp, rel, tier, value from ranked
   where rn <= case rel when 'other' then greatest(1, public.trade_slots(size) / 5) else greatest(2, public.trade_slots(size) * 2 / 5) end
$$;

-- The stock push at a post now, after fading.
create or replace function public.trade_pressure(p_zone text, p_res text) returns numeric
language sql stable security definer set search_path = public as $$
  select coalesce((select s.pressure * power(0.5, extract(epoch from now() - s.at) / 3600 / public.trade_fade_hours())
                     from public.trade_stock s where s.zone = p_zone and s.res = p_res), 0)::numeric
$$;

-- One good at one post: the middle price before the spread, given an extra push (half of a deal's size).
create or replace function public.trade_mid(p_zone text, p_res text, p_extra numeric default 0)
returns numeric language sql stable security definer set search_path = public as $$
  select r.value * 1.5
         * public.trade_local(case when r.trade_grp = any (tp.makes) then 'makes' when r.trade_grp = any (tp.needs) then 'needs' end)
         * coalesce((select n.mult from public.trade_nation n where n.side = coalesce(g.side, 'free') and n.grp = r.trade_grp), 1)
         * public.trade_event_mult(p_zone, r.trade_grp)
         * greatest(0.5, least(2, power(2, -(public.trade_pressure(p_zone, p_res) + p_extra)
             / public.trade_appetite(tp.size, case when r.trade_grp = any (tp.makes) then 'makes' when r.trade_grp = any (tp.needs) then 'needs' end,
                                     public.level_tier(z.min_level)))))
    from public.resources r, public.trade_posts tp
    join public.zones z on z.id = tp.zone
    join public.regions g on g.id = z.region
   where r.id = p_res and tp.zone = p_zone
$$;

-- What the post asks (you buy) and offers (you sell), per unit, for a deal of p_qty units.
create or replace function public.trade_quote(p_zone text, p_res text, p_qty int default 1, out ask int, out bid int)
language plpgsql stable security definer set search_path = public as $$
declare r public.resources; tp public.trade_posts; n numeric := greatest(1, coalesce(p_qty, 1));
begin
  select * into r from public.resources where id = p_res;
  select * into tp from public.trade_posts where zone = p_zone;
  if r.id is null or tp.zone is null then return; end if;
  ask := ceil(greatest(public.trade_mid(p_zone, p_res, -(n - 1) / 2.0) * (1 + public.trade_spread()), r.value * 1.1))::int;
  bid := greatest(1, floor(public.trade_mid(p_zone, p_res, (n - 1) / 2.0) * (1 - public.trade_spread())))::int;
  -- In a city the Grocer sells farm food at 2x its value: the market never pays near that.
  if tp.size = 'city' and exists (select 1 from public.ingredients g where g.id = p_res and g.source = 'farm') then
    bid := least(bid, floor(r.value * 1.8)::int);
  end if;
  bid := least(bid, ask - 1);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- Where a hero trades
-- ---------------------------------------------------------------------------------------------------------------
-- The post the hero stands at: a village (anywhere in it), or a city's Market.
create or replace function public.trade_here(p_strict boolean default true) returns text
language plpgsql volatile security definer set search_path = public as $$
declare ch public.characters; z public.zones;
begin
  ch := public.my_character();
  if ch.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  perform public.city_settle(ch.id);
  select * into ch from public.characters where id = ch.id;
  select * into z from public.zones where id = ch.location;
  if z.city then
    ch := public.city_require('market', 'market');
    perform public.city_gate_check(ch.id);
  elsif z.trade is null then
    raise exception 'There is no trade post here' using detail = public.err_ev('e_trade_no_post', '[]'::jsonb);
  elsif p_strict and (ch.action is not null or ch.auto_monster is not null) then
    raise exception 'You are busy' using detail = public.err_ev('e_are_busy', '[]'::jsonb);
  end if;
  return z.id;
end $$;

-- The post's board: goods with prices, what the hero carries, and the place's makes/needs.
create or replace function public.trade_post() returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare c public.characters; zid text; tp public.trade_posts; z public.zones; g public.regions; goods jsonb; seen jsonb;
begin
  zid := public.trade_here(false);
  select * into c from public.characters where id = (public.my_character()).id;
  select * into tp from public.trade_posts where zone = zid;
  select * into z from public.zones where id = zid;
  select * into g from public.regions where id = z.region;
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', r.id, 'name', r.name, 'kind', r.kind, 'tier', r.tier, 'grp', x.grp, 'rel', x.rel, 'value', r.value,
           'ask', q.ask, 'bid', q.bid,
           'stock', round(greatest(0.5, least(2, power(2, -public.trade_pressure(zid, r.id)
                     / public.trade_appetite(tp.size, x.rel, public.level_tier(z.min_level))))), 2),
           'have', coalesce((select cr.qty from public.character_resources cr where cr.character_id = c.id and cr.resource_id = r.id), 0)
         ) order by case x.rel when 'makes' then 0 when 'needs' then 1 else 2 end, r.trade_grp, r.tier, r.sort), '[]'::jsonb),
         coalesce(jsonb_object_agg(r.id, jsonb_build_array(q.ask, q.bid)), '{}'::jsonb)
    into goods, seen
    from public.trade_goods(zid) x
    join public.resources r on r.id = x.res
    cross join lateral public.trade_quote(zid, r.id, 1) q;
  insert into public.trade_ledger (character_id, zone, prices, seen_at) values (c.id, zid, seen, now())
  on conflict (character_id, zone) do update set prices = excluded.prices, seen_at = now();
  return jsonb_build_object('zone', zid, 'name', z.name, 'size', tp.size, 'land', g.name, 'side', coalesce(g.side, 'free'),
    'makes', to_jsonb(tp.makes), 'needs', to_jsonb(tp.needs),
    'free', greatest(0, public.res_cap(c.id) - public.res_used(c.id)), 'spread', public.trade_spread(),
    'goods', goods);
end $$;

-- Buy p_qty of a good from the post where the hero stands. Returns the gold paid.
create or replace function public.trade_buy(p_res text, p_qty int) returns bigint
language plpgsql volatile security definer set search_path = public as $$
declare c public.characters; zid text; r public.resources; n int := least(greatest(coalesce(p_qty, 0), 0), 1000); q record; cost bigint;
begin
  zid := public.trade_here(true);
  select * into c from public.characters where id = (public.my_character()).id;
  select * into r from public.resources where id = p_res;
  if r.id is null or not exists (select 1 from public.trade_goods(zid) x where x.res = p_res) then
    raise exception 'This post does not deal in that' using detail = public.err_ev('e_trade_not_here', '[]'::jsonb);
  end if;
  n := least(n, greatest(0, public.res_cap(c.id) - public.res_used(c.id)));
  if n <= 0 then raise exception 'Your Resource Bag is full' using detail = public.err_ev('e_resource_bag_full', '[]'::jsonb); end if;
  select * into q from public.trade_quote(zid, p_res, n);
  cost := q.ask::bigint * n;
  if c.gold < cost then raise exception 'It costs % gold', cost using detail = public.err_ev('e_costs_gold', jsonb_build_array(cost)); end if;
  update public.characters set gold = gold - cost where id = c.id;
  perform public.res_add(c.id, p_res, n);
  insert into public.trade_stock (zone, res, pressure, at) values (zid, p_res, -n, now())
  on conflict (zone, res) do update set pressure = public.trade_pressure(zid, p_res) - n, at = now();
  if (select city from public.zones where id = zid) then perform public.city_tax(c.id, cost, 'shop_tax'); end if;
  perform public.write_log(c.id, 'info', format('You buy %s × %s for %s gold.', n, r.name, cost));
  return cost;
end $$;

-- Sell p_qty of a good to the post where the hero stands. Returns the gold received.
create or replace function public.trade_sell(p_res text, p_qty int) returns bigint
language plpgsql volatile security definer set search_path = public as $$
declare c public.characters; zid text; r public.resources; n int := least(greatest(coalesce(p_qty, 0), 0), 1000); have int; q record; got bigint;
begin
  zid := public.trade_here(true);
  select * into c from public.characters where id = (public.my_character()).id;
  select * into r from public.resources where id = p_res;
  if r.id is null or not exists (select 1 from public.trade_goods(zid) x where x.res = p_res) then
    raise exception 'This post does not deal in that' using detail = public.err_ev('e_trade_not_here', '[]'::jsonb);
  end if;
  select qty into have from public.character_resources where character_id = c.id and resource_id = p_res;
  n := least(n, coalesce(have, 0));
  if n <= 0 then raise exception 'You have none to sell' using detail = public.err_ev('e_trade_none', '[]'::jsonb); end if;
  select * into q from public.trade_quote(zid, p_res, n);
  got := q.bid::bigint * n;
  perform public.res_take(c.id, p_res, n);
  update public.characters set gold = gold + got where id = c.id;
  insert into public.trade_stock (zone, res, pressure, at) values (zid, p_res, n, now())
  on conflict (zone, res) do update set pressure = public.trade_pressure(zid, p_res) + n, at = now();
  perform public.write_log(c.id, 'info', format('You sell %s × %s for %s gold.', n, r.name, got));
  return got;
end $$;

-- The hero's price ledger, newest first.
create or replace function public.trade_ledger() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('zone', l.zone, 'name', z.name, 'region', z.region, 'seen_at', l.seen_at, 'prices', l.prices)
                            order by l.seen_at desc), '[]'::jsonb)
    from (select * from public.trade_ledger where character_id = (select id from public.my_character())
           order by seen_at desc limit 200) l
    join public.zones z on z.id = l.zone
$$;

revoke all on function public.trade_goods(text), public.trade_pressure(text, text), public.trade_mid(text, text, numeric),
  public.trade_quote(text, text, int), public.trade_here(boolean), public.trade_event_mult(text, text) from public, anon, authenticated;
revoke all on function public.trade_post(), public.trade_buy(text, int), public.trade_sell(text, int), public.trade_ledger() from public, anon;
grant execute on function public.trade_post(), public.trade_buy(text, int), public.trade_sell(text, int), public.trade_ledger() to authenticated;

-- ---- Ukrainian (written by scripts/l10n0198/gen.mjs) ----
-- Interface, patch notes and journal lines (56)
with t(k, uk, src) as (values
  ('{0} trade post', 'Торговий пост: {0}', '{0} trade post'),
  ('Trade post', 'Торговий пост', 'Trade post'),
  ('Prices here', 'Ціни тут', 'Prices here'),
  ('Price ledger', 'Книга цін', 'Price ledger'),
  ('{0} · {1}. Makes {2}; short of {3}. The post sells {4}% above its price and buys {5}% below it. Selling many of one good drives its price down here for a few hours. Resource Bag: {6} free.', '{0} · {1}. Виробляє: {2}; бракує: {3}. Пост продає на {4}% дорожче за свою ціну й купує на {5}% дешевше. Якщо продати тут багато одного товару, його ціна впаде на кілька годин. Сумка ресурсів: вільно {6}.', '{0} · {1}. Makes {2}; short of {3}. The post sells {4}% above its price and buys {5}% below it. Selling many of one good drives its price down here for a few hours. Resource Bag: {6} free.'),
  (' · glutted', ' · перенасичено', ' · glutted'),
  (' · scarce', ' · дефіцит', ' · scarce'),
  ('tier {0} · {1}{2}{3}', 'рівень {0} · {1}{2}{3}', 'tier {0} · {1}{2}{3}'),
  ('What you pay here', 'Скільки ти платиш тут', 'What you pay here'),
  ('buy {0}g', 'купити {0}з', 'buy {0}g'),
  ('What you get here', 'Скільки ти отримуєш тут', 'What you get here'),
  ('sell {0}g', 'продати {0}з', 'sell {0}g'),
  ('Prices you saw at each trade post, with when you saw them. Prices move, so old notes may be wrong.', 'Ціни, які ти бачив на кожному торговому посту, і коли саме. Ціни змінюються, тож старі записи можуть бути неточними.', 'Prices you saw at each trade post, with when you saw them. Prices move, so old notes may be wrong.'),
  ('Best offers you have seen for what you carry', 'Найкращі пропозиції, які ти бачив, на те, що ти несеш', 'Best offers you have seen for what you carry'),
  ('at {0} ({1})', 'у {0} ({1})', 'at {0} ({1})'),
  ('no other post seen', 'інших постів не бачено', 'no other post seen'),
  ('Posts you have visited ({0})', 'Відвідані пости ({0})', 'Posts you have visited ({0})'),
  ('· {0} · {1} · {2} goods', '· {0} · {1} · товарів: {2}', '· {0} · {1} · {2} goods'),
  ('No trade posts visited yet.', 'Ти ще не відвідав жодного торгового посту.', 'No trade posts visited yet.'),
  ('Made here: cheap to buy', 'Виробляють тут: дешево купити', 'Made here: cheap to buy'),
  ('Wanted here: they pay well', 'Потрібне тут: добре платять', 'Wanted here: they pay well'),
  ('Other goods', 'Інші товари', 'Other goods'),
  ('You buy {0} for {1} gold.', 'Ти купуєш {0} за {1} золота.', 'You buy {0} for {1} gold.'),
  ('You sell {0} for {1} gold.', 'Ти продаєш {0} за {1} золота.', 'You sell {0} for {1} gold.'),
  ('{0} days ago', '{0} дн. тому', '{0} days ago'),
  ('You buy {0} × {1} for {2} gold.', 'Ти купуєш {0} × {1} за {2} золота.', 'You buy {0} × {1} for {2} gold.'),
  ('You sell {0} × {1} for {2} gold.', 'Ти продаєш {0} × {1} за {2} золота.', 'You sell {0} × {1} for {2} gold.'),
  ('farm goods', 'фермерські товари', 'farm goods'),
  ('hides and meat', 'шкури й м''ясо', 'hides and meat'),
  ('fish and salt', 'риба й сіль', 'fish and salt'),
  ('ore and metal', 'руда й метал', 'ore and metal'),
  ('herbs and medicine', 'трави й ліки', 'herbs and medicine'),
  ('crafted wares', 'ремісничі вироби', 'crafted wares'),
  ('ale and wine', 'ель і вино', 'ale and wine'),
  ('coal and oil', 'вугілля й олія', 'coal and oil'),
  ('Hamlet', 'Хутір', 'Hamlet'),
  ('Market town', 'Торгове містечко', 'Market town'),
  ('City market', 'Міський ринок', 'City market'),
  ('Village', 'Село', 'Village'),
  ('{0} with a trade post. Walk here to see its prices and trade.', '{0} з торговим постом. Прийди сюди, щоб побачити ціни й торгувати.', '{0} with a trade post. Walk here to see its prices and trade.'),
  ('the market factor', 'ринковий фактор', 'the market factor'),
  ('{0} · trade post', '{0} · торговий пост', '{0} · trade post'),
  ('⚖ Villages and trade', '⚖ Села й торгівля', '⚖ Villages and trade'),
  ('<strong>Villages</strong>: about one land in three has a hamlet, a village or a market town, a minute and a half''s walk from the land''s way in, marked 🏡 or 🏘 on the map. Each has a <strong>trade post</strong>. Every city has a <strong>Market</strong> in its market square, which deals in more goods than any village.', '<strong>Села</strong>: приблизно в кожній третій землі є хутір, село або торгове містечко, за півтори хвилини ходу від входу в землю, позначені 🏡 або 🏘 на мапі. У кожному є <strong>торговий пост</strong>. У кожному місті є <strong>Ринок</strong> на ринковій площі, який торгує більшою кількістю товарів, ніж будь-яке село.', '<strong>Villages</strong>: about one land in three has a hamlet, a village or a market town, a minute and a half''s walk from the land''s way in, marked 🏡 or 🏘 on the map. Each has a <strong>trade post</strong>. Every city has a <strong>Market</strong> in its market square, which deals in more goods than any village.'),
  ('<strong>Local prices</strong>: each place <em>makes</em> some kinds of goods and is <em>short of</em> others, depending on its land (coasts make fish and salt and want timber, mining hills want food, deserts trade spices and glass and want drink). What a place makes is about half price there; what it lacks sells for about 1.6 times as much. Each kingdom also has its own cheap and dear goods.', '<strong>Місцеві ціни</strong>: кожне місце <em>виробляє</em> одні товари й <em>потребує</em> інших, залежно від своєї землі (узбережжя дають рибу й сіль і потребують деревини, гірничі пагорби потребують їжі, пустелі торгують спеціями й склом і потребують напоїв). Те, що місце виробляє, коштує там приблизно вдвічі дешевше; те, чого бракує, продається приблизно в 1,6 раза дорожче. Кожне королівство також має свої дешеві й дорогі товари.', '<strong>Local prices</strong>: each place <em>makes</em> some kinds of goods and is <em>short of</em> others, depending on its land (coasts make fish and salt and want timber, mining hills want food, deserts trade spices and glass and want drink). What a place makes is about half price there; what it lacks sells for about 1.6 times as much. Each kingdom also has its own cheap and dear goods.'),
  ('<strong>Goods</strong>: ores, metals, gems, timber, hides, herbs, food, and 16 bulk goods made for trade (grain sacks, salt, wool, coal, ale, pottery, lamp oil, timber beams, cloth, tools, wine, dyes, medicine, glassware, spices and silk). Everything goes into your Resource Bag. A post deals in goods near its land''s level: a small hamlet in about 8, a market town in about 20.', '<strong>Товари</strong>: руди, метали, самоцвіти, деревина, шкури, трави, їжа і 16 гуртових товарів для торгівлі (мішки зерна, сіль, вовна, вугілля, ель, посуд, олія для ламп, брус, сукно, інструменти, вино, барвники, ліки, скло, спеції й шовк). Усе це йде до Сумки ресурсів. Пост торгує товарами близько рівня своєї землі: малий хутір — близько 8, торгове містечко — близько 20.', '<strong>Goods</strong>: ores, metals, gems, timber, hides, herbs, food, and 16 bulk goods made for trade (grain sacks, salt, wool, coal, ale, pottery, lamp oil, timber beams, cloth, tools, wine, dyes, medicine, glassware, spices and silk). Everything goes into your Resource Bag. A post deals in goods near its land''s level: a small hamlet in about 8, a market town in about 20.'),
  ('<strong>The spread</strong>: a post sells 12% above its price and buys 12% below it, so buying and selling in the same place always loses gold. It never sells for less than 1.1 times what the Junk Dealer pays. Profit comes only from carrying goods to where they are wanted.', '<strong>Націнка</strong>: пост продає на 12% дорожче за свою ціну й купує на 12% дешевше, тож купівля й продаж в одному місці завжди збиткові. Він ніколи не продає дешевше ніж за 1,1 від ціни Лахмітника. Прибуток дає лише перевезення товарів туди, де вони потрібні.', '<strong>The spread</strong>: a post sells 12% above its price and buys 12% below it, so buying and selling in the same place always loses gold. It never sells for less than 1.1 times what the Junk Dealer pays. Profit comes only from carrying goods to where they are wanted.'),
  ('<strong>Glut and scarcity</strong>: selling many of one good to one post lowers its price there, and buying many raises it (the board says <em>glutted</em> or <em>scarce</em>). The effect fades by half every 6 hours. Big loads sell best spread over several towns.', '<strong>Надлишок і дефіцит</strong>: якщо продати багато одного товару одному посту, його ціна там падає, а якщо багато купити — зростає (на дошці написано <em>перенасичено</em> або <em>дефіцит</em>). Ефект слабне вдвічі кожні 6 годин. Великі вантажі краще розпродувати в кількох містах.', '<strong>Glut and scarcity</strong>: selling many of one good to one post lowers its price there, and buying many raises it (the board says <em>glutted</em> or <em>scarce</em>). The effect fades by half every 6 hours. Big loads sell best spread over several towns.'),
  ('<strong>The Price ledger</strong> (a tab of every trade post) remembers the prices at every post you have stood at and when you saw them, and shows the best offer you have seen for each good you carry. Prices move, so old notes can be wrong.', '<strong>Книга цін</strong> (вкладка кожного торгового посту) пам''ятає ціни на кожному посту, де ти стояв, і коли ти їх бачив, і показує найкращу пропозицію для кожного товару, який ти несеш. Ціни змінюються, тож старі записи можуть бути неточними.', '<strong>The Price ledger</strong> (a tab of every trade post) remembers the prices at every post you have stood at and when you saw them, and shows the best offer you have seen for each good you carry. Prices move, so old notes can be wrong.'),
  ('The map, walking routes inside a land, long roads between lands, ambushes, horses, dungeons, villages and trade.', 'Мапа, піші маршрути всередині землі, довгі дороги між землями, засідки, коні, підземелля, села й торгівля.', 'The map, walking routes inside a land, long roads between lands, ambushes, horses, dungeons, villages and trade.'),
  ('Villages and trade posts', 'Села й торгові пости', 'Villages and trade posts'),
  ('161 villages, hamlets and market towns now dot the world, in every kingdom, the neutral lands and the three continents. Each is a short walk from its land''s way in and has a trade post. Every city also has a Market in its market square.', 'Світ тепер усіяний 161 селом, хутором і торговим містечком — у кожному королівстві, нейтральних землях і на трьох континентах. Кожне за кілька кроків від входу в землю й має торговий пост. У кожному місті також є Ринок на ринковій площі.', '161 villages, hamlets and market towns now dot the world, in every kingdom, the neutral lands and the three continents. Each is a short walk from its land''s way in and has a trade post. Every city also has a Market in its market square.'),
  ('Every trade post has its own prices. What a place makes is cheap there, and what it lacks sells for much more. Kingdoms differ too: each crown has its own cheap and dear goods. Buy where goods are made and sell where they are wanted.', 'Кожен торговий пост має власні ціни. Те, що місце виробляє, там дешеве, а те, чого бракує, продається значно дорожче. Королівства теж різняться: кожна корона має свої дешеві й дорогі товари. Купуй там, де товар виробляють, і продавай там, де він потрібен.', 'Every trade post has its own prices. What a place makes is cheap there, and what it lacks sells for much more. Kingdoms differ too: each crown has its own cheap and dear goods. Buy where goods are made and sell where they are wanted.'),
  ('Trade posts deal in materials, food and 16 new bulk goods for traders: grain sacks, salt, wool, coal, ale, pottery, lamp oil, timber beams, cloth, tools, wine, dyes, medicine, glassware, spices and silk.', 'Торгові пости торгують матеріалами, їжею і 16 новими гуртовими товарами для торговців: мішки зерна, сіль, вовна, вугілля, ель, посуд, олія для ламп, брус, сукно, інструменти, вино, барвники, ліки, скло, спеції й шовк.', 'Trade posts deal in materials, food and 16 new bulk goods for traders: grain sacks, salt, wool, coal, ale, pottery, lamp oil, timber beams, cloth, tools, wine, dyes, medicine, glassware, spices and silk.'),
  ('A post sells 12% above its price and buys 12% below it, so trading in one place always loses. Selling a lot of one good gluts that post and lowers its price for a few hours, so big loads sell best spread over several towns.', 'Пост продає на 12% дорожче за свою ціну й купує на 12% дешевше, тож торгівля в одному місці завжди збиткова. Продаж великої кількості одного товару перенасичує пост і знижує ціну на кілька годин, тож великі вантажі краще розпродувати в кількох містах.', 'A post sells 12% above its price and buys 12% below it, so trading in one place always loses. Selling a lot of one good gluts that post and lowers its price for a few hours, so big loads sell best spread over several towns.'),
  ('The Price ledger remembers the prices at every trade post you have stood at, with when you saw them, and shows the best offer you have seen for each good you carry.', 'Книга цін пам''ятає ціни на кожному торговому посту, де ти стояв, і коли ти їх бачив, і показує найкращу пропозицію для кожного товару, який ти несеш.', 'The Price ledger remembers the prices at every trade post you have stood at, with when you saw them, and shows the best offer you have seen for each good you carry.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.26.6 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (3)
with t(k, uk, src) as (values
  ('e_trade_no_post', 'Тут немає торгового посту', 'There is no trade post here'),
  ('e_trade_not_here', 'Цей пост не торгує цим товаром', 'This post does not deal in that'),
  ('e_trade_none', 'У тебе немає чого продати', 'You have none to sell')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.26.6 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (182)
with t(k, uk, src) as (values
  ('Grain Sacks', 'Мішки зерна', 'Grain Sacks'),
  ('Salt Barrels', 'Бочки солі', 'Salt Barrels'),
  ('Wool Bales', 'Тюки вовни', 'Wool Bales'),
  ('Coal Sacks', 'Мішки вугілля', 'Coal Sacks'),
  ('Ale Kegs', 'Барильця елю', 'Ale Kegs'),
  ('Pottery Crates', 'Ящики посуду', 'Pottery Crates'),
  ('Lamp Oil Jars', 'Глеки олії для ламп', 'Lamp Oil Jars'),
  ('Timber Beams', 'Брус', 'Timber Beams'),
  ('Cloth Bolts', 'Сувої сукна', 'Cloth Bolts'),
  ('Tool Crates', 'Ящики інструментів', 'Tool Crates'),
  ('Wine Casks', 'Бочки вина', 'Wine Casks'),
  ('Dye Pots', 'Горщики барвників', 'Dye Pots'),
  ('Medicine Crates', 'Ящики ліків', 'Medicine Crates'),
  ('Glassware', 'Скляний посуд', 'Glassware'),
  ('Spice Chests', 'Скрині спецій', 'Spice Chests'),
  ('Silk Bolts', 'Сувої шовку', 'Silk Bolts'),
  ('Market', 'Ринок', 'Market'),
  ('Carts, crates and a chalked board of prices. The market factor buys and sells goods by the load, at this town''s own prices.', 'Вози, ящики й дошка з цінами, написаними крейдою. Ринковий фактор купує й продає товари возами, за власними цінами цього міста.', 'Carts, crates and a chalked board of prices. The market factor buys and sells goods by the load, at this town''s own prices.'),
  ('A handful of farmsteads round a well, and a trader''s shed where the road comes in.', 'Кілька садиб навколо криниці й торгова повітка там, де заходить дорога.', 'A handful of farmsteads round a well, and a trader''s shed where the road comes in.'),
  ('A village with a green, a smithy and an inn, and a trade post that deals with anyone passing through.', 'Село з галявиною, кузнею й корчмою та торговим постом, що торгує з кожним подорожнім.', 'A village with a green, a smithy and an inn, and a trade post that deals with anyone passing through.'),
  ('A walled market town with warehouses and a busy trade hall. Carters and merchants come and go all day.', 'Торгове містечко за мурами, зі складами й гамірною торговою залою. Візники й купці снують тут цілий день.', 'A walled market town with warehouses and a busy trade hall. Carters and merchants come and go all day.'),
  ('Highford', 'Високий Брід', 'Highford'),
  ('Saltcross', 'Солоне Роздоріжжя', 'Saltcross'),
  ('Ravendale', 'Воронача Долина', 'Ravendale'),
  ('Amberford', 'Бурштиновий Брід', 'Amberford'),
  ('Brighthollow', 'Ясна Балка', 'Brighthollow'),
  ('Ashdale', 'Попеляста Долина', 'Ashdale'),
  ('Mosshollow', 'Мохова Балка', 'Mosshollow'),
  ('Wolfcote', 'Вовча Кошара', 'Wolfcote'),
  ('Goldmere', 'Золоте Озеро', 'Goldmere'),
  ('Goldthorpe', 'Золотий Присілок', 'Goldthorpe'),
  ('Stonebrook', 'Кам''яний Потік', 'Stonebrook'),
  ('Windstead', 'Вітряна Садиба', 'Windstead'),
  ('Frostcross', 'Морозне Роздоріжжя', 'Frostcross'),
  ('Blackhollow', 'Чорна Балка', 'Blackhollow'),
  ('Drymill', 'Сухий Млин', 'Drymill'),
  ('Highhollow', 'Висока Балка', 'Highhollow'),
  ('Saltcrag', 'Солона Скеля', 'Saltcrag'),
  ('Ironwick', 'Залізний Хутір', 'Ironwick'),
  ('Sunford', 'Сонячний Брід', 'Sunford'),
  ('Greystead', 'Сива Садиба', 'Greystead'),
  ('Ironbridge', 'Залізний Міст', 'Ironbridge'),
  ('Duskcross', 'Сутінкове Роздоріжжя', 'Duskcross'),
  ('Silverham', 'Срібне Село', 'Silverham'),
  ('Copperford', 'Мідний Брід', 'Copperford'),
  ('Whitewick', 'Білий Хутір', 'Whitewick'),
  ('Ravengate', 'Воронача Брама', 'Ravengate'),
  ('Ravenhollow', 'Воронача Балка', 'Ravenhollow'),
  ('Barleybridge', 'Ячмінний Міст', 'Barleybridge'),
  ('Lowcross', 'Низьке Роздоріжжя', 'Lowcross'),
  ('Brightcote', 'Ясна Кошара', 'Brightcote'),
  ('Faircrag', 'Гожа Скеля', 'Faircrag'),
  ('Elderhollow', 'Бузинова Балка', 'Elderhollow'),
  ('Copperbrook', 'Мідний Потік', 'Copperbrook'),
  ('Wolfford', 'Вовчий Брід', 'Wolfford'),
  ('Ironham', 'Залізне Село', 'Ironham'),
  ('Honeycote', 'Медова Кошара', 'Honeycote'),
  ('Stoneham', 'Кам''яне Село', 'Stoneham'),
  ('Barleywick', 'Ячмінний Хутір', 'Barleywick'),
  ('Silvercross', 'Срібне Роздоріжжя', 'Silvercross'),
  ('Greydale', 'Сива Долина', 'Greydale'),
  ('Hazelcross', 'Ліщинове Роздоріжжя', 'Hazelcross'),
  ('Ironfield', 'Залізне Поле', 'Ironfield'),
  ('Honeycross', 'Медове Роздоріжжя', 'Honeycross'),
  ('Silverbridge', 'Срібний Міст', 'Silverbridge'),
  ('Greyhollow', 'Сива Балка', 'Greyhollow'),
  ('Duskfield', 'Сутінкове Поле', 'Duskfield'),
  ('Whiteham', 'Біле Село', 'Whiteham'),
  ('Brightford', 'Ясний Брід', 'Brightford'),
  ('Deepdale', 'Глибока Долина', 'Deepdale'),
  ('Bramblefield', 'Ожинове Поле', 'Bramblefield'),
  ('Ravenbrook', 'Воронячий Потік', 'Ravenbrook'),
  ('Mossbarrow', 'Моховий Курган', 'Mossbarrow'),
  ('Whitefield', 'Біле Поле', 'Whitefield'),
  ('Ashgate', 'Попеляста Брама', 'Ashgate'),
  ('Ironmere', 'Залізне Озеро', 'Ironmere'),
  ('Frostham', 'Морозне Село', 'Frostham'),
  ('Drybridge', 'Сухий Міст', 'Drybridge'),
  ('Silverthorpe', 'Срібний Присілок', 'Silverthorpe'),
  ('Oakbrook', 'Дубовий Потік', 'Oakbrook'),
  ('Ironmill', 'Залізний Млин', 'Ironmill'),
  ('Frostmill', 'Морозний Млин', 'Frostmill'),
  ('Highcote', 'Висока Кошара', 'Highcote'),
  ('Coldham', 'Холодне Село', 'Coldham'),
  ('Longhollow', 'Довга Балка', 'Longhollow'),
  ('Silvercrag', 'Срібна Скеля', 'Silvercrag'),
  ('Windford', 'Вітряний Брід', 'Windford'),
  ('Lowbridge', 'Низький Міст', 'Lowbridge'),
  ('Lowmill', 'Низький Млин', 'Lowmill'),
  ('Silvermill', 'Срібний Млин', 'Silvermill'),
  ('Eldercote', 'Бузинова Кошара', 'Eldercote'),
  ('Blackstead', 'Чорна Садиба', 'Blackstead'),
  ('Highgate', 'Висока Брама', 'Highgate'),
  ('Longgate', 'Довга Брама', 'Longgate'),
  ('Greenwell', 'Зелена Криниця', 'Greenwell'),
  ('Elderford', 'Бузиновий Брід', 'Elderford'),
  ('Greenbrook', 'Зелений Потік', 'Greenbrook'),
  ('Frostfield', 'Морозне Поле', 'Frostfield'),
  ('Amberwell', 'Бурштинова Криниця', 'Amberwell'),
  ('Hazelfield', 'Ліщинове Поле', 'Hazelfield'),
  ('Blackmere', 'Чорне Озеро', 'Blackmere'),
  ('Deepbarrow', 'Глибокий Курган', 'Deepbarrow'),
  ('Duskthorpe', 'Сутінковий Присілок', 'Duskthorpe'),
  ('Amberbarrow', 'Бурштиновий Курган', 'Amberbarrow'),
  ('Frostmere', 'Морозне Озеро', 'Frostmere'),
  ('Lowcrag', 'Низька Скеля', 'Lowcrag'),
  ('Sundale', 'Сонячна Долина', 'Sundale'),
  ('Wolfhollow', 'Вовча Балка', 'Wolfhollow'),
  ('Blackholm', 'Чорний Острівець', 'Blackholm'),
  ('Stonethorpe', 'Кам''яний Присілок', 'Stonethorpe'),
  ('Mossholm', 'Моховий Острівець', 'Mossholm'),
  ('Redbridge', 'Червоний Міст', 'Redbridge'),
  ('Brightstead', 'Ясна Садиба', 'Brightstead'),
  ('Redfield', 'Червоне Поле', 'Redfield'),
  ('Suncote', 'Сонячна Кошара', 'Suncote'),
  ('Highdale', 'Висока Долина', 'Highdale'),
  ('Drycrag', 'Суха Скеля', 'Drycrag'),
  ('Deepbridge', 'Глибокий Міст', 'Deepbridge'),
  ('Whitebridge', 'Білий Міст', 'Whitebridge'),
  ('Greendale', 'Зелена Долина', 'Greendale'),
  ('Oldfield', 'Старе Поле', 'Oldfield'),
  ('Hazelbridge', 'Ліщиновий Міст', 'Hazelbridge'),
  ('Hazelmill', 'Ліщиновий Млин', 'Hazelmill'),
  ('Highstead', 'Висока Садиба', 'Highstead'),
  ('Coppercote', 'Мідна Кошара', 'Coppercote'),
  ('Stonecrag', 'Кам''яна Скеля', 'Stonecrag'),
  ('Greybrook', 'Сивий Потік', 'Greybrook'),
  ('Coldthorpe', 'Холодний Присілок', 'Coldthorpe'),
  ('Copperhollow', 'Мідна Балка', 'Copperhollow'),
  ('Deephollow', 'Глибока Балка', 'Deephollow'),
  ('Redwick', 'Червоний Хутір', 'Redwick'),
  ('Greygate', 'Сива Брама', 'Greygate'),
  ('Duskmere', 'Сутінкове Озеро', 'Duskmere'),
  ('Blackford', 'Чорний Брід', 'Blackford'),
  ('Thornbarrow', 'Терновий Курган', 'Thornbarrow'),
  ('Ravenwell', 'Воронача Криниця', 'Ravenwell'),
  ('Hazelmere', 'Ліщинове Озеро', 'Hazelmere'),
  ('Coldbridge', 'Холодний Міст', 'Coldbridge'),
  ('Coppergate', 'Мідна Брама', 'Coppergate'),
  ('Mossford', 'Моховий Брід', 'Mossford'),
  ('Whitecross', 'Біле Роздоріжжя', 'Whitecross'),
  ('Sunhollow', 'Сонячна Балка', 'Sunhollow'),
  ('Whitemere', 'Біле Озеро', 'Whitemere'),
  ('Coldfield', 'Холодне Поле', 'Coldfield'),
  ('Oakstead', 'Дубова Садиба', 'Oakstead'),
  ('Oakdale', 'Дубова Долина', 'Oakdale'),
  ('Duskmill', 'Сутінковий Млин', 'Duskmill'),
  ('Oldmill', 'Старий Млин', 'Oldmill'),
  ('Oakbarrow', 'Дубовий Курган', 'Oakbarrow'),
  ('Windhollow', 'Вітряна Балка', 'Windhollow'),
  ('Greengate', 'Зелена Брама', 'Greengate'),
  ('Lowwick', 'Низький Хутір', 'Lowwick'),
  ('Elderstead', 'Бузинова Садиба', 'Elderstead'),
  ('Ironcross', 'Залізне Роздоріжжя', 'Ironcross'),
  ('Coldmill', 'Холодний Млин', 'Coldmill'),
  ('Stonewick', 'Кам''яний Хутір', 'Stonewick'),
  ('Elderdale', 'Бузинова Долина', 'Elderdale'),
  ('Lowthorpe', 'Низький Присілок', 'Lowthorpe'),
  ('Saltmere', 'Солоне Озеро', 'Saltmere'),
  ('Greenbarrow', 'Зелений Курган', 'Greenbarrow'),
  ('Whitemill', 'Білий Млин', 'Whitemill'),
  ('Goldham', 'Золоте Село', 'Goldham'),
  ('Highwell', 'Висока Криниця', 'Highwell'),
  ('Oldcrag', 'Стара Скеля', 'Oldcrag'),
  ('Bramblecross', 'Ожинове Роздоріжжя', 'Bramblecross'),
  ('Drythorpe', 'Сухий Присілок', 'Drythorpe'),
  ('Sunbarrow', 'Сонячний Курган', 'Sunbarrow'),
  ('Ravenbarrow', 'Воронячий Курган', 'Ravenbarrow'),
  ('Longdale', 'Довга Долина', 'Longdale'),
  ('Goldcrag', 'Золота Скеля', 'Goldcrag'),
  ('Bramblemere', 'Ожинове Озеро', 'Bramblemere'),
  ('Blackwell', 'Чорна Криниця', 'Blackwell'),
  ('Barleymere', 'Ячмінне Озеро', 'Barleymere'),
  ('Fairwick', 'Гожий Хутір', 'Fairwick'),
  ('Greenhollow', 'Зелена Балка', 'Greenhollow'),
  ('Amberstead', 'Бурштинова Садиба', 'Amberstead'),
  ('Mossbrook', 'Моховий Потік', 'Mossbrook'),
  ('Stonemere', 'Кам''яне Озеро', 'Stonemere'),
  ('Saltthorpe', 'Солоний Присілок', 'Saltthorpe'),
  ('Goldmill', 'Золотий Млин', 'Goldmill'),
  ('Frostthorpe', 'Морозний Присілок', 'Frostthorpe'),
  ('Greywell', 'Сива Криниця', 'Greywell')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, t.uk, t.src, 'v0.26.6 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
