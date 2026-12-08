-- v0.5.2: the sea by Hearthmoor opens to the ocean. Three stretches of open water run from the
-- Saltreach coast out to the south-eastern edge of the map. They are not lands: nobody rules them,
-- no road goes there and they cannot be besieged. The client draws them as sea, with no node.
alter table public.regions add column if not exists water boolean not null default false;
comment on column public.regions.water is 'v0.5.2: open water drawn on the world map, not a land (never open, no roads).';

insert into public.regions (id, name, description, min_level, x, y, entry, open, sort, terrain, water,
  owner_kind, owner_color, contestable)
values
  ('open_sea_1', 'The Open Sea', 'Grey water past the last skerry. The fishermen of Saltreach go no further.', 40, 4.7, 5.6, null, false, 200, 'coast', true, 'none', '#5f93b0', false),
  ('open_sea_2', 'The Open Sea', 'Open ocean. No map shows what lies beyond.', 40, 6.4, 7.3, null, false, 201, 'coast', true, 'none', '#5f93b0', false),
  ('open_sea_3', 'The Open Sea', 'The ocean, running off the edge of every map.', 40, 8.2, 9.2, null, false, 202, 'coast', true, 'none', '#5f93b0', false)
on conflict (id) do nothing;
