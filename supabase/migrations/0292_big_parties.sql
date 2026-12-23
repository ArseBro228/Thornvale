-- v0.38.4 "Warbands": parties of up to 20 heroes (Arsen, 2026-12-23: "I want to make it at least to 20 people",
-- "but with many people in party they must have debuff to loot (xp, resources, gold and etc.)"). Re-runnable.
--
-- Up to four heroes nothing changes. Rules in docs/DEVELOPMENT.md "Big parties".

drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare d text := pg_get_functiondef(fn);
begin
  if position(b in d) > 0 then return; end if;
  if position(a in d) = 0 then raise exception 'patch: text not found in %: %', fn, a; end if;
  execute replace(d, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. Twenty heroes, in a party and in a fight that somebody called for help in.
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.party_max() returns int language sql immutable as $$ select 20 $$;
create or replace function public.help_max() returns int language sql immutable as $$ select 20 $$;

insert into public.combat_tune (key, val, note) values
  ('party_full', 4, 'a party of up to this many heroes is met and paid as before'),
  ('party_eff', 0.95, 'XP, gold, spoils and chances to find something: x this for every hero past party_full'),
  ('party_hp_more', 1.5, 'health of a monster, in parts of its own, for every hero past party_full (0.75 for the ones before)'),
  ('party_atk_more', 0.05, 'its blows are harder by this part for every hero past party_full who still stands'),
  ('giant_blow_more', 0.25, 'the great blow grows by this part for every hero past party_full')
on conflict (key) do nothing;

-- ---------------------------------------------------------------------------------------------------------------
-- 2. A monster keeps up with a big party. Past four heroes blessings, party heals and shields add up, so every one of them counts double:
--    twice the health per hero, one strike a turn for every two heroes, harder blows.
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.group_hp(m public.monsters, n int) returns int language plpgsql stable set search_path to 'public' as $$
declare k int := case when cardinality(m.tricks) > 0 then greatest(n, public.ct('giant_min')::int) else n end; f int := public.ct('party_full')::int;
begin
  return least(2000000000, round(m.hp * (1 + 0.75 * (least(k, f) - 1) + public.ct('party_hp_more') * greatest(0, k - f))))::int;
end $$;
create or replace function public.group_strikes(m public.monsters, n int) returns int language sql immutable set search_path to 'public' as $$
  select greatest(case when n >= 3 or cardinality(m.tricks) > 0 then 2 else 1 end, n / 2)
$$;
-- How much harder it hits a party of which n still stand.
create or replace function public.group_atk(n int) returns numeric language plpgsql stable set search_path to 'public' as $$
begin
  return 1 + public.ct('party_atk_more') * greatest(0, n - public.ct('party_full'));
end $$;

-- The turn of the monster: its strikes get fewer again when heroes fall (never less than two), and every blow has group_atk() behind it.
select pg_temp.patch('public.party_monster_turn(public.party_fights)', $a$n0 int; lg jsonb;$a$, $b$n0 int; stand int; hard numeric; atk0 numeric; /* big parties */ lg jsonb;$b$);
select pg_temp.patch('public.party_monster_turn(public.party_fights)', $a$then 0 else g.strikes end loop$a$, $b$then 0 when g.strikes > 2 then greatest(2, least(g.strikes, (stand + 1) / 2)) else g.strikes end loop$b$);
select pg_temp.patch('public.party_monster_turn(public.party_fights)', $a$  weak := g.m_weak_turns;
$a$, $b$  weak := g.m_weak_turns;
  select count(*)::int into stand from public.battles where group_id = g.id and status = 'active';
  hard := public.group_atk(stand);   /* big parties */
$b$);
select pg_temp.patch('public.party_monster_turn(public.party_fights)', $a$    b := public.battle_monster_strike(b);
$a$, $b$    atk0 := b.monster_atk; b.monster_atk := round(atk0 * hard, 2);
    b := public.battle_monster_strike(b);
    b.monster_atk := atk0;
$b$);
select pg_temp.patch('public.giant_act(public.party_fights)', $a$      part := public.ct('giant_blow') * soft / greatest(1, cardinality(who));$a$,
$b$      part := public.ct('giant_blow') * soft / greatest(1, cardinality(who))
              * (1 + public.ct('giant_blow_more') * greatest(0, (select count(*) from public.battles x where x.group_id = g.id and x.status = 'active') - public.ct('party_full')));   /* big parties */$b$);
select pg_temp.patch('public.giant_act(public.party_fights)', $a$      part := public.ct('giant_sweep') * soft;$a$, $b$      part := public.ct('giant_sweep') * soft * public.group_atk(cardinality(who));   /* big parties */$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 3. The bigger the party, the smaller everybody's share of what it earns.
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.party_share(n int) returns numeric language plpgsql stable set search_path to 'public' as $$
begin
  return round(power(public.ct('party_eff'), greatest(0, coalesce(n, 1) - public.ct('party_full'))), 4);
end $$;
-- Of a fight: everybody who took part counts, also who fell or fled before the end.
create or replace function public.loot_share(b public.battles) returns numeric language plpgsql stable security definer set search_path to 'public' as $$
begin
  if b.group_id is null then return 1; end if;
  return public.party_share((select count(*)::int from public.battles x where x.group_id = b.group_id));
end $$;
-- How many of n rolls a hero of this fight gets. No dice while the share is whole.
create or replace function public.loot_rolls(b public.battles, n int) returns int language plpgsql volatile security definer set search_path to 'public' as $$
declare s numeric := public.loot_share(b);
begin
  if s >= 1 then return n; end if;
  return floor(n * s + public.rnd())::int;
end $$;

-- XP and gold are in xp_share and gold_share of every hero, from the start of the fight and again when somebody joins.
select pg_temp.patch('public.party_start_fight_v0215(text)', $a$xp_share = 1, gold_share = 0.75,$a$, $b$xp_share = public.party_share(n), gold_share = round(0.75 * public.party_share(n), 4),$b$);
select pg_temp.patch('public.join_fight_v0215(bigint)', $a$  update public.battles set xp_share = 1, gold_share = 0.75, log = g.log where group_id = g.id and status = 'active';$a$,
$b$  n := (select count(*) from public.battles where group_id = g.id);   /* big parties: a smaller share past four heroes */
  update public.battles set xp_share = public.party_share(n), gold_share = round(0.75 * public.party_share(n), 4), log = g.log where group_id = g.id and status = 'active';$b$);

-- Group Auto-Battle already takes 5% for every hero from the first one on (farm_eff), so gear drops are not cut twice.
select pg_temp.patch('public.battle_conclude(public.battles)', $a$coalesce(nullif(current_setting('tv.farm_eff', true), '')::numeric, 1)$a$, $b$coalesce(nullif(current_setting('tv.farm_eff', true), '')::numeric, public.loot_share(b))$b$);
select pg_temp.patch('public.battle_conclude(public.battles)', $a$    if b.kind = 'boss' then
      select t.* into loot from$a$, $b$    if b.kind = 'boss' and public.loot_rolls(b, 1) = 0 then null;   /* big parties: not everybody finds something */
    elsif b.kind = 'boss' then
      select t.* into loot from$b$);
select pg_temp.patch('public.battle_material_drop()', $a$public.prof_gain(new.character_id, pr, 2 * public.tier_xp(tier));$a$, $b$public.prof_gain(new.character_id, pr, greatest(1, round(2 * public.tier_xp(tier) * public.loot_share(new)))::int);$b$);
select pg_temp.patch('public.battle_material_drop()', $a$public.prof_gain(new.character_id, pr, public.tier_xp(tier));$a$, $b$public.prof_gain(new.character_id, pr, greatest(1, round(public.tier_xp(tier) * public.loot_share(new)))::int);$b$);
select pg_temp.patch('public.battle_material_drop()', $a$  perform public.monster_food(new);$a$, $b$  if public.loot_rolls(new, 1) > 0 then perform public.monster_food(new); end if;$b$);
select pg_temp.patch('public.battle_material_drop()', $a$new.kind, case when new.m_state ? 'gi' then 3 else 1 end))$a$, $b$new.kind, public.loot_rolls(new, case when new.m_state ? 'gi' then 3 else 1 end)))$b$);
select pg_temp.patch('public.battle_unarmed_xp()', $a$2 * public.tier_xp(public.level_tier(coalesce(new.monster_level, 1))));$a$, $b$greatest(1, round(2 * public.tier_xp(public.level_tier(coalesce(new.monster_level, 1))) * public.loot_share(new)))::int);$b$);
select pg_temp.patch('public.battle_rune_drop()', $a$public.rnd() >= 0.12 then$a$, $b$public.rnd() >= 0.12 * public.loot_share(new) then$b$);
select pg_temp.patch('public.battle_oath_drop()', $a$new.monster_id, 1);$a$, $b$new.monster_id, public.loot_rolls(new, 1));$b$);
select pg_temp.patch('public.battle_charter_drop()', $a$new.monster_id, 1);$a$, $b$new.monster_id, public.loot_rolls(new, 1));$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 4. The server's work. The stat sheet, the sums of all bonuses, the rules and the Sigils of a hero are remembered
--    inside one transaction (tv.cs_on). Until now for ONE hero at a time, so a fight of a group worked everything
--    out again at every change of hero. Now there are 256 drawers, one hero each; a hero in the wrong drawer only
--    costs the work of before. A value is '<generation>|<hero>|<json>': stats_forget() starts a new generation.
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.stats_recall(kind text, cid uuid) returns text language plpgsql stable as $$
declare v text := current_setting('tv.' || kind || '_' || (hashtext(cid::text) & 255), true); k text;
begin
  if v is null or v = '' then return null; end if;
  k := coalesce(current_setting('tv.cs_gen', true), '') || '|' || cid || '|';
  if starts_with(v, k) then return substr(v, length(k) + 1); end if;
  return null;
end $$;
create or replace function public.stats_remember(kind text, cid uuid, v text) returns void language plpgsql as $$
begin
  perform set_config('tv.' || kind || '_' || (hashtext(cid::text) & 255), coalesce(current_setting('tv.cs_gen', true), '') || '|' || cid || '|' || v, true);
end $$;
create or replace function public.stats_forget() returns void language plpgsql as $$
begin
  perform set_config('tv.cs_gen', (coalesce(nullif(current_setting('tv.cs_gen', true), ''), '0')::bigint + 1)::text, true);
end $$;
-- Something about one hero changed: only that hero is worked out again.
create or replace function public.stats_forget_one(cid uuid) returns void language plpgsql as $$
declare k text; s text := '_' || (hashtext(cid::text) & 255);
begin
  foreach k in array array['cs', 'ps', 'pb', 'pm', 'hr', 'so'] loop
    if coalesce(current_setting('tv.' || k || s, true), '') <> '' then perform set_config('tv.' || k || s, '', true); end if;
  end loop;
end $$;

select pg_temp.patch('public.char_stats(uuid)', $a$          if current_setting('tv.cs_id', true) = cid::text then
            v := current_setting('tv.cs_val', true);
          end if;
$a$, $b$          v := public.stats_recall('cs', cid);   /* v0292 a drawer per hero */
$b$);
select pg_temp.patch('public.char_stats(uuid)', $a$          perform set_config('tv.cs_id', cid::text, true);
          perform set_config('tv.cs_val', j::text, true);
$a$, $b$          perform public.stats_remember('cs', cid, j::text);
$b$);
select pg_temp.patch('public.perk_set(uuid)', $a$          if current_setting('tv.ps_id', true) = cid::text then
            v := current_setting('tv.ps_val', true);
          end if;
$a$, $b$          v := public.stats_recall('ps', cid);   /* v0292 a drawer per hero */
$b$);
select pg_temp.patch('public.perk_set(uuid)', $a$          perform set_config('tv.ps_id', cid::text, true);
          perform set_config('tv.ps_val', j::text, true);
$a$, $b$          perform public.stats_remember('ps', cid, j::text);
$b$);
select pg_temp.patch('public.perk_bonus_v0110(uuid,text)', $a$    if current_setting('tv.pm_id', true) = cid::text then
      v := nullif(current_setting('tv.pm_val', true), '');
    end if;
$a$, $b$    v := public.stats_recall('pm', cid);   /* v0292 a drawer per hero */
$b$);
select pg_temp.patch('public.perk_bonus_v0110(uuid,text)', $a$      perform set_config('tv.pm_id', cid::text, true);
      perform set_config('tv.pm_val', j::text, true);
$a$, $b$      perform public.stats_remember('pm', cid, j::text);
$b$);
create or replace function public.perk_bonus(cid uuid, eff text) returns numeric language plpgsql stable security definer set search_path to 'public' as $$
declare j jsonb; r numeric;
begin
  if current_setting('tv.cs_on', true) = '1' then
    j := coalesce(public.stats_recall('pb', cid)::jsonb, '{}'::jsonb);   /* v0292 a drawer per hero */
    r := (j ->> eff)::numeric;
    if r is not null then return r; end if;
    r := public.perk_bonus_calc(cid, eff);
    -- read again: working it out may have remembered others
    perform public.stats_remember('pb', cid, (coalesce(public.stats_recall('pb', cid)::jsonb, '{}'::jsonb) || jsonb_build_object(eff, r))::text);
    return r;
  end if;
  return public.perk_bonus_calc(cid, eff);
end $$;
select pg_temp.patch('public.hero_rules(uuid)', $a$#variable_conflict use_column
begin
  return ($a$, $b$#variable_conflict use_column
declare v text; r text[];   /* v0292 a drawer per hero */
begin
  if current_setting('tv.cs_on', true) = '1' then
    v := public.stats_recall('hr', cid);
    if v is not null then return v::text[]; end if;
  end if;
  r := ($b$);
select pg_temp.patch('public.hero_rules(uuid)', $a$  ) q(v) limit 1);
end$a$, $b$  ) q(v) limit 1);
  if current_setting('tv.cs_on', true) = '1' then perform public.stats_remember('hr', cid, r::text); end if;
  return r;
end$b$);
select pg_temp.patch('public.sigils_owned(uuid)', $a$#variable_conflict use_column
begin
  return ($a$, $b$#variable_conflict use_column
declare v text; r text[];   /* v0292 a drawer per hero */
begin
  if current_setting('tv.cs_on', true) = '1' then
    v := public.stats_recall('so', cid);
    if v is not null then return v::text[]; end if;
  end if;
  r := ($b$);
select pg_temp.patch('public.sigils_owned(uuid)', $a$x);   -- v0.34.8: bound ones
end$a$, $b$x);   -- v0.34.8: bound ones
  if current_setting('tv.cs_on', true) = '1' then perform public.stats_remember('so', cid, r::text); end if;
  return r;
end$b$);
select pg_temp.patch('public.char_stats_forget()', $a$perform public.stats_forget();$a$, $b$perform public.stats_forget_one(new.id);$b$);
select pg_temp.patch('public.char_stats_forget_gear()', $a$      if coalesce(case when tg_op = 'DELETE' then old.equipped else new.equipped end, false) then
        perform public.stats_forget();$a$, $b$      if coalesce(case when tg_op = 'DELETE' then old.equipped else new.equipped end, false) then
        perform public.stats_forget_one(case when tg_op = 'DELETE' then old.character_id else new.character_id end);$b$);
select pg_temp.patch('public.char_stats_forget_gear()', $a$(coalesce(new.durability, 1) > 0)) then
      perform public.stats_forget();$a$, $b$(coalesce(new.durability, 1) > 0)) then
      perform public.stats_forget_one(new.character_id);
      if old.character_id is distinct from new.character_id then perform public.stats_forget_one(old.character_id); end if;$b$);
-- The sums of perks, masteries, curses, enchantments and hides, remembered (when_map read them anew every time).
create or replace function public.perk_map(cid uuid) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare v text; j jsonb;
begin
  if current_setting('tv.cs_on', true) is distinct from '1' then return public.perk_bonus_map(cid); end if;
  v := public.stats_recall('pm', cid);
  if v is not null then return v::jsonb; end if;
  j := public.perk_bonus_map(cid);
  perform public.stats_remember('pm', cid, j::text);
  return j;
end $$;
select pg_temp.patch('public.when_map(uuid)', 'jsonb_each(public.perk_bonus_map(cid))', 'jsonb_each(public.perk_map(cid))');

-- ---------------------------------------------------------------------------------------------------------------
-- 5. Looking at a big party. party_state worked out two stat sheets for every member at every look (20 heroes: half a
--    second, for each of 20 players, every 2 seconds). Now the full health of others is remembered for a few seconds,
--    a look at a fight in which nothing happened costs one row, and the log travels only in new lines.
-- ---------------------------------------------------------------------------------------------------------------
create unlogged table if not exists public.hero_vitals (
  character_id uuid primary key references public.characters(id) on delete cascade,
  max_hp int not null,
  at timestamptz not null default now()
);
alter table public.hero_vitals enable row level security;
revoke all on public.hero_vitals from public, anon, authenticated;

insert into public.combat_tune (key, val, note) values
  ('vitals_secs', 20, 'how long the full health of a hero is remembered for the party panel'),
  ('party_log_kept', 40, 'lines of a fight of a big party that stay in the battle list of each hero'),
  ('party_auto_self', 6, 'Group Auto-Battle: bigger groups are fought only by the server''s own clock, not when a player looks')
on conflict (key) do nothing;

create or replace function public.vitals_max(cid uuid) returns int language plpgsql volatile security definer set search_path to 'public' as $$
declare v public.hero_vitals; m int; mine boolean;
begin
  select * into v from public.hero_vitals where character_id = cid;
  if v.at > clock_timestamp() - make_interval(secs => public.ct('vitals_secs')::float8) then return v.max_hp; end if;
  -- One looker works it out, the others take the number of before: nobody waits for anybody.
  mine := pg_try_advisory_xact_lock(4292, hashtext(cid::text));
  if not mine and v.max_hp is not null then return v.max_hp; end if;
  select s.max_hp into m from public.char_stats(cid) s;
  if mine then
    insert into public.hero_vitals as h (character_id, max_hp, at) values (cid, m, clock_timestamp())
    on conflict (character_id) do update set max_hp = excluded.max_hp, at = excluded.at;
  end if;
  return m;
end $$;
-- hp_at() for a hero whose full health is known.
create or replace function public.hp_with(c public.characters, m int, t timestamptz) returns int language plpgsql stable security definer set search_path to 'public' as $$
declare g int := public.hero_gloom(c);
begin
  if g > 0 then return public.gloom_hp(c, m, g, t); end if;
  return least(m, c.hp + floor(least(120, greatest(0, extract(epoch from t - c.hp_updated_at))) * m::numeric / 120)::int);
end $$;
create or replace function public.hp_at(cid uuid, t timestamptz) returns int language plpgsql stable security definer set search_path to 'public' as $$
declare c public.characters;
begin
  select * into c from public.characters where id = cid;
  return public.hp_with(c, (select s.max_hp from public.char_stats(cid) s), t);
end $$;

-- The members of a party as the others see them: in a fight with the health they have there.
create or replace function public.party_members_json(pid bigint) returns jsonb language plpgsql volatile security definer set search_path to 'public' as $$
declare r record; c public.characters; m int; out jsonb := '[]'; b record;
begin
  for r in select pm.character_id from public.party_members pm where pm.party_id = pid order by pm.joined_at loop
    select * into c from public.characters where id = r.character_id;
    select coalesce((x.h_state -> 'cm' ->> 'bh')::int, x.hero_hp) hp, x.hero_max_hp max_hp into b
      from public.battles x where x.character_id = c.id and x.status = 'active';
    m := coalesce(b.max_hp, public.vitals_max(c.id));
    out := out || jsonb_build_object('id', c.id, 'name', c.name, 'class', c.class, 'subclass', c.subclass, 'level', c.level,
      'hp', coalesce(b.hp, public.hp_with(c, m, now())), 'max_hp', m,
      'location', c.location, 'action', c.action, 'auto', c.auto_monster is not null);
  end loop;
  return case when jsonb_array_length(out) > 0 then out end;
end $$;

drop function if exists public.party_fight_json(bigint, uuid);
create or replace function public.party_fight_json(gid bigint, cid uuid, p_since int default null) returns json language plpgsql stable security definer set search_path to 'public' as $$
declare g public.party_fights; j jsonb; mine jsonb; tail boolean;
begin
  select * into g from public.party_fights where id = gid;
  if g.id is null then return null; end if;
  tail := p_since between 0 and jsonb_array_length(g.log);
  select to_jsonb(b) into mine from public.battles b where b.group_id = g.id and b.character_id = cid;
  if tail and mine is not null then
    -- v0.17.7: the client has these lines already
    mine := (mine - 'log') || case when g.status = 'active' then '{"log_omitted": true}'::jsonb else '{"log_shared": true}'::jsonb end;
  end if;
  j := jsonb_build_object(
    'id', g.id, 'monster_id', g.monster_id, 'monster_name', g.monster_name, 'monster_level', g.monster_level,
    'kind', g.kind, 'monster_hp', g.monster_hp, 'monster_max_hp', g.monster_max_hp, 'monster_heavy', g.monster_heavy,
    'm_dmg_type', g.m_dmg_type, 'm_res', g.m_res, 'strikes', g.strikes, 'stunned', g.stunned,
    'm_weak_turns', g.m_weak_turns, 'dot_dmg', g.dot_dmg, 'dot_turns', g.dot_turns, 'dot_type', g.dot_type,
    'm_state', g.m_state, 'turn', g.turn, 'status', g.status, 'turn_ends_at', g.turn_ends_at, 'ended_at', g.ended_at,
    'log', case when tail then jsonb_path_query_array(g.log, ('$[' || p_since || ' to last]')::jsonpath) else g.log end,
    'heroes', coalesce((select jsonb_agg(jsonb_build_object(
        'character_id', b.character_id, 'name', b.hero ->> 'name', 'class', b.hero ->> 'class',
        'subclass', b.hero ->> 'subclass', 'level', (b.hero ->> 'level')::int,
        'hp', coalesce((b.h_state -> 'cm' ->> 'bh')::int, b.hero_hp), 'gh', b.h_state -> 'cm' ? 'gh' /* v0357 */, 'max_hp', b.hero_max_hp, 'mana', b.mana, 'max_mana', b.max_mana, 'shield', b.shield,
        'status', b.status, 'guarding', b.guarding, 'swings_left', b.swings_left, 'swings_total', b.swings_total,
        'done', b.status = 'active' and b.swings_left <= 0, 'pets', b.pets) order by b.id)
      from public.battles b where b.group_id = g.id), '[]'::jsonb),
    'mine', mine);
  if tail then j := j || jsonb_build_object('log_from', p_since); end if;
  return j::json;
end $$;

create or replace function public.party_auto_json(pid bigint, cid uuid) returns json language plpgsql volatile security definer set search_path to 'public' as $$
declare r public.party_autos; run jsonb;
begin
  select x.* into r from public.party_autos x
   where x.party_id = pid and (x.status = 'active' or x.ended_at > now() - interval '15 minutes')
     and exists (select 1 from public.auto_sessions a where a.group_run = x.id and a.character_id = cid)
   order by x.id desc limit 1;
  if r.id is not null then
    run := jsonb_build_object(
      'id', r.id, 'leader_id', r.leader_id, 'monster_id', r.monster_id, 'monster_name', r.monster_name,
      'zone_id', r.zone_id, 'status', r.status, 'end_reason', r.end_reason, 'keep_going', r.keep_going,
      'rest_at', r.rest_at, 'next_at', r.next_at, 'started_at', r.started_at, 'ended_at', r.ended_at,
      'fights', r.fights, 'won', r.won, 'lost', r.lost,
      'members', coalesce((select jsonb_agg(jsonb_build_object(
          'id', ch.id, 'name', ch.name, 'class', ch.class, 'level', ch.level,
          'role', public.group_style(ch.id) ->> 'role', 'active', ch.group_auto = r.id,
          'hp', public.hp_with(ch, v.m, now()), 'max_hp', v.m,
          'fights', a.fights, 'won', a.won, 'xp', a.xp, 'gold', a.gold, 'items', jsonb_array_length(a.items),
          'end_reason', a.end_reason) order by ch.id = r.leader_id desc, ch.name)
        from public.auto_sessions a join public.characters ch on ch.id = a.character_id
        cross join lateral (select public.vitals_max(ch.id) m) v
       where a.group_run = r.id), '[]'::jsonb),
      -- of a long fight the end is enough
      'last_log', (select jsonb_path_query_array(g.log, '$[last - 119 to last]') from public.party_fights g where g.id = r.last_fight),
      'last_status', (select g.status from public.party_fights g where g.id = r.last_fight));
  end if;
  return json_build_object('style', public.group_style(cid), 'run', run, 'server_time', now());
end $$;

-- p_stamp: the stamp of the last answer ('' for the first one). The answer then carries a stamp of its own, is only
-- {"same": true} when nothing happened in the fight since, and leaves the members out while a fight is on and
-- nobody joined or left ("keep": the client has them). Without it the answer is the one of before.
drop function if exists public.party_state(bigint, integer);
create or replace function public.party_state(p_fight bigint default null, p_since int default null, p_stamp text default null) returns json language plpgsql security definer set search_path to 'public' as $$
declare c public.characters; pid bigint; gid bigint; g public.party_fights; f_st text; f_xm text; j jsonb; fight jsonb; ps text; fs text; apid bigint;
begin
  c := public.my_character();
  if c.id is null then return null; end if;
  select group_id into gid from public.battles where character_id = c.id and status = 'active' and group_id is not null;
  if gid is not null then
    -- Move a stalled party fight along.
    if exists (select 1 from public.party_fights x where x.id = gid and x.status = 'active' and x.turn_ends_at <= now()) then
      select * into g from public.party_fights where id = gid for update;
      if g.status = 'active' and g.turn_ends_at <= now() then
        g := public.party_timeout(g);
        perform public.party_fight_save(g);
      end if;
    end if;
  else
    select b.group_id into gid from public.battles b where b.character_id = c.id and b.group_id is not null
       and b.ended_at > now() - interval '2 minutes' order by b.id desc limit 1;
  end if;
  -- The fights of Group Auto-Battle are not shown.
  if gid is not null and exists (select 1 from public.battles b where b.group_id = gid and b.mode = 'auto') then gid := null; end if;
  pid := public.party_of(c.id);
  if gid is not null then select x.status, x.xmin::text into f_st, f_xm from public.party_fights x where x.id = gid; end if;

  if p_stamp is not null then
    select md5(concat_ws('|', pid, (select p.leader_id from public.parties p where p.id = pid),
             (select count(*) || ':' || max(m.joined_at) from public.party_members m where m.party_id = pid),
             (select count(*) || ':' || max(i.created_at) from public.party_invites i where i.party_id = pid and i.created_at > now() - public.party_invite_ttl()),
             (select count(*) || ':' || max(i.created_at) from public.party_invites i where i.character_id = c.id and i.created_at > now() - public.party_invite_ttl()),
             c.group_auto)) into ps;
    fs := case when gid is null then '' else gid || ':' || f_xm || ':' || (select count(*) from public.battles b where b.group_id = gid) end;
    if gid is not null and f_st = 'active' and p_fight = gid and p_stamp = ps || '~' || fs then
      return json_build_object('same', true, 'stamp', p_stamp, 'server_time', now());
    end if;
  end if;

  if gid is not null then fight := public.party_fight_json(gid, c.id, case when p_fight = gid then p_since end)::jsonb; end if;
  apid := coalesce(pid, (select r.party_id from public.party_autos r join public.auto_sessions a on a.group_run = r.id
                          where a.character_id = c.id and r.ended_at > now() - interval '15 minutes' order by r.id desc limit 1));
  j := jsonb_build_object(
    'party', case when pid is null then null
      when f_st = 'active' and p_fight = gid and split_part(p_stamp, '~', 1) = ps then jsonb_build_object('id', pid, 'keep', true)
      else jsonb_build_object(
        'id', pid,
        'leader_id', (select leader_id from public.parties where id = pid),
        'members', public.party_members_json(pid),
        'invited', coalesce((select jsonb_agg(ch.name) from public.party_invites i
            join public.characters ch on ch.id = i.character_id
           where i.party_id = pid and i.created_at > now() - public.party_invite_ttl()), '[]'::jsonb)) end,
    'invites', coalesce((select jsonb_agg(jsonb_build_object('party_id', i.party_id, 'from', ch.name,
          'size', public.party_size(i.party_id), 'created_at', i.created_at) order by i.created_at desc)
        from public.party_invites i join public.characters ch on ch.id = i.invited_by
       where i.character_id = c.id and i.created_at > now() - public.party_invite_ttl()), '[]'::jsonb),
    'fight', fight,
    'auto', public.party_auto_json(apid, c.id)::jsonb,
    'server_time', now());
  if p_stamp is not null then j := j || jsonb_build_object('stamp', ps || '~' || fs); end if;
  return j::json;
end $$;
grant execute on function public.party_state(bigint, int, text) to authenticated;
drop function if exists public.party_state_v0177();
drop function if exists public.party_state_v0166();

-- ---------------------------------------------------------------------------------------------------------------
-- 6. What stays of a big fight. The log of 20 heroes is hundreds of kilobytes and every one of them got a copy; and
--    the shared row of a party fight was never deleted.
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.party_log_kept(g public.party_fights) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
begin
  if (select count(*) from public.battles where group_id = g.id) <= public.ct('party_full') then return g.log; end if;
  return jsonb_path_query_array(g.log, ('$[last - ' || greatest(0, public.ct('party_log_kept')::int - 1) || ' to last]')::jsonpath);
end $$;
select pg_temp.patch('public.party_finish(public.party_fights,text)', $a$declare b public.battles;$a$, $b$declare b public.battles; kept jsonb;$b$);
select pg_temp.patch('public.party_finish(public.party_fights,text)', $a$  perform public.party_fight_save(g);
$a$, $b$  perform public.party_fight_save(g);
  kept := public.party_log_kept(g);   /* big parties */
$b$);
select pg_temp.patch('public.party_finish(public.party_fights,text)', $a$    b.log := g.log;$a$, $b$    b.log := kept;$b$);
select pg_temp.patch('public.party_finish(public.party_fights,text)', $a$  update public.battles set log = g.log where group_id = g.id;$a$, $b$  update public.battles set log = kept where group_id = g.id;$b$);

create or replace function public.party_fights_sweep(p_max int default 300) returns int language plpgsql security definer set search_path to 'public' as $$
declare n int;
begin
  delete from public.party_fights where id in (
    select g.id from public.party_fights g
     where g.status <> 'active' and coalesce(g.ended_at, g.created_at) < now() - interval '1 hour'
       and not exists (select 1 from public.battles b where b.group_id = g.id)
       and not exists (select 1 from public.party_autos a where a.last_fight = g.id and (a.status = 'active' or a.ended_at > now() - interval '1 hour'))
     order by g.id limit p_max);
  get diagnostics n = row_count;
  return n;
end $$;
select pg_temp.patch('public.minute_tick()', $a$  if extract(minute from now())::int = 0 and to_regclass$a$, $b$  begin perform public.party_fights_sweep(); exception when others then raise warning 'minute_tick party_fights_sweep: %', sqlerrm; end;  /* v0384 */
  if extract(minute from now())::int = 0 and to_regclass$b$);

-- A Group Auto-Battle of 20 is seconds of work for one fight: too long for a player's own call, which the database
-- stops after 8 seconds. Big groups are fought by the clock of the server alone, up to a minute later.
create or replace function public.party_auto_look(rid bigint) returns void language plpgsql security definer set search_path to 'public' as $$
begin
  if (select count(*) from public.characters where group_auto = rid) <= public.ct('party_auto_self') then
    perform public.party_auto_run(rid, false);
  end if;
end $$;
select pg_temp.patch('public.sync_core()', 'perform public.party_auto_run(c.group_auto, false);', 'perform public.party_auto_look(c.group_auto);');
select pg_temp.patch('public.party_auto_state()', 'perform public.party_auto_run(c.group_auto, false);', 'perform public.party_auto_look(c.group_auto);');

-- ---------------------------------------------------------------------------------------------------------------
-- 7. New functions are open to every player until closed (stats_forget_one stays open like stats_forget: triggers call it).
-- ---------------------------------------------------------------------------------------------------------------
do $$
declare f text;
begin
  foreach f in array array[
    'group_hp(public.monsters, int)', 'group_strikes(public.monsters, int)', 'group_atk(int)', 'party_share(int)', 'loot_share(public.battles)', 'loot_rolls(public.battles, int)',
    'stats_recall(text, uuid)', 'stats_remember(text, uuid, text)', 'perk_map(uuid)', 'vitals_max(uuid)', 'hp_with(public.characters, int, timestamptz)',
    'party_members_json(bigint)', 'party_fight_json(bigint, uuid, int)', 'party_auto_json(bigint, uuid)', 'party_log_kept(public.party_fights)', 'party_fights_sweep(int)', 'party_auto_look(bigint)']
  loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
  end loop;
  revoke all on function public.party_state(bigint, int, text) from public, anon;
end $$;

-- ---- Ukrainian (written by scripts/l10n0292/gen.mjs) ----
-- Interface, patch notes and journal lines (60)
with t(k, uk, src) as (values
  ('Heroes standing in this area can join you. The monster grows with each hero; everyone gets full XP and 75% gold, a little less with more than four heroes.', 'До вас можуть приєднатися герої, що стоять у цій місцевості. З кожним героєм монстр міцнішає; кожен отримує повний досвід і 75% золота, а коли героїв більше чотирьох, трохи менше.', 'Heroes standing in this area can join you. The monster grows with each hero; everyone gets full XP and 75% gold, a little less with more than four heroes.'),
  ('Join the fight. The monster grows (+75% HP per hero); everyone gets full XP and 75% gold, a little less with more than four heroes.', 'Приєднатися до бою. Монстр міцнішає (+75% здоров’я за героя); кожен отримує повний досвід і 75% золота, а коли героїв більше чотирьох, трохи менше.', 'Join the fight. The monster grows (+75% HP per hero); everyone gets full XP and 75% gold, a little less with more than four heroes.'),
  ('fallen', 'полягли', 'fallen'),
  ('left', 'у відступі', 'left'),
  ('defending', 'у захисті', 'defending'),
  ('Twice with 3 or more heroes. In a party of 6 or more once for every two heroes who stand, and every hero past the fourth makes its blows harder.', 'Двічі, коли героїв 3 або більше. У загоні з 6 і більше героїв один удар на кожних двох, хто стоїть, а кожен герой після четвертого робить удари важчими.', 'Twice with 3 or more heroes. In a party of 6 or more once for every two heroes who stand, and every hero past the fourth makes its blows harder.'),
  ('{0} strikes a turn', 'ударів за хід: {0}', '{0} strikes a turn'),
  ('Hide the others', 'Сховати решту', 'Hide the others'),
  ('Show the others', 'Показати решту', 'Show the others'),
  ('Your party', 'Ваш загін', 'Your party'),
  ('{0} of {1} heroes stand', 'стоять {0} із {1} героїв', '{0} of {1} heroes stand'),
  ('each gets {0}% of the usual share', 'кожному {0}% звичайної частки', 'each gets {0}% of the usual share'),
  ('Waiting for {0} heroes.', 'Чекаємо на героїв: {0}.', 'Waiting for {0} heroes.'),
  ('tap a hero above', 'торкніться героя вище', 'tap a hero above'),
  ('Big party: {0}% of the XP and spoils, {1}% of the gold', 'Великий загін: {0}% досвіду й здобичі, {1}% золота', 'Big party: {0}% of the XP and spoils, {1}% of the gold'),
  ('Changes count from the next fight. Everyone gets the same share whatever their role: XP, 75% of the gold and their own roll for drops, times 0.95 for each hero in the group. Past four heroes there is less to find on the monsters too.', 'Зміни діють з наступного бою. Кожен отримує однакову частку незалежно від ролі: досвід, 75% золота й власний кидок на здобич, помножені на 0,95 за кожного героя в загоні. Коли героїв більше чотирьох, на монстрах можна знайти й менше матеріалів.', 'Changes count from the next fight. Everyone gets the same share whatever their role: XP, 75% of the gold and their own roll for drops, times 0.95 for each hero in the group. Past four heroes there is less to find on the monsters too.'),
  ('Groups of more than 6 fight on the server''s own clock, up to a minute later', 'Загони, де більше 6 героїв, б’ються за годинником сервера, із затримкою до хвилини', 'Groups of more than 6 fight on the server''s own clock, up to a minute later'),
  ('Your party fights this monster together again and again, by the party fight rules (+75% monster HP per extra hero, +150% for each past the fourth, a second strike from 3 heroes and more from 6). A bigger group draws a bigger pack: one more monster comes for every hero past the first. Each hero follows their own group role and strategy, set in the Party panel. It keeps going with everyone offline, until you stop it, fewer than two are left, the group is beaten, or nobody has opened the game for {0} hours.', 'Ваш загін знову й знову б’ється з цим монстром разом, за правилами бою загону (+75% здоров’я монстра за кожного додаткового героя, +150% за кожного після четвертого, другий удар від 3 героїв і більше ударів від 6). Більший загін приваблює більшу зграю: за кожного героя, крім першого, приходить ще один монстр. Кожен герой діє за своєю груповою роллю й стратегією, заданими в панелі загону. Бій триває, навіть коли всі офлайн, доки ви його не зупините, не лишиться менше двох, загін не буде переможено або ніхто із загону не відкриватиме гру {0} год.', 'Your party fights this monster together again and again, by the party fight rules (+75% monster HP per extra hero, +150% for each past the fourth, a second strike from 3 heroes and more from 6). A bigger group draws a bigger pack: one more monster comes for every hero past the first. Each hero follows their own group role and strategy, set in the Party panel. It keeps going with everyone offline, until you stop it, fewer than two are left, the group is beaten, or nobody has opened the game for {0} hours.'),
  ('Everyone gets their own roll for drops, XP and 75% of the gold, times the group''s farming efficiency: 0.95 for each hero in the group ({0}% with {1} heroes). The same efficiency lowers the chance of a drop. Past four heroes each finds fewer materials too: 5% less for every further hero. Each member sees their own share in the Party panel and in their Auto-Battle summaries.', 'Кожен отримує власний кидок на здобич, досвід і 75% золота, помножені на ефективність фарму загону: 0,95 за кожного героя в загоні ({0}%, коли героїв {1}). Та сама ефективність знижує шанс випадіння предмета. Коли героїв більше чотирьох, кожен знаходить і менше матеріалів: на 5% менше за кожного наступного героя. Кожен учасник бачить свою частку в панелі загону та у своїх підсумках автобою.', 'Everyone gets their own roll for drops, XP and 75% of the gold, times the group''s farming efficiency: 0.95 for each hero in the group ({0}% with {1} heroes). The same efficiency lowers the chance of a drop. Past four heroes each finds fewer materials too: 5% less for every further hero. Each member sees their own share in the Party panel and in their Auto-Battle summaries.'),
  ('With {0} heroes in a fight each gets {1}% of the usual XP, gold and spoils, and a monster has {2} times its health.', 'Коли в бою героїв {0}, кожен отримує {1}% звичайного досвіду, золота й здобичі, а здоров’я монстра множиться на {2}.', 'With {0} heroes in a fight each gets {1}% of the usual XP, gold and spoils, and a monster has {2} times its health.'),
  ('Remove {0} from the party', 'Вилучити з загону: {0}', 'Remove {0} from the party'),
  ('XP and gold are for one win{0}. A boss always drops one of these (in a party of more than four not for everybody). Tap an item to see everything about it.', 'Досвід і золото вказано за одну перемогу{0}. Бос завжди лишає щось із цього (у загоні, де більше чотирьох героїв, не кожному). Торкніться предмета, щоб побачити про нього все.', 'XP and gold are for one win{0}. A boss always drops one of these (in a party of more than four not for everybody). Tap an item to see everything about it.'),
  ('XP and gold are for one win by yourself{0}{1}. In a party each hero gets full XP and 75% of the gold, with more than four heroes 5% less of everything for each further one.', 'Досвід і золото вказано за одну перемогу наодинці{0}{1}. У загоні кожен герой отримує повний досвід і 75% золота, а коли героїв більше чотирьох, на 5% менше всього за кожного наступного.', 'XP and gold are for one win by yourself{0}{1}. In a party each hero gets full XP and 75% of the gold, with more than four heroes 5% less of everything for each further one.'),
  ('Past four heroes', 'Більше чотирьох героїв', 'Past four heroes'),
  ('every further one gives the monster +150% HP and harder blows, and takes 5% off everybody''s XP, gold, materials and finds.', 'кожен наступний дає монстрові +150% здоров’я й важчі удари та забирає в усіх 5% досвіду, золота, матеріалів і знахідок.', 'every further one gives the monster +150% HP and harder blows, and takes 5% off everybody''s XP, gold, materials and finds.'),
  ('<strong>Gold for a win</strong> is a handful of coins, between 1 and 2 gold per monster level (level + 1, plus a random 0 to level + 2), times the same kind multiplier, times the level gap, times gold bonuses. In a party of up to four every winner gets full XP and 75% of the gold; with more heroes everybody gets less (see Party & PvP, Parties). What a monster is really worth is what it leaves: hides, gems, essence and gear. Tap its name to see all of it.', '<strong>Золото за перемогу</strong>: жменя монет, 1–2 золота за рівень монстра (рівень + 1 плюс випадкові 0–(рівень + 2)), помножена на той самий множник виду, на різницю рівнів і на бонуси до золота. У загоні до чотирьох героїв кожен переможець отримує повний досвід і 75% золота; коли героїв більше, кожен отримує менше (див. «Загін і PvP», Загони). Справжня ціна монстра в тому, що він лишає: шкури, самоцвіти, есенція та спорядження. Торкніться його назви, щоб побачити все.', '<strong>Gold for a win</strong> is a handful of coins, between 1 and 2 gold per monster level (level + 1, plus a random 0 to level + 2), times the same kind multiplier, times the level gap, times gold bonuses. In a party of up to four every winner gets full XP and 75% of the gold; with more heroes everybody gets less (see Party & PvP, Parties). What a monster is really worth is what it leaves: hides, gems, essence and gear. Tap its name to see all of it.'),
  ('<strong>What a giant is.</strong> The monsters of the far lands, with 🦴 beside their name. A giant''s health and its two strikes a turn are made for three heroes. If fewer of you come, it does not get any smaller; a fourth hero makes it stronger by the usual 75%, and every hero past the fourth by 150% (see Party & PvP, Parties). A single hero may try, but will hardly ever win.', '<strong>Що таке велетень.</strong> Це монстри далеких земель, біля їхнього імені стоїть 🦴. Здоров’я велетня та його два удари за хід розраховано на трьох героїв. Якщо вас прийшло менше, слабшим він не стане; четвертий герой робить його сильнішим на звичайні 75%, а кожен герой після четвертого на 150% (див. «Загін і PvP», Загони). Самотній герой може спробувати, але навряд чи колись переможе.', '<strong>What a giant is.</strong> The monsters of the far lands, with 🦴 beside their name. A giant''s health and its two strikes a turn are made for three heroes. If fewer of you come, it does not get any smaller; a fourth hero makes it stronger by the usual 75%, and every hero past the fourth by 150% (see Party & PvP, Parties). A single hero may try, but will hardly ever win.'),
  ('<strong>The great blow.</strong> It is announced one turn before it falls: the giant raises itself over one hero. The blow is worth more than two heroes'' health. Every hero past the fourth makes it a quarter heavier. But everybody who <strong>Defends</strong> in the turn it falls stands under it too, and it is shared among all of them. Defending also halves your own share. So keep Defend for that turn, and heal in the turn before.', '<strong>Нищівний удар.</strong> Про нього відомо за хід наперед: велетень здіймається над одним героєм. Удар важить більше, ніж здоров’я двох героїв. Кожен герой після четвертого робить його на чверть важчим. Але кожен, хто <strong>захищається</strong> того ходу, коли він падає, теж стає під нього, і удар ділиться на всіх. Захист ще й удвічі зменшує вашу частку. Тож прибережіть захист на цей хід, а лікуйтеся за хід до того.', '<strong>The great blow.</strong> It is announced one turn before it falls: the giant raises itself over one hero. The blow is worth more than two heroes'' health. Every hero past the fourth makes it a quarter heavier. But everybody who <strong>Defends</strong> in the turn it falls stands under it too, and it is shared among all of them. Defending also halves your own share. So keep Defend for that turn, and heal in the turn before.'),
  ('Form a party of up to <strong>20 heroes</strong> in the <strong>Here now</strong> tab of any place: press <strong>Form a party</strong>, type a hero''s name and press Invite. Invites last 10 minutes.', 'Збирайте загін до <strong>20 героїв</strong> на вкладці <strong>Зараз тут</strong> будь-якого місця: натисніть <strong>Створити загін</strong>, введіть ім’я героя й натисніть «Запросити». Запрошення діє 10 хвилин.', 'Form a party of up to <strong>20 heroes</strong> in the <strong>Here now</strong> tab of any place: press <strong>Form a party</strong>, type a hero''s name and press Invite. Invites last 10 minutes.'),
  ('The monster gets <strong>+75% HP for each extra hero</strong> and strikes <strong>twice a turn</strong> with 3 or more heroes (past four heroes it grows faster, see <em>Big parties</em> below). It goes for Wardens and heroes who Defend more often, so tanks can protect the others.', 'Монстр отримує <strong>+75% здоров’я за кожного додаткового героя</strong> і б’є <strong>двічі за хід</strong>, коли героїв 3 або більше (після четвертого героя він міцнішає швидше, див. <em>Великі загони</em> нижче). Він частіше цілить у Вартових і героїв, що захищаються, тож танки можуть прикривати решту.', 'The monster gets <strong>+75% HP for each extra hero</strong> and strikes <strong>twice a turn</strong> with 3 or more heroes (past four heroes it grows faster, see <em>Big parties</em> below). It goes for Wardens and heroes who Defend more often, so tanks can protect the others.'),
  ('On a win every hero still standing gets <strong>full XP</strong>, <strong>75% of the gold</strong> and their own loot roll, as long as there are no more than four of you. Fallen heroes lose gold as usual. Flee leaves the fight; your party fights on.', 'Після перемоги кожен герой, що встояв, отримує <strong>повний досвід</strong>, <strong>75% золота</strong> і власний кидок на здобич, якщо вас не більше чотирьох. Полеглі герої, як завжди, втрачають золото. Втеча виводить вас із бою, а загін б’ється далі.', 'On a win every hero still standing gets <strong>full XP</strong>, <strong>75% of the gold</strong> and their own loot roll, as long as there are no more than four of you. Fallen heroes lose gold as usual. Flee leaves the fight; your party fights on.'),
  ('<strong>Rewards are the same for every role</strong>: XP, 75% of the gold and your own roll for drops, with your auto-dismantle rules. All three are multiplied by the group''s <strong>farming efficiency</strong>, 0.95 for each hero in the group (0.95^n): 90% for two heroes, 86% for three, 77% for five, 60% for ten, 36% for twenty. Materials are whole up to four heroes and 5% less for each further one. The run panel shows what each member has earned, and each member gets their own Auto-Battle summary.', '<strong>Нагорода однакова для кожної ролі</strong>: досвід, 75% золота й власний кидок на здобич, з вашими правилами авторозбору. Усе це множиться на <strong>ефективність фарму</strong> загону, 0,95 за кожного героя (0,95^n): 90% для двох героїв, 86% для трьох, 77% для п’ятьох, 60% для десяти, 36% для двадцяти. Матеріалів повна частка, поки героїв не більше чотирьох, і на 5% менше за кожного наступного. Панель походу показує, що заробив кожен учасник, і кожен отримує власний підсумок автобою.', '<strong>Rewards are the same for every role</strong>: XP, 75% of the gold and your own roll for drops, with your auto-dismantle rules. All three are multiplied by the group''s <strong>farming efficiency</strong>, 0.95 for each hero in the group (0.95^n): 90% for two heroes, 86% for three, 77% for five, 60% for ten, 36% for twenty. Materials are whole up to four heroes and 5% less for each further one. The run panel shows what each member has earned, and each member gets their own Auto-Battle summary.'),
  ('The run <strong>ends</strong> when the leader stops it, when fewer than two members are left, when the group is beaten (unless the leader ticked "keep going"), when the dark presses in faster than the camp fires can mend you (v0.36.1: the group heals as slowly beyond the hearth-light as a hero alone), or when nobody of the group has opened the game for 12 hours. A group of more than six fights on the server''s own clock: a fight can come up to a minute after the rest is over, and the time is made up for. Any member can leave on their own; leaving the party leaves the run too.', 'Похід <strong>закінчується</strong>, коли його зупиняє лідер, коли лишається менше двох учасників, коли групу розбито (якщо лідер не позначив «продовжувати»), коли темрява тисне швидше, ніж табірні вогнища встигають вас гоїти (v0.36.1: поза світлом вогнища група гоїться так само повільно, як і герой наодинці), або коли ніхто з групи не відкривав гру 12 годин. Група, де більше шести героїв, б’ється за годинником сервера: бій може початися на хвилину пізніше, ніж скінчиться перепочинок, але цей час надолужується. Кожен учасник може вийти сам; хто виходить із загону, виходить і з походу.', 'The run <strong>ends</strong> when the leader stops it, when fewer than two members are left, when the group is beaten (unless the leader ticked "keep going"), when the dark presses in faster than the camp fires can mend you (v0.36.1: the group heals as slowly beyond the hearth-light as a hero alone), or when nobody of the group has opened the game for 12 hours. A group of more than six fights on the server''s own clock: a fight can come up to a minute after the rest is over, and the time is made up for. Any member can leave on their own; leaving the party leaves the run too.'),
  ('<strong>Call for help:</strong> in a manual fight, press 📣 <strong>Call for help</strong>. Heroes standing in the same area see your fight under <strong>Here now</strong> (a 🆘 count marks the tab) and can press <strong>Join fight</strong>, up to 20 heroes. It then plays like a party fight: each hero who joins adds 75% of the monster''s base HP (150% past the fourth), from 3 heroes it strikes twice a turn, the turn timer applies, and everyone who wins gets full XP and 75% of the gold, less with more than four heroes (see Party & PvP, Parties). No calls on road ambushes or settlement raids.', '<strong>Клич на допомогу:</strong> у ручному бою натисніть 📣 <strong>Покликати на допомогу</strong>. Герої, що стоять у тій самій місцевості, побачать ваш бій на вкладці <strong>Зараз тут</strong> (на ній з’явиться 🆘 з кількістю) і зможуть натиснути <strong>Приєднатися до бою</strong>, усього до 20 героїв. Далі це звичайний бій загону: кожен, хто приєднався, додає 75% базового здоров’я монстра (після четвертого 150%), від 3 героїв монстр б’є двічі за хід, діє таймер ходу, а кожен переможець отримує повний досвід і 75% золота, або менше, коли героїв більше чотирьох (див. «Загін і PvP», Загони). Під час засідок у дорозі й нападів на поселення кликати не можна.', '<strong>Call for help:</strong> in a manual fight, press 📣 <strong>Call for help</strong>. Heroes standing in the same area see your fight under <strong>Here now</strong> (a 🆘 count marks the tab) and can press <strong>Join fight</strong>, up to 20 heroes. It then plays like a party fight: each hero who joins adds 75% of the monster''s base HP (150% past the fourth), from 3 heroes it strikes twice a turn, the turn timer applies, and everyone who wins gets full XP and 75% of the gold, less with more than four heroes (see Party & PvP, Parties). No calls on road ambushes or settlement raids.'),
  ('<strong>The body of a dead god</strong> lies in the sea in the south-west: 121 lands for levels 71 to 80, and nothing but <strong>giants</strong> (see Combat, <em>Giants</em>). It is made for parties of three or four heroes of level 70; bigger parties are welcome, and earn less each.', '<strong>Тіло мертвого бога</strong> лежить у морі на південному заході: 121 земля для рівнів 71–80, і всюди самі <strong>велетні</strong> (див. «Бій», <em>Велетні</em>). Усе тут створено для загонів із трьох-чотирьох героїв 70 рівня; більші загони теж можуть прийти, але кожен заробить менше.', '<strong>The body of a dead god</strong> lies in the sea in the south-west: 121 lands for levels 71 to 80, and nothing but <strong>giants</strong> (see Combat, <em>Giants</em>). It is made for parties of three or four heroes of level 70; bigger parties are welcome, and earn less each.'),
  ('Big parties', 'Великі загони', 'Big parties'),
  ('With up to four heroes nothing is split: each gets the whole XP. From the fifth hero on there is less for everybody, and the monster gets stronger faster than you do. A big party is for foes that four cannot beat, not for quick gold.', 'Поки героїв не більше чотирьох, нічого не ділиться: кожен отримує весь досвід. Від п’ятого героя кожному дістається менше, а монстр міцнішає швидше за вас. Великий загін потрібен проти ворогів, яких не здолати вчотирьох, а не заради швидкого золота.', 'With up to four heroes nothing is split: each gets the whole XP. From the fifth hero on there is less for everybody, and the monster gets stronger faster than you do. A big party is for foes that four cannot beat, not for quick gold.'),
  ('Heroes in the fight', 'Героїв у бою', 'Heroes in the fight'),
  ('Share of each', 'Частка кожного', 'Share of each'),
  ('Its health', 'Його здоров’я', 'Its health'),
  ('Its strikes a turn', 'Його ударів за хід', 'Its strikes a turn'),
  ('Its blows', 'Його удари', 'Its blows'),
  ('What the share counts for.', 'На що діє частка.', 'What the share counts for.'),
  ('XP, gold, practice of your skills, materials, runes, food and the chance to find an item: everything is 5% less for each hero past the fourth. Bosses too: in a big party not everybody finds something. Quests and the kill count of each hero stay whole.', 'На досвід, золото, вправність, матеріали, руни, їжу й шанс знайти предмет: усього на 5% менше за кожного героя після четвертого. З босами так само: у великому загоні знаходить щось не кожен. Завдання й лічильник убитих у кожного героя рахуються повністю.', 'XP, gold, practice of your skills, materials, runes, food and the chance to find an item: everything is 5% less for each hero past the fourth. Bosses too: in a big party not everybody finds something. Quests and the kill count of each hero stay whole.'),
  ('Who counts.', 'Хто враховується.', 'Who counts.'),
  ('Everybody who took part, also whoever fell or left before the end.', 'Усі, хто брав участь, навіть ті, хто поліг або вийшов до кінця бою.', 'Everybody who took part, also whoever fell or left before the end.'),
  ('Its blows get lighter when you fall.', 'Коли ви падаєте, його удари слабшають.', 'Its blows get lighter when you fall.'),
  ('The number of strikes and the weight behind them follow the heroes who still stand, never less than two strikes.', 'Кількість ударів і їхня сила залежать від того, скільки героїв ще стоїть, але ударів щонайменше два.', 'The number of strikes and the weight behind them follow the heroes who still stand, never less than two strikes.'),
  ('The fight window', 'Вікно бою', 'The fight window'),
  ('shows the others as small tiles from 7 heroes on, each with a health bar and a mark: ✓ has finished the turn, 🛡 defends, ✖ has fallen. If you have skills that help one hero, tap a tile to pick whom they help.', 'від 7 героїв показує решту невеликими плитками зі смугою здоров’я та позначкою: ✓ завершив хід, 🛡 захищається, ✖ поліг. Якщо маєте вміння, що допомагають одному героєві, торкніться плитки, щоб вибрати, кому допомогти.', 'shows the others as small tiles from 7 heroes on, each with a health bar and a mark: ✓ has finished the turn, 🛡 defends, ✖ has fallen. If you have skills that help one hero, tap a tile to pick whom they help.'),
  ('Warbands', 'Бойові ватаги', 'Warbands'),
  ('A party can have 20 heroes now instead of 4. The same is true for a fight in which you call for help.', 'Загін тепер може мати 20 героїв замість 4. Те саме стосується бою, у якому ви кличете на допомогу.', 'A party can have 20 heroes now instead of 4. The same is true for a fight in which you call for help.'),
  ('Up to four heroes nothing changes. From the fifth hero on everybody gets less: 5% less XP, gold, materials, runes, food and chance to find an item for each further hero. That is 95% each with 5 heroes, 81% with 8, 74% with 10 and 44% with 20. In a big party a boss no longer has something for everybody.', 'До чотирьох героїв нічого не змінюється. Від п’ятого кожен отримує менше: на 5% менше досвіду, золота, матеріалів, рун, їжі й шансу знайти предмет за кожного наступного героя. Тобто по 95% для 5 героїв, 81% для 8, 74% для 10 і 44% для 20. У великому загоні бос більше не має чогось для кожного.', 'Up to four heroes nothing changes. From the fifth hero on everybody gets less: 5% less XP, gold, materials, runes, food and chance to find an item for each further hero. That is 95% each with 5 heroes, 81% with 8, 74% with 10 and 44% with 20. In a big party a boss no longer has something for everybody.'),
  ('Monsters grow faster than a big party does. Every hero past the fourth gives them one and a half times their own health more, their blows get 5% harder, and from 6 heroes on they strike once for every two of you. When heroes fall, the strikes get fewer again.', 'Монстри міцнішають швидше за великий загін. Кожен герой після четвертого додає їм півтора їхнього власного здоров’я, їхні удари стають на 5% важчими, а від 6 героїв вони б’ють по разу на кожних двох із вас. Коли герої падають, ударів знову меншає.', 'Monsters grow faster than a big party does. Every hero past the fourth gives them one and a half times their own health more, their blows get 5% harder, and from 6 heroes on they strike once for every two of you. When heroes fall, the strikes get fewer again.'),
  ('So a big party is for foes that four heroes cannot beat, not for quick gold. In simulated fights against a level 80 lord of Whalefall, 4 heroes of level 70 won 1 of 6, and 20 heroes won all 4.', 'Тож великий загін потрібен проти ворогів, яких не здолати вчотирьох, а не заради швидкого золота. У змодельованих боях проти володаря 80 рівня з Китового Кладовища 4 герої 70 рівня перемогли 1 раз із 6, а 20 героїв усі 4 рази.', 'So a big party is for foes that four heroes cannot beat, not for quick gold. In simulated fights against a level 80 lord of Whalefall, 4 heroes of level 70 won 1 of 6, and 20 heroes won all 4.'),
  ('The fight window shows big parties as small tiles with a health bar each. On a phone they fold into one line. If you have skills that help one hero, tap a tile to pick whom they help.', 'Вікно бою показує великі загони невеликими плитками зі смугою здоров’я. На телефоні вони згортаються в один рядок. Якщо маєте вміння, що допомагають одному героєві, торкніться плитки, щоб вибрати, кому допомогти.', 'The fight window shows big parties as small tiles with a health bar each. On a phone they fold into one line. If you have skills that help one hero, tap a tile to pick whom they help.'),
  ('The party panel shows what everybody gets with the heroes you have, and keeps a long list short.', 'Панель загону показує, скільки отримає кожен за нинішньої кількості героїв, і вміщує довгий список на малому місці.', 'The party panel shows what everybody gets with the heroes you have, and keeps a long list short.'),
  ('Group Auto-Battle works with 20 heroes too. Groups of more than six fight on the server''s own clock, up to a minute after the rest is over, and the time is made up for.', 'Груповий автобій теж працює з 20 героями. Групи, де більше шести героїв, б’ються за годинником сервера, до хвилини пізніше, ніж скінчиться перепочинок, і цей час надолужується.', 'Group Auto-Battle works with 20 heroes too. Groups of more than six fight on the server''s own clock, up to a minute after the rest is over, and the time is made up for.'),
  ('The game asks the server for much less while a party fights, so party fights run smoother for everybody.', 'Під час бою загону гра просить у сервера набагато менше, тож бої загонів ідуть плавніше для всіх.', 'The game asks the server for much less while a party fights, so party fights run smoother for everybody.'),
  ('The guide has a table of big parties under Party & PvP.', 'У довіднику є таблиця великих загонів у розділі «Загін і PvP».', 'The guide has a table of big parties under Party & PvP.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.38.4 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
