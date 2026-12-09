-- v0.6.1: settlements become real places (Arsen's ask, stage 7 of the big overhaul).
-- All numbers are guesses to tune.
--
-- * Every settlement and strategic point is now a place inside its land, with a path from the land's
--   entry place (longer the further from the land's heart it stands). You travel there like any place.
-- * Raiding, collecting the stash and upgrading happen AT the place, not just anywhere in the land.
--   The old level check on raids is gone (freedom: you may try anything, at your own risk).
-- * Officers choose where to build: a spot on the map inside the land (it must be closer to this land's
--   heart than to any other land's, and not on top of another building). No spot = picked for you.
-- * Upgrades: level 1 to 5, paid from the treasury (the building's cost x its current level). Each level
--   above 1: +50% gold an hour and stash, +50% more soldiers (rounded down), guards +0.15x,
--   strategic points +25% of their siege bonus.

alter table public.settlements add column level int not null default 1 check (level between 1 and 5);
alter table public.settlements add column zone text;
alter table public.zones add column settlement bigint;

create or replace function public.settlement_level_max() returns int language sql immutable as $$ select 5 $$;
create or replace function public.settlement_mult(p_level int) returns numeric language sql immutable as $$
  select 1 + 0.5 * (greatest(1, p_level) - 1)
$$;
create or replace function public.settlement_soldiers_max(s public.settlements) returns int
language sql stable security definer set search_path = public as $$
  select t.max_soldiers + floor(t.max_soldiers * 0.5 * (s.level - 1))::int from public.settlement_types t where t.id = s.type
$$;
create or replace function public.settlement_guard(s public.settlements) returns numeric
language sql stable security definer set search_path = public as $$
  select t.guard_mult + 0.15 * (s.level - 1) + s.soldiers * public.soldier_power() from public.settlement_types t where t.id = s.type
$$;
create or replace function public.settlement_upgrade_cost(s public.settlements) returns bigint
language sql stable security definer set search_path = public as $$
  select case when s.level >= public.settlement_level_max() then null else t.cost::bigint * s.level end
    from public.settlement_types t where t.id = s.type
$$;

-- Stash right now (levels fill faster and hold more).
create or replace function public.settlement_stash(s public.settlements) returns bigint
language sql stable security definer set search_path = public as $$
  select least(floor(t.stash_cap * public.settlement_mult(s.level))::bigint, s.stash + floor(t.gold_hour * public.settlement_mult(s.level) *
           greatest(0, extract(epoch from now() - greatest(s.stash_at, coalesce(s.rest_until, s.stash_at)))) / 3600.0)::bigint)
    from public.settlement_types t where t.id = s.type
$$;

create or replace function public.siege_garrison(p_region text, p_guild_held boolean) returns bigint
language sql stable security definer set search_path = public as $$
  select (greatest(5000, round(coalesce(avg(m.hp), 200) * case when p_guild_held then 40 else 60 end))
          * (1 + coalesce((select sum(t.garrison_pct * (1 + 0.25 * (s.level - 1))) from public.settlements s join public.settlement_types t on t.id = s.type
                            where s.region = p_region and (s.rest_until is null or s.rest_until < now())), 0)))::bigint
    from public.monsters m join public.zones z on z.id = m.zone_id
   where z.region = p_region and m.kind not in ('boss', 'guard')
$$;

-- ---------------------------------------------------------------------------
-- The place of a settlement
-- ---------------------------------------------------------------------------

-- Which land's heart is nearest to a map point (the map draws lands as these nearest-heart cells).
create or replace function public.region_at(p_x numeric, p_y numeric) returns text
language sql stable security definer set search_path = public as $$
  select id from public.regions order by power(x - p_x, 2) + power(y - p_y, 2) limit 1
$$;

create or replace function public.settlement_make_place(s public.settlements) returns text
language plpgsql security definer set search_path = public as $$
declare r public.regions; t public.settlement_types; zid text := 'stl_' || s.id; secs int;
begin
  select * into r from public.regions where id = s.region;
  select * into t from public.settlement_types where id = s.type;
  insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region, settlement)
  values (zid, s.name, t.blurb, r.min_level, 60, 1000 + s.id, false, r.id, s.id)
  on conflict (id) do update set name = excluded.name, description = excluded.description, region = excluded.region;
  -- 1 map step ~ a 3 minute walk, at least a minute.
  secs := greatest(60, round(sqrt(power(s.x - r.x, 2) + power(s.y - r.y, 2)) * 180))::int;
  if r.entry is not null and not exists (select 1 from public.zone_paths where (a = r.entry and b = zid) or (b = r.entry and a = zid)) then
    insert into public.zone_paths (a, b, seconds) values (r.entry, zid, secs);
  end if;
  update public.settlements set zone = zid where id = s.id;
  return zid;
end $$;

create or replace function public.settlement_place_on_insert() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  perform public.settlement_make_place(new);
  return new;
end $$;
create trigger settlement_place_on_insert after insert on public.settlements
  for each row execute function public.settlement_place_on_insert();

-- A building is gone: whoever stands there is back at the land's entry, and the place disappears.
create or replace function public.settlement_place_on_delete() returns trigger
language plpgsql security definer set search_path = public as $$
declare ent text := (select entry from public.regions where id = old.region);
begin
  if old.zone is null then return old; end if;
  update public.characters set action = null, action_zone = null, action_started_at = null, action_ends_at = null
   where action_zone = old.zone and action in ('travel', 'hunt');
  update public.characters set location = ent where location = old.zone;
  delete from public.zone_paths where a = old.zone or b = old.zone;
  delete from public.zones where id = old.zone;
  return old;
end $$;
create trigger settlement_place_on_delete after delete on public.settlements
  for each row execute function public.settlement_place_on_delete();

select public.settlement_make_place(s) from public.settlements s;

-- ---------------------------------------------------------------------------
-- Building where you choose
-- ---------------------------------------------------------------------------

-- Is this a fair spot for a new building in a land? Null = yes, else why not.
create or replace function public.settlement_spot_error(p_region text, p_x numeric, p_y numeric) returns text
language plpgsql stable security definer set search_path = public as $$
declare r public.regions; d numeric;
begin
  select * into r from public.regions where id = p_region;
  if public.region_at(p_x, p_y) is distinct from p_region then return 'That spot lies outside ' || r.name; end if;
  d := sqrt(power(p_x - r.x, 2) + power(p_y - r.y, 2));
  if d < 0.22 then return 'Too close to the heart of the land'; end if;
  if d > 1.2 then return 'Too far out, in the wilds at the edge of the map'; end if;
  if exists (select 1 from public.settlements s where s.region = p_region and sqrt(power(s.x - p_x, 2) + power(s.y - p_y, 2)) < 0.16) then
    return 'Another building already stands there';
  end if;
  return null;
end $$;

drop function if exists public.settlement_build(text, text);
create or replace function public.settlement_build(p_type text, p_name text default null, p_x numeric default null, p_y numeric default null)
returns bigint
language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('officer'); c public.characters; g public.guilds; t public.settlement_types;
  r public.regions; here text; spot numeric[]; sid bigint; nm text := btrim(coalesce(p_name, '')); why text; i int;
begin
  select * into c from public.characters where id = m.character_id;
  select * into g from public.guilds where id = m.guild_id for update;
  select * into t from public.settlement_types where id = p_type;
  if t.id is null then raise exception 'Unknown building'; end if;
  select z.region into here from public.zones z where z.id = c.location;
  select * into r from public.regions where id = here;
  if r.owner_kind <> 'guild' or r.owner_ref <> g.id::text then raise exception 'Your guild must hold this land to build in it'; end if;
  if exists (select 1 from public.sieges where region = r.id and status = 'pending' and starts_at <= now()) then
    raise exception 'Not while the land is under assault';
  end if;
  if (select count(*) from public.settlements where region = r.id) >= public.settlement_max() then
    raise exception 'A land holds at most % settlements', public.settlement_max();
  end if;
  if (select count(*) from public.settlements where region = r.id and type = t.id) >= t.max_per_land then
    raise exception 'A land holds at most % × %', t.max_per_land, t.name;
  end if;
  if g.treasury < t.cost then raise exception 'The treasury needs % gold for a % (it has %)', t.cost, lower(t.name), g.treasury; end if;
  if nm = '' then
    nm := t.name || ' of ' || regexp_replace(r.name, '^The ', '');
    -- a second camp in the same land gets a side of the compass
    for i in 1..6 loop
      exit when not exists (select 1 from public.zones where lower(name) = lower(nm));
      nm := (array['North','South','East','West','Upper','Lower'])[i] || ' ' || t.name || ' of ' || regexp_replace(r.name, '^The ', '');
    end loop;
  end if;
  if nm !~ '^[A-Za-z][A-Za-z '' -]{2,31}$' then raise exception 'Name must be 3-32 letters (spaces, - and '' allowed)'; end if;
  if exists (select 1 from public.zones where lower(name) = lower(nm)) then raise exception 'A place called % already exists', nm; end if;
  if p_x is not null and p_y is not null then
    why := public.settlement_spot_error(r.id, round(p_x, 3), round(p_y, 3));
    if why is not null then raise exception '%', why; end if;
    spot := array[round(p_x, 3), round(p_y, 3)];
  else
    spot := public.settlement_spot(r.id);
  end if;
  update public.guilds set treasury = treasury - t.cost where id = g.id;
  insert into public.settlements (region, guild_id, type, name, x, y, built_by)
  values (r.id, g.id, t.id, nm, spot[1], spot[2], c.id) returning id into sid;
  update public.characters set discovered = array_append(discovered, 'stl_' || sid)
   where id in (select character_id from public.guild_members where guild_id = g.id) and not ('stl_' || sid) = any (discovered);
  perform public.guild_note(g.id, format('%s built %s (%s) in %s for %s gold from the treasury.', c.name, nm, lower(t.name), r.name, t.cost));
  perform public.system_chat(format('%s [%s] raised a %s in %s.', g.name, g.tag, lower(t.name), r.name));
  return sid;
end $$;

-- ---------------------------------------------------------------------------
-- At the place: collect, raid, upgrade
-- ---------------------------------------------------------------------------

create or replace function public.settlement_collect(p_id bigint) returns bigint
language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('member'); c public.characters; s public.settlements; amt bigint;
begin
  select * into c from public.characters where id = m.character_id;
  select * into s from public.settlements where id = p_id for update;
  if s.id is null or s.guild_id <> m.guild_id then raise exception 'That is not your guild''s'; end if;
  if c.location is distinct from s.zone then raise exception 'Go to % to collect', s.name; end if;
  if c.action is not null then raise exception 'You are busy'; end if;
  amt := public.settlement_stash(s);
  if amt < 1 then raise exception 'Nothing to collect yet'; end if;
  update public.settlements set stash = 0, stash_at = now() where id = s.id;
  update public.guilds set treasury = treasury + amt where id = s.guild_id;
  perform public.guild_note(s.guild_id, format('%s brought %s gold home from %s.', c.name, amt, s.name));
  return amt;
end $$;

create or replace function public.settlement_upgrade(p_id bigint) returns int
language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('officer'); c public.characters; s public.settlements; cost bigint;
begin
  select * into c from public.characters where id = m.character_id;
  select * into s from public.settlements where id = p_id for update;
  if s.id is null or s.guild_id <> m.guild_id then raise exception 'That is not your guild''s'; end if;
  if c.location is distinct from s.zone then raise exception 'Go to % to oversee the work', s.name; end if;
  if s.level >= public.settlement_level_max() then raise exception '% cannot grow any further', s.name; end if;
  if exists (select 1 from public.battles where settlement_id = s.id and status = 'active') then raise exception 'Raiders are at the gate'; end if;
  cost := public.settlement_upgrade_cost(s);
  if (select treasury from public.guilds where id = s.guild_id for update) < cost then
    raise exception 'The treasury needs % gold for that', cost;
  end if;
  update public.guilds set treasury = treasury - cost where id = s.guild_id;
  -- bank the stash at the old rate first
  update public.settlements set stash = public.settlement_stash(s), stash_at = now(), level = level + 1 where id = s.id;
  perform public.guild_note(s.guild_id, format('%s raised %s to level %s for %s gold.', c.name, s.name, s.level + 1, cost));
  return s.level + 1;
end $$;

create or replace function public.settlement_garrison(p_id bigint, p_soldiers int) returns int
language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('officer'); s public.settlements; t public.settlement_types; who text;
  extra int; cost bigint; mx int;
begin
  perform public.settlement_upkeep();
  select * into s from public.settlements where id = p_id for update;
  if s.id is null or s.guild_id <> m.guild_id then raise exception 'That is not your guild''s'; end if;
  select * into t from public.settlement_types where id = s.type;
  mx := public.settlement_soldiers_max(s);
  if p_soldiers is null or p_soldiers < 0 or p_soldiers > mx then
    raise exception '% holds 0 to % soldiers', s.name, mx;
  end if;
  if exists (select 1 from public.battles where settlement_id = s.id and status = 'active') then raise exception 'Raiders are at the gate'; end if;
  extra := p_soldiers - s.soldiers;
  select name into who from public.characters where id = m.character_id;
  if extra > 0 then
    cost := extra::bigint * public.soldier_upkeep();
    if (select treasury from public.guilds where id = s.guild_id) < cost then
      raise exception 'Hiring % soldier% costs % gold from the treasury', extra, case when extra = 1 then '' else 's' end, cost;
    end if;
    update public.guilds set treasury = treasury - cost where id = s.guild_id;
  end if;
  update public.settlements set soldiers = p_soldiers where id = s.id;
  if extra <> 0 then
    perform public.guild_note(s.guild_id, format('%s set the garrison of %s to %s soldier%s.', who, s.name, p_soldiers,
      case when p_soldiers = 1 then '' else 's' end));
  end if;
  return p_soldiers;
end $$;

create or replace function public.settlement_raid(p_id bigint) returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters; s public.settlements; r public.regions; b public.battles; mine uuid; k numeric;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if c.auto_monster is not null then raise exception 'Stop auto-combat first'; end if;
  if c.action is not null then raise exception 'You are already busy'; end if;
  select * into s from public.settlements where id = p_id for update;
  if s.id is null then raise exception 'That settlement is gone'; end if;
  select * into r from public.regions where id = s.region;
  select guild_id into mine from public.guild_members where character_id = c.id;
  if mine = s.guild_id then raise exception 'You cannot raid your own guild'; end if;
  if c.location is distinct from s.zone then raise exception 'Go to % to raid it', s.name; end if;
  perform public.settlement_upkeep();
  select * into s from public.settlements where id = p_id;
  if s.rest_until is not null and s.rest_until > now() then raise exception '% was raided recently. Its guards are on alert', s.name; end if;
  if exists (select 1 from public.battles where settlement_id = s.id and status = 'active') then
    raise exception 'Someone is already raiding %', s.name;
  end if;
  if public.current_hp(c.id) < 1 then raise exception 'You are too wounded. Rest a moment.'; end if;
  k := public.settlement_guard(s);
  update public.characters set action = 'fight', action_zone = c.location, action_ends_at = null where id = c.id;
  b := public.battle_new(c.id, 'guard_' || s.region, 'manual');
  update public.battles set settlement_id = s.id,
         monster_name = case when s.soldiers = 0 then format('Settlers of %s', s.name)
                             else format('Garrison of %s (%s)', s.name, s.soldiers) end,
         monster_hp = round(monster_hp * k), monster_max_hp = round(monster_max_hp * k), monster_atk = round(monster_atk * k, 2)
   where id = b.id returning * into b;
  perform public.guild_note(s.guild_id, format('%s is raiding %s in %s!', c.name, s.name, r.name));
  return public.battle_json(b);
end $$;

create or replace function public.settlement_state() returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare c public.characters := public.my_character(); m public.guild_members;
begin
  perform public.settlement_upkeep();
  select * into m from public.guild_members where character_id = c.id;
  return jsonb_build_object(
    'server_time', now(), 'max_per_land', public.settlement_max(), 'level_max', public.settlement_level_max(),
    'upkeep', public.soldier_upkeep(), 'soldier_power', public.soldier_power(), 'rest_secs', extract(epoch from public.settlement_rest())::int,
    'treasury', (select treasury from public.guilds where id = m.guild_id),
    'types', (select jsonb_agg(to_jsonb(t) order by t.sort) from public.settlement_types t),
    'settlements', (select coalesce(jsonb_agg(jsonb_build_object(
        'id', s.id, 'region', s.region, 'guild_id', s.guild_id, 'guild_name', g.name, 'guild_tag', g.tag, 'color', g.color,
        'type', s.type, 'name', s.name, 'x', s.x, 'y', s.y, 'rest_until', s.rest_until, 'raids', s.raids, 'built_at', s.built_at,
        'stash', public.settlement_stash(s), 'soldiers', s.soldiers, 'upkeep_at', s.upkeep_at,
        'raided_now', exists (select 1 from public.battles b where b.settlement_id = s.id and b.status = 'active'),
        'level', s.level, 'zone', s.zone, 'max_soldiers', public.settlement_soldiers_max(s), 'guard', public.settlement_guard(s),
        'gold_hour', floor(t.gold_hour * public.settlement_mult(s.level)), 'stash_cap', floor(t.stash_cap * public.settlement_mult(s.level)),
        'garrison_pct', t.garrison_pct * (1 + 0.25 * (s.level - 1)), 'upgrade_cost', public.settlement_upgrade_cost(s)
      ) order by s.region, s.id), '[]'::jsonb)
      from public.settlements s join public.guilds g on g.id = s.guild_id join public.settlement_types t on t.id = s.type));
end $$;

revoke execute on function public.settlement_mult(int), public.settlement_soldiers_max(public.settlements),
  public.settlement_guard(public.settlements), public.settlement_upgrade_cost(public.settlements),
  public.settlement_make_place(public.settlements), public.settlement_place_on_insert(), public.settlement_place_on_delete(),
  public.settlement_spot_error(text, numeric, numeric), public.region_at(numeric, numeric)
  from public, anon, authenticated;
revoke execute on function public.settlement_build(text, text, numeric, numeric), public.settlement_upgrade(bigint) from public, anon;
grant execute on function public.settlement_build(text, text, numeric, numeric), public.settlement_upgrade(bigint) to authenticated;

select public.system_chat('Settlements and strategic points are now places you can travel to. Guilds choose where to build them, and can raise them up to level 5.');
