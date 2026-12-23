-- v0.37.2 "Ships of Your Own" (Arsen, 2026-12-23: "to get ships and islands, player must paid money and build ship with resourses, and it must be availible to craft many
-- different ships with differents details from any resourses", "ports where you can begin constructing a ship and set sail anywhere across the sea, moving step-by-step",
-- "pay a substantial sum to obtain a license that grants permission to use shipyards in cities").
-- Written by scripts/seagen.ts from scripts/ships/body.sql: the 634 waters are cut out of the map, the rest stands in body.sql. Re-runnable. Guns and sea battles come later.

drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. The sea: 634 waters, the areas a ship crosses one by one
-- ---------------------------------------------------------------------------------------------------------------
-- kind: 1 home waters, 2 the outer ocean, 3 the dark water, 4 the edge of the world. near: the waters next to it. shore: the lands it touches. poly: its outline, x and y in turn.
-- Every water is a place as well (zones 'sea_<id>', in no land), so a hero at sea fishes, chats and meets people the way they do on land.
create table if not exists public.sea_waters (
  id int primary key,
  x numeric not null, y numeric not null,
  kind int not null check (kind between 1 and 4),
  level int not null,                -- of its fish and its wrecks
  near int[] not null,
  shore text[] not null default '{}',
  poly numeric[] not null
);
alter table public.sea_waters enable row level security;
drop policy if exists "content is public" on public.sea_waters;
create policy "content is public" on public.sea_waters for select using (true);

-- A water lies in no land.
alter table public.zones alter column region drop not null;

create temp table tv_sea (id int primary key, name text, about text, level int, x numeric, y numeric, kind int, near int[], shore text[], poly numeric[]) on commit drop;
insert into tv_sea values
--@waters
;
insert into public.sea_waters (id, x, y, kind, level, near, shore, poly) select id, x, y, kind, level, near, shore, poly from tv_sea
on conflict (id) do update set x = excluded.x, y = excluded.y, kind = excluded.kind, level = excluded.level, near = excluded.near, shore = excluded.shore, poly = excluded.poly;
insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region, gather, gather_tier, water, site)
select 'sea_' || id, name, about, 1, 60, 200000 + id, false, null, 'water', public.level_tier(level), 'sea', 'safe' from tv_sea
on conflict (id) do update set name = excluded.name, description = excluded.description, sort = excluded.sort, region = excluded.region, gather = excluded.gather,
  gather_tier = excluded.gather_tier, water = excluded.water, site = excluded.site;

do $$ begin
  if not exists (select 1 from pg_trigger where tgrelid = 'public.sea_waters'::regclass and tgname = 'content_note_ins') then
    create trigger content_note_ins after insert on public.sea_waters referencing new table as n for each statement execute function public.content_note_ins();
    create trigger content_note_upd after update on public.sea_waters referencing old table as o new table as n for each statement execute function public.content_note_upd();
    create trigger content_note_del after delete on public.sea_waters referencing old table as o for each statement execute function public.content_note_del();
    create trigger content_note_trunc after truncate on public.sea_waters for each statement execute function public.content_note_trunc();
  end if;
end $$;

-- The nine cities with a harbour.
create table if not exists public.sea_ports (city text primary key references public.zones (id) on delete cascade, region text not null references public.regions (id));
insert into public.sea_ports (city, region)
select z.id, z.region from public.zones z
 where z.id in ('kaldhavn', 'bellquay', 'lionhaven', 'cindermouth', 'mosshithe', 'bannerhaven', 'varrow_landing', 'dustwater', 'last_wharf')
on conflict (city) do update set region = excluded.region;
alter table public.sea_ports enable row level security;
drop policy if exists "content is public" on public.sea_ports;
create policy "content is public" on public.sea_ports for select using (true);

-- ---------------------------------------------------------------------------------------------------------------
-- 2. What a ship is made of
-- ---------------------------------------------------------------------------------------------------------------
create table if not exists public.ship_hulls (
  id text primary key, size int not null, name text not null, blurb text not null,
  skill int not null,                -- the Sailing skill it takes to build one
  gold bigint not null, secs int not null,
  hp int not null, pace numeric not null,   -- minutes for a mile
  hold int not null, heroes int not null, sailors int not null,
  plank int not null, ingot int not null, leather int not null, cutgem int not null, herb int not null,
  open boolean not null default false
);
insert into public.ship_hulls (id, size, name, blurb, skill, gold, secs, hp, pace, hold, heroes, sailors, plank, ingot, leather, cutgem, herb, open) values
  ('skiff', 1, 'Skiff', 'One mast, one sail and a bench to argue on. Two heroes can sail it, if they like each other.', 0, 2000, 7200, 60, 2.6, 500, 2, 6, 30, 8, 10, 1, 5, true),
  ('cutter', 2, 'Cutter', 'Quick and narrow, with a real cabin. Smugglers love it, and so do the people who chase smugglers.', 15, 10000, 28800, 110, 2.0, 1500, 4, 16, 90, 24, 30, 1, 10, true),
  ('brig', 3, 'Brig', 'Two masts and a proper captain''s table. Merchants live on it for years and come home with opinions.', 35, 45000, 86400, 180, 2.2, 4000, 4, 40, 260, 80, 90, 2, 20, false),
  ('frigate', 4, 'Frigate', 'Three masts and nothing to spare. When it turns towards you, you start to remember your sins.', 60, 160000, 172800, 280, 1.8, 5000, 4, 80, 600, 200, 200, 3, 40, false),
  ('galleon', 5, 'Galleon', 'A town that floats. A guild builds it, and a guild sails it.', 80, 600000, 345600, 420, 2.8, 20000, 8, 150, 1400, 420, 450, 5, 80, false)
on conflict (id) do update set size = excluded.size, name = excluded.name, blurb = excluded.blurb, skill = excluded.skill, gold = excluded.gold, secs = excluded.secs, hp = excluded.hp,
  pace = excluded.pace, hold = excluded.hold, heroes = excluded.heroes, sailors = excluded.sailors, plank = excluded.plank, ingot = excluded.ingot, leather = excluded.leather,
  cutgem = excluded.cutgem, herb = excluded.herb, open = excluded.open;

create table if not exists public.ship_builds (id text primary key, sort int not null, name text not null, blurb text not null, pace numeric not null, hold numeric not null, hp numeric not null, rough int not null);
insert into public.ship_builds (id, sort, name, blurb, pace, hold, hp, rough) values
  ('even', 1, 'Even', 'A bit of everything, the way the shipwrights'' grandfathers did it.', 1, 1, 1, 0),
  ('slim', 2, 'Slim', '15% faster, but a quarter less room, and it likes rough water less.', 1.15, 0.75, 1, -2),
  ('broad', 3, 'Broad', 'A third more room, 12% slower.', 0.88, 1.35, 1, 0),
  ('deep', 4, 'Deep', 'A fifth more hull, and it takes rougher water. 6% slower.', 0.94, 1, 1.2, 4)
on conflict (id) do update set sort = excluded.sort, name = excluded.name, blurb = excluded.blurb, pace = excluded.pace, hold = excluded.hold, hp = excluded.hp, rough = excluded.rough;

-- What every material does in a ship, whatever its tier. The words of the woods, metals and leathers are those of their temper. The same numbers stand in src/lib/ships.ts;
-- tests/db/ships.test.mjs compares what both make of a ship.
--   pace, with, against, night_pace: faster (always, with the wind, against it, at night) · night: no slower at night · hp, hold: more hull, more room · rough: takes rougher water
--   storm, wear: storms, the sea itself hurt less · mend: hull that comes back in an hour · food, crew, hire, repair: less eaten, fewer sailors needed, cheaper sailors, cheaper repairs
--   sight: sees that many waters further · fish: more fish · calm: one storm a day passes by · fair: one headwind a day turns · drift: never becalmed · wreck: finds more wrecks
--   xp: Sailing grows faster · tow: less cargo lost when towed · save: once a day the last plank holds
create table if not exists public.ship_natures (id text primary key references public.resources (id), part text not null check (part in ('plank', 'ingot', 'leather', 'cutgem', 'herb')),
  word text not null, does text not null default '', fx jsonb not null default '{}'::jsonb);
insert into public.ship_natures (id, part, word, does, fx)
select v.id, split_part(v.id, '_', 1), coalesce((select t.word from public.tempers t where t.id = v.id), v.word), v.does, v.fx::jsonb from (values
  ('plank_1', 'Light', 'Sails 6% faster.', '{"pace": 0.06}'),
  ('plank_2', 'Stout', '8% more hull.', '{"hp": 0.08}'),
  ('plank_3', 'Springy', 'The sea wears it down a third less.', '{"wear": 0.33}'),
  ('plank_4', 'Patient', 'Storms hurt it a quarter less.', '{"storm": 0.25}'),
  ('plank_5', 'Stubborn', 'Takes rougher water than its planks should.', '{"rough": 3}'),
  ('plank_6', 'Warm', 'No slower at night.', '{"night": 1}'),
  ('plank_7', 'Wild', '8% faster against the wind.', '{"against": 0.08}'),
  ('plank_8', 'Pale', 'Storms hurt it 15% less, and it sails 3% faster.', '{"storm": 0.15, "pace": 0.03}'),
  ('plank_9', 'Deep', '10% more room.', '{"hold": 0.1}'),
  ('plank_10', 'Kind', 'The hull mends itself, 2% in an hour.', '{"mend": 0.02}'),
  ('plank_11', 'Cold', 'Takes rougher water, and no slower at night.', '{"rough": 2, "night": 1}'),
  ('plank_12', 'Tidal', '8% faster with the wind.', '{"with": 0.08}'),
  ('plank_13', 'Bright', '6% more hull, and it sails 3% faster.', '{"hp": 0.06, "pace": 0.03}'),
  ('plank_14', 'Royal', '6% more room, and it sails 4% faster.', '{"hold": 0.06, "pace": 0.04}'),
  ('plank_15', 'Old', 'Takes much rougher water, and storms hurt it 10% less.', '{"rough": 5, "storm": 0.1}'),
  ('plank_16', 'Bone', '15% more hull.', '{"hp": 0.15}'),
  ('plank_17', 'Lit', 'You see one water further.', '{"sight": 1}'),
  ('plank_18', 'Last', '8% more hull, 8% more room, and it sails 4% faster.', '{"hp": 0.08, "hold": 0.08, "pace": 0.04}'),
  ('ingot_1', 'Lively', 'Nothing grows on a copper keel: sails 4% faster.', '{"pace": 0.04}'),
  ('ingot_2', 'Honest', '5% more hull.', '{"hp": 0.05}'),
  ('ingot_3', 'Pure', 'The water in the casks stays fresh: the crew eats 10% less.', '{"food": 0.1}'),
  ('ingot_4', 'Heavy', 'Good ballast: takes rougher water.', '{"rough": 3}'),
  ('ingot_5', 'True', 'A true rudder: 6% faster against the wind.', '{"against": 0.06}'),
  ('ingot_6', 'Angry', 'Storms hurt it a fifth less.', '{"storm": 0.2}'),
  ('ingot_7', 'Barbed', 'The cargo is lashed down: half as much is lost when the ship is towed.', '{"tow": 0.5}'),
  ('ingot_8', 'Hungry', 'Finds half as many wrecks again.', '{"wreck": 0.5}'),
  ('ingot_9', 'Swift', 'Needs a quarter fewer sailors.', '{"crew": 0.25}'),
  ('ingot_10', 'Living', 'The hull mends itself, 1.5% in an hour.', '{"mend": 0.015}'),
  ('ingot_11', 'Cold', 'Storms hurt it a tenth less, and it takes rougher water.', '{"storm": 0.1, "rough": 2}'),
  ('ingot_12', 'Tidal', 'No slower at night, and 3% faster against the wind.', '{"night": 1, "against": 0.03}'),
  ('ingot_13', 'Bright', '6% faster with the wind.', '{"with": 0.06}'),
  ('ingot_14', 'Royal', 'A proud crew: Sailing grows 15% faster.', '{"xp": 0.15}'),
  ('ingot_15', 'Old', '8% more hull, and it takes rougher water.', '{"hp": 0.08, "rough": 2}'),
  ('ingot_16', 'Bone', 'The hull mends itself, 2% in an hour, and there is 5% more of it.', '{"mend": 0.02, "hp": 0.05}'),
  ('ingot_17', 'Lit', 'No slower at night, and it sails 5% faster.', '{"night": 1, "pace": 0.05}'),
  ('ingot_18', 'Last', '10% more hull, and the sea wears it down a third less.', '{"hp": 0.1, "wear": 0.33}'),
  ('leather_1', 'Patched', 'Repairs cost a third less.', '{"repair": 0.33}'),
  ('leather_2', 'Nimble', '6% faster against the wind.', '{"against": 0.06}'),
  ('leather_3', 'Weathered', 'Storms hurt the ship a quarter less.', '{"storm": 0.25}'),
  ('leather_4', 'Padded', 'The sea wears the ship down a fifth less.', '{"wear": 0.2}'),
  ('leather_5', 'Scaly', 'Takes rougher water.', '{"rough": 2}'),
  ('leather_6', 'Hot', 'Never freezes: no slower at night.', '{"night": 1}'),
  ('leather_7', 'Bristly', 'Holds its shape: needs 15% fewer sailors.', '{"crew": 0.15}'),
  ('leather_8', 'Sated', 'The crew eats a fifth less.', '{"food": 0.2}'),
  ('leather_9', 'Towering', '8% faster with the wind.', '{"with": 0.08}'),
  ('leather_10', 'Faithful', 'Needs a quarter fewer sailors.', '{"crew": 0.25}'),
  ('leather_11', 'Cold', 'Storms hurt the ship a fifth less, and the crew eats 5% less.', '{"storm": 0.2, "food": 0.05}'),
  ('leather_12', 'Tidal', 'No slower at night, and it sails 3% faster.', '{"night": 1, "pace": 0.03}'),
  ('leather_13', 'Bright', '10% faster with the wind.', '{"with": 0.1}'),
  ('leather_14', 'Royal', 'Takes much rougher water.', '{"rough": 4}'),
  ('leather_15', 'Old', 'Sails 6% faster.', '{"pace": 0.06}'),
  ('leather_16', 'Bone', 'Storms hurt the ship a quarter less, and it takes rougher water.', '{"storm": 0.25, "rough": 2}'),
  ('leather_17', 'Lit', '8% faster with the wind, and no slower at night.', '{"with": 0.08, "night": 1}'),
  ('leather_18', 'Last', 'Sails 8% faster.', '{"pace": 0.08}'),
  ('cutgem_1', 'Heron', 'You see one water further.', '{"sight": 1}'),
  ('cutgem_2', 'Otter', 'Fish gather around you: a third more of them.', '{"fish": 0.33}'),
  ('cutgem_3', 'Mermaid', 'Sings one storm a day to sleep.', '{"calm": 1}'),
  ('cutgem_4', 'Lion', 'Sailors come cheaper: a third off.', '{"hire": 0.33}'),
  ('cutgem_5', 'Gull', 'Turns the wind once a day, when it blows in your face.', '{"fair": 1}'),
  ('cutgem_6', 'Cat', 'No slower at night.', '{"night": 1}'),
  ('cutgem_7', 'Wolf', 'Sailing grows a fifth faster.', '{"xp": 0.2}'),
  ('cutgem_8', 'Octopus', 'Finds twice as many wrecks.', '{"wreck": 1}'),
  ('cutgem_9', 'Thunderbird', 'Storms hurt the ship a third less.', '{"storm": 0.33}'),
  ('cutgem_10', 'Phoenix', 'Once a day the last plank holds.', '{"save": 1}'),
  ('cutgem_11', 'Seal', 'Takes rougher water.', '{"rough": 3}'),
  ('cutgem_12', 'Owl', 'You see one water further, and the ship is no slower at night.', '{"sight": 1, "night": 1}'),
  ('cutgem_13', 'Sun', 'Never becalmed, and 4% faster with the wind.', '{"drift": 1, "with": 0.04}'),
  ('cutgem_14', 'Stag', 'Sailors come at half price, and Sailing grows a tenth faster.', '{"hire": 0.5, "xp": 0.1}'),
  ('cutgem_15', 'Dragon', 'Sails 6% faster.', '{"pace": 0.06}'),
  ('cutgem_16', 'Leviathan', 'Storms hurt the ship a quarter less, and it takes rougher water.', '{"storm": 0.25, "rough": 3}'),
  ('cutgem_17', 'Moth', 'You see one water further, and the ship sails 3% faster.', '{"sight": 1, "pace": 0.03}'),
  ('cutgem_18', 'Titan', 'Once a day the last plank holds, and there is 8% more hull.', '{"save": 1, "hp": 0.08}'),
  ('herb_1', 'Cream', '', '{}'), ('herb_2', 'Blood red', '', '{}'), ('herb_3', 'White', '', '{}'), ('herb_4', 'Ash grey', '', '{}'), ('herb_5', 'Ice blue', '', '{}'),
  ('herb_6', 'Storm blue', '', '{}'), ('herb_7', 'Rose', '', '{}'), ('herb_8', 'Violet', '', '{}'), ('herb_9', 'Sky blue', '', '{}'), ('herb_10', 'Deep green', '', '{}'),
  ('herb_11', 'Frost silver', '', '{}'), ('herb_12', 'Moon silver', '', '{}'), ('herb_13', 'Sun gold', '', '{}'), ('herb_14', 'King''s purple', '', '{}'), ('herb_15', 'Black', '', '{}'),
  ('herb_16', 'Bone white', '', '{}'), ('herb_17', 'Midnight blue', '', '{}'), ('herb_18', 'Last red', '', '{}')) v(id, word, does, fx)
 where exists (select 1 from public.resources r where r.id = v.id)
on conflict (id) do update set part = excluded.part, word = excluded.word, does = excluded.does, fx = excluded.fx;

insert into public.combat_tune (key, val) values
  ('ship_licence', 25000),      -- gold for the licence, once, good in every port
  ('ship_max', 3),              -- ships a hero can own
  ('ship_sailor', 40),          -- gold to hire one sailor
  ('ship_ration', 2),           -- gold for one ration
  ('ship_food', 0.5),           -- rations a sailor eats in an hour under way
  ('ship_with', 0.8),           -- time with the wind
  ('ship_against', 1.25),       -- time against it
  ('ship_night', 1.15),         -- time at night
  ('ship_hungry', 1.5),         -- time with nothing left to eat
  ('ship_calm', 1.3),           -- time into a water without wind
  ('ship_repair', 0.15),        -- a whole new hull, as a part of the shipwrights' gold and the planks
  ('ship_refit', 0.1),          -- gold for changing one part, as a part of the shipwrights' gold
  ('ship_tow', 0.25)            -- the part of the cargo that is lost when the ship is towed
on conflict (key) do nothing;

alter table public.ship_hulls enable row level security;
alter table public.ship_builds enable row level security;
alter table public.ship_natures enable row level security;

-- ---------------------------------------------------------------------------------------------------------------
-- 3. What heroes own
-- ---------------------------------------------------------------------------------------------------------------
create table if not exists public.ship_licences (character_id uuid primary key references public.characters (id) on delete cascade, bought_at timestamptz not null default now(), paid bigint not null);

-- building (materials still missing, or on the slipway until ready_at) · docked (in a port) · anchored (on a water) · sailing (between two waters) · coming (sent for, in `city` at ready_at)
create table if not exists public.ships (
  id bigint generated always as identity primary key,
  owner_id uuid not null references public.characters (id) on delete cascade,
  name text not null,
  hull text not null references public.ship_hulls (id),
  build text not null references public.ship_builds (id),
  parts jsonb not null,              -- {"plank": "plank_5", "ingot": …, "leather": …, "cutgem": …, "herb": …}
  state text not null default 'building' check (state in ('building', 'docked', 'anchored', 'sailing', 'coming')),
  city text references public.zones (id),
  water int references public.sea_waters (id),
  need jsonb not null default '{}'::jsonb,   -- materials the shipyard still waits for
  ready_at timestamptz,
  hp numeric not null default 0, hp_at timestamptz not null default now(),
  sailors int not null default 0, rations int not null default 0,
  to_water int references public.sea_waters (id), from_x numeric, from_y numeric, started_at timestamptz, arrives_at timestamptz,
  route int[] not null default '{}', dock_at text references public.zones (id), hungry boolean not null default false,
  used jsonb not null default '{}'::jsonb,   -- when the figurehead last did its trick
  open_to text not null default 'friends' check (open_to in ('none', 'friends', 'all')),
  begun_at timestamptz not null default now()
);
create index if not exists ships_owner on public.ships (owner_id);
create index if not exists ships_city on public.ships (city) where city is not null;
create index if not exists ships_water on public.ships (water) where water is not null;

create table if not exists public.ship_aboard (
  character_id uuid primary key references public.characters (id) on delete cascade,
  ship_id bigint not null references public.ships (id) on delete cascade,
  since timestamptz not null default now()
);
create index if not exists ship_aboard_ship on public.ship_aboard (ship_id);

create table if not exists public.ship_goods (
  ship_id bigint not null references public.ships (id) on delete cascade,
  resource_id text not null references public.resources (id),
  qty int not null check (qty > 0),
  primary key (ship_id, resource_id)
);

-- What a hero has learned at sea.
create table if not exists public.sea_log (
  character_id uuid primary key references public.characters (id) on delete cascade,
  xp int not null default 0, miles numeric not null default 0, storms int not null default 0, wrecks int not null default 0,
  seen int[] not null default '{}'
);
create table if not exists public.sea_wrecks (character_id uuid not null references public.characters (id) on delete cascade, water int not null, block bigint not null, primary key (character_id, water, block));

alter table public.ship_licences enable row level security;
alter table public.ships enable row level security;
alter table public.ship_aboard enable row level security;
alter table public.ship_goods enable row level security;
alter table public.sea_log enable row level security;
alter table public.sea_wrecks enable row level security;
revoke all on public.ship_hulls, public.ship_builds, public.ship_natures, public.ship_licences, public.ships, public.ship_aboard, public.ship_goods, public.sea_log, public.sea_wrecks
  from public, anon, authenticated;

alter table public.characters drop constraint if exists characters_action_check;
alter table public.characters add constraint characters_action_check
  check (action = any (array['hunt', 'fight', 'travel', 'walk', 'gather', 'pvp', 'craft', 'group', 'sail']));
select pg_temp.patch('public.busy_why(public.characters)', $a$when 'group' then$a$, $b$when 'sail' then 'You are at sea. You can do that when the ship drops anchor'
    when 'group' then$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 4. Two new places in the nine port cities
-- ---------------------------------------------------------------------------------------------------------------
do $$ declare d text := pg_get_constraintdef((select oid from pg_constraint where conrelid = 'public.city_spots'::regclass and conname = 'city_spots_kind_check'));
begin
  if d !~ '''shipyard''' then
    execute 'alter table public.city_spots drop constraint city_spots_kind_check';
    execute format('alter table public.city_spots add constraint city_spots_kind_check %s', replace(d, 'ARRAY[', 'ARRAY[''shipyard''::text, ''harbour''::text, '));
  end if;
end $$;
insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort)
select p.city || v.suffix, p.city, v.name, v.kind, v.npc, 'town', v.x, v.y, v.blurb, v.sort
  from public.sea_ports p
  cross join (values
    ('_shipyard', 'Shipyard', 'shipyard', 'bera', -11, 9,
     'Ribs of unfinished ships against the sky, and hammers from dawn. With a licence and enough planks one of them could be yours.', 52),
    ('_harbour', 'Harbour', 'harbour', 'ivo', -12, -3,
     'Masts, ropes and shouting. Hire sailors, fill the casks, and set sail.', 53)
  ) v(suffix, name, kind, npc, x, y, blurb, sort)
on conflict (id) do update set name = excluded.name, kind = excluded.kind, npc = excluded.npc, area = excluded.area, x = excluded.x, y = excluded.y, blurb = excluded.blurb, sort = excluded.sort;

-- ---------------------------------------------------------------------------------------------------------------
-- 5. Wind, storms and what the lookout sees (nobody can know them ahead: they are rolled from the server's own key)
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.sea_roll(p_stream text, p_i int default 0) returns numeric language plpgsql stable security definer set search_path to 'public' as $$
begin
  return public.rng_float(public.rng_key('srv|sea'), p_stream, p_i)::numeric;
end $$;

-- Where the wind blows to: 0 east, 1 south-east, 2 south … 7 north-east. Every day has its wind, and it turns a little round it every hour and a half.
create or replace function public.sea_wind(t timestamptz) returns integer language plpgsql stable security definer set search_path to 'public' as $$
declare b bigint := floor(extract(epoch from t) / 5400); d int;
begin
  d := floor(8 * public.sea_roll('day|' || b / 16))::int + (array[-1, 0, 0, 0, 1, 1, 0, -1])[1 + floor(8 * public.sea_roll('wind|' || b))::int];
  return (d + 8) % 8;
end $$;

-- 1 with the wind, -1 against it, 0 across.
create or replace function public.sea_course(p_wind int, dx numeric, dy numeric) returns integer language sql immutable set search_path to 'public' as $$
  select case when c > 0.5 then 1 when c < -0.5 then -1 else 0 end
    from (select (dx * cos(p_wind * pi() / 4) + dy * sin(p_wind * pi() / 4)) / greatest(0.001, sqrt(dx * dx + dy * dy)) as c) q
$$;

-- storm, calm (no wind), shoal (fish), wreck, or nothing. It changes every two hours, each water at its own time. Before a port the sea is quiet.
create or replace function public.sea_block(p_water int, t timestamptz) returns bigint language sql immutable set search_path to 'public' as $$
  select floor((extract(epoch from t) + p_water * 613) / 7200)::bigint
$$;
create or replace function public.sea_sight(p_water int, t timestamptz, p_wreck numeric default 0) returns text language plpgsql stable security definer set search_path to 'public' as $$
declare w public.sea_waters; r numeric; s numeric;
begin
  select * into w from public.sea_waters where id = p_water;
  if w.id is null or exists (select 1 from public.sea_ports p where p.region = any(w.shore)) then return null; end if;
  r := public.sea_roll('sight|' || p_water || '|' || public.sea_block(p_water, t));
  s := (array[0.05, 0.11, 0.15, 0.18])[w.kind];
  return case when r < s then 'storm' when r < s + 0.05 then 'calm' when r < s + 0.13 then 'shoal'
              when r >= 1 - 0.03 * (1 + p_wreck) then 'wreck' end;
end $$;

-- What can be seen from these waters, so many waters far: {"12": {"k": "storm", "until": …}}
create or replace function public.sea_watch(p_from int[], p_far int, p_wreck numeric, cid uuid) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare a int[] := p_from; b int[] := p_from;
begin
  for i in 1 .. least(4, p_far) loop
    b := coalesce((select array_agg(distinct n) from public.sea_waters w, unnest(w.near) n where w.id = any(b) and n <> all(a)), '{}');
    a := a || b;
  end loop;
  return coalesce((select jsonb_object_agg(q.id, jsonb_build_object('k', q.k, 'until', to_timestamp((public.sea_block(q.id, now()) + 1) * 7200 - q.id * 613)))
                     from (select x.id, public.sea_sight(x.id, now(), p_wreck) k from unnest(a) x(id)) q
                    where q.k is not null
                      and not (q.k = 'wreck' and exists (select 1 from public.sea_wrecks s where s.character_id = cid and s.water = q.id and s.block = public.sea_block(q.id, now())))), '{}'::jsonb);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 6. What a ship can do
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.sail_level(cid uuid) returns integer language sql stable security definer set search_path to 'public' as $$
  select public.prof_level_of(coalesce((select l.xp from public.sea_log l where l.character_id = cid), 0))
$$;

create or replace function public.ship_fx(p_parts jsonb) returns jsonb language sql stable security definer set search_path to 'public' as $$
  select coalesce(jsonb_object_agg(k, v), '{}'::jsonb)
    from (select e.key k, sum(e.value::numeric) v from jsonb_each_text(p_parts) p join public.ship_natures n on n.id = p.value cross join lateral jsonb_each_text(n.fx) e group by 1) q
$$;

-- Everything the chosen parts add up to. pace: minutes for a mile, across the wind, with a full crew. water: the roughest kind of water it can take.
create or replace function public.ship_spec(p_hull text, p_build text, p_parts jsonb) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare h public.ship_hulls; b public.ship_builds; fx jsonb := public.ship_fx(p_parts); wood numeric; sail numeric; rough int;
  f text;
begin
  select * into h from public.ship_hulls where id = p_hull;
  select * into b from public.ship_builds where id = p_build;
  wood := public.tier_pow((select tier from public.resources where id = p_parts ->> 'plank'));
  sail := public.tier_pow((select tier from public.resources where id = p_parts ->> 'leather'));
  rough := floor(10 * h.size + 3 * wood + b.rough + coalesce((fx ->> 'rough')::numeric, 0))::int;
  return jsonb_build_object(
    'hp', round(h.hp * (0.8 + 0.08 * wood) * b.hp * (1 + coalesce((fx ->> 'hp')::numeric, 0)))::int,
    'pace', round(h.pace / (b.pace * (0.95 + 0.015 * sail) * (1 + coalesce((fx ->> 'pace')::numeric, 0))), 3),
    'hold', round(h.hold * b.hold * (1 + coalesce((fx ->> 'hold')::numeric, 0)) / 50)::int * 50,
    'rough', rough, 'water', case when rough >= 68 then 4 when rough >= 52 then 3 when rough >= 36 then 2 else 1 end,
    'heroes', h.heroes, 'sailors', ceil(h.sailors * (1 - public.soft_up(coalesce((fx ->> 'crew')::numeric, 0), 0.6)))::int, 'fx', fx);
end $$;

create or replace function public.ship_hp(s public.ships, sp jsonb, t timestamptz) returns numeric language sql stable set search_path to 'public' as $$
  select least((sp ->> 'hp')::numeric, s.hp + greatest(0, extract(epoch from t - s.hp_at)) / 3600 * (sp ->> 'hp')::numeric * coalesce((sp -> 'fx' ->> 'mend')::numeric, 0))
$$;

-- How long a stretch takes, in seconds. p_wind: 1 with, 0 across, -1 against.
create or replace function public.ship_secs(s public.ships, sp jsonb, p_miles numeric, p_wind int, p_night boolean, p_level int) returns numeric language sql stable security definer set search_path to 'public' as $$
  select greatest(60, 60 * p_miles * (sp ->> 'pace')::numeric
    * case p_wind when 1 then public.ct('ship_with') / (1 + coalesce((sp -> 'fx' ->> 'with')::numeric, 0))
                  when -1 then public.ct('ship_against') / (1 + coalesce((sp -> 'fx' ->> 'against')::numeric, 0)) else 1 end
    * case when p_night and not sp -> 'fx' ? 'night' then public.ct('ship_night') else 1 end
    / (0.5 + 0.5 * least(1, s.sailors::numeric / greatest(1, (sp ->> 'sailors')::int)))
    * (1 - 0.002 * p_level))
$$;

-- The hero is done with whatever they were doing alone (fishing at anchor), so that the ship can leave.
create or replace function public.gather_stop_for(cid uuid) returns void language plpgsql security definer set search_path to 'public' as $$
declare run jsonb;
begin
  if not exists (select 1 from public.characters where id = cid and action = 'gather') then return; end if;
  if public.gather_finish(cid) then
    select gather_run into run from public.characters where id = cid;
    run := coalesce(run, '{}'::jsonb) || jsonb_build_object('ended', now(), 'why', 'stop');
    update public.characters set action = null, action_zone = null, action_started_at = null, action_ends_at = null, gather_left = null, gather_auto = false, gather_run = run where id = cid;
    if coalesce((run ->> 'tries')::int, 0) > 0 then
      perform public.write_log(cid, case when (run ->> 'hits')::int > 0 then 'loot' else 'info' end, public.gather_summary(run, 'stop'));
    end if;
    perform public.gather_fights_note(cid);
  end if;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 7. The voyage
-- ---------------------------------------------------------------------------------------------------------------
-- The ship sets out for the next water of its route at a moment (which may lie in the past: the voyage goes on while everybody is away).
create or replace function public.ship_leg(sid bigint, t timestamptz) returns void language plpgsql security definer set search_path to 'public' as $$
declare s public.ships; w public.sea_waters; sp jsonb; x0 numeric; y0 numeric; wind int; miles numeric; secs numeric; eat int; dry boolean := false; u jsonb;
begin
  select * into s from public.ships where id = sid;
  select * into w from public.sea_waters where id = s.route[1];
  sp := public.ship_spec(s.hull, s.build, s.parts);
  if s.water is null then select r.x, r.y into x0, y0 from public.sea_ports p join public.regions r on r.id = p.region where p.city = s.city;
  else select x, y into x0, y0 from public.sea_waters where id = s.water; end if;
  miles := sqrt(power(w.x - x0, 2) + power(w.y - y0, 2));
  wind := public.sea_course(public.sea_wind(t), w.x - x0, w.y - y0);
  u := s.used;
  if wind = -1 and sp -> 'fx' ? 'fair' and coalesce((u ->> 'fair')::timestamptz, '-infinity') < t - interval '1 day' then
    wind := 1; u := u || jsonb_build_object('fair', t);
  end if;
  secs := public.ship_secs(s, sp, miles, wind, public.clime_on() and public.world_night(t), public.sail_level(s.owner_id));
  if not sp -> 'fx' ? 'drift' and public.sea_sight(w.id, t) = 'calm' then secs := secs * public.ct('ship_calm'); end if;
  eat := ceil(s.sailors * secs / 3600 * public.ct('ship_food') * (1 - public.soft_up(coalesce((sp -> 'fx' ->> 'food')::numeric, 0), 0.6)))::int;
  if eat > s.rations then dry := true; secs := secs * public.ct('ship_hungry'); eat := s.rations; end if;
  update public.ships set state = 'sailing', to_water = w.id, from_x = x0, from_y = y0, started_at = t, arrives_at = t + make_interval(secs => secs), route = s.route[2:],
         rations = s.rations - eat, hungry = dry, used = u where id = sid;
  update public.characters c set action = 'sail', action_zone = 'sea_' || w.id, action_started_at = t, action_ends_at = t + make_interval(secs => secs)
    from public.ship_aboard a where a.ship_id = sid and c.id = a.character_id;
end $$;

-- Everybody aboard steps ashore in a port.
create or replace function public.ship_in_port(sid bigint, p_city text, t timestamptz) returns void language plpgsql security definer set search_path to 'public' as $$
declare cid uuid; nm text := (select name from public.zones where id = p_city); ship text;
begin
  update public.ships set state = 'docked', city = p_city, water = null, to_water = null, from_x = null, from_y = null, started_at = null, arrives_at = null, route = '{}', dock_at = null, hungry = false
   where id = sid returning name into ship;
  for cid in select a.character_id from public.ship_aboard a where a.ship_id = sid order by 1 loop
    update public.characters set location = p_city, action = null, action_zone = null, action_started_at = null, action_ends_at = null,
           discovered = case when p_city = any(discovered) then discovered else discovered || p_city end where id = cid;
    -- A hero who comes into a city stands at its gate; from a ship it is the harbour.
    update public.characters set city_spot = (select id from public.city_spots where city = p_city and kind = 'harbour' limit 1) where id = cid;
    perform public.write_log(cid, 'info', format('%s drops anchor in the harbour of %s.', ship, nm));
  end loop;
  delete from public.ship_aboard where ship_id = sid;
end $$;

-- A hero who comes ashore any other way (a defeat, a hand from above) is not on the ship any more.
create or replace function public.ship_left() returns trigger language plpgsql security definer set search_path to 'public' as $$
begin
  delete from public.ship_aboard where character_id = new.id;
  return null;
end $$;
drop trigger if exists ship_left on public.characters;
create trigger ship_left after update of location on public.characters for each row
  when (old.location is distinct from new.location and new.location not like 'sea\_%') execute function public.ship_left();

-- The ship reaches the water it was heading for.
create or replace function public.ship_arrive(sid bigint) returns void language plpgsql security definer set search_path to 'public' as $$
declare s public.ships; w public.sea_waters; sp jsonb; t timestamptz; mx numeric; now_hp numeric; hurt numeric; sight text; u jsonb; miles numeric; cid uuid; gain int; before int; after int;
  first boolean; wn text; ends boolean; need int; port text; x numeric;
begin
  select * into s from public.ships where id = sid;
  select * into w from public.sea_waters where id = s.to_water;
  sp := public.ship_spec(s.hull, s.build, s.parts); mx := (sp ->> 'hp')::numeric; t := s.arrives_at; u := s.used;
  miles := sqrt(power(w.x - s.from_x, 2) + power(w.y - s.from_y, 2));
  now_hp := public.ship_hp(s, sp, t);
  hurt := mx * 0.004 * w.kind * (1 - public.soft_up(coalesce((sp -> 'fx' ->> 'wear')::numeric, 0), 0.7));
  sight := public.sea_sight(w.id, t);
  if sight = 'storm' and sp -> 'fx' ? 'calm' and coalesce((u ->> 'calm')::timestamptz, '-infinity') < t - interval '1 day' then
    u := u || jsonb_build_object('calm', t); sight := 'sung';
  end if;
  if sight = 'storm' then
    -- A ship that is only just good enough for the water suffers more in it.
    need := (array[13, 36, 52, 68])[w.kind];
    hurt := hurt + mx * (0.05 + 0.03 * w.kind) * (0.7 + 0.6 * public.rnd()) * greatest(0.5, least(1.2, 1.2 - 0.03 * ((sp ->> 'rough')::int - need)))
                      * (1 - public.soft_up(coalesce((sp -> 'fx' ->> 'storm')::numeric, 0), 0.7));
  end if;
  now_hp := now_hp - hurt;
  if now_hp <= 0 and sp -> 'fx' ? 'save' and coalesce((u ->> 'save')::timestamptz, '-infinity') < t - interval '1 day' then
    u := u || jsonb_build_object('save', t); now_hp := mx * 0.1;
  end if;
  select name into wn from public.zones where id = 'sea_' || w.id;
  ends := cardinality(s.route) = 0 or now_hp < mx * 0.25;
  update public.ships set water = w.id, city = null, state = 'anchored', to_water = null, from_x = null, from_y = null, started_at = null, arrives_at = null, hp = greatest(0, now_hp), hp_at = t, used = u,
         route = case when ends then '{}' else s.route end where id = sid;
  for cid in select a.character_id from public.ship_aboard a where a.ship_id = sid order by 1 loop
    x := 1 + coalesce((sp -> 'fx' ->> 'xp')::numeric, 0);
    gain := round(10 * miles * (0.75 + 0.25 * w.kind) * x * case when sight = 'storm' then 1.5 else 1 end)::int;
    select l.xp, w.id <> all(l.seen) into before, first from public.sea_log l where l.character_id = cid;
    first := coalesce(first, true); before := coalesce(before, 0);
    if first then gain := gain + 10 * w.kind; end if;
    insert into public.sea_log (character_id, xp, miles, storms, seen) values (cid, gain, miles, (sight is not distinct from 'storm')::int, array[w.id])
    on conflict (character_id) do update set xp = least(public.prof_xp_for(100), sea_log.xp + gain), miles = sea_log.miles + excluded.miles, storms = sea_log.storms + excluded.storms,
      seen = case when first then sea_log.seen || w.id else sea_log.seen end
    returning xp into after;
    if public.prof_level_of(after) > public.prof_level_of(before) then perform public.write_log(cid, 'info', format('Sailing rises to %s.', public.prof_level_of(after))); end if;
    if sight = 'storm' then perform public.write_log(cid, 'loss', format('A storm over %s. %s loses %s hull.', wn, s.name, round(hurt)));
    elsif sight = 'sung' then perform public.write_log(cid, 'info', format('A storm waits over %s, and the mermaid of %s sings it to sleep.', wn, s.name)); end if;
    update public.characters set location = 'sea_' || w.id, city_spot = null, action = null, action_zone = null, action_started_at = null, action_ends_at = null where id = cid;
  end loop;

  if now_hp <= 0 then
    -- Towed to the nearest port. A ship is never lost, but the water takes its share of the cargo.
    select p.city into port from public.sea_ports p join public.regions r on r.id = p.region order by power(r.x - w.x, 2) + power(r.y - w.y, 2) limit 1;
    x := public.ct('ship_tow') * (1 - least(0.9, coalesce((sp -> 'fx' ->> 'tow')::numeric, 0)));
    update public.ship_goods set qty = greatest(1, qty - ceil(qty * x)::int) where ship_id = sid;
    update public.ships set hp = mx * 0.1, rations = 0 where id = sid;
    for cid in select a.character_id from public.ship_aboard a where a.ship_id = sid order by 1 loop
      perform public.write_log(cid, 'loss', format('%s takes on water faster than you can bail. Fishermen tow it to %s, and part of the cargo stays with the sea.', s.name, (select name from public.zones where id = port)));
    end loop;
    perform public.ship_in_port(sid, port, t);
  elsif not ends then
    perform public.ship_leg(sid, t);
  else
    if s.dock_at is not null and cardinality(s.route) = 0 then
      perform public.ship_in_port(sid, s.dock_at, t);
    else
      update public.ships set dock_at = null, hungry = false where id = sid;
      for cid in select a.character_id from public.ship_aboard a where a.ship_id = sid order by 1 loop
        perform public.write_log(cid, 'info', case when cardinality(s.route) > 0 then format('The hull groans. %s stops at %s before it gets worse.', s.name, wn) else format('%s drops anchor at %s.', s.name, wn) end);
      end loop;
    end if;
  end if;
end $$;

-- Brings a ship up to now, and locks it. The ship is always locked before the heroes on it.
create or replace function public.ship_settle(sid bigint) returns public.ships language plpgsql security definer set search_path to 'public' as $$
declare s public.ships;
begin
  select * into s from public.ships where id = sid for update;
  if s.id is null then return s; end if;
  if s.state in ('building', 'coming') and s.ready_at <= now() then
    update public.ships set state = 'docked', ready_at = null, hp = case when s.state = 'building' then (public.ship_spec(s.hull, s.build, s.parts) ->> 'hp')::numeric else s.hp end,
           hp_at = case when s.state = 'building' then s.ready_at else s.hp_at end where id = sid;
    perform public.write_log(s.owner_id, 'info', case when s.state = 'building'
      then format('%s slides down the slipway in %s. She floats, and she is yours.', s.name, (select name from public.zones where id = s.city))
      else format('%s has come to %s.', s.name, (select name from public.zones where id = s.city)) end);
  end if;
  if s.state = 'sailing' and s.arrives_at <= now() then
    perform 1 from public.characters c join public.ship_aboard a on a.character_id = c.id where a.ship_id = sid order by c.id for update of c;
    for i in 1 .. 60 loop
      perform public.ship_arrive(sid);
      exit when not exists (select 1 from public.ships where id = sid and state = 'sailing' and arrives_at <= now());
    end loop;
  end if;
  select * into s from public.ships where id = sid;
  return s;
end $$;

-- Called by sync(): the ship this hero is on, and the ones that are being built or sent for.
create or replace function public.ship_settle_hero(cid uuid) returns void language plpgsql security definer set search_path to 'public' as $$
declare sid bigint;
begin
  for sid in select s.id from public.ships s where (s.owner_id = cid or s.id = (select a.ship_id from public.ship_aboard a where a.character_id = cid))
               and ((s.state in ('building', 'coming') and s.ready_at <= now()) or (s.state = 'sailing' and s.arrives_at <= now())) order by 1 loop
    perform public.ship_settle(sid);
  end loop;
  -- Nobody sails without a ship.
  update public.characters c set action = null, action_zone = null, action_started_at = null, action_ends_at = null
   where c.id = cid and c.action = 'sail' and not exists (select 1 from public.ship_aboard a join public.ships s on s.id = a.ship_id and s.state = 'sailing' where a.character_id = cid);
end $$;
select pg_temp.patch('public.sync()', $a$return public.sync_v0149();$a$, $b$if cid is not null then perform public.ship_settle_hero(cid); end if;   /* v0372 ships */
      return public.sync_v0149();$b$);

-- Fish: a shoal doubles the lucky catches, an otter at the bow brings more.
create or replace function public.sea_fish(cid uuid, p_zone text) returns numeric language plpgsql stable security definer set search_path to 'public' as $$
declare s public.ships;
begin
  if p_zone not like 'sea\_%' then return 0; end if;
  select x.* into s from public.ship_aboard a join public.ships x on x.id = a.ship_id where a.character_id = cid;
  return coalesce((public.ship_fx(s.parts) ->> 'fish')::numeric, 0) + case when public.sea_sight(substr(p_zone, 5)::int, public.play_now()) = 'shoal' then 1 else 0 end;
end $$;
select pg_temp.patch('public.gather_finish_v0206(uuid)', $a$  x_fin := public.tool_work_n(cid, pr, 'finesse');$a$, $b$  if z.region is null then x_extra := x_extra + public.sea_fish(cid, z.id); end if;   /* v0372 ships */
  x_fin := public.tool_work_n(cid, pr, 'finesse');$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 8. Checks that many calls share (closed to players)
-- ---------------------------------------------------------------------------------------------------------------
-- The hero, brought up to now with their ship, free, and locked.
create or replace function public.sea_hero() returns public.characters language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.my_character();
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  perform 1 from public.ships where id = (select a.ship_id from public.ship_aboard a where a.character_id = c.id) for update;   -- the ship before the hero, always
  perform public.ship_settle_hero(c.id);
  perform public.city_settle(c.id);
  select * into c from public.characters where id = c.id for update;
  if c.auto_monster is not null then raise exception 'Stop auto-combat first' using detail = public.err_ev('e_stop_auto_combat_first', '[]'::jsonb); end if;
  if c.action is not null and c.action <> 'sail' then raise exception '%', public.busy_why(c); end if;
  if exists (select 1 from public.battles b where b.character_id = c.id and b.status = 'active') then
    raise exception 'Finish your fight first' using detail = public.err_ev('e_finish_fight_first', '[]'::jsonb);
  end if;
  return c;
end $$;

-- The hero, standing at the shipyard or in the harbour of a port.
create or replace function public.port_hero(p_kind text) returns public.characters language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.sea_hero(); w text;
begin
  if c.action is not null then raise exception '%', public.busy_why(c); end if;
  if not exists (select 1 from public.city_spots where id = c.city_spot and city = c.location and kind = p_kind) then
    select name into w from public.city_spots where city = c.location and kind = p_kind limit 1;
    if w is null then raise exception 'There is no harbour here' using detail = public.err_ev('e_ship_no_port', '[]'::jsonb); end if;
    raise exception 'Walk to % first', w using detail = public.err_ev('e_walk_first', jsonb_build_array(w));
  end if;
  return c;
end $$;

create or replace function public.ship_of(cid uuid, p_ship bigint) returns public.ships language plpgsql security definer set search_path to 'public' as $$
declare s public.ships;
begin
  if not exists (select 1 from public.ships where id = p_ship and owner_id = cid) then raise exception 'That is not your ship' using detail = public.err_ev('e_ship_not_yours', '[]'::jsonb); end if;
  s := public.ship_settle(p_ship);
  return s;
end $$;

-- A ship of this hero that lies in this port.
create or replace function public.ship_docked(c public.characters, p_ship bigint) returns public.ships language plpgsql security definer set search_path to 'public' as $$
declare s public.ships := public.ship_of(c.id, p_ship);
begin
  if s.state <> 'docked' or s.city is distinct from c.location then
    raise exception '% does not lie in this harbour', s.name using detail = public.err_ev('e_ship_not_here', jsonb_build_array(s.name));
  end if;
  return s;
end $$;

create or replace function public.ship_name_ok(p_name text) returns text language plpgsql security definer set search_path to 'public' as $$
declare n text := regexp_replace(trim(coalesce(p_name, '')), '\s+', ' ', 'g');
begin
  if n !~ '^[[:alpha:]][[:alpha:]0-9'' -]{2,23}$' then
    raise exception 'A ship''s name has 3 to 24 letters' using detail = public.err_ev('e_ship_name', '[]'::jsonb);
  end if;
  return public.chat_clean(n);
end $$;

-- Who may help to build it, load it, and come aboard.
create or replace function public.ship_friend(s public.ships, cid uuid) returns boolean language sql stable security definer set search_path to 'public' as $$
  select s.owner_id = cid
      or (not public.blocked_between(s.owner_id, cid)
          and (s.open_to = 'all'
               or (s.open_to = 'friends' and (exists (select 1 from public.friends f where f.owner = s.owner_id and f.friend = cid)
                    or coalesce(public.party_of(cid) = public.party_of(s.owner_id), false)
                    or coalesce(public.guild_of(cid) = public.guild_of(s.owner_id), false)))))
$$;

-- Where a hero stands on the land by the water: the first place of the land, where boats can be pulled up.
create or replace function public.sea_landing(p_zone text) returns text language sql stable security definer set search_path to 'public' as $$
  select r.id from public.regions r where r.entry = p_zone
$$;
-- A ship this hero can reach from where they stand: in the harbour of their city, off the landing place they stand on, or the one they are on.
create or replace function public.ship_in_reach(s public.ships, c public.characters) returns boolean language sql stable security definer set search_path to 'public' as $$
  select exists (select 1 from public.ship_aboard a where a.character_id = c.id and a.ship_id = s.id)
      or (s.state = 'docked' and s.city = c.location and exists (select 1 from public.city_spots p where p.id = c.city_spot and p.city = c.location and p.kind = 'harbour'))
      or (s.state = 'anchored' and exists (select 1 from public.sea_waters w where w.id = s.water and public.sea_landing(c.location) = any(w.shore)))
$$;

create or replace function public.ship_pay(c public.characters, p_gold bigint) returns void language plpgsql security definer set search_path to 'public' as $$
begin
  if c.gold < p_gold then raise exception 'You need % gold for this. You have %', p_gold, c.gold using detail = public.err_ev('e_home_gold', jsonb_build_array(p_gold, c.gold)); end if;
  update public.characters set gold = gold - p_gold where id = c.id;
end $$;

-- What of these materials the hero can put on the table: from the Resource Bag, and in a city with a house of theirs from its chest. Takes as much as is there, up to what is asked.
create or replace function public.ship_take(c public.characters, p_res text, p_qty int) returns integer language plpgsql security definer set search_path to 'public' as $$
declare bag int; box int := 0; hid bigint;
begin
  bag := least(p_qty, coalesce((select qty from public.character_resources where character_id = c.id and resource_id = p_res), 0));
  if bag > 0 then perform public.res_take(c.id, p_res, bag); end if;
  if bag < p_qty then
    select id into hid from public.homes where owner_id = c.id and city = c.location;
    box := least(p_qty - bag, coalesce((select qty from public.home_goods where home_id = hid and resource_id = p_res), 0));
    if box > 0 then
      delete from public.home_goods where home_id = hid and resource_id = p_res and qty = box;
      if not found then update public.home_goods set qty = qty - box where home_id = hid and resource_id = p_res; end if;
    end if;
  end if;
  return bag + box;
end $$;
create or replace function public.ship_have(cid uuid, p_city text, p_res text) returns integer language sql stable security definer set search_path to 'public' as $$
  select coalesce((select qty from public.character_resources where character_id = cid and resource_id = p_res), 0)
       + coalesce((select g.qty from public.homes h join public.home_goods g on g.home_id = h.id where h.owner_id = cid and h.city = p_city and g.resource_id = p_res), 0)
$$;
create or replace function public.ship_need(c public.characters, p_mats jsonb) returns void language plpgsql security definer set search_path to 'public' as $$
declare k text; n int; have int;
begin
  for k, n in select key, value::int from jsonb_each_text(p_mats) loop
    have := public.ship_have(c.id, c.location, k);
    if have < n then
      raise exception 'You need % × % (you have %)', n, (select name from public.resources where id = k), have
        using detail = public.err_ev('e_need_have', jsonb_build_array(n, (select name from public.resources where id = k), have));
    end if;
  end loop;
  for k, n in select key, value::int from jsonb_each_text(p_mats) loop perform public.ship_take(c, k, n); end loop;
end $$;
create or replace function public.ship_room(s public.ships) returns integer language sql stable security definer set search_path to 'public' as $$
  select greatest(0, (public.ship_spec(s.hull, s.build, s.parts) ->> 'hold')::int - s.rations - coalesce((select sum(qty) from public.ship_goods where ship_id = s.id), 0))::int
$$;

-- ---------------------------------------------------------------------------------------------------------------
-- 9. The shipyard
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.ship_licence_buy() returns void language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.port_hero('shipyard'); p bigint := public.ct('ship_licence')::bigint;
begin
  if exists (select 1 from public.ship_licences where character_id = c.id) then raise exception 'You already have the licence' using detail = public.err_ev('e_ship_licensed', '[]'::jsonb); end if;
  perform public.ship_pay(c, p);
  insert into public.ship_licences (character_id, paid) values (c.id, p);
  perform public.write_log(c.id, 'info', format('You pay %s gold for the shipwright''s licence. From now on every shipyard works for you.', p));
end $$;

-- Lays the keel: the gold is paid now, the materials can come bit by bit.
create or replace function public.ship_begin(p_name text, p_hull text, p_build text, p_parts jsonb) returns bigint language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.port_hero('shipyard'); h public.ship_hulls; parts jsonb := '{}'::jsonb; need jsonb := '{}'::jsonb; k text; r text; sid bigint; n text;
begin
  if not exists (select 1 from public.ship_licences where character_id = c.id) then
    raise exception 'The shipyards work only for people with a licence' using detail = public.err_ev('e_ship_no_licence', '[]'::jsonb);
  end if;
  select * into h from public.ship_hulls where id = p_hull and open;
  if h.id is null or not exists (select 1 from public.ship_builds where id = p_build) then raise exception 'The shipwrights do not build that' using detail = public.err_ev('e_ship_unknown', '[]'::jsonb); end if;
  if public.sail_level(c.id) < h.skill then
    raise exception 'It takes Sailing % to build a %', h.skill, h.name using detail = public.err_ev('e_ship_skill', jsonb_build_array(h.skill, h.name));
  end if;
  if (select count(*) from public.ships where owner_id = c.id) >= public.ct('ship_max') then
    raise exception 'You can own % ships. Break one up first', public.ct('ship_max') using detail = public.err_ev('e_ship_max', jsonb_build_array(public.ct('ship_max')));
  end if;
  foreach k in array array['plank', 'ingot', 'leather', 'cutgem', 'herb'] loop
    r := p_parts ->> k;
    if not exists (select 1 from public.ship_natures where id = r and part = k) then raise exception 'The shipwrights do not build that' using detail = public.err_ev('e_ship_unknown', '[]'::jsonb); end if;
    parts := parts || jsonb_build_object(k, r);
    need := need || jsonb_build_object(r, case k when 'plank' then h.plank when 'ingot' then h.ingot when 'leather' then h.leather when 'cutgem' then h.cutgem else h.herb end);
  end loop;
  n := public.ship_name_ok(p_name);
  perform public.ship_pay(c, h.gold);
  insert into public.ships (owner_id, name, hull, build, parts, state, city, need) values (c.id, n, h.id, p_build, parts, 'building', c.location, need) returning id into sid;
  perform public.write_log(c.id, 'info', format('The shipwrights of %s lay the keel of %s for %s gold. Now they need the materials.', (select name from public.zones where id = c.location), n, h.gold));
  return sid;
end $$;

-- Brings materials to a ship on the slipway: {"plank_5": 40}. Anybody the captain trusts can bring some. When the last piece is there, the work begins.
create or replace function public.ship_give(p_ship bigint, p_goods jsonb) returns json language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.port_hero('shipyard'); s public.ships; k text; q int; got int; moved int := 0; left_n jsonb; h public.ship_hulls;
begin
  s := public.ship_settle(p_ship);
  if s.id is null or not public.ship_friend(s, c.id) then raise exception 'That is not your ship' using detail = public.err_ev('e_ship_not_yours', '[]'::jsonb); end if;
  if s.state <> 'building' or s.ready_at is not null or s.city <> c.location then
    raise exception 'Nothing is missing for %', s.name using detail = public.err_ev('e_ship_complete', jsonb_build_array(s.name));
  end if;
  left_n := s.need;
  for k, q in select n.key, least(n.value::int, case when jsonb_typeof(p_goods -> n.key) = 'number' then greatest(0, (p_goods ->> n.key)::numeric) else 0 end)::int from jsonb_each_text(s.need) n loop
    continue when q <= 0;
    got := public.ship_take(c, k, q);
    moved := moved + got;
    left_n := case when (left_n ->> k)::int <= got then left_n - k else left_n || jsonb_build_object(k, (left_n ->> k)::int - got) end;
  end loop;
  if moved = 0 then raise exception 'You have none of the materials it needs' using detail = public.err_ev('e_ship_nothing', '[]'::jsonb); end if;
  select * into h from public.ship_hulls where id = s.hull;
  update public.ships set need = left_n, ready_at = case when left_n = '{}'::jsonb then now() + make_interval(secs => h.secs) end where id = s.id;
  if c.id <> s.owner_id then perform public.write_log(s.owner_id, 'info', format('%s brings %s units of materials for %s.', c.name, moved, s.name)); end if;
  if left_n = '{}'::jsonb then
    perform public.write_log(s.owner_id, 'info', format('Every piece of %s is there. The shipwrights roll up their sleeves.', s.name));
  end if;
  return json_build_object('given', moved, 'done', left_n = '{}'::jsonb);
end $$;

-- What the shipwrights ask for changing one part. A part keeps its old material until then; half of it comes back.
create or replace function public.ship_part_n(h public.ship_hulls, p_part text) returns integer language sql immutable set search_path to 'public' as $$
  select case p_part when 'plank' then h.plank when 'ingot' then h.ingot when 'leather' then h.leather when 'cutgem' then h.cutgem when 'herb' then h.herb end
$$;
create or replace function public.ship_refit(p_ship bigint, p_part text, p_res text) returns void language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.port_hero('shipyard'); s public.ships := public.ship_docked(c, p_ship); h public.ship_hulls; n int; old text; sp0 jsonb; sp1 jsonb; was numeric; back int;
begin
  if not exists (select 1 from public.ship_natures where id = p_res and part = p_part) then raise exception 'The shipwrights do not build that' using detail = public.err_ev('e_ship_unknown', '[]'::jsonb); end if;
  old := s.parts ->> p_part;
  if old = p_res then raise exception 'It is made of that already' using detail = public.err_ev('e_ship_same', '[]'::jsonb); end if;
  select * into h from public.ship_hulls where id = s.hull;
  n := public.ship_part_n(h, p_part);
  perform public.ship_pay(c, ceil(h.gold * public.ct('ship_refit'))::bigint);
  perform public.ship_need(c, jsonb_build_object(p_res, n));
  sp0 := public.ship_spec(s.hull, s.build, s.parts); was := public.ship_hp(s, sp0, now());
  sp1 := public.ship_spec(s.hull, s.build, s.parts || jsonb_build_object(p_part, p_res));
  -- The hull keeps its wounds: the same part of it is whole.
  update public.ships set parts = parts || jsonb_build_object(p_part, p_res), hp = round(was / greatest(1, (sp0 ->> 'hp')::numeric) * (sp1 ->> 'hp')::numeric), hp_at = now(),
         sailors = least(sailors, (sp1 ->> 'sailors')::int) where id = s.id;
  back := n / 2;
  if back > 0 then perform set_config('tv.restore', 'on', true); perform public.res_add(c.id, old, back); perform set_config('tv.restore', '', true); end if;
  perform public.write_log(c.id, 'info', format('%s gets new parts: %s.', s.name, (select name from public.resources where id = p_res)));
end $$;

create or replace function public.ship_repair_cost(s public.ships) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare h public.ship_hulls; sp jsonb := public.ship_spec(s.hull, s.build, s.parts); miss numeric; k numeric;
begin
  select * into h from public.ship_hulls where id = s.hull;
  miss := 1 - public.ship_hp(s, sp, now()) / greatest(1, (sp ->> 'hp')::numeric);
  if miss < 0.005 then return null; end if;
  k := public.ct('ship_repair') * miss * (1 - public.soft_up(coalesce((sp -> 'fx' ->> 'repair')::numeric, 0), 0.7));
  return jsonb_build_object('gold', ceil(h.gold * k)::bigint, 'mats', jsonb_build_object(s.parts ->> 'plank', ceil(h.plank * k)::int));
end $$;
create or replace function public.ship_repair(p_ship bigint) returns void language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.port_hero('shipyard'); s public.ships := public.ship_docked(c, p_ship); q jsonb := public.ship_repair_cost(s);
begin
  if q is null then raise exception 'The hull is whole' using detail = public.err_ev('e_ship_whole', '[]'::jsonb); end if;
  perform public.ship_pay(c, (q ->> 'gold')::bigint);
  perform public.ship_need(c, q -> 'mats');
  update public.ships set hp = (public.ship_spec(hull, build, parts) ->> 'hp')::numeric, hp_at = now() where id = s.id;
  perform public.write_log(c.id, 'info', format('The shipwrights caulk and plank %s until she is as good as new.', s.name));
end $$;

create or replace function public.ship_rename(p_ship bigint, p_name text) returns void language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.my_character(); s public.ships := public.ship_of(c.id, p_ship);
begin
  update public.ships set name = public.ship_name_ok(p_name) where id = s.id;
end $$;
create or replace function public.ship_open(p_ship bigint, p_open text) returns void language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.my_character(); s public.ships := public.ship_of(c.id, p_ship);
begin
  if p_open is null or p_open not in ('none', 'friends', 'all') then raise exception 'The shipwrights do not build that' using detail = public.err_ev('e_ship_unknown', '[]'::jsonb); end if;
  update public.ships set open_to = p_open where id = s.id;
end $$;

-- Breaks a ship up. Half of its materials come back, the gold does not. A ship whose keel was only laid gives back what was brought, and half the gold.
create or replace function public.ship_break(p_ship bigint) returns void language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.port_hero('shipyard'); s public.ships := public.ship_of(c.id, p_ship); h public.ship_hulls; k text; r text; n int; early boolean;
begin
  early := s.state = 'building' and s.ready_at is null;
  if s.city is distinct from c.location or not (early or s.state = 'docked') then
    raise exception '% does not lie in this harbour', s.name using detail = public.err_ev('e_ship_not_here', jsonb_build_array(s.name));
  end if;
  if exists (select 1 from public.ship_goods where ship_id = s.id) then raise exception 'Empty the hold first' using detail = public.err_ev('e_ship_not_empty', '[]'::jsonb); end if;
  select * into h from public.ship_hulls where id = s.hull;
  perform set_config('tv.restore', 'on', true);
  for k, r in select key, value from jsonb_each_text(s.parts) loop
    n := public.ship_part_n(h, k);
    n := case when early then n - coalesce((s.need ->> r)::int, 0) else n / 2 end;
    if n > 0 then perform public.res_add(c.id, r, n); end if;
  end loop;
  perform set_config('tv.restore', '', true);
  if early then update public.characters set gold = least(2000000000, gold::bigint + h.gold / 2)::int where id = c.id; end if;
  delete from public.ships where id = s.id;
  perform public.write_log(c.id, 'info', format('%s is broken up. You keep a splinter of her, for luck.', s.name));
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 10. The harbour: sailors, rations, cargo, and a ship that lies elsewhere
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.ship_hire(p_ship bigint, p_n int) returns void language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.port_hero('harbour'); s public.ships := public.ship_docked(c, p_ship); sp jsonb := public.ship_spec(s.hull, s.build, s.parts); n int;
begin
  n := least(greatest(0, coalesce(p_n, 0)), (sp ->> 'sailors')::int - s.sailors);
  if n <= 0 then raise exception 'The crew is complete' using detail = public.err_ev('e_ship_crewed', '[]'::jsonb); end if;
  perform public.ship_pay(c, ceil(n * public.ship_sailor_price(sp))::bigint);
  update public.ships set sailors = sailors + n where id = s.id;
end $$;
create or replace function public.ship_sailor_price(sp jsonb) returns numeric language sql stable security definer set search_path to 'public' as $$
  select round(public.ct('ship_sailor') * (1 - public.soft_up(coalesce((sp -> 'fx' ->> 'hire')::numeric, 0), 0.6)))
$$;
create or replace function public.ship_stock(p_ship bigint, p_n int) returns void language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.port_hero('harbour'); s public.ships := public.ship_docked(c, p_ship); n int := least(greatest(0, coalesce(p_n, 0)), public.ship_room(s));
begin
  if n <= 0 then raise exception 'The hold is full' using detail = public.err_ev('e_ship_full', '[]'::jsonb); end if;
  perform public.ship_pay(c, ceil(n * public.ct('ship_ration'))::bigint);
  update public.ships set rations = rations + n where id = s.id;
end $$;

-- Materials into the hold and out of it: {"ore_5": 200}, as far as there is room. In the harbour, aboard, or on the beach where the ship lies.
create or replace function public.ship_load(p_ship bigint, p_goods jsonb) returns json language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.sea_hero(); s public.ships := public.ship_settle(p_ship); free int; k text; q int; moved int := 0; asked boolean := false;
begin
  if s.id is null or not public.ship_friend(s, c.id) then raise exception 'That is not your ship' using detail = public.err_ev('e_ship_not_yours', '[]'::jsonb); end if;
  if not public.ship_in_reach(s, c) then raise exception '% is out of reach', s.name using detail = public.err_ev('e_ship_reach', jsonb_build_array(s.name)); end if;
  free := public.ship_room(s);
  for k, q in select r.id, least((e.value #>> '{}')::numeric, cr.qty)::int
                from jsonb_each(case when jsonb_typeof(p_goods) = 'object' then p_goods else '{}'::jsonb end) e
                join public.resources r on r.id = e.key and r.kind <> 'cargo'
                join public.character_resources cr on cr.character_id = c.id and cr.resource_id = r.id
               where jsonb_typeof(e.value) = 'number' and (e.value #>> '{}')::numeric >= 1 order by r.sort, r.id loop
    asked := true; q := least(q, free);
    continue when q <= 0;
    perform public.res_take(c.id, k, q);
    insert into public.ship_goods (ship_id, resource_id, qty) values (s.id, k, q) on conflict (ship_id, resource_id) do update set qty = ship_goods.qty + excluded.qty;
    free := free - q; moved := moved + q;
  end loop;
  if asked and moved = 0 then raise exception 'The hold is full' using detail = public.err_ev('e_ship_full', '[]'::jsonb); end if;
  return json_build_object('moved', moved);
end $$;
create or replace function public.ship_unload(p_ship bigint, p_goods jsonb) returns json language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.sea_hero(); s public.ships := public.ship_of(c.id, p_ship); free int; k text; q int; moved int := 0; asked boolean := false;
begin
  if not public.ship_in_reach(s, c) then raise exception '% is out of reach', s.name using detail = public.err_ev('e_ship_reach', jsonb_build_array(s.name)); end if;
  free := public.res_cap(c.id) - public.res_used(c.id);
  perform set_config('tv.restore', 'on', true);   -- what is taken back is not a find
  for k, q in select g.resource_id, least((e.value #>> '{}')::numeric, g.qty)::int
                from jsonb_each(case when jsonb_typeof(p_goods) = 'object' then p_goods else '{}'::jsonb end) e
                join public.ship_goods g on g.ship_id = s.id and g.resource_id = e.key join public.resources r on r.id = g.resource_id
               where jsonb_typeof(e.value) = 'number' and (e.value #>> '{}')::numeric >= 1 order by r.sort, r.id loop
    asked := true; q := least(q, free);
    continue when q <= 0;
    delete from public.ship_goods where ship_id = s.id and resource_id = k and qty = q;
    if not found then update public.ship_goods set qty = qty - q where ship_id = s.id and resource_id = k; end if;
    perform public.res_add(c.id, k, q);
    free := free - q; moved := moved + q;
  end loop;
  perform set_config('tv.restore', '', true);
  if asked and moved = 0 then raise exception 'Your Resource Bag is full' using detail = public.err_ev('e_resource_bag_full', '[]'::jsonb); end if;
  return json_build_object('moved', moved);
end $$;

-- Sends for a ship that lies somewhere else with nobody on it: a pilot brings it here, for gold and time.
create or replace function public.ship_fetch_cost(s public.ships, p_city text) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare px numeric; py numeric; r public.regions; sp jsonb := public.ship_spec(s.hull, s.build, s.parts); miles numeric; h public.ship_hulls;
begin
  select * into h from public.ship_hulls where id = s.hull;
  if s.water is not null then select w.x, w.y into px, py from public.sea_waters w where w.id = s.water;
  else select g.x, g.y into px, py from public.sea_ports p join public.regions g on g.id = p.region where p.city = s.city; end if;
  select g.* into r from public.sea_ports p join public.regions g on g.id = p.region where p.city = p_city;
  miles := sqrt(power(r.x - px, 2) + power(r.y - py, 2));
  return jsonb_build_object('gold', ceil(100 * h.size + 10 * h.size * miles)::int, 'secs', greatest(600, ceil(miles * (sp ->> 'pace')::numeric * 90))::int);
end $$;
create or replace function public.ship_fetch(p_ship bigint) returns void language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.port_hero('harbour'); s public.ships := public.ship_of(c.id, p_ship); q jsonb;
begin
  if s.state not in ('docked', 'anchored') or s.city = c.location then raise exception '% cannot be sent for now', s.name using detail = public.err_ev('e_ship_no_fetch', jsonb_build_array(s.name)); end if;
  if s.state = 'anchored' and exists (select 1 from public.ship_aboard where ship_id = s.id) then
    raise exception 'Somebody is still aboard %', s.name using detail = public.err_ev('e_ship_aboard', jsonb_build_array(s.name));
  end if;
  q := public.ship_fetch_cost(s, c.location);
  perform public.ship_pay(c, (q ->> 'gold')::bigint);
  delete from public.ship_aboard where ship_id = s.id;
  update public.ships set state = 'coming', city = c.location, water = null, ready_at = now() + make_interval(secs => (q ->> 'secs')::int) where id = s.id;
  perform public.write_log(c.id, 'info', format('A pilot sets out to bring %s to %s.', s.name, (select name from public.zones where id = c.location)));
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 11. Aboard, at sea, ashore
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.ship_board(p_ship bigint) returns void language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.sea_hero(); s public.ships := public.ship_settle(p_ship); sp jsonb;
begin
  if s.id is null or not public.ship_friend(s, c.id) then raise exception 'The captain does not take you aboard' using detail = public.err_ev('e_ship_no_board', '[]'::jsonb); end if;
  if exists (select 1 from public.ship_aboard where character_id = c.id and ship_id = s.id) then return; end if;
  if c.action is not null then raise exception '%', public.busy_why(c); end if;
  if c.location like 'sea\_%' or s.state not in ('docked', 'anchored') or not public.ship_in_reach(s, c) then raise exception '% is out of reach', s.name using detail = public.err_ev('e_ship_reach', jsonb_build_array(s.name)); end if;
  if c.group_auto is not null then raise exception 'You are busy' using detail = public.err_ev('e_are_busy', '[]'::jsonb); end if;
  if public.trade_loaded(c.id) then raise exception 'Your pack animals do not go on ships. Leave the load first' using detail = public.err_ev('e_ship_cargo', '[]'::jsonb); end if;
  sp := public.ship_spec(s.hull, s.build, s.parts);
  -- One berth is always kept for the captain.
  if (select count(*) from public.ship_aboard where ship_id = s.id and character_id <> s.owner_id) >= (sp ->> 'heroes')::int - (c.id <> s.owner_id)::int then
    raise exception 'There is no berth left on %', s.name using detail = public.err_ev('e_ship_berths', jsonb_build_array(s.name));
  end if;
  insert into public.ship_aboard (character_id, ship_id) values (c.id, s.id) on conflict (character_id) do update set ship_id = excluded.ship_id, since = now();
  if s.state = 'anchored' then
    update public.characters set location = 'sea_' || s.water, city_spot = null, route = '{}', walk_route = '{}', road_from = null where id = c.id;
  end if;
  if c.id <> s.owner_id then perform public.write_log(s.owner_id, 'info', format('%s comes aboard %s.', c.name, s.name)); end if;
end $$;

-- A border that this hero has to pay for when they step on this land from the sea.
create or replace function public.sea_border(cid uuid, p_region text) returns integer language sql stable security definer set search_path to 'public' as $$
  select case when public.border_due(cid, null, p_region) is null then 0 else public.border_fee((select level from public.characters where id = cid)) end
$$;
create or replace function public.sea_writ(c public.characters, p_region text) returns void language plpgsql security definer set search_path to 'public' as $$
declare due text := public.border_due(c.id, null, p_region); fee int; nm text;
begin
  if due is null then return; end if;
  fee := public.border_fee(c.level);
  select name into nm from public.sides where id = due;
  if c.gold < fee then raise exception 'Entering % needs a border writ: % gold', nm, fee using detail = public.err_ev('e_border_writ', jsonb_build_array(nm, fee)); end if;
  update public.characters set gold = gold - fee where id = c.id;
  insert into public.border_writs (character_id, side, until) values (c.id, due, now() + interval '24 hours') on conflict (character_id, side) do update set until = excluded.until;
  perform public.write_log(c.id, 'info', format('You buy a border writ for %s: %s gold, good for 24 hours.', nm, fee));
end $$;

-- Off the ship: in a harbour by simply leaving it, at anchor onto one of the lands the water touches.
create or replace function public.ship_ashore(p_region text default null) returns void language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.sea_hero(); s public.ships; w public.sea_waters; r public.regions; z public.zones;
begin
  s := public.ship_settle((select ship_id from public.ship_aboard where character_id = c.id));
  if s.id is null then raise exception 'You are not on a ship' using detail = public.err_ev('e_ship_not_aboard', '[]'::jsonb); end if;
  if s.state = 'docked' then delete from public.ship_aboard where character_id = c.id; return; end if;
  if s.state <> 'anchored' then raise exception '%', public.busy_why(c); end if;
  select * into w from public.sea_waters where id = s.water;
  select * into r from public.regions where id = p_region and open and id = any(w.shore);
  if r.id is null or r.entry is null then raise exception 'There is no landing from here' using detail = public.err_ev('e_sea_no_landing', '[]'::jsonb); end if;
  select * into z from public.zones where id = r.entry;
  perform public.wanted_check_city(c.id, z.id);
  perform public.sea_writ(c, r.id);
  delete from public.ship_aboard where character_id = c.id;
  update public.characters set location = z.id, city_spot = null, discovered = case when z.id = any(discovered) then discovered else discovered || z.id end where id = c.id;
  perform public.write_log(c.id, 'info', case when z.id = any(c.discovered) then format('The boat puts you ashore at %s.', z.name) else format('The boat puts you ashore. You discover %s!', z.name) end);
end $$;

-- Sets sail: water after water, each next to the one before, and into a port at the end if the captain wants.
create or replace function public.ship_sail(p_ship bigint, p_route int[], p_dock text default null) returns timestamptz language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.sea_hero(); s public.ships := public.ship_of(c.id, p_ship); sp jsonb; w public.sea_waters; prev int; i int; h record; port text; who text;
begin
  if s.state = 'sailing' then raise exception 'The ship is under way' using detail = public.err_ev('e_ship_under_way', '[]'::jsonb); end if;
  if s.state not in ('docked', 'anchored') then raise exception '% is not ready to sail', s.name using detail = public.err_ev('e_ship_not_ready', jsonb_build_array(s.name)); end if;
  if s.state = 'docked' then
    if not public.ship_in_reach(s, c) then perform public.port_hero('harbour'); raise exception '% is out of reach', s.name using detail = public.err_ev('e_ship_reach', jsonb_build_array(s.name)); end if;
    if public.trade_loaded(c.id) then raise exception 'Your pack animals do not go on ships. Leave the load first' using detail = public.err_ev('e_ship_cargo', '[]'::jsonb); end if;
  elsif not exists (select 1 from public.ship_aboard where character_id = c.id and ship_id = s.id) then
    raise exception 'Go aboard first' using detail = public.err_ev('e_ship_go_aboard', '[]'::jsonb);
  end if;
  if cardinality(coalesce(p_route, '{}')) = 0 or cardinality(p_route) > 80 then raise exception 'Choose where to sail' using detail = public.err_ev('e_ship_no_route', '[]'::jsonb); end if;
  sp := public.ship_spec(s.hull, s.build, s.parts);
  if public.ship_hp(s, sp, now()) < (sp ->> 'hp')::numeric * 0.1 then raise exception 'The hull would not survive it. Repair it first' using detail = public.err_ev('e_ship_wreck', '[]'::jsonb); end if;
  prev := s.water;
  for i in 1 .. cardinality(p_route) loop
    select * into w from public.sea_waters where id = p_route[i];
    if w.id is null or (prev is not null and w.id <> all((select near from public.sea_waters where id = prev)::int[]))
       or (prev is null and not exists (select 1 from public.sea_ports p where p.city = s.city and p.region = any(w.shore))) then
      raise exception 'No way leads there from here' using detail = public.err_ev('e_sea_no_way', '[]'::jsonb);
    end if;
    if w.kind > (sp ->> 'water')::int then
      raise exception '% is too rough for %', (select name from public.zones where id = 'sea_' || w.id), s.name
        using detail = public.err_ev('e_sea_rough', jsonb_build_array((select name from public.zones where id = 'sea_' || w.id), s.name));
    end if;
    prev := w.id;
  end loop;
  if p_dock is not null then
    select p.city into port from public.sea_ports p where p.city = p_dock and p.region = any(w.shore);
    if port is null then raise exception 'There is no harbour here' using detail = public.err_ev('e_ship_no_port', '[]'::jsonb); end if;
    who := public.ship_wanted(s.id, c.id);
    if who is not null then raise exception 'The harbour guards turn the ship away: % is Wanted', who using detail = public.err_ev('e_ship_wanted', jsonb_build_array(who)); end if;
    perform public.sea_writ(c, (select region from public.sea_ports where city = port));
  end if;
  if s.state = 'docked' then
    insert into public.ship_aboard (character_id, ship_id) values (c.id, s.id) on conflict (character_id) do update set ship_id = excluded.ship_id, since = now();
    -- Who signed on but walked off again stays behind.
    delete from public.ship_aboard a where a.ship_id = s.id and a.character_id <> c.id
      and not exists (select 1 from public.characters o join public.city_spots p on p.id = o.city_spot and p.kind = 'harbour' and p.city = s.city
                       where o.id = a.character_id and o.location = s.city and o.action is null and o.auto_monster is null and o.group_auto is null and not public.trade_loaded(o.id));
  end if;
  for h in select a.character_id from public.ship_aboard a where a.ship_id = s.id order by 1 loop
    perform public.gather_stop_for(h.character_id);
    if h.character_id <> c.id then perform public.poke(h.character_id, 'ship'); end if;
  end loop;
  update public.characters o set route = '{}', walk_route = '{}', road_from = null, travel_left = null from public.ship_aboard a where a.ship_id = s.id and o.id = a.character_id;
  update public.ships set route = p_route, dock_at = port where id = s.id;
  perform public.ship_leg(s.id, now());
  perform public.write_log(c.id, 'info', format('%s sets sail for %s.', s.name, (select name from public.zones where id = coalesce(port, 'sea_' || p_route[cardinality(p_route)]))));
  return (select arrives_at from public.ships where id = s.id);
end $$;
-- The first hero aboard whom the guards look for.
create or replace function public.ship_wanted(sid bigint, cid uuid) returns text language sql stable security definer set search_path to 'public' as $$
  select c.name from public.characters c where (c.id = cid or c.id in (select a.character_id from public.ship_aboard a where a.ship_id = sid)) and public.wanted(c.id) order by (c.id = cid) desc limit 1
$$;

-- The captain shortens the voyage: the ship drops anchor at the next water.
create or replace function public.ship_halt(p_ship bigint) returns void language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.my_character(); s public.ships := public.ship_of(c.id, p_ship);
begin
  update public.ships set route = '{}', dock_at = null where id = s.id and state = 'sailing';
end $$;

-- From the anchorage before a port into its harbour. The captain's writ is good for everybody aboard.
create or replace function public.ship_dock(p_ship bigint, p_city text) returns void language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.sea_hero(); s public.ships := public.ship_of(c.id, p_ship); who text; h record;
begin
  if s.state <> 'anchored' or not exists (select 1 from public.ship_aboard where character_id = c.id and ship_id = s.id)
     or not exists (select 1 from public.sea_ports p join public.sea_waters w on w.id = s.water where p.city = p_city and p.region = any(w.shore)) then
    raise exception 'There is no harbour here' using detail = public.err_ev('e_ship_no_port', '[]'::jsonb);
  end if;
  who := public.ship_wanted(s.id, c.id);
  if who is not null then raise exception 'The harbour guards turn the ship away: % is Wanted', who using detail = public.err_ev('e_ship_wanted', jsonb_build_array(who)); end if;
  perform public.sea_writ(c, (select region from public.sea_ports where city = p_city));
  for h in select a.character_id from public.ship_aboard a where a.ship_id = s.id order by 1 loop
    perform public.gather_stop_for(h.character_id);
    if h.character_id <> c.id then perform public.poke(h.character_id, 'ship'); end if;
  end loop;
  perform public.ship_in_port(s.id, p_city, now());
end $$;

-- A wreck in this water: every hero can search it once. Raw materials of its level, and a few coins.
create or replace function public.ship_salvage() returns json language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.sea_hero(); s public.ships; w public.sea_waters; b bigint; r record; got int; coins int; res jsonb := '{}'::jsonb;
begin
  s := public.ship_settle((select ship_id from public.ship_aboard where character_id = c.id));
  if s.id is null or s.state <> 'anchored' then raise exception 'You are not at anchor' using detail = public.err_ev('e_ship_not_anchored', '[]'::jsonb); end if;
  select * into w from public.sea_waters where id = s.water;
  b := public.sea_block(w.id, now());
  if public.sea_sight(w.id, now(), coalesce((public.ship_fx(s.parts) ->> 'wreck')::numeric, 0)) is distinct from 'wreck' then raise exception 'There is no wreck here' using detail = public.err_ev('e_sea_no_wreck', '[]'::jsonb); end if;
  insert into public.sea_wrecks (character_id, water, block) values (c.id, w.id, b) on conflict do nothing;
  if not found then raise exception 'You have searched this wreck' using detail = public.err_ev('e_sea_wreck_done', '[]'::jsonb); end if;
  delete from public.sea_wrecks where character_id = c.id and block < b - 24;
  perform set_config('tv.restore', 'on', true);
  for r in select q.id, 5 + floor(public.rnd() * 8)::int n from (select id from public.resources where tier = public.level_tier(w.level) and kind in ('ore', 'wood', 'hide', 'ingot', 'plank', 'leather', 'gem') order by public.rnd() limit 2) q loop
    got := public.res_add(c.id, r.id, r.n);
    if got > 0 then res := res || jsonb_build_object(r.id, got); end if;
  end loop;
  perform set_config('tv.restore', '', true);
  coins := round(w.level * (1 + public.rnd()))::int;
  update public.characters set gold = least(2000000000, gold::bigint + coins)::int where id = c.id;
  insert into public.sea_log (character_id, xp, wrecks) values (c.id, 30, 1) on conflict (character_id) do update set xp = least(public.prof_xp_for(100), sea_log.xp + 30), wrecks = sea_log.wrecks + 1;
  perform public.write_log(c.id, 'loot', format('You search the wreck at %s and bring up what the crabs left: %s gold and some materials.', (select name from public.zones where id = 'sea_' || w.id), coins));
  return json_build_object('gold', coins, 'res', res);
end $$;

-- A hero on an island or at sea without a ship is not lost: a signal fire, and a fishing boat takes them to the nearest port. It takes three quarters of an hour, and what they can pay.
create or replace function public.sea_stranded(c public.characters) returns text language plpgsql stable security definer set search_path to 'public' as $$
declare px numeric; py numeric;
begin
  if exists (select 1 from public.ship_aboard a join public.ships s on s.id = a.ship_id where a.character_id = c.id and s.owner_id = c.id) then return null; end if;
  if c.location like 'sea\_%' then select w.x, w.y into px, py from public.sea_waters w where w.id = substr(c.location, 5)::int;
  else select r.x, r.y into px, py from public.zones z join public.regions r on r.id = z.region where z.id = c.location and z.dungeon is null and public.isle_land(r.id); end if;
  if px is null then return null; end if;
  return (select p.city from public.sea_ports p join public.regions r on r.id = p.region order by power(r.x - px, 2) + power(r.y - py, 2) limit 1);
end $$;
create or replace function public.sea_rescue() returns timestamptz language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.sea_hero(); port text := public.sea_stranded(c); fee int; ends timestamptz := now() + interval '45 minutes';
begin
  if port is null then raise exception 'Nobody has to rescue you here' using detail = public.err_ev('e_sea_no_rescue', '[]'::jsonb); end if;
  if c.action is not null then raise exception '%', public.busy_why(c); end if;
  if public.wanted(c.id) then raise exception 'Fishermen do not take Wanted heroes' using detail = public.err_ev('e_sea_rescue_wanted', '[]'::jsonb); end if;
  fee := least(c.gold, 20 * c.level);
  delete from public.ship_aboard where character_id = c.id;
  update public.characters set gold = gold - fee, action = 'travel', action_zone = port, action_started_at = now(), action_ends_at = ends, route = '{}', walk_route = '{}', road_from = null where id = c.id;
  perform public.write_log(c.id, 'info', format('A fishing boat answers your signal fire and takes you to %s for %s gold.', (select name from public.zones where id = port), fee));
  return ends;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 12. What the game shows
-- ---------------------------------------------------------------------------------------------------------------
-- The shipyard's book: hulls, builds, and what every material does. The same for everybody.
create or replace function public.ship_catalog() returns json language sql stable security definer set search_path to 'public' as $$
  select json_build_object(
    'hulls', (select json_agg(row_to_json(h) order by h.size) from public.ship_hulls h),
    'builds', (select json_agg(row_to_json(b) order by b.sort) from public.ship_builds b),
    'natures', (select json_agg(json_build_object('id', n.id, 'part', n.part, 'word', n.word, 'does', n.does, 'fx', n.fx, 'name', r.name, 'tier', r.tier, 'pow', public.tier_pow(r.tier)) order by n.part, r.tier)
                  from public.ship_natures n join public.resources r on r.id = n.id),
    'ports', (select json_agg(json_build_object('city', p.city, 'region', p.region) order by p.city) from public.sea_ports p),
    'tune', (select json_object_agg(key, val) from public.combat_tune where key like 'ship\_%'))
$$;

create or replace function public.ship_json(s public.ships, c public.characters) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare sp jsonb := public.ship_spec(s.hull, s.build, s.parts); mine boolean := s.owner_id = c.id; st text := s.state; reach boolean := public.ship_in_reach(s, c);
begin
  if st in ('building', 'coming') and s.ready_at <= now() then st := 'docked'; end if;
  return jsonb_build_object('id', s.id, 'name', s.name, 'mine', mine, 'owner', (select name from public.characters where id = s.owner_id), 'hull', s.hull, 'build', s.build, 'parts', s.parts,
    'state', st, 'city', s.city, 'water', s.water, 'to_water', s.to_water, 'from', case when s.from_x is not null then jsonb_build_array(s.from_x, s.from_y) end,
    'started_at', s.started_at, 'arrives_at', s.arrives_at, 'ready_at', case when s.ready_at > now() then s.ready_at end, 'route', s.route, 'dock_at', s.dock_at, 'hungry', s.hungry,
    'hp', case when s.state = 'building' and st = 'docked' then (sp ->> 'hp')::numeric else floor(public.ship_hp(s, sp, now())) end, 'spec', sp, 'sailors', s.sailors, 'rations', s.rations, 'room', public.ship_room(s),
    'open_to', s.open_to, 'reach', reach,
    'aboard', coalesce((select jsonb_agg(jsonb_build_object('id', o.id, 'name', o.name, 'level', o.level, 'class', o.class) order by a.since) from public.ship_aboard a join public.characters o on o.id = a.character_id where a.ship_id = s.id), '[]'::jsonb))
    || case when s.state = 'building' and s.ready_at is null then jsonb_build_object('need', s.need, 'have', coalesce((select jsonb_object_agg(k, public.ship_have(c.id, c.location, k)) from jsonb_object_keys(s.need) k), '{}'::jsonb)) else '{}'::jsonb end
    || case when mine or reach then jsonb_build_object('goods', coalesce((select jsonb_object_agg(g.resource_id, g.qty) from public.ship_goods g where g.ship_id = s.id), '{}'::jsonb)) else '{}'::jsonb end
    || case when mine and st = 'docked' then jsonb_build_object('repair', public.ship_repair_cost(s), 'sailor_price', public.ship_sailor_price(sp)) else '{}'::jsonb end
    || case when mine and st in ('docked', 'anchored') and s.city is distinct from c.location and exists (select 1 from public.sea_ports p where p.city = c.location)
            then jsonb_build_object('fetch', public.ship_fetch_cost(s, c.location)) else '{}'::jsonb end;
end $$;

create or replace function public.ship_state() returns json language plpgsql stable security definer set search_path to 'public' as $$
declare c public.characters := public.my_character(); on_ship public.ships; l public.sea_log; eyes int[]; fx jsonb := '{}'::jsonb; b bigint := floor(extract(epoch from now()) / 5400); w int;
begin
  if c.id is null then return null; end if;
  select s.* into on_ship from public.ship_aboard a join public.ships s on s.id = a.ship_id where a.character_id = c.id;
  select * into l from public.sea_log where character_id = c.id;
  if on_ship.id is not null then fx := public.ship_fx(on_ship.parts); end if;
  -- From where the lookout looks: the ship, or the quay of a port, or the beach.
  if on_ship.id is not null and on_ship.state in ('anchored', 'sailing') then eyes := array[coalesce(on_ship.to_water, on_ship.water)] || coalesce(on_ship.water, on_ship.to_water);
  else eyes := (select array_agg(x.id) from public.sea_waters x join public.zones z on z.id = c.location and z.region = any(x.shore)); end if;
  w := public.sea_wind(now());
  return json_build_object(
    'licence', exists (select 1 from public.ship_licences where character_id = c.id),
    'port', (select p.city from public.sea_ports p where p.city = c.location),
    'at', case when c.action is null then (select s.kind from public.city_spots s where s.id = c.city_spot and s.city = c.location and s.kind in ('shipyard', 'harbour')) end,
    'landing', public.sea_landing(c.location),
    'sail', json_build_object('xp', coalesce(l.xp, 0), 'level', public.prof_level_of(coalesce(l.xp, 0)), 'miles', floor(coalesce(l.miles, 0)), 'storms', coalesce(l.storms, 0), 'wrecks', coalesce(l.wrecks, 0), 'seen', coalesce(l.seen, '{}')),
    'ships', coalesce((select json_agg(public.ship_json(s, c) order by s.id) from public.ships s where s.owner_id = c.id), '[]'::json),
    'aboard', on_ship.id,
    'on', case when on_ship.id is not null and on_ship.owner_id <> c.id then public.ship_json(on_ship, c) end,
    'here', coalesce((select json_agg(public.ship_json(s, c) order by s.id desc) from (
        select s.* from public.ships s where s.owner_id <> c.id and s.id is distinct from on_ship.id and public.ship_friend(s, c.id)
           and ((s.city = c.location and s.state in ('docked', 'building')) or (s.state = 'anchored' and exists (select 1 from public.sea_waters x where x.id = s.water and public.sea_landing(c.location) = any(x.shore))))
         order by s.id desc limit 20) s), '[]'::json),
    'wind', w, 'wind_until', to_timestamp((b + 1) * 5400), 'wind_next', public.sea_wind(to_timestamp((b + 1) * 5400 + 1)), 'night', public.clime_on() and public.world_night(now()),
    'eyes', coalesce(eyes, '{}'),
    'sights', case when eyes is not null then public.sea_watch(eyes, 1 + coalesce((fx ->> 'sight')::int, 0), coalesce((fx ->> 'wreck')::numeric, 0), c.id) else '{}'::jsonb end,
    'stranded', (select json_build_object('city', q.p, 'gold', least(c.gold, 20 * c.level)) from (select public.sea_stranded(c) p) q where q.p is not null),
    -- What a border writ costs in the ports, and on the lands beside the water where the ship lies.
    'writs', (select json_object_agg(q.r, public.sea_border(c.id, q.r)) from (
        select p.region r from public.sea_ports p union select unnest(x.shore) from public.sea_waters x where x.id = on_ship.water) q));
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 13. Who may call what
-- ---------------------------------------------------------------------------------------------------------------
do $$ declare f regprocedure; begin
  for f in select p.oid::regprocedure from pg_proc p where p.pronamespace = 'public'::regnamespace
             and (p.proname ~ '^(ship|sea)_' or p.proname in ('sail_level', 'port_hero', 'gather_stop_for')) loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
  end loop;
end $$;
grant execute on function public.ship_catalog(), public.ship_state(), public.ship_licence_buy(), public.ship_begin(text, text, text, jsonb), public.ship_give(bigint, jsonb),
  public.ship_refit(bigint, text, text), public.ship_repair(bigint), public.ship_rename(bigint, text), public.ship_open(bigint, text), public.ship_break(bigint), public.ship_hire(bigint, int),
  public.ship_stock(bigint, int), public.ship_load(bigint, jsonb), public.ship_unload(bigint, jsonb), public.ship_fetch(bigint), public.ship_board(bigint), public.ship_ashore(text),
  public.ship_sail(bigint, int[], text), public.ship_halt(bigint), public.ship_dock(bigint, text), public.ship_salvage(), public.sea_rescue() to authenticated;

-- Only what touches nobody but the hero may travel in a batch.
insert into public.play_rules (fn, kind) values ('ship_state', 'read'), ('ship_catalog', 'read'), ('ship_licence_buy', 'act'), ('ship_begin', 'act')
on conflict (fn) do update set kind = excluded.kind;

select pg_temp.patch('public.tr_content_rows()', $a$    union all select 'Places', name, 'House: size ' || size from public.home_sizes$a$, $b$    union all select 'Places', name, 'Ship: ' || id from public.ship_hulls   /* v0372 */
    union all select 'Places', blurb, 'Ship: ' || name from public.ship_hulls
    union all select 'Places', name, 'Ship build: ' || id from public.ship_builds
    union all select 'Places', blurb, 'Ship build: ' || name from public.ship_builds
    union all select 'Places', word, 'Ship part: ' || id from public.ship_natures
    union all select 'Places', does, 'Ship part: ' || id from public.ship_natures where does <> ''
    union all select 'Places', name, 'House: size ' || size from public.home_sizes$b$);

--@ua
notify pgrst, 'reload schema';
