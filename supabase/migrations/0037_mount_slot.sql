-- v0.5.4: horses are gear. They sit in your bag like any item and you equip one
-- in the new Mount slot (Hero tab), like a belt or a backpack (Arsen's ask).
--
-- * item_templates gets slot 'mount' and a mount_speed column (share of travel time saved).
--   The four horses from 0036 become item templates with the same ids:
--   capacity = saddlebag slots, value = half the price (what a shop pays you for one).
-- * buy_mount() now puts the horse in your inventory. If your Mount slot is empty it is
--   equipped straight away; otherwise it goes to your bag (needs a free bag slot).
--   No more trade-in: sell an old horse like any item, or list it at the auction house.
-- * Only an EQUIPPED horse counts: mount_speed() and bag_capacity() read the Mount slot.
-- * characters.mount (0036) is replaced: every hero who bought a horse gets it as an
--   equipped item, then the column is dropped.

alter table public.item_templates drop constraint item_templates_slot_check;
alter table public.item_templates add constraint item_templates_slot_check
  check (slot in ('weapon','armor','trinket','backpack','tome','belt','mount'));
alter table public.item_templates add column mount_speed numeric not null default 0;

insert into public.item_templates (id, name, slot, rarity, min_level, capacity, mount_speed, value, flavor)
select m.id, m.name, 'mount',
       case m.tier when 1 then 'uncommon' when 2 then 'rare' when 3 then 'epic' else 'legendary' end,
       m.min_level, m.bag, m.speed, m.price / 2, m.flavor
  from public.mounts m
on conflict (id) do nothing;

-- Horses already bought (v0.5.3) become equipped items.
insert into public.inventory (character_id, item_id, equipped)
select c.id, c.mount, true from public.characters c where c.mount is not null;

-- ---------------------------------------------------------------------------
-- Helpers read the Mount slot
-- ---------------------------------------------------------------------------

create or replace function public.mount_speed(cid uuid) returns numeric
language sql stable security definer set search_path = public as $$
  select coalesce((select t.mount_speed from public.inventory i join public.item_templates t on t.id = i.item_id
                    where i.character_id = cid and i.equipped and t.slot = 'mount' limit 1), 0)
$$;

create or replace function public.bag_capacity(cid uuid) returns int
language sql stable security definer set search_path = public as $$
  select 20 + (select s.str from public.char_stats(cid) s) / 5
       + coalesce((select round(t.capacity * i.quality_mult)::int
                     from public.inventory i join public.item_templates t on t.id = i.item_id
                    where i.character_id = cid and i.equipped and t.slot = 'backpack' limit 1), 0)
       + coalesce((select round(t.capacity * i.quality_mult)::int
                     from public.inventory i join public.item_templates t on t.id = i.item_id
                    where i.character_id = cid and i.equipped and t.slot = 'mount' limit 1), 0)
$$;

-- journey() and city_walk() from 0036 looked at characters.mount; same bodies, reading the slot.
create or replace function public.journey(p_region text) returns timestamptz
language plpgsql security definer set search_path = public as $$
declare c public.characters; r public.regions; cur text; secs int; ends timestamptz; ms numeric;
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
  ms := public.mount_speed(c.id);
  ends := now() + make_interval(secs => greatest(60, secs * (1 - least(0.40, public.perk_bonus(c.id, 'hunt_speed')))
                                                        * (1 - ms)));
  update public.characters set action = 'travel', action_zone = r.entry, action_started_at = now(), action_ends_at = ends
   where id = c.id;
  perform public.write_log(c.id, 'info', format('You %s for %s.',
    case when ms = 0 then 'set out' else 'ride out' end, r.name));
  return ends;
end $$;

create or replace function public.city_walk(p_spot text) returns timestamptz
language plpgsql security definer set search_path = public as $$
declare c public.characters; a public.city_spots; b public.city_spots; secs int; ends timestamptz; ms numeric;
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
  ms := public.mount_speed(c.id);
  -- Changing your mind mid-walk: you set off again from where you started.
  secs := case when a.id = b.id then 1
               when ms = 0 then public.walk_seconds(a, b)
               else greatest(2, round(public.walk_seconds(a, b) * (1 - ms)))::int end;
  ends := now() + make_interval(secs => secs);
  update public.characters
     set city_spot = a.id, walk_to = b.id, action = 'walk', action_zone = null,
         action_started_at = now(), action_ends_at = ends
   where id = c.id;
  return ends;
end $$;

-- ---------------------------------------------------------------------------
-- Buying a horse: it goes into your inventory
-- ---------------------------------------------------------------------------

drop function if exists public.mount_cost(public.characters, public.mounts);

create or replace function public.buy_mount(p_id text) returns int
language plpgsql security definer set search_path = public as $$
declare c public.characters; m public.mounts; t public.item_templates; worn boolean; inv_id bigint;
begin
  c := public.city_require('stable', 'hobb');
  select * into m from public.mounts where id = p_id;
  select * into t from public.item_templates where id = p_id and slot = 'mount';
  if m.id is null or t.id is null then raise exception 'There is no such horse'; end if;
  if c.level < m.min_level then raise exception 'You need level % to ride the %', m.min_level, m.name; end if;
  if c.gold < m.price then raise exception 'The % costs % gold. You have %', m.name, m.price, c.gold; end if;
  worn := exists (select 1 from public.inventory i join public.item_templates it on it.id = i.item_id
                   where i.character_id = c.id and i.equipped and it.slot = 'mount');
  if worn and public.bag_used(c.id) >= public.bag_capacity(c.id) then
    raise exception 'Your bag is full. Make room for the % first, or take off your horse', m.name;
  end if;
  update public.characters set gold = gold - m.price where id = c.id;
  insert into public.inventory (character_id, item_id, equipped) values (c.id, m.id, not worn) returning id into inv_id;
  perform public.write_log(c.id, 'info', case when worn
    then format('You bought the %s for %s gold. It waits in your bag: equip it in your Mount slot on the Hero tab.', m.name, m.price)
    else format('You bought the %s for %s gold and saddled it. Travel is %s%% faster and you have %s more bag slots.',
                m.name, m.price, round(m.speed * 100), m.bag) end);
  if m.tier >= 3 then
    perform public.system_chat(format('%s rides out of Hearthmoor on a %s.', c.name, m.name));
  end if;
  return inv_id;
end $$;

-- get_my_state(): 'mount' = the horse in your Mount slot, or null.
create or replace function public.get_my_state() returns json
language plpgsql stable security definer set search_path = public as $$
declare c public.characters; s json;
begin
  s := public.get_my_state_core();
  if s is null then return null; end if;
  c := public.my_character();
  return (s::jsonb || jsonb_build_object('mana', public.current_mana(c.id),
                                         'mana_regen_secs', public.mana_regen_secs(),
                                         'mount', (select jsonb_build_object('id', t.id, 'name', t.name, 'speed', t.mount_speed,
                                                     'bag', round(t.capacity * i.quality_mult)::int, 'inventory_id', i.id)
                                                     from public.inventory i join public.item_templates t on t.id = i.item_id
                                                    where i.character_id = c.id and i.equipped and t.slot = 'mount'
                                                    limit 1)))::json;
end $$;

alter table public.characters drop column mount;

revoke execute on function public.mount_speed(uuid) from public, anon, authenticated;
revoke execute on function public.buy_mount(text) from public, anon;
grant execute on function public.buy_mount(text) to authenticated;
grant execute on function public.get_my_state() to anon, authenticated;
