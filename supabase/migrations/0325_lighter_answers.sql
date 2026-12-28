-- v0.42.0: the most frequent answers cost less, with the same words in them.
--
-- 1. The city: quests are found by index (three looks at 2,075 rows before), the smith's discount of a hero is worked out once instead of once per thing.
-- 2. The weather map: a function that could not be written into the query was called 1,900 times.
-- 3. Fights: the skills of a hero are worked out once per fight, not for every choice; the helpers that were planned anew by each statement are not any more.
-- 4. The hero's things: what the player holds already is not built again.
-- And new items are made faster, so a release that brings some holds the game up for a shorter time.
-- Processor time per request on a warm connection, lower quartile, the same hero in the same place; developed (120 things) / middle (30) / young (11):
--   the hero's state, nothing new        -36 / -21 / -1 %        the city's tab                 -42 / -42 / -38 %
--   after a fight (the gear has worn)    -47 / -29 / -11 %       a fight of Auto-Battle         -20 / -17 / -14 %
--   something put on                     -35 / -24 %             opening the game               -14 / -19 / -19 %
--   a point spent                        -29 / -18 / -1 %        the weather map                -70 %
--   a fight begun                        -25 / -18 / 0 %         a blow, a heartbeat            as before
--
-- Every answer is the same as before (tests/db/lighter_answers.test.mjs, light_travel.test.mjs, state_flat.test.mjs). Taking it back: the functions of 0324 and before; the
-- indexes and the triggers do no harm.
-- It runs in one transaction and may be run again. What locks a table comes last.
drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ------------------------------------------------------------------------------------------------
-- 1. The city: reads the tasks it shows instead of all 2,075, and the hero's smith discount once instead of once per thing
-- ------------------------------------------------------------------------------------------------
create index if not exists quests_people on public.quests (id) where npc <> 'board';
create index if not exists quests_board on public.quests (target_level, min_level) where npc = 'board';
create index if not exists quests_class on public.quests (id) where reward_class is not null;
-- A new item gets its numbers from the plain ones of its slot, thirteen questions each (named_item_fit()): 36 -> 5 ms an item. The items that come with a release are made
-- while the tables of the game are locked.
create index if not exists item_templates_plain on public.item_templates (slot, min_level) where rarity = 'trash';

-- Only a steward sends a hero to another land. Everybody else is answered at once.
create or replace function public.quest_afar(q public.quests)
 returns boolean
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare land text;
begin
  if not (q.npc = 'steward' and q.kind in ('land', 'zone', 'kill')) then return false; end if;
  land := case q.kind when 'land' then q.target
                      when 'zone' then (select z.region from public.zones z where z.id = q.target)
                      else (select z.region from public.monsters m join public.zones z on z.id = m.zone_id where m.id = q.target) end;
  return coalesce((select land <> h.region from public.sides s join public.city_spots cs on cs.id = lower(s.capital) || '_steward' join public.zones h on h.id = cs.city
                    where s.id = split_part(q.id, '_', 2)), false);
end $function$;

-- The price of the next upgrade for a hero whose smith discount is known already (0.1 = a tenth dearer).
create or replace function public.upgrade_cost_at(i public.inventory, t public.item_templates, smith numeric)
 returns integer
 language sql
 immutable
as $function$
  select least(2147483647, ceil(public.upgrade_cost_v0110(i, t)::numeric * 2.0 * greatest(0.5, 1 + smith)))::int
$function$;
create or replace function public.upgrade_cost(i public.inventory, t public.item_templates)
 returns integer
 language sql
 stable
as $function$
  select public.upgrade_cost_at(i, t, public.side_fx(i.character_id, 'smith_pct'))
$function$;
revoke all on function public.upgrade_cost_at(public.inventory, public.item_templates, numeric) from public, anon, authenticated;

select pg_temp.patch('public.get_city_state_core()', $a$declare c public.characters; bs record; posts text[]; /* v0344 */
begin$a$, $b$declare c public.characters; bs record; posts text[]; /* v0344 */ smith numeric; mine text[];   /* v0420 */
begin$b$);
select pg_temp.patch('public.get_city_state_core()', $a$where z.id = c.location));   -- v0344
$a$, $b$where z.id = c.location));   -- v0344
  smith := public.side_fx(c.id, 'smith_pct');
  mine := array(select x.quest_id from public.character_quests x where x.character_id = c.id and x.status in ('active', 'ready'));
$b$);
select pg_temp.patch('public.get_city_state_core()', $a$'cost', public.upgrade_cost(i, t))$a$, $b$'cost', public.upgrade_cost_at(i, t, smith))$b$);
select pg_temp.patch('public.get_city_state_core()', $a$'afar', public.quest_afar(q) /* v0409 */$a$, $b$'afar', q.npc = 'steward' and public.quest_afar(q) /* v0409 */$b$);
select pg_temp.patch('public.get_city_state_core()', $a$      from public.quests q
      left join$a$, $b$      from (select x.* from public.quests x where x.npc <> 'board' or x.id = any (posts || mine) /* v0420: by index */) q
      left join$b$);

-- Two quests of one person with the same number stood in the order of the disk; now the id decides.
select pg_temp.patch('public.get_city_state_core()', $a$        order by q.npc, q.sort)
      from (select$a$, $b$        order by q.npc, q.sort, q.id)
      from (select$b$);

-- Asked by every state: an update only when the hero has really arrived.
create or replace function public.city_settle(cid uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
begin
  if exists (select 1 from public.characters where id = cid and action = 'walk' and action_ends_at <= now()) then
    update public.characters
       set city_spot = walk_to, walk_to = null, action = null, action_zone = null,
           action_started_at = null, action_ends_at = null
     where id = cid and action = 'walk' and action_ends_at <= now();
  end if;
end $function$;

-- ------------------------------------------------------------------------------------------------
-- 2. The weather map: the block of hours a land is in was a function call for every pair of land and note; now the planner writes it into the query.
--    (It said "immutable", but the seconds of a moment count as "stable" to the planner, and a function that promises more than its body is never written in.)
-- ------------------------------------------------------------------------------------------------
create or replace function public.weather_block(p_cell text, t timestamptz)
 returns bigint
 language sql
 stable
as $function$
  select floor((extract(epoch from t) + abs(hashtext(coalesce(p_cell, ''))) % 7200) / 10800)::bigint
$function$;

-- ------------------------------------------------------------------------------------------------
-- 3. Fights: the hero's skills are worked out once per fight, and the small helpers are no longer planned anew by every statement that calls them
-- ------------------------------------------------------------------------------------------------
create or replace function public.battle_skills(b public.battles)
 returns setof public.skills
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
#variable_conflict use_column
declare v_own text[]; v_rules text[]; /* v0361: once, not for every skill */
  keep boolean := current_setting('tv.cs_on', true) = '1'; k text; v text; l public.skills[];   /* v0420: a drawer per hero */
begin
  if keep then   -- what goes in from the fight itself: class, level, and what the passives do to skills
    k := concat_ws('/', b.hero ->> 'class', b.hero ->> 'level', md5((b.hero -> 'web' -> 'w')::text)) || '|';
    v := public.stats_recall('bs', b.character_id);
    if starts_with(v, k) then return query select * from unnest(substr(v, length(k) + 1)::public.skills[]); return; end if;
  end if;
  v_own := public.sigils_owned(b.character_id); v_rules := public.hero_rules(b.character_id);
  l := array(
select u /* v0349 */ from (select x.character_id, x.skill_id, x.sigils, x.equipped from public.character_skills x where x.character_id = b.character_id
          union all select b.character_id, k.id, '{}', true from public.skills k where k.scope = 'kit' and k.class = b.hero ->> 'class') cs   /* v0351 */
    join public.skills s on s.id = cs.skill_id
    join public.characters c on c.id = cs.character_id   /* v0361 */
    cross join lateral public.skill_sigiled(public.skill_written(b.character_id, s, coalesce((b.hero ->> 'level')::int, c.level)) /* v0359 */, cs.sigils, v_own, coalesce((b.hero ->> 'level')::int, c.level)) k
    cross join lateral public.skill_ruled(k, v_rules) x
    cross join lateral public.skill_tune(x, b.hero -> 'web' -> 'w') u
   where cs.character_id = b.character_id and cs.equipped and public.skill_open(c, s)
     and s.min_level <= coalesce((b.hero ->> 'level')::int, 1)
   order by s.scope = 'universal', s.min_level, s.sort);
  if keep then perform public.stats_remember('bs', b.character_id, k || l::text); end if;
  return query select * from unnest(l);
end
$function$;
select pg_temp.patch('public.stats_forget_one(uuid)', $a$ in array array['cs', $a$, $b$ in array array['bs', 'cs', $b$);


-- What a hero's own instinct says about a skill. As one line of SQL it was planned anew (a millisecond) by every choice of a skill; now once per connection.
create or replace function public.cm_priority(cm jsonb, sk public.skills)
 returns numeric
 language plpgsql
 immutable
as $function$
begin
  if cm is null then return 0; end if;
  return case
    when sk.fx ? 'song' and (cm -> 'song') is null then 85
    when sk.fx ? 'finale' and public.cm_i(cm -> 'song', 'cres') >= 4 then 88
    when cm ? 'uw' and sk.fx ? 'great' and public.cm_i(cm, 'n') >= 4 then 72   /* v0359 */
    when cm ? 'uw' and sk.fx ? 'held' and public.cm_i(cm, 'n') >= 4 then 60
    when cm ? 'wa' and sk.fx ? 'pour' and public.cm_i(cm, 'n') >= 4 then 64   /* v0358 */
    when cm ? 'wa' and sk.fx ? 'held' and public.cm_i(cm, 'n') >= 4 then 60
    when cm ? 'wa' and sk.fx ? 'find' and public.cm_i(cm, 'bt') = 0 then 58
    when cm ? 'wk' and sk.fx ? 'toll' and public.cm_i(cm, 'n') >= 3 then 64   /* v0357 */
    when cm ? 'wk' and sk.fx ? 'out' and cm ? 'gh' then 60
    when cm ? 'wk' and sk.fx ? 'gone' and (cm ? 'bo' or (cm ? 'bh' and public.cm_i(cm, 'bh') < public.cm_i(cm, 'bm') / 2)) then 62
    when cm ? 'wk' and sk.fx ? 'wick' and public.cm_i(cm, 'wk') < public.cm_i(cm, 'wm') then 45
    when cm ->> 'k' = 'luck' and length(cm ->> 'rw') = 2 and sk.mult > 0 and public.row_pay(cm, (cm ->> 'rw') || public.card_suit(sk)) ->> 'k' = 'same' then 66   /* v0356 */
    when cm ->> 'c' = 'augur' and sk.fx ? 'pour' and public.cm_i(cm, 'n') >= 4 then 64
    when cm ->> 'k' = 'luck' and length(cm ->> 'rw') = 2 and sk.mult > 0 and public.row_pay(cm, (cm ->> 'rw') || public.card_suit(sk)) ->> 'k' = 'mix' then 60
    when cm ->> 'c' = 'augur' and sk.fx ? 'await' and jsonb_array_length(coalesce(cm -> 'aw', '[]'::jsonb)) >= 2 then 56
    when cm ->> 'c' = 'augur' and sk.fx ? 'sure' and sk.mult = 0 and public.cm_i(cm, 'n') < 3 then 40
    when cm ->> 'c' = 'hourkeeper' and sk.fx ? 'pour' and public.cm_i(cm, 'n') >= 5 then 64   /* v0355 */
    when cm ->> 'c' = 'hourkeeper' and sk.fx ? 'owe' and public.owed(cm) > 0 then 62
    when cm ->> 'c' = 'hourkeeper' and sk.fx ? 'credit' and public.owed(cm) < 2 then 58
    when cm ->> 'c' = 'hourkeeper' and sk.fx ? 'again' and coalesce((cm -> 'mem' -> -1 ->> 'd')::numeric, 0) > 0 then 52
    when sk.fx ? 'held' and cm ->> 'c' in ('marshal', 'hourkeeper') and public.cm_i(cm, 'n') >= 4 then 60   /* v0354 */
    when sk.fx ? 'chorus' and cm ? 'oh' and public.cm_i(cm, 'n') >= 4 then 62   /* v0353 */
    when sk.fx ? 'breaks' then case when cm ? 'ob' and (public.cm_i(cm, 'n') >= 6 or public.oath_late(cm)) then 74 else 0 end   /* v0352 */
    when sk.fx ? 'swears' and cm ? 'kn' and not cm ? 'ob' then 66
    when sk.fx ? 'heavy' and cm ? 'ob' and public.cm_i(cm, 'n') >= 6 then 62
    when sk.fx ? 'vent' then case when public.cm_i(cm, 'n') + 2 >= public.cm_top(cm) and public.cm_x(cm, 'press:safe') < 0.5 then 93 else 0 end   /* v0351 */
    when cm ->> 'k' = 'likeness' and sk.fx ? 'echo' and sk.mult > 0 and public.cm_i(cm, 'n') >= public.cm_top(cm) then 75   /* v0350 */
    when cm ->> 'k' = 'hunger' and sk.fx ? 'echo' and sk.mult > 0 and public.cm_i(cm, 'n') >= 4 then 70
    when cm ->> 'k' = 'grit' and sk.mult > 0 and public.cm_i(cm, 'n') >= 5 then 70
    when cm ->> 'k' in ('chi', 'aim') and sk.mult > 0 and public.cm_i(cm, 'n') >= (case cm ->> 'k' when 'chi' then 5 else 3 end) then 70
    when cm ->> 'k' = 'momentum' and (sk.exec_below > 0 or sk.mult * sk.hits >= 2.5) and public.cm_i(cm, 'n') >= 4 then 60
    when cm ->> 'k' = 'attune' and sk.kind = 'magic' and sk.mult > 0 and cm ? 'el' and cm ->> 'el' <> sk.dmg_type then 50
    when cm ->> 'k' = 'harmony' and cm ->> 'h' = 'atk' and sk.mult = 0 then 40
    when cm ->> 'k' = 'grace' and sk.mult = 0 and (sk.heal_pct > 0 or sk.shield_pct > 0) then 30
    else 0 end;
end $function$;

create or replace function public.tier_pow(p_tier numeric)
 returns numeric
 language plpgsql
 immutable
 set search_path to 'public'
as $function$
begin
  return case when p_tier between 1 and 18 then (array[1, 2, 3, 4, 5, 6, 7, 7.5, 8, 8.5, 9, 9.5, 10, 10.5, 11, 11.5, 12, 13])[round(p_tier)::int] else coalesce(p_tier, 0) end;
end $function$;

create or replace function public.log_ev(t integer, who text, k text, p jsonb, txt text)
 returns jsonb
 language plpgsql
 immutable
as $function$
begin
  return jsonb_build_object('t', t, 'w', who, 'x', txt, 'k', k)
         || case when p is null or p = '[]'::jsonb then '{}'::jsonb else jsonb_build_object('p', p) end;
end $function$;

-- A number of combat_tune is asked for 100 to 300 times in a fight; a search path of its own cost a quarter of that (every name in here is written out).
create or replace function public.ct(k text)
 returns numeric
 language plpgsql
 stable
as $function$
declare v numeric;
begin
  select c.val into v from public.combat_tune c where c.key = k;
  return coalesce(v, 1);
end $function$;

-- ------------------------------------------------------------------------------------------------
-- 4. The hero's things: what the player holds already is not worked out again
-- ------------------------------------------------------------------------------------------------
-- The list of things was built whole for every state (144 KB for a developed hero), read twice and hashed, only to find that it is the same. The hash of a
-- piece says nothing to the client (src/lib/parts.ts), so for this one part it is now made of what goes in: the version of every row (xmin and ctid: they
-- change with every change of the row) and of the functions that work out a line. If that is the hash the player named, nothing is built at all.
-- Whoever lets a function of inv_rules() read something new (a table, a setting, the hero, the clock) adds it to the hash in inv_parts();
-- tests/db/lighter_answers.test.mjs follows their texts and says so.

-- The functions a line of the list is made with (all that inv_row() reaches), and the one that cuts the list into pieces.
create or replace function public.inv_rules()
 returns text[]
 language sql
 immutable
as $function$
  select array['inv_row', 'inv_parts', 'inv_name', 'temper_word', 'heart_word', 'junk_pay', 'junk_pay_plain', 'inv_value', 'rarity_rank', 'repair_cost', 'repair_cost_v0110',
               'dismantle_yield', 'level_tier', 'temper_units', 'tier_pow', 'tpl_tier', 'curse_lift_cost', 'curse_lift_cost_v0110']
$function$;

-- One thing as the player sees it, without its template (that travels as a piece of its own: it is big and never changes).
-- salvage: only of what is not worn; curse and curse_lift: only of a curse the hero knows about (null otherwise)
create or replace function public.inv_row(i public.inventory, t public.item_templates, p_reforged text)
 returns json
 language sql
 stable
as $function$
  select json_build_object(
    'id', i.id, 'equipped', i.equipped, 'equip_slot', i.equip_slot,
    'name', public.inv_name(i, t), 'quality', i.quality, 'quality_mult', i.quality_mult,
    'rarity', coalesce(i.rarity, t.rarity), 'upgrade', i.upgrade,
    'reforged', p_reforged, 'heart', i.heart, 'heart_bonus', i.heart_bonus,
    'temper', i.temper, 'temper_bonus', i.temper_bonus, 'bonus', i.bonus, 'durability', i.durability,
    'max_durability', i.max_durability, 'enchanted', i.enchanted, 'locked', i.locked, 'acquired_at', i.acquired_at,
    'value', public.junk_pay(i, t), 'repair_cost', public.repair_cost(i, t), 'maker', i.maker,
    'salvage', case when not i.equipped then public.dismantle_yield(i, t) end,
    'curse', case when coalesce((i.curse ->> 'known')::boolean, false) then i.curse end,
    'curse_lift', case when coalesce((i.curse ->> 'known')::boolean, false) then public.curse_lift_cost(i.id) end)
$function$;

-- The whole list, for whoever asks for the state without saying what they hold.
create or replace function public.inv_list(cid uuid)
 returns json
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
begin
  return (select coalesce(json_agg(('{"item":' || row_to_json(t)::text || ',' || substr(public.inv_row(i, t, o.name)::text, 2))::json order by i.equipped desc, t.slot, i.id), '[]'::json)
            from public.inventory i join public.item_templates t on t.id = i.item_id left join public.item_templates o on o.id = i.reforged
           where i.character_id = cid);
end $function$;

-- The list as play_parts() would cut it: null when the player holds it as it is, otherwise [hash, pieces, gone, count] with the pieces "#" (the order), "#id" and "#id item".
-- p_held: the hash the player holds and those of its pieces, seven letters each.
create or replace function public.inv_parts(cid uuid, p_held text)
 returns json
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare v text; k text; h text;
begin
  perform set_config('tv.inv_made', '1', true);
  select md5(concat_ws('|',   -- the functions, the weapon types (two hands give more when dismantled), the columns of a template
           (select string_agg(p.xmin::text || p.ctid::text, ',' order by p.oid) from pg_catalog.pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (public.inv_rules())),
           (select string_agg(w.xmin::text || w.ctid::text, ',' order by w.id) from public.weapon_types w),
           (select string_agg(a.xmin::text || a.ctid::text, ',' order by a.attnum) from pg_catalog.pg_attribute a where a.attrelid = 'public.item_templates'::regclass))),
         (select string_agg(concat_ws(' ', i.id, i.xmin, i.ctid, t.xmin, t.ctid, o.xmin, o.ctid), ',' order by i.id)
            from public.inventory i join public.item_templates t on t.id = i.item_id left join public.item_templates o on o.id = i.reforged
           where i.character_id = cid)
    into v, k;
  h := left(encode(decode(md5(concat(v, k)), 'hex'), 'base64'), 7);
  if h = left(p_held, 7) then return null; end if;
  return (
    with things as materialized (
      select i.id, concat_ws(' ', v, i.id, i.xmin, i.ctid, t.xmin, t.ctid, o.xmin, o.ctid) mine, concat_ws(' ', v, 'item', i.id, t.xmin, t.ctid) its, i.equipped, t.slot
        from public.inventory i join public.item_templates t on t.id = i.item_id left join public.item_templates o on o.id = i.reforged
       where i.character_id = cid
    ), bits as materialized (
      select '#' p, 0 what, null::bigint id, left(encode(decode(md5('#' || o.v::text), 'hex'), 'base64'), 7) h, o.v
        from (select coalesce(json_agg(g.id::text order by g.equipped desc, g.slot, g.id), '[]'::json) v from things g) o
      union all
      select '#' || g.id, 1, g.id, left(encode(decode(md5(g.mine), 'hex'), 'base64'), 7), null from things g
      union all
      select '#' || g.id || ' item', 2, g.id, left(encode(decode(md5(g.its), 'hex'), 'base64'), 7), null from things g
    ), old as materialized (
      select g, substr(p_held, 1 + g * 7, 7) h from generate_series(1, length(p_held) / 7 - 1) g
    )
    select json_build_array(h,
             (select coalesce(json_agg(json_build_array(b.p, b.h, case b.what when 0 then b.v
                                 when 1 then (select public.inv_row(i, t, (select o.name from public.item_templates o where o.id = i.reforged)) from public.inventory i join public.item_templates t on t.id = i.item_id where i.id = b.id)
                                 else (select row_to_json(t) from public.inventory i join public.item_templates t on t.id = i.item_id where i.id = b.id) end)), '[]'::json)
                from bits b where not exists (select 1 from old where old.h = b.h)),
             (select coalesce(json_agg(old.g - 1), '[]'::json) from old where not exists (select 1 from bits b where b.h = old.h)),
             (select count(*) from bits)));
end $function$;
revoke all on function public.inv_rules(), public.inv_row(public.inventory, public.item_templates, text), public.inv_list(uuid), public.inv_parts(uuid, text) from public, anon, authenticated;

select pg_temp.patch('public.get_my_state_core()', $a$    -- salvage: only of what is not worn; curse and curse_lift: only of a curse the hero knows about (null otherwise)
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
      from public.inventory i join public.item_templates t on t.id = i.item_id where i.character_id = c.id), '[]'::json) as inventory,$a$,
$b$    case when coalesce(current_setting('tv.inv_held', true), '') = '' then public.inv_list(c.id)
         else public.inv_parts(c.id, substr(current_setting('tv.inv_held', true), 2)) end as inventory,   /* v0420: null = as the player holds it */$b$);

-- What the player holds of the things, said before the state is put together ('+' and the hashes; without it the state has the whole list).
select pg_temp.patch('public.play(jsonb)', $a$        q := public.play_stmt(fn, args);$a$,
$b$        if fn in ('sync', 'get_my_state') and jsonb_typeof(one -> 'p') = 'object' then   /* v0420 */
          perform set_config('tv.inv_held', '+' || case when length((one -> 'p')::text) > 60000 then '' else coalesce(one -> 'p' ->> 'inventory', '') end, true);
        end if;
        q := public.play_stmt(fn, args);$b$);

-- What inv_parts() has cut already goes on as it is.
select pg_temp.patch('public.play_parts(json,jsonb,text)', $a$declare c json; x json; fresh boolean := length(p_held::text) > 60000;$a$,
$b$declare c json; x json; fresh boolean := length(p_held::text) > 60000;
  made text := case when current_setting('tv.inv_made', true) = '1' then 'inventory' end;   /* v0420: inv_parts has cut it already, null = as the player holds it */$b$);
select pg_temp.patch('public.play_parts(json,jsonb,text)', $a$    select e.key k, e.value v, t.plain, case when t.plain then e.value::jsonb end s,$a$,
$b$    select e.key k, e.value v, t.plain, case when t.plain and e.key is distinct from made then e.value::jsonb end s,$b$);
select pg_temp.patch('public.play_parts(json,jsonb,text)', $a$      cross join lateral (select case json_typeof(e.value) when 'object'$a$,
$b$      cross join lateral (select e.key is not distinct from made or case json_typeof(e.value) when 'object'$b$);
select pg_temp.patch('public.play_parts(json,jsonb,text)', $a$     where b.k is null or case when t.plain then$a$,
$b$     where case when t.k is not distinct from made then json_typeof(t.v) <> 'null' when b.k is null then true when t.plain then$b$);

-- ------------------------------------------------------------------------------------------------
-- 5. What locks a table comes last, all of it at once (see 0323)
-- ------------------------------------------------------------------------------------------------
do $do$
declare had text := current_setting('lock_timeout');
begin
  for i in 1 .. 60 loop
    begin
      perform set_config('lock_timeout', '400ms', true);
      lock table public.character_skills, public.hero_pages, public.hero_sigils in share row exclusive mode;
      perform set_config('lock_timeout', had, true);
      return;
    exception when lock_not_available or deadlock_detected then perform pg_sleep(0.3);
    end;
  end loop;
  raise exception 'The tables of the skills were busy for half a minute. Nothing has changed: try again.';
end $do$;

-- What the skills of a fight are remembered from: a change forgets them (passives, level, class and way do so already).
create or replace trigger zz_perk_bonus_forget after insert or delete or update on public.character_skills for each statement execute function public.perk_bonus_forget();
create or replace trigger zz_perk_bonus_forget after insert or delete or update on public.hero_pages for each statement execute function public.perk_bonus_forget();
create or replace trigger zz_perk_bonus_forget after insert or delete or update on public.hero_sigils for each statement execute function public.perk_bonus_forget();

-- New settings called 'tv.…' are wiped between two calls of a batch.
select public.play_gucs_refresh();
