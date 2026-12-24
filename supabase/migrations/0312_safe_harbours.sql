-- v0.40.5: safe harbours. Nobody is left at sea, in a far port or on a road that cannot go on.
--  1. A planned road adds up ship passages and border writs before it begins; a road that cannot go on ends where the hero stands.
--  2. One helper names the port that takes a hero in. A ship is only brought to a far port that it can leave again.
--  3. From the far lands and their ports there is a passage home.
--  4. A ship whose hull would not survive another water can be towed from where it lies.
--  5. The hold stays shut during a battle; a guest who sleeps for a day does not hold a ship back; those aboard see who comes and goes;
--     a fishing boat that is sent back returns its gold.
--  6. Heroes who are stuck today are brought home, once.
-- Safe to run again.

drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ------------------------------------------------------------------------------------------------
-- 1. The planned road
-- ------------------------------------------------------------------------------------------------
create or replace function public.ship_fare(p_from text, p_to text) returns int
language sql stable security definer set search_path = public as $$
  select coalesce((select max(r.fare) from public.region_roads r where r.kind = 'ship' and ((r.a = p_from and r.b = p_to) or (r.a = p_to and r.b = p_from))), 0)
$$;
revoke all on function public.ship_fare(text, text) from public, anon, authenticated;

/** What the hero has to have for the next road: the passage and the border writ. A caravan toll is taken before the writ is bought. */
create or replace function public.leg_cost(cid uuid, p_to text) returns bigint
language plpgsql stable security definer set search_path = public as $$
declare c public.characters; cur text; cost bigint;
begin
  select * into c from public.characters where id = cid;
  select region into cur from public.zones where id = c.location;
  cost := public.ship_fare(cur, p_to);
  if public.border_due(cid, cur, p_to) is not null then
    cost := cost + public.border_fee(c.level) + coalesce((select t.toll from public.caravan_toll_due(cid, p_to) t limit 1), 0);
  end if;
  return cost;
end $$;
revoke all on function public.leg_cost(uuid, text) from public, anon, authenticated;

select pg_temp.patch('public.leg_ok(uuid, text)', $a$return public.border_due(cid, cur, p_to) is null or c.gold >= public.border_fee(c.level);$a$,
  $b$return c.gold >= public.leg_cost(cid, p_to);   /* v0405 passage and writ */$b$);

/** The next road of a planned route. If it cannot be taken, the hero stays at the place that was reached, and the route ends. */
create or replace function public.route_next(cid uuid, t timestamptz) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters; nxt text; here text; there text; cost bigint;
begin
  select * into c from public.characters where id = cid;
  nxt := c.route[1];
  if exists (select 1 from public.regions r where r.id = nxt and r.open) and public.leg_ok(cid, nxt) then
    begin
      perform public.journey_leg(cid, nxt, t);
      update public.characters set route = c.route[2:] where id = cid;
      return;
    exception when others then
      -- What the caller can try again (a lock, a deadlock, a server that is short of something) is not the end of a route.
      if left(sqlstate, 2) in ('40', '53', '55', '57', '58', 'XX') then raise; end if;
      if sqlstate <> 'P0001' then raise warning 'route_next:%:%', sqlstate, sqlerrm; end if;
    end;
  end if;
  update public.characters set route = '{}' where id = cid;
  select name into here from public.zones where id = c.location;
  select name into there from public.regions where id = nxt;
  cost := public.leg_cost(cid, nxt);
  perform public.write_log(cid, 'info', case when cost > c.gold
    then format('Your route ends at %s: the way on to %s costs %s gold, and you do not have that much.', here, there, cost)
    else format('Your route ends at %s: the way on to %s is closed to you for now.', here, coalesce(there, nxt)) end);
end $$;
revoke all on function public.route_next(uuid, timestamptz) from public, anon, authenticated;

select pg_temp.patch('public.sync_core_v0166()', $a$      if amb is null and cardinality(c.route) > 0 and public.hp_at(c.id, t) > 0
         and exists (select 1 from public.regions r where r.id = c.route[1] and r.open) and public.leg_ok(c.id, c.route[1]) /* v0211 */ then
        perform public.journey_leg(c.id, c.route[1], t);
        update public.characters set route = c.route[2:] where id = c.id;
      end if;$a$, $b$      if amb is null and cardinality(c.route) > 0 and public.hp_at(c.id, t) > 0 then
        perform public.route_next(c.id, t);   /* v0405 */
      end if;$b$);

select pg_temp.patch('public.plan_route_check(uuid, text[])', $a$dues text[] := '{}'; total int;$a$, $b$dues text[] := '{}'; total int; fares int := 0;$b$);
select pg_temp.patch('public.plan_route_check(uuid, text[])', $a$    due := public.border_due(cid, cur, nxt);$a$, $b$    fares := fares + public.ship_fare(cur, nxt);   /* v0405 */
    due := public.border_due(cid, cur, nxt);$b$);
select pg_temp.patch('public.plan_route_check(uuid, text[])', $a$  if total > c.gold then$a$, $b$  if fares > 0 and fares + total > c.gold then
    raise exception 'This route costs % gold (ship passages %, border writs %), and you have %', fares + total, fares, total, c.gold
      using detail = public.err_ev('e_route_cost', jsonb_build_array(fares + total, fares, total, c.gold));
  end if;
  if total > c.gold then$b$);

-- ------------------------------------------------------------------------------------------------
-- 2. The port that takes a hero in
-- ------------------------------------------------------------------------------------------------
/** Whalefall, the Sunless Coast and Worldsend: no road and no ferry leaves them. */
create or replace function public.far_land(p_region text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.regions r where r.id = p_region and r.continent in ('whalefall', 'sunless', 'worldsend'))
$$;
revoke all on function public.far_land(text) from public, anon, authenticated;

/** The nearest port on a home continent. For a ship (p_water: the roughest water it takes) also a far one, if it can leave it by itself. */
create or replace function public.tow_port(px numeric, py numeric, p_water int default 0) returns text
language sql stable security definer set search_path = public as $$
  select p.city from public.sea_ports p join public.regions r on r.id = p.region
   where not public.far_land(r.id) or p_water >= (select min(w.kind) from public.sea_waters w where r.id = any(w.shore))
   order by power(r.x - px, 2) + power(r.y - py, 2), p.city limit 1
$$;
revoke all on function public.tow_port(numeric, numeric, int) from public, anon, authenticated;

select pg_temp.patch('public.hero_leaves(uuid)', $a$    select p.city into port from public.sea_ports p join public.regions r on r.id = p.region order by power(r.x - x.x, 2) + power(r.y - x.y, 2) limit 1;$a$,
  $b$    port := public.tow_port(x.x, x.y);   /* v0405 */$b$);

/** The part of the cargo that is gone when fishermen tow the ship. */
create or replace function public.ship_tow_part(s public.ships, sp jsonb, p_why text) returns numeric
language sql stable security definer set search_path = public as $$
  select case when p_why = 'gank' then 0 else 1 end * public.ct('ship_tow') * (1 - least(0.9, coalesce((sp -> 'fx' ->> 'tow')::numeric, 0)))
       * case when p_why in ('battle', 'call') then 1 - coalesce((select b.hidden from public.ship_builds b where b.id = s.build), 0) else 1 end
$$;
revoke all on function public.ship_tow_part(public.ships, jsonb, text) from public, anon, authenticated;

select pg_temp.patch('public.ship_towed(bigint, timestamptz, text)', $a$  select p.city into port from public.sea_ports p join public.regions r on r.id = p.region order by power(r.x - w.x, 2) + power(r.y - w.y, 2) limit 1;
  x := case when p_why = 'gank' then 0 else 1 end * public.ct('ship_tow') * (1 - least(0.9, coalesce((sp -> 'fx' ->> 'tow')::numeric, 0)))
       * case when p_why = 'battle' then 1 - coalesce((select b.hidden from public.ship_builds b where b.id = s.build), 0) else 1 end;$a$,
  $b$  port := public.tow_port(w.x, w.y, (sp ->> 'water')::int);   /* v0405 */
  x := public.ship_tow_part(s, sp, p_why);$b$);
select pg_temp.patch('public.ship_towed(bigint, timestamptz, text)', $a$public.write_log(cid, 'loss', case when p_why = 'gank' then$a$,
  $b$public.write_log(cid, 'loss', case when p_why = 'call' then format('Fishermen take %s in tow and bring her to %s. %s of the cargo are gone.', s.name, (select name from public.zones where id = port), gone) when p_why = 'gank' then$b$);

/** Brings a hero into the harbour of a port. */
create or replace function public.hero_to_harbour(cid uuid, p_city text) returns void
language plpgsql security definer set search_path = public as $$
begin
  update public.characters set location = p_city, action = null, action_zone = null, action_started_at = null, action_ends_at = null,
         discovered = case when p_city = any(discovered) then discovered else discovered || p_city end where id = cid;
  -- A hero who comes into a city stands at its gate; from a ship it is the harbour.
  update public.characters set city_spot = (select id from public.city_spots where city = p_city and kind = 'harbour' limit 1) where id = cid;
end $$;
revoke all on function public.hero_to_harbour(uuid, text) from public, anon, authenticated;

select pg_temp.patch('public.ship_in_port(bigint, text, timestamptz)', $a$    update public.characters set location = p_city, action = null, action_zone = null, action_started_at = null, action_ends_at = null,
           discovered = case when p_city = any(discovered) then discovered else discovered || p_city end where id = cid;
    -- A hero who comes into a city stands at its gate; from a ship it is the harbour.
    update public.characters set city_spot = (select id from public.city_spots where city = p_city and kind = 'harbour' limit 1) where id = cid;$a$,
  $b$    perform public.hero_to_harbour(cid, p_city);$b$);

-- ------------------------------------------------------------------------------------------------
-- 3. The passage home
-- ------------------------------------------------------------------------------------------------
/** Where a fishing boat (from the far lands: a pilot) would take the hero, for how much and how long. Null: nobody has to come. */
create or replace function public.sea_passage(c public.characters) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare px numeric; py numeric; far boolean;
begin
  if exists (select 1 from public.ship_aboard a join public.ships s on s.id = a.ship_id where a.character_id = c.id and s.owner_id = c.id) then return null; end if;
  if c.location like 'sea\_%' then select w.x, w.y, exists (select 1 from unnest(w.shore) l where public.far_land(l)) into px, py, far from public.sea_waters w where w.id = substr(c.location, 5)::int;
  else select r.x, r.y, public.far_land(r.id) into px, py, far from public.zones z join public.regions r on r.id = z.region where z.id = c.location and z.dungeon is null and public.isle_land(r.id); end if;
  if px is null then return null; end if;
  return jsonb_build_object('city', public.tow_port(px, py), 'gold', least(c.gold, (case when far then 40 else 20 end) * c.level), 'secs', case when far then 5400 else 2700 end, 'far', far);
end $$;
revoke all on function public.sea_passage(public.characters) from public, anon, authenticated;

/** What the boat was paid, for the hero who sends it back. Belongs to the journey that began at that moment and to no other. */
create table if not exists public.sea_fares (
  character_id uuid primary key references public.characters(id) on delete cascade,
  gold int not null check (gold >= 0),
  started_at timestamptz not null
);
alter table public.sea_fares enable row level security;
revoke all on public.sea_fares from public, anon, authenticated;
select pg_temp.patch('public.export_tables()', $a$['aboard', 'ship_aboard', 'character_id'],$a$, $b$['aboard', 'ship_aboard', 'character_id'], ['sea_fares', 'sea_fares', 'character_id'],$b$);

create or replace function public.sea_rescue() returns timestamptz
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.sea_hero(); w jsonb := public.sea_passage(c); fee int; port text; ends timestamptz; sid bigint;
begin
  if w is null then raise exception 'Nobody has to rescue you here' using detail = public.err_ev('e_sea_no_rescue', '[]'::jsonb); end if;
  if c.action is not null then raise exception '%', public.busy_why(c); end if;
  if public.wanted(c.id) then raise exception 'Fishermen do not take Wanted heroes' using detail = public.err_ev('e_sea_rescue_wanted', '[]'::jsonb); end if;
  fee := (w ->> 'gold')::int; port := w ->> 'city'; ends := now() + make_interval(secs => (w ->> 'secs')::int);
  delete from public.ship_aboard where character_id = c.id returning ship_id into sid;
  update public.characters set gold = gold - fee, action = 'travel', action_zone = port, action_started_at = now(), action_ends_at = ends, route = '{}', walk_route = '{}', road_from = null where id = c.id;
  insert into public.sea_fares (character_id, gold, started_at) values (c.id, fee, now()) on conflict (character_id) do update set gold = excluded.gold, started_at = excluded.started_at;
  perform public.write_log(c.id, 'info', case when (w ->> 'far')::boolean
    then format('A pilot takes you aboard for the long way home, to %s, for %s gold.', (select name from public.zones where id = port), fee)
    else format('A fishing boat answers your signal fire and takes you to %s for %s gold.', (select name from public.zones where id = port), fee) end);
  if sid is not null then perform public.sea_poke(sid, c.id); end if;
  return ends;
end $$;

select pg_temp.patch('public.ship_state()', $a$(select json_build_object('city', q.p, 'gold', least(c.gold, 20 * c.level)) from (select public.sea_stranded(c) p) q where q.p is not null)$a$, $b$public.sea_passage(c)$b$);
drop function if exists public.sea_stranded(public.characters);

-- A boat that is sent back returns its gold.
select pg_temp.patch('public.cancel_travel()', $a$  update public.characters set action = null,$a$, $b$  select public.write_log(c.id, 'info', format('The boat turns back, and you get your %s gold again.', f.gold))   /* v0405 */
    from public.characters c join public.sea_fares f on f.character_id = c.id and f.started_at = c.action_started_at
   where c.user_id = auth.uid() and c.action = 'travel' and f.gold > 0;
  update public.characters set gold = least(2000000000, gold::bigint + coalesce((select f.gold from public.sea_fares f where f.character_id = characters.id and f.started_at = characters.action_started_at), 0))::int,
         action = null,$b$);

-- ------------------------------------------------------------------------------------------------
-- 4. A tow from where the ship lies
-- ------------------------------------------------------------------------------------------------
create or replace function public.ship_tow(p_ship bigint) returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.sea_hero(); s public.ships := public.ship_of(c.id, p_ship); sp jsonb; h record; ids uuid[]; gone int;
begin
  if not exists (select 1 from public.ship_aboard where character_id = c.id and ship_id = s.id) then raise exception 'Go aboard first' using detail = public.err_ev('e_ship_go_aboard', '[]'::jsonb); end if;
  if s.state <> 'anchored' then raise exception 'You are not at anchor' using detail = public.err_ev('e_ship_not_anchored', '[]'::jsonb); end if;
  if c.action is not null then raise exception '%', public.busy_why(c); end if;
  sp := public.ship_spec(s.hull, s.build, s.parts);
  if public.ship_hp(s, sp, now()) >= (sp ->> 'hp')::numeric * 0.1 then raise exception '% can still sail by herself', s.name using detail = public.err_ev('e_ship_no_tow', jsonb_build_array(s.name)); end if;
  select coalesce(array_agg(a.character_id order by a.character_id), '{}') into ids from public.ship_aboard a where a.ship_id = s.id;
  for h in select unnest(ids) id loop perform public.gather_stop_for(h.id); end loop;
  gone := public.ship_towed(s.id, now(), 'call');
  for h in select unnest(ids) id loop if h.id <> c.id then perform public.poke(h.id, 'ship'); end if; end loop;
  return json_build_object('city', (select city from public.ships where id = s.id), 'gone', gone);
end $$;
revoke all on function public.ship_tow(bigint) from public, anon;
grant execute on function public.ship_tow(bigint) to authenticated;

-- ------------------------------------------------------------------------------------------------
-- 5. The hold in a battle, a sleeping guest, who comes and goes
-- ------------------------------------------------------------------------------------------------
select pg_temp.patch('public.ship_load(bigint, jsonb)', $a$  free := public.ship_room(s);$a$, $b$  if s.state = 'battle' then raise exception 'The hold stays shut until the battle is over' using detail = public.err_ev('e_ship_hold_shut', '[]'::jsonb); end if;   /* v0405 */
  free := public.ship_room(s);$b$);
select pg_temp.patch('public.ship_unload(bigint, jsonb)', $a$  free := public.res_cap(c.id) - public.res_used(c.id);$a$, $b$  if s.state = 'battle' then raise exception 'The hold stays shut until the battle is over' using detail = public.err_ev('e_ship_hold_shut', '[]'::jsonb); end if;   /* v0405 */
  free := public.res_cap(c.id) - public.res_used(c.id);$b$);

/** Somebody who was in the game within the last day is aboard a ship at anchor: it is not taken away from under them. */
create or replace function public.ship_held(s public.ships) returns boolean
language sql stable security definer set search_path = public as $$
  select s.state = 'anchored' and exists (select 1 from public.ship_aboard a join public.characters o on o.id = a.character_id where a.ship_id = s.id and o.seen_at > now() - interval '1 day')
$$;
revoke all on function public.ship_held(public.ships) from public, anon, authenticated;

select pg_temp.patch('public.ship_fetch(bigint)', $a$  if s.state = 'anchored' and exists (select 1 from public.ship_aboard a join public.characters o on o.id = a.character_id where a.ship_id = s.id and (s.guild_id is null or o.seen_at > now() - interval '1 day')) then$a$,
  $b$  if public.ship_held(s) then   /* v0405 */$b$);
select pg_temp.patch('public.ship_fetch(bigint)', $a$s public.ships := public.ship_of(c.id, p_ship); q jsonb;$a$, $b$s public.ships := public.ship_of(c.id, p_ship); q jsonb; g uuid;$b$);
select pg_temp.patch('public.ship_fetch(bigint)', $a$  delete from public.ship_aboard where ship_id = s.id;$a$, $b$  -- Whoever has been asleep aboard for longer than a day wakes up in the port.
  if s.state = 'anchored' then
    for g in select a.character_id from public.ship_aboard a where a.ship_id = s.id order by 1 loop
      perform public.gather_stop_for(g);
      perform public.hero_to_harbour(g, c.location);
      perform public.write_log(g, 'info', format('While you slept, a pilot brought %s and you to %s.', s.name, (select name from public.zones where id = c.location)));
    end loop;
  end if;
  delete from public.ship_aboard where ship_id = s.id;$b$);

select pg_temp.patch('public.ship_json(ships, characters)', $a$'mood', s.mood, 'open_to', s.open_to, 'reach', reach,$a$, $b$'mood', s.mood, 'open_to', s.open_to, 'reach', reach, 'held', public.ship_held(s),$b$);
select pg_temp.patch('public.ship_json(ships, characters)', $a$    || case when mine and st = 'docked' then jsonb_build_object('repair'$a$, $b$    -- v0405: a hull that no longer sails: where fishermen would tow it, and what part of the cargo that costs.
    || case when s.state = 'anchored' and public.ship_hp(s, sp, now()) < (sp ->> 'hp')::numeric * 0.1 then jsonb_build_object('tow', (select jsonb_build_object('city', public.tow_port(w.x, w.y, (sp ->> 'water')::int), 'part', public.ship_tow_part(s, sp, 'call')) from public.sea_waters w where w.id = s.water)) else '{}'::jsonb end
    || case when mine and st = 'docked' then jsonb_build_object('repair'$b$);

select pg_temp.patch('public.ship_ashore(text)', $a$  if s.state = 'docked' then delete from public.ship_aboard where character_id = c.id; return; end if;$a$, $b$  if s.state = 'docked' then delete from public.ship_aboard where character_id = c.id; perform public.sea_poke(s.id, c.id); return; end if;   /* v0405 */$b$);
select pg_temp.patch('public.ship_ashore(text)', $a$  perform public.write_log(c.id, 'info', case when z.id = any(c.discovered) then format('The boat puts you ashore$a$, $b$  perform public.sea_poke(s.id, c.id);   /* v0405 */
  perform public.write_log(c.id, 'info', case when z.id = any(c.discovered) then format('The boat puts you ashore$b$);
select pg_temp.patch('public.ship_board(bigint)', $a$  if c.id <> s.owner_id then perform public.write_log(s.owner_id, 'info', format('%s comes aboard$a$, $b$  perform public.sea_poke(s.id, c.id);   /* v0405 */
  if c.id <> s.owner_id then perform public.write_log(s.owner_id, 'info', format('%s comes aboard$b$);

-- ------------------------------------------------------------------------------------------------
-- 6. Heroes who are stuck today are brought home, free of charge
-- ------------------------------------------------------------------------------------------------
-- Who: idle heroes in the port of a far land, or at sea without a ship, who have no ship that could take them away (their own, wherever it is,
-- or one whose captain would take them along). A ship of theirs that lies in that port and cannot leave it comes home with them.
-- Whoever is busy at the moment is left alone: the passage home is there for them now.
do $$
declare h record; s record; home text; first boolean; heroes int := 0; towed int := 0; adrift int := 0;
begin
  for h in
    select c.id, c.location, l.continent, coalesce(w.x, l.x) x, coalesce(w.y, l.y) y, p.city port, w.id water,
           (select min(k.kind) from public.sea_ports q join public.regions r on r.id = q.region join public.sea_waters k on r.id = any(k.shore) where r.continent = l.continent) need
      from public.characters c
      left join public.zones z on z.id = c.location
      left join public.regions l on l.id = z.region
      left join public.sea_waters w on c.location = 'sea_' || w.id
      left join public.sea_ports p on p.city = c.location
     where (w.id is not null or (p.city is not null and l.continent in ('whalefall', 'sunless', 'worldsend')))
       and c.action is null and c.auto_monster is null and c.group_auto is null and not public.wanted(c.id)
       and not exists (select 1 from public.battles b where b.character_id = c.id and b.status = 'active')
       and not exists (select 1 from public.pvp_fights f where f.status = 'active' and c.id = any(f.side_a || f.side_b))
       and not exists (select 1 from public.ship_aboard a join public.ships o on o.id = a.ship_id where a.character_id = c.id and o.state <> 'docked')
     order by c.id for update of c
  loop
    if h.water is null then
      continue when exists (select 1 from public.ships o where o.owner_id = h.id and (public.ship_spec(o.hull, o.build, o.parts) ->> 'water')::int >= h.need);
      -- A ship that cannot leave this port was towed here, and goes home with its captain. Without one, a ship of friends will do, or any near one that takes everybody.
      continue when not exists (select 1 from public.ships o where o.owner_id = h.id and o.state = 'docked' and o.city = h.port)
        and exists (select 1 from public.ships o left join public.sea_ports q on q.city = o.city left join public.sea_waters k on k.id = o.water
                      left join public.regions r on r.continent = h.continent and (r.id = q.region or r.id = any(k.shore))
                     where o.owner_id <> h.id and o.state <> 'building' and (o.open_to <> 'all' or r.id is not null) and public.ship_friend(o, h.id)
                       and (public.ship_spec(o.hull, o.build, o.parts) ->> 'water')::int >= h.need);
    end if;
    home := public.tow_port(h.x, h.y); first := true;
    for s in select o.id from public.ships o where o.owner_id = h.id and o.state = 'docked' and o.city = h.port order by o.id for update loop
      -- Whoever waited aboard stays in the harbour and is looked at as a hero of their own.
      delete from public.ship_aboard where ship_id = s.id;
      if first then insert into public.ship_aboard (character_id, ship_id) values (h.id, s.id) on conflict (character_id) do update set ship_id = excluded.ship_id, since = now(); end if;
      perform public.ship_in_port(s.id, home, now());
      first := false; towed := towed + 1;
    end loop;
    if first then
      delete from public.ship_aboard where character_id = h.id;
      perform public.hero_to_harbour(h.id, home);
      perform public.write_log(h.id, 'info', format('A fishing boat answers your signal fire and takes you to %s for %s gold.', (select name from public.zones where id = home), 0));
    end if;
    update public.characters set route = '{}', walk_route = '{}', road_from = null, travel_left = null, road_ambush_at = null, road_ambush_monster = null where id = h.id;
    heroes := heroes + 1; adrift := adrift + (h.water is not null)::int;
  end loop;
  raise notice 'safe harbours: % hero(es) brought home (% of them adrift at sea), with % ship(s)', heroes, adrift, towed;
end $$;
-- ---- Ukrainian (written by scripts/l10n0312/gen.mjs) ----
-- Interface, patch notes and journal lines (32)
with t(k, uk, src) as (values
  ('<strong>Across the Open Sea</strong> (v0.21.4): three continents for levels 41 to 70 lie beyond the coast. <strong>Varrowmere</strong> (41-50) to the east, the <strong>Kharzul Wastes</strong> (50-60) to the north and the <strong>Briar Cradle</strong> (60-70) to the west. Each has one free port town with every city service: Varrow Landing, Dustwater and Last Wharf. Ships sail from every kingdom''s capital to Varrow Landing, from there to Dustwater, and from there to Last Wharf, for a fare (400, 1,200 and 3,000 gold, paid when the ship sails, both ways). A route is only begun when you have the gold for all its passages and border writs; if the gold is gone on the way, you stay where you have arrived. On each continent, danger rises with the distance from its port. Outside the ports no kingdom keeps the peace: anyone may attack anyone, as around Ashcross. Every land there has a mine and a wood or herb patch of its level''s tier, from Duskiron at level 40 to Vaelsteel at 70.', '<strong>За Відкритим морем</strong> (v0.21.4): за узбережжям лежать три континенти для рівнів 41–70. <strong>Варровмір</strong> (41–50) на сході, <strong>Пустки Харзулу</strong> (50–60) на півночі та <strong>Колиска Терну</strong> (60–70) на заході. Кожен має одне вільне портове місто з усіма міськими послугами: Варровська Пристань, Пилова Вода й Остання Пристань. Кораблі пливуть зі столиці кожного королівства до Варровської Пристані, звідти до Пилової Води, а звідти до Останньої Пристані за плату (400, 1 200 і 3 000 золота, сплачується при відплитті, в обидва боки). Маршрут починається лише тоді, коли вам вистачає золота на всі його переправи й прикордонні грамоти; якщо золото скінчиться в дорозі, ви лишитеся там, куди дійшли. На кожному континенті небезпека зростає з відстанню від порту. Поза портами жодне королівство не тримає миру: будь-хто може напасти на будь-кого, як довкола Ешкроса. Кожна земля там має шахту й ліс або трав''яну ділянку рангу свого рівня, від рангу «Сутінкове залізо» на рівні 40 до рангу «Ваельська сталь» на рівні 70.', '<strong>Across the Open Sea</strong> (v0.21.4): three continents for levels 41 to 70 lie beyond the coast. <strong>Varrowmere</strong> (41-50) to the east, the <strong>Kharzul Wastes</strong> (50-60) to the north and the <strong>Briar Cradle</strong> (60-70) to the west. Each has one free port town with every city service: Varrow Landing, Dustwater and Last Wharf. Ships sail from every kingdom''s capital to Varrow Landing, from there to Dustwater, and from there to Last Wharf, for a fare (400, 1,200 and 3,000 gold, paid when the ship sails, both ways). A route is only begun when you have the gold for all its passages and border writs; if the gold is gone on the way, you stay where you have arrived. On each continent, danger rises with the distance from its port. Outside the ports no kingdom keeps the peace: anyone may attack anyone, as around Ashcross. Every land there has a mine and a wood or herb patch of its level''s tier, from Duskiron at level 40 to Vaelsteel at 70.'),
  ('<strong>Friends.</strong> You decide who may come aboard: nobody, friends, or everybody in the harbour. Whoever is aboard when you set sail comes along. You are the captain and choose the way. What friends load into the hold belongs to you. A friend who waits in open water while you are away can wave for a fishing boat.', '<strong>Друзі.</strong> Ви вирішуєте, хто може зійти на борт: ніхто, друзі чи всі в гавані. Хто на борту, коли ви відпливаєте, той пливе з вами. Ви капітан і обираєте шлях. Те, що друзі вантажать у трюм, належить вам. Друг, який чекає у відкритій воді, поки вас немає, може помахати рибальському човну.', '<strong>Friends.</strong> You decide who may come aboard: nobody, friends, or everybody in the harbour. Whoever is aboard when you set sail comes along. You are the captain and choose the way. What friends load into the hold belongs to you. A friend who waits in open water while you are away can wave for a fishing boat.'),
  ('<strong>The hull</strong> wears down a little with every water. A ship is never lost: when the hull is gone, it is towed to a port, and a quarter of what is in the hold stays in the sea. With less than a tenth of its hull a ship does not set sail. If it lies at anchor then, <strong>Call for a tow</strong>: the price is the same.', '<strong>Корпус</strong> трохи зношується з кожною водою. Корабель ніколи не пропадає: коли корпусу не лишається, його відбуксирують до порту, а чверть того, що в трюмі, забирає море. Якщо від корпусу лишилося менш ніж десята частина, корабель не відпливає. Коли він тоді стоїть на якорі, натисніть <strong>Викликати буксир</strong>: ціна та сама.', '<strong>The hull</strong> wears down a little with every water. A ship is never lost: when the hull is gone, it is towed to a port, and a quarter of what is in the hold stays in the sea. With less than a tenth of its hull a ship does not set sail. If it lies at anchor then, <strong>Call for a tow</strong>: the price is the same.'),
  ('<strong>Which port?</strong> The nearest one. To Whalefall, the Sunless Coast or Worldsend a ship is only towed if it can leave from there again; otherwise it goes to the nearest port at home.', '<strong>До якого порту?</strong> До найближчого. До Китового Кладовища, Безсонячного Берега чи Краю Світу корабель буксирують, лише якщо він зможе звідти відплисти; інакше його ведуть до найближчого порту вдома.', '<strong>Which port?</strong> The nearest one. To Whalefall, the Sunless Coast or Worldsend a ship is only towed if it can leave from there again; otherwise it goes to the nearest port at home.'),
  ('<strong>Without a ship on an island?</strong> Light a signal fire on the beach. A fishing boat takes you to the nearest port at home in 45 minutes, for 20 gold a level. From Whalefall, the Sunless Coast and Worldsend a pilot takes you home in 90 minutes, for 40 gold a level: from the beach, or from the Harbour of the port (<strong>Passage home</strong>). If you have less gold, they take what there is, and if you turn back on the way you get it again. Wanted heroes are not taken. From any harbour you can send a pilot for a ship you left behind, unless somebody is aboard who was in the game within the last day.', '<strong>На острові без корабля?</strong> Запаліть на березі сигнальний вогонь. Рибальський човен відвезе вас до найближчого порту вдома за 45 хвилин, по 20 золота за рівень. З Китового Кладовища, Безсонячного Берега та Краю Світу лоцман відвезе вас додому за 90 хвилин, по 40 золота за рівень: з берега або з Гавані порту (<strong>Дорога додому</strong>). Якщо золота менше, візьмуть те, що є, а якщо ви повернете з дороги, золото вам віддадуть. Героїв у розшуку не беруть. З будь-якої гавані можна послати лоцмана по корабель, який ви десь лишили, якщо на борту немає нікого, хто був у грі протягом останньої доби.', '<strong>Without a ship on an island?</strong> Light a signal fire on the beach. A fishing boat takes you to the nearest port at home in 45 minutes, for 20 gold a level. From Whalefall, the Sunless Coast and Worldsend a pilot takes you home in 90 minutes, for 40 gold a level: from the beach, or from the Harbour of the port (<strong>Passage home</strong>). If you have less gold, they take what there is, and if you turn back on the way you get it again. Wanted heroes are not taken. From any harbour you can send a pilot for a ship you left behind, unless somebody is aboard who was in the game within the last day.'),
  ('<strong>If you lose,</strong> the ship is towed to a port with a tenth of its hull, and a quarter of the cargo is gone. The ship is never lost, and your hero is unhurt.', '<strong>Якщо ви програли,</strong> корабель буксирують до порту з десятою частиною корпусу, а чверть вантажу зникає. Сам корабель не втратити ніколи, і ваш герой цілий.', '<strong>If you lose,</strong> the ship is towed to a port with a tenth of its hull, and a quarter of the cargo is gone. The ship is never lost, and your hero is unhurt.'),
  ('<strong>What it is about.</strong> The beaten ship is towed to a port and loses a quarter of its cargo. During the battle the hold stays shut. The winner gets all of that quarter, or half of it if the ship was sunk, as much as the hold has room for. From a ship with a hidden hold it is only a tenth of the cargo. Nobody loses the ship, gear, gold or anything from their bag.', '<strong>Що на кону.</strong> Переможений корабель буксирують до порту, і він втрачає чверть вантажу. Під час битви трюм зачинений. Переможець забирає всю цю чверть, а якщо корабель потопили, то половину її, скільки вміститься в трюм. З корабля зі схованим трюмом це лише десята частина вантажу. Корабля, спорядження, золота чи речей із торби ніхто не втрачає.', '<strong>What it is about.</strong> The beaten ship is towed to a port and loses a quarter of its cargo. During the battle the hold stays shut. The winner gets all of that quarter, or half of it if the ship was sunk, as much as the hold has room for. From a ship with a hidden hold it is only a tenth of the cargo. Nobody loses the ship, gear, gold or anything from their bag.'),
  ('<strong>How to get there.</strong> Only by ship, across the outer ocean, so you need one that can take rough water. At the tip of the first rib stands <strong>Ribharbour</strong>, the only harbour there, with everything that a city has, except the Merchant Embassy. A boat can also be pulled up in fourteen other lands along the shore, at the ends of the bones; everywhere else the bone stands too steep. If your ship is gone, light a signal fire on the beach or ask at the Harbour, and a pilot takes you home for gold.', '<strong>Як туди дістатися.</strong> Лише кораблем, через зовнішній океан, тож потрібен такий, що витримає неспокійну воду. На кінчику першого ребра стоїть <strong>Реберна Гавань</strong>, єдина тамтешня гавань, у якій є все, що має бути в місті, крім Купецького посольства. Човен можна витягти на берег іще в чотирнадцяти землях, на кінцях кісток; деінде кістка надто стрімка. Якщо вашого корабля вже немає, запаліть на березі сигнальний вогонь або спитайте в Гавані, і лоцман за золото відвезе вас додому.', '<strong>How to get there.</strong> Only by ship, across the outer ocean, so you need one that can take rough water. At the tip of the first rib stands <strong>Ribharbour</strong>, the only harbour there, with everything that a city has, except the Merchant Embassy. A boat can also be pulled up in fourteen other lands along the shore, at the ends of the bones; everywhere else the bone stands too steep. If your ship is gone, light a signal fire on the beach or ask at the Harbour, and a pilot takes you home for gold.'),
  ('<strong>How to get there.</strong> Only by ship, and through the <strong>dark water</strong>, which asks more of a ship than the way to Whalefall: 52, as the Shipyard counts it. A Brig of good planks can do it, a Frigate of almost any. At the end of the bay lies <strong>Wickhaven</strong>, the city whose lamps have never gone out, with everything that a city has, except the Merchant Embassy. A boat can be pulled up in sixteen other lands along the shore. If your ship is gone, light a signal fire on the beach or ask at the Harbour, and a pilot takes you home for gold.', '<strong>Як туди дістатися.</strong> Лише кораблем і через <strong>темну воду</strong>, яка вимагає від корабля більшого, ніж дорога до Китового Кладовища: 52 за рахунком Корабельні. Бриг із добрих дощок упорається, Фрегат майже з будь-яких. У кінці затоки лежить <strong>Ґнотова Гавань</strong>, місто, лампи якого ніколи не гасли. У ній є все, що має бути в місті, крім Купецького посольства. Човен можна витягти на берег іще в шістнадцяти землях уздовж моря. Якщо вашого корабля вже немає, запаліть на березі сигнальний вогонь або спитайте в Гавані, і лоцман за золото відвезе вас додому.', '<strong>How to get there.</strong> Only by ship, and through the <strong>dark water</strong>, which asks more of a ship than the way to Whalefall: 52, as the Shipyard counts it. A Brig of good planks can do it, a Frigate of almost any. At the end of the bay lies <strong>Wickhaven</strong>, the city whose lamps have never gone out, with everything that a city has, except the Merchant Embassy. A boat can be pulled up in sixteen other lands along the shore. If your ship is gone, light a signal fire on the beach or ask at the Harbour, and a pilot takes you home for gold.'),
  ('<strong>How to get there.</strong> Only by ship, over <strong>the edge of the world</strong>, the roughest water there is: 68, as the Shipyard counts it. A Frigate can do it with good planks or a Deep build, a Galleon with almost any. In the west lies <strong>Brink</strong>, the last harbour, with everything that a city has, except the Merchant Embassy. A boat can be pulled up in seventeen other lands along the shore. If your ship is gone, light a signal fire on the beach or ask at the Harbour, and a pilot takes you home for gold.', '<strong>Як туди дістатися.</strong> Лише кораблем і через <strong>край світу</strong>, найгрізнішу воду, яка є: 68 за рахунком Корабельні. Фрегат упорається з добрими дошками або глибокою будовою, Галеон майже з будь-якими. На заході лежить <strong>Окрайок</strong>, остання гавань, і в ній є все, що має бути в місті, крім Купецького посольства. Човен можна витягти на берег іще в сімнадцяти землях уздовж моря. Якщо вашого корабля вже немає, запаліть на березі сигнальний вогонь або спитайте в Гавані, і лоцман за золото відвезе вас додому.', '<strong>How to get there.</strong> Only by ship, over <strong>the edge of the world</strong>, the roughest water there is: 68, as the Shipyard counts it. A Frigate can do it with good planks or a Deep build, a Galleon with almost any. In the west lies <strong>Brink</strong>, the last harbour, with everything that a city has, except the Merchant Embassy. A boat can be pulled up in seventeen other lands along the shore. If your ship is gone, light a signal fire on the beach or ask at the Harbour, and a pilot takes you home for gold.'),
  ('Passage home', 'Дорога додому', 'Passage home'),
  ('No road leads away from here. A pilot takes heroes without a ship to {0}, the nearest port at home: {1}, {2} gold. If you have less, he takes what there is.', 'Жодна дорога звідси не веде. Лоцман відвезе героя без корабля до найближчого порту вдома, це {0}: {1}, {2} золота. Якщо у вас менше, він візьме те, що є.', 'No road leads away from here. A pilot takes heroes without a ship to {0}, the nearest port at home: {1}, {2} gold. If you have less, he takes what there is.'),
  ('⛵ Take the passage home', '⛵ Вирушити додому', '⛵ Take the passage home'),
  ('Somebody is still aboard and was in the game today. A pilot comes once they have been away for a day.', 'На борту ще хтось є, і протягом останньої доби цей герой був у грі. Лоцман вирушить, коли його не буде цілу добу.', 'Somebody is still aboard and was in the game today. A pilot comes once they have been away for a day.'),
  ('The hull would not survive another water.', 'Корпус не витримає ще одного переходу.', 'The hull would not survive another water.'),
  ('Without a shipyard nobody can repair it out here, but fishermen can tow the ship to {0}.', 'Без корабельні його тут ніхто не полагодить, але рибалки можуть відбуксирувати корабель до порту {0}.', 'Without a shipyard nobody can repair it out here, but fishermen can tow the ship to {0}.'),
  ('⚓ Call for a tow', '⚓ Викликати буксир', '⚓ Call for a tow'),
  ('You can fish, or go ashore.', 'Ви можете рибалити або зійти на берег.', 'You can fish, or go ashore.'),
  ('You can fish while you wait.', 'Поки чекаєте, можна рибалити.', 'You can fish while you wait.'),
  ('It takes you to {0}.', 'Він відвезе вас до порту {0}.', 'It takes you to {0}.'),
  ('Fishermen tow {0} to {1}. As after a lost battle, about {2}% of the cargo and all rations are gone. Everybody aboard comes along.', 'Рибалки відбуксирують корабель «{0}» до порту {1}. Як після програної битви, зникне близько {2}% вантажу й усі пайки. Усі, хто на борту, прибудуть разом із ним.', 'Fishermen tow {0} to {1}. As after a lost battle, about {2}% of the cargo and all rations are gone. Everybody aboard comes along.'),
  ('The hold stays shut until the battle is over.', 'Трюм зачинений, доки не скінчиться битва.', 'The hold stays shut until the battle is over.'),
  ('What you load belongs to the guild. You cannot take it back.', 'Те, що ви завантажите, належатиме гільдії. Забрати його назад не можна.', 'What you load belongs to the guild. You cannot take it back.'),
  ('What you load belongs to {0}. You cannot take it back.', 'Те, що ви завантажите, належатиме капітанові: {0}. Забрати його назад не можна.', 'What you load belongs to {0}. You cannot take it back.'),
  ('A pilot takes you home to {0}. It takes {1} and costs {2} gold.', 'Лоцман відвезе вас додому, до порту {0}. Це триває {1} і коштує {2} золота.', 'A pilot takes you home to {0}. It takes {1} and costs {2} gold.'),
  ('A fishing boat takes you to {0}. It takes {1} and costs {2} gold.', 'Рибальський човен відвезе вас до порту {0}. Це триває {1} і коштує {2} золота.', 'A fishing boat takes you to {0}. It takes {1} and costs {2} gold.'),
  ('A pilot takes you aboard for the long way home, to {0}, for {1} gold.', 'Лоцман бере вас на борт у довгу дорогу додому, до порту {0}, за {1} золота.', 'A pilot takes you aboard for the long way home, to {0}, for {1} gold.'),
  ('Fishermen take {0} in tow and bring her to {1}. {2} of the cargo are gone.', 'Рибалки беруть корабель «{0}» на буксир і приводять до порту {1}. Зникло вантажу: {2}.', 'Fishermen take {0} in tow and bring her to {1}. {2} of the cargo are gone.'),
  ('The boat turns back, and you get your {0} gold again.', 'Човен повертає назад, і ви отримуєте свої {0} золота.', 'The boat turns back, and you get your {0} gold again.'),
  ('While you slept, a pilot brought {0} and you to {1}.', 'Поки ви спали, лоцман привів корабель «{0}» разом із вами до порту {1}.', 'While you slept, a pilot brought {0} and you to {1}.'),
  ('Your route ends at {0}: the way on to {1} costs {2} gold, and you do not have that much.', 'Ваш маршрут закінчується тут: {0}. Далі, до землі {1}, дорога коштує {2} золота, а стільки у вас немає.', 'Your route ends at {0}: the way on to {1} costs {2} gold, and you do not have that much.'),
  ('Your route ends at {0}: the way on to {1} is closed to you for now.', 'Ваш маршрут закінчується тут: {0}. Дорога далі, до землі {1}, для вас поки що закрита.', 'Your route ends at {0}: the way on to {1} is closed to you for now.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.40.5 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (3)
with t(k, uk, src) as (values
  ('e_route_cost', 'Цей маршрут коштує {0} золота (переправи {1}, прикордонні грамоти {2}), а у вас {3}', 'This route costs {0} gold (ship passages {1}, border writs {2}), and you have {3}'),
  ('e_ship_hold_shut', 'Трюм зачинений, доки не скінчиться битва', 'The hold stays shut until the battle is over'),
  ('e_ship_no_tow', '«{0}» ще може плисти без допомоги', '{0} can still sail by herself')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.40.5 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
