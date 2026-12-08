-- v0.4.1: the world map. Two scales of travel.
--
-- The valley is split into regions (lands). Inside a region you still walk between places on the
-- zone_paths you know. Between regions you make a long journey on the world map along region_roads,
-- and arrive at the region's entry place. Paths that used to cross from one region to another are
-- removed: the world map replaces them.
--
-- A journey reuses the 'travel' action (action_zone = the entry place), so arrival, discovery,
-- ambushes on arrival, turning back and offline catch-up all work exactly as for a local trip.
--
-- Two sealed lands (open = false) are shown on the map as a promise of later updates; nobody can go there.

-- ---------------------------------------------------------------------------
-- Schema
-- ---------------------------------------------------------------------------

create table public.regions (
  id          text primary key,
  name        text not null,
  description text not null,
  min_level   int  not null default 1,
  x           numeric not null,           -- position on the world map, in map steps
  y           numeric not null,
  entry       text references public.zones(id),  -- where a journey here arrives; null for sealed lands
  open        boolean not null default true,
  sort        int not null default 0
);

create table public.region_roads (
  a        text not null references public.regions(id),
  b        text not null references public.regions(id),
  seconds  int  not null,
  primary key (a, b)
);

alter table public.zones add column region text references public.regions(id);

alter table public.regions      enable row level security;
alter table public.region_roads enable row level security;
create policy "content is public" on public.regions      for select using (true);
create policy "content is public" on public.region_roads for select using (true);
grant select on public.regions, public.region_roads to anon, authenticated;

-- ---------------------------------------------------------------------------
-- Content
-- ---------------------------------------------------------------------------

insert into public.regions (id, name, description, min_level, x, y, entry, open, sort) values
('hearthmoor_vale', 'Hearthmoor Vale',
 'The green bottom of the valley, behind the walls of Hearthmoor. The thorns broke through here first, and here they are still weakest.',
 1, 0, 0, 'hearthmoor', true, 1),
('lisle_fens', 'The Lisle Fens',
 'Where the river Lisle spreads into reed and black water. Fenwick drowned here, and the bells of its chapel still ring.',
 8, 2.6, -1.0, 'weeping_fen', true, 2),
('thornspire_heights', 'Thornspire Heights',
 'The briar-choked uplands the Wardens gave up twenty-two years ago. Every thorn here points toward the Heart.',
 13, 0.6, -2.1, 'thornspire', true, 3),
('ashen_marches', 'The Ashen Marches',
 'Grey steppe, barrow mounds and a mire like glass, burned in the Burning and grown back blacker.',
 20, -2.6, -2.6, 'ashen_steppe', true, 4),
('withered_reach', 'The Withered Reach',
 'The far end of the valley, where nothing living grew for a hundred years. The Briar Throne waits at its root.',
 29, 1.4, -3.9, 'witherdeep', true, 5),
('southern_pass', 'The Southern Pass',
 'The road to Varenne, shut by thorns twelve years ago. These thorns point outward, as if keeping the valley in.',
 1, -1.6, 1.3, null, false, 6),
('beyond_throne', 'The Unmapped North',
 'No map goes past the Briar Throne. Nobody who went to look has come back to draw one.',
 40, 4.0, -4.6, null, false, 7);

update public.zones z set region = v.r from (values
  ('hearthmoor', 'hearthmoor_vale'), ('mossy_hollow', 'hearthmoor_vale'), ('whisperwood', 'hearthmoor_vale'),
  ('old_mill_road', 'hearthmoor_vale'), ('sunken_quarry', 'hearthmoor_vale'),
  ('weeping_fen', 'lisle_fens'), ('drowned_chapel', 'lisle_fens'),
  ('thornspire', 'thornspire_heights'), ('heart_of_briars', 'thornspire_heights'),
  ('ashen_steppe', 'ashen_marches'), ('hollowcrown', 'ashen_marches'), ('glasswater', 'ashen_marches'),
  ('witherdeep', 'withered_reach'), ('gallows_peak', 'withered_reach'), ('briar_throne', 'withered_reach')
) as v(id, r) where z.id = v.id;
-- Any place added later without a region belongs to the Vale until someone says otherwise.
update public.zones set region = 'hearthmoor_vale' where region is null;
alter table public.zones alter column region set default 'hearthmoor_vale';
alter table public.zones alter column region set not null;

-- Journeys take minutes, not seconds: these are long roads.
insert into public.region_roads (a, b, seconds) values
('hearthmoor_vale', 'lisle_fens', 300),
('hearthmoor_vale', 'thornspire_heights', 540),
('lisle_fens', 'thornspire_heights', 360),
('thornspire_heights', 'ashen_marches', 480),
('ashen_marches', 'withered_reach', 600),
('hearthmoor_vale', 'southern_pass', 600),
('withered_reach', 'beyond_throne', 900);

-- Local paths that crossed between regions are replaced by the world map roads.
delete from public.zone_paths p
 using public.zones za, public.zones zb
 where za.id = p.a and zb.id = p.b and za.region <> zb.region;

-- ---------------------------------------------------------------------------
-- The journey itself
-- ---------------------------------------------------------------------------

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
  ends := now() + make_interval(secs => greatest(60, secs * (1 - least(0.40, public.perk_bonus(c.id, 'hunt_speed')))));
  update public.characters set action = 'travel', action_zone = r.entry, action_started_at = now(), action_ends_at = ends
   where id = c.id;
  perform public.write_log(c.id, 'info', format('You set out for %s.', r.name));
  return ends;
end $$;

-- ---------------------------------------------------------------------------
-- Tell everyone
-- ---------------------------------------------------------------------------

insert into public.adventure_log (character_id, kind, body)
select id, 'info', 'The valley has a world map now. Each land holds its own places; long roads join the lands. Open the World map on the Adventure tab to set out.'
  from public.characters;
select public.system_chat('The world map is open. Long roads now join the lands of the valley.');

-- ---------------------------------------------------------------------------
-- Permissions
-- ---------------------------------------------------------------------------

revoke execute on function public.journey(text) from public, anon;
grant execute on function public.journey(text) to authenticated;
