-- The slow but plain way: how the state of a hero, prices, the weather's effects, "who is here" and the weather map were
-- worked out up to v0.39.6 (get_my_state() was fourteen functions around each other). tests/db/state_flat.test.mjs makes
-- these in its own session (pg_temp) and compares every answer with the functions of the game. They are not part of the game.
-- When the state gets a new field, add it here too, in the last function that adds fields (ref_get_my_state).

-- The chance to find something at one go, from the days before gathering was work with a clock.
create or replace function pg_temp.ref_gather_odds(cid uuid, p_gather text, p_tier integer)
 RETURNS numeric
 LANGUAGE sql
 STABLE
AS $function$
  select public.soft_up(public.gather_chance((public.gather_tool(cid, public.gather_kind_tool(p_gather)) ->> 'tier')::int, p_tier)
                        + 0.004 * public.prof_level(cid, public.gather_prof(p_gather)), 0.97)
$function$;

create or replace function pg_temp.ref_inv_value(i inventory, t item_templates)
 RETURNS integer
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select greatest(1, round(t.value * i.quality_mult
           * (1 + 0.25 * (select count(*) from jsonb_object_keys(i.bonus) k where (i.temper_bonus is null or i.temper_bonus -> k is distinct from i.bonus -> k) and (i.heart_bonus is null or i.heart_bonus -> k is distinct from i.bonus -> k)))   /* v0364 temper */
           * case when i.rarity = 'trash' then 0.5
                  when i.rarity is null then 1
                  else power(1.5, greatest(0, public.rarity_rank(i.rarity) - public.rarity_rank(t.rarity))) end
           * case when i.enchanted then 3 else 1 end))::int
$function$;

create or replace function pg_temp.ref_junk_pay_plain(i inventory, t item_templates)
 RETURNS integer
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select greatest(1, round(case
    when i.maker is not null and t.made_value > 0 then
      t.made_value * i.quality_mult
        * (1 + 0.25 * (select count(*) from jsonb_object_keys(i.bonus) k where (i.temper_bonus is null or i.temper_bonus -> k is distinct from i.bonus -> k) and (i.heart_bonus is null or i.heart_bonus -> k is distinct from i.bonus -> k)))
        * case when i.rarity = 'trash' and t.rarity <> 'trash' then 0.5
               else power(1.5, greatest(0, public.rarity_rank(coalesce(i.rarity, t.rarity)) - public.rarity_rank(t.rarity))) end
        * case when i.enchanted then 3 else 1 end
    when t.slot in ('mount', 'tome', 'arrows') then pg_temp.ref_inv_value(i, t)
    else pg_temp.ref_inv_value(i, t) * 0.5 end))::int
$function$;

create or replace function pg_temp.ref_junk_pay(i inventory, t item_templates)
 RETURNS integer
 LANGUAGE sql
 STABLE
AS $function$
  select case when i.reforged is null then pg_temp.ref_junk_pay_plain(i, t)
              else pg_temp.ref_junk_pay_plain(i, coalesce((select o from public.item_templates o where o.id = i.reforged), t)) end
$function$;

create or replace function pg_temp.ref_repair_cost_v0110(i inventory, t item_templates)
 RETURNS integer
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case when i.max_durability is null or i.durability >= i.max_durability then 0
              else greatest(1, ceil(pg_temp.ref_inv_value(i, t) * 0.4
                                    * (i.max_durability - i.durability)::numeric / i.max_durability))::int end
$function$;

create or replace function pg_temp.ref_repair_cost(i inventory, t item_templates)
 RETURNS integer
 LANGUAGE sql
 STABLE
AS $function$select least(2147483647, ceil(pg_temp.ref_repair_cost_v0110(i, t)::numeric * 1.5))::int$function$;

create or replace function pg_temp.ref_clime_fx(p_region text, k text, t timestamp with time zone)
 RETURNS numeric
 LANGUAGE plpgsql
 STABLE
AS $function$
declare a numeric; b numeric;
begin
  if not public.clime_on() then return 1; end if;
  select (fx ->> k)::numeric into a from public.seasons where id = public.season_at(t);
  select (fx ->> k)::numeric into b from public.weather_kinds where id = public.weather_at(p_region, t);
  return coalesce(a, 1) * coalesce(b, 1);
end $function$;

create or replace function pg_temp.ref_clime_state(cid uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare c public.characters; z public.zones; r public.regions; ph record; p record; g int; zid text;
  lt timestamp := now() at time zone public.clime_tz(); d date; wild boolean; w text; fx jsonb; k text;
  n0 date; half interval;
begin
  if not public.clime_on() then return jsonb_build_object('on', false); end if;
  select * into c from public.characters where id = cid;
  zid := case when c.action = 'travel' and c.action_zone is not null then c.action_zone else c.location end;
  select * into z from public.zones where id = zid;
  select * into r from public.regions where id = z.region;
  ph := public.sun_phase(z.region, now());
  g := public.hero_gloom(c);
  wild := not public.zone_safe(z) and z.dungeon is null;
  w := case when z.dungeon is null then public.weather_at(r.id, now()) else 'clear' end;
  p := public.gloom_parts(g, ph.night and z.dungeon is null, public.hero_camp(c),
                          case when z.dungeon is null then pg_temp.ref_clime_fx(r.id, 'gloom', now()) else 1 end);
  if public.hero_camp(c) and not public.hero_fire_heals(c) then  /* v0277 */
    p.regen := (public.gloom_parts(g, ph.night and z.dungeon is null, false, 1)).regen;
  end if;
  if public.hero_pitch(c) > now() then  /* v0322 camps */
    p := public.camp_parts(g, ph.night and z.dungeon is null, case when z.dungeon is null then pg_temp.ref_clime_fx(r.id, 'gloom', now()) else 1 end, public.hero_camp_gear(c));  /* v0326 gear */
  end if;
  fx := '{}'::jsonb;
  foreach k in array array['travel', 'gloom', 'ambush', 'hunt', 'xp', 'y_herbs', 'y_forest', 'y_mine', 'y_water', 'y_food'] loop
    fx := fx || jsonb_build_object(k, case when z.dungeon is null then pg_temp.ref_clime_fx(r.id, k, now()) else 1 end);
  end loop;
  d := lt::date;
  -- tonight (or the night we are in): dusk and dawn as clock times
  n0 := (lt - interval '12 hours')::date;
  half := make_interval(secs => public.night_hours(n0) * 1800);
  return jsonb_build_object(
    'on', true,
    'tz', public.clime_tz(),
    'season', public.season_at(now()),
    'season_day', 1 + public.year_day(d) % 7,
    'season_ends', ((d + (7 - public.year_day(d) % 7))::timestamp at time zone public.clime_tz()),
    'night', ph.night,
    'until', ph.until,
    'dusk', to_char(n0 + interval '25 hours' - half, 'HH24:MI'),
    'dawn', to_char(n0 + interval '25 hours' + half, 'HH24:MI'),
    'night_hours', round(public.night_hours(n0), 2),
    'weather', w,
    'weather_until', case when z.dungeon is null then public.weather_until(r.id, now()) end,
    'fx', fx,
    'region', r.id,
    'gloom', g,
    'land_gloom', r.gloom,
    'safe', public.zone_safe(z),
    'wild', wild,
    'underground', z.dungeon is not null,
    'lamp', case when public.sunless(z.region) and z.dungeon is null then public.lamp_json(z.region) end,
    'hearth', r.hearth,
    'hearth_name', (select hz.name from public.zones hz where hz.id = r.hearth),
    'camp', public.hero_camp(c),
    'fire_heals', public.hero_fire_heals(c) or coalesce(public.hero_pitch(c) > now(), false),
    'pitched', coalesce(public.hero_pitch(c) > now(), false),
    'my_camp', public.camp_json(c.id),
    'camp_gear', case when public.hero_pitch(c) is not null then public.hero_camp_gear(c) end,
    'camp_kit', public.camp_kit_json(c.id),  /* v0326 gear */  /* v0322 camps */
    'sit_camp', (select jsonb_build_object('id', k.id, 'owner', o.name, 'lit_until', k.lit_until, 'lit', k.lit_until > now())
                   from public.camps k join public.characters o on o.id = k.owner_id
                  where k.id = c.camp_sit and k.zone_id = c.location),  /* v0323 guests */
    'ward_until', case when c.ward_until > now() then c.ward_until end,
    'regen', p.regen,
    'tick', p.tick * public.siege_shelter(c),  /* v0279 */
    'aggro', wild and ph.night and c.level >= 3,
    'xp', case when wild and ph.night then round((1 + public.ct('night_xp') + public.ct('night_xp_gloom') * r.gloom), 3) else 1 end);
end $function$;

create or replace function pg_temp.ref_get_my_state_core()
 RETURNS json
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare c public.characters; st record;
begin
  c := public.my_character();
  if c.id is null then return null; end if;
  select * into st from public.char_stats(c.id);
  return json_build_object(
    'character', row_to_json(c),
    'stats', row_to_json(st),
    'perk_effects', (select row_to_json(p) from public.perk_set(c.id) p),
    'hp', public.current_hp(c.id),
    'xp_to_next', public.xp_to_next(c.level),
    'perk_points', public.perk_points_total(c.level)
                   - coalesce((select sum(rank) from public.character_perks where character_id = c.id), 0),
    'hides', (select json_object_agg(h.trait, h.worn) from public.character_hides h where h.character_id = c.id),   /* v0350 */
    'tune', public.tune_map(c.id),   /* v0349 */
    'deeds', (select h.d from public.hero_deeds h where h.character_id = c.id),   /* v0347 */
    'perks', coalesce((select json_object_agg(perk_id, rank) from public.character_perks
                        where character_id = c.id), '{}'::json),
    'battle', (select row_to_json(b) from public.battles b where b.character_id = c.id and b.status = 'active'),
    'records', coalesce((select json_object_agg(r.monster_id, json_build_object(
        'fights', r.fights, 'kills', r.kills, 'deaths', r.deaths, 'fled', r.fled,
        'dmg_dealt', r.dmg_dealt, 'dmg_taken', r.dmg_taken, 'crits', r.crits, 'best_hit', r.best_hit,
        'last_win_at', r.last_win_at,
        'auto_style', public.default_auto_style() || coalesce(r.auto_style, '{}'::jsonb)))
      from public.monster_records r where r.character_id = c.id), '{}'::json),
    'bank', (select json_build_object('gold', a.gold, 'owed', public.bank_owed(a), 'due', a.loan_due, 'late', a.late is not null)
               from public.bank_accounts a where a.owner_id = c.id and (a.gold > 0 or a.loan is not null)),  /* v0375 */
    'server_time', now(),
    'role_level', public.role_level(), 'spec_level', public.spec_level(), 'class_level', public.class_level(),
    'max_mana', st.max_mana,
    'magic_power', round(st.matk::numeric / greatest(1, st.atk) * (1 + coalesce((public.gear_info(c.id) ->> 'spell_bonus')::numeric, 0)), 3),
    'gear', public.gear_info(c.id),
    'skill_slots', public.skill_slots(c.level),
    'written', public.pages_of(c.id) /* v0359 */, 'my_skills', coalesce((select json_object_agg(cs.skill_id, cs.equipped)
                            from public.character_skills cs where cs.character_id = c.id), '{}'::json),
    'bag', json_build_object('used', public.bag_used(c.id), 'capacity', public.bag_capacity(c.id),
                             'from_str', (select s.str from public.char_stats(c.id) s) / 5),
    'inventory', coalesce((select json_agg(json_build_object(
        'id', i.id, 'equipped', i.equipped, 'equip_slot', i.equip_slot, 'item', row_to_json(t),
        'name', public.inv_name(i, t), 'quality', i.quality, 'quality_mult', i.quality_mult,
        'rarity', coalesce(i.rarity, t.rarity), 'upgrade', i.upgrade, 'reforged', (select o.name from public.item_templates o where o.id = i.reforged), 'heart', i.heart, 'heart_bonus', i.heart_bonus, 'temper', i.temper, 'temper_bonus', i.temper_bonus, 'bonus', i.bonus, 'durability', i.durability,
        'max_durability', i.max_durability, 'enchanted', i.enchanted, 'locked', i.locked, 'acquired_at', i.acquired_at,
        'value', pg_temp.ref_junk_pay(i, t), 'repair_cost', pg_temp.ref_repair_cost(i, t), 'maker', i.maker)
        order by i.equipped desc, t.slot, i.id)
      from public.inventory i join public.item_templates t on t.id = i.item_id
      where i.character_id = c.id), '[]'::json),
    'log', coalesce((select json_agg(l order by l.id desc) from
      (select id, kind, body, created_at from public.adventure_log
        where character_id = c.id order by id desc limit 30) l), '[]'::json)
  );
end $function$;

create or replace function pg_temp.ref_get_my_state_v087()
 RETURNS json
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare c public.characters; s json;
begin
  s := pg_temp.ref_get_my_state_core();
  if s is null then return null; end if;
  c := public.my_character();
  return (s::jsonb || jsonb_build_object(
                                         'resources', (select coalesce(jsonb_object_agg(resource_id, qty), '{}'::jsonb)
                                                         from public.character_resources where character_id = c.id),
                                         'res_cap', public.res_cap(c.id),
                                         'profs', (select coalesce(jsonb_object_agg(prof_id, xp), '{}'::jsonb)
                                                     from public.character_proficiencies where character_id = c.id),
                                         'gather', (select jsonb_build_object('kind', z.gather, 'tier', z.gather_tier,
                                                      'secs', public.gather_secs(z.gather_tier),
                                                      'tool', public.gather_tool(c.id, public.gather_kind_tool(z.gather)),
                                                      'chance', pg_temp.ref_gather_odds(c.id, z.gather, z.gather_tier))
                                                      from public.zones z where z.id = c.location and z.gather is not null),
                                         'mana', public.current_mana(c.id),
                                         'mana_regen_secs', public.mana_regen_secs(),
                                         'mount', (select jsonb_build_object('id', t.id, 'name', t.name,
                                                     'speed', greatest(0, t.mount_speed + 0.10 * public.mount_level(i, 'gait')),
                                                     'bag', round(t.capacity * i.quality_mult)::int + 2 * public.mount_level(i, 'bags'),
                                                     'inventory_id', i.id, 'train', i.mount_train,
                                                     'barding', 0.10 * public.mount_level(i, 'barding'),
                                                     'costs', jsonb_build_object('gait', public.mount_train_cost(i, 'gait'),
                                                                                 'bags', public.mount_train_cost(i, 'bags'),
                                                                                 'barding', public.mount_train_cost(i, 'barding')))
                                                     from public.inventory i join public.item_templates t on t.id = i.item_id
                                                    where i.character_id = c.id and i.equipped and t.slot = 'mount'
                                                    limit 1)))::json;
end $function$;

create or replace function pg_temp.ref_get_my_state_v096()
 RETURNS json
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare s json; c public.characters;
begin
  s := pg_temp.ref_get_my_state_v087();
  if s is null then return null; end if;
  c := public.my_character();
  return (s::jsonb || jsonb_build_object(
    'masteries', coalesce((select jsonb_agg(mastery_id order by mastery_id) from public.character_masteries where character_id = c.id), '[]'::jsonb),
    'mastery_slots', public.mastery_slots(c.level),
    'second_spec_level', public.second_spec_level(),
    'switch_spec_cost', public.switch_spec_cost(c.level),
    'amp', jsonb_build_object('skill_pct', public.perk_bonus(c.id, 'skill_pct'), 'spell_pct', public.perk_bonus(c.id, 'spell_pct'),
                              'res_all', public.perk_bonus(c.id, 'res_all'))))::json;
end $function$;

create or replace function pg_temp.ref_get_my_state_v099()
 RETURNS json
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare s json; c public.characters;
begin
  s := pg_temp.ref_get_my_state_v096();
  if s is null then return null; end if;
  c := public.my_character();
  return (s::jsonb || jsonb_build_object(
    'quiver', coalesce((select jsonb_agg(jsonb_build_object('id', a.item_id, 'qty', a.qty) order by t.min_level, t.id)
                          from public.character_arrows a join public.item_templates t on t.id = a.item_id
                         where a.character_id = c.id and a.qty > 0), '[]'::jsonb),
    'arrow_pick', c.arrow_pick))::json;
end $function$;

create or replace function pg_temp.ref_get_my_state_v0110()
 RETURNS json
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare s jsonb;
begin
  s := pg_temp.ref_get_my_state_v099()::jsonb;
  if s is null then return null; end if;
  if jsonb_typeof(s -> 'inventory') = 'array' and exists (
       select 1 from public.inventory i where i.character_id = (s -> 'character' ->> 'id')::uuid
          and i.curse is not null and coalesce((i.curse ->> 'known')::boolean, false)) then
    s := jsonb_set(s, '{inventory}', (
      select coalesce(jsonb_agg(case when i.curse is not null and coalesce((i.curse ->> 'known')::boolean, false)
                                     then e || jsonb_build_object('curse', i.curse, 'curse_lift', public.curse_lift_cost(i.id))
                                     else e end order by x.ord), '[]'::jsonb)
        from jsonb_array_elements(s -> 'inventory') with ordinality x(e, ord)
        left join public.inventory i on i.id = (x.e ->> 'id')::bigint));
  end if;
  return s::json;
end $function$;

create or replace function pg_temp.ref_get_my_state_v0144()
 RETURNS json
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare s jsonb; cid uuid;
begin
  s := pg_temp.ref_get_my_state_v0110()::jsonb;
  if s is null then return null; end if;
  cid := (s -> 'character' ->> 'id')::uuid;
  if jsonb_typeof(s -> 'inventory') = 'array' then
    s := jsonb_set(s, '{inventory}', (
      select coalesce(jsonb_agg(case when i.id is not null and not i.equipped
                                     then e || jsonb_build_object('salvage', public.dismantle_yield(i, t))
                                     else e end order by x.ord), '[]'::jsonb)
        from jsonb_array_elements(s -> 'inventory') with ordinality x(e, ord)
        left join public.inventory i on i.id = (x.e ->> 'id')::bigint
        left join public.item_templates t on t.id = i.item_id));
  end if;
  s := s || jsonb_build_object('auto_salvage', (select auto_salvage from public.characters where id = cid),
    'prof_combat', jsonb_build_object('atk_pct', round(public.prof_combat_bonus(cid, 'atk_pct'), 4),
                                      'spell_pct', round(public.prof_combat_bonus(cid, 'spell_pct'), 4),
                                      'def_pct', round(public.prof_combat_bonus(cid, 'def_pct'), 4)));
  return s::json;
end $function$;

create or replace function pg_temp.ref_get_my_state_v0145()
 RETURNS json
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare s jsonb; cid uuid; loc text;
begin
  s := pg_temp.ref_get_my_state_v0144()::jsonb;
  if s is null then return null; end if;
  cid := (s -> 'character' ->> 'id')::uuid;
  loc := s -> 'character' ->> 'location';
  s := s || jsonb_build_object('gather', (select public.gather_info(cid, z.gather, z.gather_tier)
                                            from public.zones z where z.id = loc and z.gather is not null));
  return s::json;
end $function$;

create or replace function pg_temp.ref_get_my_state_v0149()
 RETURNS json
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare s jsonb; cid uuid;
begin
  s := pg_temp.ref_get_my_state_v0145()::jsonb;
  if s is null then return null; end if;
  cid := (s -> 'character' ->> 'id')::uuid;
  return (s || jsonb_build_object('res_cap_parts', public.res_cap_parts(cid)))::json;
end $function$;

create or replace function pg_temp.ref_get_my_state_v0158()
 RETURNS json
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare s jsonb; cid uuid;
begin
  s := pg_temp.ref_get_my_state_v0149()::jsonb;
  if s is null then return null; end if;
  cid := (s -> 'character' ->> 'id')::uuid;
  return (s || jsonb_build_object('pvp_id',
    (select id from public.pvp_fights where status = 'active' and live and cid = any(side_a || side_b) order by id desc limit 1),
    'pvp_rating', (select pvp_rating from public.characters where id = cid)))::json;
end $function$;

create or replace function pg_temp.ref_get_my_state_v0185()
 RETURNS json
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare s jsonb; cid uuid;
begin
  s := pg_temp.ref_get_my_state_v0158()::jsonb;
  if s is null then return null; end if;
  cid := (s -> 'character' ->> 'id')::uuid;
  return (s || jsonb_build_object(
    'sheet', public.combat_extra(cid) || jsonb_build_object(
      'crit_mult', 2 + coalesce((s -> 'perk_effects' ->> 'crit_dmg')::numeric, 0),
      'auto_speed', coalesce((s -> 'perk_effects' ->> 'hunt_speed')::numeric, 0)),
    'trainings', coalesce((select jsonb_object_agg(training_id, rank) from public.character_trainings where character_id = cid), '{}'::jsonb)))::json;
end $function$;

create or replace function pg_temp.ref_get_my_state_v02218()
 RETURNS json
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare s jsonb; c public.characters;
begin
  s := pg_temp.ref_get_my_state_v0185()::jsonb;
  if s is null then return null; end if;
  select * into c from public.characters where id = (s -> 'character' ->> 'id')::uuid;
  return (s || jsonb_build_object(
    'perk_points', public.perk_points_total(c.level) + c.bonus_perk_points - public.perk_tree_spent(c.id, 'web'),
    'clime', pg_temp.ref_clime_state(c.id),   /* v0271 night, weather, seasons */
    'relics', public.my_relics(c.id),   /* v0211 keepsakes, border writs */
    'border_writs', coalesce((select jsonb_object_agg(w.side, w.until) from public.border_writs w where w.character_id = c.id and w.until > now()), '{}'::jsonb),
    'border_fee', public.border_fee(c.level),
    'branch_points', public.branch_points_total(c.level) - public.perk_tree_spent(c.id, 'branch'),
    'branch_total', public.branch_points_total(c.level),
    'answer', public.answer_of(c.id),   /* v0346 */
    'web_start', public.web_start_of(c),
    'node_refund_cost', public.node_refund_cost(c),
    'free_respec_until', c.free_respec_until,
    'sockets', public.skill_sockets(c.level),
    'sigils_owned', to_jsonb(public.sigils_owned(c.id)),
    'skill_sigils', coalesce((select jsonb_object_agg(cs.skill_id, to_jsonb(cs.sigils)) from public.character_skills cs
                               where cs.character_id = c.id and cardinality(cs.sigils) > 0), '{}'::jsonb)))::json;
end $function$;

create or replace function pg_temp.ref_get_my_state_v0305()
 RETURNS json
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r json;
begin
  if current_setting('tv.cs_on', true) = '1' then return pg_temp.ref_get_my_state_v02218(); end if;
  perform set_config('tv.cs_on', '1', true);
  perform public.stats_forget();
  r := pg_temp.ref_get_my_state_v02218();
  perform set_config('tv.cs_on', '0', true);
  perform public.stats_forget();
  return r;
end $function$;

create or replace function pg_temp.ref_get_my_state()
 RETURNS json
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r json; cid uuid;
begin
  r := pg_temp.ref_get_my_state_v0305();
  if r is null then return r; end if;
  cid := (public.my_character()).id;
  if cid is null then return r; end if;
  return (r::jsonb || jsonb_build_object('reps',
    coalesce((select jsonb_object_agg(side, rep) from public.character_reputation where character_id = cid), '{}'::jsonb)))::json;
end $function$;

create or replace function pg_temp.ref_nearby_v0127()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare c public.characters := public.my_character(); g uuid; rk text;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  update public.characters set seen_at = now() where id = c.id;
  select guild_id, rank into g, rk from public.guild_members where character_id = c.id;
  return jsonb_build_object(
    'here', (select coalesce(jsonb_agg(jsonb_build_object(
        'id', o.id, 'name', o.name, 'level', o.level, 'class', o.class, 'subclass', o.subclass,
        'action', o.action, 'spot', o.city_spot,
        'guild', gg.tag, 'guild_name', gg.name, 'guild_id', gg.id, 'guild_color', gg.color,
        'party', public.party_of(o.id) is not null and public.party_size(public.party_of(o.id)) > 1,
        'same_party', coalesce(public.party_of(o.id) = public.party_of(c.id), false),
        'pvp_wins', o.pvp_wins, 'pvp_losses', o.pvp_losses
      ) order by o.level desc, o.name), '[]'::jsonb)
      from public.characters o
      left join public.guild_members gm on gm.character_id = o.id
      left join public.guilds gg on gg.id = gm.guild_id
      where o.location = c.location and o.id <> c.id and o.seen_at > now() - public.nearby_window()
        and coalesce(o.action, '') <> 'travel'),
    'guild_invites', (select coalesce(jsonb_agg(jsonb_build_object('guild_id', i.guild_id, 'name', gg.name, 'tag', gg.tag,
        'by', ch.name, 'at', i.created_at) order by i.created_at desc), '[]'::jsonb)
      from public.guild_invites i join public.guilds gg on gg.id = i.guild_id join public.characters ch on ch.id = i.invited_by
      where i.character_id = c.id and i.created_at > now() - interval '1 day'),
    'can_invite_guild', coalesce(rk in ('leader', 'officer'), false),
    'challenges', public.pvp_pending_json(c.id),
    'recent', (select coalesce(jsonb_agg(public.pvp_json(p) order by p.id desc), '[]'::jsonb) from (
        select * from public.pvp_fights p where (c.id = any(p.side_a) or c.id = any(p.side_b)) and p.status = 'done'
         order by p.id desc limit 5) p)
  );
end $function$;

create or replace function pg_temp.ref_nearby_v0149()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r jsonb;
begin
  r := pg_temp.ref_nearby_v0127();
  if r is null then return r; end if;
  return r || jsonb_build_object('help', public.help_calls());
end $function$;

create or replace function pg_temp.ref_nearby_v0204()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r jsonb; cid uuid;
begin
  r := pg_temp.ref_nearby_v0149();
  if r is null then return r; end if;
  cid := (select id from public.my_character());
  return r || jsonb_build_object('live', public.pvp_here(cid),
    'rating', (select pvp_rating from public.characters where id = cid));
end $function$;

create or replace function pg_temp.ref_nearby()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r jsonb; c public.characters;
begin
  r := pg_temp.ref_nearby_v0204();
  if r is null then return r; end if;
  c := public.my_character();
  return r || jsonb_build_object(
    'here', (select coalesce(jsonb_agg(h || jsonb_build_object('side', o.side, 'bounty', o.pvp_bounty,
                'safe_until', case when o.pvp_safe_until > now() then o.pvp_safe_until end,
                'wanted', coalesce(o.wanted_until > now(), false), 'war', public.war_foes(c.id, o.id), 'loaded', public.trade_loaded(o.id),
                'escort', coalesce(o.escort_until > now(), false),
                'hit_again', (select max(f.created_at) + public.pvp_attack_cd() from public.pvp_fights f
                               where f.open and f.challenger = c.id and f.target = o.id and f.created_at > now() - public.pvp_attack_cd()))
              order by ord), '[]'::jsonb)
               from jsonb_array_elements(r -> 'here') with ordinality e(h, ord)
               left join public.characters o on o.id = (h ->> 'id')::uuid),
    'pvp', jsonb_build_object('area', public.pvp_area(c.location), 'ranked', public.pvp_ranked_at(c.location),
      'side', c.side, 'safe_until', case when c.pvp_safe_until > now() then c.pvp_safe_until end, 'bounty', c.pvp_bounty, 'wanted_until', case when c.wanted_until > now() then c.wanted_until end,
      'level_gap', public.pvp_level_gap(), 'gank_gap', public.pvp_gank_gap()));
end $function$;

create or replace function pg_temp.ref_clime_map()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
#variable_conflict use_column
begin
  return (select q.v from (
select jsonb_build_object(
    'at', now(),
    'night', public.world_night(now()),
    'season', public.season_at(now()),
    'winds', (select jsonb_agg(public.sea_wind(now() + make_interval(secs => 5400 * i)) order by i) from generate_series(0, 4) i), 'wind_until', public.wind_until(now()),
    'lamps', coalesce((select jsonb_object_agg(l.region, l.lit_until) from public.lamp_lights l where l.lit_from <= now() and l.lit_until > now()), '{}'::jsonb),
    'weather', coalesce((select jsonb_object_agg(q.id, q.w)
                           from (select r.id, public.weather_at(r.id, now()) as w
                                   from public.regions r where r.open and not r.water) q
                          where q.w <> 'clear'), '{}'::jsonb))
  ) q(v) limit 1);
end
$function$;
