-- v0.27.1: Night, the hearth-light, weather and seasons. Re-runnable. Needs 0202.
--
-- Arsen (2026-12-16): at night every monster turns aggressive; far from the light of a city a hero takes damage
-- every 5 seconds, more the farther out; cities are kept safe by a magical hearth whose barrier reaches a certain
-- radius. Weather with bonuses (rain helps the harvest...), seasons no longer than a week that change the length of
-- the day, weather events of a few hours.
--
-- NOTHING here ticks. There is no cron job and no per-hero timer: the clock, the season, the weather and a hero's
-- hit points are all worked out from the time, on read, the way HP regeneration always was.
--
-- * World clock: one clock for everybody, Kyiv time. A year is 28 days: Winter, Spring, Summer, Autumn, a week
--   each, starting on Mondays (anchor: Monday 2026-12-14 = first day of Winter).
-- * Night is centred on 01:00 and is 8 hours long at mid-spring and mid-autumn (21:00 to 05:00), 10 hours at
--   midwinter (20:00 to 06:00), 6 hours at midsummer (22:00 to 04:00); it changes a little every day.
-- * Hearths: every city keeps a Great Hearth. Its barrier covers the city's own land; a capital's reaches one land
--   further, and Hearthmoor's covers its whole isle. regions.gloom = how many lands a land lies beyond the nearest
--   barrier (0 = inside), regions.hearth = that nearest city. Cities, villages and guild settlements are hearth
--   places: fully safe.
-- * The gloom (lands with gloom > 0, outside hearth places): natural healing is slower by day and stops at night,
--   and the dark takes a share of max HP every 5 seconds (gloom_day_tick / gloom_night_tick x gloom ^ gloom_exp).
--   A hero on Auto-Battle or gathering keeps a camp fire, and one on the road a torch: slow healing and half the
--   damage. A hero who drops to 0 HP out there is carried to the nearest hearth and loses a little gold (none if
--   the player was away).
-- * Night aggression: outside hearth places, at night, every ordinary monster ambushes like the "aggressive"
--   ones, more often; monsters come to a fight's noise more often; a hero standing idle in the wild gets attacked.
--   Fights won at night beyond the hearth places pay more XP.
-- * Weather: one of 11 kinds per weather cell (neighbouring lands share it), re-rolled about every 3 hours from a
--   hash of cell and time, weighted by terrain and season. Weather and season change travel time, gloom damage,
--   ambush chance, hunting pace, XP and the yield of herbs, wood, ore, fish and food.
-- * Auto-Battle fast-forward works a block out only up to the next change of night or weather, and the sample
--   starts anew when the conditions that matter to a fight change.
-- All numbers are guesses to tune (combat_tune, seasons.fx, weather_kinds).

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;       -- already patched
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- Dials
-- ---------------------------------------------------------------------------------------------------------------
insert into public.combat_tune (key, val, note) values
  ('clime_on',          1,     'night dangers, gloom, weather and seasons: 1 on, 0 off'),
  ('clime_force_night', -1,    'tests: 1 = always night, 0 = always day, -1 = by the clock'),
  ('night_base',        8,     'hours of night at mid-spring and mid-autumn'),
  ('night_swing',       2,     'hours added at midwinter and taken off at midsummer'),
  ('night_ambush',      2.5,   'ambush chance x this at night outside hearth places'),
  ('night_ambush_cap',  0.5,   'highest ambush chance at night (0.35 by day)'),
  ('night_aid',         1.6,   'chance that a monster comes to a fight''s noise x this at night'),
  ('night_xp',          0.15,  'extra XP for a fight won at night outside hearth places'),
  ('night_xp_gloom',    0.02,  'more of that per land beyond the barrier'),
  ('prowl_secs',        300,   'about how long a hero stands idle in the wild at night before something attacks'),
  ('gloom_day_tick',    0.002, 'share of max HP the gloom takes every 5 s by day, one land beyond the barrier'),
  ('gloom_night_tick',  0.006, 'the same at night'),
  ('gloom_exp',         0.65,  'gloom damage grows with (lands beyond the barrier) ^ this'),
  ('gloom_day_regen',   0.5,   'natural healing by day = 1 / (1 + this x lands beyond the barrier)'),
  ('gloom_night_regen', 0,     'natural healing at night beyond the barrier (share of the usual)'),
  ('gloom_camp_regen',  0.35,  'natural healing by a camp fire (Auto-Battle, gathering), at least'),
  ('gloom_camp_drain',  0.5,   'gloom damage by a camp fire x this'),
  ('gloom_fall_gold',   0.05,  'share of gold lost when the dark fells a hero')
on conflict (key) do nothing;

create or replace function public.clime_on() returns boolean language sql stable as $$ select public.ct('clime_on') > 0 $$;

-- ---------------------------------------------------------------------------------------------------------------
-- Seasons and weather kinds (numbers only; names and descriptions live in the client, src/lib/clime.ts)
-- ---------------------------------------------------------------------------------------------------------------
-- fx keys, all multipliers (1 = no change): travel (time on roads and paths), gloom (damage of the dark),
-- ambush, hunt (time to find the next monster on Auto-Battle), xp, y_herbs, y_forest, y_mine, y_water, y_food.
create table if not exists public.seasons (
  id   text primary key,
  sort integer not null,
  fx   jsonb not null default '{}'::jsonb
);
alter table public.seasons enable row level security;
drop policy if exists "content is public" on public.seasons;
create policy "content is public" on public.seasons for select using (true);
grant select on public.seasons to anon, authenticated;

insert into public.seasons (id, sort, fx) values
  ('winter', 0, '{"gloom": 1.2, "y_mine": 1.15, "y_herbs": 0.9}'),
  ('spring', 1, '{"y_herbs": 1.2, "y_forest": 1.1}'),
  ('summer', 2, '{"travel": 0.9, "gloom": 0.9, "y_water": 1.15}'),
  ('autumn', 3, '{"y_food": 1.5, "y_herbs": 1.1, "xp": 1.05}')
on conflict (id) do update set sort = excluded.sort, fx = excluded.fx;

create table if not exists public.weather_kinds (
  id        text primary key,
  sort      integer not null,
  weight    numeric not null,
  season_w  jsonb not null default '{}'::jsonb,   -- weight x this in a season
  terrain_w jsonb not null default '{}'::jsonb,   -- weight x this on a terrain ("*" = every other terrain)
  fx        jsonb not null default '{}'::jsonb
);
alter table public.weather_kinds enable row level security;
drop policy if exists "content is public" on public.weather_kinds;
create policy "content is public" on public.weather_kinds for select using (true);
grant select on public.weather_kinds to anon, authenticated;

insert into public.weather_kinds (id, sort, weight, season_w, terrain_w, fx) values
  ('clear',     0, 40, '{}', '{}', '{}'),
  ('bright',    1,  8, '{"summer": 1.5, "winter": 0.6}', '{"cavern": 0, "fog": 0.3, "storm": 0.3}',
     '{"gloom": 0.6, "y_herbs": 1.1, "y_forest": 1.1, "y_mine": 1.05, "y_water": 1.05}'),
  ('wind',      2,  8, '{"autumn": 1.4}', '{"cavern": 0, "coast": 1.6, "highland": 1.4}',
     '{"travel": 0.88, "hunt": 0.95}'),
  ('rain',      3, 14, '{"spring": 1.8, "autumn": 1.3, "winter": 0.3}', '{"cavern": 0, "desert": 0.1, "ice": 0, "volcano": 0.2, "ash": 0.4, "fen": 1.5}',
     '{"travel": 1.05, "y_herbs": 1.25, "y_forest": 1.1, "y_water": 1.15, "y_food": 1.2}'),
  ('fog',       4, 10, '{"autumn": 1.6, "spring": 1.2}', '{"cavern": 0, "fog": 3, "fen": 2, "coast": 1.5, "fungal": 1.5, "desert": 0.1}',
     '{"ambush": 1.5, "gloom": 1.15, "y_water": 1.1, "xp": 1.05}'),
  ('storm',     5,  6, '{"summer": 1.5, "autumn": 1.3}', '{"cavern": 0, "storm": 4, "coast": 1.5, "mountain": 1.4, "desert": 0.2, "ice": 0.3}',
     '{"travel": 1.2, "gloom": 1.25, "ambush": 0.8, "xp": 1.1, "y_water": 0.8}'),
  ('snow',      6,  4, '{"winter": 5, "summer": 0, "spring": 0.4, "autumn": 0.6}', '{"cavern": 0, "ice": 5, "mountain": 2.5, "highland": 1.5, "desert": 0, "volcano": 0, "ash": 0.3, "*": 1}',
     '{"travel": 1.15, "gloom": 1.2, "hunt": 0.9, "y_forest": 0.9}'),
  ('blizzard',  7,  1.5, '{"winter": 5, "summer": 0, "spring": 0.3, "autumn": 0.5}', '{"ice": 6, "mountain": 2.5, "highland": 1, "*": 0}',
     '{"travel": 1.35, "gloom": 1.5, "ambush": 0.6, "xp": 1.15}'),
  ('heat',      8,  3, '{"summer": 4, "winter": 0, "spring": 0.5, "autumn": 0.5}', '{"cavern": 0, "desert": 5, "volcano": 3, "ash": 2, "ice": 0, "*": 1}',
     '{"travel": 1.1, "gloom": 0.8, "y_herbs": 0.85, "y_mine": 1.1}'),
  ('sandstorm', 9,  1.5, '{}', '{"desert": 6, "wither": 2, "*": 0}',
     '{"travel": 1.3, "gloom": 1.2, "ambush": 1.3, "xp": 1.1}'),
  ('ashfall',  10,  1.5, '{}', '{"volcano": 6, "ash": 5, "*": 0}',
     '{"gloom": 1.3, "y_mine": 1.2, "y_herbs": 0.9}')
on conflict (id) do update set sort = excluded.sort, weight = excluded.weight, season_w = excluded.season_w,
  terrain_w = excluded.terrain_w, fx = excluded.fx;

-- ---------------------------------------------------------------------------------------------------------------
-- The clock: Kyiv time, a 28-day year, night centred on 01:00
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.clime_tz() returns text language sql immutable as $$ select 'Europe/Kiev'::text $$;

-- Day of the 28-day year (0 = the first day of Winter) for a calendar date.
create or replace function public.year_day(d date) returns integer language sql immutable as $$
  select (((d - date '2026-12-14') % 28) + 28) % 28
$$;

create or replace function public.season_at(t timestamptz) returns text language sql stable as $$
  select (array['winter', 'spring', 'summer', 'autumn'])[1 + public.year_day((t at time zone public.clime_tz())::date) / 7]
$$;

-- Hours of the night that begins on the evening of date d (longest between year days 3 and 4, midwinter).
create or replace function public.night_hours(d date) returns numeric language sql stable as $$
  select public.ct('night_base') + public.ct('night_swing') * cos(2 * pi() * (public.year_day(d) - 3) / 28.0)::numeric
$$;

-- Is it night at t, and when does that end (the next dusk or dawn)?
create or replace function public.clime_phase(t timestamptz, out night boolean, out until timestamptz)
language plpgsql stable as $$
declare lt timestamp := t at time zone public.clime_tz(); d date := (lt - interval '12 hours')::date;
  f numeric := public.ct('clime_force_night'); half interval; s timestamp; e timestamp;
begin
  if not public.clime_on() then night := false; until := t + interval '1 day'; return; end if;
  if f >= 0 then night := f > 0; until := t + interval '1 day'; return; end if;
  half := make_interval(secs => public.night_hours(d) * 1800);
  s := d + interval '25 hours' - half; e := d + interval '25 hours' + half;
  if lt < s then night := false; until := s at time zone public.clime_tz();
  elsif lt < e then night := true; until := e at time zone public.clime_tz();
  else
    night := false;
    until := (d + 1 + interval '25 hours' - make_interval(secs => public.night_hours(d + 1) * 1800)) at time zone public.clime_tz();
  end if;
end $$;

create or replace function public.world_night(t timestamptz) returns boolean language sql stable as $$
  select (public.clime_phase(t)).night
$$;

-- ---------------------------------------------------------------------------------------------------------------
-- Hearths and the gloom
-- ---------------------------------------------------------------------------------------------------------------
alter table public.regions add column if not exists gloom integer not null default 0;
alter table public.regions add column if not exists hearth text;
alter table public.regions add column if not exists wcell text;
alter table public.characters add column if not exists prowl_at timestamptz;
alter table public.characters add column if not exists watch_at timestamptz;   -- when the hero's player last looked in (sync)

create table if not exists public.hearths (
  zone   text primary key,
  radius integer not null default 0     -- lands beyond the city's own that the barrier still covers
);
alter table public.hearths enable row level security;
drop policy if exists "content is public" on public.hearths;
create policy "content is public" on public.hearths for select using (true);
grant select on public.hearths to anon, authenticated;

-- Every city keeps a Great Hearth; a capital's barrier reaches one land further.
insert into public.hearths (zone, radius)
select z.id, case when exists (select 1 from public.sides s where lower(s.capital) = lower(z.name)) then 1 else 0 end
  from public.zones z where z.city
on conflict (zone) do nothing;

-- Works out regions.gloom and regions.hearth from the roads. Run again after adding lands, roads or cities.
create or replace function public.gloom_rebuild() returns void
language plpgsql security definer set search_path = public as $$
begin
  insert into public.hearths (zone, radius)
  select z.id, 0 from public.zones z where z.city on conflict (zone) do nothing;

  create temp table _gl on commit drop as
  with recursive walk(region, hearth, d) as (
    select z.region, h.zone, -h.radius from public.hearths h join public.zones z on z.id = h.zone
    union
    select case when rr.a = w.region then rr.b else rr.a end, w.hearth, w.d + 1
      from walk w join public.region_roads rr on rr.a = w.region or rr.b = w.region
     where w.d < 14
  )
  select distinct on (region) region, hearth, greatest(0, d) as gloom from walk order by region, d, hearth;

  update public.regions r
     set gloom = case when public.on_isle(r.id) then 0 else coalesce(g.gloom, 3) end,
         hearth = case when public.on_isle(r.id) then 'hearthmoor' else g.hearth end,
         wcell = coalesce(r.continent, 'main') || ':' || round(r.x / 9) || ':' || round(r.y / 9)
    from (select r2.id, g2.gloom, g2.hearth from public.regions r2 left join _gl g2 on g2.region = r2.id) g
   where g.id = r.id
     and (r.gloom, r.hearth, r.wcell) is distinct from
         (case when public.on_isle(r.id) then 0 else coalesce(g.gloom, 3) end,
          case when public.on_isle(r.id) then 'hearthmoor' else g.hearth end,
          coalesce(r.continent, 'main') || ':' || round(r.x / 9) || ':' || round(r.y / 9));
  drop table _gl;
end $$;
revoke all on function public.gloom_rebuild() from public, anon, authenticated;
select public.gloom_rebuild();

-- A hearth place: a city, a village with its hearth-stone, a guild settlement.
create or replace function public.zone_safe(z public.zones) returns boolean language sql immutable as $$
  select coalesce(z.city, false) or z.trade is not null or z.settlement is not null
$$;

-- Lands beyond the barrier for a place (0 in hearth places and inside a barrier).
create or replace function public.zone_gloom(p_zone text) returns integer language plpgsql stable as $$
declare g integer;
begin
  select case when public.zone_safe(z) then 0 else r.gloom end into g
    from public.zones z join public.regions r on r.id = z.region where z.id = p_zone;
  return coalesce(g, 0);
end $$;

-- Night dangers count at this place: outside hearth places and above ground.
create or replace function public.zone_wild(p_zone text) returns boolean language plpgsql stable as $$
declare w boolean;
begin
  select not public.zone_safe(z) and z.dungeon is null into w from public.zones z where z.id = p_zone;
  return coalesce(w, false);
end $$;

-- Where the hero is for the gloom: the land ahead while on a road, the place otherwise.
create or replace function public.hero_gloom(c public.characters) returns integer language plpgsql stable as $$
declare g integer;
begin
  if not public.clime_on() or c.action in ('fight', 'pvp') then return 0; end if;
  if c.action = 'travel' and c.action_zone is not null then
    select r.gloom into g from public.zones z join public.regions r on r.id = z.region where z.id = c.action_zone;
    return coalesce(g, 0);
  end if;
  return public.zone_gloom(c.location);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- Weather: a hash of the weather cell and the 3-hour block, weighted by terrain and season. Nothing is stored.
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.weather_block(p_cell text, t timestamptz) returns bigint language sql immutable as $$
  select floor((extract(epoch from t) + abs(hashtext(coalesce(p_cell, ''))) % 7200) / 10800)::bigint
$$;

create or replace function public.weather_until(p_region text, t timestamptz) returns timestamptz language plpgsql stable as $$
declare cell text;
begin
  select wcell into cell from public.regions where id = p_region;
  return to_timestamp((public.weather_block(cell, t) + 1) * 10800 - abs(hashtext(coalesce(cell, ''))) % 7200);
end $$;

create or replace function public.weather_at(p_region text, t timestamptz) returns text language plpgsql stable as $$
declare r public.regions; u numeric; s text; pick text;
begin
  if not public.clime_on() then return 'clear'; end if;
  select * into r from public.regions where id = p_region;
  if r.id is null or r.terrain = 'cavern' then return 'clear'; end if;
  u := (abs(hashtext(coalesce(r.wcell, '') || ':' || public.weather_block(r.wcell, t))) % 100000) / 100000.0;
  s := public.season_at(t);
  select q.id into pick from (
    select k.id, sum(w.v) over (order by k.sort) as acc, sum(w.v) over () as total
      from public.weather_kinds k
      cross join lateral (select k.weight * coalesce((k.season_w ->> s)::numeric, 1)
                                 * coalesce((k.terrain_w ->> r.terrain)::numeric, (k.terrain_w ->> '*')::numeric, 1) as v) w
     where w.v > 0) q
   where q.acc > u * q.total order by q.acc limit 1;
  return coalesce(pick, 'clear');
end $$;

-- Season x weather multiplier for one effect in a land (1 = no change).
create or replace function public.clime_fx(p_region text, k text, t timestamptz) returns numeric language plpgsql stable as $$
declare a numeric; b numeric;
begin
  if not public.clime_on() then return 1; end if;
  select (fx ->> k)::numeric into a from public.seasons where id = public.season_at(t);
  select (fx ->> k)::numeric into b from public.weather_kinds where id = public.weather_at(p_region, t);
  return coalesce(a, 1) * coalesce(b, 1);
end $$;

create or replace function public.clime_fx_zone(p_zone text, k text, t timestamptz) returns numeric language plpgsql stable as $$
declare z public.zones;
begin
  select * into z from public.zones where id = p_zone;
  if z.id is null or z.dungeon is not null then return 1; end if;
  return public.clime_fx(z.region, k, t);
end $$;

-- When the night or the weather next changes at a place.
create or replace function public.clime_until(p_zone text, t timestamptz) returns timestamptz language plpgsql stable as $$
declare z public.zones;
begin
  select * into z from public.zones where id = p_zone;
  if z.id is null or z.dungeon is not null or not public.clime_on() then return t + interval '1 day'; end if;
  return least((public.clime_phase(t)).until, public.weather_until(z.region, t));
end $$;

-- What matters to a fight at a place right now, as text: goes into the Auto-Battle sample's fingerprint.
create or replace function public.clime_sig(p_zone text, t timestamptz) returns text language plpgsql stable as $$
declare z public.zones;
begin
  select * into z from public.zones where id = p_zone;
  if z.id is null or z.dungeon is not null or not public.clime_on() then return ''; end if;
  return concat_ws('/', (public.world_night(t) and not public.zone_safe(z))::text,
                   public.clime_fx(z.region, 'xp', t), public.clime_fx(z.region, 'ambush', t),
                   public.clime_fx(z.region, 'hunt', t), public.clime_fx(z.region, 'gloom', t));
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- Hit points in the gloom
-- ---------------------------------------------------------------------------------------------------------------
-- Natural healing (share of the usual) and gloom damage (share of max HP per 5 s) beyond the barrier.
create or replace function public.gloom_parts(g integer, night boolean, camp boolean, wmult numeric, out regen numeric, out tick numeric)
language plpgsql stable as $$
begin
  if g <= 0 then regen := 1; tick := 0; return; end if;
  regen := case when night then public.ct('gloom_night_regen') else 1 / (1 + public.ct('gloom_day_regen') * g) end;
  if camp then regen := greatest(regen, public.ct('gloom_camp_regen')); end if;
  tick := case when night then public.ct('gloom_night_tick') else public.ct('gloom_day_tick') end
          * power(g, public.ct('gloom_exp')) * coalesce(wmult, 1) * case when camp then public.ct('gloom_camp_drain') else 1 end;
end $$;

-- A hero with a fire: a camp fire on Auto-Battle, gathering or crafting, a torch on the road.
create or replace function public.hero_camp(c public.characters) returns boolean language sql immutable as $$
  select c.auto_monster is not null or c.group_auto is not null or coalesce(c.action in ('hunt', 'gather', 'craft', 'group', 'travel'), false)
$$;

create or replace function public.gloom_hp(c public.characters, m integer, g integer, t timestamptz) returns integer
language plpgsql stable as $$
declare a timestamptz := c.hp_updated_at; hp numeric := least(m, c.hp); tend timestamptz; se timestamptz;
  zid text := case when c.action = 'travel' and c.action_zone is not null then c.action_zone else c.location end;
  z public.zones; ph record; p record; camp boolean := public.hero_camp(c);
begin
  if t <= a then return hp::int; end if;
  -- the dark bites every 5 seconds
  tend := a + make_interval(secs => floor(extract(epoch from t - a) / 5) * 5);
  if tend <= a then return hp::int; end if;
  if tend - a > interval '2 days' then a := tend - interval '2 days'; end if;
  select * into z from public.zones where id = zid;
  for i in 1 .. 80 loop
    if z.dungeon is not null then
      -- underground there is no day and no weather
      p := public.gloom_parts(g, false, camp, 1);
      se := tend;
    else
      ph := public.clime_phase(a);
      p := public.gloom_parts(g, ph.night, camp, public.clime_fx(z.region, 'gloom', a));
      se := least(tend, ph.until, public.weather_until(z.region, a));
    end if;
    hp := greatest(0, least(m, hp + (p.regen / 120 - p.tick / 5) * m * extract(epoch from se - a)));
    a := se;
    exit when a >= tend;
  end loop;
  return floor(hp)::int;
end $$;

create or replace function public.hp_at(cid uuid, t timestamptz) returns int
language plpgsql stable security definer set search_path = public as $$
declare c public.characters; m int; g int;
begin
  select * into c from public.characters where id = cid;
  select max_hp into m from public.char_stats(cid);
  g := public.hero_gloom(c);
  if g > 0 then return public.gloom_hp(c, m, g, t); end if;
  return least(m, c.hp + floor(least(120, greatest(0, extract(epoch from t - c.hp_updated_at)))
                                * m::numeric / 120)::int);
end $$;

create or replace function public.current_hp(cid uuid) returns int
language plpgsql stable security definer set search_path = public as $$
begin
  return public.hp_at(cid, now());
end $$;

-- Seconds of rest to heal from hp to need at the hero's place; null when the dark outpaces the camp fire.
create or replace function public.rest_secs(c public.characters, hp integer, need integer, m integer, t timestamptz) returns numeric
language plpgsql stable as $$
declare g int := public.hero_gloom(c); p record; rate numeric; z public.zones;
begin
  if hp >= need then return 0; end if;
  if g <= 0 then return ceil((need - hp) * 120.0 / m); end if;
  select * into z from public.zones where id = c.location;
  p := public.gloom_parts(g, z.dungeon is null and public.world_night(t), true,
                          case when z.dungeon is null then public.clime_fx(z.region, 'gloom', t) else 1 end);
  rate := p.regen / 120 - p.tick / 5;
  if rate <= 0.0002 then return null; end if;
  return ceil((need - hp) / (rate * m));
end $$;

-- The HP formula depends on where the hero is, so HP is written down whenever that changes.
create or replace function public.characters_gloom_stamp() returns trigger
language plpgsql security definer set search_path = public as $$
declare g0 int; g1 int;
begin
  if new.location is distinct from old.location then new.prowl_at := null; end if;
  if not public.clime_on() then return new; end if;
  if new.hp is distinct from old.hp or new.hp_updated_at is distinct from old.hp_updated_at then return new; end if;
  g0 := public.hero_gloom(old); g1 := public.hero_gloom(new);
  if g0 = 0 and g1 = 0 then return new; end if;
  if g0 = g1 and public.hero_camp(old) = public.hero_camp(new)
     and (case when old.action = 'travel' then old.action_zone else old.location end)
         is not distinct from (case when new.action = 'travel' then new.action_zone else new.location end) then
    return new;
  end if;
  new.hp := public.hp_at(old.id, now());
  new.hp_updated_at := greatest(old.hp_updated_at, now());
  return new;
end $$;
drop trigger if exists characters_gloom_stamp on public.characters;
create trigger characters_gloom_stamp before update of location, action, action_zone, auto_monster, group_auto on public.characters
  for each row execute function public.characters_gloom_stamp();

-- The dark fells a hero: carried to the nearest hearth (a village of the same land, else the nearest city).
drop function if exists public.gloom_fall(uuid);
create or replace function public.gloom_fall(cid uuid, p_away boolean default false) returns boolean
language plpgsql security definer set search_path = public as $$
declare c public.characters; reg text; dest public.zones; loss bigint; m int;
begin
  select * into c from public.characters where id = cid for update;
  if c.id is null or c.group_auto is not null then return false; end if;
  select region into reg from public.zones where id = c.location;
  select z.* into dest from public.zones z
   where z.region = reg and (z.city or z.trade is not null) order by z.city desc, z.id limit 1;
  if dest.id is null then
    select z.* into dest from public.zones z join public.regions r on r.hearth = z.id where r.id = reg;
  end if;
  if dest.id is null then return false; end if;
  select max_hp into m from public.char_stats(cid);
  -- a hero whose player was away is carried in for nothing
  loss := case when p_away or public.side_fx(cid, 'no_death_gold') > 0 or public.on_isle(reg) then 0
               else floor(greatest(0, c.gold) * public.ct('gloom_fall_gold')) end;
  update public.characters
     set location = dest.id, city_spot = null, walk_to = null, walk_route = '{}', route = '{}', road_from = null,
         action = null, action_zone = null, action_started_at = null, action_ends_at = null,
         auto_monster = null, gather_left = null, gather_auto = false, travel_left = null,
         road_ambush_at = null, road_ambush_monster = null, prowl_at = null,
         gold = gold - loss, hp = greatest(1, m / 10), hp_updated_at = now(),
         discovered = case when dest.id = any(discovered) then discovered else discovered || dest.id end
   where id = cid;
  if p_away then
    perform public.write_log(cid, 'loss', format('While you were away the dark beyond the hearth-light took the last of your strength. Lamp-wardens found you and carried you to the hearth of %s.', dest.name));
  else
    perform public.write_log(cid, 'loss', format('The dark beyond the hearth-light takes the last of your strength. Lamp-wardens carry you to the hearth of %s. It costs you %s gold.', dest.name, loss));
  end if;
  return true;
end $$;
revoke all on function public.gloom_fall(uuid, boolean) from public, anon, authenticated;

-- ---------------------------------------------------------------------------------------------------------------
-- Night aggression
-- ---------------------------------------------------------------------------------------------------------------
-- By day only the "aggressive" monsters ambush. At night, outside hearth places, every ordinary monster does.
create or replace function public.ambush_pick_at(cid uuid, z text, hp_frac numeric, t timestamptz) returns text
language plpgsql security definer set search_path = public as $$
declare c public.characters; m public.monsters; chance numeric; night boolean;
begin
  select * into c from public.characters where id = cid;
  if c.level < 3 then return null; end if;  -- new heroes are left alone
  night := public.clime_on() and public.zone_wild(z) and public.world_night(t);
  if night then
    select mo.* into m from public.monsters mo
     where mo.zone_id = z and mo.kind in ('normal', 'aggressive') and mo.phase2 is null
       and not (mo.traits && array['pack_leader', 'hoarder'])
     order by random() limit 1;
  else
    select * into m from public.monsters where zone_id = z and kind = 'aggressive' order by random() limit 1;
  end if;
  if m.id is null then return null; end if;
  chance := 0.04 * greatest(0.2, 1 + (m.level - c.level) * 0.35)
                 * (1 + (1 - greatest(0, least(1, hp_frac))) * 1.5)
                 * public.clime_fx_zone(z, 'ambush', t);
  if night then
    if random() < least(public.ct('night_ambush_cap'), chance * public.ct('night_ambush')) then return m.id; end if;
  elsif random() < least(0.35, chance) then return m.id;
  end if;
  return null;
end $$;

create or replace function public.ambush_pick(cid uuid, z text, hp_frac numeric) returns text
language plpgsql security definer set search_path = public as $$
begin
  return public.ambush_pick_at(cid, z, hp_frac, now());
end $$;
revoke all on function public.ambush_pick_at(uuid, text, numeric, timestamptz) from public, anon, authenticated;

-- Roads: more ambushes at night and in bad weather, slower going in bad weather.
create or replace function public.clime_road_ambush(p_from text, p_to text, t timestamptz) returns numeric language plpgsql stable as $$
declare g int;
begin
  if not public.clime_on() then return 1; end if;
  select greatest(a.gloom, b.gloom) into g from public.regions a, public.regions b where a.id = p_from and b.id = p_to;
  return public.clime_fx(p_to, 'ambush', t) * case when public.world_night(t) then 1.5 + 0.1 * coalesce(g, 0) else 1 end;
end $$;

select pg_temp.patch('public.journey_leg_untolled(uuid,text,timestamp with time zone)'::regprocedure,
  $a$  secs := greatest(60, secs * public.charter_road_mult(cid, cur, r.id));  /* v0255 Sea Lanes, Muster Kits */$a$,
  $b$  secs := greatest(60, secs * public.charter_road_mult(cid, cur, r.id));  /* v0255 Sea Lanes, Muster Kits */
  secs := greatest(60, secs * public.clime_fx(r.id, 'travel', p_at));  /* v0271 weather and season */$b$);
select pg_temp.patch('public.journey_leg_untolled(uuid,text,timestamp with time zone)'::regprocedure,
  $a$if mon is null and random() < public.road_ambush_chance(cid) then$a$,
  $b$if mon is null and random() < least(0.9, public.road_ambush_chance(cid) * public.clime_road_ambush(cur, r.id, p_at)) /* v0271 night */ then$b$);

select pg_temp.patch('public.walk_leg_secs(uuid,text,text)'::regprocedure,
  $a$* (1 - public.race_walk(cid, p_to)))::int$a$,
  $b$* (1 - public.race_walk(cid, p_to)) * public.clime_fx_zone(p_to, 'travel', now()) /* v0271 */)::int$b$);

-- Monsters come to a fight's noise more often at night.
select pg_temp.patch('public.battle_aid(battles)'::regprocedure,
  $a$if random() >= public.ct('aid_chance') * power(0.5, coalesce((ms ->> 'aid')::int, 0)) then return b; end if;$a$,
  $b$if random() >= public.ct('aid_chance') * power(0.5, coalesce((ms ->> 'aid')::int, 0))
                 * (case when public.clime_on() and public.world_night(now())
                              and public.zone_wild((select mz.zone_id from public.monsters mz where mz.id = b.monster_id))
                         then public.ct('night_aid') else 1 end) /* v0271 night */ then return b; end if;$b$);

-- A hero standing idle in the wild at night is found. Also where the dark fells a hero. Runs at the start of
-- every sync(); everything is worked out from stored times, nothing is scheduled.
create or replace function public.night_watch(cid uuid) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters; z public.zones; m public.monsters; g int; at timestamptz; secs numeric; away boolean;
begin
  if cid is null or not public.clime_on() then return; end if;
  select * into c from public.characters where id = cid;
  if c.id is null or c.group_auto is not null then return; end if;
  g := public.hero_gloom(c);
  -- the player was away if nothing asked for this hero for five minutes (written down once a minute at most)
  away := c.watch_at is null or now() - c.watch_at > interval '5 minutes';
  if c.watch_at is null or now() - c.watch_at > interval '1 minute' then
    update public.characters set watch_at = now() where id = cid;
  end if;

  -- felled by the dark
  if g > 0 and coalesce(c.action, '') in ('', 'hunt', 'gather') and public.hp_at(cid, now()) <= 0 then
    perform public.gloom_fall(cid, away);
    return;
  end if;

  if c.action is not null or c.auto_monster is not null or c.level < 3 or not public.zone_wild(c.location) then
    if c.prowl_at is not null then update public.characters set prowl_at = null where id = cid; end if;
    return;
  end if;

  if c.prowl_at is null then
    if public.world_night(now()) then
      secs := public.ct('prowl_secs') * (0.5 + random()) / (1 + 0.15 * g)
              / greatest(0.3, public.clime_fx_zone(c.location, 'ambush', now())) * case when g = 0 then 2 else 1 end;
      update public.characters set prowl_at = now() + make_interval(secs => secs) where id = cid;
    end if;
    return;
  end if;
  if now() < c.prowl_at then return; end if;

  at := greatest(c.prowl_at, now() - public.offline_cap());
  update public.characters set prowl_at = null where id = cid;
  if not public.world_night(at) or public.hp_at(cid, at) <= 0 then return; end if;
  select * into z from public.zones where id = c.location;
  select mo.* into m from public.monsters mo
   where mo.zone_id in (z.id, z.roam) and mo.kind in ('normal', 'aggressive') and mo.phase2 is null
     and not (mo.traits && array['pack_leader', 'hoarder']) and mo.level <= c.level + 4
     and public.monster_here(mo.id, z.id)
   order by random() limit 1;
  if m.id is null then return; end if;
  -- HP as it was when the beast came (written with the same update, so the gloom is not counted twice)
  update public.characters set action = 'fight', action_zone = z.id, action_ends_at = null,
         hp = public.hp_at(cid, at), hp_updated_at = at where id = cid;
  perform public.write_log(cid, 'info', 'Eyes open in the dark around you. Something has found you.');
  perform public.battle_new(cid, m.id, 'manual', at, true);
end $$;
revoke all on function public.night_watch(uuid) from public, anon, authenticated;

create or replace function public.sync_core() returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters;
begin
  c := public.my_character();
  if c.id is not null and c.group_auto is not null then
    perform public.party_auto_run(c.group_auto, false);
  end if;
  if c.id is not null then perform public.night_watch(c.id); end if;   /* v0271 */
  return public.sync_core_v0166();
end $$;

-- Ambushes in replayed fights use the time of the fight, not of the request.
select pg_temp.patch('public.sync_core_v0166()'::regprocedure,
  $a$amb := public.ambush_pick(c.id, z.id, public.hp_at(c.id, t)::numeric / max_hp);$a$,
  $b$amb := public.ambush_pick_at(c.id, z.id, public.hp_at(c.id, t)::numeric / max_hp, t);  /* v0271 */$b$);
select pg_temp.patch('public.sync_core_v0166()'::regprocedure,
  $a$amb := public.ambush_pick(c.id, c.action_zone, public.hp_at(c.id, t)::numeric / max_hp);$a$,
  $b$amb := public.ambush_pick_at(c.id, c.action_zone, public.hp_at(c.id, t)::numeric / max_hp, t);  /* v0271 */$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- Rewards: XP at night and in rough weather
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.clime_xp(b public.battles) returns numeric language plpgsql stable as $$
declare z public.zones; t timestamptz := coalesce(b.started_at, now()); x numeric;
begin
  if not public.clime_on() or b.settlement_id is not null then return 1; end if;
  select zz.* into z from public.monsters mo join public.zones zz on zz.id = mo.zone_id where mo.id = b.monster_id;
  if z.id is null or z.dungeon is not null then return 1; end if;
  x := public.clime_fx(z.region, 'xp', t);
  if not public.zone_safe(z) and public.world_night(t) then
    x := x * (1 + public.ct('night_xp') + public.ct('night_xp_gloom') * (select r.gloom from public.regions r where r.id = z.region));
  end if;
  return x;
end $$;

select pg_temp.patch('public.battle_conclude(battles)'::regprocedure,
  $a$* public.xp_gap(c.level, b.monster_level) * coalesce(b.xp_share, 1)));$a$,
  $b$* public.xp_gap(c.level, b.monster_level) * coalesce(b.xp_share, 1) * public.clime_xp(b) /* v0271 */));$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- Auto-Battle: camp fire rest, weather pace, and a fast-forward that stops at dusk, dawn and weather changes
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.auto_schedule(cid uuid, t0 timestamptz) returns timestamptz
language plpgsql security definer set search_path = public as $$
declare c public.characters; z public.zones; st record; hp int; need int; rest numeric; ends timestamptz;
begin
  select * into c from public.characters where id = cid;
  select z2.* into z from public.zones z2 join public.monsters m on m.zone_id = z2.id where m.id = c.auto_monster;
  select * into st from public.char_stats(cid);
  hp := public.hp_at(cid, t0);
  need := greatest(1, ceil(st.max_hp * (public.auto_style(cid, c.auto_monster) ->> 'rest_at')::int / 100.0));
  rest := public.rest_secs(c, hp, need, st.max_hp, t0);   /* v0271: the camp fire against the dark */
  if rest is null then
    update public.characters
       set auto_monster = null, action = null, action_zone = null, action_started_at = null, action_ends_at = null
     where id = cid;
    perform public.write_log(cid, 'loss', 'The dark presses in faster than your camp fire can mend you. Auto-Battle stops: hunt nearer a hearth until the night or the weather turns.');
    return t0 + interval '1 day';
  end if;
  ends := t0 + make_interval(secs => rest
          + greatest(3, z.hunt_seconds * (1 - public.soft_up(public.perk_bonus(cid, 'hunt_speed'), 0.40))
                        * public.clime_fx_zone(z.id, 'hunt', t0)));
  update public.characters
     set action = 'hunt', action_zone = z.id, action_started_at = t0, action_ends_at = ends
   where id = cid;
  return ends;
end $$;

select pg_temp.patch('public.auto_sample_add(uuid,battles,timestamp with time zone,timestamp with time zone,jsonb)'::regprocedure,
  $a$style::text, b.hero ->> 'belt_id'$a$,
  $b$style::text, public.clime_sig((select mo.zone_id from public.monsters mo where mo.id = (select ch.auto_monster from public.characters ch where ch.id = cid)), t) /* v0271 */, b.hero ->> 'belt_id'$b$);

select pg_temp.patch('public.auto_ff(uuid,timestamp with time zone)'::regprocedure,
  $a$  win := extract(epoch from now() - t);$a$,
  $b$  win := extract(epoch from least(now(), public.clime_until(c.action_zone, t)) - t);  /* v0271: one night, one weather */$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- Gathering: yield and ambushes follow season and weather
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.gather_finish_v0206(uuid)'::regprocedure,
  $a$x_side := public.side_fx(cid, 'gather_pct');$a$,
  $b$x_side := public.side_fx(cid, 'gather_pct') + public.clime_fx_zone(z.id, 'y_' || z.gather, now()) - 1;  /* v0271 */
  if public.clime_on() and public.zone_wild(z.id) then
    x_wary := 1 - (1 - x_wary) * public.clime_fx(z.region, 'ambush', now()) * case when public.world_night(now()) then 1.5 else 1 end;
  end if;$b$);

select pg_temp.patch('public.gather_food(uuid,zones,integer,integer,jsonb)'::regprocedure,
  $a$extra := case z.gather when 'mine' then 0.06 else 0.12 end;$a$,
  $b$extra := case z.gather when 'mine' then 0.06 else 0.12 end * public.clime_fx(z.region, 'y_food', now());  /* v0271 */$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- What the client shows
-- ---------------------------------------------------------------------------------------------------------------
-- The sky over the hero: clock, season, weather, effects, and how HP moves where they stand.
create or replace function public.clime_state(cid uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare c public.characters; z public.zones; r public.regions; ph record; p record; g int; zid text;
  lt timestamp := now() at time zone public.clime_tz(); d date; wild boolean; w text; fx jsonb; k text;
  n0 date; half interval;
begin
  if not public.clime_on() then return jsonb_build_object('on', false); end if;
  select * into c from public.characters where id = cid;
  zid := case when c.action = 'travel' and c.action_zone is not null then c.action_zone else c.location end;
  select * into z from public.zones where id = zid;
  select * into r from public.regions where id = z.region;
  ph := public.clime_phase(now());
  g := public.hero_gloom(c);
  wild := not public.zone_safe(z) and z.dungeon is null;
  w := case when z.dungeon is null then public.weather_at(r.id, now()) else 'clear' end;
  p := public.gloom_parts(g, ph.night and z.dungeon is null, public.hero_camp(c),
                          case when z.dungeon is null then public.clime_fx(r.id, 'gloom', now()) else 1 end);
  fx := '{}'::jsonb;
  foreach k in array array['travel', 'gloom', 'ambush', 'hunt', 'xp', 'y_herbs', 'y_forest', 'y_mine', 'y_water', 'y_food'] loop
    fx := fx || jsonb_build_object(k, case when z.dungeon is null then public.clime_fx(r.id, k, now()) else 1 end);
  end loop;
  d := lt::date;
  -- tonight (or the night we are in): dusk and dawn as clock times
  n0 := (lt - interval '12 hours')::date;
  half := make_interval(secs => public.night_hours(n0) * 1800);
  return jsonb_build_object(
    'on', true,
    'tz', public.clime_tz(),
    'season', public.season_at(now()),
    'season_day', 1 + public.year_day(d) % 7,
    'season_ends', ((d + (7 - public.year_day(d) % 7))::timestamp at time zone public.clime_tz()),
    'night', ph.night,
    'until', ph.until,
    'dusk', to_char(n0 + interval '25 hours' - half, 'HH24:MI'),
    'dawn', to_char(n0 + interval '25 hours' + half, 'HH24:MI'),
    'night_hours', round(public.night_hours(n0), 2),
    'weather', w,
    'weather_until', case when z.dungeon is null then public.weather_until(r.id, now()) end,
    'fx', fx,
    'region', r.id,
    'gloom', g,
    'land_gloom', r.gloom,
    'safe', public.zone_safe(z),
    'wild', wild,
    'underground', z.dungeon is not null,
    'hearth', r.hearth,
    'hearth_name', (select hz.name from public.zones hz where hz.id = r.hearth),
    'camp', public.hero_camp(c),
    'regen', p.regen,
    'tick', p.tick,
    'aggro', wild and ph.night and c.level >= 3,
    'xp', case when wild and ph.night then round((1 + public.ct('night_xp') + public.ct('night_xp_gloom') * r.gloom), 3) else 1 end);
end $$;
revoke all on function public.clime_state(uuid) from public, anon, authenticated;

select pg_temp.patch('public.get_my_state_v02218()'::regprocedure,
  $a$    'relics', public.my_relics(c.id),$a$,
  $b$    'clime', public.clime_state(c.id),   /* v0271 night, weather, seasons */
    'relics', public.my_relics(c.id),$b$);

-- The weather over every land right now (only lands where it is not plain), for the map.
create or replace function public.clime_map() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'at', now(),
    'night', public.world_night(now()),
    'season', public.season_at(now()),
    'weather', coalesce((select jsonb_object_agg(q.id, q.w)
                           from (select r.id, public.weather_at(r.id, now()) as w
                                   from public.regions r where r.open and not r.water) q
                          where q.w <> 'clear'), '{}'::jsonb))
$$;
revoke all on function public.clime_map() from public;
grant execute on function public.clime_map() to anon, authenticated;

-- The almanac for the guide: the dials, and the sky of the 28 days of the year.
create or replace function public.clime_almanac() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'tune', (select jsonb_object_agg(key, val) from public.combat_tune
              where key like 'gloom\_%' or key like 'night\_%' or key in ('prowl_secs', 'clime_on')),
    'seasons', (select jsonb_agg(jsonb_build_object('id', s.id, 'fx', s.fx) order by s.sort) from public.seasons s),
    'weather', (select jsonb_agg(jsonb_build_object('id', k.id, 'fx', k.fx, 'weight', k.weight, 'season_w', k.season_w, 'terrain_w', k.terrain_w) order by k.sort)
                  from public.weather_kinds k),
    'today', public.year_day((now() at time zone public.clime_tz())::date),
    'days', (select jsonb_agg(jsonb_build_object(
                 'd', g,
                 'season', (array['winter', 'spring', 'summer', 'autumn'])[1 + g / 7],
                 'hours', round(public.ct('night_base') + public.ct('night_swing') * cos(2 * pi() * (g - 3) / 28.0)::numeric, 2)) order by g)
               from generate_series(0, 27) g))
$$;
revoke all on function public.clime_almanac() from public;
grant execute on function public.clime_almanac() to anon, authenticated;

revoke all on function public.rest_secs(public.characters, integer, integer, integer, timestamptz) from public, anon, authenticated;

-- ---- Ukrainian (written by scripts/l10n0203/gen.mjs) ----
-- Interface, patch notes and journal lines (128)
with t(k, uk, src) as (values
  ('🌙 Night, hearths and weather', '🌙 Ніч, вогнища та погода', '🌙 Night, hearths and weather'),
  ('<strong>The world clock</strong> (v0.27.1) is the same for every player: Kyiv time. The sky chip in the top bar shows night or day, the season and the weather where you are; tap it to open <strong>The sky</strong> with the exact times and every number below.', '<strong>Світовий годинник</strong> (v0.27.1) один для всіх гравців: київський час. Позначка неба у верхній панелі показує ніч чи день, пору року та погоду там, де ви є; торкніться її, щоб відкрити <strong>Небо</strong> з точним часом і всіма числами нижче.', '<strong>The world clock</strong> (v0.27.1) is the same for every player: Kyiv time. The sky chip in the top bar shows night or day, the season and the weather where you are; tap it to open <strong>The sky</strong> with the exact times and every number below.'),
  ('<strong>Night</strong> runs from dusk to dawn, about 21:00 to 05:00. Until dawn every ordinary monster outside a hearth place is aggressive: they ambush about 2.5 times as often (on arrival, on the road, while gathering, on Auto-Battle), come to the noise of a fight more often, and find a hero who stands idle in the wild within a few minutes. A fight won out there at night pays 15% more XP, plus 2% for every land beyond a hearth barrier. Heroes below level 3 are left alone.', '<strong>Ніч</strong> триває від сутінок до світанку, приблизно з 21:00 до 05:00. До світанку кожен звичайний монстр поза місцями з вогнищем агресивний: вони влаштовують засідки приблизно у 2,5 раза частіше (після прибуття, в дорозі, під час збирання, в Автобої), частіше збігаються на шум бою і за кілька хвилин знаходять героя, який стоїть без діла в дикій місцевості. Бій, виграний там уночі, дає на 15% більше досвіду, плюс 2% за кожну землю поза бар''єром вогнища. Героїв до 3 рівня не чіпають.', '<strong>Night</strong> runs from dusk to dawn, about 21:00 to 05:00. Until dawn every ordinary monster outside a hearth place is aggressive: they ambush about 2.5 times as often (on arrival, on the road, while gathering, on Auto-Battle), come to the noise of a fight more often, and find a hero who stands idle in the wild within a few minutes. A fight won out there at night pays 15% more XP, plus 2% for every land beyond a hearth barrier. Heroes below level 3 are left alone.'),
  ('<strong>Hearths.</strong> Every city keeps a Great Hearth. Its light is a barrier over the city''s own land; a capital''s reaches one land further, and Hearthmoor''s covers its whole isle. Inside a barrier the dark takes nothing. Cities, villages (each keeps a hearth-stone) and guild settlements are <strong>hearth places</strong>: nothing hunts you there, by day or night.', '<strong>Вогнища.</strong> Кожне місто береже Велике Вогнище. Його світло стоїть бар''єром над власною землею міста; бар''єр столиці сягає на одну землю далі, а гартмурський накриває весь острів. Усередині бар''єра темрява не забирає нічого. Міста, села (кожне береже вогнищевий камінь) і поселення гільдій — це <strong>місця з вогнищем</strong>: там на вас ніхто не полює ні вдень, ні вночі.', '<strong>Hearths.</strong> Every city keeps a Great Hearth. Its light is a barrier over the city''s own land; a capital''s reaches one land further, and Hearthmoor''s covers its whole isle. Inside a barrier the dark takes nothing. Cities, villages (each keeps a hearth-stone) and guild settlements are <strong>hearth places</strong>: nothing hunts you there, by day or night.'),
  ('<strong>The gloom</strong> is everything beyond the barriers. Out there the dark takes a share of your max HP every 5 seconds: 0.2% by day and 0.6% at night one land out, growing with every land farther (about 1.2% at night three lands out, 2.5% nine lands out). Natural healing is slower by day and stops at night. Dungeons are underground: the day numbers count there at any hour, and there is no weather.', '<strong>Морок</strong> — це все, що за бар''єрами. Там темрява кожні 5 секунд забирає частку вашого максимального HP: 0,2% удень і 0,6% уночі за одну землю від бар''єра, і більше з кожною дальшою землею (близько 1,2% уночі за три землі, 2,5% за дев''ять). Природне загоєння вдень повільніше, а вночі зупиняється. Підземелля лежать під землею: там о будь-якій годині діють денні числа і немає погоди.', '<strong>The gloom</strong> is everything beyond the barriers. Out there the dark takes a share of your max HP every 5 seconds: 0.2% by day and 0.6% at night one land out, growing with every land farther (about 1.2% at night three lands out, 2.5% nine lands out). Natural healing is slower by day and stops at night. Dungeons are underground: the day numbers count there at any hour, and there is no weather.'),
  ('<strong>Camp fire and torch.</strong> On Auto-Battle, while gathering or crafting and on the road between places the dark takes half as much and you heal at 35% of the usual speed at least, so they keep going through the night, slower. If even that cannot keep up (deep in the wild, in a blizzard), Auto-Battle stops with a note in the journal.', '<strong>Табірне вогнище і смолоскип.</strong> В Автобої, під час збирання чи ремесла та в дорозі між місцями темрява забирає вдвічі менше, а ви гоїтеся щонайменше на 35% звичної швидкості, тож вони тривають і вночі, лише повільніше. Якщо й цього не досить (у глибокій глушині, в хуртовину), Автобій зупиняється із записом у журналі.', '<strong>Camp fire and torch.</strong> On Auto-Battle, while gathering or crafting and on the road between places the dark takes half as much and you heal at 35% of the usual speed at least, so they keep going through the night, slower. If even that cannot keep up (deep in the wild, in a blizzard), Auto-Battle stops with a note in the journal.'),
  ('<strong>Felled by the dark.</strong> At 0 HP in the gloom the lamp-wardens carry you to the nearest hearth: a village of the same land if it has one, else the nearest city. It costs 5% of your gold (nothing on Hearthmoor Isle, and nothing if it happens while you are away from the game).', '<strong>Здолані темрявою.</strong> При 0 HP у мороці ліхтарники несуть вас до найближчого вогнища: до села тієї ж землі, якщо воно є, інакше до найближчого міста. Це коштує 5% вашого золота (на острові Гартмур нічого, і нічого, якщо це сталося, поки вас не було у грі).', '<strong>Felled by the dark.</strong> At 0 HP in the gloom the lamp-wardens carry you to the nearest hearth: a village of the same land if it has one, else the nearest city. It costs 5% of your gold (nothing on Hearthmoor Isle, and nothing if it happens while you are away from the game).'),
  ('<strong>Seasons</strong> last a week each and turn at midnight on Monday: <strong>Winter</strong> (longest nights, 20:00 to 06:00 at its middle; the dark takes 20% more, ore +15%, herbs −10%), <strong>Spring</strong> (herbs +20%, wood +10%, rain), <strong>Summer</strong> (shortest nights, 22:00 to 04:00; roads 10% quicker, fish +15%, the dark takes 10% less) and <strong>Autumn</strong> (food found while gathering +50%, herbs +10%, XP +5%, fog).', '<strong>Пори року</strong> тривають по тижню і змінюються опівночі в понеділок: <strong>Зима</strong> (найдовші ночі, з 20:00 до 06:00 посеред неї; темрява забирає на 20% більше, руда +15%, трави −10%), <strong>Весна</strong> (трави +20%, деревина +10%, дощі), <strong>Літо</strong> (найкоротші ночі, з 22:00 до 04:00; дороги на 10% швидші, риба +15%, темрява забирає на 10% менше) та <strong>Осінь</strong> (їжа, знайдена під час збирання, +50%, трави +10%, досвід +5%, тумани).', '<strong>Seasons</strong> last a week each and turn at midnight on Monday: <strong>Winter</strong> (longest nights, 20:00 to 06:00 at its middle; the dark takes 20% more, ore +15%, herbs −10%), <strong>Spring</strong> (herbs +20%, wood +10%, rain), <strong>Summer</strong> (shortest nights, 22:00 to 04:00; roads 10% quicker, fish +15%, the dark takes 10% less) and <strong>Autumn</strong> (food found while gathering +50%, herbs +10%, XP +5%, fog).'),
  ('<strong>Weather</strong> is the same for everyone in a land and its neighbours, and may turn about every 3 hours. Fair weather changes nothing. <strong>Bright skies</strong>: the dark takes 40% less, a little more of everything gathered. <strong>Fair wind</strong>: roads 12% quicker. <strong>Rain</strong>: herbs +25%, fish +15%, food +20%, wood +10%. <strong>Fog</strong>: ambushes +50%, XP +5%. <strong>Thunderstorm</strong>: roads 20% slower, the dark +25%, XP +10%, fewer ambushes and fish. <strong>Snow</strong>: roads 15% slower, the dark +20%, monsters found 10% faster. <strong>Blizzard</strong>: roads 35% slower, the dark +50%, XP +15%. <strong>Heatwave</strong>: the dark −20%, ore +10%, herbs −15%. <strong>Sandstorm</strong> and <strong>Ashfall</strong> come only to deserts and volcanoes. Season and weather multiply each other.', '<strong>Погода</strong> однакова для всіх у землі та в сусідніх землях і може змінюватися приблизно кожні 3 години. Гарна погода нічого не змінює. <strong>Ясне небо</strong>: темрява забирає на 40% менше, трохи більше всього зібраного. <strong>Попутний вітер</strong>: дороги на 12% швидші. <strong>Дощ</strong>: трави +25%, риба +15%, їжа +20%, деревина +10%. <strong>Туман</strong>: засідки +50%, досвід +5%. <strong>Гроза</strong>: дороги на 20% повільніші, темрява +25%, досвід +10%, менше засідок і риби. <strong>Сніг</strong>: дороги на 15% повільніші, темрява +20%, монстри знаходяться на 10% швидше. <strong>Хуртовина</strong>: дороги на 35% повільніші, темрява +50%, досвід +15%. <strong>Спека</strong>: темрява −20%, руда +10%, трави −15%. <strong>Піщана буря</strong> та <strong>Попелопад</strong> бувають лише в пустелях і біля вулканів. Пора року й погода перемножуються.', '<strong>Weather</strong> is the same for everyone in a land and its neighbours, and may turn about every 3 hours. Fair weather changes nothing. <strong>Bright skies</strong>: the dark takes 40% less, a little more of everything gathered. <strong>Fair wind</strong>: roads 12% quicker. <strong>Rain</strong>: herbs +25%, fish +15%, food +20%, wood +10%. <strong>Fog</strong>: ambushes +50%, XP +5%. <strong>Thunderstorm</strong>: roads 20% slower, the dark +25%, XP +10%, fewer ambushes and fish. <strong>Snow</strong>: roads 15% slower, the dark +20%, monsters found 10% faster. <strong>Blizzard</strong>: roads 35% slower, the dark +50%, XP +15%. <strong>Heatwave</strong>: the dark −20%, ore +10%, herbs −15%. <strong>Sandstorm</strong> and <strong>Ashfall</strong> come only to deserts and volcanoes. Season and weather multiply each other.'),
  ('The land panel on the world map shows how many lands a land lies beyond a barrier, which hearth is nearest, and the weather there now.', 'Панель землі на карті світу показує, за скільки земель від бар''єра лежить земля, яке вогнище найближче і яка там зараз погода.', 'The land panel on the world map shows how many lands a land lies beyond a barrier, which hearth is nearest, and the weather there now.'),
  ('The map, walking routes inside a land, long roads between lands, ambushes, night and weather, horses, dungeons, villages and trade.', 'Карта, маршрути всередині землі, довгі дороги між землями, засідки, ніч і погода, коні, підземелля, села й торгівля.', 'The map, walking routes inside a land, long roads between lands, ambushes, night and weather, horses, dungeons, villages and trade.'),
  ('The sky: clock, season, weather, hearths and the dark', 'Небо: годинник, пора року, погода, вогнища й темрява', 'The sky: clock, season, weather, hearths and the dark'),
  ('Night', 'Ніч', 'Night'),
  ('Day', 'День', 'Day'),
  ('The gloom: −{0} HP every 5 s', 'Морок: −{0} HP кожні 5 с', 'The gloom: −{0} HP every 5 s'),
  ('no natural healing', 'без природного загоєння', 'no natural healing'),
  ('your fire holds it back', 'ваш вогонь стримує її', 'your fire holds it back'),
  ('slow healing', 'повільне загоєння', 'slow healing'),
  ('Night: the monsters here hunt you', 'Ніч: тутешні монстри полюють на вас', 'Night: the monsters here hunt you'),
  ('do not stand idle', 'не стійте без діла', 'do not stand idle'),
  ('The sky', 'Небо', 'The sky'),
  ('{0} The sky', '{0} Небо', '{0} The sky'),
  ('Now', 'Зараз', 'Now'),
  ('Hearths and the dark', 'Вогнища й темрява', 'Hearths and the dark'),
  ('The year', 'Рік', 'The year'),
  ('Weather', 'Погода', 'Weather'),
  ('The sky is quiet.', 'Небо спокійне.', 'The sky is quiet.'),
  ('World time {0}', 'Світовий час {0}', 'World time {0}'),
  ('Dawn in {0}.', 'Світанок через {0}.', 'Dawn in {0}.'),
  ('Dusk in {0}.', 'Сутінки через {0}.', 'Dusk in {0}.'),
  ('{0}Tonight: dusk {1}, dawn {2}.', '{0}Сьогодні: сутінки о {1}, світанок о {2}.', '{0}Tonight: dusk {1}, dawn {2}.'),
  ('Until dawn every monster outside a hearth place hunts on its own: ambushes on arrival, on the road, while gathering and on Auto-Battle, and a hero standing idle is found. Fights won out there pay more XP.', 'До світанку кожен монстр поза місцями з вогнищем полює сам: засідки після прибуття, в дорозі, під час збирання та в Автобої, а героя, що стоїть без діла, знаходять. Виграні там бої дають більше досвіду.', 'Until dawn every monster outside a hearth place hunts on its own: ambushes on arrival, on the road, while gathering and on Auto-Battle, and a hero standing idle is found. Fights won out there pay more XP.'),
  ('By day only the aggressive monsters ambush. At dusk that changes.', 'Удень у засідках чатують лише агресивні монстри. У сутінках це змінюється.', 'By day only the aggressive monsters ambush. At dusk that changes.'),
  ('day {0} of 7 · {1} left', 'день {0} із 7 · залишилося {1}', 'day {0} of 7 · {1} left'),
  ('{0}· may turn in {1}', '{0}· може змінитися через {1}', '{0}· may turn in {1}'),
  ('No weather reaches underground.', 'Під землю погода не сягає.', 'No weather reaches underground.'),
  ('By the hearth', 'Біля вогнища', 'By the hearth'),
  ('In the gloom', 'У мороці', 'In the gloom'),
  ('In the hearth-light', 'У світлі вогнища', 'In the hearth-light'),
  ('−{0} HP every 5 s ({1}% of your HP)', '−{0} HP кожні 5 с ({1}% вашого HP)', '−{0} HP every 5 s ({1}% of your HP)'),
  ('natural healing at {0}%', 'природне загоєння {0}%', 'natural healing at {0}%'),
  ('Your fire (a camp fire on Auto-Battle and while gathering, a torch on the road) halves the damage and keeps some healing going.', 'Ваш вогонь (табірне вогнище в Автобої та під час збирання, смолоскип у дорозі) вдвічі зменшує шкоду і підтримує трохи загоєння.', 'Your fire (a camp fire on Auto-Battle and while gathering, a torch on the road) halves the damage and keeps some healing going.'),
  ('A hero who drops to 0 HP out here is carried to the nearest hearth and loses a little gold (none if it happens while you are away). Villages keep a hearth-stone: rest there.', 'Героя, який тут падає до 0 HP, несуть до найближчого вогнища, і він втрачає трохи золота (нічого, якщо це сталося, поки вас не було). Села бережуть вогнищевий камінь: відпочивайте там.', 'A hero who drops to 0 HP out here is carried to the nearest hearth and loses a little gold (none if it happens while you are away). Villages keep a hearth-stone: rest there.'),
  ('Every city keeps a Great Hearth, lit from the old hearth-fire. Its light makes a barrier the dark cannot cross: it covers the city''s own land, and a capital''s reaches one land further. Hearthmoor''s covers its whole isle. Villages and guild settlements keep a hearth-stone with one ember: the place itself is safe.', 'Кожне місто береже Велике Вогнище, запалене від давнього вогнищевого вогню. Його світло стоїть бар''єром, якого темрява не може перетнути: він накриває власну землю міста, а бар''єр столиці сягає на одну землю далі. Гартмурський накриває весь острів. Села й поселення гільдій бережуть вогнищевий камінь з однією жариною: саме це місце безпечне.', 'Every city keeps a Great Hearth, lit from the old hearth-fire. Its light makes a barrier the dark cannot cross: it covers the city''s own land, and a capital''s reaches one land further. Hearthmoor''s covers its whole isle. Villages and guild settlements keep a hearth-stone with one ember: the place itself is safe.'),
  ('Beyond the barriers lies the gloom. Out there your wounds close slowly by day and not at all at night, and the dark takes a share of your HP every 5 seconds. The farther from a barrier, the more it takes. Weather and season change it too.', 'За бар''єрами лежить морок. Там ваші рани вдень гояться повільно, а вночі не гояться зовсім, і темрява кожні 5 секунд забирає частку вашого HP. Що далі від бар''єра, то більше вона забирає. Погода й пора року теж на це впливають.', 'Beyond the barriers lies the gloom. Out there your wounds close slowly by day and not at all at night, and the dark takes a share of your HP every 5 seconds. The farther from a barrier, the more it takes. Weather and season change it too.'),
  ('Lands beyond a barrier', 'Земель від бар''єра', 'Lands beyond a barrier'),
  ('By day, every 5 s', 'Удень, кожні 5 с', 'By day, every 5 s'),
  ('At night, every 5 s', 'Уночі, кожні 5 с', 'At night, every 5 s'),
  ('Healing by day', 'Загоєння вдень', 'Healing by day'),
  ('−{0}% HP', '−{0}% HP', '−{0}% HP'),
  ('At night there is no natural healing beyond a barrier. On Auto-Battle, while gathering and on the road you keep a fire: the dark takes half as much, and you heal at {0}% of the usual speed at least. If even that cannot keep up, Auto-Battle stops.', 'Уночі за бар''єром природного загоєння немає. В Автобої, під час збирання та в дорозі ви тримаєте вогонь: темрява забирає вдвічі менше, а ви гоїтеся щонайменше на {0}% звичної швидкості. Якщо й цього не досить, Автобій зупиняється.', 'At night there is no natural healing beyond a barrier. On Auto-Battle, while gathering and on the road you keep a fire: the dark takes half as much, and you heal at {0}% of the usual speed at least. If even that cannot keep up, Auto-Battle stops.'),
  ('Night: from dusk to dawn every ordinary monster outside a hearth place turns aggressive: they ambush about {0}× as often, come to the noise of a fight more often, and find a hero who stands idle in the wild. A fight won at night out there pays +{1}% XP, and {2}% more for every land beyond the barrier. Dungeons are underground: no night and no weather there.', 'Ніч: від сутінок до світанку кожен звичайний монстр поза місцями з вогнищем стає агресивним: вони влаштовують засідки приблизно в {0}× частіше, частіше збігаються на шум бою і знаходять героя, який стоїть без діла в дикій місцевості. Бій, виграний там уночі, дає +{1}% досвіду і ще {2}% за кожну землю поза бар''єром. Підземелля лежать під землею: там немає ні ночі, ні погоди.', 'Night: from dusk to dawn every ordinary monster outside a hearth place turns aggressive: they ambush about {0}× as often, come to the noise of a fight more often, and find a hero who stands idle in the wild. A fight won at night out there pays +{1}% XP, and {2}% more for every land beyond the barrier. Dungeons are underground: no night and no weather there.'),
  ('The map shows how far each land lies beyond a barrier, and which hearth is nearest.', 'Карта показує, як далеко кожна земля лежить від бар''єра і яке вогнище найближче.', 'The map shows how far each land lies beyond a barrier, and which hearth is nearest.'),
  ('A year is 28 days: four seasons of a week each, turning at midnight on Monday, world time. The night is longest in the middle of Winter and shortest in the middle of Summer, and changes a little every day.', 'Рік — це 28 днів: чотири пори року по тижню, що змінюються опівночі в понеділок за світовим часом. Ніч найдовша посеред Зими й найкоротша посеред Літа і щодня трохи змінюється.', 'A year is 28 days: four seasons of a week each, turning at midnight on Monday, world time. The night is longest in the middle of Winter and shortest in the middle of Summer, and changes a little every day.'),
  ('now · day {0} of 7', 'зараз · день {0} із 7', 'now · day {0} of 7'),
  ('Night: {0} on the first day, {1} mid-season, {2} on the last.', 'Ніч: {0} першого дня, {1} посеред пори, {2} останнього.', 'Night: {0} on the first day, {1} mid-season, {2} on the last.'),
  ('The weather is the same for everyone in a land and its neighbours. It may turn about every 3 hours; a spell of one weather seldom lasts longer than half a day. What can come depends on the land and the season: no snow in the desert, blizzards on the ice, and nothing at all underground.', 'Погода однакова для всіх у землі та в сусідніх землях. Вона може змінюватися приблизно кожні 3 години; одна погода рідко тримається довше ніж пів дня. Що може прийти, залежить від землі й пори року: у пустелі не буває снігу, на льоду бувають хуртовини, а під землею немає нічого.', 'The weather is the same for everyone in a land and its neighbours. It may turn about every 3 hours; a spell of one weather seldom lasts longer than half a day. What can come depends on the land and the season: no snow in the desert, blizzards on the ice, and nothing at all underground.'),
  ('over you now', 'над вами зараз', 'over you now'),
  ('🕯 Inside the barrier of the Great Hearth of {0}: the dark takes nothing here.', '🕯 Усередині бар''єра Великого Вогнища міста {0}: темрява тут нічого не забирає.', '🕯 Inside the barrier of the Great Hearth of {0}: the dark takes nothing here.'),
  ('🌑 {0} The gloom takes HP every 5 s outside villages, more at night.', '🌑 {0} Морок забирає HP кожні 5 с поза селами, уночі більше.', '🌑 {0} The gloom takes HP every 5 s outside villages, more at night.'),
  ('{0} {1} now.', 'Зараз: {0} {1}.', '{0} {1} now.'),
  ('One land beyond the barrier of {0}.', 'За одну землю від бар''єра міста {0}.', 'One land beyond the barrier of {0}.'),
  ('{0} lands beyond the barrier of {1}.', 'Земель від бар''єра міста {1}: {0}.', '{0} lands beyond the barrier of {1}.'),
  ('Winter', 'Зима', 'Winter'),
  ('The Long Night. Dusk comes early and the cold bites deeper beyond the hearths; folk go below ground and the mines give more.', 'Довга Ніч. Сутінки настають рано, а холод за вогнищами кусає глибше; люди йдуть під землю, і копальні дають більше.', 'The Long Night. Dusk comes early and the cold bites deeper beyond the hearths; folk go below ground and the mines give more.'),
  ('Spring', 'Весна', 'Spring'),
  ('The Thaw. Rain is common, and herbs and timber grow thick.', 'Відлига. Дощі часті, а трави й ліс ростуть густо.', 'The Thaw. Rain is common, and herbs and timber grow thick.'),
  ('Summer', 'Літо', 'Summer'),
  ('The High Sun. Short nights, dry roads and full nets.', 'Високе Сонце. Короткі ночі, сухі дороги й повні сіті.', 'The High Sun. Short nights, dry roads and full nets.'),
  ('Autumn', 'Осінь', 'Autumn'),
  ('The Harvest. Fog on the fields, full larders, and beasts fat enough to be worth the hunt.', 'Жнива. Туман на полях, повні комори і звірі, досить вгодовані, щоб на них полювати.', 'The Harvest. Fog on the fields, full larders, and beasts fat enough to be worth the hunt.'),
  ('Fair weather', 'Гарна погода', 'Fair weather'),
  ('Nothing out of the ordinary.', 'Нічого незвичайного.', 'Nothing out of the ordinary.'),
  ('Bright skies', 'Ясне небо', 'Bright skies'),
  ('A clear sky: sun by day, moon and stars by night. The dark has less to hide in, and everything grows.', 'Чисте небо: сонце вдень, місяць і зорі вночі. Темряві ніде сховатися, і все росте.', 'A clear sky: sun by day, moon and stars by night. The dark has less to hide in, and everything grows.'),
  ('Fair wind', 'Попутний вітер', 'Fair wind'),
  ('A steady wind at your back. Roads and sea lanes are quicker.', 'Рівний вітер у спину. Дороги й морські шляхи швидші.', 'A steady wind at your back. Roads and sea lanes are quicker.'),
  ('Rain', 'Дощ', 'Rain'),
  ('Steady rain. Good for herbs, trees, fish and the larder; the roads turn a little soft.', 'Рівний дощ. Добре для трав, дерев, риби й комори; дороги трохи розкисають.', 'Steady rain. Good for herbs, trees, fish and the larder; the roads turn a little soft.'),
  ('Fog', 'Туман', 'Fog'),
  ('You cannot see ten paces. Things that hunt come much closer before you know it.', 'За десять кроків нічого не видно. Ті, що полюють, підходять значно ближче, перш ніж ви помітите.', 'You cannot see ten paces. Things that hunt come much closer before you know it.'),
  ('Thunderstorm', 'Гроза', 'Thunderstorm'),
  ('Wind, thunder and driving rain. Slow roads and a deeper dark, but the beasts take shelter, and what you do fight teaches you more.', 'Вітер, грім і злива. Повільні дороги й глибша темрява, але звірі ховаються, а ті, з ким ви таки б''єтеся, вчать вас більшого.', 'Wind, thunder and driving rain. Slow roads and a deeper dark, but the beasts take shelter, and what you do fight teaches you more.'),
  ('Snow', 'Сніг', 'Snow'),
  ('Snow lies on the ground. Slow going and bitter cold, but tracks are easy to follow.', 'На землі лежить сніг. Іти повільно й люто холодно, зате сліди легко читати.', 'Snow lies on the ground. Slow going and bitter cold, but tracks are easy to follow.'),
  ('Blizzard', 'Хуртовина', 'Blizzard'),
  ('A white wall of wind. Very slow roads and a murderous cold; almost nothing stirs out in it.', 'Біла стіна вітру. Дуже повільні дороги й убивчий холод; у ній майже ніщо не ворушиться.', 'A white wall of wind. Very slow roads and a murderous cold; almost nothing stirs out in it.'),
  ('Heatwave', 'Спека', 'Heatwave'),
  ('The air shimmers. Tiring to walk in and hard on green things, but the nights stay light.', 'Повітря мерехтить. Іти втомливо, зелені важко, зате ночі лишаються світлими.', 'The air shimmers. Tiring to walk in and hard on green things, but the nights stay light.'),
  ('Sandstorm', 'Піщана буря', 'Sandstorm'),
  ('The desert is in the air. Slow roads, a dim sun, and raiders who know how to use it.', 'Пустеля висить у повітрі. Повільні дороги, тьмяне сонце і наїзники, які вміють цим користатися.', 'The desert is in the air. Slow roads, a dim sun, and raiders who know how to use it.'),
  ('Ashfall', 'Попелопад', 'Ashfall'),
  ('Grey ash drifts down and darkens the day. The shaken ground shows fresh ore.', 'Сірий попіл сиплеться згори й затемнює день. Струшена земля відкриває свіжу руду.', 'Grey ash drifts down and darkens the day. The shaken ground shows fresh ore.'),
  ('travel time', 'час у дорозі', 'travel time'),
  ('damage of the dark', 'шкода від темряви', 'damage of the dark'),
  ('time to find a monster', 'час пошуку монстра', 'time to find a monster'),
  ('XP from fights', 'досвід із боїв', 'XP from fights'),
  ('herbs gathered', 'зібрані трави', 'herbs gathered'),
  ('wood gathered', 'зібрана деревина', 'wood gathered'),
  ('ore mined', 'видобута руда', 'ore mined'),
  ('fish caught', 'спіймана риба', 'fish caught'),
  ('food found while gathering', 'їжа, знайдена під час збирання', 'food found while gathering'),
  ('Underground: no day, no night and no weather down here.', 'Під землею: тут немає ні дня, ні ночі, ні погоди.', 'Underground: no day, no night and no weather down here.'),
  ('By a hearth. The dark does not come here.', 'Біля вогнища. Темрява сюди не заходить.', 'By a hearth. The dark does not come here.'),
  ('Inside the barrier of the Great Hearth of {0}. The dark takes nothing here, but at night the beasts still hunt outside the walls.', 'Усередині бар''єра Великого Вогнища міста {0}. Темрява тут нічого не забирає, але вночі звірі однаково полюють за мурами.', 'Inside the barrier of the Great Hearth of {0}. The dark takes nothing here, but at night the beasts still hunt outside the walls.'),
  ('Inside a hearth barrier.', 'Усередині бар''єра вогнища.', 'Inside a hearth barrier.'),
  ('The dark has an edge', 'У темряви є край', 'The dark has an edge'),
  ('The world has a clock now, the same for every player: Kyiv time. Night falls at dusk and ends at dawn, about 21:00 to 05:00. A new sky chip in the top bar shows night or day, the season and the weather; tap it for the full picture.', 'Тепер у світу є годинник, один для всіх гравців: київський час. Ніч настає в сутінках і закінчується на світанку, приблизно з 21:00 до 05:00. Нова позначка неба у верхній панелі показує ніч чи день, пору року та погоду; торкніться її, щоб побачити все.', 'The world has a clock now, the same for every player: Kyiv time. Night falls at dusk and ends at dawn, about 21:00 to 05:00. A new sky chip in the top bar shows night or day, the season and the weather; tap it for the full picture.'),
  ('Night is dangerous. From dusk to dawn every ordinary monster outside cities, villages and guild settlements turns aggressive: they ambush you when you arrive, on the road, while you gather and on Auto-Battle, they come running to the noise of a fight more often, and a hero standing idle in the wild is found and attacked. In return a fight won out there at night pays 15% more XP, and more the farther you are from a city.', 'Ніч небезпечна. Від сутінок до світанку кожен звичайний монстр поза містами, селами й поселеннями гільдій стає агресивним: вони влаштовують засідки, коли ви прибуваєте, в дорозі, під час збирання та в Автобої, частіше збігаються на шум бою, а героя, який стоїть без діла в дикій місцевості, знаходять і атакують. Натомість бій, виграний там уночі, дає на 15% більше досвіду, і то більше, що далі ви від міста.', 'Night is dangerous. From dusk to dawn every ordinary monster outside cities, villages and guild settlements turns aggressive: they ambush you when you arrive, on the road, while you gather and on Auto-Battle, they come running to the noise of a fight more often, and a hero standing idle in the wild is found and attacked. In return a fight won out there at night pays 15% more XP, and more the farther you are from a city.'),
  ('Hearths and the gloom. Every city keeps a Great Hearth whose light is a barrier over the city''s own land (a capital''s reaches one land further, Hearthmoor''s covers the whole isle). Beyond the barriers the dark takes a share of your HP every 5 seconds, and more with every land farther out: by day a little, with slower natural healing; at night three times as much, with no natural healing at all.', 'Вогнища й морок. Кожне місто береже Велике Вогнище, світло якого стоїть бар''єром над власною землею міста (бар''єр столиці сягає на одну землю далі, гартмурський накриває весь острів). За бар''єрами темрява кожні 5 секунд забирає частку вашого HP, і більше з кожною дальшою землею: удень трохи, з повільнішим природним загоєнням; уночі втричі більше і зовсім без природного загоєння.', 'Hearths and the gloom. Every city keeps a Great Hearth whose light is a barrier over the city''s own land (a capital''s reaches one land further, Hearthmoor''s covers the whole isle). Beyond the barriers the dark takes a share of your HP every 5 seconds, and more with every land farther out: by day a little, with slower natural healing; at night three times as much, with no natural healing at all.'),
  ('Villages and guild settlements keep a hearth-stone: the place itself is safe, so rest there. A hero who drops to 0 HP in the gloom is carried to the nearest hearth and loses 5% of their gold (nothing on Hearthmoor Isle, and nothing if it happens while you are away from the game).', 'Села й поселення гільдій бережуть вогнищевий камінь: саме це місце безпечне, тож відпочивайте там. Героя, який у мороці падає до 0 HP, несуть до найближчого вогнища, і він втрачає 5% золота (на острові Гартмур нічого, і нічого, якщо це сталося, поки вас не було у грі).', 'Villages and guild settlements keep a hearth-stone: the place itself is safe, so rest there. A hero who drops to 0 HP in the gloom is carried to the nearest hearth and loses 5% of their gold (nothing on Hearthmoor Isle, and nothing if it happens while you are away from the game).'),
  ('Auto-Battle and gathering keep a camp fire, and travellers carry a torch: the dark takes half as much and you still heal at a third of the usual speed, so a night away still works, only slower and with more ambushes. Where even the camp fire cannot keep up, Auto-Battle stops and says so.', 'Автобій і збирання тримають табірне вогнище, а мандрівники несуть смолоскип: темрява забирає вдвічі менше, а ви все одно гоїтеся на третину звичної швидкості, тож ніч без вас і далі працює, лише повільніше і з більшою кількістю засідок. Де навіть табірного вогнища не досить, Автобій зупиняється і каже про це.', 'Auto-Battle and gathering keep a camp fire, and travellers carry a torch: the dark takes half as much and you still heal at a third of the usual speed, so a night away still works, only slower and with more ambushes. Where even the camp fire cannot keep up, Auto-Battle stops and says so.'),
  ('Seasons: Winter, Spring, Summer and Autumn, one week each. Each has its own bonuses (Spring herbs and timber, Summer fast roads and full nets, Autumn food and XP, Winter ore) and its own weather. Nights are longest at midwinter (20:00 to 06:00) and shortest at midsummer (22:00 to 04:00), and change a little every day.', 'Пори року: Зима, Весна, Літо й Осінь, по тижню кожна. Кожна має свої бонуси (Весна — трави й деревина, Літо — швидкі дороги й повні сіті, Осінь — їжа й досвід, Зима — руда) і свою погоду. Ночі найдовші посеред зими (з 20:00 до 06:00) і найкоротші посеред літа (з 22:00 до 04:00) і щодня трохи змінюються.', 'Seasons: Winter, Spring, Summer and Autumn, one week each. Each has its own bonuses (Spring herbs and timber, Summer fast roads and full nets, Autumn food and XP, Winter ore) and its own weather. Nights are longest at midwinter (20:00 to 06:00) and shortest at midsummer (22:00 to 04:00), and change a little every day.'),
  ('Weather: fair skies, bright skies, fair wind, rain, fog, thunderstorms, snow, blizzards, heatwaves, sandstorms and ashfall, depending on the land and the season. It is the same for everyone in a land, turns about every 3 hours, and changes travel time, ambushes, the damage of the dark, XP and what you gather: rain gives 25% more herbs and more fish and food, fog brings ambushes, a blizzard slows the road by a third.', 'Погода: гарна погода, ясне небо, попутний вітер, дощ, туман, грози, сніг, хуртовини, спека, піщані бурі й попелопад, залежно від землі та пори року. Вона однакова для всіх у землі, змінюється приблизно кожні 3 години і впливає на час у дорозі, засідки, шкоду від темряви, досвід і те, що ви збираєте: дощ дає на 25% більше трав і більше риби та їжі, туман приносить засідки, хуртовина сповільнює дорогу на третину.', 'Weather: fair skies, bright skies, fair wind, rain, fog, thunderstorms, snow, blizzards, heatwaves, sandstorms and ashfall, depending on the land and the season. It is the same for everyone in a land, turns about every 3 hours, and changes travel time, ambushes, the damage of the dark, XP and what you gather: rain gives 25% more herbs and more fish and food, fog brings ambushes, a blizzard slows the road by a third.'),
  ('The map''s land panel shows how far a land lies beyond a hearth barrier and its weather. Tobin at the gate and Sister Wren in the chapel have new things to say about the night and the hearth-fire. The guide has a new section, Night, hearths and weather.', 'Панель землі на карті показує, як далеко земля лежить від бар''єра вогнища, і її погоду. Тобін біля брами та сестра Рен у каплиці мають що нового сказати про ніч і вогнищевий вогонь. У довіднику є новий розділ «Ніч, вогнища та погода».', 'The map''s land panel shows how far a land lies beyond a hearth barrier and its weather. Tobin at the gate and Sister Wren in the chapel have new things to say about the night and the hearth-fire. The guide has a new section, Night, hearths and weather.'),
  ('What walks about in the dark?', 'Що ходить у темряві?', 'What walks about in the dark?'),
  ('Everything. By day a beast keeps to its own patch and you go looking for it. Come dusk it goes looking for you. Rats, wolves, beetles, the lot: bold as bailiffs, from the last light to the first.', 'Усе. Удень звір тримається своєї латки, і це ти його шукаєш. А як смеркне, він шукає тебе. Щури, вовки, жуки, вся братія: нахабні, як судові пристави, від останнього світла до першого.', 'Everything. By day a beast keeps to its own patch and you go looking for it. Come dusk it goes looking for you. Rats, wolves, beetles, the lot: bold as bailiffs, from the last light to the first.'),
  ('Stand still out there at night and something will find you. Walk, and it finds you a little later. Fight, and its cousins hear it. The hunters like that, mind. They say a beast teaches you more when it comes at you angry.', 'Стань там уночі на місці, і щось тебе знайде. Іди, і воно знайде тебе трохи згодом. Бийся, і це почують його родичі. Мисливцям, зауваж, це до вподоби. Кажуть, звір учить більшого, коли сам кидається на тебе злий.', 'Stand still out there at night and something will find you. Walk, and it finds you a little later. Fight, and its cousins hear it. The hunters like that, mind. They say a beast teaches you more when it comes at you angry.'),
  ('Dusk moves, too. In the Long Night of winter I wind this gate shut at eight. Midsummer, not till ten. Nobody tells the beasts. They just know.', 'Сутінки теж рухаються. У Довгу Ніч узимку я закручую цю браму о восьмій. Посеред літа не раніше десятої. Звірам ніхто не каже. Вони просто знають.', 'Dusk moves, too. In the Long Night of winter I wind this gate shut at eight. Midsummer, not till ten. Nobody tells the beasts. They just know.'),
  ('What do you mean, the dark has an edge?', 'Що означає «у темряви є край»?', 'What do you mean, the dark has an edge?'),
  ('Walk out of the gate at night and keep walking. Here on the isle you will be cold, and hunted, and nothing worse. That is the edge. The Great Hearth holds the dark back as far as the shore, all the way round. It is why this isle was still here for the valley to flee to.', 'Вийди вночі за браму і йди собі. Тут, на острові, тобі буде холодно, на тебе полюватимуть, і нічого гіршого. Оце і є край. Велике Вогнище стримує темряву аж до берега, довкола всього острова. Тому цей острів і лишився, щоб долині було куди тікати.', 'Walk out of the gate at night and keep walking. Here on the isle you will be cold, and hunted, and nothing worse. That is the edge. The Great Hearth holds the dark back as far as the shore, all the way round. It is why this isle was still here for the valley to flee to.'),
  ('Every city over the water keeps a Great Hearth, lit from a coal of the old fire. Each holds a barrier over its own land. A capital, where a hundred keepers feed the fire, holds it one land further. And every village worth the name keeps a hearth-stone with one ember in it: enough to make the green itself safe, and no more.', 'Кожне місто за водою береже Велике Вогнище, запалене від жарини давнього вогню. Кожне тримає бар''єр над своєю землею. Столиця, де вогонь годує сотня хранителів, тримає його на одну землю далі. А кожне село, варте цієї назви, береже вогнищевий камінь з однією жариною: досить, щоб сам вигін був безпечний, і не більше.', 'Every city over the water keeps a Great Hearth, lit from a coal of the old fire. Each holds a barrier over its own land. A capital, where a hundred keepers feed the fire, holds it one land further. And every village worth the name keeps a hearth-stone with one ember in it: enough to make the green itself safe, and no more.'),
  ('Past the barriers is what we call the gloom. It is not only night. It is the dark that came with the thorns, and it takes the warmth out of you: a little with every few breaths, more the farther you are from a hearth, and far more after dusk. Wounds do not close out there at night. A camp fire helps. A hearth-stone helps more.', 'За бар''єрами те, що ми звемо мороком. Це не просто ніч. Це темрява, яка прийшла з тернами, і вона забирає з тебе тепло: потроху з кожними кількома подихами, більше що далі ти від вогнища і значно більше після сутінок. Уночі рани там не гояться. Табірне вогнище допомагає. Вогнищевий камінь допомагає більше.', 'Past the barriers is what we call the gloom. It is not only night. It is the dark that came with the thorns, and it takes the warmth out of you: a little with every few breaths, more the farther you are from a hearth, and far more after dusk. Wounds do not close out there at night. A camp fire helps. A hearth-stone helps more.'),
  ('When it has taken everything, the lamp-wardens go out and carry you in to the nearest hearth. They do not ask much for it. Thank them anyway.', 'Коли вона забере все, ліхтарники виходять і несуть тебе до найближчого вогнища. Багато за це не просять. Подякуй їм однаково.', 'When it has taken everything, the lamp-wardens go out and carry you in to the nearest hearth. They do not ask much for it. Thank them anyway.'),
  ('Eyes open in the dark around you. Something has found you.', 'У темряві довкола вас розплющуються очі. Щось вас знайшло.', 'Eyes open in the dark around you. Something has found you.'),
  ('The dark beyond the hearth-light takes the last of your strength. Lamp-wardens carry you to the hearth of {0}. It costs you {1} gold.', 'Темрява поза світлом вогнища забирає рештки ваших сил. Ліхтарники несуть вас до вогнища в {0}. Це коштує вам {1} золота.', 'The dark beyond the hearth-light takes the last of your strength. Lamp-wardens carry you to the hearth of {0}. It costs you {1} gold.'),
  ('The dark presses in faster than your camp fire can mend you. Auto-Battle stops: hunt nearer a hearth until the night or the weather turns.', 'Темрява тисне швидше, ніж ваше табірне вогнище встигає вас гоїти. Автобій зупинено: полюйте ближче до вогнища, доки не зміниться ніч чи погода.', 'The dark presses in faster than your camp fire can mend you. Auto-Battle stops: hunt nearer a hearth until the night or the weather turns.'),
  ('While you were away the dark beyond the hearth-light took the last of your strength. Lamp-wardens found you and carried you to the hearth of {0}.', 'Поки вас не було, темрява за світлом вогнища забрала останні ваші сили. Ліхтарники знайшли вас і віднесли до вогнища: {0}.', 'While you were away the dark beyond the hearth-light took the last of your strength. Lamp-wardens found you and carried you to the hearth of {0}.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.27.1 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
