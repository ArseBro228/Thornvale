-- v0.5.3: horses and the Hearthmoor stables.
--
-- * mounts: four horses sold at the new Stables spot in Hearthmoor (kind 'stable').
--   Each one is very expensive, needs a hero level, and gives
--     - speed: the share of travel time it saves (city walks, paths between places
--       and the long roads between lands), and
--     - bag:   extra bag slots.
-- * A hero rides one horse (characters.mount). Buying a better one trades the old one
--   in for half of what it cost. You can only move up, never down.
-- * The horse's speed stacks with the "hunt_speed" perks: time x (1 - perk) x (1 - horse).
--   The old minimums stay (60 s for a long road, 10 s for a path); a city walk takes
--   at least 2 s on horseback (3 s on foot).
-- All numbers (prices, levels, speed, bag) are guesses awaiting Arsen's tuning.

create table public.mounts (
  id        text primary key,
  name      text not null,
  tier      int  not null unique,
  price     int  not null check (price > 0),
  min_level int  not null default 1,
  speed     numeric not null check (speed >= 0 and speed < 0.9),
  bag       int  not null default 0,
  flavor    text,
  sort      int  not null default 0
);
alter table public.mounts enable row level security;
create policy "content is public" on public.mounts for select using (true);
grant select on public.mounts to anon, authenticated;

insert into public.mounts (id, name, tier, price, min_level, speed, bag, flavor, sort) values
('hill_pony',  'Hill Pony',          1,   6000,  5, 0.10,  6, 'Short, shaggy and stubborn. Carries more than it looks like it should.', 1),
('vale_cob',   'Vale Cob',           2,  30000, 12, 0.20, 10, 'A sturdy farm horse from the last farms of the Vale. Not fast, but it never stops.', 2),
('fen_courser','Fen Courser',        3, 120000, 20, 0.30, 15, 'Long-legged and sure-footed. Bred on the fen causeways, where a wrong step is the last one.', 3),
('thornbred',  'Thornbred Charger',  4, 500000, 30, 0.40, 22, 'Black as a burnt hedge, with a thorn-scar on each flank. The briars part for it. Nobody knows why.', 4);

alter table public.characters add column mount text references public.mounts(id);

-- The stables, by the gate.
alter table public.city_spots drop constraint city_spots_kind_check;
alter table public.city_spots add constraint city_spots_kind_check
  check (kind in ('gate', 'quests', 'apothecary', 'smith', 'auction', 'trainer', 'guild', 'stable'));
insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort) values
('hm_stable', 'hearthmoor', 'Stables', 'stable', 'hobb', 'town', 3, 6,
 'Hobb Tanner''s stables, just inside the gate. Horses for those who can pay for them.', 2)
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------

-- Share of travel time the hero's horse saves (0 on foot).
create or replace function public.mount_speed(cid uuid) returns numeric
language sql stable security definer set search_path = public as $$
  select coalesce((select m.speed from public.characters c join public.mounts m on m.id = c.mount where c.id = cid), 0)
$$;

-- Bag space: same as 0009 plus the horse's saddlebags.
create or replace function public.bag_capacity(cid uuid) returns int
language sql stable security definer set search_path = public as $$
  select 20 + (select s.str from public.char_stats(cid) s) / 5
       + coalesce((select round(t.capacity * i.quality_mult)::int
                     from public.inventory i join public.item_templates t on t.id = i.item_id
                    where i.character_id = cid and i.equipped and t.slot = 'backpack' limit 1), 0)
       + coalesce((select m.bag from public.characters c join public.mounts m on m.id = c.mount where c.id = cid), 0)
$$;

-- ---------------------------------------------------------------------------
-- Faster travel: same bodies as before (0006 travel, 0025 journey, 0021 city_walk)
-- with the horse's speed applied.
-- ---------------------------------------------------------------------------

create or replace function public.travel(p_zone text) returns timestamptz
language plpgsql security definer set search_path = public as $$
declare c public.characters; z public.zones; secs int; ends timestamptz;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if c.auto_monster is not null then raise exception 'Stop auto-combat first'; end if;
  if c.action is not null then raise exception 'You are busy'; end if;
  select * into z from public.zones where id = p_zone;
  if z.id is null then raise exception 'Unknown place'; end if;
  select p.seconds into secs from public.zone_paths p
   where (p.a = c.location and p.b = z.id) or (p.b = c.location and p.a = z.id);
  if secs is null then raise exception 'No path leads there from here'; end if;
  if c.level < z.min_level then raise exception 'You need level % to go there', z.min_level; end if;
  ends := now() + make_interval(secs => greatest(10, secs * (1 - least(0.40, public.perk_bonus(c.id, 'hunt_speed')))
                                                        * (1 - public.mount_speed(c.id))));
  update public.characters set action = 'travel', action_zone = z.id, action_started_at = now(), action_ends_at = ends
   where id = c.id;
  return ends;
end $$;

create or replace function public.journey(p_region text) returns timestamptz
language plpgsql security definer set search_path = public as $$
declare c public.characters; r public.regions; cur text; secs int; ends timestamptz;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  perform public.city_settle(c.id);
  select * into c from public.characters where id = c.id;
  if c.auto_monster is not null then raise exception 'Stop auto-combat first'; end if;
  if c.action = 'walk' then raise exception 'You are still walking through the city'; end if;
  if c.action is not null then raise exception 'You are busy'; end if;
  select * into r from public.regions where id = p_region;
  if r.id is null then raise exception 'Unknown land'; end if;
  if not r.open or r.entry is null then raise exception '% is sealed. No one can get through yet', r.name; end if;
  select z.region into cur from public.zones z where z.id = c.location;
  if cur = r.id then raise exception 'You are already in %', r.name; end if;
  select rr.seconds into secs from public.region_roads rr
   where (rr.a = cur and rr.b = r.id) or (rr.b = cur and rr.a = r.id);
  if secs is null then raise exception 'No road leads to % from here. Go through a neighbouring land', r.name; end if;
  if c.level < r.min_level then raise exception 'You need level % to journey there', r.min_level; end if;
  ends := now() + make_interval(secs => greatest(60, secs * (1 - least(0.40, public.perk_bonus(c.id, 'hunt_speed')))
                                                        * (1 - public.mount_speed(c.id))));
  update public.characters set action = 'travel', action_zone = r.entry, action_started_at = now(), action_ends_at = ends
   where id = c.id;
  perform public.write_log(c.id, 'info', format('You %s for %s.',
    case when c.mount is null then 'set out' else 'ride out' end, r.name));
  return ends;
end $$;

create or replace function public.city_walk(p_spot text) returns timestamptz
language plpgsql security definer set search_path = public as $$
declare c public.characters; a public.city_spots; b public.city_spots; secs int; ends timestamptz;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  perform public.city_settle(c.id);
  select * into c from public.characters where id = c.id;
  if c.action is not null and c.action <> 'walk' then raise exception 'You are busy'; end if;
  select * into b from public.city_spots where id = p_spot;
  if b.id is null or b.city <> c.location then raise exception 'That is not in this city'; end if;
  select * into a from public.city_spots where id = c.city_spot;
  if a.id is null then
    select * into a from public.city_spots where city = c.location and kind = 'gate' order by sort limit 1;
  end if;
  if a.id = b.id and c.action is null then raise exception 'You are already there'; end if;
  -- Changing your mind mid-walk: you set off again from where you started.
  secs := case when a.id = b.id then 1
               when c.mount is null then public.walk_seconds(a, b)
               else greatest(2, round(public.walk_seconds(a, b) * (1 - public.mount_speed(c.id))))::int end;
  ends := now() + make_interval(secs => secs);
  update public.characters
     set city_spot = a.id, walk_to = b.id, action = 'walk', action_zone = null,
         action_started_at = now(), action_ends_at = ends
   where id = c.id;
  return ends;
end $$;

-- ---------------------------------------------------------------------------
-- Buying a horse
-- ---------------------------------------------------------------------------

-- What the hero pays for this horse right now: its price minus half of what the
-- horse they ride cost (trade-in). Null if they can't buy it at all.
create or replace function public.mount_cost(c public.characters, m public.mounts) returns int
language sql stable security definer set search_path = public as $$
  select greatest(0, m.price - coalesce((select o.price / 2 from public.mounts o where o.id = c.mount), 0))
$$;

create or replace function public.buy_mount(p_id text) returns int
language plpgsql security definer set search_path = public as $$
declare c public.characters; m public.mounts; old public.mounts; cost int;
begin
  c := public.city_require('stable', 'hobb');
  select * into m from public.mounts where id = p_id;
  if m.id is null then raise exception 'There is no such horse'; end if;
  select * into old from public.mounts where id = c.mount;
  if old.id = m.id then raise exception 'You already ride the %', m.name; end if;
  if old.id is not null and old.tier > m.tier then raise exception 'Your % is the better horse. Hobb will not trade it down', old.name; end if;
  if c.level < m.min_level then raise exception 'You need level % to ride the %', m.min_level, m.name; end if;
  cost := public.mount_cost(c, m);
  if c.gold < cost then raise exception 'The % costs % gold. You have %', m.name, cost, c.gold; end if;
  update public.characters set gold = gold - cost, mount = m.id where id = c.id;
  perform public.write_log(c.id, 'info', case when old.id is null
    then format('You bought the %s for %s gold. Travel is %s%% faster and you have %s more bag slots.',
                m.name, cost, round(m.speed * 100), m.bag)
    else format('You traded your %s for the %s and paid %s gold. Travel is %s%% faster and you have %s more bag slots.',
                old.name, m.name, cost, round(m.speed * 100), m.bag) end);
  if m.tier >= 3 then
    perform public.system_chat(format('%s rides out of Hearthmoor on a %s.', c.name, m.name));
  end if;
  return cost;
end $$;

-- ---------------------------------------------------------------------------
-- get_my_state(): same as 0024 plus 'mount' (the horse you ride, or null).
-- ---------------------------------------------------------------------------

create or replace function public.get_my_state() returns json
language plpgsql stable security definer set search_path = public as $$
declare c public.characters; s json;
begin
  s := public.get_my_state_core();
  if s is null then return null; end if;
  c := public.my_character();
  return (s::jsonb || jsonb_build_object('mana', public.current_mana(c.id),
                                         'mana_regen_secs', public.mana_regen_secs(),
                                         'mount', (select to_jsonb(m) from public.mounts m where m.id = c.mount)))::json;
end $$;

-- ---------------------------------------------------------------------------
-- Tell everyone
-- ---------------------------------------------------------------------------

insert into public.adventure_log (character_id, kind, body)
select id, 'info', 'Hobb Tanner has opened the Stables in Hearthmoor, just inside the gate. A horse makes every road shorter and carries a saddlebag of loot, if you can afford one.'
  from public.characters;
select public.system_chat('The Stables are open in Hearthmoor. Horses are dear, but they make every road shorter.');

-- ---------------------------------------------------------------------------
-- Permissions
-- ---------------------------------------------------------------------------

revoke execute on function public.mount_speed(uuid), public.mount_cost(public.characters, public.mounts)
  from public, anon, authenticated;
revoke execute on function public.buy_mount(text) from public, anon;
grant execute on function public.buy_mount(text) to authenticated;
grant execute on function public.get_my_state() to anon, authenticated;
