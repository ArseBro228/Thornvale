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
--   A hero on Auto-Battle or gathering keeps a camp fire: slow healing and half the damage. A hero who drops to
--   0 HP out there is carried to the nearest hearth and loses a little gold.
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

-- A hero by a camp fire: on Auto-Battle, gathering or crafting.
create or replace function public.hero_camp(c public.characters) returns boolean language sql immutable as $$
  select c.auto_monster is not null or c.group_auto is not null or coalesce(c.action in ('hunt', 'gather', 'craft', 'group'), false)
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
create or replace function public.gloom_fall(cid uuid) returns boolean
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
  loss := case when public.side_fx(cid, 'no_death_gold') > 0 or public.on_isle(reg) then 0
               else floor(greatest(0, c.gold) * public.ct('gloom_fall_gold')) end;
  update public.characters
     set location = dest.id, city_spot = null, walk_to = null, walk_route = '{}', route = '{}', road_from = null,
         action = null, action_zone = null, action_started_at = null, action_ends_at = null,
         auto_monster = null, gather_left = null, gather_auto = false, travel_left = null,
         road_ambush_at = null, road_ambush_monster = null, prowl_at = null,
         gold = gold - loss, hp = greatest(1, m / 10), hp_updated_at = now(),
         discovered = case when dest.id = any(discovered) then discovered else discovered || dest.id end
   where id = cid;
  perform public.write_log(cid, 'loss', format('The dark beyond the hearth-light takes the last of your strength. Lamp-wardens carry you to the hearth of %s. It costs you %s gold.', dest.name, loss));
  return true;
end $$;
revoke all on function public.gloom_fall(uuid) from public, anon, authenticated;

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
declare c public.characters; z public.zones; m public.monsters; g int; at timestamptz; secs numeric;
begin
  if cid is null or not public.clime_on() then return; end if;
  select * into c from public.characters where id = cid;
  if c.id is null or c.group_auto is not null then return; end if;
  g := public.hero_gloom(c);

  -- felled by the dark
  if g > 0 and coalesce(c.action, '') in ('', 'hunt', 'gather') and public.hp_at(cid, now()) <= 0 then
    perform public.gloom_fall(cid);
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
  update public.characters set action = 'fight', action_zone = z.id, action_ends_at = null where id = cid;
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

notify pgrst, 'reload schema';
