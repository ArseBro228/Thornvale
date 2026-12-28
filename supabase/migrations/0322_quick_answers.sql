-- v0.42.0: every request of a playing hero costs less of the server's processor.
--
-- The server's free plan has about half a processor core. Measured before: 60 players playing take 28% of a core, the hero's whole state
-- (after nearly everything a player does) 23 to 47 ms of processor time. This file changes how things are worked out and not one answer:
--   1. How the connections of the Data API plan their questions: once for all heroes and not again for each one, and for data that lies in memory.
--   2. Four small helpers that every request calls, often many times, start faster.
--   3. The stat sheet looks at worn pieces, lessons and passives once instead of once for each thing it wants to know.
--   4. The hero's state asks for the look of the gear, the skill with weapon and armor, the room for materials and the points spent once.
-- Together: the whole state 47 -> 22 ms (hero with 120 things and 127 passives), 27 -> 12 ms (level 18), 24 -> 11 ms (beginner).
--
-- Part 1 is a setting of the role `authenticator`, which the Data API logs in with, not a function. It counts for new connections: the Data API renews
-- its own after at most 30 minutes, a restart of the API does it at once. To take it back:
--   alter role authenticator reset plan_cache_mode;  alter role authenticator reset random_page_cost;
-- Everything else goes back with the functions of 0321.
--
-- gear_look() and gear_info() say the same thing about worn pieces, one of them for the stat sheet and with a little more: whoever changes one changes
-- the other (tests/db/quick_answers.test.mjs compares them).
--
-- It runs in one transaction and may be run again.
drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ------------------------------------------------------------------------------------------------
-- 1. How the connections of the Data API plan
-- ------------------------------------------------------------------------------------------------

-- force_generic_plan: with 'auto' a statement in a function was planned again at every call whenever the plan for this one hero looked a little cheaper than
--   the general one, and for heroes with few rows it always does: about 300 statements in one sync. sync of a level 18 hero 21.8 -> 14.3 ms.
-- random_page_cost: 4 is made for turning disks and made the planner read whole tables (perks 8 times in one sync, item_templates once). Six kinds of requests
--   together another -14%.
alter role authenticator set plan_cache_mode = 'force_generic_plan';
alter role authenticator set random_page_cost = 1.1;
-- ------------------------------------------------------------------------------------------------
-- 2. Four small helpers of every request
-- ------------------------------------------------------------------------------------------------
-- Per call: trade_expire() 64 -> 4 microseconds (every heartbeat and sync), hero_camp_gear() 60 -> 7 (every sync), ct() 7.6 -> 5.5 (32 times in one sync, about 300 times in a
-- request that collects Auto-Battle). An SQL function with rights or a search path of its own is planned again in every request; plpgsql keeps the plan.
create or replace function public.ct(k text)
 returns numeric
 language plpgsql
 stable
 set search_path to 'public'
as $function$
declare v numeric;
begin
  select c.val into v from public.combat_tune c where c.key = k;
  return coalesce(v, 1);
end $function$;
-- Nearly always no trade is too old: look first.
create or replace function public.trade_expire()
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
begin
  if exists (select 1 from public.trades t where t.status = 'open' and t.updated_at < now() - public.trade_ttl()) then
    update public.trades set status = 'cancelled', closed_at = now()
     where id in (select id from public.trades where status = 'open' and updated_at < now() - public.trade_ttl() for update skip locked);
  end if;
end $function$;
create or replace function public.hero_camp_gear(c characters)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare g jsonb;
begin
  if coalesce(c.action, '') = 'travel' or c.group_auto is not null then return '{}'::jsonb; end if;
  select k.gear into g from public.camps k
   where (k.owner_id = c.id or k.id = c.camp_sit) and k.zone_id = c.location
   order by k.lit_until desc limit 1;
  return coalesce(g, '{}'::jsonb);
end $function$;
-- What dismantling gives, asked for every unworn thing in every state: tier, number of the material and bulk are worked out once, and nothing is looked up unless it is a weapon.
-- 120 things 5.58 -> 1.95 ms. The same answer for 782,784 combinations of template, rarity, quality, upgrade, enchantment and temper; the old way lives on in the test.
create or replace function public.dismantle_yield(i inventory, t item_templates)
 returns jsonb
 language plpgsql
 stable
 set search_path to 'public'
as $function$
declare tier int; m text; bulk int; rr int; n int; x numeric; mat text; mat2 text; r jsonb; big boolean; e int; tu int;
begin
  if t.slot in ('mount', 'tome', 'arrows') then return '{}'; end if;
  tier := least(18, greatest(1, coalesce(t.tool_tier, public.level_tier(greatest(1, t.min_level)), 1)));   -- tpl_tier
  m := '_' || (array[1, 2, 3, 4, 5, 6, 7, 11, 8, 12, 9, 13, 10, 14, 15, 16, 17, 18])[tier];   -- mat_no
  bulk := (array[2, 3, 3, 3, 4, 5, 6, 7, 8, 9, 10, 12, 13, 14, 15, 16, 17, 18])[tier];   -- tier_bulk
  rr := public.rarity_rank(coalesce(i.rarity, t.rarity));
  big := t.slot in ('chest', 'legs');
  if t.slot = 'weapon' then big := null; select w.hands = 2 into big from public.weapon_types w where w.id = t.wtype; end if;
  n := 1 + big::int + rr / 2 + (coalesce(i.quality, 'normal') in ('superior', 'masterwork'))::int + coalesce(i.upgrade, 0) / 3;
  x := (n - big::int * 0.5) * case when t.slot in ('belt', 'backpack', 'ring', 'necklace', 'artifact') then least(5, bulk) else bulk end / 3.0
       * case when t.slot = 'legs' then 0.33 when t.slot in ('head', 'shoulders', 'hands', 'feet') then 0.45 else 1 end;   /* v0364 */
  n := greatest(1, round(x));
  if t.slot = 'weapon' then
    if t.wtype in ('bow', 'qstaff', 'staff', 'wand', 'totem', 'lute', 'crossbow', 'deck', 'quill') then mat := 'plank';
    elsif t.wtype = 'grimoire' then mat := 'leather'; mat2 := 'herb';
    else mat := 'ingot'; end if;
  elsif t.tool_kind in ('fishrod', 'rod') then mat := 'plank';  /* v0407 */
  elsif t.slot in ('shield', 'tool') then mat := 'ingot';
  elsif t.slot = 'camp' then mat := case when t.camp_kind in ('spit', 'cauldron', 'oven') then 'ingot' when t.camp_kind = 'wards' then 'plank' when t.camp_kind = 'tent' then 'cloth' else 'leather' end;   /* v0385 */
  elsif t.slot = 'backpack' then mat := 'cloth'; mat2 := 'leather'; elsif t.slot = 'belt' then mat := 'leather';
  elsif t.slot in ('ring', 'necklace') then mat := 'gem';
  elsif t.slot = 'artifact' then mat := 'essence';
  elsif t.armor_type = 'heavy' then mat := 'ingot';
  elsif t.armor_type = 'medium' then mat := 'ingot'; mat2 := 'leather';
  elsif t.armor_type = 'robe' then mat := 'cloth';
  else mat := 'leather'; end if;
  if x < 0.75 and mat in ('ingot', 'plank', 'leather', 'cloth') then mat := case mat when 'ingot' then 'ore' when 'plank' then 'wood' when 'cloth' then 'rag' else 'hide' end; n := 2; mat2 := null; end if;   /* v0364 */
  if mat2 is not null and n > 1 then r := jsonb_build_object(mat || m, greatest(1, (n + 1) / 2), mat2 || m, greatest(1, n / 2));
  else r := jsonb_build_object(mat || m, n); end if;
  e := greatest(0, rr - 2) + coalesce(i.enchanted, false)::int;
  if jsonb_typeof(i.ench) = 'object' then e := e + (select count(*) from jsonb_object_keys(i.ench))::int; end if;
  if e > 0 then r := r || jsonb_build_object('essence' || m, coalesce((r ->> ('essence' || m))::int, 0) + e); end if;
  if rr >= 4 then r := r || jsonb_build_object('cutgem' || m, coalesce((r ->> ('cutgem' || m))::int, 0) + rr - 3); end if;
  if i.temper is not null then   /* v0364 temper */
    tu := public.temper_units(t);
    if tu >= 2 then r := r || jsonb_build_object(i.temper, coalesce((r ->> i.temper)::int, 0) + tu / 2); end if;
  end if;
  return r;
end $function$;
-- ------------------------------------------------------------------------------------------------
-- 3. The stat sheet looks at everything once
-- ------------------------------------------------------------------------------------------------
-- char_stats_calc() 5.2 -> 2.9 ms (127 passives), 1.9 -> 1.4 (level 18), 1.6 -> 1.3 (beginner). It is worked out at least once in every sync, start of a fight and blow.
-- Not one formula is different. New drawers of the memory of a stat sheet (stats_remember): gl = gear_look(), pc = prof_combat_all(), rf = race_fx_of(), ts = points spent.
-- gl and pc are written by get_my_state_core() alone, a moment before the sheet reads them: arrows and skill change during a fight without a new sheet.
select pg_temp.patch('public.stats_forget_one(uuid)', $a$'hr', 'so']$a$, $b$'hr', 'so', 'gl', 'pc', 'rf', 'ts']$b$);

-- What a race and a side give, from their ids: whoever has the row of the hero need not read it again.
create or replace function public.race_fx_of(p_race text, p_side text)
 returns jsonb
 language plpgsql
 stable
as $function$
begin
  return (select coalesce(jsonb_object_agg(s.k, s.v), '{}'::jsonb) from (
    select x.k, sum(x.v) v from (
      select e.key k, e.value::numeric v from public.races r
        cross join lateral jsonb_each(case when jsonb_typeof(r.fx) = 'object' then r.fx else '{}'::jsonb end) e
       where r.id = p_race and jsonb_typeof(e.value) = 'number'
      union all
      select e.key, e.value::numeric from public.sides d
        cross join lateral jsonb_each(case when jsonb_typeof(d.fx) = 'object' then d.fx else '{}'::jsonb end) e
       where d.id = p_side and jsonb_typeof(e.value) = 'number' and e.key <> 'pt_per10') x
     group by x.k) s);
end $function$;
create or replace function public.race_fx_map(cid uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
begin
  return coalesce((select public.race_fx_of(c.race, c.side) from public.characters c where c.id = cid), '{}'::jsonb);
end $function$;
-- The three bonuses of prof_combat_bonus() with one look at the worn pieces.
create or replace function public.prof_combat_all(cid uuid)
 returns jsonb
 language plpgsql
 stable
as $function$
declare a numeric; s numeric; d numeric; armed boolean;
begin
  select coalesce(avg(w.lv) filter (where w.hand and w.offensive), 0) * 0.005,
         coalesce(avg(w.lv) filter (where w.hand and w.wtype in ('wand', 'staff', 'grimoire', 'scythe', 'totem')), 0) * 0.005,
         coalesce(sum(w.def * w.alv) filter (where w.armor) / nullif(sum(w.def) filter (where w.armor), 0), 0) * 0.004,
         coalesce(bool_or(w.hand), false)
    into a, s, d, armed
    from (select i.equip_slot in ('hand1', 'hand2') hand, wt.offensive, t.wtype, greatest(1, t.def * i.quality_mult) def,
                 ((t.armor_type is not null and t.prof is not null) or t.slot = 'shield') and coalesce(i.durability, 1) > 0 armor,
                 case when t.prof is not null and coalesce(i.durability, 1) > 0 then public.prof_level_of(coalesce(p.xp, 0)) end lv,
                 case when t.slot = 'shield'
                      then coalesce((select public.prof_level_of(h.xp) from public.character_proficiencies h where h.character_id = cid and h.prof_id = 'heavy_armor'), 0)
                      else public.prof_level_of(coalesce(p.xp, 0)) end alv
            from public.inventory i join public.item_templates t on t.id = i.item_id
            left join public.weapon_types wt on wt.id = t.wtype
            left join public.character_proficiencies p on p.character_id = cid and p.prof_id = t.prof
           where i.character_id = cid and i.equip_slot is not null) w;
  if not armed then a := 0.005 * public.prof_level(cid, 'unarmed'); end if;
  return jsonb_build_object('atk_pct', a, 'spell_pct', s, 'def_pct', d);
end $function$;
create or replace function public.prof_combat_bonus(cid uuid, eff text)
 returns numeric
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
begin
  return coalesce((public.prof_combat_all(cid) ->> eff)::numeric, 0);
end $function$;
-- Most heroes wear no grand enchantment and no rune word: then nothing more is asked.
select pg_temp.patch('public.gear_magic(uuid)', $a$declare r jsonb;
begin
  with worn as ($a$, $b$declare r jsonb;
begin
  if not exists (select 1 from public.inventory i cross join lateral jsonb_object_keys(case when jsonb_typeof(i.bonus) = 'object' then i.bonus else '{}'::jsonb end) k
                  where i.character_id = cid and i.equipped and coalesce(i.durability, 1) > 0 and (k like 'grand:%' or k like 'word:%')) then
    return '{}'::jsonb;
  end if;
  with worn as ($b$);

-- Every bonus of the passives, masteries, curses, grand enchantments, rune words and hides.
-- The passives are read once (each by its key), and what lessons add to a mastery is worked out once, not for every node.
-- On the way the drawers of hero_rules(), sigils_owned() and the points spent are filled from the same rows.
create or replace function public.perk_bonus_map(cid uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare r jsonb; mb jsonb; every numeric := 1; gm jsonb; hm jsonb := '{}'::jsonb; cl text; ro text; ru text[]; sg text[]; sp jsonb;
begin
  select c.class, c.role into cl, ro from public.characters c where c.id = cid;
  gm := public.gear_magic(cid);
  if ro = 'ravener' then hm := public.hide_magic(cid); end if;
  if not exists (select 1 from public.character_perks cp where cp.character_id = cid) and not exists (select 1 from public.character_masteries cm where cm.character_id = cid)
     and not exists (select 1 from public.hero_sigils h where h.character_id = cid) and not exists (select 1 from public.inventory i where i.character_id = cid and i.curse is not null and i.equip_slot is not null) then
    -- a young hero: only what gear and hides give (never the same key in both: then the sums below are needed)
    if hm = '{}'::jsonb or gm = '{}'::jsonb then
      if current_setting('tv.cs_on', true) = '1' then
        perform public.stats_remember('hr', cid, '{}'), public.stats_remember('so', cid, '{}'), public.stats_remember('ts', cid, '{"web": 0, "branch": 0}');
      end if;
      return gm || hm;
    end if;
  end if;
  select jsonb_object_agg(x.m, x.v) into mb from (   -- '' = for every mastery
    select coalesce(t.mastery, '') m, sum(ct.rank * t.per_rank) v
      from public.character_trainings ct join public.trainings t on t.id = ct.training_id
     where ct.character_id = cid and t.kind = 'class' and t.master = cl and (t.role is null or t.role = ro) and (t.mastery is not null or t.effect = 'mastery')
     group by 1) x;
  if mb is not null then every := 1 + coalesce((mb ->> '')::numeric, 0); end if;
  with mine as materialized (
    select cp.rank, p.class, p.effect, p.per_rank, p.fx, p.grow, p.mastery, p.ring, p.rule_key, p.sigil
      from public.character_perks cp join public.perks p on p.id = cp.perk_id where cp.character_id = cid)
  select (select coalesce(jsonb_object_agg(b.eff, b.v), '{}'::jsonb) from (
      select a.eff, sum(a.v) as v from (
        select m.effect as eff, sum(m.rank * m.per_rank) as v from mine m group by m.effect
        union all
        select e.key, m.rank * e.value::numeric * case when m.grow is null then 1 else public.grow_part((select h.d from public.hero_deeds h where h.character_id = cid), m.grow) end
                      * case when m.mastery is null or e.value::numeric <= 0 then 1 when mb is null then every else every + coalesce((mb ->> m.mastery)::numeric, 0) end
          from mine m cross join lateral jsonb_each_text(case when jsonb_typeof(m.fx) = 'object' then m.fx else '{}'::jsonb end) e
        union all   -- v0.34.7: full circles
        select e.key, e.value::numeric
          from (select m.ring, count(*) n from mine m where m.ring is not null group by m.ring) c
          join public.perks k on k.id = c.ring and c.n >= k.ring_n
          cross join lateral jsonb_each_text(case when jsonb_typeof(k.ring_fx) = 'object' then k.ring_fx else '{}'::jsonb end) e
        union all
        select e.key, e.value::numeric * case when e.value::numeric > 0 then every + coalesce((mb ->> m.id)::numeric, 0) else 1 end
          from public.character_masteries cm join public.masteries m on m.id = cm.mastery_id
          cross join lateral jsonb_each_text(case when jsonb_typeof(m.effects) = 'object' then m.effects else '{}'::jsonb end) e
         where cm.character_id = cid
        union all
        select e.key, e.value::numeric
          from public.inventory i
          cross join lateral jsonb_each_text(case when jsonb_typeof(i.curse -> 'fx') = 'object' then i.curse -> 'fx' else '{}'::jsonb end) e
         where i.character_id = cid and i.curse is not null and i.equip_slot is not null and coalesce(i.durability, 1) > 0
        union all   -- v0.34.8: grand enchantments and rune words; v0.35.0: hides
        select e.key, e.value::numeric from jsonb_each_text(gm) e
        union all
        select e.key, e.value::numeric from jsonb_each_text(hm) e
      ) a where a.eff is not null and a.v is not null group by a.eff) b),
    (select array_agg(distinct m.rule_key order by m.rule_key) from mine m where m.rule_key is not null and m.rank > 0),
    (select array_agg(x.s order by x.s) from (select m.sigil s from mine m where m.sigil is not null union select h.sigil from public.hero_sigils h where h.character_id = cid) x),
    (select jsonb_build_object('web', coalesce(sum(m.rank) filter (where m.class = 'web'), 0), 'branch', coalesce(sum(m.rank) filter (where m.class = 'branch'), 0)) from mine m)
    into r, ru, sg, sp;
  if current_setting('tv.cs_on', true) = '1' then
    perform public.stats_remember('hr', cid, coalesce(ru, '{}')::text), public.stats_remember('so', cid, coalesce(sg, '{}')::text), public.stats_remember('ts', cid, sp::text);
  end if;
  return r;
end $function$;
-- All bonuses of a hero, added up.
create or replace function public.perk_bonus_sheet(cid uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare v text; r jsonb; keep boolean := current_setting('tv.cs_on', true) = '1'; c public.characters; g jsonb; rf jsonb; pc jsonb; le jsonb[]; fo jsonb[]; fe numeric; nl int;
begin
  if keep then
    v := public.stats_recall('pb', cid);
    if v is not null then return v::jsonb; end if;
  end if;
  select * into c from public.characters where id = cid;
  g := public.gear_fx_map(cid);
  rf := public.race_fx_of(c.race, c.side);
  if keep then pc := public.stats_recall('pc', cid)::jsonb; end if;   -- only get_my_state_core() puts it there, a moment before
  if pc is null then pc := public.prof_combat_all(cid); end if;
  -- lessons of the class (train_bonus)
  select coalesce(array_agg(jsonb_build_object(t.effect, ct.rank * t.per_rank)), '{}') into le from public.character_trainings ct join public.trainings t on t.id = ct.training_id
   where ct.character_id = cid and t.mastery is null and t.kind = 'class' and t.master = c.class and (t.role is null or t.role = c.role);
  -- food
  if exists (select 1 from public.character_meals m where m.character_id = cid and m.since <= public.play_now() and m.until > public.play_now()) then
    select array_agg(jsonb_build_object(e.key, public.json_num(e.value))) into fo from public.character_meals m join public.dishes d on d.id = m.dish_id
      cross join lateral jsonb_each(public.dish_bonus(d)) e
     where m.character_id = cid and m.since <= public.play_now() and m.until > public.play_now()
       and e.key in ('hp_pct', 'atk_pct', 'def_pct', 'crit', 'dodge', 'mana_pct', 'regen', 'gold_pct');
  end if;
  fe := case when c.feast_until > now() then 0.10 else 0 end;   -- a victory feast: feast_fx()
  nl := cardinality(le);
  -- Added up as double precision and in this order, as ever: the passives, lessons, skill with weapon and armor, gear, the living blade and the pet of the way, race and kingdom, food, a feast
  select coalesce(jsonb_object_agg(s.k, s.v), '{}'::jsonb) into r from (
    select e.key k, sum(e.value::numeric::float8) v
      from unnest(array[public.perk_map(cid)] || le || array[pc, g,
             jsonb_build_object('atk_pct', (g ->> 'living')::numeric * floor(c.level / 10), 'pet', (select (r.effects ->> 'pet')::numeric from public.class_roles r where r.id = c.role and r.class = c.class)),
             rf] || fo || array[jsonb_build_object('xp_pct', fe, 'gold_pct', fe)]) with ordinality o(j, n)
      cross join lateral jsonb_each(o.j) e
     where jsonb_typeof(e.value) <> 'null'
       and (o.n <> nl + 3 or e.key in ('crit_dmg', 'first_strike', 'thorns', 'pet', 'xp_pct', 'gold_pct', 'loot_pct', 'boss_pct', 'def_pct', 'mana_pct',
                                      'dmg_fire', 'dmg_frost', 'dmg_lightning', 'dmg_poison', 'dmg_shadow', 'dmg_arcane'))
       and (o.n <> nl + 5 or e.key in ('a_str', 'a_agi', 'a_int', 'a_vit', 'a_dex', 'a_spi', 'a_res', 'hp_pct', 'dodge', 'def_pct', 'xp_pct', 'gold_pct', 'thorns'))
     group by e.key) s;
  if keep then perform public.stats_remember('pb', cid, r::text), public.stats_remember('rf', cid, coalesce(c.race, '') || '/' || coalesce(c.side, '') || '/' || rf::text); end if;
  return r;
end $function$;
-- What the worn pieces say about the way of fighting: 'g' is gear_info(); besides it the main weapon's type, the attribute it asks for and whether a quarterstaff is in hand
-- (for the stat sheet). One look at the worn pieces. gear_info() stays, because it is cheaper for whoever wants only that.
create or replace function public.gear_look(cid uuid)
 returns jsonb
 language plpgsql
 stable
as $function$
declare
  titan boolean := public.has_titan_grip(cid); w record; q record; g jsonb;
  raw numeric; atk numeric := 0; smult numeric; spell numeric; arrows numeric; arrows_left int; arrow_type text; arrow_id text; grip text; atype text := 'physical'; grims int;
begin
  select count(*) filter (where x.hand) n_hand, count(*) filter (where x.hand and x.wtype in ('knuckles', 'gauntlet')) n_unarmed,
         count(*) filter (where x.hand and x.slot = 'shield') n_sh, count(*) filter (where x.hand and x.wtype = 'grimoire') n_gr,
         coalesce(sum(x.eff) filter (where x.hand), 0) raw,
         max(x.eff) filter (where x.how = 1) arrows, max(x.atk_type) filter (where x.how = 1) arrow_type, max(x.durability) filter (where x.how = 1) arrows_left,
         count(*) filter (where x.how = 2) offs, coalesce(sum(x.eff) filter (where x.how = 2), 0) off_atk, count(*) filter (where x.how = 2 and x.hands = 2) two_n, count(*) filter (where x.how = 2 and x.magic) magic_n,
         max(x.eff) filter (where x.how = 2 and x.wtype = 'bow') bow, coalesce(sum(x.sp) filter (where x.how = 2), 0) sp,
         greatest(0, max(x.crit) filter (where x.how = 2)) crit, greatest(0, max(x.dbl) filter (where x.how = 2)) dbl, greatest(0, max(x.dodge) filter (where x.how = 2)) dodge,
         greatest(0, max(x.pierce) filter (where x.how = 2)) pierce, greatest(0, max(x.stun) filter (where x.how = 2)) stun,
         least(1, min(x.speed_mult) filter (where x.how = 2)) smult, greatest(1, max(x.reach) filter (where x.how = 2)) reach,
         count(*) filter (where x.how = 3) grims, coalesce(sum(x.sp) filter (where x.how = 3), 0) grim_sp, coalesce(sum(x.eff) filter (where x.how in (3, 4)), 0) extra,
         count(*) filter (where x.armor_type = 'robe') n_robe, count(*) filter (where x.armor_type = 'light') n_light,
         count(*) filter (where x.armor_type = 'medium') n_medium, count(*) filter (where x.armor_type = 'heavy') n_heavy,
         min(x.equip_slot || ' ' || x.wtype || ' ' || coalesce(x.scale, '')) filter (where x.hand and x.slot = 'weapon') main,
         coalesce(bool_or(x.wtype = 'qstaff') filter (where x.hand), false) staffed
    into w
    from (select i.equip_slot in ('hand1', 'hand2') hand, i.equip_slot, t.slot, t.wtype, t.atk_type, t.armor_type, i.durability, t.spell_power * i.quality_mult sp,
                 round(t.atk * i.quality_mult) + coalesce((i.bonus ->> 'atk')::numeric, 0) eff,
                 case when i.equip_slot not in ('hand1', 'hand2') then 0 when t.slot = 'arrows' then 1 when wt.offensive then 2 when t.wtype = 'grimoire' then 3 else 4 end how,
                 wt.hands, wt.magic, wt.scale, coalesce(wt.crit, 0) crit, coalesce(wt.dbl, 0) dbl, coalesce(wt.dodge, 0) dodge, coalesce(wt.pierce, 0) pierce, coalesce(wt.stun, 0) stun,
                 coalesce(wt.speed_mult, 1) speed_mult, coalesce(wt.reach, 1) reach
            from public.inventory i join public.item_templates t on t.id = i.item_id
            left join public.weapon_types wt on wt.id = t.wtype
           where i.character_id = cid and i.equip_slot is not null and coalesce(i.durability, 1) > 0) x;
  raw := w.raw; arrows := w.arrows; arrow_type := w.arrow_type; arrows_left := w.arrows_left; smult := w.smult; grims := w.grims;

  -- v0.9.8: arrows come from the quiver, not the other hand.
  if w.bow is not null then
    select * into q from public.arrow_current(cid);
    if q.item_id is not null then
      arrow_id := q.item_id; arrows := q.atk; arrow_type := q.atk_type; arrows_left := q.qty; raw := raw + q.atk;
    else
      arrows := null; arrows_left := 0;
    end if;
    if arrows is null then atk := round(w.bow * 0.6); grip := 'bow_empty';
    else atk := w.bow + arrows; grip := 'bow'; atype := coalesce(arrow_type, 'physical'); end if;
  elsif w.offs = 2 then
    if w.two_n = 2 then atk := w.off_atk / 2 * 1.35; smult := smult * 0.9; grip := 'titan';
    else atk := w.off_atk / 2 * 1.05; grip := 'dual'; end if;
    if w.magic_n = 2 then atype := 'arcane'; end if;
  elsif w.offs = 1 then
    atk := w.off_atk; grip := case when w.two_n = 1 then 'two' else 'one' end;
    if w.magic_n = 1 then atype := 'arcane'; end if;
  else
    grip := 'none';
  end if;

  if grims = 2 then spell := w.grim_sp / 2 * 1.3; grip := 'grimoires';
  else spell := w.sp + w.grim_sp;
       if grims = 1 and grip in ('one','none') then grip := grip || '_grimoire'; end if;
  end if;

  g := jsonb_build_object(
    'grip', grip, 'titan', titan, 'no_attack', grip = 'grimoires',
    'raw_atk', raw, 'atk', round(atk + w.extra), 'atk_type', atype,
    'spell_bonus', round(spell + 0.02 * w.n_robe, 3),
    'crit', w.crit, 'double', w.dbl, 'dodge', w.dodge + 0.006 * w.n_light - 0.005 * w.n_heavy,
    'pierce', w.pierce, 'stun', w.stun, 'reach', w.reach,
    'speed_mult', smult, 'speed_add', -0.02 * w.n_heavy, 'hp_pct', 0.01 * w.n_medium,
    'arrows', arrows_left, 'arrow_id', arrow_id,
    'armor', jsonb_build_object('robe', w.n_robe, 'light', w.n_light, 'medium', w.n_medium, 'heavy', w.n_heavy),
    'unarmed', w.n_hand = w.n_unarmed, 'fist_weapons', w.n_unarmed);
  if w.n_hand = 2 and w.n_sh + w.n_gr = 2 then
    g := g || jsonb_build_object('no_attack', true, 'grip', case when w.n_sh = 2 then 'shields' when w.n_gr = 2 then 'grimoires' else 'tome_shield' end, 'unarmed', false);
  end if;
  return jsonb_build_object('g', g, 'wt', split_part(w.main, ' ', 2), 'scale', nullif(split_part(w.main, ' ', 3), ''), 'staffed', w.staffed);
end $function$;
-- The arrow the bow takes next: the same question, its plan is kept.
create or replace function public.arrow_current(cid uuid)
 returns table(item_id text, atk numeric, atk_type text, qty integer)
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
#variable_conflict use_column
begin
  return query
  select a.item_id, t.atk::numeric, t.atk_type, a.qty
    from public.character_arrows a
    join public.item_templates t on t.id = a.item_id
    join public.characters c on c.id = a.character_id
   where a.character_id = cid and a.qty > 0 and public.wear_level(t.min_level) <= c.level
   order by (a.item_id = c.arrow_pick) desc, t.atk desc, t.min_level desc
   limit 1;
end $function$;
-- The stat sheet itself: only what it reads is read together.
select pg_temp.patch('public.char_stats_calc(uuid)', $a$shields int; wt text; fx jsonb;
$a$, $b$shields int; wt text; fx jsonb; look jsonb; v text; keep boolean := current_setting('tv.cs_on', true) = '1';
$b$);
select pg_temp.patch('public.char_stats_calc(uuid)', $a$  hi := public.gear_info(cid);
  pb := public.perk_bonus_sheet(cid); rf := public.race_fx_map(cid);
  fx := coalesce(public.role_fx(cid), '{}'::jsonb);
$a$, $b$  pb := public.perk_bonus_sheet(cid);   -- first: it fills the drawers of hero_rules() and of what race and side give
  if keep then
    look := public.stats_recall('gl', cid)::jsonb;
    v := public.stats_recall('rf', cid); t := coalesce(c.race, '') || '/' || coalesce(c.side, '') || '/';
    if starts_with(v, t) then rf := substr(v, length(t) + 1)::jsonb; end if;
  end if;
  if look is null then look := public.gear_look(cid); end if;
  hi := look -> 'g';
  if rf is null then rf := public.race_fx_of(c.race, c.side); end if;
  fx := coalesce((select r.effects from public.class_roles r where r.id = c.role and r.class = c.class), '{}'::jsonb);   -- role_fx()
$b$);
select pg_temp.patch('public.char_stats_calc(uuid)', $a$         count(*) filter (where tp.slot = 'shield') shields
    into g
$a$, $b$         count(*) filter (where tp.slot = 'shield') shields,
         -- Gear resistances per type (res_fire, res_poison, ...).
         (select coalesce(jsonb_object_agg(s.k, s.v), '{}'::jsonb) from (
           select substr(e.key, 5) k, sum(e.value::numeric) v
             from public.inventory b, jsonb_each_text(b.bonus) e
            where b.character_id = cid and b.equipped and coalesce(b.durability, 1) > 0
              and jsonb_typeof(b.bonus) = 'object' and e.key like 'res\_%' and e.key <> 'res_magic'
            group by 1) s) gres
    into g
$b$);
select pg_temp.patch('public.char_stats_calc(uuid)', $a$  -- Gear resistances per type (res_fire, res_poison, ...).
  select coalesce(jsonb_object_agg(k, v), '{}'::jsonb) into gres from (
    select substr(e.key, 5) k, sum(e.value::numeric) v
      from public.inventory i, jsonb_each_text(i.bonus) e
     where i.character_id = cid and i.equipped and coalesce(i.durability, 1) > 0
       and jsonb_typeof(i.bonus) = 'object' and e.key like 'res\_%' and e.key <> 'res_magic'
     group by 1) s;
$a$, $b$  gres := g.gres;
$b$);
select pg_temp.patch('public.char_stats_calc(uuid)', $a$  select tp.wtype into wt
    from public.inventory i join public.item_templates tp on tp.id = i.item_id
   where i.character_id = cid and i.equipped and i.equip_slot in ('hand1', 'hand2') and tp.slot = 'weapon'
     and coalesce(i.durability, 1) > 0
   order by i.equip_slot limit 1;
$a$, $b$  wt := look ->> 'wt';
$b$);
select pg_temp.patch('public.char_stats_calc(uuid)', $a$  staffed := wt = 'qstaff' or exists (select 1 from public.inventory i join public.item_templates tp on tp.id = i.item_id
                      where i.character_id = cid and i.equip_slot in ('hand1','hand2') and tp.wtype = 'qstaff' and coalesce(i.durability, 1) > 0);
  scale := coalesce((select w.scale from public.weapon_types w where w.id = wt),
$a$, $b$  staffed := (look ->> 'staffed')::boolean;
  scale := coalesce(look ->> 'scale',
$b$);
select pg_temp.patch('public.char_stats_calc(uuid)', $a$  atk    := greatest(0,$a$, $b$  r := public.class_dmg(c.class);
  atk    := greatest(0,$b$);
select pg_temp.patch('public.char_stats_calc(uuid)', $a$coalesce((pb ->> 'atk_pct')::numeric, 0) + style) * (1 + f_dmg) * public.class_dmg(c.class))));$a$, $b$coalesce((pb ->> 'atk_pct')::numeric, 0) + style) * (1 + f_dmg) * r)));$b$);
select pg_temp.patch('public.char_stats_calc(uuid)', $a$coalesce((pb ->> 'atk_pct')::numeric, 0)) * (1 + f_dmg) * public.class_dmg(c.class))));$a$, $b$coalesce((pb ->> 'atk_pct')::numeric, 0)) * (1 + f_dmg) * r)));$b$);

-- The new helpers are only for the server itself.
revoke all on function public.race_fx_of(text, text), public.prof_combat_all(uuid), public.gear_look(uuid) from public, anon, authenticated;
-- ------------------------------------------------------------------------------------------------
-- 4. The hero's state asks for the same thing once
-- ------------------------------------------------------------------------------------------------
-- It stays one query (tests/db/state_flat.test.mjs).
select pg_temp.patch('public.get_my_state_core()', $a$loc public.zones; gear jsonb; r json;$a$, $b$loc public.zones; gear jsonb; r json; lk jsonb; pc jsonb; ts jsonb; rcp jsonb;$b$);
select pg_temp.patch('public.get_my_state_core()', $a$  select * into st from public.char_stats(c.id);
$a$, $b$  -- the look of the gear and the skill with it first: char_stats() takes them from here instead of working them out a second time
  lk := public.gear_look(c.id); gear := lk -> 'g'; pc := public.prof_combat_all(c.id);
  if current_setting('tv.cs_on', true) = '1' then perform public.stats_remember('gl', c.id, lk::text), public.stats_remember('pc', c.id, pc::text); end if;
  select * into st from public.char_stats(c.id);
$b$);
select pg_temp.patch('public.get_my_state_core()', $a$  gear := public.gear_info(c.id);
$a$, $b$  if current_setting('tv.cs_on', true) = '1' then ts := public.stats_recall('ts', c.id)::jsonb; end if;   -- points spent in web and branch: counted with the passives
  rcp := public.res_cap_parts(c.id);
$b$);
select pg_temp.patch('public.get_my_state_core()', $a$c.bonus_perk_points - public.perk_tree_spent(c.id, 'web')$a$, $b$c.bonus_perk_points - coalesce((ts ->> 'web')::int, public.perk_tree_spent(c.id, 'web'))$b$);
select pg_temp.patch('public.get_my_state_core()', $a$public.branch_points_total(c.level) - public.perk_tree_spent(c.id, 'branch')$a$, $b$public.branch_points_total(c.level) - coalesce((ts ->> 'branch')::int, public.perk_tree_spent(c.id, 'branch'))$b$);
select pg_temp.patch('public.get_my_state_core()', $a$public.res_cap(c.id) as res_cap,$a$, $b$(rcp ->> 'total')::numeric::int as res_cap,$b$);
select pg_temp.patch('public.get_my_state_core()', $a$public.res_cap_parts(c.id) as res_cap_parts,$a$, $b$rcp as res_cap_parts,$b$);
select pg_temp.patch('public.get_my_state_core()', $a$round(public.prof_combat_bonus(c.id, 'atk_pct'), 4)$a$, $b$round((pc ->> 'atk_pct')::numeric, 4)$b$);
select pg_temp.patch('public.get_my_state_core()', $a$round(public.prof_combat_bonus(c.id, 'spell_pct'), 4)$a$, $b$round((pc ->> 'spell_pct')::numeric, 4)$b$);
select pg_temp.patch('public.get_my_state_core()', $a$round(public.prof_combat_bonus(c.id, 'def_pct'), 4)$a$, $b$round((pc ->> 'def_pct')::numeric, 4)$b$);
