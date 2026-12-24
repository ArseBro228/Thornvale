-- v0.39.7: lighter days. The same game with far less work for the server, and no job that can stop the others.
--   1. get_my_state() is put together once, by one function (it was a dozen functions that each took the whole state apart
--      and printed it again), prices are worked out by functions that keep their plan, and one sync uses one stat sheet.
--   2. The heartbeat (pulse, nearby) costs a tenth. A crowded place lists 60 heroes and says how many there are.
--   3. The minute's work runs part by part, each part and each group saved on its own: public.minute_run(). What ran, how
--      long it took and what failed is kept in tick_log and shown to the admin.
--   4. Old rows that nobody can see any more go away (retention_sweep, once an hour).
--   5. The weather over the lands is worked out once per change of weather.
-- It runs in one transaction and may be run again. The cron jobs are switched over at the end of this file.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ------------------------------------------------------------------------------------------------
-- 1. The state of a hero
-- ------------------------------------------------------------------------------------------------

-- weather_at() stood in the WHERE and was asked once per kind of weather
create or replace function public.clime_fx(p_region text, k text, t timestamptz)
 returns numeric language plpgsql stable as $f$
declare a numeric; b numeric; s text; w text;
begin
  if not public.clime_on() then return 1; end if;
  s := public.season_at(t);
  w := public.weather_at(p_region, t);
  select (x.fx ->> k)::numeric into a from public.seasons x where x.id = s;
  select (x.fx ->> k)::numeric into b from public.weather_kinds x where x.id = w;
  return coalesce(a, 1) * coalesce(b, 1);
end $f$;

-- Prices: an SQL function with a subquery cannot be merged into the query that calls it and is planned again for every
-- single piece in the bag; PL/pgSQL keeps its plan. The sums are the same.
create or replace function public.inv_value(i public.inventory, t public.item_templates)
 returns integer language plpgsql immutable as $f$
declare n int := 0; m numeric;
begin
  if i.bonus is not null and i.bonus <> '{}'::jsonb then
    select count(*) into n from jsonb_object_keys(i.bonus) k
     where (i.temper_bonus is null or i.temper_bonus -> k is distinct from i.bonus -> k)   /* v0364 temper */
       and (i.heart_bonus is null or i.heart_bonus -> k is distinct from i.bonus -> k);
  end if;
  m := case when i.rarity = 'trash' then 0.5
            when i.rarity is null then 1
            else power(1.5, greatest(0, public.rarity_rank(i.rarity) - public.rarity_rank(t.rarity))) end;
  return greatest(1, round(t.value * i.quality_mult * (1 + 0.25 * n) * m * case when i.enchanted then 3 else 1 end))::int;
end $f$;

create or replace function public.junk_pay_plain(i public.inventory, t public.item_templates)
 returns integer language plpgsql immutable as $f$
declare n int := 0;
begin
  if i.maker is not null and t.made_value > 0 then
    if i.bonus is not null and i.bonus <> '{}'::jsonb then
      select count(*) into n from jsonb_object_keys(i.bonus) k
       where (i.temper_bonus is null or i.temper_bonus -> k is distinct from i.bonus -> k)
         and (i.heart_bonus is null or i.heart_bonus -> k is distinct from i.bonus -> k);
    end if;
    return greatest(1, round(t.made_value * i.quality_mult * (1 + 0.25 * n)
        * case when i.rarity = 'trash' and t.rarity <> 'trash' then 0.5
               else power(1.5, greatest(0, public.rarity_rank(coalesce(i.rarity, t.rarity)) - public.rarity_rank(t.rarity))) end
        * case when i.enchanted then 3 else 1 end))::int;
  end if;
  if t.slot in ('mount', 'tome', 'arrows') then return public.inv_value(i, t); end if;
  return greatest(1, round(public.inv_value(i, t) * 0.5))::int;
end $f$;

create or replace function public.junk_pay(i public.inventory, t public.item_templates)
 returns integer language plpgsql stable as $f$
declare o public.item_templates;
begin
  if i.reforged is null then return public.junk_pay_plain(i, t); end if;
  select * into o from public.item_templates x where x.id = i.reforged;
  if o.id is null then o := t; end if;
  return public.junk_pay_plain(i, o);
end $f$;

-- The whole state in one go. A new field is a new line HERE: never wrap this function in another one, and never call an
-- SQL-language function that reads a table for every row of a list (docs/DEVELOPMENT.md, "What a request costs").
create or replace function public.get_my_state_core() returns json
 language plpgsql stable security definer set search_path to 'public' as $f$
declare c public.characters; st record; pfx jsonb; loc public.zones; gear jsonb; r json;
begin
  c := public.my_character();
  if c.id is null then return null; end if;
  select * into st from public.char_stats(c.id);
  select to_jsonb(p) into pfx from public.perk_set(c.id) p;
  select * into loc from public.zones where id = c.location;
  gear := public.gear_info(c.id);
  select row_to_json(x) into r from (select
    row_to_json(c) as character,
    row_to_json(st) as stats,
    pfx as perk_effects,
    public.current_hp(c.id) as hp,
    public.xp_to_next(c.level) as xp_to_next,
    public.perk_points_total(c.level) + c.bonus_perk_points - public.perk_tree_spent(c.id, 'web') as perk_points,
    (select json_object_agg(h.trait, h.worn) from public.character_hides h where h.character_id = c.id) as hides,   /* v0350 */
    public.tune_map(c.id) as tune,   /* v0349 */
    (select h.d from public.hero_deeds h where h.character_id = c.id) as deeds,   /* v0347 */
    coalesce((select json_object_agg(perk_id, rank) from public.character_perks where character_id = c.id), '{}'::json) as perks,
    (select row_to_json(b) from public.battles b where b.character_id = c.id and b.status = 'active') as battle,
    coalesce((select json_object_agg(m.monster_id, json_build_object(
        'fights', m.fights, 'kills', m.kills, 'deaths', m.deaths, 'fled', m.fled,
        'dmg_dealt', m.dmg_dealt, 'dmg_taken', m.dmg_taken, 'crits', m.crits, 'best_hit', m.best_hit,
        'last_win_at', m.last_win_at,
        'auto_style', public.default_auto_style() || coalesce(m.auto_style, '{}'::jsonb)))
      from public.monster_records m where m.character_id = c.id), '{}'::json) as records,
    (select json_build_object('gold', a.gold, 'owed', public.bank_owed(a), 'due', a.loan_due, 'late', a.late is not null)
       from public.bank_accounts a where a.owner_id = c.id and (a.gold > 0 or a.loan is not null)) as bank,   /* v0375 */
    now() as server_time,
    public.role_level() as role_level, public.spec_level() as spec_level, public.class_level() as class_level,
    st.max_mana as max_mana,
    round(st.matk::numeric / greatest(1, st.atk) * (1 + coalesce((gear ->> 'spell_bonus')::numeric, 0)), 3) as magic_power,
    gear as gear,
    public.skill_slots(c.level) as skill_slots,
    public.pages_of(c.id) as written,   /* v0359 */
    coalesce((select json_object_agg(cs.skill_id, cs.equipped) from public.character_skills cs where cs.character_id = c.id), '{}'::json) as my_skills,
    json_build_object('used', public.bag_used(c.id), 'capacity', public.bag_capacity(c.id), 'from_str', st.str / 5) as bag,
    -- salvage: only of what is not worn; curse and curse_lift: only of a curse the hero knows about (null otherwise)
    coalesce((select json_agg(json_build_object(
        'id', i.id, 'equipped', i.equipped, 'equip_slot', i.equip_slot, 'item', row_to_json(t),
        'name', public.inv_name(i, t), 'quality', i.quality, 'quality_mult', i.quality_mult,
        'rarity', coalesce(i.rarity, t.rarity), 'upgrade', i.upgrade,
        'reforged', (select o.name from public.item_templates o where o.id = i.reforged), 'heart', i.heart, 'heart_bonus', i.heart_bonus,
        'temper', i.temper, 'temper_bonus', i.temper_bonus, 'bonus', i.bonus, 'durability', i.durability,
        'max_durability', i.max_durability, 'enchanted', i.enchanted, 'locked', i.locked, 'acquired_at', i.acquired_at,
        'value', public.junk_pay(i, t), 'repair_cost', public.repair_cost(i, t), 'maker', i.maker,
        'salvage', case when not i.equipped then public.dismantle_yield(i, t) end,
        'curse', case when coalesce((i.curse ->> 'known')::boolean, false) then i.curse end,
        'curse_lift', case when coalesce((i.curse ->> 'known')::boolean, false) then public.curse_lift_cost(i.id) end)
        order by i.equipped desc, t.slot, i.id)
      from public.inventory i join public.item_templates t on t.id = i.item_id where i.character_id = c.id), '[]'::json) as inventory,
    coalesce((select json_agg(l order by l.id desc) from
      (select id, kind, body, created_at from public.adventure_log where character_id = c.id order by id desc limit 30) l), '[]'::json) as log,
    coalesce((select json_object_agg(resource_id, qty) from public.character_resources where character_id = c.id), '{}'::json) as resources,
    public.res_cap(c.id) as res_cap,
    coalesce((select json_object_agg(prof_id, xp) from public.character_proficiencies where character_id = c.id), '{}'::json) as profs,
    case when loc.gather is not null then public.gather_info(c.id, loc.gather, loc.gather_tier) end as gather,
    public.current_mana(c.id) as mana,
    public.mana_regen_secs() as mana_regen_secs,
    (select json_build_object('id', t.id, 'name', t.name,
        'speed', greatest(0, t.mount_speed + 0.10 * public.mount_level(i, 'gait')),
        'bag', round(t.capacity * i.quality_mult)::int + 2 * public.mount_level(i, 'bags'),
        'inventory_id', i.id, 'train', i.mount_train, 'barding', 0.10 * public.mount_level(i, 'barding'),
        'costs', json_build_object('gait', public.mount_train_cost(i, 'gait'), 'bags', public.mount_train_cost(i, 'bags'),
                                   'barding', public.mount_train_cost(i, 'barding')))
       from public.inventory i join public.item_templates t on t.id = i.item_id
      where i.character_id = c.id and i.equipped and t.slot = 'mount' limit 1) as mount,
    coalesce((select json_agg(mastery_id order by mastery_id) from public.character_masteries where character_id = c.id), '[]'::json) as masteries,
    public.mastery_slots(c.level) as mastery_slots,
    public.second_spec_level() as second_spec_level,
    public.switch_spec_cost(c.level) as switch_spec_cost,
    json_build_object('skill_pct', public.perk_bonus(c.id, 'skill_pct'), 'spell_pct', public.perk_bonus(c.id, 'spell_pct'),
                      'res_all', public.perk_bonus(c.id, 'res_all')) as amp,
    coalesce((select json_agg(json_build_object('id', a.item_id, 'qty', a.qty) order by t.min_level, t.id)
                from public.character_arrows a join public.item_templates t on t.id = a.item_id
               where a.character_id = c.id and a.qty > 0), '[]'::json) as quiver,
    c.arrow_pick as arrow_pick,
    c.auto_salvage as auto_salvage,
    json_build_object('atk_pct', round(public.prof_combat_bonus(c.id, 'atk_pct'), 4),
                      'spell_pct', round(public.prof_combat_bonus(c.id, 'spell_pct'), 4),
                      'def_pct', round(public.prof_combat_bonus(c.id, 'def_pct'), 4)) as prof_combat,
    public.res_cap_parts(c.id) as res_cap_parts,
    (select id from public.pvp_fights where status = 'active' and live and c.id = any(side_a || side_b) order by id desc limit 1) as pvp_id,
    c.pvp_rating as pvp_rating,
    public.combat_extra(c.id) || jsonb_build_object('crit_mult', 2 + coalesce((pfx ->> 'crit_dmg')::numeric, 0),
                                                    'auto_speed', coalesce((pfx ->> 'hunt_speed')::numeric, 0)) as sheet,
    coalesce((select json_object_agg(training_id, rank) from public.character_trainings where character_id = c.id), '{}'::json) as trainings,
    public.clime_state(c.id) as clime,   /* v0271 night, weather, seasons */
    public.my_relics(c.id) as relics,   /* v0211 keepsakes, border writs */
    coalesce((select json_object_agg(w.side, w.until) from public.border_writs w where w.character_id = c.id and w.until > now()), '{}'::json) as border_writs,
    public.border_fee(c.level) as border_fee,
    public.branch_points_total(c.level) - public.perk_tree_spent(c.id, 'branch') as branch_points,
    public.branch_points_total(c.level) as branch_total,
    public.answer_of(c.id) as answer,   /* v0346 */
    public.web_start_of(c) as web_start,
    public.node_refund_cost(c) as node_refund_cost,
    c.free_respec_until as free_respec_until,
    public.skill_sockets(c.level) as sockets,
    public.sigils_owned(c.id) as sigils_owned,
    coalesce((select json_object_agg(cs.skill_id, cs.sigils) from public.character_skills cs
               where cs.character_id = c.id and cardinality(cs.sigils) > 0), '{}'::json) as skill_sigils,
    coalesce((select json_object_agg(side, rep) from public.character_reputation where character_id = c.id), '{}'::json) as reps
  ) x;
  return r;
end $f$;

create or replace function public.get_my_state() returns json
 language plpgsql stable security definer set search_path to 'public' as $f$
declare r json;
begin
  if current_setting('tv.cs_on', true) = '1' then return public.get_my_state_core(); end if;
  -- the stat sheet and the bonuses are remembered while the state is put together
  perform set_config('tv.cs_on', '1', true);
  perform public.stats_forget();
  r := public.get_my_state_core();
  perform set_config('tv.cs_on', '0', true);
  perform public.stats_forget();
  return r;
end $f$;
revoke all on function public.get_my_state_core() from public, anon, authenticated;

drop function if exists public.get_my_state_v0305();
drop function if exists public.get_my_state_v02218();
drop function if exists public.get_my_state_v0185();
drop function if exists public.get_my_state_v0158();
drop function if exists public.get_my_state_v0149();
drop function if exists public.get_my_state_v0145();
drop function if exists public.get_my_state_v0144();
drop function if exists public.get_my_state_v0110();
drop function if exists public.get_my_state_v099();
drop function if exists public.get_my_state_v096();
drop function if exists public.get_my_state_v087();

-- One stat sheet per sync: night_watch() worked one out and the state worked it out again. The sheet of the watch is kept
-- when neither the watch nor the sync changed the hero; anything that was due starts from a clean page as before.
create or replace function public.sync_core() returns json
 language plpgsql security definer set search_path to 'public' as $f$
declare c public.characters; c2 public.characters; r json;
begin
  c := public.my_character();
  if c.id is null then return public.sync_core_v0166(); end if;
  if c.group_auto is not null then perform public.party_auto_look(c.group_auto); end if;
  -- one request of a hero after another: what is read below stays true until the answer is written
  select * into c from public.characters where id = c.id for no key update;
  perform public.stats_keep(true);
  perform public.night_watch(c.id);   /* v0271 */
  select * into c2 from public.characters where id = c.id;
  c2.watch_at := c.watch_at;
  if c2 is distinct from c then perform public.stats_forget(); end if;
  r := public.sync_core_v0166();
  perform public.stats_keep(false);
  return r;
end $f$;

select pg_temp.patch('public.sync_core_v0166()', $a$ambushes int := 0; max_hp int;$a$,
  $b$ambushes int := 0; max_hp int;
  idle boolean := false; sheet text := case when current_setting('tv.cs_on', true) = '1' then current_setting('tv.cs_gen', true) end;   /* v0397 */$b$);
select pg_temp.patch('public.sync_core_v0166()', $a$
    else
      exit;
    end if;
  end loop;$a$, $b$
    else
      if i = 1 and sheet is not null then   /* v0397: nothing was due, so the sheet of the night watch still stands */
        idle := true; perform set_config('tv.cs_gen', sheet, true);
      end if;
      exit;
    end if;
  end loop;$b$);
select pg_temp.patch('public.sync_core_v0166()', $a$  perform set_config('tv.cs_on', '0', true);
  if fights > 0 then$a$, $b$  if not idle then perform set_config('tv.cs_on', '0', true); end if;   /* v0397 */
  if fights > 0 then$b$);

-- The lots of the Junk Dealer are settled by the minute job and when somebody looks at them, not in every sync of everybody.
select pg_temp.patch('public.sync()', 'return public.sync_v0149();', 'return public.sync_v0123();');
drop function if exists public.sync_v0149();

-- A fight begins with one stat sheet, not two.
select pg_temp.patch('public.start_fight(text)', $a$  if public.current_hp(c.id) < 1 then$a$,
  $b$  perform public.stats_keep(true);   /* v0397: from the first look at the sheet */
  if public.current_hp(c.id) < 1 then$b$);
select pg_temp.patch('public.start_fight(text)', $a$action_ends_at = null where id = c.id;
  perform public.stats_keep(true);
  b := public.battle_new$a$, $b$action_ends_at = null where id = c.id;
  b := public.battle_new$b$);

-- The ten numbers of the sky asked for the season and the weather ten times.
create or replace function public.clime_fx_all(p_region text, ks text[], t timestamptz)
 returns jsonb language plpgsql stable as $f$
declare a jsonb; b jsonb; s text; w text;
begin
  if public.clime_on() then
    s := public.season_at(t);
    w := public.weather_at(p_region, t);
    select x.fx into a from public.seasons x where x.id = s;
    select x.fx into b from public.weather_kinds x where x.id = w;
  end if;
  return (select coalesce(jsonb_object_agg(k, coalesce((a ->> k)::numeric, 1) * coalesce((b ->> k)::numeric, 1)), '{}'::jsonb) from unnest(ks) k);
end $f$;
revoke all on function public.clime_fx_all(text, text[], timestamptz) from public, anon, authenticated;
select pg_temp.patch('public.clime_state(uuid)', $a$  fx := '{}'::jsonb;
  foreach k in array array['travel', 'gloom', 'ambush', 'hunt', 'xp', 'y_herbs', 'y_forest', 'y_mine', 'y_water', 'y_food'] loop
    fx := fx || jsonb_build_object(k, case when z.dungeon is null then public.clime_fx(r.id, k, now()) else 1 end);
  end loop;$a$, $b$  fx := case when z.dungeon is null then public.clime_fx_all(r.id, array['travel', 'gloom', 'ambush', 'hunt', 'xp', 'y_herbs', 'y_forest', 'y_mine', 'y_water', 'y_food'], now())   /* v0397 */
             else '{"travel": 1, "gloom": 1, "ambush": 1, "hunt": 1, "xp": 1, "y_herbs": 1, "y_forest": 1, "y_mine": 1, "y_water": 1, "y_food": 1}'::jsonb end;$b$);

-- ------------------------------------------------------------------------------------------------
-- 2. The heartbeat
-- ------------------------------------------------------------------------------------------------

create or replace function pg_temp.swap(src text, a text, b text) returns text language plpgsql as $$
begin
  if position(a in src) = 0 then raise exception 'swap: not found: %', a; end if;
  return replace(src, a, b);
end $$;

-- "Has the dark felled this hero" takes a whole stat sheet. The heartbeat asks it once a minute; sync() still asks every time.
do $$
declare src text;
begin
  if to_regprocedure('public.night_watch(uuid)') is null then return; end if;   -- done before (re-run)
  src := pg_get_functiondef('public.night_watch(uuid)'::regprocedure);
  src := pg_temp.swap(src, 'public.night_watch(cid uuid)', 'public.night_watch(cid uuid, p_light boolean default false)');
  src := pg_temp.swap(src, 'secs numeric; away boolean;', 'secs numeric; away boolean; due boolean;');
  src := pg_temp.swap(src, $a$  if c.watch_at is null or now() - c.watch_at > interval '1 minute' then$a$,
                           $b$  due := c.watch_at is null or now() - c.watch_at > interval '1 minute';   /* v0397 */
  if due then$b$);
  src := pg_temp.swap(src, $a$  if g > 0 and coalesce(c.action, '') in ('', 'hunt', 'gather')$a$,
                           $b$  if (due or not p_light) and g > 0 and coalesce(c.action, '') in ('', 'hunt', 'gather')$b$);
  execute src;
  drop function public.night_watch(uuid);
end $$;
revoke all on function public.night_watch(uuid, boolean) from public, anon, authenticated;
select pg_temp.patch('public.pulse()', 'perform public.night_watch(c.id);', 'perform public.night_watch(c.id, true);   /* v0397 */');

-- "Your last fights" read every duel ever fought, for everybody, at every heartbeat.
create index if not exists pvp_fights_who on public.pvp_fights using gin ((side_a || side_b)) with (fastupdate = off) where status = 'done';

-- Who is here: one pass instead of a dozen questions per hero, and at most 60 of them (your party and guild first, then by
-- level); here_n says how many there really are. seen_at is written every 45 seconds, not at every heartbeat: whoever is
-- away is told from it after three minutes at the earliest.
create or replace function public.nearby() returns jsonb
 language plpgsql security definer set search_path to 'public' as $f$
declare c public.characters := public.my_character(); g uuid; rk text; pid bigint; war boolean; here jsonb; n int;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  if c.seen_at is null or c.seen_at < now() - interval '45 seconds' then update public.characters set seen_at = now() where id = c.id; end if;
  select guild_id, rank into g, rk from public.guild_members where character_id = c.id;
  pid := public.party_of(c.id);
  war := g is not null and exists (select 1 from public.guild_wars where status = 'open');
  select count(*) into n from public.characters o
   where o.location = c.location and o.id <> c.id and o.seen_at > now() - public.nearby_window() and coalesce(o.action, '') <> 'travel';
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', o.id, 'name', o.name, 'level', o.level, 'class', o.class, 'subclass', o.subclass, 'action', o.action, 'spot', o.city_spot,
      'guild', o.tag, 'guild_name', o.gname, 'guild_id', o.gid, 'guild_color', o.color,
      'party', o.party_id is not null and (select count(*) from public.party_members m where m.party_id = o.party_id) > 1,
      'same_party', coalesce(o.party_id = pid, false),
      'pvp_wins', o.pvp_wins, 'pvp_losses', o.pvp_losses,
      'side', o.side, 'bounty', o.pvp_bounty, 'safe_until', case when o.pvp_safe_until > now() then o.pvp_safe_until end,
      'wanted', coalesce(o.wanted_until > now(), false), 'escort', coalesce(o.escort_until > now(), false),
      'war', case when war and o.gid <> g then public.war_foes(c.id, o.id) else false end,
      'loaded', coalesce((select sum(cr.qty) from public.character_resources cr join public.resources r on r.id = cr.resource_id
                           where cr.character_id = o.id and r.kind = 'cargo'), 0) > public.trade_load_limit(),
      'hit_again', (select max(f.created_at) from public.pvp_fights f where f.open and f.challenger = c.id and f.target = o.id
                       and f.created_at > now() - public.pvp_attack_cd()) + public.pvp_attack_cd()) order by o.level desc, o.name), '[]'::jsonb) into here
    from (select x.id, x.name, x.level, x.class, x.subclass, x.action, x.city_spot, x.pvp_wins, x.pvp_losses, x.side, x.pvp_bounty,
                 x.pvp_safe_until, x.wanted_until, x.escort_until, gg.tag, gg.name as gname, gg.id as gid, gg.color, pm.party_id
            from public.characters x
            left join public.guild_members gm on gm.character_id = x.id
            left join public.guilds gg on gg.id = gm.guild_id
            left join public.party_members pm on pm.character_id = x.id
           where x.location = c.location and x.id <> c.id and x.seen_at > now() - public.nearby_window() and coalesce(x.action, '') <> 'travel'
           order by coalesce(pm.party_id = pid, false) desc, coalesce(gm.guild_id = g, false) desc, x.level desc, x.name
           limit 60) o;
  return jsonb_build_object('here', here, 'here_n', n,
    'guild_invites', (select coalesce(jsonb_agg(jsonb_build_object('guild_id', i.guild_id, 'name', gg.name, 'tag', gg.tag,
        'by', ch.name, 'at', i.created_at) order by i.created_at desc), '[]'::jsonb)
      from public.guild_invites i join public.guilds gg on gg.id = i.guild_id join public.characters ch on ch.id = i.invited_by
      where i.character_id = c.id and i.created_at > now() - interval '1 day'),
    'can_invite_guild', coalesce(rk in ('leader', 'officer'), false),
    'challenges', public.pvp_pending_json(c.id),
    'recent', (with mine as materialized (select p.id from public.pvp_fights p where p.status = 'done' and (p.side_a || p.side_b) @> array[c.id])
      select coalesce(jsonb_agg(public.pvp_json(p) order by p.id desc), '[]'::jsonb)
        from public.pvp_fights p where p.id in (select id from mine order by id desc limit 5)),
    'help', public.help_calls(),
    'live', public.pvp_here(c.id),
    'rating', c.pvp_rating,
    'pvp', jsonb_build_object('area', public.pvp_area(c.location), 'ranked', public.pvp_ranked_at(c.location),
      'side', c.side, 'safe_until', case when c.pvp_safe_until > now() then c.pvp_safe_until end, 'bounty', c.pvp_bounty,
      'wanted_until', case when c.wanted_until > now() then c.wanted_until end,
      'level_gap', public.pvp_level_gap(), 'gank_gap', public.pvp_gank_gap()));
end $f$;
drop function if exists public.nearby_v0204();
drop function if exists public.nearby_v0149();
drop function if exists public.nearby_v0127();

-- ------------------------------------------------------------------------------------------------
-- 3. Work in the background: every part, every group, lot, account and front for itself
-- ------------------------------------------------------------------------------------------------

create table if not exists public.tick_log (
  part text primary key, ran_at timestamptz not null, ms int not null default 0,
  ok_at timestamptz, fails int not null default 0, last_error text, failed_at timestamptz);
alter table public.tick_log enable row level security;
revoke all on public.tick_log from public, anon, authenticated;

-- One thing of many went wrong (a lot, an account, a group): it is noted and the others go on. tick_try() picks the note up.
create or replace function public.tick_fail(p_what text, p_error text) returns void
 language plpgsql security definer set search_path to 'public' as $f$
begin
  raise warning '%: %', p_what, p_error;
  if coalesce(current_setting('tv.tick_err', true), '') = '' then perform set_config('tv.tick_err', left(p_what || ': ' || p_error, 500), true); end if;
end $f$;

-- Runs one piece of work so that a failure undoes only this piece. Returns what went wrong, or null.
create or replace function public.tick_try(p_sql text) returns text
 language plpgsql security definer set search_path to 'public' as $f$
declare e text;
begin
  perform set_config('tv.tick_err', '', true);
  begin
    execute p_sql;
  exception when others then
    e := left(sqlstate || ' ' || sqlerrm, 500);
    raise warning 'tick (%): %', p_sql, e;
  end;
  e := coalesce(e, nullif(current_setting('tv.tick_err', true), ''));
  perform set_config('tv.tick_err', '', true);
  return e;
end $f$;

create or replace function public.tick_note(p_part text, p_since timestamptz, p_error text) returns void
 language plpgsql security definer set search_path to 'public' as $f$
declare t timestamptz := clock_timestamp(); took int := least(2000000000, round(extract(epoch from clock_timestamp() - p_since) * 1000))::int;
begin
  insert into public.tick_log as l (part, ran_at, ms, ok_at, fails, last_error, failed_at)
  values (p_part, t, took, case when p_error is null then t end, (p_error is not null)::int, p_error, case when p_error is not null then t end)
  on conflict (part) do update set ran_at = excluded.ran_at, ms = excluded.ms, ok_at = coalesce(excluded.ok_at, l.ok_at),
    fails = case when p_error is null then 0 else l.fails + 1 end,
    last_error = coalesce(excluded.last_error, l.last_error), failed_at = coalesce(excluded.failed_at, l.failed_at);
end $f$;

-- What cron calls for a job of its own (trade, fronts), and what the minute is made of.
create or replace function public.tick_part(p_part text, p_sql text) returns boolean
 language plpgsql security definer set search_path to 'public' as $f$
declare t timestamptz := clock_timestamp(); e text;
begin
  e := public.tick_try(p_sql);
  perform public.tick_note(p_part, t, e);
  return e is null;
end $f$;

-- The parts of the minute, in order. Groups in Auto-Battle are not here: they are the long part and come last.
create or replace function public.tick_parts() returns text[] language sql immutable set search_path to 'public' as $f$
  select array[['bank', 'select public.bank_tick()'], ['junk', 'select public.junk_settle()'], ['pvp', 'select public.pvp_settle_all()'],
               ['siege', 'select public.siege_tick()'], ['wars', 'select public.war_settle()'], ['city', 'select public.city_builds_settle()'],
               ['leviathan', 'select public.leviathan_tick()'], ['fights', 'select public.party_fights_sweep()'],
               ['weather', 'select public.weather_fill()'], ['sweep', 'select public.minute_sweep()']]
$f$;

create or replace function public.minute_sweep() returns void
 language plpgsql security definer set search_path to 'public' as $f$
begin
  delete from public.play_done where at < now() - make_interval(mins => coalesce(public.net_tune('idem_minutes'), 15)::int + 5);
  delete from public.play_state where win < now() - interval '2 days';
  perform public.play_gucs_refresh();
  if extract(minute from now())::int = 0 and to_regclass('cron.job_run_details') is not null then
    execute 'delete from cron.job_run_details where end_time < now() - interval ''2 days''';
  end if;
end $f$;

-- The minute (cron, "tv-minute"). A procedure, so that it can save after every part and after every group: up to v0.39.6 it was
-- one transaction, all heroes of all groups stayed locked until the last group was done (their own requests ran into the time
-- limit), and one group that failed undid the fights of all the others, every minute again.
-- No SECURITY DEFINER and no SET here: with either of them a procedure may not commit.
create or replace procedure public.minute_run() language plpgsql as $p$
declare t0 timestamptz := clock_timestamp(); t timestamptz; p text[]; rid bigint; seen bigint[] := '{}'; e text; bad text;
begin
  foreach p slice 1 in array public.tick_parts() loop
    perform public.tick_part(p[1], p[2]);
    commit;
  end loop;
  if not exists (select 1 from public.tick_log where part = 'retention' and ran_at > now() - interval '55 minutes') then
    perform public.tick_part('retention', 'select public.retention_sweep()');
    commit;
  end if;
  t := clock_timestamp();
  loop
    select a.id into rid from public.party_autos a where a.status = 'active' and a.next_at <= now() and a.id <> all (seen) order by a.next_at limit 1;
    exit when rid is null or clock_timestamp() - t0 > interval '40 seconds';
    seen := seen || rid;
    e := public.tick_try(format('select public.party_auto_run(%s, false)', rid));
    bad := coalesce(bad, 'group ' || rid || ': ' || e);
    commit;
  end loop;
  perform public.tick_note('groups', t, bad);
  perform public.tick_note('minute', t0, null);
  commit;
end $p$;

-- The same minute in one transaction, for tests and by hand.
create or replace function public.minute_tick() returns void
 language plpgsql security definer set search_path to 'public' as $f$
declare t0 timestamptz := clock_timestamp(); p text[];
begin
  foreach p slice 1 in array public.tick_parts() || array[['groups', 'select public.party_auto_tick()']] loop
    perform public.tick_part(p[1], p[2]);
  end loop;
  perform public.tick_note('minute', t0, null);
end $f$;

do $$
declare f text;
begin
  foreach f in array array['function public.tick_fail(text, text)', 'function public.tick_try(text)', 'function public.tick_note(text, timestamptz, text)',
      'function public.tick_part(text, text)', 'function public.tick_parts()', 'function public.minute_sweep()', 'procedure public.minute_run()', 'function public.minute_tick()'] loop
    execute format('revoke all on %s from public, anon, authenticated', f);
  end loop;
end $$;

-- One failing group, lot, account, building, war or front no longer undoes the others.
select pg_temp.patch('public.party_auto_tick()', $a$    perform public.party_auto_run(x.id, false);$a$,
  $b$    begin   /* v0397 */
      perform public.party_auto_run(x.id, false);
    exception when others then perform public.tick_fail('group ' || x.id, sqlerrm); end;$b$);
select pg_temp.patch('public.bank_tick()', 'if found then perform public.bank_settle(x); end if;',
  $b$if found then
      begin perform public.bank_settle(x);   /* v0397 */
      exception when others then perform public.tick_fail('account ' || x, sqlerrm); end;
    end if;$b$);
select pg_temp.patch('public.city_builds_settle()', $a$    perform public.city_build_finish(b);
    n := n + 1;$a$, $b$    begin   /* v0397 */
      perform public.city_build_finish(b);
      n := n + 1;
    exception when others then perform public.tick_fail('building ' || b.settlement_id || ' ' || b.facility, sqlerrm); end;$b$);
select pg_temp.patch('public.siege_tick()', $a$raise warning 'siege_tick %: %', s.id, sqlerrm;$a$, $b$perform public.tick_fail('siege ' || s.id, sqlerrm);$b$);
select pg_temp.patch('public.pvp_settle_all()', $a$raise warning 'pvp_settle %: %', r.id, sqlerrm;$a$, $b$perform public.tick_fail('duel ' || r.id, sqlerrm);$b$);
select pg_temp.patch('public.kingdom_settle()', $a$raise warning 'crown_settle: %', sqlerrm;$a$, $b$perform public.tick_fail('crown_settle', sqlerrm);$b$);

-- A loop whose body gets a block of its own: both ends in one step.
create or replace function pg_temp.wrap(fn regprocedure, a1 text, a2 text, what text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn); b1 text := a1 || E'\n    begin   /* v0397: each for itself */';
  b2 text := a2 || E'\n    exception when others then perform public.tick_fail(' || what || ', sqlerrm); end;';
begin
  if position(b2 in src) > 0 then return; end if;    -- already done (re-run)
  if position(a1 || E'\n' in src) = 0 then raise exception 'wrap: % does not contain %', fn, a1; end if;
  if position(a2 || E'\n' in src) = 0 then raise exception 'wrap: % does not contain %', fn, a2; end if;
  execute replace(replace(src, a1 || E'\n', b1 || E'\n'), a2 || E'\n', b2 || E'\n');
end $$;
select pg_temp.wrap('public.junk_settle()', 'order by ends_at for update skip locked loop', '    n := n + 1;',
  $w$'lot ' || s.city || ' ' || s.hour || ' ' || s.slot$w$);
select pg_temp.wrap('public.kingdom_settle()', $a$where status = 'coronation' order by id for update skip locked loop$a$, $a$      perform public.kingdom_crown(f);
    end if;$a$, $w$'founding ' || f.id$w$);
select pg_temp.wrap('public.crown_settle()', $a$where kind = 'crown' order by sort for update skip locked loop$a$, '    perform public.crown_fronts(s.id);', $w$'crown ' || s.id$w$);
select pg_temp.wrap('public.war_settle()', $a$where status = 'mobilising' and opens_at <= now() for update skip locked loop$a$,
  $a$    perform public.system_chat(format('War! %s [%s] and %s [%s] are now at war.', ga.name, ga.tag, gd.name, gd.tag));$a$, $w$'war ' || w.id$w$);
select pg_temp.wrap('public.war_settle()', $a$where status = 'open' for update skip locked loop$a$,
  $a$      perform public.guild_note(w.attacker, format('War upkeep paid: %s gold from the treasury.', up));
    end loop;$a$, $w$'war ' || w.id$w$);
select pg_temp.wrap('public.war_tick()', 'order by sort for update loop', $a$        update public.war_fronts set meter = case when m > 0 then 99 else -99 end where id = f.id;
      end if;
    end if;$a$, $w$'front ' || f.id$w$);

-- ------------------------------------------------------------------------------------------------
-- 4. Old rows
-- ------------------------------------------------------------------------------------------------

-- Goes over the tables that only ever grew, once an hour, at most p_max rows of each. What a player or an admin can still see
-- stays: the game shows the last 15 fights, 5 Auto-Battle summaries, 5 duels (a finished live one can be looked at again),
-- own auctions for 3 days, trades (admin) for 3 days. Nothing here holds an item, gold or a parcel.
create or replace function public.retention_sweep(p_max int default 2000) returns jsonb
 language plpgsql security definer set search_path to 'public' as $f$
declare o jsonb := '{}'; n int; x text[];
begin
  foreach x slice 1 in array array[
    ['trades', $q$delete from public.trades where id in (select id from public.trades where status <> 'open' and closed_at < now() - interval '3 days' limit $1)$q$],
    -- challenges that came to nothing
    ['challenges', $q$delete from public.pvp_fights where id in (select id from public.pvp_fights where (status in ('declined', 'cancelled', 'expired') or (status = 'pending' and not live)) and created_at < now() - interval '1 day' limit $1)$q$],
    -- finished duels: the last five of everybody in it stay, and the last five one-against-one (they put a hero on the ladder)
    ['duels', $q$delete from public.pvp_fights where id in (select f.id from (
        select p.id, max(p.created_at) at, min(least(p.rn, p.rn1)) best from (
          select d.id, d.created_at, row_number() over (partition by u order by d.id desc) rn,
                 case when d.live and d.kind = '1v1' then row_number() over (partition by u, d.live and d.kind = '1v1' order by d.id desc) end rn1
            from public.pvp_fights d cross join lateral unnest(d.side_a || d.side_b) u where d.status = 'done') p group by p.id) f
        where f.best > 5 and f.at < now() - interval '14 days' limit $1)$q$],
    ['auctions', $q$delete from public.auction_listings where id in (select id from public.auction_listings where status <> 'open' and closed_at < now() - interval '14 days' limit $1)$q$],
    ['materials', $q$delete from public.resource_listings where id in (select id from public.resource_listings where status <> 'open' and closed_at < now() - interval '14 days' limit $1)$q$],
    ['auto_sessions', $q$delete from public.auto_sessions where id in (select y.id from (
        select s.id, s.ended_at, row_number() over (partition by s.character_id order by s.id desc) rn from public.auto_sessions s) y
        where y.rn > 5 and y.ended_at < now() - interval '3 days' limit $1)$q$],
    -- what a running session keeps to work out many fights at once is of no use after it
    ['auto_samples', $q$update public.auto_sessions set sample = '[]', sample_ctx = '{}' where id in (select id from public.auto_sessions where ended_at < now() - interval '1 hour' and sample <> '[]' limit $1)$q$],
    ['groups', $q$delete from public.party_autos where id in (select id from public.party_autos where status = 'ended' and ended_at < now() - interval '3 days' limit $1)$q$],
    ['battles', $q$delete from public.battles where id in (select y.id from (
        select b.id, coalesce(b.ended_at, b.started_at) at, row_number() over (partition by b.character_id order by b.id desc) rn from public.battles b where b.status <> 'active') y
        where y.at < now() - interval '14 days' or (y.rn > 15 and y.at < now() - interval '2 days') limit $1)$q$],
    -- letters thrown away by the reader; a parcel only when it was collected
    ['letters', $q$delete from public.mail where id in (select id from public.mail where hidden_to and arrives_at < now() - interval '2 days' and sent_at < now() - interval '2 days'
        and (collected_at is not null or (post is null and gold = 0 and items = '[]' and res = '{}')) limit $1)$q$],
    ['contracts', $q$delete from public.merchant_contracts where id in (select id from public.merchant_contracts where expires_at < now() - interval '30 days' and day < current_date - 30 limit $1)$q$],
    ['orders', $q$delete from public.guild_orders where id in (select id from public.guild_orders where status <> 'open' and closed_at < now() - interval '30 days' limit $1)$q$]
  ] loop
    begin
      execute x[2] using p_max;
      get diagnostics n = row_count;
      if n > 0 then o := o || jsonb_build_object(x[1], n); end if;
    exception when others then perform public.tick_fail('rows ' || x[1], sqlerrm); end;
  end loop;
  begin
    n := public.content_changes_fold();
    if n > 0 then o := o || jsonb_build_object('content_changes', n); end if;
  exception when others then perform public.tick_fail('content_changes', sqlerrm); end;
  return o;
end $f$;
revoke all on function public.retention_sweep(int) from public, anon, authenticated;

-- A hero kept the last 30 fights (3 KB and more each); the journal shows 15.
select pg_temp.patch('public.battle_conclude(public.battles)', 'where character_id = c.id order by id desc limit 30)', 'where character_id = c.id order by id desc limit 15)');

-- Keys that point at rows which are deleted often, or are asked for at every heartbeat, and had no index
create index if not exists trades_a on public.trades (a);
create index if not exists trades_b on public.trades (b);
create index if not exists battles_settlement on public.battles (settlement_id) where settlement_id is not null;
create index if not exists party_fights_party on public.party_fights (party_id) where party_id is not null;
create index if not exists party_invites_hero on public.party_invites (character_id);
create index if not exists guild_invites_hero on public.guild_invites (character_id);
create index if not exists characters_camp_sit on public.characters (camp_sit) where camp_sit is not null;

-- ------------------------------------------------------------------------------------------------
-- 5. The weather over the lands
-- ------------------------------------------------------------------------------------------------

-- clime_map() worked out the weather of a thousand lands for everybody who opened the map. It changes every three hours (each
-- group of lands at its own time), so it is written down once; a land whose row is not the one of this block and season is
-- worked out on the spot, so the map is right with an empty table too.
create table if not exists public.weather_now (region text primary key, block bigint not null, season text not null, kind text not null);
alter table public.weather_now enable row level security;
revoke all on public.weather_now from public, anon, authenticated;

create or replace function public.weather_fill() returns integer
 language plpgsql security definer set search_path to 'public' as $f$
declare s text := public.season_at(now()); n int;
begin
  if not public.clime_on() then return 0; end if;
  insert into public.weather_now as w (region, block, season, kind)
  select r.id, public.weather_block(r.wcell, now()), s, public.weather_at(r.id, now())
    from public.regions r
   where r.open and not r.water
     and not exists (select 1 from public.weather_now x where x.region = r.id and x.season = s and x.block = public.weather_block(r.wcell, now()))
  on conflict (region) do update set block = excluded.block, season = excluded.season, kind = excluded.kind;
  get diagnostics n = row_count;
  return n;
end $f$;
revoke all on function public.weather_fill() from public, anon, authenticated;

-- When the rules of the weather change, what was written down is not true any more.
create or replace function public.weather_forget() returns trigger
 language plpgsql security definer set search_path to 'public' as $f$
begin
  delete from public.weather_now where true;
  return null;
end $f$;
revoke all on function public.weather_forget() from public, anon, authenticated;
drop trigger if exists weather_forget on public.weather_kinds;
create trigger weather_forget after insert or update or delete or truncate on public.weather_kinds for each statement execute function public.weather_forget();
drop trigger if exists weather_forget on public.regions;
create trigger weather_forget after update of terrain, wcell on public.regions for each statement execute function public.weather_forget();
drop trigger if exists weather_forget on public.rng_keys;
create trigger weather_forget after insert or update or delete on public.rng_keys for each statement execute function public.weather_forget();

select pg_temp.patch('public.clime_map()', $a$from (select r.id, public.weather_at(r.id, now()) as w
                                   from public.regions r where r.open and not r.water) q$a$,
  $b$from (select r.id, coalesce(n.kind, public.weather_at(r.id, now())) as w   /* v0397: written down by weather_fill() */
                                   from public.regions r
                                   left join public.weather_now n on n.region = r.id and n.season = (select public.season_at(now())) and n.block = public.weather_block(r.wcell, now())
                                  where r.open and not r.water and (select public.clime_on())) q$b$);
revoke all on function public.clime_map() from public, anon;
grant execute on function public.clime_map() to authenticated;
select public.weather_fill();

-- ------------------------------------------------------------------------------------------------
-- 6. Smaller things
-- ------------------------------------------------------------------------------------------------

-- Two guilds that joined at the same moment (the founders) stood in the list in a random order.
select pg_temp.patch('public.diplo_state()', $a$'leaving_at', am.leaving_at) order by am.joined_at)$a$,
  $b$'leaving_at', am.leaving_at) order by am.joined_at, (am.guild_id = a.founder) desc, x.name)$b$);

-- For the admin panel: when the background work last ran, what fails, and how big the database is.
create or replace function public.admin_health() returns jsonb
 language plpgsql stable security definer set search_path to 'public' as $f$
begin
  perform public.admin_check();
  return jsonb_build_object(
    'now', now(),
    'size', pg_database_size(current_database()),
    'size_warn', 350 * 1024 * 1024::bigint,
    'parts', coalesce((select jsonb_agg(jsonb_build_object('part', l.part, 'ran_at', l.ran_at, 'ms', l.ms, 'ok_at', l.ok_at, 'fails', l.fails,
        'error', case when l.fails > 0 then l.last_error end, 'failed_at', l.failed_at,
        'late', l.ran_at < now() - case l.part when 'fronts' then interval '7 hours' when 'trade' then interval '130 minutes'
                                               when 'retention' then interval '130 minutes' else interval '5 minutes' end) order by l.part)
      from public.tick_log l), '[]'::jsonb),
    'big', (select jsonb_agg(jsonb_build_object('table', t.relname, 'bytes', t.bytes) order by t.bytes desc)
              from (select s.relname, pg_total_relation_size(s.relid) bytes from pg_stat_user_tables s where s.schemaname in ('public', 'auth', 'cron')
                     order by 2 desc limit 5) t));
end $f$;
revoke all on function public.admin_health() from public, anon;
grant execute on function public.admin_health() to authenticated;

-- ------------------------------------------------------------------------------------------------
-- 7. The clock: the jobs of cron call the new things
-- ------------------------------------------------------------------------------------------------

-- Without pg_cron (a local database) there is nothing to do. If the jobs cannot be changed the old ones go on: minute_tick(),
-- trade_tick() and war_tick() still do their work, only without the savings of part 3.
do $$
declare j text[];
begin
  if not exists (select 1 from pg_extension where extname = 'pg_cron') then return; end if;
  foreach j slice 1 in array array[['tv-minute', '* * * * *', 'call public.minute_run()'],
      ['tv-trade-tick', '7 * * * *', $c$select public.tick_part('trade', 'select public.trade_tick()')$c$],
      ['tv-war-tick', '0 */6 * * *', $c$select public.tick_part('fronts', 'select public.war_tick()')$c$]] loop
    perform cron.unschedule(jobid) from cron.job where jobname = j[1];
    perform cron.schedule(j[1], j[2], j[3]);
  end loop;
exception when others then
  raise warning 'THE CRON JOBS WERE NOT CHANGED (%). Run by hand: select cron.schedule(''tv-minute'', ''* * * * *'', ''call public.minute_run()'');', sqlerrm;
end $$;

-- ---- Ukrainian (written by scripts/l10n0305/gen.mjs) ----
-- Interface, patch notes and journal lines (14)
with t(k, uk, src) as (values
  ('and {0} more', 'і ще {0}', 'and {0} more'),
  ('Background work', 'Робота у тлі', 'Background work'),
  ('⚠ The background work has not run yet. Is the job tv-minute there?', '⚠ Робота у тлі ще не запускалася. Чи є завдання tv-minute?', '⚠ The background work has not run yet. Is the job tv-minute there?'),
  ('{0} Last run {1} ago, it took {2} s.', '{0} Останній запуск {1} тому, тривав {2} с.', '{0} Last run {1} ago, it took {2} s.'),
  ('⚠ {0}: last run {1} ago.', '⚠ {0}: останній запуск {1} тому.', '⚠ {0}: last run {1} ago.'),
  ('⚠ {0}: failed {1}× in a row.', '⚠ {0}: помилка {1}× поспіль.', '⚠ {0}: failed {1}× in a row.'),
  (', more than {0}. The free plan stops at 500 MB.', ', а це більше за {0}. На безкоштовному тарифі межа 500 МБ.', ', more than {0}. The free plan stops at 500 MB.'),
  ('{0} The database holds {1}{2}', '{0} База даних займає {1}{2}', '{0} The database holds {1}{2}'),
  ('The background job for Junk auctions is not installed: ended auctions settle when someone opens the Junk Dealer.', 'Фонове завдання для аукціонів Лахмітника не встановлене: завершені аукціони закриваються, коли хтось відкриває Лахмітника.', 'The background job for Junk auctions is not installed: ended auctions settle when someone opens the Junk Dealer.'),
  ('Lighter Days', 'Легші дні', 'Lighter Days'),
  ('The game answers faster. Every tap costs the server about a quarter of what it did for an experienced hero, and less than half for a new one, so there is less waiting when many heroes play at once.', 'Гра відповідає швидше. Кожен ваш дотик тепер обходиться серверу приблизно вчетверо дешевше для досвідченого героя й більш ніж удвічі дешевше для новачка, тож коли грає багато героїв, чекати доводиться менше.', 'The game answers faster. Every tap costs the server about a quarter of what it did for an experienced hero, and less than half for a new one, so there is less waiting when many heroes play at once.'),
  ('Groups in Auto-Battle no longer hold each other up: each group fights and is saved by itself, and a trouble in one no longer undoes the fights of the others.', 'Загони в груповому автобої більше не затримують один одного: кожен б''ється і зберігається сам, а негаразди в одному не скасовують боїв решти.', 'Groups in Auto-Battle no longer hold each other up: each group fights and is saved by itself, and a trouble in one no longer undoes the fights of the others.'),
  ('In a crowded place the list shows sixty heroes, your party and your guild first, and says how many more are there. The number on the map counts everybody.', 'Там, де людно, список показує шістдесят героїв, спершу ваш загін і гільдію, і каже, скільки ще є поруч. Число на мапі рахує всіх.', 'In a crowded place the list shows sixty heroes, your party and your guild first, and says how many more are there. The number on the map counts everybody.'),
  ('Old records are cleared away: the journal keeps your last 15 fights for two weeks, and letters you have thrown away are gone after two days. Nothing that holds gold, items or goods is ever cleared.', 'Старі записи прибираються: журнал зберігає останні 15 боїв протягом двох тижнів, а викинуті листи зникають через два дні. Те, у чому є золото, речі чи товари, не прибирається ніколи.', 'Old records are cleared away: the journal keeps your last 15 fights for two weeks, and letters you have thrown away are gone after two days. Nothing that holds gold, items or goods is ever cleared.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.39.7 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
