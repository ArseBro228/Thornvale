-- v0.6.0: exploration, planned routes and road ambushes (Arsen's ask, stage 6 of the overhaul).
-- All numbers are guesses to tune.
--
-- * No more level locks on travel or hunting: any place and any land can be reached and any
--   monster fought, at your own risk (Arsen: freedom, with danger as the limit). The map and the
--   path list still show the level of each place.
-- * The world map reveals itself (client side, from characters.discovered): lands you have been to
--   are drawn in full, their neighbours appear as unexplored outlines, and the rest is fog.
-- * Routes: plan_route(p_regions) takes a chain of neighbouring lands and travels them one long
--   road after another, offline too. characters.route holds the lands still to go. stop_route()
--   ends the journey at the next land; continue_route() resumes after an interruption.
-- * Road ambushes: each long road has a 30% chance (less with horse barding, 10% per level) that
--   something from one of the two lands attacks on the way. You fight where you are; win (or flee)
--   and the journey goes on, lose and you limp back to where you set out from.

alter table public.characters
  add column route text[] not null default '{}',
  add column road_from text,
  add column road_ambush_at timestamptz,
  add column road_ambush_monster text,
  add column travel_left int;

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- Freedom: no level locks on where you go or what you hunt.
select pg_temp.patch('public.travel(text)'::regprocedure,
  $a$  if c.level < z.min_level then raise exception 'You need level % to go there', z.min_level; end if;
$a$, '');
select pg_temp.patch(p.oid::regprocedure,
  $a$  if c.level < z.min_level then raise exception 'You need level % to hunt there', z.min_level; end if;
$a$, '')
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('start_fight','start_auto','party_start_fight');

-- Something from the two lands of a road that might jump you on it.
create or replace function public.road_ambusher(p_a text, p_b text) returns text
language sql volatile security definer set search_path = public as $$
  select m.id from public.monsters m join public.zones z on z.id = m.zone_id
   where z.region in (p_a, p_b) and not coalesce(z.city, false) and m.kind <> 'boss'
     and m.id not like 'guard\_%'
   order by (m.kind = 'aggressive') desc, random() limit 1
$$;

create or replace function public.road_ambush_chance(cid uuid) returns numeric
language sql stable security definer set search_path = public as $$
  select greatest(0, 0.30 * (1 - public.mount_barding(cid)))
$$;

-- One long road, starting at p_at (now, or the moment you reached the previous land).
create or replace function public.journey_leg(cid uuid, p_region text, p_at timestamptz) returns timestamptz
language plpgsql security definer set search_path = public as $$
declare c public.characters; r public.regions; cur text; secs numeric; ends timestamptz; ms numeric; mon text;
begin
  select * into c from public.characters where id = cid;
  select * into r from public.regions where id = p_region;
  if r.id is null then raise exception 'Unknown land'; end if;
  if not r.open or r.entry is null then raise exception '% is sealed. No one can get through yet', r.name; end if;
  select z.region into cur from public.zones z where z.id = c.location;
  if cur = r.id then raise exception 'You are already in %', r.name; end if;
  select rr.seconds into secs from public.region_roads rr
   where (rr.a = cur and rr.b = r.id) or (rr.b = cur and rr.a = r.id);
  if secs is null then raise exception 'No road leads to % from here. Go through a neighbouring land', r.name; end if;
  ms := public.mount_speed(cid);
  secs := greatest(60, secs * (1 - least(0.40, public.perk_bonus(cid, 'hunt_speed'))) * (1 - ms));
  ends := p_at + make_interval(secs => secs);
  if random() < public.road_ambush_chance(cid) then mon := public.road_ambusher(cur, r.id); end if;
  update public.characters
     set action = 'travel', action_zone = r.entry, action_started_at = p_at, action_ends_at = ends, road_from = cur,
         road_ambush_monster = mon,
         road_ambush_at = case when mon is null then null else p_at + make_interval(secs => secs * (0.25 + random() * 0.5)) end,
         travel_left = null
   where id = cid;
  perform public.write_log(cid, 'info', format('You %s for %s.', case when ms = 0 then 'set out' else 'ride out' end, r.name));
  return ends;
end $$;

create or replace function public.journey(p_region text) returns timestamptz
language plpgsql security definer set search_path = public as $$
declare c public.characters;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  perform public.city_settle(c.id);
  select * into c from public.characters where id = c.id;
  if c.auto_monster is not null then raise exception 'Stop auto-combat first'; end if;
  if c.action = 'walk' then raise exception 'You are still walking through the city'; end if;
  if c.action is not null then raise exception 'You are busy'; end if;
  update public.characters set route = '{}' where id = c.id;
  return public.journey_leg(c.id, p_region, now());
end $$;

-- A whole route: lands in order, each next to the one before (the first next to where you are).
create or replace function public.plan_route(p_regions text[]) returns timestamptz
language plpgsql security definer set search_path = public as $$
declare c public.characters; cur text; nxt text; ends timestamptz;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if coalesce(cardinality(p_regions), 0) = 0 then raise exception 'Pick where to go'; end if;
  if cardinality(p_regions) > 40 then raise exception 'That route is too long to plan in one go'; end if;
  perform public.city_settle(c.id);
  select * into c from public.characters where id = c.id;
  if c.auto_monster is not null then raise exception 'Stop auto-combat first'; end if;
  if c.action = 'walk' then raise exception 'You are still walking through the city'; end if;
  if c.action is not null then raise exception 'You are busy'; end if;
  select z.region into cur from public.zones z where z.id = c.location;
  foreach nxt in array p_regions loop
    if not exists (select 1 from public.region_roads rr where (rr.a = cur and rr.b = nxt) or (rr.b = cur and rr.a = nxt)) then
      raise exception 'The route breaks at %: no road leads there', coalesce((select name from public.regions where id = nxt), nxt);
    end if;
    if not exists (select 1 from public.regions r where r.id = nxt and r.open and r.entry is not null) then
      raise exception '% is sealed', (select name from public.regions where id = nxt);
    end if;
    cur := nxt;
  end loop;
  ends := public.journey_leg(c.id, p_regions[1], now());
  update public.characters set route = p_regions[2:] where id = c.id;
  if cardinality(p_regions) > 1 then
    perform public.write_log(c.id, 'info', format('Your route: %s.',
      (select string_agg(r.name, ' → ' order by o) from unnest(p_regions) with ordinality u(id, o) join public.regions r on r.id = u.id)));
  end if;
  return ends;
end $$;

-- Stop at the next land (the road you are on still has to be finished).
create or replace function public.stop_route() returns void
language sql security definer set search_path = public as $$
  update public.characters set route = '{}' where user_id = auth.uid()
$$;

create or replace function public.continue_route() returns timestamptz
language plpgsql security definer set search_path = public as $$
declare c public.characters; nxt text; ends timestamptz;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if cardinality(c.route) = 0 then raise exception 'You have no route planned'; end if;
  if c.action is not null then raise exception 'You are busy'; end if;
  if c.auto_monster is not null then raise exception 'Stop auto-combat first'; end if;
  nxt := c.route[1];
  ends := public.journey_leg(c.id, nxt, now());
  update public.characters set route = c.route[2:] where id = c.id;
  return ends;
end $$;

-- cancel_travel also drops the route and any waiting ambush.
create or replace function public.cancel_travel() returns void
language sql security definer set search_path = public as $$
  update public.characters set action = null, action_zone = null, action_ends_at = null, action_started_at = null,
         route = '{}', road_ambush_at = null, road_ambush_monster = null, road_from = null, travel_left = null
   where user_id = auth.uid() and action = 'travel'
$$;

-- sync: road ambushes, resuming after them, and the next leg of a route.
select pg_temp.patch('public.sync_core()'::regprocedure,
  $a$    if c.action = 'travel' and now() >= c.action_ends_at then$a$,
  $b$    if c.action = 'travel' and c.road_ambush_at is not null and now() >= c.road_ambush_at then
      -- Ambushed on the road. The rest of the road waits until the fight is over.
      t := c.road_ambush_at;
      update public.characters
         set action = 'fight', travel_left = greatest(10, ceil(extract(epoch from c.action_ends_at - c.road_ambush_at))::int),
             road_ambush_at = null, road_ambush_monster = null
       where id = c.id;
      if public.hp_at(c.id, t) > 0 and c.road_ambush_monster is not null then
        perform public.write_log(c.id, 'info', 'Something comes at you from the roadside!');
        perform public.battle_new(c.id, c.road_ambush_monster, 'manual', t, true);
      end if;

    elsif c.action = 'travel' and now() >= c.action_ends_at then$b$);

select pg_temp.patch('public.sync_core()'::regprocedure,
  $a$        perform public.battle_new(c.id, amb, 'manual', t, true);
      end if;
$a$,
  $b$        perform public.battle_new(c.id, amb, 'manual', t, true);
      end if;
      update public.characters set road_from = null where id = c.id;
      -- Next leg of a planned route, straight away (offline too).
      if amb is null and cardinality(c.route) > 0 and public.hp_at(c.id, t) > 0
         and exists (select 1 from public.regions r where r.id = c.route[1] and r.open) then
        perform public.journey_leg(c.id, c.route[1], t);
        update public.characters set route = c.route[2:] where id = c.id;
      end if;
$b$);

select pg_temp.patch('public.sync_core()'::regprocedure,
  $a$      update public.characters set action = null, action_zone = null where id = c.id;$a$,
  $b$      if c.travel_left is not null and public.hp_at(c.id, now()) > 0 then
        -- The road goes on after a won (or fled) roadside fight.
        update public.characters set action = 'travel', action_started_at = now(),
               action_ends_at = now() + make_interval(secs => c.travel_left), travel_left = null
         where id = c.id;
        perform public.write_log(c.id, 'info', 'You gather yourself and take to the road again.');
      elsif c.travel_left is not null then
        update public.characters set action = null, action_zone = null, travel_left = null, route = '{}', road_from = null
         where id = c.id;
        perform public.write_log(c.id, 'loss', 'Beaten on the road, you limp back the way you came.');
      else
        update public.characters set action = null, action_zone = null where id = c.id;
      end if;$b$);

-- A roadside fight ends: back on the road (won or fled), or limp home (lost).
select pg_temp.patch('public.battle_conclude(public.battles)'::regprocedure,
  $a$  update public.characters set action = null, action_zone = null, action_ends_at = null, action_started_at = null
   where id = c.id;$a$,
  $b$  if c.travel_left is not null and b.status <> 'lost' then
    update public.characters set action = 'travel', action_started_at = now(),
           action_ends_at = now() + make_interval(secs => c.travel_left), travel_left = null
     where id = c.id;
    perform public.write_log(c.id, 'info', 'You gather yourself and take to the road again.');
  elsif c.travel_left is not null then
    update public.characters set action = null, action_zone = null, action_ends_at = null, action_started_at = null,
           travel_left = null, route = '{}', road_from = null
     where id = c.id;
    perform public.write_log(c.id, 'loss', 'Beaten on the road, you limp back the way you came.');
  else
    update public.characters set action = null, action_zone = null, action_ends_at = null, action_started_at = null
     where id = c.id;
  end if;$b$);

revoke execute on function public.journey_leg(uuid, text, timestamptz), public.road_ambusher(text, text),
  public.road_ambush_chance(uuid) from public, anon, authenticated;
revoke execute on function public.plan_route(text[]), public.stop_route(), public.continue_route() from public, anon;
grant execute on function public.plan_route(text[]), public.stop_route(), public.continue_route(), public.journey(text) to authenticated;
