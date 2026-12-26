-- v0.41.6: the hero's state travels light.
--
-- The server's free plan has a small processor, about 170 MB of memory for work, and allows 5 GB of traffic a month. The goal: 60 players
-- and more at once. After everything a player does the game asks for the hero's whole state: over 20 KB, of which one or
-- two hundred bytes are new. Here:
--   1. play() sends only the parts of a big answer that changed (the client says which ones it holds; src/lib/parts.ts), and a turn
--      of a fight does the same. Between two calls of one request a memory of the first is no longer taken for one of the third.
--   2. A hero's bonuses are added up once per request and not some forty times.
--   3. tr_news(): what is new in a language's dictionary (the dictionary itself lies beside the website's files; src/lib/shelf.ts).
--   4. When many heroes come back after hours of Auto-Battle, they are caught up one at a time; everybody else plays on.
--   5. The hero's state says how far the quests are, what is in the pouch and how the running Auto-Battle stands, so that the game
--      need not fetch the city and the list of sessions after every fight; the weather and the monsters of a place are looked up once.
-- The game before this version works with it as it is: whole answers come as they came.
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
-- 1. Only what changed
-- ------------------------------------------------------------------------------------------------

-- c = the things that changed. A number, a yes or no, a short text comes as it is (and the client says it back to tell what it
-- holds); anything else as ["hash", value], and what is big and was held before in pieces: ["hash", pieces, gone, count].
create or replace function public.play_parts(p_res json, p_held jsonb, p_h text default null) returns json
language plpgsql stable set search_path = 'public' as $$
declare c json; x json; fresh boolean := length(p_held::text) > 60000;
begin
  if json_typeof(p_res) = 'array' then p_res := json_build_object('', p_res); end if;      -- a list is a thing without a name
  if p_res is null or json_typeof(p_res) <> 'object' or jsonb_typeof(p_held) <> 'object' then
    return case when p_h is null then json_build_object('d', p_res) else json_build_object('d', p_res, 'h', p_h) end;
  end if;
  with held as materialized (
    select e.key k, case when jsonb_typeof(e.value) = 'string' then e.value #>> '{}' end v, case when jsonb_typeof(e.value) = 'array' then e.value -> 0 end s
      from jsonb_each(case when fresh then '{}'::jsonb else p_held end) e
  ), top as materialized (
    select e.key k, e.value v, t.plain, case when t.plain then e.value::jsonb end s,
           case when not t.plain then left(encode(decode(md5(e.value::text), 'hex'), 'base64'), 7) end h
      from json_each(p_res) e
      cross join lateral (select case json_typeof(e.value) when 'object' then false when 'array' then false when 'string' then length(e.value::text) <= 42 else true end plain) t
  ), news as materialized (
    -- in pieces: what is big and was held before (the first time it goes whole, and most things never change after that)
    -- a fight is another one each time: whole
    select t.k, t.v, t.plain, t.h, substr(b.v, 8) had, case when b.v is not null and not t.plain and length(t.v::text) > 160 and t.k <> 'battle' then json_typeof(t.v) else '-' end how
      from top t left join held b on b.k = t.k
     where b.k is null or case when t.plain then b.s is distinct from t.s else left(b.v, 7) is distinct from t.h end
  ), lists as materialized (
    select n.k, r.v, r.n, r.v ->> 'id' id from news n cross join lateral json_array_elements(n.v) with ordinality r(v, n)
     where n.how = 'array' and json_typeof(n.v -> 0) = 'object'
  ), rows as materialized (       -- lists in which every row is an object with an id of its own
    select l.k from lists l group by l.k
    having bool_and(json_typeof(l.v) = 'object' and position(' ' in coalesce(l.id, ' ')) = 0) and count(distinct l.id) = count(*)
  ), cells as materialized (
    select l.k, l.id, e.key f, e.value::text v, e.n, json_typeof(e.value) = 'object' and length(e.value::text) > 160 big
      from lists l cross join lateral json_each(l.v) with ordinality e(key, value, n) where l.k in (select r.k from rows r)
  ), bits as materialized (
    select b.k, b.p, b.v, left(encode(decode(md5(b.p || '=' || b.v), 'hex'), 'base64'), 7) h from (
      select n.k, '.' || e.key p, e.value::text v from news n cross join lateral json_each(n.v) e where n.how = 'object'
      union all
      select l.k, '#', json_agg(l.id order by l.n)::text from lists l where l.k in (select r.k from rows r) group by l.k
      union all
      select c.k, '#' || c.id, '{' || string_agg(to_json(c.f)::text || ':' || c.v, ',' order by c.n) || '}' from cells c where not c.big group by c.k, c.id
      union all
      select c.k, '#' || c.id || ' ' || c.f, c.v from cells c where c.big) b
  ), old as materialized (
    select n.k, g, substr(n.had, 1 + g * 7, 7) h from news n cross join lateral generate_series(0, length(n.had) / 7 - 1) g where n.how in ('object', 'array')
  ), fresh_bits as materialized (
    select b.k, json_agg(json_build_array(b.p, b.h, b.v::json)) filter (where o.h is null) add, count(*) n from bits b left join old o on o.k = b.k and o.h = b.h group by b.k
  ), gone as materialized (
    select o.k, json_agg(o.g) g from old o left join bits b on b.k = o.k and b.h = o.h where b.h is null group by o.k
  )
  select (select json_object_agg(n.k, case when n.plain then n.v
                                           when f.n is null then json_build_array(n.h, n.v)
                                           else json_build_array(n.h, coalesce(f.add, '[]'::json), coalesce(g.g, '[]'::json), f.n) end)
            from news n left join fresh_bits f on f.k = n.k left join gone g on g.k = n.k),
         (select json_agg(b.k) from held b where not exists (select 1 from top t where t.k = b.k))
    into c, x;
  if c is null and x is null and not fresh then return '{"u":1}'::json; end if;
  return ('{"c":' || coalesce(c::text, '{}') || case when x is not null then ',"x":' || x::text else '' end || case when fresh then ',"z":1' else '' end
          || case when p_h is not null then ',"h":"' || p_h || '"' else '' end || '}')::json;
end $$;
grant execute on function public.play_parts(json, jsonb, text) to authenticated;   -- play() runs as the player

select pg_temp.patch('public.play(jsonb)', $a$        if one ? 'h' then
          h := md5(coalesce(res::text, ''));
          item := case when h = one ->> 'h' then json_build_object('u', 1) else json_build_object('d', res, 'h', h) end;
        else
          item := json_build_object('d', res);
        end if;$a$, $b$        h := case when one ? 'h' then md5(coalesce(res::text, '')) end;
        item := case when h = one ->> 'h' then json_build_object('u', 1)
                     when one ? 'p' then public.play_parts(res, one -> 'p', h)   /* v0416 only what changed */
                     when h is not null then json_build_object('d', res, 'h', h)
                     else json_build_object('d', res) end;$b$);

-- A turn of a fight: 60 of its 75 fields are the same as a turn ago. The client says what it holds of the last one.
drop function if exists public.fight_action(text, integer, bigint);
create or replace function public.fight_action(p_action text, p_since integer default null, p_battle bigint default null, p_held jsonb default null)
 returns json language plpgsql security definer set search_path to 'public' as $$
declare j jsonb;
begin
  j := public.fight_action_v0177(p_action)::jsonb;
  if p_battle is not null and (j ->> 'id')::bigint = p_battle and j ->> 'group_id' is null then
    j := public.log_tail(j, p_since);
  end if;
  if p_held is not null then return public.play_parts(j::json, p_held); end if;
  return j::json;
end $$;
revoke all on function public.fight_action(text, integer, bigint, jsonb) from public, anon;
grant execute on function public.fight_action(text, integer, bigint, jsonb) to authenticated, service_role;

-- The list of finished fights without the hero as they were in them (half of each): only the fight screen reads that, and the game
-- asks for one fight, not for a list, when it has to put a fight that is over back on it.
select pg_temp.patch('public.battles_recent(integer)', $a$jsonb_agg(to_jsonb(b) order by b.id desc)$a$, $b$jsonb_agg(case when p_limit = 1 then to_jsonb(b) else to_jsonb(b) - 'hero' /* v0416 */ end order by b.id desc)$b$);

-- The memory of a request (tv.cs_on) is marked with a number that goes up whenever something may have changed. Between the
-- calls of a batch the number was emptied like every other setting, began at 1 again, and a third call could meet what the
-- first one had written: the hero before the change in the middle. It only ever goes up now.
select pg_temp.patch('public.play_tidy()', $a$   where coalesce(current_setting(g.name, true), '') <> '';$a$, $b$   where g.name <> 'tv.cs_gen' /* v0416 */ and coalesce(current_setting(g.name, true), '') <> '';$b$);

-- ------------------------------------------------------------------------------------------------
-- 2. A hero's bonuses, all at once
-- ------------------------------------------------------------------------------------------------
-- The stat sheet asks for some forty bonuses, and each one looked through trainings, gear, race, kingdom and food again:
-- a quarter of the server's work. While the memory of a request is on (tv.cs_on) they are now added up in one go and kept
-- in the hero's drawer. One by one, as perk_bonus_calc() does it, stays for a single question (and as the yardstick of the
-- test "all bonuses at once"). A new source of a bonus goes into both: perk_bonus_calc() and perk_bonus_sheet().

-- A number out of a JSON value; null when it is something else.
create or replace function public.json_num(v jsonb) returns numeric language plpgsql immutable parallel safe as $$
begin
  if jsonb_typeof(v) = 'number' then return v::numeric; end if;
  if jsonb_typeof(v) = 'string' and (v #>> '{}') ~ '^-?[0-9]+([.][0-9]+)?$' then return (v #>> '{}')::numeric; end if;
  return null;
end $$;

-- What the worn gear adds, key by key (gear_fx() for every key).
create or replace function public.gear_fx_map(cid uuid) returns jsonb
 language plpgsql stable security definer set search_path to 'public' as $$
declare v text; r jsonb; keep boolean := current_setting('tv.cs_on', true) = '1';
begin
  if keep then
    v := public.stats_recall('gf', cid);
    if v is not null then return v::jsonb; end if;
  end if;
  select coalesce(jsonb_object_agg(s.k, least(1000, s.v)), '{}'::jsonb) into r from (
    select x.k, sum(x.v) v from (
      select e.key k, public.json_num(e.value) v
        from public.inventory i cross join lateral jsonb_each(case when jsonb_typeof(i.bonus) = 'object' then i.bonus else '{}'::jsonb end) e
       where i.character_id = cid and i.equipped and coalesce(i.durability, 1) > 0
      union all
      select e.key, public.json_num(e.value) * coalesce(i.quality_mult, 1)
        from public.inventory i join public.item_templates t on t.id = i.item_id
        cross join lateral jsonb_each(case when jsonb_typeof(t.mods) = 'object' then t.mods else '{}'::jsonb end) e
       where i.character_id = cid and i.equipped and coalesce(i.durability, 1) > 0) x
     where x.v is not null group by x.k) s;
  if keep then perform public.stats_remember('gf', cid, r::text); end if;
  return r;
end $$;

create or replace function public.gear_fx(cid uuid, eff text) returns numeric
 language plpgsql stable security definer set search_path to 'public' as $$
begin
  if current_setting('tv.cs_on', true) = '1' then return coalesce((public.gear_fx_map(cid) ->> eff)::numeric, 0); end if;
  return (select least(1000, coalesce(sum(case when i.bonus ? eff then (i.bonus ->> eff)::numeric else 0 end
                                          + case when t.mods ? eff then (t.mods ->> eff)::numeric * coalesce(i.quality_mult, 1) else 0 end), 0))
            from public.inventory i join public.item_templates t on t.id = i.item_id
           where i.character_id = cid and i.equipped and coalesce(i.durability, 1) > 0 and (i.bonus ? eff or t.mods ? eff));
end $$;

-- What race and kingdom add, key by key (race_fx() without the food that side_fx() adds to crafting, gathering and roads).
create or replace function public.race_fx_map(cid uuid) returns jsonb
 language plpgsql stable security definer set search_path to 'public' as $$
begin
  return (select coalesce(jsonb_object_agg(s.k, s.v), '{}'::jsonb) from (
    select x.k, sum(x.v) v from (
      select e.key k, e.value::numeric v from public.characters c join public.races r on r.id = c.race
        cross join lateral jsonb_each(case when jsonb_typeof(r.fx) = 'object' then r.fx else '{}'::jsonb end) e
       where c.id = cid and jsonb_typeof(e.value) = 'number'
      union all
      select e.key, e.value::numeric from public.characters c join public.sides d on d.id = c.side
        cross join lateral jsonb_each(case when jsonb_typeof(d.fx) = 'object' then d.fx else '{}'::jsonb end) e
       where c.id = cid and jsonb_typeof(e.value) = 'number' and e.key <> 'pt_per10') x
     group by x.k) s);
end $$;

-- Every passive bonus of a hero: perk_bonus_calc() for all keys in one go. A key that is missing is 0.
create or replace function public.perk_bonus_sheet(cid uuid) returns jsonb
 language plpgsql stable security definer set search_path to 'public' as $$
declare v text; r jsonb; keep boolean := current_setting('tv.cs_on', true) = '1'; c public.characters; g jsonb;
begin
  if keep then
    v := public.stats_recall('pb', cid);
    if v is not null then return v::jsonb; end if;
  end if;
  select * into c from public.characters where id = cid;
  g := public.gear_fx_map(cid);
  select coalesce(jsonb_object_agg(s.k, s.v), '{}'::jsonb) into r from (
    select x.k, sum(x.v) v from (
      select e.key k, e.value::numeric v from jsonb_each(public.perk_map(cid)) e
      union all   -- lessons of the class (train_bonus)
      select t.effect, ct.rank * t.per_rank from public.character_trainings ct join public.trainings t on t.id = ct.training_id
       where ct.character_id = cid and t.mastery is null and t.kind = 'class' and t.master = c.class and (t.role is null or t.role = c.role)
      union all   -- skill with the weapon and the armor
      select p.k, public.prof_combat_bonus(cid, p.k) from unnest(array['atk_pct', 'spell_pct', 'def_pct']) p(k)
      union all   -- gear
      select e.key, e.value::numeric from jsonb_each(g) e
       where e.key in ('crit_dmg', 'first_strike', 'thorns', 'pet', 'xp_pct', 'gold_pct', 'loot_pct', 'boss_pct', 'def_pct', 'mana_pct',
                       'dmg_fire', 'dmg_frost', 'dmg_lightning', 'dmg_poison', 'dmg_shadow', 'dmg_arcane')
      union all
      select 'atk_pct', (g ->> 'living')::numeric * floor(c.level / 10)
      union all
      select 'pet', (public.role_fx(cid) ->> 'pet')::numeric
      union all   -- race and kingdom
      select e.key, e.value::numeric from jsonb_each(public.race_fx_map(cid)) e
       where e.key in ('a_str', 'a_agi', 'a_int', 'a_vit', 'a_dex', 'a_spi', 'a_res', 'hp_pct', 'dodge', 'def_pct', 'xp_pct', 'gold_pct', 'thorns')
      union all   -- food
      select e.key, public.json_num(e.value) from public.character_meals m join public.dishes d on d.id = m.dish_id
        cross join lateral jsonb_each(public.dish_bonus(d)) e
       where m.character_id = cid and m.since <= public.play_now() and m.until > public.play_now()
         and e.key in ('hp_pct', 'atk_pct', 'def_pct', 'crit', 'dodge', 'mana_pct', 'regen', 'gold_pct')
      union all   -- a victory feast
      select f.k, public.feast_fx(cid) from unnest(array['xp_pct', 'gold_pct']) f(k)) x
     where x.v is not null group by x.k) s;
  if keep then perform public.stats_remember('pb', cid, r::text); end if;
  return r;
end $$;

create or replace function public.perk_bonus(cid uuid, eff text) returns numeric
 language plpgsql stable security definer set search_path to 'public' as $$
begin
  if current_setting('tv.cs_on', true) = '1' then return coalesce((public.perk_bonus_sheet(cid) ->> eff)::numeric, 0); end if;
  return public.perk_bonus_calc(cid, eff);
end $$;

-- The new drawer is emptied with the others.
select pg_temp.patch('public.stats_forget_one(uuid)', $a$array['cs', 'ps', 'pb', 'pm', 'hr', 'so']$a$, $b$array['cs', 'ps', 'pb', 'pm', 'gf', 'hr', 'so']$b$);

-- The readers of many bonuses take the whole sheet once.
do $do$
declare src text := pg_get_functiondef('public.char_stats_calc(uuid)'::regprocedure); s text;
begin
  if position('pb jsonb' in src) > 0 then return; end if;   -- already changed (re-run)
  s := replace(src, 'g record; hi jsonb; gres jsonb;', 'g record; hi jsonb; gres jsonb; pb jsonb; rf jsonb;   /* v0416 all bonuses at once */');
  s := replace(s, $a$  hi := public.gear_info(cid);
$a$, $b$  hi := public.gear_info(cid);
  pb := public.perk_bonus_sheet(cid); rf := public.race_fx_map(cid);
$b$);
  s := regexp_replace(s, $r$public\.perk_bonus\(cid, '([a-z_]+)'\)$r$, $r$coalesce((pb ->> '\1')::numeric, 0)$r$, 'g');
  s := regexp_replace(s, $r$public\.race_fx\(cid, '([a-z_]+)'\)$r$, $r$coalesce((rf ->> '\1')::numeric, 0)$r$, 'g');
  s := replace(s, $a$public.race_fx(cid, 'res_' || t)$a$, $b$coalesce((rf ->> ('res_' || t))::numeric, 0)$b$);
  if position('pb jsonb' in s) = 0 or position('pb := ' in s) = 0 or s ~ 'public\.(perk_bonus|race_fx)\(' then raise exception 'char_stats_calc: not all bonuses were found'; end if;
  execute s;
end $do$;

create or replace function public.perk_set_calc(cid uuid)
 returns table(crit_dmg numeric, lifesteal numeric, first_strike numeric, double_strike numeric, thorns numeric, weaken numeric, pet numeric,
               xp_pct numeric, gold_pct numeric, loot_pct numeric, boss_pct numeric, hunt_speed numeric)
 language plpgsql stable security definer set search_path to 'public' as $$
declare b jsonb := public.perk_bonus_sheet(cid);
begin
  crit_dmg := coalesce((b ->> 'crit_dmg')::numeric, 0);
  lifesteal := coalesce((b ->> 'lifesteal')::numeric, 0);   /* v0190 */
  first_strike := coalesce((b ->> 'first_strike')::numeric, 0);
  double_strike := public.soft_log(coalesce((b ->> 'double_strike')::numeric, 0), 0.50);
  thorns := coalesce((b ->> 'thorns')::numeric, 0);
  weaken := public.soft_up(coalesce((b ->> 'weaken')::numeric, 0), 0.50);
  pet := coalesce((b ->> 'pet')::numeric, 0);
  xp_pct := coalesce((b ->> 'xp_pct')::numeric, 0);
  gold_pct := coalesce((b ->> 'gold_pct')::numeric, 0);
  loot_pct := coalesce((b ->> 'loot_pct')::numeric, 0);
  boss_pct := coalesce((b ->> 'boss_pct')::numeric, 0);
  hunt_speed := public.soft_up(coalesce((b ->> 'hunt_speed')::numeric, 0), 0.40);
  return next;
end $$;

create or replace function public.combat_extra(cid uuid) returns jsonb
 language plpgsql stable security definer set search_path to 'public' as $$
declare b jsonb := public.perk_bonus_sheet(cid); g jsonb := public.gear_fx_map(cid);
begin
  return jsonb_build_object(
    'spell_dmg', public.soft_log(coalesce((b ->> 'spell_dmg')::numeric, 0) + coalesce((g ->> 'spell_dmg')::numeric, 0), 1.0),
    'skill_dmg', public.soft_log(coalesce((b ->> 'skill_dmg')::numeric, 0) + coalesce((g ->> 'skill_dmg')::numeric, 0), 1.0),
    'cdr',       coalesce((b ->> 'cdr')::numeric, 0) + coalesce((g ->> 'cdr')::numeric, 0),            /* v0190: bent in skill_cd_after */
    'cdr_magic', coalesce((b ->> 'cdr_magic')::numeric, 0) + coalesce((g ->> 'cdr_magic')::numeric, 0),
    'cdr_skill', coalesce((b ->> 'cdr_skill')::numeric, 0) + coalesce((g ->> 'cdr_skill')::numeric, 0));
end $$;

-- Small formulas that the server could not put in line with their callers: each call as SQL cost as much as ten in PL/pgSQL.
create or replace function public.soft_log(x numeric, k numeric) returns numeric language plpgsql immutable as $$
begin
  if x is null then return null; end if;
  if x <= k or k <= 0 then return x; end if;
  return k + k * ln(1 + (least(x, 1e12) - k) / k);
end $$;
create or replace function public.soft_up(x numeric, k numeric) returns numeric language plpgsql immutable as $$
begin
  if x is null then return null; end if;
  if x <= k then return x; end if;
  return 1 - (1 - k) * (1 - k) / ((1 - k) + (x - k));
end $$;
create or replace function public.soft_half(x numeric, k numeric) returns numeric language plpgsql immutable as $$
begin
  if x is null then return null; end if;
  if x <= k then return x; end if;
  return k + (x - k) * 0.5;
end $$;
create or replace function public.has_titan_grip(cid uuid) returns boolean
 language plpgsql stable security definer set search_path to 'public' as $$
begin
  return 'titans_grip' = any (public.hero_rules(cid));
end $$;
create or replace function public.zone_safe(z public.zones) returns boolean language plpgsql stable as $$
begin
  if coalesce(z.city, false) or z.trade is not null or z.settlement is not null or coalesce(z.site = 'safe', false) then return true; end if;
  return exists (select 1 from public.settlements s where s.site = z.id);
end $$;

-- ------------------------------------------------------------------------------------------------
-- 3. New words, not the whole dictionary
-- ------------------------------------------------------------------------------------------------
-- The Ukrainian dictionary has 54,000 texts: 8.9 MB, 3.4 MB of traffic. After every release each player who plays in Ukrainian
-- fetched all of it for a few dozen new sentences, and the server worked 3 to 7 seconds on each copy. Now a device says how old
-- its copy is and gets what came since; a new device takes the bulk from the website's own files (src/lib/shelf.ts).

-- Words that were taken out, and when: a copy on a device has to lose them too.
create table if not exists public.translations_gone (
  lang text not null, section text not null, key text not null, at timestamptz not null default now(),
  primary key (lang, section, key)
);
alter table public.translations_gone enable row level security;
revoke all on public.translations_gone from public, anon, authenticated;
create index if not exists translations_news on public.translations (lang, updated_at);

create or replace function public.translations_touch() returns trigger language plpgsql set search_path = 'public' as $$
begin
  if tg_op = 'INSERT' or (new.text, new.source) is distinct from (old.text, old.source) then new.updated_at := clock_timestamp(); end if;
  return new;
end $$;
create or replace function public.translations_note_gone() returns trigger language plpgsql security definer set search_path = 'public' as $$
begin
  insert into public.translations_gone (lang, section, key, at)
  select o.lang, o.section, o.key, clock_timestamp() from gone_rows o
   where exists (select 1 from public.languages l where l.code = o.lang)          -- (not when the whole language goes)
  on conflict (lang, section, key) do update set at = excluded.at;
  return null;
end $$;
drop trigger if exists translations_touch on public.translations;
create trigger translations_touch before insert or update on public.translations for each row execute function public.translations_touch();
drop trigger if exists translations_note_gone on public.translations;
create trigger translations_note_gone after delete on public.translations referencing old table as gone_rows for each statement execute function public.translations_note_gone();

-- What came into a dictionary since p_since (all of it when null), 3,000 texts at a time: `next` goes into p_after for the
-- next page. `at` of the first page is the p_since of the next visit. A quarter of an hour is asked for twice, because a
-- release that ran for some minutes writes earlier times than it shows up.
create or replace function public.tr_news(p_lang text, p_rev bigint default null, p_since timestamptz default null, p_after text[] default null)
 returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare l public.languages; since timestamptz := p_since - interval '15 minutes'; s0 text := coalesce(p_after[1], ''); k0 text := coalesce(p_after[2], '');
  ui jsonb; content jsonb; code jsonb; n int; s1 text; k1 text; gone jsonb;
begin
  select * into l from public.languages x where x.code = p_lang;
  if not found or (not l.published and not public.is_admin()) then
    raise exception 'Unknown language %', p_lang using detail = public.err_ev('e_unknown_language', jsonb_build_array(p_lang));
  end if;
  if p_rev = l.rev and p_after is null then return jsonb_build_object('rev', l.rev, 'same', true); end if;
  if since is null then
    select jsonb_object_agg(q.key, q.text) filter (where q.section = 'ui'), jsonb_object_agg(q.key, q.text) filter (where q.section = 'content'),
           jsonb_object_agg(q.key, jsonb_build_array(q.text, q.source)) filter (where q.section = 'code'), count(*), (array_agg(q.section order by q.section desc, q.key desc))[1], (array_agg(q.key order by q.section desc, q.key desc))[1]
      into ui, content, code, n, s1, k1
      from (select t.section, t.key, t.text, t.source from public.translations t
             where t.lang = p_lang and (t.section, t.key) > (s0, k0) order by t.section, t.key limit 3000) q;
  else
    select jsonb_object_agg(q.key, q.text) filter (where q.section = 'ui'), jsonb_object_agg(q.key, q.text) filter (where q.section = 'content'),
           jsonb_object_agg(q.key, jsonb_build_array(q.text, q.source)) filter (where q.section = 'code'), count(*), (array_agg(q.section order by q.section desc, q.key desc))[1], (array_agg(q.key order by q.section desc, q.key desc))[1]
      into ui, content, code, n, s1, k1
      from (select t.section, t.key, t.text, t.source from public.translations t
             where t.lang = p_lang and t.updated_at > since and (t.section, t.key) > (s0, k0) order by t.section, t.key limit 3000) q;
    if p_after is null then select jsonb_agg(jsonb_build_array(g.section, g.key)) into gone from public.translations_gone g where g.lang = p_lang and g.at > since; end if;
  end if;
  return jsonb_strip_nulls(jsonb_build_object('rev', l.rev,
    'at', now(),
    'ui', ui, 'content', content, 'code', code, 'gone', gone, 'next', case when n = 3000 then jsonb_build_array(s1, k1) end));
end $$;
revoke all on function public.tr_news(text, bigint, timestamptz, text[]) from public;
grant execute on function public.tr_news(text, bigint, timestamptz, text[]) to anon, authenticated, service_role;
-- (the start page is translated for visitors too: one more on the list of what may be called without an account)
create or replace function public.visitor_functions() returns text[] language sql immutable set search_path = '' as $$
  select array['before_request', 'content_revs', 'hidden_from_me', 'login_email', 'report_error', 'tr_dict', 'tr_languages', 'tr_news', 'wanderer_open']
$$;

-- ------------------------------------------------------------------------------------------------
-- 4. A crowd that comes back at once
-- ------------------------------------------------------------------------------------------------
-- What a hero did on Auto-Battle or at work while the game was closed is played out when the player opens it again: up to some
-- seconds of work after a night. After an outage everybody does that in the same minute, and nobody else got an answer. Now one hero at a
-- time is caught up when it is more than a few minutes; the others see their hero at once, are told to ask again in a while
-- (catch_wait, in seconds), and the ones who play do not notice.
select pg_temp.patch('public.sync_core_v0166()', $a$    select * into c from public.characters where id = c.id;
    -- v0.14.9: the stat sheet$a$, $b$    select * into c from public.characters where id = c.id;
    if i = 1 and c.action in ('hunt', 'gather') and c.action_ends_at < now() - interval '3 minutes' and not pg_try_advisory_xact_lock(4321, 1) then   /* v0416 */
      perform set_config('tv.sync_behind', '1', true), set_config('tv.sync_wait', '6', true);
      exit;
    end if;
    -- v0.14.9: the stat sheet$b$);
select pg_temp.patch('public.sync_v0123()', $a$  perform set_config('tv.sync_behind', '0', true);$a$, $b$  perform set_config('tv.sync_behind', '0', true), set_config('tv.sync_wait', '', true) /* v0416 */;$b$);
select pg_temp.patch('public.sync_v0123()', $a$then (r::jsonb || '{"catching_up": true}'::jsonb)::json else r end$a$, $b$then (r::jsonb || '{"catching_up": true}'::jsonb
                             || jsonb_strip_nulls(jsonb_build_object('catch_wait', nullif(current_setting('tv.sync_wait', true), '')::int)) /* v0416 */)::json else r end$b$);

-- ------------------------------------------------------------------------------------------------
-- 5. Asked less often, answered faster
-- ------------------------------------------------------------------------------------------------
-- After every fight the game fetched the whole city again (quests on offer, shelves, prices): a tenth of the server's work. What
-- a fight changes there is how far the quests are and what is left in the pouch, so the hero's own state carries both now, and the
-- city is only fetched when something else changed (src/lib/citykey.ts). The same for the count of a running Auto-Battle, which was
-- a request of its own after every fight.
select pg_temp.patch('public.get_my_state_core()',
$a$    coalesce((select json_object_agg(resource_id, qty) from public.character_resources where character_id = c.id), '{}'::json) as resources,$a$,
$b$    coalesce((select json_object_agg(resource_id, qty) from public.character_resources where character_id = c.id), '{}'::json) as resources,
    coalesce((select json_object_agg(cq.quest_id, json_build_array(cq.status, cq.progress) order by cq.quest_id) from public.character_quests cq
               where cq.character_id = c.id and cq.status in ('active', 'ready')), '{}'::json) as quests_now,   /* v0416 */
    coalesce((select json_object_agg(p.consumable_id, p.qty order by p.consumable_id) from public.character_consumables p where p.character_id = c.id and p.qty > 0), '{}'::json) as pouch,
    case when c.auto_monster is not null then (select to_jsonb(a) - '{sample,sample_sig,sample_ctx}'::text[] from public.auto_sessions a
      where a.character_id = c.id and a.ended_at is null order by a.id desc limit 1) end as tally,$b$);

-- Who lives in a place was looked up by reading all 5,900 monsters.
create index if not exists monsters_zone on public.monsters (zone_id);
-- Which quests a kill counts for: from the hero's few open quests, not from all there are.
select pg_temp.patch('public.kill_credit(uuid,jsonb,text)', $a$                                  or (q2.reward_class is not null and m.level >= tl)
           where e.value::int > 0$a$, $b$                                  or (q2.reward_class is not null and m.level >= tl)
            join public.character_quests mine on mine.quest_id = q2.id and mine.character_id = cid and mine.status = 'active'   /* v0416 */
           where e.value::int > 0$b$);

-- The weather of a land at a moment is the same however often one request asks.
select pg_temp.patch('public.weather_at(text,timestamptz)', $a$declare r public.regions; u numeric; s text; pick text;
begin
  if not public.clime_on() then return 'clear'; end if;$a$, $b$declare r public.regions; u numeric; s text; pick text; k0 text := p_region || '@' || extract(epoch from t) || '=';   /* v0416 */
begin
  if not public.clime_on() then return 'clear'; end if;
  if starts_with(current_setting('tv.weather', true), k0) then return substr(current_setting('tv.weather', true), length(k0) + 1); end if;$b$);
select pg_temp.patch('public.weather_at(text,timestamptz)', $a$  return coalesce(pick, 'clear');$a$, $b$  perform set_config('tv.weather', k0 || coalesce(pick, 'clear'), true) /* v0416 */;
  return coalesce(pick, 'clear');$b$);
select pg_temp.patch('public.weather_forget()', $a$  delete from public.weather_now where true;$a$, $b$  delete from public.weather_now where true;
  perform set_config('tv.weather', '', true);   /* v0416 */$b$);

-- The hero's camp, once for each answer instead of six times; and with a plan that is kept.
create or replace function public.hero_pitch(c public.characters) returns timestamptz language plpgsql stable security definer set search_path = 'public' as $$
begin
  if c.group_auto is not null or c.action = 'travel' then return null; end if;
  return (select max(k.lit_until) from public.camps k where (k.owner_id = c.id or k.id = c.camp_sit) and k.zone_id = c.location);
end $$;
create or replace function public.camp_json(cid uuid) returns jsonb language plpgsql stable security definer set search_path = 'public' as $$
begin
  return (select jsonb_build_object('id', k.id, 'zone', k.zone_id, 'zone_name', z.name, 'region', z.region,
           'lit_until', k.lit_until, 'lit', k.lit_until > now(), 'made_at', k.made_at,
           'here', k.zone_id = ch.location and coalesce(ch.action, '') <> 'travel', 'open_to', k.open_to, 'gear', k.gear,
           'guests', (select count(*) from public.characters g where g.camp_sit = k.id and g.location = k.zone_id))
    from public.camps k join public.zones z on z.id = k.zone_id join public.characters ch on ch.id = k.owner_id
   where k.owner_id = cid);
end $$;
create or replace function public.camp_kit_json(cid uuid) returns jsonb language plpgsql stable security definer set search_path = 'public' as $$
begin
  return (select coalesce(jsonb_agg(jsonb_build_object('id', i.id, 'item_id', t.id, 'name', t.name, 'kind', t.camp_kind, 'tier', t.tool_tier,
                                               'packed', i.equip_slot is not null)
                            order by t.camp_kind, i.equip_slot is null, t.tool_tier desc, i.id), '[]'::jsonb)
    from public.inventory i join public.item_templates t on t.id = i.item_id
   where i.character_id = cid and t.slot = 'camp');
end $$;
select pg_temp.patch('public.clime_state(uuid)', $a$  n0 date; half interval;
begin$a$, $b$  n0 date; half interval; pitch timestamptz;   /* v0416 */
begin$b$);
select pg_temp.patch('public.clime_state(uuid)', $a$  if public.hero_pitch(c) > now() then  /* v0322 camps */$a$, $b$  pitch := public.hero_pitch(c);
  if pitch > now() then  /* v0322 camps */$b$);
select pg_temp.patch('public.clime_state(uuid)', $a$coalesce(public.hero_pitch(c) > now(), false),
    'pitched', coalesce(public.hero_pitch(c) > now(), false),$a$, $b$coalesce(pitch > now(), false),
    'pitched', coalesce(pitch > now(), false),$b$);
select pg_temp.patch('public.clime_state(uuid)', $a$case when public.hero_pitch(c) is not null then$a$, $b$case when pitch is not null then$b$);

select public.play_gucs_refresh();     -- (the settings above belong to one call of a batch)
-- ---- Ukrainian (written by scripts/l10n0321/gen.mjs) ----
drop function if exists pg_temp.names(text, text);
create function pg_temp.names(p_lang text, t text) returns text language plpgsql as $$
declare m text;
begin
  for m in select distinct x[1] from regexp_matches(t, '\{\{([^}]+)\}\}', 'g') x loop
    t := replace(t, '{{' || m || '}}', coalesce((select tr.text from public.translations tr
           where tr.lang = p_lang and tr.section = 'content' and tr.key = m and tr.text <> ''), m));
  end loop;
  return t;
end $$;

-- Interface, patch notes and journal lines (6)
with t(k, uk, src) as (values
  ('Many heroes came back at the same moment, so they take turns. Yours is in line.', 'Багато героїв повернулося в одну мить, тож вони чекають своєї черги. Твій теж у черзі.', 'Many heroes came back at the same moment, so they take turns. Yours is in line.'),
  ('Travelling Light', 'Мандруємо без зайвого', 'Travelling Light'),
  ('After every step and every blow the server now sends only what has changed, not your whole hero again. The game needs about a third of the traffic it needed before, which helps most on a phone with mobile data.', 'Після кожного кроку й кожного удару сервер тепер надсилає лише те, що змінилося, а не всього героя наново. Грі треба приблизно третина колишнього трафіку, і найбільше це допоможе на телефоні з мобільним інтернетом.', 'After every step and every blow the server now sends only what has changed, not your whole hero again. The game needs about a third of the traffic it needed before, which helps most on a phone with mobile data.'),
  ('After an update the game no longer loads the whole dictionary and the whole world again, only what is new in them. So the server keeps up when everybody reloads at the same moment.', 'Після оновлення гра більше не завантажує знову весь словник і весь світ, а лише те, що в них нового. Тож сервер встигає, навіть коли всі перезавантажують гру в одну мить.', 'After an update the game no longer loads the whole dictionary and the whole world again, only what is new in them. So the server keeps up when everybody reloads at the same moment.'),
  ('When many heroes come back at the same moment after hours of Auto-Battle, the server works out their hours one hero after another. The window about it tells you when yours is in line, and everybody else plays on.', 'Коли багато героїв повертаються в одну мить після годин Автобою, сервер вираховує їхні години по черзі, герой за героєм. Вікно про це підкаже, коли твій герой чекає своєї черги, а всі інші грають далі.', 'When many heroes come back at the same moment after hours of Auto-Battle, the server works out their hours one hero after another. The window about it tells you when yours is in line, and everybody else plays on.'),
  ('Fixed: after you changed gear or spent a point, attack and health could now and then stay as they were until your next action.', 'Виправлено: коли ти змінюєш спорядження чи вкладаєш очко, атака й здоров’я більше не лишаються старими аж до наступної дії. Інколи таке траплялося.', 'Fixed: after you changed gear or spent a point, attack and health could now and then stay as they were until your next action.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, 'v0.41.6 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
