-- 0102 (v0.15.3): a Jewelry Workshop of its own, and alchemy moves to the Herb Garden.
--   Jewelry Workshop (Linnea Goldwright): rings, pendants and artifacts (were at the Arcane Workshop).
--   Herb Garden (Old Mag in Hearthmoor): every alchemy recipe, brews and herb transmuting (were at the General Workshop).
-- Every city place that crafts now says which bench it is (city_spots.station), and craft() wants you at the
-- place with the recipe's bench. Guild cities get a Jewelry Workshop and a Herb Garden too.
-- Re-runnable.

-- ---------------------------------------------------------------------------
-- Stations
-- ---------------------------------------------------------------------------
alter table public.recipes drop constraint if exists recipes_station_check;
alter table public.recipes add constraint recipes_station_check
  check (station in ('general', 'melee', 'ranged', 'arcane', 'jewelry', 'alchemy'));

create or replace function public.recipe_station(r public.recipes) returns text
language sql stable set search_path = public as $$
  select case
    when r.kind = 'ammo' then 'ranged'
    when r.kind = 'gear' then 'general'
    when r.kind = 'jewelry' then 'jewelry'
    when r.kind = 'medicine' or r.prof = 'alchemy' then 'alchemy'
    when r.kind = 'material' and r.out_id like 'essence%' then 'arcane'
    when r.kind in ('weapon', 'armor') then coalesce((
      select case
        when t.slot = 'weapon' and t.wtype = 'bow' then 'ranged'
        when t.slot = 'weapon' and t.wtype in ('staff', 'wand', 'grimoire') then 'arcane'
        when t.slot = 'weapon' then 'melee'
        when t.slot = 'shield' then 'melee'
        when t.armor_type = 'light' then 'ranged'
        when t.armor_type = 'robe' then 'arcane'
        else 'melee' end
      from public.item_templates t where t.id = r.out_id), 'melee')
    else 'general' end
$$;

update public.recipes r set station = public.recipe_station(r)
 where (r.kind in ('jewelry', 'medicine') or r.prof = 'alchemy') and r.station is distinct from public.recipe_station(r);

create or replace function public.station_npc(p_station text) returns text
language sql immutable as $$
  select case p_station when 'melee' then 'brann' when 'ranged' then 'ysolde' when 'arcane' then 'orrin'
                        when 'jewelry' then 'linnea' when 'alchemy' then 'mag' else 'tilda' end
$$;

-- ---------------------------------------------------------------------------
-- Places: which bench stands where
-- ---------------------------------------------------------------------------
alter table public.city_spots add column if not exists station text;
alter table public.city_spots drop constraint if exists city_spots_station_check;
alter table public.city_spots add constraint city_spots_station_check
  check (station is null or station in ('general', 'melee', 'ranged', 'arcane', 'jewelry', 'alchemy'));

create or replace function public.city_spot_station() returns trigger
language plpgsql set search_path = public as $$
begin
  if new.station is null and new.kind = 'craft' then
    new.station := case new.npc when 'tilda' then 'general' when 'brann' then 'melee' when 'ysolde' then 'ranged'
                                when 'orrin' then 'arcane' when 'linnea' then 'jewelry' when 'herbalist' then 'alchemy' end;
  end if;
  return new;
end $$;
drop trigger if exists city_spot_station on public.city_spots;
create trigger city_spot_station before insert on public.city_spots
  for each row execute function public.city_spot_station();

update public.city_spots set station = case npc when 'tilda' then 'general' when 'brann' then 'melee'
                                                when 'ysolde' then 'ranged' when 'orrin' then 'arcane' end
 where kind = 'craft' and station is null and npc in ('tilda', 'brann', 'ysolde', 'orrin');

-- Old Mag's garden keeps her quests and gains the alchemy bench.
update public.city_spots set station = 'alchemy', name = 'Herb Garden',
       blurb = 'Old Mag''s garden behind the apothecary, and her alchemy bench: salves, draughts, potions, oils and flasks.'
 where id = 'hm_herbs';
update public.city_spots set blurb = 'Tilda Brandt''s benches: smelting, sawing, tanning, gem cutting, tools, backpacks and belts.'
 where kind = 'craft' and npc = 'tilda';

-- Jewelry Workshop next to the others, in Hearthmoor and every guild city.
insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort, station)
select w.id || '_jewelry', w.city, 'Jewelry Workshop', 'craft', 'linnea', w.area,
       w.x + case when w.id = 'hm_workshop' then 5 else 12 end, w.y - case when w.id = 'hm_workshop' then 7 else 10 end,
       'Linnea Goldwright''s bench: rings, pendants and artifacts.', w.sort + 4, 'jewelry'
  from public.city_spots w
 where w.kind = 'craft' and w.npc = 'tilda'
on conflict (id) do nothing;

-- Guild cities have no Old Mag: they get a garden with an alchemy bench of its own.
insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort, station)
select replace(w.id, 'workshop', 'herbs'), w.city, 'Herb Garden', 'craft', 'herbalist', w.area, w.x - 22, w.y + 40,
       'Herb beds and an alchemy bench: salves, draughts, potions, oils and flasks.', w.sort + 5, 'alchemy'
  from public.city_spots w
 where w.kind = 'craft' and w.npc = 'tilda' and w.id <> 'hm_workshop'
on conflict (id) do nothing;

-- New guild cities get both as well.
do $$
declare d text := pg_get_functiondef('public.city_make_town(public.settlements)'::regprocedure);
  a text := '(p || ''workshop_arcane'', z, ''Arcane Workshop'', ''craft'', ''orrin'', ''town'', 50, 5, ''Orrin Vael''''s study: staves, wands, grimoires, robes and essence.'', 12)';
begin
  if d not like '%workshop_jewelry%' then
    if position(a in d) = 0 then raise exception '0102: city_make_town changed, patch by hand'; end if;
    d := replace(d, a, a || ',
    (p || ''workshop_jewelry'', z, ''Jewelry Workshop'', ''craft'', ''linnea'', ''town'', 62, 5, ''Linnea Goldwright''''s bench: rings, pendants and artifacts.'', 13),
    (p || ''herbs'', z, ''Herb Garden'', ''craft'', ''herbalist'', ''town'', 28, 55, ''Herb beds and an alchemy bench: salves, draughts, potions, oils and flasks.'', 14)');
    d := replace(d, 'smelting, sawing, tanning, gem cutting, tools and alchemy.', 'smelting, sawing, tanning, gem cutting, tools, backpacks and belts.');
    execute d;
  end if;
end $$;

-- ---------------------------------------------------------------------------
-- Where things are made: the place whose bench matches the recipe
-- ---------------------------------------------------------------------------
create or replace function public.craft_require(p_station text)
returns public.characters language plpgsql volatile security definer set search_path = public as $$
declare c public.characters; s public.city_spots;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  perform public.city_settle(c.id);
  select * into c from public.characters where id = c.id;
  if not exists (select 1 from public.zones z where z.id = c.location and z.city) then
    raise exception 'You need to be in a city for that. Travel to Hearthmoor first';
  end if;
  if c.action = 'walk' then raise exception 'You are still walking'; end if;
  if c.action is not null then raise exception 'You are busy'; end if;
  select * into s from public.city_spots where id = c.city_spot;
  if s.id is null or s.city <> c.location or s.station is distinct from p_station then
    raise exception 'Walk to % first', coalesce(
      (select 'the ' || name from public.city_spots where station = p_station and city = c.location order by sort limit 1),
      'a city that has that workshop');
  end if;
  return c;
end $$;
revoke execute on function public.craft_require(text) from public, anon, authenticated;

do $$
declare d text := pg_get_functiondef('public.craft_untaxed(text,integer)'::regprocedure);
  a text := 'c := public.city_require(''craft'', public.station_npc(r.station));';
begin
  if d not like '%craft_require(r.station)%' then
    if position(a in d) = 0 then raise exception '0102: craft_untaxed changed, patch by hand'; end if;
    execute replace(d, a, 'c := public.craft_require(r.station);');
  end if;
end $$;

-- The Apothecary points alchemists to the right place.
do $$
declare d text := pg_get_functiondef('public.buy_consumable_core(text,integer)'::regprocedure);
begin
  if d like '%Try the Workshop%' then
    execute replace(d, 'Try the Workshop', 'Try the Herb Garden');
  end if;
end $$;

notify pgrst, 'reload schema';

do $$
begin
  if not exists (select 1 from public.migration_flags where id = 'v0153_jewelry_news') then
    insert into public.migration_flags (id) values ('v0153_jewelry_news');
    perform public.system_chat('Hearthmoor has a Jewelry Workshop now: Linnea Goldwright makes rings, pendants and artifacts. Alchemy moved to Old Mag''s Herb Garden.');
  end if;
end $$;
