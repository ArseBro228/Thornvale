-- v0.43.0: only what the game calls can be run.
--
-- A player's account keeps the right to run a function when something asks for it in the player's name: the page (also a page that has been
-- open since an earlier release, the Test lab, the admin screens and /watch), play() and what it allows (play_rules), a function that runs with
-- its caller's rights, a row rule, or Realtime. The other functions are steps of the server's own work: the server runs them as before, and
-- nothing changes for them. tests/db/open_calls.test.mjs holds it so, for new functions too (they start closed since 0307).
--
-- What was taken back is written down in closed_calls. The way back, in one statement:
--   do $$ declare r record; begin for r in select fn, who from public.closed_calls loop
--     if to_regprocedure(r.fn) is not null then execute format('grant execute on function %s to %I', r.fn, r.who); end if; end loop; end $$;
-- Safe to run again.

create table if not exists public.closed_calls (
  fn text not null,
  who name not null,
  primary key (fn, who)
);
alter table public.closed_calls enable row level security;     -- no rule: for the administration of the database only
revoke all on public.closed_calls from public, anon, authenticated;

do $$
declare f text; o regprocedure; r name; n int := 0;
  list text[] := array[
    'public.act_free(text)', 'public.attr_cap(integer)', 'public.attr_eff(numeric,integer)', 'public.auction_cut(integer)', 'public.auction_duration()',
    'public.auction_fee(integer)', 'public.auction_level()', 'public.auction_max_listings()', 'public.auction_max_material_listings()', 'public.auto_ff_max_block()',
    'public.auto_ff_min_backlog()', 'public.auto_ff_min_sample()', 'public.auto_unlock_kills()', 'public.auto_unlock_kills(text)', 'public.back_level(integer)',
    'public.back_top(jsonb)', 'public.bandit_base()', 'public.banner_new(jsonb,text,integer)', 'public.banner_n(jsonb,integer)', 'public.beach_add(jsonb,integer,integer)',
    'public.beach_best(jsonb,numeric,numeric,boolean)', 'public.beach_took(jsonb,text)', 'public.belt_per_fight()', 'public.binom(integer,numeric)',
    'public.border_fee(integer)', 'public.boss_cooldown()', 'public.bottle_cds(jsonb)', 'public.bounty_cooldown()', 'public.branch_points_total(integer)',
    'public.breath_add(jsonb,numeric)', 'public.camp_parts(integer,boolean,numeric)', 'public.camp_parts(integer,boolean,numeric,jsonb)', 'public.camp_station(text)',
    'public.charter_mats_label(text,integer)', 'public.charter_rank_cost(integer)', 'public.charter_res_prof(text)', 'public.charter_unlock_gold(integer)',
    'public.charter_unlock_rep(integer)', 'public.city_build_max()', 'public.class_a(text)', 'public.class_base(text)', 'public.class_dmg(text)', 'public.class_hp(text)',
    'public.class_level()', 'public.class_name(text)', 'public.class_switch_cost(integer)', 'public.class_weapon(text)', 'public.clime_fx(text,text,timestamp with time zone)',
    'public.clime_fx_zone(text,text,timestamp with time zone)', 'public.clime_on()', 'public.clime_phase(timestamp with time zone)',
    'public.clime_road_ambush(text,text,timestamp with time zone)', 'public.clime_sig(text,timestamp with time zone)', 'public.clime_tz()',
    'public.clime_until(text,timestamp with time zone)', 'public.cm_dodged(jsonb)', 'public.cm_feed(jsonb,integer)', 'public.cm_hit(jsonb,jsonb)',
    'public.cm_hurt(jsonb,numeric,numeric,boolean)', 'public.cm_i(jsonb,text)', 'public.cm_kill(jsonb)', 'public.cm_kind(text,text)', 'public.cm_label(jsonb)',
    'public.cm_new(text,text)', 'public.cm_song_riders(jsonb,numeric,text,text)', 'public.cm_taken(jsonb)', 'public.cm_tick(jsonb,jsonb)', 'public.cm_top(jsonb)',
    'public.coin_add(jsonb,integer)', 'public.coin_blow(jsonb)', 'public.combo_live(jsonb,integer)', 'public.companion_board_hours()', 'public.companion_fx(jsonb)',
    'public.companion_names()', 'public.companion_reroll_cost(integer)', 'public.companion_reset_cost(integer)', 'public.companion_roll_rarity()',
    'public.companion_skill(text)', 'public.companion_spent(jsonb)', 'public.consumable_pool(text)', 'public.contract_hours()', 'public.cook_q_odds(numeric)',
    'public.cook_q_roll(numeric)', 'public.court_day()', 'public.court_ends(text)', 'public.court_key(text)', 'public.court_offer_count(text)',
    'public.craft_aim_chance(integer,integer)', 'public.craft_aim_cost(integer)', 'public.craft_batch_max()', 'public.ct(text)', 'public.curse_lift_cost(bigint)',
    'public.debt_price(jsonb)', 'public.debt_top(jsonb)', 'public.deck_of_p(uuid)', 'public.default_auto_style()', 'public.default_group_style()',
    'public.dish_qmult(integer)', 'public.dismantle_item(bigint)', 'public.dmg_types()', 'public.dmg_word(text)', 'public.drop_gap(integer,integer)',
    'public.echo_charge(jsonb)', 'public.echo_great_slots(integer)', 'public.echo_slots(integer)', 'public.ench_cost(integer,integer,boolean)', 'public.ench_lines(integer)',
    'public.ench_max(text,integer,integer)', 'public.ench_pool(text)', 'public.ench_roll(text,integer,integer,numeric)', 'public.ench_slots()', 'public.ench_target_level()',
    'public.engine_cost(text,numeric)', 'public.engine_name(text)', 'public.equip_slots_for(text)', 'public.escort_cost(integer)', 'public.escort_max_hours()',
    'public.fallen_purse(integer)', 'public.fight_income(integer)', 'public.fight_secs(integer)', 'public.focus_hand(jsonb,text,integer)',
    'public.focus_new(jsonb,jsonb,integer)', 'public.foe_marked(jsonb,integer)', 'public.food_coef(text)', 'public.food_coef(text,boolean)', 'public.food_effect(text)',
    'public.food_effect(text,boolean)', 'public.friends_max()', 'public.fxn(jsonb,text)', 'public.gather_chance(integer,integer)', 'public.gather_gem_chance(integer)',
    'public.gather_kind_tool(text)', 'public.gather_prof(text)', 'public.gather_secs(integer)', 'public.gather_speed(integer,integer)', 'public.gather_summary(jsonb,text)',
    'public.gather_time(integer,integer,integer)', 'public.gather_tool_extra(integer)', 'public.gather_xp_cap(integer)', 'public.gather_xp(integer,integer)',
    'public.gear_kind(text)', 'public.ghost_gone(jsonb,numeric,numeric)', 'public.ghost_in(jsonb)', 'public.ghost_refuse(jsonb,integer)',
    'public.ghost_ring_part(integer,text)', 'public.gloom_parts(integer,boolean,boolean,numeric)', 'public.great_slots(integer)', 'public.grocer_tier(text)',
    'public.ground_left_cap()', 'public.ground_ttl()', 'public.group_farm_mult(integer)', 'public.guild_found_cost()', 'public.guild_found_level()',
    'public.guild_independence_cost()', 'public.guild_max_members()', 'public.hand_back(jsonb,text)', 'public.hand_cds(jsonb,jsonb)',
    'public.hand_draw(jsonb,integer,integer)', 'public.hand_drop(jsonb,text,integer)', 'public.hand_redeal(jsonb,integer)', 'public.hand_top(jsonb)', 'public.help_calls()',
    'public.help_max()', 'public.hidden_classes()', 'public.hide_slots(integer)', 'public.hour_close(jsonb,integer,numeric,numeric,numeric)',
    'public.hour_heal(jsonb,integer,numeric,numeric,numeric,numeric)', 'public.hour_sum(jsonb,integer)', 'public.jarr(jsonb)', 'public.jtext(jsonb)', 'public.junk_hour()',
    'public.junk_start_bid(numeric,integer)', 'public.leg_block(text,text)', 'public.level_tier(integer)', 'public.log_ev(integer,text,text,jsonb,text)',
    'public.mach_built(jsonb,text,integer,jsonb,boolean)', 'public.mach_count(jsonb)', 'public.mach_n(jsonb,text)', 'public.mach_part(jsonb,integer)',
    'public.mach_room(jsonb)', 'public.mach_scrap(jsonb,numeric,boolean,jsonb)', 'public.mach_top(jsonb)', 'public.mach_x(jsonb,jsonb)', 'public.magic_power(integer)',
    'public.mail_daily_max()', 'public.mail_keep_days()', 'public.mail_letter_fee()', 'public.mail_max_stacks()', 'public.mail_parcel_fee(integer)',
    'public.mana_ref(integer,integer)', 'public.mana_regen_secs()', 'public.mastery_slots(integer)', 'public.max_level()', 'public.max_mana(integer,integer,text)',
    'public.m_breath(jsonb,integer)', 'public.merchant_fee()', 'public.merchant_min_level()', 'public.minion_keys()', 'public.m_intent_mark(jsonb,integer)',
    'public.monster_food_kind(text)', 'public.monster_here(text,text)', 'public.monster_is_magical(text)', 'public.moon_add(jsonb,integer)', 'public.moon_full(jsonb)',
    'public.mount_road_mult()', 'public.mount_tracks()', 'public.m_phase2(jsonb,integer)', 'public.m_plan(jsonb,integer)', 'public.ms_has(jsonb,text)',
    'public.m_warn_ev(integer,text,text)', 'public.m_warning(text,text)', 'public.nearby_window()', 'public.night_hours(date)', 'public.oath_band(integer)',
    'public.oath_blow(jsonb,numeric)', 'public.oath_late(jsonb)', 'public.oath_next(jsonb,numeric)', 'public.oath_off(jsonb,boolean)', 'public.oath_put(jsonb,text,integer)',
    'public.oath_refuse(jsonb,text)', 'public.oath_stars(jsonb,text)', 'public.oath_sum(jsonb)', 'public.oath_tick(jsonb)', 'public.oath_why(text)', 'public.offline_cap()',
    'public.omen_part(jsonb,numeric)', 'public.omen_top(jsonb,integer)', 'public.omen_worth(jsonb,integer,text,boolean)', 'public.order_cost(text,text)', 'public.owed(jsonb)',
    'public.page_first()', 'public.page_ring_part(text,integer,text)', 'public.party_auto_state()', 'public.party_invite_ttl()', 'public.party_max()',
    'public.party_text(text,text)', 'public.party_turn_secs(integer)', 'public.party_turn_time()', 'public.perk_points_total(integer)', 'public.pet_boost(jsonb,jsonb)',
    'public.pet_label(jsonb,boolean)', 'public.pets_ready_p(jsonb)', 'public.plan_kinds(text)', 'public.plan_letter(text,boolean)', 'public.plan_worth(jsonb)',
    'public.play_now()', 'public.pouch_max()', 'public.price_scale(integer)', 'public.prof_level_of(integer)', 'public.prof_need(integer)', 'public.prof_tool(text)',
    'public.prof_xp_for(integer)', 'public.p_summons(jsonb)', 'public.pvp_buff_text(text,numeric)', 'public.pvp_dmg_scale(numeric)', 'public.pvp_heal_scale()',
    'public.pvp_kind(uuid[],uuid[])', 'public.pvp_live_rounds()', 'public.pvp_role_hp(text)', 'public.pvp_scale_vs(jsonb,jsonb)', 'public.pvp_troop(jsonb)',
    'public.pvp_ttl()', 'public.pvp_turn_secs()', 'public.quality_bonus_now()', 'public.quality_power(text)', 'public.quality_roll(numeric,numeric)',
    'public.quality_weights(numeric)', 'public.quest_gold(text,integer,integer,boolean)', 'public.quest_max_active()', 'public.quest_xp(text,integer,integer,boolean)',
    'public.rarity_floor(text)', 'public.rarity_label(text)', 'public.rarity_price_mult(text)', 'public.red_top(jsonb)', 'public.res_cap()',
    'public.reset_stats_cost(integer)', 'public.reset_tree_cost(integer)', 'public.res_from(numeric)', 'public.res_note(numeric)', 'public.res_text(jsonb)',
    'public.reward_gap_step()', 'public.rewrite_refuse(jsonb,jsonb,text,integer)', 'public.ring_left(jsonb)', 'public.road_plunder_pct()', 'public.rob_bounty(integer)',
    'public.rob_share()', 'public.rob_wanted_hours()', 'public.role_level()', 'public.row_pay(jsonb,text)', 'public.rune_max_rank()', 'public.rune_rank_need(integer)',
    'public.sand_add(jsonb,numeric)', 'public.scar_n(jsonb)', 'public.season_at(timestamp with time zone)', 'public.second_spec_level()', 'public.seen_with(jsonb,text)',
    'public.settlement_level_max()', 'public.settlement_max()', 'public.settlement_rest()', 'public.side_change_cost(integer)', 'public.side_change_days()',
    'public.siege_away_after()', 'public.siege_cooldown()', 'public.siege_cost()', 'public.siege_live_rounds()', 'public.siege_min_members()', 'public.siege_truce()',
    'public.siege_warning()', 'public.site_ambush_secs()', 'public.site_clear_time()', 'public.site_enterprise(text)', 'public.site_fight_secs()', 'public.site_lair_hp()',
    'public.site_rich_chance()', 'public.site_rules()', 'public.site_state(text)', 'public.site_tithe_pct()', 'public.skill_points_total(integer)',
    'public.skill_power(integer)', 'public.skill_slots(integer)', 'public.skill_sockets(integer)', 'public.soft_half(numeric,numeric)', 'public.soft_log(numeric,numeric)',
    'public.soft_up(numeric,numeric)', 'public.soldier_power()', 'public.soldier_upkeep()', 'public.soul_blow(jsonb,boolean)', 'public.soul_flip(jsonb,numeric,integer)',
    'public.soul_last(jsonb)', 'public.soul_new(jsonb,numeric,numeric,boolean,numeric)', 'public.soul_refuse(jsonb,integer)', 'public.soul_ring_hp(integer)',
    'public.soul_sum(jsonb)', 'public.soul_tick(jsonb)', 'public.spec_level()', 'public.stats_forget()', 'public.stats_forget_one(uuid)', 'public.summon_shape(text)',
    'public.summon_verb(text,text,text)', 'public.sure_add(jsonb,integer)', 'public.swell_top(jsonb)', 'public.switch_spec_cost(integer)', 'public.tear_blow(jsonb,numeric)',
    'public.tide_calm(jsonb)', 'public.tide_heal(jsonb)', 'public.tide_high(jsonb)', 'public.tide_len(jsonb)', 'public.tide_low(jsonb)', 'public.tide_put(jsonb,text)',
    'public.tide_refuse(jsonb,integer)', 'public.tide_ring_part(text,integer,text)', 'public.tier_level(integer)', 'public.tier_name(integer)',
    'public.tool_up_bonus(integer)', 'public.toss_do(jsonb)', 'public.toss_odds(jsonb)', 'public.trade_appetite(text,text,integer)', 'public.trade_events_target()',
    'public.trade_fade_hours()', 'public.trade_goods_units(jsonb)', 'public.trade_load_limit()', 'public.trade_local(text)', 'public.trade_nation_range()',
    'public.trade_slots(text)', 'public.trade_spread()', 'public.trade_ttl()', 'public.turn_now()', 'public.unbreakable_cut(numeric,numeric)', 'public.upgrade_max()',
    'public.upgrade_step()', 'public.vial_fill(jsonb,integer)', 'public.vial_has(jsonb,text)', 'public.vial_spend(jsonb,text)', 'public.virtue_method(text)',
    'public.wanderer_level()', 'public.wanted_cap_hours()', 'public.war_supply_need()', 'public.weather_at(text,timestamp with time zone)',
    'public.weather_block(text,timestamp with time zone)', 'public.weather_until(text,timestamp with time zone)', 'public.web_mult(jsonb,text,boolean)',
    'public.web_rule(jsonb,text)', 'public.word_top(jsonb)', 'public.work_base(text,integer)', 'public.work_ench_wide(text)', 'public.work_family(text)',
    'public.work_line_mult(text)', 'public.work_lines(text)', 'public.work_pool(text)', 'public.world_night(timestamp with time zone)', 'public.xp_gap(integer,integer)',
    'public.xp_to_next(integer)', 'public.year_day(date)', 'public.zone_gloom(text)', 'public.zone_wild(text)'
  ];
begin
  foreach f in array list loop
    o := to_regprocedure(f);
    continue when o is null;                       -- gone or written anew since: the test says so
    -- what a row rule or a view asks for is asked for in the reader's name (also rules that no migration wrote)
    continue when exists (select 1 from pg_catalog.pg_depend d where d.refclassid = 'pg_catalog.pg_proc'::regclass and d.refobjid = o
                            and d.classid in ('pg_catalog.pg_policy'::regclass, 'pg_catalog.pg_rewrite'::regclass));
    foreach r in array array['anon', 'authenticated']::name[] loop
      if has_function_privilege(r, o, 'execute') then
        insert into public.closed_calls (fn, who) values (f, r) on conflict do nothing;
        n := n + 1;
      end if;
    end loop;
    execute format('revoke execute on function %s from public, anon, authenticated', o);
  end loop;
  raise notice 'closed_calls: % rights taken back', n;
end $$;
