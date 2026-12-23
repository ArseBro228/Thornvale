-- v0.36.8 "Eighteen tiers" (Arsen, 2026-12-23: "lets make 18 tiers up to 90 Item LVL but that items must be availible from 70 lvl and 90 prof/spec skill lvl").
-- A tier every five levels up to 70, then item levels 75, 80 and 90 for heroes of level 70 with a skill of 90, 95 and 100. Re-runnable.
--
-- How it is built:
--   tier        is the rank 1 to 18 by level. Of the old ten, 8, 9 and 10 (level 40, 50 and 60) are now 9, 11 and 13.
--   mat_no()    the number at the end of an id. Ids never change: Duskiron stays ingot_8, though it is tier 9 now; the eight new tiers are 11 to 18.
--   tier_pow()  the old scale, with halves in between. Times, yields and bonuses were tuned with it, so what was there before keeps its numbers.

drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. The scale
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.level_tier(p_level integer) returns integer language sql immutable as $$
  select 1 + (p_level >= 5)::int + (p_level >= 10)::int + (p_level >= 15)::int + (p_level >= 20)::int + (p_level >= 25)::int + (p_level >= 30)::int + (p_level >= 35)::int
           + (p_level >= 40)::int + (p_level >= 45)::int + (p_level >= 50)::int + (p_level >= 55)::int + (p_level >= 60)::int + (p_level >= 65)::int + (p_level >= 70)::int
           + (p_level >= 75)::int + (p_level >= 80)::int + (p_level >= 90)::int
$$;
create or replace function public.tier_level(p_tier integer) returns integer language sql immutable as $$
  select (array[1, 5, 10, 15, 20, 25, 30, 35, 40, 45, 50, 55, 60, 65, 70, 75, 80, 90])[least(18, greatest(1, coalesce(p_tier, 1)))]
$$;
create or replace function public.mat_no(p_tier integer) returns integer language sql immutable set search_path to 'public' as $$
  select (array[1, 2, 3, 4, 5, 6, 7, 11, 8, 12, 9, 13, 10, 14, 15, 16, 17, 18])[least(18, greatest(1, coalesce(p_tier, 1)))]
$$;
create or replace function public.no_tier(p_no integer) returns integer language sql immutable set search_path to 'public' as $$
  select (array[1, 2, 3, 4, 5, 6, 7, 9, 11, 13, 8, 10, 12, 14, 15, 16, 17, 18])[least(18, greatest(1, coalesce(p_no, 1)))]
$$;
-- 0 (bare hands) and the test tools above 18 stay what they are.
create or replace function public.tier_pow(p_tier numeric) returns numeric language sql immutable set search_path to 'public' as $$
  select case when p_tier between 1 and 18 then (array[1, 2, 3, 4, 5, 6, 7, 7.5, 8, 8.5, 9, 9.5, 10, 10.5, 11, 11.5, 12, 13])[round(p_tier)::int] else coalesce(p_tier, 0) end
$$;
create or replace function public.tier_name(p_tier integer) returns text language sql immutable as $$
  select (array['Copper', 'Iron', 'Silver', 'Blackiron', 'Starsilver', 'Emberite', 'Thornheart', 'Rimesteel', 'Duskiron', 'Moonsteel', 'Skyforge', 'Sunbrass', 'Heartstone',
                'Kingsgold', 'Vaelsteel', 'Godmarrow', 'Gloomsilver', 'Worldsteel'])[least(18, greatest(1, coalesce(p_tier, 1)))]
$$;
-- What a trade or a weapon skill asks for, by tier; the same for a dish, whose tier is an average on the old scale.
create or replace function public.prof_need(p_tier integer) returns integer language sql immutable as $$
  select (array[0, 5, 10, 20, 30, 40, 50, 55, 60, 65, 70, 75, 80, 84, 88, 90, 95, 100])[least(18, greatest(1, p_tier))]
$$;
create or replace function public.dish_need(p_pow numeric) returns integer language sql immutable set search_path to 'public' as $$
  select (array[0, 5, 10, 20, 30, 40, 50, 60, 70, 80, 88, 95, 100])[least(13, greatest(1, ceil(coalesce(p_pow, 1))))::int]
$$;
-- The level a hero needs for a piece of this item level: nobody is above 70.
create or replace function public.wear_level(p_min_level integer) returns integer language sql immutable set search_path to 'public' as $$ select least(70, p_min_level) $$;
-- Food keeps its ten tiers: the best one a land of this tier has.
create or replace function public.food_tier(p_tier integer) returns integer language sql immutable set search_path to 'public' as $$
  select (array[1, 2, 3, 4, 5, 6, 7, 7, 9, 9, 11, 11, 13, 13, 13, 13, 13, 13])[least(18, greatest(1, coalesce(p_tier, 1)))]
$$;
revoke all on function public.mat_no(integer), public.no_tier(integer), public.tier_pow(numeric), public.dish_need(numeric), public.wear_level(integer), public.food_tier(integer)
  from public, anon, authenticated;

-- The old tiers 8, 9 and 10 move up, once.
alter table public.resources drop constraint if exists resources_tier_check;
alter table public.resources add constraint resources_tier_check check (tier between 1 and 18);
do $$
begin
  if exists (select 1 from public.resources where id = 'ore_10' and tier = 13) then return; end if;
  update public.resources set tier = public.no_tier(tier) where tier between 8 and 10;
  update public.recipes set tier = public.no_tier(tier) where tier between 8 and 10;
  update public.tempers set tier = public.no_tier(tier) where tier between 8 and 10;
  update public.item_templates set tool_tier = public.no_tier(tool_tier) where tool_tier between 8 and 10;
  update public.guild_orders set tier = public.no_tier(tier) where tier between 8 and 10;
end $$;
-- A gathering place has the tier of its land's level.
update public.zones set gather_tier = public.level_tier(min_level) where gather is not null and gather_tier is distinct from public.level_tier(min_level);

-- ---------------------------------------------------------------------------------------------------------------
-- 2. Worth, amounts and fees
-- ---------------------------------------------------------------------------------------------------------------
-- The tiers in between take the middle of their neighbours. The three of the lands beyond level 70 are worth more than an hour there would say: it takes a party to get them.
create or replace function public.material_worth(p_kind text, p_tier integer) returns integer language sql immutable set search_path to 'public' as $$
  select case
    when p_kind in ('ore', 'wood', 'herb', 'hide', 'catch') then r
    when p_kind = 'gem' then 3 * r
    when p_kind = 'cutgem' then round(7.5 * r)::int
    when p_kind in ('ingot', 'plank', 'leather') then round(3.9 * r)::int
    when p_kind = 'essence' then round(1.2 * r)::int
    when p_kind = 'food' then (array[1, 3, 5, 7, 8, 9, 10, 10, 11, 11, 13, 13, 14, 14, 14, 14, 14, 14])[t] end
  from (select t, (array[4, 13, 22, 27, 30, 32, 34, 36, 39, 42, 44, 47, 49, 52, 54, 70, 85, 110])[t] r from (select least(18, greatest(1, coalesce(p_tier, 1))) t) x) q
$$;
create or replace function public.tier_bulk(p_tier integer) returns integer language sql immutable set search_path to 'public' as $$
  select (array[2, 3, 3, 3, 4, 5, 6, 7, 8, 9, 10, 12, 13, 14, 15, 16, 17, 18])[least(18, greatest(1, coalesce(p_tier, 1)))]
$$;
create or replace function public.temper_units(t public.item_templates) returns integer language sql immutable set search_path to 'public' as $$
  select ceil(public.tier_pow(public.level_tier(greatest(1, t.min_level))) * case when t.slot in ('weapon', 'shield', 'chest', 'legs') then 2 else 1 end)::int
$$;
-- A tenth of as many ingots of its own tier.
create or replace function public.temper_fee(t public.item_templates) returns integer language sql immutable set search_path to 'public' as $$
  select ceil((array[4, 21, 52, 84, 117, 150, 186, 210, 243, 279, 310, 348, 382, 427, 464, 628, 797, 1115])[public.level_tier(greatest(1, t.min_level))]
              * case when t.slot in ('weapon', 'shield', 'chest', 'legs') then 1 else 0.5 end)::int
$$;
revoke all on function public.material_worth(text, integer), public.tier_bulk(integer), public.temper_units(public.item_templates), public.temper_fee(public.item_templates)
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------------------------------------------
-- 3. Rules that count with the old scale
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.gather_secs(p_tier integer) returns integer language sql immutable as $$ select round(20 + 5 * public.tier_pow(p_tier))::int $$;
create or replace function public.gather_xp_cap(p_tier integer) returns integer language sql immutable as $$
  select case when p_tier >= 14 then 100 else least(100, public.prof_need(p_tier + 1) + case when p_tier >= 7 then 15 else 10 end) end
$$;
select pg_temp.patch('public.gather_xp(integer, integer)', '4 * p_tier else', 'round(4 * public.tier_pow(p_tier))::int else');
select pg_temp.patch('public.gather_chance(integer, integer)', '(p_tool - p_tier)', '(public.tier_pow(p_tool) - public.tier_pow(p_tier))');
select pg_temp.patch('public.gather_speed(integer, integer)', 'coalesce(p_tool, 0)', 'public.tier_pow(p_tool)');
select pg_temp.patch('public.gather_tool_extra(integer)', 'coalesce(p_tool, 0)', 'public.tier_pow(p_tool)');
select pg_temp.patch('public.gather_info(uuid, text, integer)', 'greatest(0, tt - p_tier)', 'greatest(0, public.tier_pow(tt) - public.tier_pow(p_tier))');
select pg_temp.patch('public.gather_info(uuid, text, integer)', '0.10 * greatest(0, tt)', '0.10 * greatest(0, public.tier_pow(tt))');
select pg_temp.patch('public.craft_secs(text, integer, integer, numeric)', '4 + 2 * p_tier', '4 + 2 * public.tier_pow(p_tier)');
select pg_temp.patch('public.craft_secs(text, integer, integer, numeric)', '6 + 3 * p_tier', '6 + 3 * public.tier_pow(p_tier)');
select pg_temp.patch('public.craft_secs(text, integer, integer, numeric)', '12 + 8 * p_tier', '12 + 8 * public.tier_pow(p_tier)');
select pg_temp.patch('public.craft_quality_parts(uuid, text)', '0.04 * tt *', '0.04 * public.tier_pow(tt) *');
select pg_temp.patch('public.work_base(text, integer)', 'greatest(1, coalesce(p_tier, 1)) as t', 'greatest(1, public.tier_pow(coalesce(p_tier, 1))) as t');
select pg_temp.patch('public.spoil_units(integer, text)', '0.4 * p_tier', '0.4 * public.tier_pow(p_tier)');
select pg_temp.patch('public.ench_cost(integer, integer, boolean)', '120 * p_tier * p_lines', 'round(120 * public.tier_pow(p_tier) * p_lines)');
select pg_temp.patch('public.ench_cost(integer, integer, boolean)', '30 * p_tier * p_lines', 'round(30 * public.tier_pow(p_tier) * p_lines)');
select pg_temp.patch('public.grand_cost(integer)', '1500 * p_tier', 'round(1500 * public.tier_pow(p_tier))');
select pg_temp.patch('public.trade_appetite(text, text, integer)', '(0, p_tier - 1)', '(0, public.tier_pow(p_tier) - 1)');
select pg_temp.patch('public.temper_line(text, public.item_templates)', '(tier - 1) / 9.0', '(public.tier_pow(tier) - 1) / 9.0');
select pg_temp.patch('public.charter_rank_cost(integer)', 'least(10, 5 + ceil(p_rank / 2.0)::int)', 'public.no_tier(least(10, 5 + ceil(p_rank / 2.0)::int))');
select pg_temp.patch('public.camp_parts(integer, boolean, numeric, jsonb)', $a$tent numeric := coalesce((gear ->> 'tent')::numeric, 0)$a$, $b$tent numeric := public.tier_pow(coalesce((gear ->> 'tent')::numeric, 0))$b$);
select pg_temp.patch('public.camp_parts(integer, boolean, numeric, jsonb)', $a$bed numeric := coalesce((gear ->> 'bedroll')::numeric, 0)$a$, $b$bed numeric := public.tier_pow(coalesce((gear ->> 'bedroll')::numeric, 0))$b$);
select pg_temp.patch('public.camp_station_q(uuid, text, boolean)', $a$(public.hero_camp_gear(c) ->> public.camp_station(p_method))::numeric)$a$, $b$public.tier_pow((public.hero_camp_gear(c) ->> public.camp_station(p_method))::numeric))$b$);
do $$ declare f regprocedure; begin
  for f in select p.oid::regprocedure from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'night_watch' loop
    perform pg_temp.patch(f, $a$coalesce((public.hero_camp_gear(c) ->> 'wards')::numeric, 0)$a$, $b$public.tier_pow(coalesce((public.hero_camp_gear(c) ->> 'wards')::numeric, 0))$b$);
  end loop;
end $$;
select pg_temp.patch('public.gather_work_speed(uuid, text, integer)', 'coalesce(p_tool, 0)', 'public.tier_pow(p_tool)');
select pg_temp.patch('public.gather_gem_chance(integer)', 'coalesce(p_tool, 0)', 'public.tier_pow(p_tool)');
select pg_temp.patch('public.craft_now(text, integer)', '0.04 * tier * pw', '0.04 * public.tier_pow(tier) * pw');
select pg_temp.patch('public.craft_now(text, integer)', '0.03 * tier * pw', '0.03 * public.tier_pow(tier) * pw');
select pg_temp.patch('public.battle_material_drop()', $a$public.tool_tier(new.character_id, 'skinknife')$a$, $b$public.tier_pow(public.tool_tier(new.character_id, 'skinknife'))$b$);
select pg_temp.patch('public.auto_ff_wins(uuid, bigint, text, integer, numeric)', $a$public.tool_tier(cid, 'skinknife')$a$, $b$public.tier_pow(public.tool_tier(cid, 'skinknife'))$b$);
select pg_temp.patch('public.profession_sheet()', $a$public.tool_tier(c.id, 'skinknife')$a$, $b$public.tier_pow(public.tool_tier(c.id, 'skinknife'))$b$);
select pg_temp.patch('public.profession_sheet()', 'generate_series(1, 10) x', 'generate_series(1, 18) x');
select pg_temp.patch('public.cook_hint()', 'generate_series(1, 10) t', 'generate_series(1, 18) t');
-- A dish is as strong as what goes in, on the old scale.
select pg_temp.patch('public.pot_dish(jsonb, text)', 'select g.*, res.name, res.tier,', 'select g.*, res.name, public.tier_pow(res.tier) as tier,');
select pg_temp.patch('public.cook_burn(uuid, numeric)', 'public.prof_need(greatest(1, ceil(p_tier))::int)', 'public.dish_need(p_tier)');
select pg_temp.patch('public.cook_q_base(uuid, numeric, boolean)', 'public.prof_need(greatest(1, ceil(p_tier))::int)', 'public.dish_need(p_tier)');
select pg_temp.patch('public.tool_find(uuid, integer, integer)', 'least(10, greatest(1, coalesce(p_tier, 1)))', 'least(15, greatest(1, coalesce(p_tier, 1)))');
select pg_temp.patch('public.gather_finish_v0206(uuid)', '(1 + greatest(0, least(tt, 1000) - tier))', '(1 + greatest(0, public.tier_pow(least(tt, 1000)) - public.tier_pow(tier)))');
select pg_temp.patch('public.gather_food(uuid, public.zones, integer, integer, jsonb)', 'r.tier = z.gather_tier', 'r.tier = public.food_tier(z.gather_tier)');
do $$ declare f regprocedure; begin
  for f in select p.oid::regprocedure from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'junk_refresh' and p.prosrc ~ 'abs\(tier' or p.oid = to_regprocedure('public.junk_refresh(text)') loop
    perform pg_temp.patch(f, 'abs(tier - (1 + lv / 6))', 'abs(tier - public.level_tier(lv))');
    perform pg_temp.patch(f, '(r.tier - 1) * 5', 'public.tier_level(r.tier)');
  end loop;
end $$;
-- The harbour towns sell farm goods up to the tiers they did.
create or replace function public.grocer_tier(p_city text) returns integer language sql immutable as $$
  select case p_city when 'hearthmoor' then 3 when 'varrow_landing' then 9 when 'dustwater' then 11 when 'last_wharf' then 13 else 7 end
$$;

-- ---------------------------------------------------------------------------------------------------------------
-- 4. From a tier to an id
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.battle_essence_drop()', $a$'essence_' || tier$a$, $b$'essence_' || public.mat_no(tier)$b$);
select pg_temp.patch('public.battle_material_drop()', $a$'hide_' || tier$a$, $b$'hide_' || public.mat_no(tier)$b$);
select pg_temp.patch('public.battle_material_drop()', $a$'gem_' || tier$a$, $b$'gem_' || public.mat_no(tier)$b$);
select pg_temp.patch('public.auto_ff_wins(uuid, bigint, text, integer, numeric)', $a$_' || mt$a$, $b$_' || public.mat_no(mt)$b$);
select pg_temp.patch('public.disenchant(bigint)', $a$'essence_' || v_tier$a$, $b$'essence_' || public.mat_no(v_tier)$b$);
select pg_temp.patch('public.dismantle_yield(public.inventory, public.item_templates)', $a$_' || tier$a$, $b$_' || public.mat_no(tier)$b$);
select pg_temp.patch('public.economy_tick(text)', $a$_' || tier$a$, $b$_' || public.mat_no(tier)$b$);
select pg_temp.patch('public.ench_pay(uuid, integer, jsonb)', $a$_' || p_tier$a$, $b$_' || public.mat_no(p_tier)$b$);
-- Keen Eye finds the next tier, but nothing from the lands beyond level 70 while you are not there.
select pg_temp.patch('public.gather_finish_v0206(uuid)', $a$least(10, tier + 1)$a$, $b$public.mat_no(case when tier < 15 then tier + 1 else least(18, greatest(tier, tier + (tier > 15)::int)) end)$b$);
select pg_temp.patch('public.gather_finish_v0206(uuid)', $a$_' || tier$a$, $b$_' || public.mat_no(tier)$b$);
select pg_temp.patch('public.gather_food(uuid, public.zones, integer, integer, jsonb)', $a$'gem_' || z.gather_tier$a$, $b$'gem_' || public.mat_no(z.gather_tier)$b$);

-- A piece of item level 75 or more asks for level 70.
select pg_temp.patch('public.equip_item_v0110(bigint, text)', $a$if t.min_level > c.level then raise exception 'You need level % for that', t.min_level using detail = public.err_ev('e_need_level_for_that', jsonb_build_array(t.min_level));$a$,
  $b$if public.wear_level(t.min_level) > c.level then raise exception 'You need level % for that', public.wear_level(t.min_level) using detail = public.err_ev('e_need_level_for_that', jsonb_build_array(public.wear_level(t.min_level)));$b$);
select pg_temp.patch('public.set_arrows(text)', $a$if t.min_level > c.level then raise exception 'You need level % for %', t.min_level, t.name using detail = public.err_ev('e_need_level_for', jsonb_build_array(t.min_level, t.name));$a$,
  $b$if public.wear_level(t.min_level) > c.level then raise exception 'You need level % for %', public.wear_level(t.min_level), t.name using detail = public.err_ev('e_need_level_for', jsonb_build_array(public.wear_level(t.min_level), t.name));$b$);
select pg_temp.patch('public.arrow_current(uuid)', 't.min_level <= c.level', 'public.wear_level(t.min_level) <= c.level');
select pg_temp.patch(p.oid::regprocedure, 'l.min_level <= c.level', 'public.wear_level(l.min_level) <= c.level') from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'auction_browse';

-- Skills learn from a tier as fast as before: with 18 of them a level 60 fight would have taught a third more.
create or replace function public.tier_xp(p_tier integer) returns integer language sql immutable set search_path to 'public' as $$
  select round(public.tier_pow(p_tier))::int
$$;
revoke all on function public.tier_xp(integer) from public, anon, authenticated;
select pg_temp.patch('public.auto_ff_wins(uuid, bigint, text, integer, numeric)', 'mt * n', 'public.tier_xp(mt) * n');
select pg_temp.patch('public.battle_unarmed_xp()', '2 * public.level_tier(coalesce(new.monster_level, 1))', '2 * public.tier_xp(public.level_tier(coalesce(new.monster_level, 1)))');
select pg_temp.patch('public.battle_essence_drop()', $a$'enchanting', tier$a$, $b$'enchanting', public.tier_xp(tier)$b$);
select pg_temp.patch('public.battle_material_drop()', 'pr, 2 * tier)', 'pr, 2 * public.tier_xp(tier))');
select pg_temp.patch('public.battle_material_drop()', 'pr, tier)', 'pr, public.tier_xp(tier))');
select pg_temp.patch('public.battle_material_drop()', $a$'skinning', 2 * tier$a$, $b$'skinning', 2 * public.tier_xp(tier)$b$);
select pg_temp.patch('public.disenchant(bigint)', '4 * v_tier', '4 * public.tier_xp(v_tier)');
select pg_temp.patch(p.oid::regprocedure, '40 * r.tier', '40 * public.tier_xp(r.tier)') from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'enchant_grand';
select pg_temp.patch(p.oid::regprocedure, '8 * r.tier', '8 * public.tier_xp(r.tier)') from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'enchant_random';
select pg_temp.patch(p.oid::regprocedure, '15 * r.tier', '15 * public.tier_xp(r.tier)') from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'enchant_targeted';
select pg_temp.patch('public.herb_alchemy_xp()', 'r.tier * (new.qty', 'public.tier_xp(r.tier) * (new.qty');
select pg_temp.patch(p.oid::regprocedure, '2 * public.level_tier(greatest(1, t.min_level))', '2 * public.tier_xp(public.level_tier(greatest(1, t.min_level)))') from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'temper_put';

-- ---------------------------------------------------------------------------------------------------------------
-- 5. The three highest tiers stay rare: no trader, no trade post and no lucky find sells them. They lie at the bottom of the deepest dungeons.
-- ---------------------------------------------------------------------------------------------------------------
do $$ declare f regprocedure; begin
  for f in select p.oid::regprocedure from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'junk_refresh' and p.prosrc ~ 'item_templates x' loop   -- both forms; the short one only calls the other
    perform pg_temp.patch(f, $a$where x.rarity in ('uncommon', 'rare', 'epic', 'legendary')$a$, $b$where x.min_level <= 70 and x.rarity in ('uncommon', 'rare', 'epic', 'legendary')$b$);
    perform pg_temp.patch(f, $a$where (x.rarity in ('epic', 'legendary', 'mythical') or x.min_level >= 25)$a$, $b$where x.min_level <= 70 and (x.rarity in ('epic', 'legendary', 'mythical') or x.min_level >= 25)$b$);
    perform pg_temp.patch(f, 'where x.id in (select out_id from public.recipes', 'where x.min_level <= 70 and x.id in (select out_id from public.recipes');
    perform pg_temp.patch(f, 'coalesce(x.tool_tier, 1) >= 2', 'coalesce(x.tool_tier, 1) between 2 and 15');
    perform pg_temp.patch(f, 'select id, value, tier from public.resources', 'select id, value, tier from public.resources where tier <= 15');
  end loop;
end $$;
select pg_temp.patch('public.trade_goods(text)', 'r.tier between p.t - 2 and p.t + 1', 'r.tier between p.t - 2 and greatest(p.t, least(15, p.t + 1))');
-- What a guardian of level 65 or more has under its floor: one kind of raw material, better the deeper it lies.
create or replace function public.deep_hoard(cid uuid, p_level integer, p_floor integer) returns void
 language plpgsql security definer set search_path to 'public' as $$
declare tier int; kind text; n int; got int; rid text;
begin
  if p_level < 65 then return; end if;
  tier := case when p_floor >= 7 then 18 when p_floor >= 4 then 17 else 16 end;
  kind := (array['ore', 'wood', 'hide', 'herb', 'gem'])[1 + floor(public.rnd() * 5)::int];
  n := (case tier when 16 then 12 when 17 then 10 else 8 end) + floor(public.rnd() * 7)::int;
  if kind = 'gem' then n := greatest(2, round(n / 3.0)::int); end if;
  rid := kind || '_' || public.mat_no(tier);
  got := public.res_add(cid, rid, n);
  if got > 0 then perform public.write_log(cid, 'loot', format('Below the last stones of this floor lies something older: %s × %s.', got, (select name from public.resources where id = rid))); end if;
end $$;
revoke all on function public.deep_hoard(uuid, integer, integer) from public, anon, authenticated;
select pg_temp.patch('public.dungeon_floor_cleared(uuid, text)', 'perform public.tool_find_chest(cid, m.level, z.floor);', 'perform public.tool_find_chest(cid, m.level, z.floor); perform public.deep_hoard(cid, m.level, z.floor);');

-- ---------------------------------------------------------------------------
-- The eight new tiers themselves. Written by scripts/tiers18/gen.mjs from scripts/tiers18/words.mjs.
-- An id ends in the NUMBER of the material (11 to 18), because the numbers 8, 9 and 10 were taken long ago; mat_no() and no_tier() translate.
-- ---------------------------------------------------------------------------
drop table if exists pg_temp.t18_word; drop table if exists pg_temp.t18_fam; drop table if exists pg_temp.t18_mat; drop table if exists pg_temp.t18_new; drop table if exists pg_temp.t18_old;
create temp table t18_old (en text, uk text);
insert into t18_old values ('Void Essence', 'Есенція порожнечі'), ('Celestial Essence', 'Небесна есенція'), ('Heartstone Essence', 'Есенція серцекаменю');
create temp table t18_word (no int, lv int, cls text, en text, uk text);
insert into t18_word values
  (11, 35, 'metal', 'Rimesteel', 'з паморозевої сталі'),
  (11, 35, 'plate', 'Rimeplate', 'з паморозевої сталі'),
  (11, 35, 'scale', 'Rimescale', 'з паморозевої сталі'),
  (11, 35, 'robe', 'Rimewoven', 'з паморозевої тканини'),
  (11, 35, 'wood', 'Silverfir', 'зі срібної ялиці'),
  (11, 35, 'beast', 'Frostmane', 'зі шкіри морозогрива'),
  (11, 35, 'gem', 'Ice Topaz', 'з крижаним топазом'),
  (11, 35, 'lens', 'Ice Topaz', 'з крижаним топазом'),
  (12, 45, 'metal', 'Moonsteel', 'з місячної сталі'),
  (12, 45, 'plate', 'Moonplate', 'з місячної сталі'),
  (12, 45, 'scale', 'Moonscale', 'з місячної сталі'),
  (12, 45, 'robe', 'Nightwoven', 'з нічної тканини'),
  (12, 45, 'wood', 'Moonwillow', 'з місячної верби'),
  (12, 45, 'beast', 'Nightstalker', 'зі шкіри нічника'),
  (12, 45, 'gem', 'Tanzanite', 'з танзанітом'),
  (12, 45, 'lens', 'Tanzanite', 'з танзанітом'),
  (13, 55, 'metal', 'Sunbrass', 'із сонячної латуні'),
  (13, 55, 'plate', 'Sunplate', 'із сонячної латуні'),
  (13, 55, 'scale', 'Sunscale', 'із сонячної латуні'),
  (13, 55, 'robe', 'Sunwoven', 'із сонячної тканини'),
  (13, 55, 'wood', 'Sunoak', 'із сонячного дуба'),
  (13, 55, 'beast', 'Griffin', 'зі шкіри грифона'),
  (13, 55, 'gem', 'Sunstone', 'із сонячним каменем'),
  (13, 55, 'lens', 'Sunstone', 'із сонячним каменем'),
  (14, 65, 'metal', 'Kingsgold', 'з королівського золота'),
  (14, 65, 'plate', 'Kingsplate', 'з королівського золота'),
  (14, 65, 'scale', 'Kingscale', 'з королівського золота'),
  (14, 65, 'robe', 'Kingswoven', 'з королівської тканини'),
  (14, 65, 'wood', 'Royal Cedar', 'з королівського кедра'),
  (14, 65, 'beast', 'Mammoth', 'зі шкіри мамута'),
  (14, 65, 'gem', 'Royal Amethyst', 'з королівським аметистом'),
  (14, 65, 'lens', 'Royal Amethyst', 'з королівським аметистом'),
  (15, 70, 'metal', 'Vaelsteel', 'з ваельської сталі'),
  (15, 70, 'plate', 'Vaelplate', 'з ваельської сталі'),
  (15, 70, 'scale', 'Vaelscale', 'з ваельської сталі'),
  (15, 70, 'robe', 'Vaelwoven', 'з ваельської тканини'),
  (15, 70, 'wood', 'Worldthorn', 'зі світового терену'),
  (15, 70, 'beast', 'Elder Dragon', 'зі шкіри стародавнього дракона'),
  (15, 70, 'gem', 'Black Diamond', 'з чорним діамантом'),
  (15, 70, 'lens', 'Black Diamond', 'з чорним діамантом'),
  (16, 75, 'metal', 'Godmarrow', 'з божої кістки'),
  (16, 75, 'plate', 'Marrowplate', 'з божої кістки'),
  (16, 75, 'scale', 'Marrowscale', 'з божої кістки'),
  (16, 75, 'robe', 'Tidewoven', 'з припливної тканини'),
  (16, 75, 'wood', 'Bonewood', 'з костодерева'),
  (16, 75, 'beast', 'Leviathan', 'зі шкіри левіафана'),
  (16, 75, 'gem', 'Leviathan Pearl', 'з перлиною левіафана'),
  (16, 75, 'lens', 'Leviathan Pearl', 'з перлиною левіафана'),
  (17, 80, 'metal', 'Gloomsilver', 'з морочного срібла'),
  (17, 80, 'plate', 'Gloomplate', 'з морочного срібла'),
  (17, 80, 'scale', 'Gloomscale', 'з морочного срібла'),
  (17, 80, 'robe', 'Gloomwoven', 'з морочної тканини'),
  (17, 80, 'wood', 'Lanternwood', 'з ліхтарного дерева'),
  (17, 80, 'beast', 'Gloamwing', 'зі шкіри морококрила'),
  (17, 80, 'gem', 'Eclipse Stone', 'з каменем затемнення'),
  (17, 80, 'lens', 'Eclipse Stone', 'з каменем затемнення'),
  (18, 90, 'metal', 'Worldsteel', 'зі світової сталі'),
  (18, 90, 'plate', 'Worldplate', 'зі світової сталі'),
  (18, 90, 'scale', 'Worldscale', 'зі світової сталі'),
  (18, 90, 'robe', 'Worldwoven', 'зі світової тканини'),
  (18, 90, 'wood', 'Lastwood', 'з останнього дерева'),
  (18, 90, 'beast', 'Chainbeast', 'зі шкіри ланцюгозвіра'),
  (18, 90, 'gem', 'Worldshard', 'з уламком світу'),
  (18, 90, 'lens', 'Worldshard', 'з уламком світу');
create temp table t18_fam (fam text, cls text, en text, uk text);
insert into t18_fam values
  ('shop_slash1', 'metal', '# Sword', 'Меч #'),
  ('shop_slash2', 'metal', '# Greatsword', 'Дворучний меч #'),
  ('shop_pierce1', 'metal', '# Dagger', 'Кинджал #'),
  ('shop_pierce2', 'metal', '# Warpick', 'Клевець #'),
  ('shop_blunt1', 'metal', '# Mace', 'Булава #'),
  ('shop_blunt2', 'metal', '# Maul', 'Кувалда #'),
  ('shop_pole1', 'metal', '# Spear', 'Спис #'),
  ('shop_pole2', 'metal', '# Halberd', 'Алебарда #'),
  ('shop_knuckles', 'metal', '# Knuckles', 'Кастети #'),
  ('shop_gauntlet', 'metal', '# Spiked Gauntlets', 'Шипасті рукавиці #'),
  ('shop_chain', 'metal', '# Chain Blade', 'Ланцюгове лезо #'),
  ('shop_vowblade', 'metal', '# Vowblade', 'Меч клятви #'),
  ('shop_twinblade', 'metal', '# Twinblade', 'Двоклинок #'),
  ('shop_bannerspear', 'metal', '# Banner Spear', 'Спис зі стягом #'),
  ('shop_clockhand', 'metal', '# Clock Hand', 'Годинникова стрілка #'),
  ('shop_gravespade', 'metal', '# Grave Spade', 'Заступ #'),
  ('shop_trident', 'metal', '# Trident', 'Тризуб #'),
  ('shop_scythe', 'metal', '# Scythe', 'Коса #'),
  ('shop_shield', 'metal', '# Shield', 'Щит #'),
  ('shop_spiked', 'metal', 'Spiked # Shield', 'Шипастий щит #'),
  ('shop_quill', 'metal', '# Quill', 'Перо #'),
  ('shop_bow', 'wood', '# Bow', 'Лук #'),
  ('shop_crossbow', 'wood', '# Crossbow', 'Арбалет #'),
  ('shop_qstaff', 'wood', '# Quarterstaff', 'Бойова жердина #'),
  ('shop_staff', 'wood', '# Staff', 'Посох #'),
  ('shop_wand', 'wood', '# Wand', 'Жезл #'),
  ('shop_totem', 'wood', '# Totem', 'Тотем #'),
  ('shop_lute', 'wood', '# Lute', 'Лютня #'),
  ('shop_deck', 'wood', '# Deck of Cards', 'Колода карт #'),
  ('shop_paperhat', 'wood', '# Paper Hat', 'Паперовий капелюх #'),
  ('shop_grimoire', 'beast', '#-Bound Codex', 'Кодекс у палітурці #'),
  ('shop_heavy_chest', 'plate', '# Breastplate', 'Кіраса #'),
  ('shop_heavy_feet', 'plate', '# Sabatons', 'Латні чоботи #'),
  ('shop_heavy_hands', 'plate', '# Gauntlets', 'Латні рукавиці #'),
  ('shop_heavy_head', 'plate', '# Helm', 'Шолом #'),
  ('shop_heavy_legs', 'plate', '# Greaves', 'Латні поножі #'),
  ('shop_heavy_shoulders', 'plate', '# Pauldrons', 'Латні наплічники #'),
  ('shop_plumehelm', 'plate', '# Plumed Helm', 'Шолом із плюмажем #'),
  ('shop_medium_chest', 'scale', '# Hauberk', 'Луската кольчуга #'),
  ('shop_medium_feet', 'scale', '# Boots', 'Лускаті чоботи #'),
  ('shop_medium_hands', 'scale', '# Gauntlets', 'Лускаті рукавиці #'),
  ('shop_medium_head', 'scale', '# Coif', 'Лускатий каптур #'),
  ('shop_medium_legs', 'scale', '# Chausses', 'Лускаті ногавиці #'),
  ('shop_medium_shoulders', 'scale', '# Shoulderguards', 'Лускаті наплічники #'),
  ('shop_light_chest', 'beast', '# Jerkin', 'Куртка #'),
  ('shop_light_feet', 'beast', '# Boots', 'Чоботи #'),
  ('shop_light_hands', 'beast', '# Gloves', 'Рукавиці #'),
  ('shop_light_head', 'beast', '# Cap', 'Шапка #'),
  ('shop_light_legs', 'beast', '# Breeches', 'Бриджі #'),
  ('shop_light_shoulders', 'beast', '# Spaulders', 'Наплічники #'),
  ('shop_featherhat', 'beast', '# Feathered Hat', 'Капелюх із пером #'),
  ('shop_mask', 'beast', '# Mask', 'Маска #'),
  ('shop_antlercrown', 'beast', '# Antler Crown', 'Рогата корона #'),
  ('shop_souwester', 'beast', '# Sou''wester', 'Зюйдвестка #'),
  ('shop_robe_chest', 'robe', '# Robe', 'Мантія #'),
  ('shop_robe_feet', 'robe', '# Slippers', 'Черевички #'),
  ('shop_robe_hands', 'robe', '# Wraps', 'Обмотки #'),
  ('shop_robe_head', 'robe', '# Hood', 'Каптур #'),
  ('shop_robe_legs', 'robe', '# Leggings', 'Штани #'),
  ('shop_robe_shoulders', 'robe', '# Mantle', 'Накидка #'),
  ('shop_blindfold', 'robe', '# Blindfold', 'Пов''язка на очі #'),
  ('shop_nightcap', 'robe', '# Nightcap', 'Нічний ковпак #'),
  ('shop_shroud', 'robe', '# Shroud', 'Саван #'),
  ('shop_twohood', 'robe', '# Two-Sided Hood', 'Двобічний каптур #'),
  ('shop_veil', 'robe', '# Veil', 'Вуаль #'),
  ('shop_bonecirclet', 'gem', '# Circlet', 'Обруч #'),
  ('shop_goggles', 'lens', '# Goggles', 'Окуляри #'),
  ('craft_belt', 'beast', '# Baldric', 'Перев''язь #'),
  ('craft_pack', 'beast', '# Trekker''s Pack', 'Похідний наплічник #'),
  ('craft_fang', 'gem', '# Fang Pendant', 'Кулон-ікло #'),
  ('craft_focus', 'gem', '# Focus Pendant', 'Кулон зосередження #'),
  ('craft_ward', 'gem', '# Ward Amulet', 'Захисний амулет #'),
  ('craft_might', 'gem', '# Band of Might', 'Каблучка сили #'),
  ('craft_sage', 'gem', '# Band of Insight', 'Каблучка проникливості #'),
  ('craft_swift', 'gem', '# Band of Swiftness', 'Каблучка спритності #'),
  ('craft_idol', 'wood', 'Carved # Idol', 'Різьблений ідол #'),
  ('craft_lens', 'lens', 'Ground # Lens', 'Шліфована лінза #'),
  ('tool_axe', 'metal', '# Woodaxe', 'Сокира лісоруба #'),
  ('tool_chisel', 'metal', '# Gem Chisel', 'Різець гранувальника #'),
  ('tool_cookpot', 'metal', '# Chef''s Pot', 'Казан кухаря #'),
  ('tool_fishrod', 'wood', '# Fishing Rod', 'Вудка #'),
  ('tool_hammer', 'metal', '# Smithing Hammer', 'Ковальський молот #'),
  ('tool_knife', 'metal', '# Tanner''s Knife', 'Ніж кушніра #'),
  ('tool_mortar', 'metal', '# Mortar and Pestle', 'Ступка з товкачиком #'),
  ('tool_needle', 'metal', '# Tailor''s Needle', 'Кравецька голка #'),
  ('tool_pick', 'metal', '# Pickaxe', 'Кайло #'),
  ('tool_rod', 'metal', '# Enchanter''s Rod', 'Жезл зачаровувача #'),
  ('tool_saw', 'metal', '# Carpenter''s Saw', 'Теслярська пилка #'),
  ('tool_sickle', 'metal', '# Sickle', 'Серп #'),
  ('tool_skinknife', 'metal', '# Skinning Knife', 'Ніж для білування #'),
  ('camp_bedroll', 'beast', '# Bedroll', 'Спальник #'),
  ('camp_tent', 'beast', '# Tent', 'Намет #'),
  ('camp_cauldron', 'metal', '# Camp Cauldron', 'Табірний казан #'),
  ('camp_oven', 'metal', '# Camp Oven', 'Табірна піч #'),
  ('camp_spit', 'metal', '# Roasting Spit', 'Рожен #'),
  ('camp_wards', 'wood', '# Ward Stakes', 'Обережні кілки #');
create temp table t18_mat (no int, kind text, en text, uk text);
insert into t18_mat values
  (11, 'ore', 'Rimesteel Ore', 'Руда паморозевої сталі'),
  (11, 'gem', 'Ice Topaz', 'Крижаний топаз'),
  (11, 'wood', 'Silverfir Log', 'Колода срібної ялиці'),
  (11, 'herb', 'Rimeflower', 'Паморозник'),
  (11, 'hide', 'Frostmane Hide', 'Шкура морозогрива'),
  (11, 'ingot', 'Rimesteel Ingot', 'Злиток паморозевої сталі'),
  (11, 'cutgem', 'Cut Ice Topaz', 'Огранований крижаний топаз'),
  (11, 'plank', 'Silverfir Plank', 'Дошка срібної ялиці'),
  (11, 'leather', 'Frostmane Leather', 'Шкіра морозогрива'),
  (11, 'essence', 'Boreal Essence', 'Північна есенція'),
  (12, 'ore', 'Moonsteel Ore', 'Руда місячної сталі'),
  (12, 'gem', 'Tanzanite', 'Танзаніт'),
  (12, 'wood', 'Moonwillow Log', 'Колода місячної верби'),
  (12, 'herb', 'Moonpetal', 'Місячна пелюстка'),
  (12, 'hide', 'Nightstalker Hide', 'Шкура нічника'),
  (12, 'ingot', 'Moonsteel Ingot', 'Злиток місячної сталі'),
  (12, 'cutgem', 'Cut Tanzanite', 'Огранований танзаніт'),
  (12, 'plank', 'Moonwillow Plank', 'Дошка місячної верби'),
  (12, 'leather', 'Nightstalker Leather', 'Шкіра нічника'),
  (12, 'essence', 'Lunar Essence', 'Місячна есенція'),
  (13, 'ore', 'Sunbrass Ore', 'Руда сонячної латуні'),
  (13, 'gem', 'Sunstone', 'Сонячний камінь'),
  (13, 'wood', 'Sunoak Log', 'Колода сонячного дуба'),
  (13, 'herb', 'Sunspear', 'Сонячний спис'),
  (13, 'hide', 'Griffin Hide', 'Шкура грифона'),
  (13, 'ingot', 'Sunbrass Ingot', 'Злиток сонячної латуні'),
  (13, 'cutgem', 'Cut Sunstone', 'Огранований сонячний камінь'),
  (13, 'plank', 'Sunoak Plank', 'Дошка сонячного дуба'),
  (13, 'leather', 'Griffin Leather', 'Шкіра грифона'),
  (13, 'essence', 'Solar Essence', 'Сонячна есенція'),
  (14, 'ore', 'Kingsgold Ore', 'Руда королівського золота'),
  (14, 'gem', 'Royal Amethyst', 'Королівський аметист'),
  (14, 'wood', 'Royal Cedar Log', 'Колода королівського кедра'),
  (14, 'herb', 'Kingscrown', 'Королівський вінець'),
  (14, 'hide', 'Mammoth Hide', 'Шкура мамута'),
  (14, 'ingot', 'Kingsgold Ingot', 'Злиток королівського золота'),
  (14, 'cutgem', 'Cut Royal Amethyst', 'Огранований королівський аметист'),
  (14, 'plank', 'Royal Cedar Plank', 'Дошка королівського кедра'),
  (14, 'leather', 'Mammoth Leather', 'Шкіра мамута'),
  (14, 'essence', 'Regal Essence', 'Королівська есенція'),
  (15, 'ore', 'Vaelsteel Ore', 'Руда ваельської сталі'),
  (15, 'gem', 'Black Diamond', 'Чорний діамант'),
  (15, 'wood', 'Worldthorn Log', 'Колода світового терену'),
  (15, 'herb', 'Vael Lotus', 'Ваельський лотос'),
  (15, 'hide', 'Elder Dragon Hide', 'Шкура стародавнього дракона'),
  (15, 'ingot', 'Vaelsteel Ingot', 'Злиток ваельської сталі'),
  (15, 'cutgem', 'Cut Black Diamond', 'Огранований чорний діамант'),
  (15, 'plank', 'Worldthorn Plank', 'Дошка світового терену'),
  (15, 'leather', 'Elder Dragon Leather', 'Шкіра стародавнього дракона'),
  (15, 'essence', 'Eternal Essence', 'Вічна есенція'),
  (16, 'ore', 'Godmarrow Ore', 'Руда божої кістки'),
  (16, 'gem', 'Leviathan Pearl', 'Перлина левіафана'),
  (16, 'wood', 'Bonewood Log', 'Колода костодерева'),
  (16, 'herb', 'Marrowcap', 'Кістяний гриб'),
  (16, 'hide', 'Leviathan Hide', 'Шкура левіафана'),
  (16, 'ingot', 'Godmarrow Ingot', 'Злиток божої кістки'),
  (16, 'cutgem', 'Cut Leviathan Pearl', 'Огранована перлина левіафана'),
  (16, 'plank', 'Bonewood Plank', 'Дошка костодерева'),
  (16, 'leather', 'Leviathan Leather', 'Шкіра левіафана'),
  (16, 'essence', 'Drowned Essence', 'Потонула есенція'),
  (17, 'ore', 'Gloomsilver Ore', 'Руда морочного срібла'),
  (17, 'gem', 'Eclipse Stone', 'Камінь затемнення'),
  (17, 'wood', 'Lanternwood Log', 'Колода ліхтарного дерева'),
  (17, 'herb', 'Nightlily', 'Нічна лілея'),
  (17, 'hide', 'Gloamwing Hide', 'Шкура морококрила'),
  (17, 'ingot', 'Gloomsilver Ingot', 'Злиток морочного срібла'),
  (17, 'cutgem', 'Cut Eclipse Stone', 'Огранований камінь затемнення'),
  (17, 'plank', 'Lanternwood Plank', 'Дошка ліхтарного дерева'),
  (17, 'leather', 'Gloamwing Leather', 'Шкіра морококрила'),
  (17, 'essence', 'Umbral Essence', 'Тіньова есенція'),
  (18, 'ore', 'Worldsteel Ore', 'Руда світової сталі'),
  (18, 'gem', 'Worldshard', 'Уламок світу'),
  (18, 'wood', 'Lastwood Log', 'Колода останнього дерева'),
  (18, 'herb', 'Last Rose', 'Остання троянда'),
  (18, 'hide', 'Chainbeast Hide', 'Шкура ланцюгозвіра'),
  (18, 'ingot', 'Worldsteel Ingot', 'Злиток світової сталі'),
  (18, 'cutgem', 'Cut Worldshard', 'Огранований уламок світу'),
  (18, 'plank', 'Lastwood Plank', 'Дошка останнього дерева'),
  (18, 'leather', 'Chainbeast Leather', 'Шкіра ланцюгозвіра'),
  (18, 'essence', 'Endless Essence', 'Безмежна есенція');
create temp table t18_new (no int, lv int, arrow text, arrow_en text, arrow_uk text, flavor text, flavor_uk text);
insert into t18_new values
  (11, 35, 'arrows_rime', 'Quiver of Rimesteel Arrows', 'Сагайдак стріл з паморозевої сталі', 'Cold to the touch, even beside the fire.', 'Холодить руку навіть біля вогню.'),
  (12, 45, 'arrows_moon', 'Quiver of Moonsteel Arrows', 'Сагайдак стріл з місячної сталі', 'It was forged on a clear night, and it shows.', 'Зроблено ясної ночі, і це видно.'),
  (13, 55, 'arrows_sun', 'Quiver of Sunbrass Arrows', 'Сагайдак стріл із сонячної латуні', 'It keeps the warmth of the last summer.', 'Зберігає тепло минулого літа.'),
  (14, 65, 'arrows_king', 'Quiver of Kingsgold Arrows', 'Сагайдак стріл з королівського золота', 'Kings were buried in worse.', 'Королів ховали і в гіршому.'),
  (15, 70, 'arrows_vael', 'Quiver of Vaelsteel Arrows', 'Сагайдак стріл з ваельської сталі', 'The smiths of the old empire knew one more secret.', 'Ковалі давньої імперії знали ще один секрет.'),
  (16, 75, 'arrows_marrow', 'Quiver of Godmarrow Arrows', 'Сагайдак стріл з божої кістки', 'Something that big should not have been able to die.', 'Щось таке велике не мало б уміти вмирати.'),
  (17, 80, 'arrows_gloom', 'Quiver of Gloomsilver Arrows', 'Сагайдак стріл з морочного срібла', 'It gives back a little of the light it swallowed.', 'Повертає дрібку світла з того, що проковтнуло.'),
  (18, 90, 'arrows_world', 'Quiver of Worldsteel Arrows', 'Сагайдак стріл зі світової сталі', 'A piece of the edge, and it still remembers the rest.', 'Уламок краю, що досі пам''ятає решту.');

-- Materials.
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
  join public.shop_stock b on b.item_id like 'shop\_%\_10'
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
  from (select x.npc, x.item_id, b.sort + 500 * (public.no_tier(substring(x.item_id from '_(\d+)$')::int) - 7) sort
          from public.shop_stock x join public.shop_stock b on b.npc = x.npc and b.item_id = regexp_replace(x.item_id, '_\d+$', '_7')
         where x.item_id ~ '^shop_.*_(8|9|1\d)$'
        union all
        select x.npc, x.item_id, 3250 + 500 * (public.level_tier(t.min_level) - 7) from public.shop_stock x join public.item_templates t on t.id = x.item_id
         where x.npc = 'fletcher' and t.slot = 'arrows' and t.min_level > 30) q
 where s.npc = q.npc and s.item_id = q.item_id and s.sort is distinct from q.sort;

-- Recipes, on the pattern of number 10. Making a piece needs the skill of its tier; refining about 0.6 of it (and 75, 80, 85 for the three highest).
create or replace function pg_temp.t18_refine(rank int) returns int language sql as $f$ select case when rank > 15 then 75 + 5 * (rank - 16) else round(0.6 * public.prof_need(rank))::int end $f$;
update public.recipes set sort = sort * 100 where (select max(sort) from public.recipes) < 5000;   -- room for 18 tiers in every family
insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station, pattern)
select regexp_replace(b.id, '_10$', '_' || l.no),
       case when b.out_kind = 'item' then i.name when b.id like 'r\_transmute%' then 'Transmute ' || o.name when b.id like 'r\_essence%' then 'Fuse ' || o.name else o.name end,
       b.kind, b.out_kind, regexp_replace(b.out_id, '_10$', '_' || l.no), b.out_qty,
       replace(b.inputs::text, '_10"', '_' || l.no || '"')::jsonb, b.gold, l.rank, b.sort, b.prof,
       case when b.kind = 'material' then pg_temp.t18_refine(l.rank) else public.prof_need(l.rank) end, b.station,
       replace(b.pattern::text, '_10"', '_' || l.no || '"')::jsonb
  from t18_line l
  join public.recipes b on b.id ~ '_10$' and b.out_id ~ '_10$' and b.id not like 'r\_essence\_down%'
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
  from (select x.id, jsonb_build_object(k.id, k.qty) inp, k.word || (select name from public.resources where id = case when x.id like 'r\_essence\_down%' then k.id else x.out_id end) as name
          from public.recipes x
          cross join lateral (select case when x.id like 'r\_transmute%' then 'herb_' || public.mat_no(x.tier - 1) when x.id like '%\_up\_%' then 'essence_' || public.mat_no(x.tier - 1) else 'essence_' || public.mat_no(x.tier + 1) end id,
                                     case when x.id like '%\_down\_%' then 1 else 3 end qty,
                                     case when x.id like 'r\_transmute%' then 'Transmute ' when x.id like '%\_up\_%' then 'Fuse ' else 'Split ' end word) k
         where x.id ~ '^r_(essence_(up|down)|transmute_herb)_\d+$') q
 where x.id = q.id and (x.name is distinct from q.name or not (x.pattern -> 'in') @> q.inp);
-- In every family the recipes climb by tier.
update public.recipes x set sort = q.sort
  from (select id, 100 * (min(sort) over (partition by case when id like 'r\_arrows%' then 'r_arrows' else regexp_replace(id, '_\d+$', '') end) / 100) + tier sort
          from public.recipes where id ~ '_\d+$' or id like 'r\_arrows%') q
 where x.id = q.id and x.sort is distinct from q.sort;
do $$ begin perform public.recipes_price(); end $$;

-- A temper for every new metal, wood and leather.
insert into public.tempers (id, family, tier, word, w_key, w_lo, w_hi, a_key, a_lo, a_hi, s_key, s_lo, s_hi) values
  ('ingot_11', 'ingot', public.no_tier(11), 'Merciless', 'lo:dmg', 0.08, 0.2, 'lo:taken', -0.03, -0.075, null, null, null),
  ('ingot_12', 'ingot', public.no_tier(12), 'Moonlit', 'night:dmg', 0.06, 0.15, 'night:taken', -0.02, -0.05, null, null, null),
  ('ingot_13', 'ingot', public.no_tier(13), 'Radiant', 'hi:dmg', 0.05, 0.13, 'full:taken', -0.03, -0.075, null, null, null),
  ('ingot_14', 'ingot', public.no_tier(14), 'Proud', 'broke:dmg', 0.08, 0.2, 'gold_pct', 0.016, 0.04, 'block', 0.015, 0.04),
  ('ingot_15', 'ingot', public.no_tier(15), 'Steadfast', 'late:dmg', 0.06, 0.16, 'late:taken', -0.02, -0.05, null, null, null),
  ('ingot_16', 'ingot', public.no_tier(16), 'Primal', 'crit_dmg', 0.08, 0.2, 'hp_pct', 0.016, 0.04, null, null, null),
  ('ingot_17', 'ingot', public.no_tier(17), 'Shrouded', 'stun:dmg', 0.1, 0.25, 'dodge', 0.009, 0.022, null, null, null),
  ('ingot_18', 'ingot', public.no_tier(18), 'Titanic', 'ramp:dmg', 0.008, 0.02, 'near:taken', -0.018, -0.042, null, null, null),
  ('plank_11', 'plank', public.no_tier(11), 'Crisp', 'crit', 0.02, 0.06, null, null, null, null, null, null),
  ('plank_12', 'plank', public.no_tier(12), 'Dreaming', 'mregen', 0.004, 0.012, null, null, null, null, null, null),
  ('plank_13', 'plank', public.no_tier(13), 'Bright', 'hi:dmg', 0.05, 0.13, null, null, null, null, null, null),
  ('plank_14', 'plank', public.no_tier(14), 'Noble', 'combo:dmg', 0.04, 0.12, null, null, null, null, null, null),
  ('plank_15', 'plank', public.no_tier(15), 'Thorny', 'broke:dmg', 0.08, 0.2, null, null, null, null, null, null),
  ('plank_16', 'plank', public.no_tier(16), 'Hollow', 'lifesteal', 0.02, 0.05, null, null, null, null, null, null),
  ('plank_17', 'plank', public.no_tier(17), 'Glowing', 'night:dmg', 0.06, 0.15, null, null, null, null, null, null),
  ('plank_18', 'plank', public.no_tier(18), 'Final', 'lo:dmg', 0.08, 0.2, null, null, null, null, null, null),
  ('leather_11', 'leather', public.no_tier(11), 'Shaggy', 'state:dmg', 0.05, 0.13, 'full:taken', -0.03, -0.075, null, null, null),
  ('leather_12', 'leather', public.no_tier(12), 'Stealthy', 'crit_dmg', 0.06, 0.18, 'first_strike', 0.03, 0.075, null, null, null),
  ('leather_13', 'leather', public.no_tier(13), 'Soaring', 'far:dmg', 0.05, 0.12, 'far:taken', -0.02, -0.05, null, null, null),
  ('leather_14', 'leather', public.no_tier(14), 'Massive', 'hp_pct', 0.02, 0.05, 'def_pct', 0.02, 0.048, null, null, null),
  ('leather_15', 'leather', public.no_tier(15), 'Fiery', 'combo:dmg', 0.04, 0.12, 'combo:dmg', 0.015, 0.035, null, null, null),
  ('leather_16', 'leather', public.no_tier(16), 'Tidal', 'regen', 0.003, 0.008, 'regen', 0.001, 0.0025, null, null, null),
  ('leather_17', 'leather', public.no_tier(17), 'Ghostly', 'spen', 0.03, 0.08, 'dodge', 0.009, 0.022, null, null, null),
  ('leather_18', 'leather', public.no_tier(18), 'Unbroken', 'tenacity', 0.08, 0.2, 'near:taken', -0.018, -0.042, null, null, null)
on conflict (id) do nothing;

-- The word itself, for the names of items (temper_word of 0273).
create or replace function public.temper_word(p_temper text) returns text language sql immutable set search_path to 'public' as $$
  select (array['Lively', 'Honest', 'Pure', 'Heavy', 'True', 'Angry', 'Barbed', 'Hungry', 'Swift', 'Living', 'Merciless', 'Moonlit', 'Radiant', 'Proud', 'Steadfast', 'Primal', 'Shrouded', 'Titanic'])[substr(p_temper, 7)::int] where p_temper like 'ingot\_%'
  union all select (array['Light', 'Stout', 'Springy', 'Patient', 'Stubborn', 'Warm', 'Wild', 'Pale', 'Deep', 'Kind', 'Crisp', 'Dreaming', 'Bright', 'Noble', 'Thorny', 'Hollow', 'Glowing', 'Final'])[substr(p_temper, 7)::int] where p_temper like 'plank\_%'
  union all select (array['Patched', 'Nimble', 'Weathered', 'Padded', 'Scaly', 'Hot', 'Bristly', 'Sated', 'Towering', 'Faithful', 'Shaggy', 'Stealthy', 'Soaring', 'Massive', 'Fiery', 'Tidal', 'Ghostly', 'Unbroken'])[substr(p_temper, 9)::int] where p_temper like 'leather\_%'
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
-- ---- Ukrainian (written by scripts/l10n0277/gen.mjs) ----
-- Interface, patch notes and journal lines (120)
with t(k, uk, src) as (values
  ('Worldsteel: the best there is.', 'Світова сталь: найкраще, що є.', 'Worldsteel: the best there is.'),
  ('Every 5 levels to 70', 'Кожні 5 рівнів до 70', 'Every 5 levels to 70'),
  ('A new tier of gear and materials, from Iron at level 5 to Vaelsteel at 70.', 'Новий ранг спорядження й матеріалів, від рангу «Залізо» на рівні 5 до рангу «Ваельська сталь» на рівні 70.', 'A new tier of gear and materials, from Iron at level 5 to Vaelsteel at 70.'),
  ('Level 70, skill 90', 'Рівень 70, навичка 90', 'Level 70, skill 90'),
  ('Step', 'Крок', 'Step'),
  ('Vaelsteel tool, skill 100', 'Інструмент із ваельської сталі, навичка 100', 'Vaelsteel tool, skill 100'),
  ('· worn from level {0}', '· носять із рівня {0}', '· worn from level {0}'),
  ('worn from level {0}', 'носять із рівня {0}', 'worn from level {0}'),
  ('{0} Kept in the Resource Bag: you hold', '{0} Зберігається в Сумці ресурсів: у вас', '{0} Kept in the Resource Bag: you hold'),
  ('From under the guardians of the deepest dungeons, for gear of item level {0}.', 'З-під вартових найглибших підземель, для спорядження з рівнем предмета {0}.', 'From under the guardians of the deepest dungeons, for gear of item level {0}.'),
  ('Found in lands of level {0} and used for gear of that level.', 'Трапляється в землях рівня {0} і йде на спорядження того самого рівня.', 'Found in lands of level {0} and used for gear of that level.'),
  ('Under the dungeons', 'Під підземеллями', 'Under the dungeons'),
  ('Floor guardians of level 65 and up lie on one kind of raw material each time you beat them. This tier is under floors 1 to 3.', 'Вартові поверхів рівня 65 і вище щоразу, як ви їх здолаєте, лишають сировину одного виду, на якій лежали. Цей ранг лежить під поверхами 1-3.', 'Floor guardians of level 65 and up lie on one kind of raw material each time you beat them. This tier is under floors 1 to 3.'),
  ('Floor guardians of level 65 and up lie on one kind of raw material each time you beat them. This tier is under floors 4 to 6.', 'Вартові поверхів рівня 65 і вище щоразу, як ви їх здолаєте, лишають сировину одного виду, на якій лежали. Цей ранг лежить під поверхами 4-6.', 'Floor guardians of level 65 and up lie on one kind of raw material each time you beat them. This tier is under floors 4 to 6.'),
  ('Floor guardians of level 65 and up lie on one kind of raw material each time you beat them. This tier is under floor 7.', 'Вартові поверхів рівня 65 і вище щоразу, як ви їх здолаєте, лишають сировину одного виду, на якій лежали. Цей ранг лежить під поверхом 7.', 'Floor guardians of level 65 and up lie on one kind of raw material each time you beat them. This tier is under floor 7.'),
  ('Combining three rank {0} runes takes {1}.', 'Щоб з''єднати три руни рангу {0}, треба {1}.', 'Combining three rank {0} runes takes {1}.'),
  ('Damage from nearly beaten foes', 'Шкода від ворогів при смерті', 'Damage from nearly beaten foes'),
  ('Damage taken at night', 'Отримана шкода вночі', 'Damage taken at night'),
  ('Damage late in a fight', 'Шкода в довгому бою', 'Damage late in a fight'),
  ('Damage taken late in a fight', 'Отримана шкода в довгому бою', 'Damage taken late in a fight'),
  ('Damage to stunned foes', 'Шкода по приголомшених ворогах', 'Damage to stunned foes'),
  ('Damage that grows every turn', 'Шкода, що росте щоходу', 'Damage that grows every turn'),
  ('Damage taken up close', 'Отримана шкода зблизька', 'Damage taken up close'),
  ('Damage from afar', 'Шкода здалеку', 'Damage from afar'),
  ('Damage taken from afar', 'Отримана шкода здалеку', 'Damage taken from afar'),
  ('Below the last stones of this floor lies something older: {0} × {1}.', 'Під останнім камінням цього поверху лежить щось давніше: {0} × {1}.', 'Below the last stones of this floor lies something older: {0} × {1}.'),
  ('Ore and ingots carry the name of the metal. Planks, leather and cut gems carry the name of the log, the hide or the gem they are made of.', 'Руда й зливки мають назву металу. Дошки, шкіра та ограновані самоцвіти мають назву колоди, шкури чи самоцвіту, з яких зроблені.', 'Ore and ingots carry the name of the metal. Planks, leather and cut gems carry the name of the log, the hide or the gem they are made of.'),
  ('Padded temper', 'М''який гарт', 'Padded temper'),
  ('Rimesteel', 'Паморозева сталь', 'Rimesteel'),
  ('Moonsteel', 'Місячна сталь', 'Moonsteel'),
  ('Sunbrass', 'Сонячна латунь', 'Sunbrass'),
  ('Kingsgold', 'Королівське золото', 'Kingsgold'),
  ('Vaelsteel', 'Ваельська сталь', 'Vaelsteel'),
  ('Godmarrow', 'Божа кістка', 'Godmarrow'),
  ('Gloomsilver', 'Морочне срібло', 'Gloomsilver'),
  ('Worldsteel', 'Світова сталь', 'Worldsteel'),
  ('Silverfir', 'Срібна ялиця', 'Silverfir'),
  ('Moonwillow', 'Місячна верба', 'Moonwillow'),
  ('Sunoak', 'Сонячний дуб', 'Sunoak'),
  ('Royal Cedar', 'Королівський кедр', 'Royal Cedar'),
  ('Worldthorn', 'Світовий терен', 'Worldthorn'),
  ('Bonewood', 'Костодерево', 'Bonewood'),
  ('Lanternwood', 'Ліхтарне дерево', 'Lanternwood'),
  ('Lastwood', 'Останнє дерево', 'Lastwood'),
  ('Frostmane Leather', 'Шкіра морозогрива', 'Frostmane Leather'),
  ('Nightstalker Leather', 'Шкіра нічника', 'Nightstalker Leather'),
  ('Griffin Leather', 'Шкіра грифона', 'Griffin Leather'),
  ('Mammoth Leather', 'Шкіра мамута', 'Mammoth Leather'),
  ('Elder Dragon Leather', 'Шкіра стародавнього дракона', 'Elder Dragon Leather'),
  ('Leviathan Leather', 'Шкіра левіафана', 'Leviathan Leather'),
  ('Gloamwing Leather', 'Шкіра морококрила', 'Gloamwing Leather'),
  ('Chainbeast Leather', 'Шкіра ланцюгозвіра', 'Chainbeast Leather'),
  ('Merciless temper', 'Безжальний гарт', 'Merciless temper'),
  ('Moonlit temper', 'Місячний гарт', 'Moonlit temper'),
  ('Radiant temper', 'Променистий гарт', 'Radiant temper'),
  ('Proud temper', 'Гордий гарт', 'Proud temper'),
  ('Steadfast temper', 'Незламний гарт', 'Steadfast temper'),
  ('Primal temper', 'Первісний гарт', 'Primal temper'),
  ('Shrouded temper', 'Повитий гарт', 'Shrouded temper'),
  ('Titanic temper', 'Титанічний гарт', 'Titanic temper'),
  ('Crisp temper', 'Дзвінкий гарт', 'Crisp temper'),
  ('Dreaming temper', 'Сонний гарт', 'Dreaming temper'),
  ('Bright temper', 'Яскравий гарт', 'Bright temper'),
  ('Noble temper', 'Шляхетний гарт', 'Noble temper'),
  ('Thorny temper', 'Тернистий гарт', 'Thorny temper'),
  ('Hollow temper', 'Порожнистий гарт', 'Hollow temper'),
  ('Glowing temper', 'Світний гарт', 'Glowing temper'),
  ('Final temper', 'Останній гарт', 'Final temper'),
  ('Shaggy temper', 'Кудлатий гарт', 'Shaggy temper'),
  ('Stealthy temper', 'Скрадливий гарт', 'Stealthy temper'),
  ('Soaring temper', 'Крилатий гарт', 'Soaring temper'),
  ('Massive temper', 'Могутній гарт', 'Massive temper'),
  ('Fiery temper', 'Полум''яний гарт', 'Fiery temper'),
  ('Tidal temper', 'Припливний гарт', 'Tidal temper'),
  ('Ghostly temper', 'Примарний гарт', 'Ghostly temper'),
  ('Unbroken temper', 'Нескорений гарт', 'Unbroken temper'),
  ('Each kind of gear comes in all 18 tiers, from Copper to Worldsteel. The Toolmaker in every city sells the Copper one; the General Workshop makes every tier (one tier above your best). Pack the best one: it leaves your bag and works at your camp. Only the tier counts.', 'Кожен вид спорядження має всі 18 рангів, від «Мідь» до «Світова сталь». Мідне продає Інструментар у кожному місті; Загальна майстерня робить будь-який ранг (на один вищий за ваш найкращий). Спакуйте найкраще: воно покидає сумку й працює у вашому таборі. Важить лише ранг.', 'Each kind of gear comes in all 18 tiers, from Copper to Worldsteel. The Toolmaker in every city sells the Copper one; the General Workshop makes every tier (one tier above your best). Pack the best one: it leaves your bag and works at your camp. Only the tier counts.'),
  ('The first of the three highest tiers: Godmarrow (item level 75). Gloomsilver (80) asks for skill 95 and Worldsteel (90) for skill 100. No shop sells them.', 'Перший із трьох найвищих рангів: «Божа кістка» (рівень предмета 75). «Морочне срібло» (80) вимагає навички 95, а «Світова сталь» (90) — навички 100. Жодна крамниця їх не продає.', 'The first of the three highest tiers: Godmarrow (item level 75). Gloomsilver (80) asks for skill 95 and Worldsteel (90) for skill 100. No shop sells them.'),
  ('A step that items, materials, tools, recipes and gathering places follow. There are 18, and each has the name of a metal: Copper, Iron, Silver, Blackiron, Starsilver, Emberite, Thornheart, Rimesteel, Duskiron, Moonsteel, Skyforge, Sunbrass, Heartstone, Kingsgold, Vaelsteel, Godmarrow, Gloomsilver and Worldsteel. The coin in that metal''s color beside a thing shows its tier.', 'Щабель, за яким ідуть предмети, матеріали, інструменти, рецепти й місця збирання. Їх 18, і кожен названо за металом: Мідь, Залізо, Срібло, Чорнозалізо, Зоресрібло, Жарит, Тернове серце, Паморозева сталь, Сутінкове залізо, Місячна сталь, Небесна сталь, Сонячна латунь, Серцекамінь, Королівське золото, Ваельська сталь, Божа кістка, Морочне срібло і Світова сталь. Монета кольору цього металу біля речі показує її ранг.', 'A step that items, materials, tools, recipes and gathering places follow. There are 18, and each has the name of a metal: Copper, Iron, Silver, Blackiron, Starsilver, Emberite, Thornheart, Rimesteel, Duskiron, Moonsteel, Skyforge, Sunbrass, Heartstone, Kingsgold, Vaelsteel, Godmarrow, Gloomsilver and Worldsteel. The coin in that metal''s color beside a thing shows its tier.'),
  ('<strong>Class headgear.</strong> The Armorer also sells a head piece for each new class, levels 1 to 30, that any hero may wear: the Necromancer''s <em>bone circlet</em> (robe; Intellect and Resolve), the Druid''s <em>antler crown</em> (medium armor; Intellect and Vitality), the Bard''s <em>feathered hat</em> (light armor; Dexterity and Spirit) and the Mimic''s <em>beast mask</em> (light armor; Agility and Vitality, in all 18 tiers). They are crafted too: circlets by Tailoring at the Arcane Workshop, crowns by Leatherworking at the Melee Workshop, hats and masks by Leatherworking at the Ranged Workshop.', '<strong>Класові головні убори.</strong> Бронник продає також убір для кожного нового класу, рівні 1–30, і носити його може будь-який герой: <em>кістяний обруч</em> Некроманта (мантія; Інтелект і Рішучість), <em>рогата корона</em> Друїда (середня броня; Інтелект і Витривалість), <em>капелюх із пером</em> Барда (легка броня; Вправність і Дух) і <em>звірина маска</em> Міміка (легка броня; Спритність і Витривалість, усі 18 рангів). Їх можна й виготовити: обручі Кравецтвом у Чародійській майстерні, корони Шкірництвом у майстерні ближнього бою, капелюхи й маски Шкірництвом у Стрілецькій майстерні.', '<strong>Class headgear.</strong> The Armorer also sells a head piece for each new class, levels 1 to 30, that any hero may wear: the Necromancer''s <em>bone circlet</em> (robe; Intellect and Resolve), the Druid''s <em>antler crown</em> (medium armor; Intellect and Vitality), the Bard''s <em>feathered hat</em> (light armor; Dexterity and Spirit) and the Mimic''s <em>beast mask</em> (light armor; Agility and Vitality, in all 18 tiers). They are crafted too: circlets by Tailoring at the Arcane Workshop, crowns by Leatherworking at the Melee Workshop, hats and masks by Leatherworking at the Ranged Workshop.'),
  ('<strong>Crossbow and goggles.</strong> The crossbow is the Artificer''s: two-handed, hits with Dexterity from 4 steps (so it stands in the back row of a party), ignores 20% of physical resistance, 5% slower than most, needs no quiver. You open a fight 1 step further away, and falling back looses a parting bolt at 50%. The Fletcher sells it, and it is crafted by Woodworking at the Ranged Workshop. The goggles are light headgear with Dexterity and Intellect, in all 18 tiers.', '<strong>Арбалет і окуляри.</strong> Арбалет належить Механікові: дворучний, б''є Вправністю з 4 кроків (тож у загоні стоїть у задньому ряду), ігнорує 20% фізичного опору, на 5% повільніший за більшість, сагайдака не потребує. Бій ви починаєте на крок далі, а відступаючи, пускаєте прощальний болт на 50%. Його продає Стрілороб, а виготовляють його Обробкою деревини у Стрілецькій майстерні. Окуляри це легкий головний убір із Вправністю та Інтелектом, у всіх 18 рангах.', '<strong>Crossbow and goggles.</strong> The crossbow is the Artificer''s: two-handed, hits with Dexterity from 4 steps (so it stands in the back row of a party), ignores 20% of physical resistance, 5% slower than most, needs no quiver. You open a fight 1 step further away, and falling back looses a parting bolt at 50%. The Fletcher sells it, and it is crafted by Woodworking at the Ranged Workshop. The goggles are light headgear with Dexterity and Intellect, in all 18 tiers.'),
  ('<strong>Vowblade and blindfold.</strong> The vowblade is the Oathsworn''s: two-handed, the only weapon that hits with Resolve, and with half of your Strength on top. Reach 2, 5% of its blows stun, 5% slower than most, and it braces against a foe that steps in at 40%. The Weaponsmith sells it, and it is crafted by Smithing at the Melee Workshop. The blindfold is heavy headgear with Resolve and Vitality, in all 18 tiers.', '<strong>Меч клятви й пов''язка.</strong> Меч клятви належить Клятвеникам: дворучний, єдина зброя, що б''є Рішучістю, а на додачу й половиною вашої Сили. Досяжність 2, 5% ударів приголомшують, на 5% повільніший за більшість, а ворога, що підходить, зустрічає вільним ударом на 40%. Його продає Зброяр, а виготовляють Ковальством у Майстерні ближнього бою. Пов''язка на очі: важкий головний убір із Рішучістю й Витривалістю, усі 18 рангів.', '<strong>Vowblade and blindfold.</strong> The vowblade is the Oathsworn''s: two-handed, the only weapon that hits with Resolve, and with half of your Strength on top. Reach 2, 5% of its blows stun, 5% slower than most, and it braces against a foe that steps in at 40%. The Weaponsmith sells it, and it is crafted by Smithing at the Melee Workshop. The blindfold is heavy headgear with Resolve and Vitality, in all 18 tiers.'),
  ('<strong>Twinblade and two-sided hood.</strong> The twinblade is the Twinsoul''s: two-handed, one handle with a blade at each end. It hits with Spirit, and with half of your Agility on top. Reach 2, strikes twice 5% more often, +2% dodge. The Weaponsmith sells it, and it is crafted by Smithing at the Melee Workshop. The hood is light headgear with Spirit and Agility, in all 18 tiers.', '<strong>Двоклинок і двобічний каптур.</strong> Двоклинок належить Двоєдушцям: дворучний, одне руків''я й по клинку з кожного кінця. Б''є Духом, а на додачу й половиною вашої Спритності. Досяжність 2, на 5% частіше б''є двічі, +2% ухилення. Його продає Зброяр, а виготовляють Ковальством у Майстерні ближнього бою. Каптур: легкий головний убір із Духом і Спритністю, усі 18 рангів.', '<strong>Twinblade and two-sided hood.</strong> The twinblade is the Twinsoul''s: two-handed, one handle with a blade at each end. It hits with Spirit, and with half of your Agility on top. Reach 2, strikes twice 5% more often, +2% dodge. The Weaponsmith sells it, and it is crafted by Smithing at the Melee Workshop. The hood is light headgear with Spirit and Agility, in all 18 tiers.'),
  ('<strong>Clock hand and nightcap.</strong> The clock hand is the Hourkeeper''s: two-handed, the long hand of a tower clock, sharpened at the end. It hits with Intellect. Reach 2, and 4% of its blows strike twice. The Weaponsmith sells it, and it is crafted by Smithing at the Melee Workshop. The nightcap belongs to the robes and carries Intellect and Vitality, in all 18 tiers, at the Armorer.', '<strong>Годинникова стрілка й нічний ковпак.</strong> Годинникова стрілка належить Хранителеві часу: дворучна, довга стрілка баштового годинника, нагострена з кінця. Б''є від Інтелекту. Досяжність 2, і 4% її ударів б''ють двічі. Її продає Зброяр, а виготовляють її Ковальством у Майстерні ближнього бою. Нічний ковпак належить до мантій і дає Інтелект та Витривалість, у всіх 18 рангах, у Бронника.', '<strong>Clock hand and nightcap.</strong> The clock hand is the Hourkeeper''s: two-handed, the long hand of a tower clock, sharpened at the end. It hits with Intellect. Reach 2, and 4% of its blows strike twice. The Weaponsmith sells it, and it is crafted by Smithing at the Melee Workshop. The nightcap belongs to the robes and carries Intellect and Vitality, in all 18 tiers, at the Armorer.'),
  ('<strong>Quill and paper hat.</strong> The quill is two-handed: a feather as long as a spear, sharpened at the end. It hits with Intellect, and with half of your Spirit on top. Reach 4 (so it stands in the back row of a party), +2% critical chance. The Curio shop sells it, and it is crafted by Woodworking at the Arcane Workshop. The paper hat belongs to the robes and carries Intellect and Spirit, in all 18 tiers, at the Armorer.', '<strong>Перо й паперовий капелюх.</strong> Перо дворучне: пір''їна завдовжки зі спис, загострена на кінці. Б''є від Інтелекту, а зверху додає половину вашого Духу. Досяжність 4 (тож у загоні ви стоїте в задньому ряду), +2% до шансу критичного удару. Його продає Крамниця дивовиж, а виготовляють його Деревообробкою в Чародійській майстерні. Паперовий капелюх належить до мантій і дає Інтелект та Дух, у всіх 18 рангах, у Бронника.', '<strong>Quill and paper hat.</strong> The quill is two-handed: a feather as long as a spear, sharpened at the end. It hits with Intellect, and with half of your Spirit on top. Reach 4 (so it stands in the back row of a party), +2% critical chance. The Curio shop sells it, and it is crafted by Woodworking at the Arcane Workshop. The paper hat belongs to the robes and carries Intellect and Spirit, in all 18 tiers, at the Armorer.'),
  ('<strong>Trident and sou''wester.</strong> The trident is two-handed and hits with Agility, and with half of your Intellect on top. Reach 3, +2% critical chance. The Weaponsmith forges it as a fork and does not ask, and it is crafted by Smithing at the Melee Workshop. The sou''wester belongs to the light armor and carries Agility and Intellect, in all 18 tiers, at the Armorer.', '<strong>Тризуб і зюйдвестка.</strong> Тризуб дворучний, б''є від Спритності, а зверху додає половину вашого Інтелекту. Досяжність 3, +2% до шансу критичного удару. Зброяр кує його як вила й нічого не питає, а виготовляють його Ковальством у Майстерні ближнього бою. Зюйдвестка належить до легкої броні й має Спритність та Інтелект, вона є в усіх 18 рангах у Бронника.', '<strong>Trident and sou''wester.</strong> The trident is two-handed and hits with Agility, and with half of your Intellect on top. Reach 3, +2% critical chance. The Weaponsmith forges it as a fork and does not ask, and it is crafted by Smithing at the Melee Workshop. The sou''wester belongs to the light armor and carries Agility and Intellect, in all 18 tiers, at the Armorer.'),
  ('<strong>Grave spade and shroud.</strong> The grave spade is two-handed and hits with Vitality, and with half of your Strength on top. Reach 2, +2% critical chance, one blow in twenty stuns, 5% slower than most. The Weaponsmith sells it and does not know who asked for it, and it is crafted by Smithing at the Melee Workshop. The shroud belongs to the medium armor and carries Vitality and Strength, in all 18 tiers, at the Armorer. It fits everybody.', '<strong>Заступ і саван.</strong> Заступ дворучний, б''є від Витривалості, а зверху додає половину вашої Сили. Досяжність 2, +2% до шансу критичного удару, кожен двадцятий удар приголомшує, на 5% повільніший за більшість зброї. Його продає Зброяр і не знає, хто таке замовляв, а виготовляють його Ковальством у Майстерні ближнього бою. Саван належить до середньої броні й дає Витривалість та Силу, у всіх 18 рангах, у Бронника. Він пасує всім.', '<strong>Grave spade and shroud.</strong> The grave spade is two-handed and hits with Vitality, and with half of your Strength on top. Reach 2, +2% critical chance, one blow in twenty stuns, 5% slower than most. The Weaponsmith sells it and does not know who asked for it, and it is crafted by Smithing at the Melee Workshop. The shroud belongs to the medium armor and carries Vitality and Strength, in all 18 tiers, at the Armorer. It fits everybody.'),
  ('<strong>Deck of cards and veil.</strong> The deck is the Augur''s: two-handed, playing cards with sharp edges, thrown one at a time. It hits with Spirit, and with half of your Intellect on top. Reach 4 (so it stands in the back row of a party), +3% critical chance. The Curio shop sells it, and it is crafted by Woodworking at the Arcane Workshop. The veil belongs to the robes and carries Spirit and Intellect, in all 18 tiers, at the Armorer.', '<strong>Колода карт і вуаль.</strong> Колода належить Авгурові: дворучна, гральні карти з гострими краями, які кидають по одній. Б''є від Духу, а зверху додає половину вашого Інтелекту. Досяжність 4 (тож у загоні ви стоїте в задньому ряду), +3% до шансу критичного удару. Її продає Крамниця дивовиж, а виготовляють її Деревообробкою в Чародійській майстерні. Вуаль належить до мантій і дає Дух та Інтелект, у всіх 18 рангах, у Бронника.', '<strong>Deck of cards and veil.</strong> The deck is the Augur''s: two-handed, playing cards with sharp edges, thrown one at a time. It hits with Spirit, and with half of your Intellect on top. Reach 4 (so it stands in the back row of a party), +3% critical chance. The Curio shop sells it, and it is crafted by Woodworking at the Arcane Workshop. The veil belongs to the robes and carries Spirit and Intellect, in all 18 tiers, at the Armorer.'),
  ('<strong>Banner spear and plumed helm.</strong> The banner spear is the Marshal''s: two-handed, a long spear with a flag under the point. It hits with Strength. Reach 2, +2% dodge, 5% slower than most, and it strikes a foe that steps in for half a blow. The Weaponsmith sells it, and it is crafted by Smithing at the Melee Workshop. The helm is heavy headgear with Strength and Spirit, in all 18 tiers.', '<strong>Спис зі стягом і шолом із пером.</strong> Спис зі стягом належить Маршалам: дворучний, довгий, із прапором під вістрям. Б''є Силою. Досяжність 2, +2% ухилення, на 5% повільніший за інші, а ворога, що підступає, зустрічає на половину удару. Його продає Зброяр, а виготовляють Ковальством у Майстерні ближнього бою. Шолом належить до важких головних уборів, дає Силу й Дух і має всі 18 рангів.', '<strong>Banner spear and plumed helm.</strong> The banner spear is the Marshal''s: two-handed, a long spear with a flag under the point. It hits with Strength. Reach 2, +2% dodge, 5% slower than most, and it strikes a foe that steps in for half a blow. The Weaponsmith sells it, and it is crafted by Smithing at the Melee Workshop. The helm is heavy headgear with Strength and Spirit, in all 18 tiers.'),
  ('They are <strong>requirements</strong>: weapons, armor and tools of the Iron tier need 5, Silver 10, then 10 more for each tier up to 50 for Thornheart, 5 more for each up to 80 for Heartstone, and then 84, 88, 90, 95 and 100 for the last five. Workshop patterns need the same (materials a bit less). Accessories, shields and arrows need none. Gear you wore when this came in set your starting proficiency.', 'Це <strong>вимоги</strong>: зброя, броня та інструменти рангу «Залізо» потребують 5, «Срібло» — 10, далі ще по 10 за кожен ранг до 50 для рангу «Тернове серце», ще по 5 за кожен до 80 для рангу «Серцекамінь», а останні п''ять рангів — 84, 88, 90, 95 і 100. Креслення Майстерні вимагають того самого (матеріали — трохи менше). Аксесуари, щити й стріли не вимагають нічого. Спорядження, вдягнене на вас, коли це запровадили, визначило вашу початкову навичку.', 'They are <strong>requirements</strong>: weapons, armor and tools of the Iron tier need 5, Silver 10, then 10 more for each tier up to 50 for Thornheart, 5 more for each up to 80 for Heartstone, and then 84, 88, 90, 95 and 100 for the last five. Workshop patterns need the same (materials a bit less). Accessories, shields and arrows need none. Gear you wore when this came in set your starting proficiency.'),
  ('<strong>Tier</strong>: every item and material wears the badge of a metal, a coin in its color. An item''s tier comes from its level: a new tier starts every five levels, from Copper at level 1 to Vaelsteel at 70, and the three highest have item level 75, 80 and 90. A hero of level 70 wears those too, with skill 90, 95 and 100. Tools carry their own tier. Gear of a tier is made from materials of the same tier and dismantles back into them, so the tier tells you at a glance which ore, planks or leather a piece belongs with. You see it in the bag and on worn gear, in shops, at the auction house, on the Junk Dealer''s cart, in workshops, in the Resource Bag (only the coin), on ground drops, in a monster''s drop list and in the Item database.', '<strong>Ранг</strong>: кожен предмет і матеріал має значок металу, монету його кольору. Ранг предмета залежить від його рівня: новий ранг починається кожні п''ять рівнів, від рангу «Мідь» на рівні 1 до рангу «Ваельська сталь» на рівні 70, а три найвищі мають рівень предмета 75, 80 і 90. Герой рівня 70 носить і їх, із навичкою 90, 95 і 100. Інструменти мають власний ранг. Спорядження певного рангу виготовляють із матеріалів того самого рангу, і розбирається воно назад на них, тож ранг одразу підказує, до якої руди, дощок чи шкіри належить річ. Його видно в сумці й на вдягненому спорядженні, у крамницях, на аукціоні, на возі Лахмітника, у майстернях, у Сумці ресурсів (лише монета), на здобичі на землі, у списку здобичі монстра та в Базі предметів.', '<strong>Tier</strong>: every item and material wears the badge of a metal, a coin in its color. An item''s tier comes from its level: a new tier starts every five levels, from Copper at level 1 to Vaelsteel at 70, and the three highest have item level 75, 80 and 90. A hero of level 70 wears those too, with skill 90, 95 and 100. Tools carry their own tier. Gear of a tier is made from materials of the same tier and dismantles back into them, so the tier tells you at a glance which ore, planks or leather a piece belongs with. You see it in the bag and on worn gear, in shops, at the auction house, on the Junk Dealer''s cart, in workshops, in the Resource Bag (only the coin), on ground drops, in a monster''s drop list and in the Item database.'),
  ('<strong>"Per tier"</strong> in the rules of this guide: each of the first seven tiers counts as one step. From Rimesteel on a tier counts as half a step, so Heartstone is step 10 and Vaelsteel step 11; only Worldsteel, the last, is a whole step above the one before it. The table of tiers under Tables & numbers has the step of each.', '<strong>«За ранг»</strong> у правилах цього довідника: кожен із перших семи рангів рахується за один крок. Від рангу «Паморозева сталь» ранг рахується за пів кроку, тож «Серцекамінь» — це крок 10, а «Ваельська сталь» — крок 11; лише «Світова сталь», останній ранг, на цілий крок вища за попередній. Крок кожного рангу є в таблиці рангів у розділі «Таблиці та числа».', '<strong>"Per tier"</strong> in the rules of this guide: each of the first seven tiers counts as one step. From Rimesteel on a tier counts as half a step, so Heartstone is step 10 and Vaelsteel step 11; only Worldsteel, the last, is a whole step above the one before it. The table of tiers under Tables & numbers has the step of each.'),
  ('<strong>Gathering</strong> follows the same measure. An hour of it at places of your level, sold to the Junk Dealer, brings about as much as an hour of fights (a mine a little more, because of its gems). Raw materials sell for 4 gold (Copper) to 54 (Vaelsteel); those of the three highest tiers for 70, 85 and 110.', '<strong>Збиральництво</strong> йде за тією самою міркою. Година роботи в місцях вашого рівня, якщо продати зібране Лахмітнику, приносить приблизно стільки ж, скільки година боїв (шахта трохи більше, бо в ній є самоцвіти). Сировина коштує від 4 золота (Мідь) до 54 (Ваельська сталь); сировина трьох найвищих рангів — 70, 85 і 110.', '<strong>Gathering</strong> follows the same measure. An hour of it at places of your level, sold to the Junk Dealer, brings about as much as an hour of fights (a mine a little more, because of its gems). Raw materials sell for 4 gold (Copper) to 54 (Vaelsteel); those of the three highest tiers for 70, 85 and 110.'),
  ('<strong>Better metal, more metal:</strong> a heavy chest plate takes 2 ingots of Copper, 5 of Starsilver, 15 of Heartstone and 21 of Worldsteel.', '<strong>Кращий метал, більше металу:</strong> важкий нагрудник бере 2 зливки рангу «Мідь», 5 рангу «Зоресрібло», 15 рангу «Серцекамінь» і 21 рангу «Світова сталь».', '<strong>Better metal, more metal:</strong> a heavy chest plate takes 2 ingots of Copper, 5 of Starsilver, 15 of Heartstone and 21 of Worldsteel.'),
  ('<strong>Camp gear.</strong> Pack one piece of each kind into your <strong>Camp kit</strong> (⛺ Pack in the bag, or the Camp tab of the Cooking & camp window, which also shows for each kind what you have, what the next tier does and where to get it): it leaves your bag and works at your own camp, for every guest at your fire too. Only the tier counts. A <strong>Bedroll</strong> heals ×1.5 at your camp (×2 at the Heartstone tier); a <strong>Tent</strong> keeps the weather from adding gloom and takes 3% off the night per tier; a <strong>Roasting Spit</strong> (roast, fry), <strong>Camp Cauldron</strong> (boil, stew, brew) or <strong>Clay Oven</strong> (bake) makes those pots roll quality like in a Kitchen (55% of its bonus at the Copper tier, all of it from Heartstone on); <strong>Ward Stakes</strong> make the dark find you 7.5% less often per tier. The <strong>Hearth-Stone</strong> stops the gloom at your fire altogether. The Toolmaker sells the Copper one of each; the General Workshop makes all 18 (bedrolls by Tailoring, tents by Leatherworking, spits, cauldrons and ovens by Smithing, ward stakes by Woodworking). Hearth-Stones are found only in the last chest of a dungeon (10%, the first time you reach the bottom).', '<strong>Табірне спорядження.</strong> Покладіть по одній речі кожного виду у свій <strong>Табірний набір</strong> (⛺ Спакувати в сумці або на вкладці «Табір» у вікні «Кухня й табір», де для кожного виду видно, що у вас є, що дає наступний ранг і де його взяти): річ виходить із сумки й працює у вашому власному таборі, і для кожного гостя біля вашого вогню теж. Важить лише ранг. <strong>Спальник</strong> лікує в таборі ×1,5 (×2 на ранзі «Серцекамінь»); <strong>Намет</strong> не дає погоді додавати морок і знімає 3% нічного мороку за ранг; <strong>Рожен</strong> (смажити на вогні, на пательні), <strong>Табірний казан</strong> (варити, тушкувати, заварювати) чи <strong>Глиняна піч</strong> (пекти) дають цим казанам якість, як на Кухні (55% її переваги на ранзі «Мідь», уся від рангу «Серцекамінь»); <strong>Обережні кілки</strong> роблять так, що темрява знаходить вас на 7,5% рідше за ранг. <strong>Камінь вогнища</strong> зовсім зупиняє морок біля вашого вогню. Інструментар продає мідне спорядження кожного виду; Загальна майстерня робить усі 18 рангів (спальники — Кравецтво, намети — Шкірництво, рожни, казани й печі — Ковальство, обережні кілки — Деревообробка). Камені вогнища трапляються лише в останній скрині підземелля (10%, коли ви вперше дістаєтеся дна).', '<strong>Camp gear.</strong> Pack one piece of each kind into your <strong>Camp kit</strong> (⛺ Pack in the bag, or the Camp tab of the Cooking & camp window, which also shows for each kind what you have, what the next tier does and where to get it): it leaves your bag and works at your own camp, for every guest at your fire too. Only the tier counts. A <strong>Bedroll</strong> heals ×1.5 at your camp (×2 at the Heartstone tier); a <strong>Tent</strong> keeps the weather from adding gloom and takes 3% off the night per tier; a <strong>Roasting Spit</strong> (roast, fry), <strong>Camp Cauldron</strong> (boil, stew, brew) or <strong>Clay Oven</strong> (bake) makes those pots roll quality like in a Kitchen (55% of its bonus at the Copper tier, all of it from Heartstone on); <strong>Ward Stakes</strong> make the dark find you 7.5% less often per tier. The <strong>Hearth-Stone</strong> stops the gloom at your fire altogether. The Toolmaker sells the Copper one of each; the General Workshop makes all 18 (bedrolls by Tailoring, tents by Leatherworking, spits, cauldrons and ovens by Smithing, ward stakes by Woodworking). Hearth-Stones are found only in the last chest of a dungeon (10%, the first time you reach the bottom).'),
  ('<strong>Cooking at camp.</strong> Every pot you cook at a burning camp (yours, or one you sit at) rolls quality a little better: a quarter of a Kitchen''s bonus, for every method but Raw. A spit, cauldron or clay oven in the kit raises its own methods to 55% at the Copper tier and the full Kitchen bonus from Heartstone on.', '<strong>Готування в таборі.</strong> Кожен казан, зварений біля палаючого табору (свого або того, біля якого ви сидите), має трохи кращу якість: чверть переваги Кухні, для всіх способів, крім Сирого. Рожен, казан чи глиняна піч у наборі піднімають свої способи до 55% на ранзі «Мідь» й до повної переваги Кухні від рангу «Серцекамінь».', '<strong>Cooking at camp.</strong> Every pot you cook at a burning camp (yours, or one you sit at) rolls quality a little better: a quarter of a Kitchen''s bonus, for every method but Raw. A spit, cauldron or clay oven in the kit raises its own methods to 55% at the Copper tier and the full Kitchen bonus from Heartstone on.'),
  ('<strong>Tier:</strong> a place gives materials of its land''s tier: Copper in lands of level 1-4, Iron (5-9), Silver (10-14), Blackiron (15-19), Starsilver (20-24), Emberite (25-29), Thornheart (30-34), and so on, a new tier every five levels up to Vaelsteel (70). The three highest tiers do not lie in any land we know: a floor guardian of level 65 or more in a dungeon lies on one kind of raw material, Godmarrow''s tier on floors 1 to 3, Gloomsilver''s on 4 to 6, Worldsteel''s on floor 7. You find them when you beat it.', '<strong>Ранг:</strong> місце дає матеріали рангу своєї землі: Мідь у землях рівня 1-4, Залізо (5-9), Срібло (10-14), Чорнозалізо (15-19), Зоресрібло (20-24), Жарит (25-29), Тернове серце (30-34) і так далі, новий ранг кожні п''ять рівнів до рангу «Ваельська сталь» (70). Три найвищі ранги не лежать у жодній відомій нам землі: вартовий поверху підземелля рівня 65 чи вище лежить на сировині одного виду, на поверхах 1-3 це ранг «Божа кістка», на 4-6 «Морочне срібло», на 7 «Світова сталь». Ви знаходите її, коли здолаєте вартового.', '<strong>Tier:</strong> a place gives materials of its land''s tier: Copper in lands of level 1-4, Iron (5-9), Silver (10-14), Blackiron (15-19), Starsilver (20-24), Emberite (25-29), Thornheart (30-34), and so on, a new tier every five levels up to Vaelsteel (70). The three highest tiers do not lie in any land we know: a floor guardian of level 65 or more in a dungeon lies on one kind of raw material, Godmarrow''s tier on floors 1 to 3, Gloomsilver''s on 4 to 6, Worldsteel''s on floor 7. You find them when you beat it.'),
  ('<strong>Tools:</strong> a pickaxe for mines, a woodaxe for timber, a sickle for herbs, in all 18 tiers. A tool only works while worn in its own slot (Hero tab, Tools row); worn tools take no bag room, and you cannot swap them while you are gathering. Tools from Iron up need the matching skill (5, 10, 20 and so on up to 100) and Strength (pickaxe 6 per tier above the first, woodaxe 5) or Agility (sickle 5). The Toolmaker sells Copper and Iron; the rest are made at the General Workshop.', '<strong>Інструменти:</strong> кайло для копалень, сокира лісоруба для лісу, серп для трав, усі 18 рангів. Інструмент працює, лише коли вдягнений у власний слот (вкладка «Герой», рядок «Інструменти»); вдягнені інструменти не займають місця в сумці, і їх не можна міняти під час збирання. Інструменти від рангу «Залізо» потребують відповідної навички (5, 10, 20 і так далі до 100) та Сили (кайло — 6 за кожен ранг понад перший, сокира лісоруба — 5) або Спритності (серп — 5). Інструментар продає мідні й залізні; решту виготовляють у Загальній майстерні.', '<strong>Tools:</strong> a pickaxe for mines, a woodaxe for timber, a sickle for herbs, in all 18 tiers. A tool only works while worn in its own slot (Hero tab, Tools row); worn tools take no bag room, and you cannot swap them while you are gathering. Tools from Iron up need the matching skill (5, 10, 20 and so on up to 100) and Strength (pickaxe 6 per tier above the first, woodaxe 5) or Agility (sickle 5). The Toolmaker sells Copper and Iron; the rest are made at the General Workshop.'),
  ('<strong>Haul on a find:</strong> 1 unit, plus up to 1 more for each tier your tool is above the place, plus 1 once your skill is 25 levels above the tier''s need (25 for Copper, 45 for Blackiron, 75 for Thornheart, 100 for Sunbrass; the tiers above ask for more than anybody can learn), plus a 12% chance per tool tier of one more. In a mine each find also has a 15% chance (+1% per pickaxe tier) of a gem of the same tier.', '<strong>Здобуток за знахідку:</strong> 1 одиниця, плюс до 1 ще за кожен ранг, на який інструмент вищий за місце, плюс 1, коли ваша навичка на 25 рівнів перевищує вимогу рангу (25 для рангу «Мідь», 45 для «Чорнозалізо», 75 для «Тернове серце», 100 для «Сонячна латунь»; вищі ранги вимагають більше, ніж хтось може вивчити), плюс 12% шансу за кожен ранг інструмента на ще одну. У копальні кожна знахідка також має 15% шансу (+1% за ранг кайла) дати самоцвіт того самого рангу.', '<strong>Haul on a find:</strong> 1 unit, plus up to 1 more for each tier your tool is above the place, plus 1 once your skill is 25 levels above the tier''s need (25 for Copper, 45 for Blackiron, 75 for Thornheart, 100 for Sunbrass; the tiers above ask for more than anybody can learn), plus a 12% chance per tool tier of one more. In a mine each find also has a 15% chance (+1% per pickaxe tier) of a gem of the same tier.'),
  ('<strong>Skill:</strong> Mining, Woodcutting and Herbalism grow as you gather: 4 XP per tier on a find, 1 XP on a miss. A place only teaches in full up to a point: Copper until skill 15, Iron until 20, Silver until 30, Emberite until 60, Thornheart until 70, Duskiron until 80, Skyforge until 90; past that every try there gives 1 XP, so move on to richer ground to keep learning. Places from Kingsgold on always teach in full. Level L needs 5 × L × L XP in all (level 10: 500, level 25: 3,125, level 50: 12,500, level 100: 50,000). Every herb you gather also teaches a little Alchemy. Hides are not gathered: beasts leave them, more often with Skinning and a skinning knife.', '<strong>Навичка:</strong> Гірництво, Лісорубство й Травництво зростають, коли ви збираєте: 4 досвіду за ранг при знахідці, 1 досвіду при промаху. Місце повноцінно навчає лише до певної межі: мідне — до навички 15, «Залізо» — до 20, «Срібло» — до 30, «Жарит» — до 60, «Тернове серце» — до 70, «Сутінкове залізо» — до 80, «Небесна сталь» — до 90; після цього кожна спроба там дає 1 досвіду, тож перебирайтеся на багатші угіддя, щоб і далі вчитися. Місця від рангу «Королівське золото» завжди навчають повноцінно. Рівень L потребує загалом 5 × L × L досвіду (рівень 10: 500, рівень 25: 3,125, рівень 50: 12,500, рівень 100: 50,000). Кожна зібрана трава також трохи навчає Алхімії. Шкури не збирають: їх лишають звірі, частіше — якщо маєте Свіжування й ніж для свіжування.', '<strong>Skill:</strong> Mining, Woodcutting and Herbalism grow as you gather: 4 XP per tier on a find, 1 XP on a miss. A place only teaches in full up to a point: Copper until skill 15, Iron until 20, Silver until 30, Emberite until 60, Thornheart until 70, Duskiron until 80, Skyforge until 90; past that every try there gives 1 XP, so move on to richer ground to keep learning. Places from Kingsgold on always teach in full. Level L needs 5 × L × L XP in all (level 10: 500, level 25: 3,125, level 50: 12,500, level 100: 50,000). Every herb you gather also teaches a little Alchemy. Hides are not gathered: beasts leave them, more often with Skinning and a skinning knife.'),
  ('<strong>What decides the dish:</strong> the virtues of what goes in (bent by the method: a stew is heartier, a roast fierier, a brew brighter) give the main bonus and a half-size second one. The tastes decide the harmony: salty with savory, sweet with sour or spice go together; fish with sweet, or too much bitter, do not. Strength = average tier (1 for Copper, 10 for Heartstone) × (0.6 + 0.4 × harmony) × focus × a little more for a fuller pot. (Tiers count in steps here, see "Per tier" under Gear.) A pot whose virtues are all over the place makes a bland dish with a small regeneration bonus.', '<strong>Що визначає страву:</strong> чесноти того, що потрапило в казан (змінені способом: тушкованина ситніша, печеня полум''яніша, напій ясніший), дають головний бонус і другий, удвічі менший. Смаки визначають гармонію: солоне з м''ясним, солодке з кислим чи прянощами поєднуються; риба із солодким або надто багато гіркого — ні. Сила = середній ранг (1 для «Мідь», 10 для «Серцекамінь») × (0,6 + 0,4 × гармонія) × зосередженість × трохи більше за повніший казан. (Ранги тут рахують кроками, див. «За ранг» у розділі «Спорядження».) Казан, чиї чесноти розкидані хто куди, дає прісну страву з невеликим бонусом відновлення.', '<strong>What decides the dish:</strong> the virtues of what goes in (bent by the method: a stew is heartier, a roast fierier, a brew brighter) give the main bonus and a half-size second one. The tastes decide the harmony: salty with savory, sweet with sour or spice go together; fish with sweet, or too much bitter, do not. Strength = average tier (1 for Copper, 10 for Heartstone) × (0.6 + 0.4 × harmony) × focus × a little more for a fuller pot. (Tiers count in steps here, see "Per tier" under Gear.) A pot whose virtues are all over the place makes a bland dish with a small regeneration bonus.'),
  ('<strong>What to expect in an hour</strong> (the panel shows your real number): a Copper place with a Copper tool and skill 10, about 120 units; Silver with a Silver tool and skill 20, about 150; Starsilver with skill 40, about 210; Thornheart with skill 75, about 500; Vaelsteel with skill 95, about 350. The full table is under Tables & numbers.', '<strong>Чого чекати за годину</strong> (панель показує ваше реальне число): мідне місце з мідним інструментом і вмінням 10 — близько 120 одиниць; срібне зі срібним інструментом і вмінням 20 — близько 150; зоресрібне з умінням 40 — близько 210; «Тернове серце» з умінням 75 — близько 500; «Ваельська сталь» з умінням 95 — близько 350. Повна таблиця — у розділі «Таблиці та числа».', '<strong>What to expect in an hour</strong> (the panel shows your real number): a Copper place with a Copper tool and skill 10, about 120 units; Silver with a Silver tool and skill 20, about 150; Starsilver with skill 40, about 210; Thornheart with skill 75, about 500; Vaelsteel with skill 95, about 350. The full table is under Tables & numbers.'),
  ('<strong>Skill</strong>: Smithing for metal, Woodworking for wood, Leatherworking for leather, at the level the material''s own tier asks for: 0 for Copper, 50 for Thornheart, 80 for Heartstone, 100 for Worldsteel. It teaches a little of that trade.', '<strong>Навичка</strong>: Ковальство для металу, Деревообробка для деревини, Шкірництво для шкіри, того рівня, якого вимагає ранг самого матеріалу: 0 для рангу «Мідь», 50 для «Тернове серце», 80 для «Серцекамінь», 100 для «Світова сталь». Гартування трохи вчить цього ремесла.', '<strong>Skill</strong>: Smithing for metal, Woodworking for wood, Leatherworking for leather, at the level the material''s own tier asks for: 0 for Copper, 50 for Thornheart, 80 for Heartstone, 100 for Worldsteel. It teaches a little of that trade.'),
  ('<strong>Magical Essence</strong> (18 tiers, from Faint Mote to Endless Essence): every magical creature, one that deals ✦ arcane, 🔥 fire, ❄ frost, ⚡ lightning or ☾ shadow damage, always leaves essence of its tier: 1 from a normal one, 2 from an aggressive one, 5 from a boss, and twice that from Emberite on. Other creatures leave 1 now and then. Essence goes into your Resource Bag and raises <strong>Enchanting</strong>.', '<strong>Магічна есенція</strong> (18 рангів, від Тьмяної порошинки до Нескінченної есенції): кожна магічна істота, тобто та, що завдає шкоди ✦ таємною магією, 🔥 вогнем, ❄ холодом, ⚡ блискавкою чи ☾ темрявою, завжди лишає есенцію свого рангу: 1 — звичайна, 2 — агресивна, 5 — бос, а від рангу «Жарит» удвічі більше. Інші істоти зрідка лишають 1. Есенція йде в Сумку ресурсів і підвищує <strong>Зачарування</strong>.', '<strong>Magical Essence</strong> (18 tiers, from Faint Mote to Endless Essence): every magical creature, one that deals ✦ arcane, 🔥 fire, ❄ frost, ⚡ lightning or ☾ shadow damage, always leaves essence of its tier: 1 from a normal one, 2 from an aggressive one, 5 from a boss, and twice that from Emberite on. Other creatures leave 1 now and then. Essence goes into your Resource Bag and raises <strong>Enchanting</strong>.'),
  ('Everything gathered, dropped and crafted follows the same 18 tiers, named after 18 metals. Proficiency is what tools, weapons, armor and recipes of that tier ask for. "Step" is what the tier counts as wherever a rule says "per tier".', 'Усе, що збирають, вибивають і виготовляють, іде за тими самими 18 рангами, названими за 18 металами. Навичка — це те, чого вимагають інструменти, зброя, броня й рецепти цього рангу. «Крок» — це те, за скільки рахується ранг усюди, де правило каже «за ранг».', 'Everything gathered, dropped and crafted follows the same 18 tiers, named after 18 metals. Proficiency is what tools, weapons, armor and recipes of that tier ask for. "Step" is what the tier counts as wherever a rule says "per tier".'),
  ('"Skill at need" means the skill a tool of that tier asks for (0, 5, 10, 20 and so on up to 88 for Vaelsteel). Mines add gems on top: 15% of finds, +1% per pickaxe tier.', '«Навичка на рівні вимоги» — це навичка, якої вимагає інструмент цього рангу (0, 5, 10, 20 і так далі до 88 для рангу «Ваельська сталь»). Копальні додатково дають самоцвіти: 15% знахідок, +1% за кожен ранг кайла.', '"Skill at need" means the skill a tool of that tier asks for (0, 5, 10, 20 and so on up to 88 for Vaelsteel). Mines add gems on top: 15% of finds, +1% per pickaxe tier.'),
  ('Better weapons, armor, tools and Workshop patterns need them (Iron: 5, Silver: 10, then 10 more for each tier up to Thornheart and about 5 for each after it, up to 100). Open the list and tap one to see what each level gives.', 'Вони потрібні для кращої зброї, броні, інструментів і креслень Майстерні (Залізо: 5, Срібло: 10, далі ще по 10 за кожен ранг до «Тернове серце» і приблизно по 5 за кожен наступний, до 100). Відкрийте список і торкніться одного, щоб побачити, що дає кожен рівень.', 'Better weapons, armor, tools and Workshop patterns need them (Iron: 5, Silver: 10, then 10 more for each tier up to Thornheart and about 5 for each after it, up to 100). Open the list and tap one to see what each level gives.'),
  ('<strong>Across the Open Sea</strong> (v0.21.4): three continents for levels 41 to 70 lie beyond the coast. <strong>Varrowmere</strong> (41-50) to the east, the <strong>Kharzul Wastes</strong> (50-60) to the north and the <strong>Briar Cradle</strong> (60-70) to the west. Each has one free port town with every city service: Varrow Landing, Dustwater and Last Wharf. Ships sail from every kingdom''s capital to Varrow Landing, from there to Dustwater, and from there to Last Wharf, for a fare (400, 1,200 and 3,000 gold, paid when the ship sails, both ways). On each continent, danger rises with the distance from its port. Outside the ports no kingdom keeps the peace: anyone may attack anyone, as around Ashcross. Every land there has a mine and a wood or herb patch of its level''s tier, from Duskiron at level 40 to Vaelsteel at 70.', '<strong>За Відкритим морем</strong> (v0.21.4): за узбережжям лежать три континенти для рівнів 41–70. <strong>Варровмір</strong> (41–50) на сході, <strong>Пустки Харзулу</strong> (50–60) на півночі та <strong>Колиска Терну</strong> (60–70) на заході. Кожен має одне вільне портове місто з усіма міськими послугами: Варровська Пристань, Пилова Вода й Остання Пристань. Кораблі пливуть зі столиці кожного королівства до Варровської Пристані, звідти до Пилової Води, а звідти до Останньої Пристані за плату (400, 1 200 і 3 000 золота, сплачується при відплитті, в обидва боки). На кожному континенті небезпека зростає з відстанню від порту. Поза портами жодне королівство не тримає миру: будь-хто може напасти на будь-кого, як довкола Ешкроса. Кожна земля там має шахту й ліс або трав''яну ділянку рангу свого рівня, від рангу «Сутінкове залізо» на рівні 40 до рангу «Ваельська сталь» на рівні 70.', '<strong>Across the Open Sea</strong> (v0.21.4): three continents for levels 41 to 70 lie beyond the coast. <strong>Varrowmere</strong> (41-50) to the east, the <strong>Kharzul Wastes</strong> (50-60) to the north and the <strong>Briar Cradle</strong> (60-70) to the west. Each has one free port town with every city service: Varrow Landing, Dustwater and Last Wharf. Ships sail from every kingdom''s capital to Varrow Landing, from there to Dustwater, and from there to Last Wharf, for a fare (400, 1,200 and 3,000 gold, paid when the ship sails, both ways). On each continent, danger rises with the distance from its port. Outside the ports no kingdom keeps the peace: anyone may attack anyone, as around Ashcross. Every land there has a mine and a wood or herb patch of its level''s tier, from Duskiron at level 40 to Vaelsteel at 70.'),
  ('Eighteen Tiers', 'Вісімнадцять рангів', 'Eighteen Tiers'),
  ('Gear and materials have eighteen tiers now instead of ten. Up to level 70 a new tier opens every five levels, so the next better sword is never ten levels away.', 'Спорядження й матеріали тепер мають вісімнадцять рангів замість десяти. До рівня 70 новий ранг відкривається кожні п''ять рівнів, тож до кращого меча вже ніколи не буває десяти рівнів.', 'Gear and materials have eighteen tiers now instead of ten. Up to level 70 a new tier opens every five levels, so the next better sword is never ten levels away.'),
  ('Five new tiers lie between the old ones and at the end of them: Rimesteel (level 35), Moonsteel (45), Sunbrass (55), Kingsgold (65) and Vaelsteel (70). Each one has its own ore, wood, hide, herb, gem and essence.', 'П''ять нових рангів лежать між старими й одразу після них: «Паморозева сталь» (рівень 35), «Місячна сталь» (45), «Сонячна латунь» (55), «Королівське золото» (65) і «Ваельська сталь» (70). У кожного своя руда, деревина, шкура, трава, самоцвіт та есенція.', 'Five new tiers lie between the old ones and at the end of them: Rimesteel (level 35), Moonsteel (45), Sunbrass (55), Kingsgold (65) and Vaelsteel (70). Each one has its own ore, wood, hide, herb, gem and essence.'),
  ('Lands give what fits their own level. A mine in a land of level 45 gave Duskiron, now it gives Moonsteel. Duskiron itself comes from lands of level 40 to 44.', 'Землі дають те, що відповідає їхньому рівню. Шахта в землі рівня 45 давала руду рангу «Сутінкове залізо», а тепер дає руду рангу «Місячна сталь». Саме сутінкове залізо шукайте в землях рівня 40-44.', 'Lands give what fits their own level. A mine in a land of level 45 gave Duskiron, now it gives Moonsteel. Duskiron itself comes from lands of level 40 to 44.'),
  ('Three more tiers are for masters: Godmarrow (item level 75), Gloomsilver (80) and Worldsteel (90). A hero of level 70 can wear them with a skill of 90, 95 and 100 in that kind of weapon or armor. A craftsman needs the same skill in the trade to make them.', 'Ще три ранги призначені для майстрів: «Божа кістка» (рівень предмета 75), «Морочне срібло» (80) і «Світова сталь» (90). Герой рівня 70 може носити такі речі з навичкою 90, 95 і 100 у цьому виді зброї чи броні. Щоб їх виготовити, ремісникові потрібна така сама навичка в ремеслі.', 'Three more tiers are for masters: Godmarrow (item level 75), Gloomsilver (80) and Worldsteel (90). A hero of level 70 can wear them with a skill of 90, 95 and 100 in that kind of weapon or armor. A craftsman needs the same skill in the trade to make them.'),
  ('No shop, no trade post and no Junk Dealer sells anything of the three highest tiers. Their raw materials lie under dungeon guardians of level 65 and more: Godmarrow on the first three floors, Gloomsilver from the fourth floor on, Worldsteel under the seventh.', 'Жодна крамниця, жоден торговий пост і жоден Лахмітник не продають нічого з трьох найвищих рангів. Їхня сировина лежить під вартовими підземель рівня 65 і вище: «Божа кістка» на перших трьох поверхах, «Морочне срібло» з четвертого поверху, «Світова сталь» під сьомим.', 'No shop, no trade post and no Junk Dealer sells anything of the three highest tiers. Their raw materials lie under dungeon guardians of level 65 and more: Godmarrow on the first three floors, Gloomsilver from the fourth floor on, Worldsteel under the seventh.'),
  ('80 new materials and 776 new pieces of gear, tools, arrows and camp gear, each with a pattern in the workshops. Shops sell the ones up to level 70 too.', '80 нових матеріалів і 776 нових речей: спорядження, інструменти, стріли й табірне спорядження, і для кожної є креслення в майстернях. Речі до рівня 70 продають і в крамницях.', '80 new materials and 776 new pieces of gear, tools, arrows and camp gear, each with a pattern in the workshops. Shops sell the ones up to level 70 too.'),
  ('24 new tempers. Rimesteel, Moonwillow, Griffin Leather and the others each have a nature of their own, and like every temper they work with a body of any tier.', '24 нові гарти. Паморозева сталь, місячна верба, шкіра грифона та решта мають кожен свою вдачу і, як і будь-який гарт, пасують до основи будь-якого рангу.', '24 new tempers. Rimesteel, Moonwillow, Griffin Leather and the others each have a nature of their own, and like every temper they work with a body of any tier.'),
  ('What you have stays as it was. The old ten tiers keep their names, their strength, their price and the skill they ask for. The skill for the new ones lies in between: 55, 65, 75, 84 and 88.', 'Те, що у вас є, лишилося таким, як було. Старі десять рангів зберегли свої назви, силу, ціну й потрібну навичку. Навичка для нових лежить між ними: 55, 65, 75, 84 і 88.', 'What you have stays as it was. The old ten tiers keep their names, their strength, their price and the skill they ask for. The skill for the new ones lies in between: 55, 65, 75, 84 and 88.'),
  ('A piece above item level 70 says so: its level is shown, and next to it that it is worn from level 70.', 'Річ із рівнем предмета понад 70 каже про це сама: видно її рівень, а поруч написано, що носять її з рівня 70.', 'A piece above item level 70 says so: its level is shown, and next to it that it is worn from level 70.'),
  ('The guide has new tables with all eighteen tiers: level, skill, names of every material and what an hour of work brings.', 'У посібнику нові таблиці з усіма вісімнадцятьма рангами: рівень, навичка, назви всіх матеріалів і те, що дає година роботи.', 'The guide has new tables with all eighteen tiers: level, skill, names of every material and what an hour of work brings.'),
  ('Fixed: the box for how many pieces to make could show a bigger number than the workshop would really make.', 'Виправлено: у полі «скільки виготовити» могло стояти більше число, ніж майстерня справді зробить.', 'Fixed: the box for how many pieces to make could show a bigger number than the workshop would really make.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.36.8 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
