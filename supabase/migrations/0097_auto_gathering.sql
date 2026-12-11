-- v0.14.5: Auto-Gathering (Arsen's ask). Numbers are guesses to tune. Safe to run again.
--
-- * Auto-Gather at every gathering place (mines, timberwoods, herb glades): the hero keeps gathering
--   until you stop, the Resource Bag is full, or you walk away. It runs while you are offline too
--   (the last 12 hours count, like Auto-Battle). Gather, x10 and x50 still work.
-- * Speed: one attempt takes (20 s + 5 s per tier of the place), divided by
--   1 + 2% per level of the place's skill (Mining, Woodcutting, Herbalism) + 10% per tier of the worn
--   tool. Never faster than 4 s.
-- * Yield: every tier of the worn tool adds a 12% chance of one more unit on a find (on top of the
--   bonus for a tool better than the place, and the +1 at 25 levels over the tier's need). In a mine
--   the gem chance is 15% + 1% per pickaxe tier.
-- * Five new herb glades, so every material can be gathered at every tier: Hearthmoor Vale (which now
--   has a mine, a timberwood and a glade), Hollin Farm, the Withered Reach, Hoarfrost Fjord and the
--   Iceworm Holes (tier 6 herbs grew nowhere before).
-- * Skill XP: a find gives 4 XP per tier while your skill is under the place's teaching limit
--   (15, 20, 30, 40, 50, 60 for tiers 1-6, none for tier 7), then 1 XP like a miss.
-- * A whole run is worked out in one go (a night of gathering no longer takes several logins to
--   catch up) and ends with one summary line. characters.gather_run keeps the running totals.

-- Every kind of material can be gathered at every tier. Hearthmoor Vale was meant to have all three
-- kinds of place but had no herb glade, tier 1 herbs grew in one land only, and tier 6 herbs nowhere.
insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region, gather, gather_tier)
select 'g_herbs_' || r.id, regexp_replace(r.name, '^The ', '') || ' Herb Glade',
       'Herbs grow thick here between the thorns. Bring a sickle.', r.min_level, 60, 3003, false, r.id, 'herbs', public.level_tier(r.min_level)
  from public.regions r
 where r.id in ('hearthmoor_vale', 'hollin_farm', 'withered_reach', 'hoarfrost_fjord', 'iceworm_holes') and r.open and r.entry is not null
on conflict (id) do nothing;
insert into public.zone_paths (a, b, seconds)
select r.entry, z.id, 75 from public.zones z join public.regions r on r.id = z.region
 where z.gather is not null and z.id like 'g_herbs_%'
   and not exists (select 1 from public.zone_paths p where (p.a = r.entry and p.b = z.id) or (p.b = r.entry and p.a = z.id));

alter table public.characters add column if not exists gather_auto boolean not null default false;
alter table public.characters add column if not exists gather_run jsonb;

-- The Resource Bag's size for one hero (v0.14.6 makes it depend on the backpack and stats).
do $$ begin
  if to_regprocedure('public.res_cap(uuid)') is null then
    create function public.res_cap(cid uuid) returns int language sql stable as $f$ select public.res_cap() $f$;
    revoke all on function public.res_cap(uuid) from public, anon, authenticated;
  end if;
end $$;

create or replace function public.gather_speed(p_prof_level int, p_tool int) returns numeric language sql immutable as $$
  select 1 + 0.02 * greatest(0, least(100, coalesce(p_prof_level, 0))) + 0.10 * greatest(0, least(1000, coalesce(p_tool, 0)))
$$;
-- Seconds for one attempt.
create or replace function public.gather_time(p_tier int, p_prof_level int, p_tool int) returns numeric language sql immutable as $$
  select greatest(4, round(public.gather_secs(p_tier) / public.gather_speed(p_prof_level, p_tool), 1))
$$;
-- Chance of one more unit from the tool, and the gem chance in a mine.
create or replace function public.gather_tool_extra(p_tool int) returns numeric language sql immutable as $$
  select least(0.9, 0.12 * greatest(0, coalesce(p_tool, 0)))
$$;
create or replace function public.gather_gem_chance(p_tool int) returns numeric language sql immutable as $$
  select least(0.5, 0.15 + 0.01 * greatest(0, coalesce(p_tool, 0)))
$$;

-- Skill XP for one find. A place teaches in full until your skill is 10 levels past what the next
-- tier's tools ask for (15, 20, 30, 40, 50, 60; tier 7 never stops teaching); after that every try
-- gives 1 XP, so a night of Auto-Gather in the first mine does not make a master.
create or replace function public.gather_xp_cap(p_tier int) returns int language sql immutable as $$
  select case when p_tier >= 7 then 100 else public.prof_need(p_tier + 1) + 10 end
$$;
create or replace function public.gather_xp(p_tier int, p_prof_level int) returns int language sql immutable as $$
  select case when p_prof_level < public.gather_xp_cap(p_tier) then 4 * p_tier else 1 end
$$;

-- What the panel shows for a place: time, chance, average haul and the per-hour rate.
create or replace function public.gather_info(cid uuid, p_gather text, p_tier int) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare tool jsonb; tt int; pl int; secs numeric; p numeric; avg numeric;
begin
  tool := public.gather_tool(cid, public.gather_kind_tool(p_gather));
  tt := (tool ->> 'tier')::int;
  pl := public.prof_level(cid, public.gather_prof(p_gather));
  secs := public.gather_time(p_tier, pl, tt);
  p := least(0.97, public.gather_chance(tt, p_tier) + 0.004 * pl);
  avg := 1 + greatest(0, tt - p_tier) / 2.0 + (pl >= public.prof_need(p_tier) + 25)::int + public.gather_tool_extra(tt);
  return jsonb_build_object('kind', p_gather, 'tier', p_tier, 'tool', tool,
    'secs', secs, 'base_secs', public.gather_secs(p_tier), 'chance', p,
    'prof_level', pl, 'speed_prof', 0.02 * pl, 'speed_tool', 0.10 * greatest(0, tt),
    'yield_avg', round(avg, 2), 'extra_chance', public.gather_tool_extra(tt),
    'gem_chance', case when p_gather = 'mine' then public.gather_gem_chance(tt) end,
    'per_hour', round(3600 / secs * p * avg), 'xp_find', public.gather_xp(p_tier, pl), 'xp_cap', public.gather_xp_cap(p_tier));
end $$;

create or replace function public.gather_begin(cid uuid, p_at timestamptz) returns timestamptz
language plpgsql security definer set search_path = public as $$
declare z public.zones; c public.characters; ends timestamptz; tt int;
begin
  select * into c from public.characters where id = cid;
  select * into z from public.zones where id = c.location;
  tt := (public.gather_tool(cid, public.gather_kind_tool(z.gather)) ->> 'tier')::int;
  ends := p_at + make_interval(secs => public.gather_time(z.gather_tier, public.prof_level(cid, public.gather_prof(z.gather)), tt));
  update public.characters set action = 'gather', action_zone = z.id, action_started_at = p_at, action_ends_at = ends where id = cid;
  return ends;
end $$;

-- p_times: 1..50 attempts; 0 = Auto-Gather (until stopped or the bag is full).
create or replace function public.gather(p_times int default 1) returns timestamptz
language plpgsql security definer set search_path = public as $$
declare c public.characters; z public.zones; ends timestamptz; auto boolean := coalesce(p_times, 1) <= 0;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if c.auto_monster is not null then raise exception 'Stop auto-combat first'; end if;
  if c.action is not null then raise exception 'You are busy'; end if;
  select * into z from public.zones where id = c.location;
  if z.gather is null then raise exception 'There is nothing to gather here'; end if;
  if public.res_used(c.id) >= public.res_cap(c.id) then raise exception 'Your Resource Bag is full'; end if;
  if public.current_hp(c.id) < 1 then raise exception 'You are too wounded. Rest a moment.'; end if;
  ends := public.gather_begin(c.id, now());
  update public.characters
     set gather_auto = auto,
         gather_left = case when auto then null else greatest(1, least(50, p_times)) - 1 end,
         gather_run = jsonb_build_object('zone', z.id, 'place', z.name, 'started', now(), 'auto', auto,
                                         'tries', 0, 'hits', 0, 'xp', 0, 'res', '{}'::jsonb)
   where id = c.id;
  return ends;
end $$;

-- The log line that closes a run.
create or replace function public.gather_summary(run jsonb, p_why text) returns text
language plpgsql stable set search_path = public as $$
declare haul text; tries int := coalesce((run ->> 'tries')::int, 0); hits int := coalesce((run ->> 'hits')::int, 0);
begin
  select string_agg(format('%s × %s', e.value, r.name), ', ' order by r.sort) into haul
    from jsonb_each_text(coalesce(run -> 'res', '{}'::jsonb)) e join public.resources r on r.id = e.key;
  return case p_why when 'full' then 'Your Resource Bag is full. You stop gathering. ' when 'stop' then 'You stop gathering. ' else '' end
      || case when haul is null then format('You come away empty-handed after %s %s.', tries, case when tries = 1 then 'attempt' else 'attempts' end)
              else format('You gathered %s (%s of %s %s found something).', haul, hits, tries, case when tries = 1 then 'attempt' else 'attempts' end) end;
end $$;

-- Works out every attempt that is due, in one go. Returns true when the hero is still gathering.
create or replace function public.gather_finish(cid uuid) returns boolean
language plpgsql security definer set search_path = public as $$
declare c public.characters; z public.zones; tool jsonb; tt int; pr text; rk text; tier int;
  at timestamptz; secs numeric; xp0 int; xp int; pl int; p numeric; n int;
  free int; main int := 0; gems int := 0; tries int := 0; hits int := 0; left_n int; why text;
  run jsonb; res jsonb; got int;
begin
  select * into c from public.characters where id = cid;
  if c.action is distinct from 'gather' then return false; end if;
  select * into z from public.zones where id = c.action_zone;
  if z.gather is null then
    update public.characters set action = null, action_zone = null, action_started_at = null, action_ends_at = null,
           gather_left = null, gather_auto = false where id = cid;
    return false;
  end if;
  tier := z.gather_tier;
  tool := public.gather_tool(cid, public.gather_kind_tool(z.gather));
  tt := (tool ->> 'tier')::int;
  pr := public.gather_prof(z.gather);
  rk := case z.gather when 'mine' then 'ore' when 'forest' then 'wood' else 'herb' end;
  select coalesce((select cp.xp from public.character_proficiencies cp where cp.character_id = cid and cp.prof_id = pr), 0) into xp0;
  xp := xp0;
  free := greatest(0, public.res_cap(cid) - public.res_used(cid));
  left_n := case when c.gather_auto then null else coalesce(c.gather_left, 0) + 1 end;
  -- only the last 12 hours of a backlog count
  at := greatest(coalesce(c.action_started_at, now()), now() - public.offline_cap());

  loop
    if free <= 0 then why := 'full'; exit; end if;
    pl := public.prof_level_of(xp);
    secs := public.gather_time(tier, pl, tt);
    exit when at + make_interval(secs => secs) > now();
    at := at + make_interval(secs => secs);
    tries := tries + 1;
    p := least(0.97, public.gather_chance(tt, tier) + 0.004 * pl);
    if random() < p then
      n := 1 + floor(random() * (1 + greatest(0, least(tt, 1000) - tier)))::int + (pl >= public.prof_need(tier) + 25)::int
             + (random() < public.gather_tool_extra(tt))::int;
      n := least(n, free);
      main := main + n; free := free - n; hits := hits + 1;
      if z.gather = 'mine' and free > 0 and random() < public.gather_gem_chance(tt) then gems := gems + 1; free := free - 1; end if;
      xp := least(public.prof_xp_for(100), xp + public.gather_xp(tier, pl));
    else
      xp := least(public.prof_xp_for(100), xp + 1);
    end if;
    if left_n is not null then
      left_n := left_n - 1;
      if left_n <= 0 then why := 'done'; exit; end if;
    end if;
    if free <= 0 then why := 'full'; exit; end if;
    exit when tries >= 20000;
  end loop;

  run := coalesce(c.gather_run, jsonb_build_object('zone', z.id, 'place', z.name, 'started', c.action_started_at,
                                                   'auto', c.gather_auto, 'tries', 0, 'hits', 0, 'xp', 0, 'res', '{}'::jsonb));
  res := coalesce(run -> 'res', '{}'::jsonb);
  if main > 0 then
    got := public.res_add(cid, rk || '_' || tier, main);
    if got > 0 then res := jsonb_set(res, array[rk || '_' || tier], to_jsonb(coalesce((res ->> (rk || '_' || tier))::int, 0) + got)); end if;
  end if;
  if gems > 0 then
    got := public.res_add(cid, 'gem_' || tier, gems);
    if got > 0 then res := jsonb_set(res, array['gem_' || tier], to_jsonb(coalesce((res ->> ('gem_' || tier))::int, 0) + got)); end if;
  end if;
  if xp > xp0 then perform public.prof_gain(cid, pr, xp - xp0); end if;
  run := run || jsonb_build_object('tries', coalesce((run ->> 'tries')::int, 0) + tries, 'hits', coalesce((run ->> 'hits')::int, 0) + hits,
                                   'xp', coalesce((run ->> 'xp')::int, 0) + (xp - xp0), 'res', res);

  if why is null then
    -- still at it: the attempt in progress
    pl := public.prof_level_of(xp);
    update public.characters
       set action_started_at = at, action_ends_at = at + make_interval(secs => public.gather_time(tier, pl, tt)),
           gather_left = case when c.gather_auto then null else greatest(0, left_n - 1) end, gather_run = run
     where id = cid;
    return true;
  end if;

  run := run || jsonb_build_object('ended', now(), 'why', why);
  update public.characters set action = null, action_zone = null, action_started_at = null, action_ends_at = null,
         gather_left = null, gather_auto = false, gather_run = run where id = cid;
  if (run ->> 'tries')::int = 1 and (run ->> 'hits')::int = 0 and why = 'done' then
    perform public.write_log(cid, 'info', format('You come away empty-handed (%s%% chance with %s).', round(p * 100), tool ->> 'name'));
  else
    perform public.write_log(cid, case when (run ->> 'hits')::int > 0 then 'loot' else 'info' end, public.gather_summary(run, why));
  end if;
  return false;
end $$;

-- Stopping first banks every attempt that is already done.
create or replace function public.gather_stop() returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters; run jsonb;
begin
  c := public.my_character();
  if c.id is null or c.action is distinct from 'gather' then return; end if;
  if public.gather_finish(c.id) then
    select gather_run into run from public.characters where id = c.id;
    run := coalesce(run, '{}'::jsonb) || jsonb_build_object('ended', now(), 'why', 'stop');
    update public.characters set action = null, action_zone = null, action_started_at = null, action_ends_at = null,
           gather_left = null, gather_auto = false, gather_run = run where id = c.id;
    if coalesce((run ->> 'tries')::int, 0) > 0 then
      perform public.write_log(c.id, case when (run ->> 'hits')::int > 0 then 'loot' else 'info' end, public.gather_summary(run, 'stop'));
    end if;
  end if;
end $$;

-- sync: gather_finish writes its own log lines now.
do $$
declare src text := pg_get_functiondef('public.sync_core()'::regprocedure); a int; b int;
begin
  if position('v0145 gather' in src) = 0 then
    a := position('    elsif c.action = ''gather'' and now() >= c.action_ends_at then' in src);
    b := position('    elsif c.action = ''hunt'' and c.auto_monster is null then' in src);
    if a = 0 or b = 0 or b < a then raise exception 'sync_core changed: patch the gather branch by hand'; end if;
    src := substr(src, 1, a - 1)
        || E'    elsif c.action = ''gather'' and now() >= c.action_ends_at then\n      -- v0145 gather: one call works out the whole backlog\n      perform public.gather_finish(c.id);\n      exit;\n\n'
        || substr(src, b);
    execute src;
  end if;
end $$;

-- State: richer numbers for the place you stand in.
do $$ begin
  if to_regproc('public.get_my_state_v0144') is null then
    alter function public.get_my_state() rename to get_my_state_v0144;
  end if;
end $$;
-- (After 0098 has run, the same wrapper lives one step down the chain.)
do $do$
begin
  execute format($f$
create or replace function public.%I() returns json
language plpgsql stable security definer set search_path = public as $$
declare s jsonb; cid uuid; loc text;
begin
  s := public.get_my_state_v0144()::jsonb;
  if s is null then return null; end if;
  cid := (s -> 'character' ->> 'id')::uuid;
  loc := s -> 'character' ->> 'location';
  s := s || jsonb_build_object('gather', (select public.gather_info(cid, z.gather, z.gather_tier)
                                            from public.zones z where z.id = loc and z.gather is not null));
  return s::json;
end $$ $f$, case when to_regproc('public.get_my_state_v0145') is null then 'get_my_state' else 'get_my_state_v0145' end);
end $do$;

revoke all on function public.gather_info(uuid, text, int) from public, anon, authenticated;
revoke all on function public.gather_finish(uuid) from public, anon, authenticated;
revoke all on function public.gather_begin(uuid, timestamptz) from public, anon, authenticated;
revoke all on function public.get_my_state_v0144() from public, anon, authenticated;
grant execute on function public.get_my_state() to anon, authenticated;
grant execute on function public.gather(int) to authenticated;
grant execute on function public.gather_stop() to authenticated;
