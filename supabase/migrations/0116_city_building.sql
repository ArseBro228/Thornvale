-- v0.17.0: cities are built from scratch, every city has its own Junk Dealer, and walks inside a land
-- follow a planned route.
--
-- 1. City construction. A guild city starts as a gate and nothing else. Every building (shops, workshops,
--    the auction house, the Enhancement Center, the Junk Dealer, the tavern...) is a construction project:
--    an officer starts it, guild members bring the materials and gold (from their own Resource Bag and
--    purse, or officers from the storehouse and treasury), and once everything is delivered the builders
--    need time to finish it. Each city keeps its own progress (city_builds). Hearthmoor stays fully built.
--    Existing guild cities are reset to their gate (Arsen's call, 2026-12-11); what their guild paid for
--    buildings under the old rules is refunded, and hired class trainers stay.
-- 2. The Junk Dealer: junk_stock is kept per city. Each city's dealer fills his own shelves every hour,
--    leaning towards the level of his land; bids and lots are separate in every city.
-- 3. Walk routes inside a land: plan_walk(zones[]) walks a list of places one after another (shortest
--    path or a route the player chose), online and offline; stop_walk() ends it at the next stop.
-- Re-runnable. All numbers are guesses.

-- ---------------------------------------------------------------------------
-- Helper
-- ---------------------------------------------------------------------------
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn); n int;
begin
  if position(b in src) > 0 then return; end if;          -- already patched
  n := (length(src) - length(replace(src, a, ''))) / length(a);
  if n <> 1 then raise exception 'patch: % contains the anchor % times: %', fn, n, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------
-- 1. Reset the guild cities (once), refunding what the old rules charged
-- ---------------------------------------------------------------------------
do $$
declare s public.settlements; f public.city_facilities; r record; n int := 0;
begin
  if exists (select 1 from public.migration_flags where id = 'v0170_city_reset') then return; end if;
  for s in select * from public.settlements where type = 'city' and zone is not null loop
    -- Refunds use the catalogue as it was before this migration changes it.
    for f in select * from public.city_facilities where not leader loop
      if exists (select 1 from public.city_spots where id = 'c' || s.id || '_' || f.id) then
        update public.guilds set treasury = treasury + f.cost where id = s.guild_id;
        for r in select key, value::bigint as q from jsonb_each_text(f.res) loop
          perform public.guild_res_add(s.guild_id, r.key, r.q);
        end loop;
      end if;
    end loop;
    -- Heroes standing at (or walking to) a building that goes are put at the gate.
    update public.characters ch
       set city_spot = (select id from public.city_spots where city = s.zone and kind = 'gate' order by sort limit 1),
           walk_to = null,
           action = case when ch.action = 'walk' then null else ch.action end,
           action_started_at = case when ch.action = 'walk' then null else ch.action_started_at end,
           action_ends_at = case when ch.action = 'walk' then null else ch.action_ends_at end
     where ch.location = s.zone
       and (ch.city_spot in (select id from public.city_spots where city = s.zone and kind <> 'gate' and kind <> 'trainer')
            or ch.walk_to in (select id from public.city_spots where city = s.zone and kind <> 'gate' and kind <> 'trainer'));
    delete from public.city_spots where city = s.zone and kind <> 'gate' and kind <> 'trainer';
    perform public.guild_note(s.guild_id, format(
      'New laws of building: %s was cleared down to its gate and must be built up again from materials. What the guild paid for its buildings was returned to the treasury and storehouse.', s.name));
    n := n + 1;
  end loop;
  insert into public.migration_flags (id) values ('v0170_city_reset') on conflict do nothing;
  raise notice '0116: % guild cities reset', n;
end $$;

-- ---------------------------------------------------------------------------
-- 2. The building catalogue: every trade of a city, with materials and build time
-- ---------------------------------------------------------------------------
alter table public.city_facilities add column if not exists build_secs int not null default 900;
alter table public.city_facilities add column if not exists needs text;

insert into public.city_facilities (id, name, kind, npc, area, x, y, blurb, leader, cost, res, sort, build_secs, needs) values
  ('junk', 'Junk Dealer', 'junk', 'junk', 'market', 50, 22, 'A rag-and-bone cart that buys anything, with its own hourly auction of odd finds.', false, 1500, '{"plank_1": 30}', 1, 600, null),
  ('apothecary', 'Apothecary', 'apothecary', null, 'town', 30, 70, 'Medicine, potions and oils.', false, 3000, '{"plank_1": 40, "herb_1": 60, "herb_2": 20}', 2, 900, null),
  ('tools', 'Toolmaker', 'shop', 'toolmaker', 'market', 22, 43, 'Plain starter tools for every trade.', false, 3500, '{"plank_1": 40, "ingot_1": 30}', 3, 900, null),
  ('weapons', 'Weaponsmith', 'shop', 'weaponsmith', 'market', 25, 40, 'Plain blades, bows and staves.', false, 5000, '{"plank_1": 60, "ingot_1": 40, "ingot_2": 15}', 4, 1200, null),
  ('armorer', 'Armorer', 'shop', 'armorer', 'market', 75, 40, 'Plain armor of every kind.', false, 5000, '{"plank_1": 60, "ingot_1": 40, "leather_1": 40}', 5, 1200, null),
  ('fletcher', 'Fletcher', 'shop', 'fletcher', 'market', 40, 30, 'Bows and arrows.', false, 4000, '{"plank_1": 60, "plank_2": 20, "leather_1": 20}', 6, 1200, null),
  ('curios', 'Curio shop', 'shop', 'curios', 'market', 60, 30, 'Wands, grimoires, and a buyer for materials.', false, 6000, '{"plank_2": 40, "gem_1": 20, "essence_1": 30}', 7, 1500, null),
  ('auction', 'Auction house', 'auction', null, 'market', 50, 55, 'The same auction house as every city: one market for the whole world.', false, 15000, '{"plank_2": 120, "ingot_2": 60, "cutgem_1": 20}', 8, 2700, null),
  ('workshop', 'General Workshop', 'craft', 'tilda', 'town', 50, 15, 'Benches for smelting, sawing, tanning, gem cutting, tools, backpacks and belts.', false, 4000, '{"plank_1": 80, "ingot_1": 40, "leather_1": 20}', 10, 1200, null),
  ('herbs', 'Herb Garden', 'craft', 'herbalist', 'town', 28, 55, 'Herb beds and an alchemy bench: salves, draughts, potions, oils and flasks.', false, 3000, '{"plank_1": 30, "herb_1": 80}', 11, 900, null),
  ('workshop_melee', 'Melee Workshop', 'craft', 'brann', 'town', 35, 12, 'A forge for blades, axes, maces, polearms, heavy and medium armor, shields.', false, 8000, '{"plank_2": 60, "ingot_2": 80}', 12, 1800, 'workshop'),
  ('workshop_ranged', 'Ranged Workshop', 'craft', 'ysolde', 'town', 65, 12, 'A bench for bows, arrows and light armor.', false, 8000, '{"plank_2": 80, "leather_2": 40}', 13, 1800, 'workshop'),
  ('workshop_arcane', 'Arcane Workshop', 'craft', 'orrin', 'town', 50, 5, 'A study for staves, wands, grimoires, robes and essence.', false, 9000, '{"plank_2": 60, "essence_2": 40, "cutgem_1": 15}', 14, 1800, 'workshop'),
  ('workshop_jewelry', 'Jewelry Workshop', 'craft', 'linnea', 'town', 62, 5, 'A fine bench for rings, pendants and artifacts.', false, 10000, '{"plank_2": 40, "ingot_3": 20, "cutgem_2": 20}', 15, 1800, 'workshop'),
  ('smithy', 'Enhancement Center', 'smith', null, 'town', 70, 70, 'Repairs, upgrades, enchanting and runes: everything that makes gear you already own better.', false, 12000, '{"plank_2": 60, "ingot_2": 100, "essence_2": 30}', 16, 2700, 'workshop')
on conflict (id) do update set name = excluded.name, kind = excluded.kind, npc = excluded.npc, area = excluded.area,
  x = excluded.x, y = excluded.y, blurb = excluded.blurb, cost = excluded.cost, res = excluded.res, sort = excluded.sort,
  build_secs = excluded.build_secs, needs = excluded.needs;

-- The old square buildings now also take time; their prices stay.
update public.city_facilities set build_secs = 900 where id = 'board';
update public.city_facilities set build_secs = 1200, res = '{"plank_1": 60, "herb_1": 20}' where id = 'tavern';
update public.city_facilities set build_secs = 1800 where id = 'guildhall';
update public.city_facilities set build_secs = 1800 where id = 'stable';
update public.city_facilities set build_secs = 0 where leader;

update public.settlement_types set blurb = 'A walled town and the land''s economic hub. It starts as a bare gate: its guild builds the shops, workshops, auction house, Junk Dealer and the rest from materials. Its guild sets tolls and taxes. Houses 120 people.'
 where id = 'city';

-- At most this many buildings go up at once in one city (guess).
create or replace function public.city_build_max() returns int language sql immutable as $$ select 2 $$;

-- ---------------------------------------------------------------------------
-- 3. Construction projects
-- ---------------------------------------------------------------------------
create table if not exists public.city_builds (
  settlement_id bigint not null references public.settlements (id) on delete cascade,
  facility text not null references public.city_facilities (id) on delete cascade,
  paid jsonb not null default '{}'::jsonb,
  gold_paid bigint not null default 0,
  started_by uuid references public.characters (id) on delete set null,
  started_at timestamptz not null default now(),
  ends_at timestamptz,
  primary key (settlement_id, facility)
);
alter table public.city_builds enable row level security;

-- A new guild city gets only its gate; everything else is built.
create or replace function public.city_make_town(s public.settlements) returns void
language plpgsql security definer set search_path = public as $$
declare z text := s.zone; p text := 'c' || s.id || '_';
begin
  if z is null then return; end if;
  update public.zones set city = true where id = z;
  insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort) values
    (p || 'gate', z, 'City gate', 'gate', null, 'town', 50, 92, 'Where the land''s roads meet the walls. Everything else here is built by its guild.', 1)
  on conflict (id) do nothing;
end $$;

-- The Junk Dealer is a building of his own now, not a cart that comes with the gate.
create or replace function public.city_junk_on_gate() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  return null;
end $$;

-- Raise a finished building in its city.
create or replace function public.city_build_finish(b public.city_builds) returns void
language plpgsql security definer set search_path = public as $$
declare s public.settlements; f public.city_facilities;
begin
  select * into s from public.settlements where id = b.settlement_id;
  select * into f from public.city_facilities where id = b.facility;
  delete from public.city_builds where settlement_id = b.settlement_id and facility = b.facility;
  if s.id is null or s.zone is null or f.id is null then return; end if;
  insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort)
    values ('c' || s.id || '_' || f.id, s.zone, f.name, f.kind, f.npc, f.area, f.x, f.y, f.blurb, f.sort)
  on conflict (id) do nothing;
  perform public.guild_note(s.guild_id, format('The builders finished the %s in %s. It is open.', f.name, s.name));
end $$;

-- Finish every project whose time is up (cron every minute, and whenever someone looks).
create or replace function public.city_builds_settle() returns int
language plpgsql security definer set search_path = public as $$
declare b public.city_builds; n int := 0;
begin
  for b in select * from public.city_builds where ends_at is not null and ends_at <= now() for update skip locked loop
    perform public.city_build_finish(b);
    n := n + 1;
  end loop;
  return n;
end $$;

-- What a project still needs: {"gold": n, "<res>": n, ...}; empty when all is delivered.
create or replace function public.city_build_left(b public.city_builds) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_object_agg(k, n), '{}'::jsonb) from (
    select 'gold' as k, greatest(0, f.cost - b.gold_paid) as n from public.city_facilities f where f.id = b.facility
    union all
    select r.key, greatest(0, r.value::bigint - coalesce((b.paid ->> r.key)::bigint, 0))
      from public.city_facilities f, jsonb_each_text(f.res) r where f.id = b.facility
  ) x where n > 0
$$;

-- An officer, standing in the city, starts a building.
create or replace function public.city_build_start(p_id bigint, p_fac text) returns text
language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('officer'); c public.characters; s public.settlements; f public.city_facilities;
begin
  perform public.city_builds_settle();
  select * into c from public.characters where id = m.character_id;
  select * into s from public.settlements where id = p_id and type = 'city' for update;
  if s.id is null or s.zone is null then raise exception 'No such city'; end if;
  if s.guild_id <> m.guild_id then raise exception 'That is not your guild''s city'; end if;
  if c.location is distinct from s.zone then raise exception 'Go to % to oversee the work', s.name; end if;
  select * into f from public.city_facilities where id = p_fac;
  if f.id is null then raise exception 'Unknown building'; end if;
  if f.leader then raise exception 'Trainers are hired or invited, not built'; end if;
  if exists (select 1 from public.city_spots where id = 'c' || s.id || '_' || f.id) then raise exception '% already has a %', s.name, f.name; end if;
  if exists (select 1 from public.city_builds where settlement_id = s.id and facility = f.id) then raise exception 'The % is already being built', f.name; end if;
  if f.needs is not null and not exists (select 1 from public.city_spots where id = 'c' || s.id || '_' || f.needs) then
    raise exception 'Build the % first', (select name from public.city_facilities where id = f.needs);
  end if;
  if (select count(*) from public.city_builds where settlement_id = s.id) >= public.city_build_max() then
    raise exception 'Only % buildings can go up at once in %', public.city_build_max(), s.name;
  end if;
  insert into public.city_builds (settlement_id, facility, started_by) values (s.id, f.id, c.id);
  perform public.guild_note(s.guild_id, format('%s marked out the ground for a %s in %s. Bring materials!', c.name, f.name, s.name));
  return f.name;
end $$;

-- Any guild member in the city brings gold or materials to a project: from their own purse and
-- Resource Bag ('bag'), or, for officers, from the treasury and storehouse ('store'). Never more than
-- the project still needs. When everything is in, the builders start their work.
create or replace function public.city_build_give(p_id bigint, p_fac text, p_what text, p_qty bigint, p_from text default 'bag')
returns jsonb language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('member'); c public.characters; s public.settlements;
  b public.city_builds; f public.city_facilities; need bigint; n bigint; have bigint; nm text;
begin
  perform public.city_builds_settle();
  select * into c from public.characters where id = m.character_id;
  select * into s from public.settlements where id = p_id and type = 'city';
  if s.id is null or s.zone is null then raise exception 'No such city'; end if;
  if s.guild_id <> m.guild_id then raise exception 'That is not your guild''s city'; end if;
  if c.location is distinct from s.zone then raise exception 'Go to % to bring materials', s.name; end if;
  select * into b from public.city_builds where settlement_id = s.id and facility = p_fac for update;
  if b.facility is null then raise exception 'Nothing is being built there'; end if;
  if b.ends_at is not null then raise exception 'The builders already have everything they need'; end if;
  select * into f from public.city_facilities where id = p_fac;
  if p_from not in ('bag', 'store') then raise exception 'Pick where it comes from'; end if;
  if p_from = 'store' and m.rank not in ('leader', 'officer') then raise exception 'Only officers can spend from the treasury and storehouse'; end if;
  need := coalesce((public.city_build_left(b) ->> p_what)::bigint, 0);
  if need < 1 then raise exception 'The builders need no more of that'; end if;
  n := least(need, coalesce(p_qty, need));
  if n < 1 then raise exception 'Pick an amount'; end if;
  if p_what = 'gold' then
    if p_from = 'bag' then
      if c.gold < n then n := c.gold; end if;
      if n < 1 then raise exception 'You have no gold'; end if;
      update public.characters set gold = gold - n::int where id = c.id;
    else
      select treasury into have from public.guilds where id = s.guild_id for update;
      n := least(n, coalesce(have, 0));
      if n < 1 then raise exception 'The treasury is empty'; end if;
      update public.guilds set treasury = treasury - n where id = s.guild_id;
    end if;
    update public.city_builds set gold_paid = gold_paid + n where settlement_id = s.id and facility = p_fac;
    nm := 'gold';
  else
    if p_from = 'bag' then
      select qty into have from public.character_resources where character_id = c.id and resource_id = p_what;
      n := least(n, coalesce(have, 0));
      if n < 1 then raise exception 'You have no %', (select name from public.resources where id = p_what); end if;
      perform public.res_take(c.id, p_what, n::int);
    else
      select qty into have from public.guild_resources where guild_id = s.guild_id and resource_id = p_what for update;
      n := least(n, coalesce(have, 0));
      if n < 1 then raise exception 'The storehouse has no %', (select name from public.resources where id = p_what); end if;
      update public.guild_resources set qty = qty - n where guild_id = s.guild_id and resource_id = p_what;
    end if;
    update public.city_builds set paid = paid || jsonb_build_object(p_what, coalesce((paid ->> p_what)::bigint, 0) + n)
     where settlement_id = s.id and facility = p_fac;
    nm := (select name from public.resources where id = p_what);
  end if;
  select * into b from public.city_builds where settlement_id = s.id and facility = p_fac;
  if public.city_build_left(b) = '{}'::jsonb then
    update public.city_builds set ends_at = now() + make_interval(secs => f.build_secs)
     where settlement_id = s.id and facility = p_fac returning * into b;
    perform public.guild_note(s.guild_id, format('Everything for the %s in %s is delivered. The builders get to work.', f.name, s.name));
    if f.build_secs <= 0 then perform public.city_build_finish(b); end if;
  end if;
  perform public.write_log(c.id, 'info', format('You bring %s %s for the %s in %s%s.', n, nm, f.name, s.name,
    case when p_from = 'store' then ' (from the guild)' else '' end));
  return jsonb_build_object('given', n, 'what', p_what, 'left', public.city_build_left(b), 'ends_at', b.ends_at);
end $$;

-- An officer calls a project off; what was delivered goes to the treasury and storehouse.
create or replace function public.city_build_cancel(p_id bigint, p_fac text) returns void
language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('officer'); s public.settlements; b public.city_builds; r record;
begin
  select * into s from public.settlements where id = p_id and type = 'city';
  if s.id is null or s.guild_id <> m.guild_id then raise exception 'That is not your guild''s city'; end if;
  select * into b from public.city_builds where settlement_id = s.id and facility = p_fac for update;
  if b.facility is null then raise exception 'Nothing is being built there'; end if;
  if b.ends_at is not null then raise exception 'The builders are already at work; it cannot be called off now'; end if;
  update public.guilds set treasury = treasury + b.gold_paid where id = s.guild_id;
  for r in select key, value::bigint as q from jsonb_each_text(b.paid) loop
    if r.q > 0 then perform public.guild_res_add(s.guild_id, r.key, r.q); end if;
  end loop;
  delete from public.city_builds where settlement_id = s.id and facility = p_fac;
  perform public.guild_note(s.guild_id, format('%s called off the %s in %s. What was delivered went to the treasury and storehouse.',
    (select name from public.characters where id = m.character_id), (select name from public.city_facilities where id = p_fac), s.name));
end $$;

-- Hiring and inviting trainers is unchanged; buildings now go through a project.
create or replace function public.city_add_facility(p_id bigint, p_fac text, p_invite boolean default false) returns text
language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('officer'); c public.characters; s public.settlements;
  f public.city_facilities; e public.land_economy; spot text;
begin
  select * into f from public.city_facilities where id = p_fac;
  if f.id is null then raise exception 'Unknown building'; end if;
  if not f.leader then return public.city_build_start(p_id, p_fac); end if;
  select * into c from public.characters where id = m.character_id;
  select * into s from public.settlements where id = p_id and type = 'city' for update;
  if s.id is null or s.zone is null then raise exception 'No such city'; end if;
  if s.guild_id <> m.guild_id then raise exception 'That is not your guild''s city'; end if;
  if c.location is distinct from s.zone then raise exception 'Go to % to oversee the work', s.name; end if;
  if exists (select 1 from public.battles where settlement_id = s.id and status = 'active') then raise exception 'Raiders are at the gate'; end if;
  spot := 'c' || s.id || '_' || f.id;
  if exists (select 1 from public.city_spots where id = spot) then raise exception '% already has a %', s.name, lower(f.name); end if;
  e := public.economy_tick(s.region);
  if p_invite then
    if e.population < f.inv_pop or e.stability < f.inv_stab then
      raise exception 'The % will only come when the land has % people and % stability (now % and %)',
        lower(f.name), f.inv_pop, f.inv_stab, round(e.population), round(e.stability);
    end if;
  else
    if (select treasury from public.guilds where id = s.guild_id for update) < f.cost then
      raise exception 'The treasury needs % gold for that', f.cost;
    end if;
    update public.guilds set treasury = treasury - f.cost where id = s.guild_id;
  end if;
  insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort)
    values (spot, s.zone, f.name, f.kind, f.npc, f.area, f.x, f.y, f.blurb, f.sort);
  perform public.guild_note(s.guild_id, case
    when p_invite then format('%s invited a %s to %s. They came gladly.', c.name, lower(f.name), s.name)
    else format('%s hired a %s for %s for %s gold.', c.name, lower(f.name), s.name, f.cost) end);
  return spot;
end $$;

-- What a guild city has, what is going up, and what could be built.
create or replace function public.city_works(p_id bigint) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.settlements; e public.land_economy; me uuid := (select id from public.characters where user_id = auth.uid() limit 1);
begin
  perform public.city_builds_settle();
  select * into s from public.settlements where id = p_id and type = 'city';
  if s.id is null or s.zone is null then raise exception 'No such city'; end if;
  e := public.economy_tick(s.region);
  return jsonb_build_object(
    'population', round(e.population), 'stability', round(e.stability),
    'treasury', (select treasury from public.guilds where id = s.guild_id),
    'max_builds', public.city_build_max(),
    'facilities', coalesce((select jsonb_agg(jsonb_build_object(
        'id', f.id, 'name', f.name, 'kind', f.kind, 'npc', f.npc, 'area', f.area, 'blurb', f.blurb, 'leader', f.leader,
        'cost', f.cost, 'res', f.res, 'inv_pop', f.inv_pop, 'inv_stab', f.inv_stab, 'build_secs', f.build_secs,
        'needs', f.needs, 'needs_ok', f.needs is null or exists (select 1 from public.city_spots cs where cs.id = 'c' || s.id || '_' || f.needs),
        'built', exists (select 1 from public.city_spots cs where cs.id = 'c' || s.id || '_' || f.id),
        'invite_ok', f.leader and e.population >= f.inv_pop and e.stability >= f.inv_stab,
        'build', (select jsonb_build_object('paid', b.paid, 'gold_paid', b.gold_paid, 'started_at', b.started_at, 'ends_at', b.ends_at,
                    'left', public.city_build_left(b), 'by', (select name from public.characters where id = b.started_by))
                    from public.city_builds b where b.settlement_id = s.id and b.facility = f.id),
        'have', (select coalesce(jsonb_object_agg(r.key, coalesce(g.qty, 0)), '{}') from jsonb_each(f.res) r
                   left join public.guild_resources g on g.guild_id = s.guild_id and g.resource_id = r.key),
        'mine', (select coalesce(jsonb_object_agg(r.key, coalesce(cr.qty, 0)), '{}') from jsonb_each(f.res) r
                   left join public.character_resources cr on cr.character_id = me and cr.resource_id = r.key)
      ) order by f.sort) from public.city_facilities f), '[]'));
end $$;

revoke all on function public.city_build_finish(public.city_builds) from public, anon, authenticated;
revoke all on function public.city_builds_settle() from public, anon, authenticated;
revoke all on function public.city_build_left(public.city_builds) from public, anon, authenticated;
grant execute on function public.city_build_start(bigint, text) to authenticated;
grant execute on function public.city_build_give(bigint, text, text, bigint, text) to authenticated;
grant execute on function public.city_build_cancel(bigint, text) to authenticated;
grant execute on function public.city_works(bigint) to authenticated;
grant execute on function public.city_add_facility(bigint, text, boolean) to authenticated;
grant execute on function public.city_build_max() to authenticated;

-- ---------------------------------------------------------------------------
-- 4. A Junk Dealer in every city, each with his own shelves
-- ---------------------------------------------------------------------------
alter table public.junk_stock add column if not exists city text not null default 'hearthmoor';
do $$
begin
  if exists (select 1 from pg_constraint where conname = 'junk_stock_pkey'
              and pg_get_constraintdef(oid) = 'PRIMARY KEY (hour, slot)') then
    alter table public.junk_stock drop constraint junk_stock_pkey;
    alter table public.junk_stock add constraint junk_stock_pkey primary key (city, hour, slot);
  end if;
end $$;

-- The city a hero's Junk Dealer is in: where they stand, or Hearthmoor.
create or replace function public.junk_city(cid uuid) returns text
language sql stable security definer set search_path = public as $$
  select coalesce((select z.id from public.characters c join public.zones z on z.id = c.location and z.city where c.id = cid), 'hearthmoor')
$$;

-- Fill one city's shelves for this hour. A guild city's dealer leans towards his land's level.
create or replace function public.junk_refresh(p_city text) returns bigint
language plpgsql security definer set search_path = public as $$
declare h bigint := public.junk_hour(); r record; t public.item_templates; s int := 0; q int;
  lv int := coalesce((select g.min_level from public.zones z join public.regions g on g.id = z.region where z.id = p_city), 1);
  home boolean := p_city = 'hearthmoor';
begin
  if exists (select 1 from public.junk_stock where city = p_city and hour = h) then return h; end if;
  perform pg_advisory_xact_lock(81726354, hashtext(p_city));
  if exists (select 1 from public.junk_stock where city = p_city and hour = h) then return h; end if;
  delete from public.junk_stock where city = p_city and hour < h and (bidder is null or settled);
  for t in select x.* from public.item_templates x where x.id like 'junk\_%' order by random() limit 3 loop
    s := s + 1;
    insert into public.junk_stock (city, hour, slot, kind, ref, qty, stock, price)
    values (p_city, h, s, 'oddity', t.id, 1, 1, public.junk_start_bid(public.junk_item_price('oddity', t), t.min_level));
  end loop;
  for t in (select x.* from public.item_templates x
             where x.rarity in ('uncommon', 'rare', 'epic', 'legendary') and x.slot not in ('tome', 'tool', 'mount', 'arrows')
               and x.id not like 'junk\_%' and x.id not like 'craft\_%' and x.id not in (select item_id from public.shop_stock)
             order by case when home then random() else abs(x.min_level - lv) + random() * 12 end limit 1)
           union all
           (select x.* from public.item_templates x
             where (x.rarity in ('epic', 'legendary', 'mythical') or x.min_level >= 25)
               and x.rarity <> 'trash' and x.slot not in ('tome', 'tool', 'mount', 'arrows')
               and x.id not like 'junk\_%' and x.id not like 'craft\_%' and x.id not in (select item_id from public.shop_stock)
             order by case when home then random() else abs(x.min_level - lv - 6) + random() * 16 end limit 1) loop
    s := s + 1;
    insert into public.junk_stock (city, hour, slot, kind, ref, qty, stock, price)
    values (p_city, h, s, 'find', t.id, 1, 1, public.junk_start_bid(public.junk_item_price('find', t), t.min_level));
  end loop;
  for t in select x.* from public.item_templates x
            where x.id in (select out_id from public.recipes where out_kind = 'item' and kind in ('weapon', 'armor', 'gear', 'jewelry'))
            order by case when home then random() else abs(x.min_level - lv) + random() * 12 end limit 1 loop
    s := s + 1;
    insert into public.junk_stock (city, hour, slot, kind, ref, qty, stock, price)
    values (p_city, h, s, 'crafted', t.id, 1, 1, public.junk_start_bid(public.junk_item_price('find', t), t.min_level));
  end loop;
  for t in select x.* from public.item_templates x where x.slot = 'tool' and coalesce(x.tool_tier, 1) >= 2 order by random() limit 1 loop
    s := s + 1;
    insert into public.junk_stock (city, hour, slot, kind, ref, qty, stock, price)
    values (p_city, h, s, 'tool', t.id, 1, 1, public.junk_start_bid(public.junk_item_price('find', t), t.min_level));
  end loop;
  for r in select id, price, min_level, brewed_only from public.consumables order by random() * (case when brewed_only then 0.5 else 1 end) limit 1 loop
    s := s + 1; q := 2 + floor(random() * 4)::int;
    insert into public.junk_stock (city, hour, slot, kind, ref, qty, stock, price)
    values (p_city, h, s, 'consumable', r.id, q, 1,
            public.junk_start_bid(r.price * q * 0.9 * (case when r.brewed_only then 1.75 else 1 end), r.min_level));
  end loop;
  for r in select id, value, tier from public.resources
            order by case when home then random() else abs(tier - (1 + lv / 6)) + random() * 3 end limit 1 loop
    s := s + 1; q := 3 + floor(random() * 8)::int;
    insert into public.junk_stock (city, hour, slot, kind, ref, qty, stock, price)
    values (p_city, h, s, 'resource', r.id, q, 1, public.junk_start_bid(r.value * q * 2, (r.tier - 1) * 5));
  end loop;
  return h;
end $$;

create or replace function public.junk_refresh() returns bigint
language sql security definer set search_path = public as $$ select public.junk_refresh('hearthmoor') $$;

create or replace function public.junk_state() returns jsonb
language plpgsql security definer set search_path = public as $$
declare me uuid := (select id from public.characters where user_id = auth.uid() limit 1);
  cty text := public.junk_city(me); h bigint := public.junk_refresh(cty);
begin
  perform public.junk_settle();
  return jsonb_build_object(
    'next_at', to_timestamp((h + 1) * 3600),
    'auction', true,
    'city', cty, 'city_name', (select name from public.zones where id = cty),
    'stock', coalesce((select jsonb_agg(jsonb_build_object(
        'hour', s.hour, 'slot', s.slot, 'kind', s.kind, 'ref', s.ref, 'qty', s.qty, 'price', s.price,
        'bid', s.bid, 'bids', s.bids, 'ends_at', s.ends_at, 'min_bid', public.junk_min_bid(s),
        'top', (select name from public.characters where id = s.bidder), 'mine', s.bidder = me,
        'name', coalesce(t.name, k.name, r.name),
        'item', case when t.id is not null then to_jsonb(t) end,
        'flavor', coalesce(t.flavor, k.flavor)) order by s.hour, s.slot)
      from public.junk_stock s
      left join public.item_templates t on s.kind in ('oddity', 'find', 'crafted', 'tool') and t.id = s.ref
      left join public.consumables k on s.kind = 'consumable' and k.id = s.ref
      left join public.resources r on s.kind = 'resource' and r.id = s.ref
     where s.city = cty and not s.settled and (s.hour = h or (s.bidder is not null and s.ends_at > now()))), '[]'::jsonb));
end $$;

create or replace function public.junk_bid(p_hour bigint, p_slot integer, p_amount integer) returns text
language plpgsql security definer set search_path = public as $$
declare
  c public.characters := public.city_require('junk');
  cty text := public.junk_city(c.id);
  h bigint := public.junk_refresh(cty);
  s public.junk_stock;
  need int; nm text; town text := (select name from public.zones where id = cty);
begin
  perform public.junk_settle();
  select * into s from public.junk_stock where city = cty and hour = p_hour and slot = p_slot for update;
  if s.slot is null or s.settled then raise exception 'That lot is gone'; end if;
  if s.bidder is null and s.hour <> h then raise exception 'That lot is gone. He gets new junk at the top of the hour'; end if;
  if s.bidder is not null and s.ends_at <= now() then raise exception 'Too late: that lot is sold'; end if;
  if s.bidder = c.id then raise exception 'You already hold the top bid'; end if;
  need := public.junk_min_bid(s);
  if p_amount is null or p_amount < need then raise exception 'The bid must be at least % gold', need; end if;
  if c.gold < p_amount then raise exception 'You have only % gold', c.gold; end if;
  if s.kind in ('oddity', 'find', 'crafted', 'tool') and public.bag_used(c.id) + 1 > public.bag_capacity(c.id) then
    raise exception 'Your bag is full. Make room before you bid';
  end if;
  if s.kind = 'resource' and public.res_used(c.id) + s.qty > public.res_cap(c.id) then
    raise exception 'Your Resource Bag has no room for that';
  end if;
  nm := public.junk_lot_name(s);
  if s.bidder is not null then
    update public.characters set gold = least(2147483647, gold::bigint + s.bid)::int where id = s.bidder;
    perform public.write_log(s.bidder, 'loot',
      format('%s outbid you on %s at the Junk Dealer in %s. Your %s gold is back.', c.name, nm, town, s.bid));
  end if;
  update public.characters set gold = gold - p_amount where id = c.id;
  update public.junk_stock set bid = p_amount, bidder = c.id, bid_at = now(), ends_at = now() + interval '5 minutes', bids = bids + 1
   where city = s.city and hour = s.hour and slot = s.slot;
  perform public.write_log(c.id, 'loot', format('You bid %s gold on %s at the Junk Dealer in %s.', p_amount, nm, town));
  return nm;
end $$;

create or replace function public.junk_settle() returns integer
language plpgsql security definer set search_path = public as $$
declare s public.junk_stock; iid bigint; n int := 0;
begin
  for s in select * from public.junk_stock
            where bidder is not null and not settled and ends_at <= now()
            order by ends_at for update skip locked loop
    if s.kind in ('oddity', 'find', 'crafted', 'tool') then
      iid := public.roll_item(s.bidder, s.ref);
      if iid is not null and s.kind in ('oddity', 'find') and random() < (case when s.kind = 'oddity' then 0.35 else 0.25 end) then
        perform public.curse_item(iid);
      end if;
    elsif s.kind = 'consumable' then
      insert into public.character_consumables (character_id, consumable_id, qty) values (s.bidder, s.ref, s.qty)
      on conflict (character_id, consumable_id) do update set qty = public.character_consumables.qty + excluded.qty;
    else
      perform public.res_add(s.bidder, s.ref, s.qty);
    end if;
    update public.junk_stock set settled = true where city = s.city and hour = s.hour and slot = s.slot;
    perform public.write_log(s.bidder, 'loot',
      format('You win %s at the Junk Dealer''s auction in %s for %s gold.', public.junk_lot_name(s),
        coalesce((select name from public.zones where id = s.city), 'Hearthmoor'), s.bid));
    n := n + 1;
  end loop;
  return n;
end $$;

-- A city that is lost or torn down takes its dealer's unsold shelves with it.
create or replace function public.junk_on_spot_delete() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if old.kind = 'junk' then
    delete from public.junk_stock where city = old.city and (bidder is null or settled);
  end if;
  return old;
end $$;
drop trigger if exists junk_on_spot_delete on public.city_spots;
create trigger junk_on_spot_delete after delete on public.city_spots
  for each row execute function public.junk_on_spot_delete();

revoke all on function public.junk_refresh(text) from public, anon, authenticated;
revoke all on function public.junk_city(uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 5. Walk routes inside a land
-- ---------------------------------------------------------------------------
alter table public.characters add column if not exists walk_route text[] not null default '{}';

-- Seconds for one walk between two places next to each other, for this hero.
create or replace function public.walk_leg_secs(cid uuid, p_from text, p_to text) returns int
language sql stable security definer set search_path = public as $$
  select greatest(10, p.seconds * (1 - least(0.40, public.perk_bonus(cid, 'hunt_speed'))) * (1 - public.mount_speed(cid)))::int
    from public.zone_paths p where (p.a = p_from and p.b = p_to) or (p.b = p_from and p.a = p_to)
   order by p.seconds limit 1
$$;

-- Start the next stop of a planned walk from time t (offline replays pass the arrival time).
create or replace function public.walk_next(cid uuid, t timestamptz) returns boolean
language plpgsql security definer set search_path = public as $$
declare c public.characters; nxt text; secs int;
begin
  select * into c from public.characters where id = cid for update;
  if cardinality(c.walk_route) = 0 then return false; end if;
  nxt := c.walk_route[1];
  secs := public.walk_leg_secs(c.id, c.location, nxt);
  if c.action is not null or c.auto_monster is not null or public.hp_at(c.id, t) <= 0 or secs is null
     or (select region from public.zones where id = nxt) is distinct from (select region from public.zones where id = c.location) then
    update public.characters set walk_route = '{}' where id = c.id;
    if secs is null or public.hp_at(c.id, t) <= 0 then
      perform public.write_log(c.id, 'info', 'Your planned walk ends here.');
    end if;
    return false;
  end if;
  update public.characters
     set action = 'travel', action_zone = nxt, action_started_at = t, action_ends_at = t + make_interval(secs => secs),
         walk_route = c.walk_route[2:]
   where id = c.id;
  return true;
end $$;

-- Walk a planned list of places inside your land, one after another, without stopping at each.
create or replace function public.plan_walk(p_zones text[]) returns timestamptz
language plpgsql security definer set search_path = public as $$
declare c public.characters; cur text; nxt text; reg text; total int := 0; secs int;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if coalesce(cardinality(p_zones), 0) = 0 then raise exception 'Pick where to go'; end if;
  if cardinality(p_zones) > 40 then raise exception 'That route is too long'; end if;
  perform public.city_settle(c.id);
  select * into c from public.characters where id = c.id;
  if c.auto_monster is not null then raise exception 'Stop auto-combat first'; end if;
  if c.action = 'walk' then raise exception 'You are still walking through the city'; end if;
  if c.action is not null then raise exception '%', public.busy_why(c); end if;
  cur := c.location;
  select region into reg from public.zones where id = cur;
  foreach nxt in array p_zones loop
    if nxt = cur then raise exception 'The route visits the same place twice in a row'; end if;
    if (select region from public.zones where id = nxt) is distinct from reg then
      raise exception 'A walk stays inside the land; use the roads to reach %', coalesce((select name from public.zones where id = nxt), nxt);
    end if;
    secs := public.walk_leg_secs(c.id, cur, nxt);
    if secs is null then
      raise exception 'The route breaks at %: no path leads there from %',
        coalesce((select name from public.zones where id = nxt), nxt), (select name from public.zones where id = cur);
    end if;
    total := total + secs;
    cur := nxt;
  end loop;
  update public.characters set walk_route = p_zones where id = c.id;
  perform public.walk_next(c.id, now());
  if cardinality(p_zones) > 1 then
    perform public.write_log(c.id, 'info', format('You set off: %s (about %s min).',
      (select string_agg(z.name, ' → ' order by o) from unnest(p_zones) with ordinality u(id, o) join public.zones z on z.id = u.id),
      greatest(1, round(total / 60.0))));
  end if;
  return now() + make_interval(secs => total);
end $$;

-- Stop after the place you are walking to now.
create or replace function public.stop_walk() returns void
language sql security definer set search_path = public as $$
  update public.characters set walk_route = '{}' where user_id = auth.uid()
$$;

revoke all on function public.walk_next(uuid, timestamptz) from public, anon, authenticated;
revoke all on function public.walk_leg_secs(uuid, text, text) from public, anon, authenticated;
grant execute on function public.plan_walk(text[]) to authenticated;
grant execute on function public.stop_walk() to authenticated;

-- Arriving starts the next stop at once (offline too); after a fight at a stop the walk goes on.
select pg_temp.patch((select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                       where n.nspname = 'public' and p.proname = 'sync_core_v0166'),
'        update public.characters set route = c.route[2:] where id = c.id;
      end if;',
'        update public.characters set route = c.route[2:] where id = c.id;
      end if;
      -- v0170: the next stop of a planned walk inside the land.
      if amb is null and cardinality(c.route) = 0 and cardinality(c.walk_route) > 0 then
        perform public.walk_next(c.id, t);
      end if;');
select pg_temp.patch((select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                       where n.nspname = 'public' and p.proname = 'sync_core_v0166'),
'        update public.characters set action = null, action_zone = null where id = c.id;
      end if;',
'        update public.characters set action = null, action_zone = null where id = c.id;
        if cardinality(c.walk_route) > 0 then perform public.walk_next(c.id, now()); end if;   /* v0170 */
      end if;');

-- Turning back ends the planned walk too.
create or replace function public.cancel_travel() returns void
language sql security definer set search_path = public as $$
  update public.characters set action = null, action_zone = null, action_ends_at = null, action_started_at = null,
         route = '{}', walk_route = '{}', road_ambush_at = null, road_ambush_monster = null, road_from = null, travel_left = null
   where user_id = auth.uid() and action = 'travel'
$$;


-- ---------------------------------------------------------------------------
-- 6. Admin: build progress per city, finish/cancel/start, building costs, per-city Junk Dealer
-- ---------------------------------------------------------------------------
select pg_temp.patch('public.admin_guild(uuid)'::regprocedure,
'                     where exists (select 1 from public.city_spots cs where cs.id = ''c'' || s.id || ''_'' || f.id)) end)',
'                     where exists (select 1 from public.city_spots cs where cs.id = ''c'' || s.id || ''_'' || f.id)) end,
                   ''builds'', case when s.type = ''city'' then (select coalesce(json_agg(json_build_object(''facility'', b.facility,
                      ''name'', f.name, ''left'', public.city_build_left(b), ''ends_at'', b.ends_at, ''started_at'', b.started_at) order by b.started_at), ''[]'')
                      from public.city_builds b join public.city_facilities f on f.id = b.facility where b.settlement_id = s.id) end,
                   ''zone'', s.zone)');

-- Adding a building by hand also clears a project for it.
select pg_temp.patch('public.admin_city_facility(bigint,text,boolean)'::regprocedure,
'    on conflict (id) do nothing;
  else',
'    on conflict (id) do nothing;
    delete from public.city_builds where settlement_id = s.id and facility = f.id;   /* v0170 */
  else');

-- start: open a project; finish: raise it now (whatever is missing is waived); deliver: mark everything delivered
-- (the build timer starts); cancel: call it off and refund what was delivered.
create or replace function public.admin_city_build(p_id bigint, p_fac text, p_op text) returns void
language plpgsql security definer set search_path = public as $$
declare who text := public.admin_check(); s public.settlements; f public.city_facilities; b public.city_builds; r record;
begin
  select * into s from public.settlements where id = p_id and type = 'city';
  if s.id is null or s.zone is null then raise exception 'No such city'; end if;
  select * into f from public.city_facilities where id = p_fac;
  if f.id is null then raise exception 'Unknown building'; end if;
  select * into b from public.city_builds where settlement_id = s.id and facility = f.id for update;
  if p_op = 'start' then
    if exists (select 1 from public.city_spots where id = 'c' || s.id || '_' || f.id) then raise exception 'Already built'; end if;
    insert into public.city_builds (settlement_id, facility) values (s.id, f.id) on conflict do nothing;
  elsif b.facility is null then
    raise exception 'Nothing is being built there';
  elsif p_op = 'finish' then
    perform public.city_build_finish(b);
  elsif p_op = 'deliver' then
    update public.city_builds set gold_paid = f.cost, paid = f.res, ends_at = coalesce(ends_at, now() + make_interval(secs => f.build_secs))
     where settlement_id = s.id and facility = f.id;
  elsif p_op = 'cancel' then
    update public.guilds set treasury = treasury + b.gold_paid where id = s.guild_id;
    for r in select key, value::bigint as q from jsonb_each_text(b.paid) loop
      if r.q > 0 then perform public.guild_res_add(s.guild_id, r.key, r.q); end if;
    end loop;
    delete from public.city_builds where settlement_id = s.id and facility = f.id;
  else
    raise exception 'Unknown step';
  end if;
  perform public.admin_note_world(who, s.name, 'city', format('%s: %s', p_op, f.name));
end $$;

-- Edit what a building costs and how long it takes.
create or replace function public.admin_facility_cost(p_fac text, p_cost bigint, p_res jsonb, p_secs int) returns void
language plpgsql security definer set search_path = public as $$
declare who text := public.admin_check(); k text;
begin
  if p_cost is null or p_cost < 0 or p_secs is null or p_secs < 0 then raise exception 'Numbers must be 0 or more'; end if;
  for k in select jsonb_object_keys(coalesce(p_res, '{}'::jsonb)) loop
    if not exists (select 1 from public.resources where id = k) then raise exception 'Unknown resource %', k; end if;
  end loop;
  update public.city_facilities set cost = p_cost, res = coalesce(p_res, '{}'::jsonb), build_secs = p_secs where id = p_fac;
  if not found then raise exception 'Unknown building'; end if;
  perform public.admin_note_world(who, p_fac, 'city', format('building cost set to %s gold, %s, %s s', p_cost, coalesce(p_res, '{}'::jsonb), p_secs));
end $$;

-- Every city with a Junk Dealer, and its shelves this hour.
create or replace function public.admin_junk_cities() returns jsonb
language plpgsql security definer set search_path = public as $$
declare who text := public.admin_check(); h bigint := public.junk_hour();
begin
  return coalesce((select jsonb_agg(jsonb_build_object('city', cs.city, 'name', z.name,
      'lots', (select count(*) from public.junk_stock j where j.city = cs.city and j.hour = h),
      'bids', (select count(*) from public.junk_stock j where j.city = cs.city and j.bidder is not null and not j.settled)) order by z.name)
    from public.city_spots cs join public.zones z on z.id = cs.city where cs.kind = 'junk'), '[]'::jsonb);
end $$;

-- Throw out one city's unbid lots for this hour and fill the shelves again.
create or replace function public.admin_junk_restock(p_city text) returns int
language plpgsql security definer set search_path = public as $$
declare who text := public.admin_check(); h bigint := public.junk_hour(); n int;
begin
  if not exists (select 1 from public.city_spots where city = p_city and kind = 'junk') then raise exception 'That city has no Junk Dealer'; end if;
  delete from public.junk_stock where city = p_city and hour = h and bidder is null;
  -- Lots with bids keep their slot numbers; the refill is placed after them.
  if exists (select 1 from public.junk_stock where city = p_city and hour = h) then
    update public.junk_stock set hour = h - 1, slot = slot + 1000 where city = p_city and hour = h;
  end if;
  perform public.junk_refresh(p_city);
  select count(*) into n from public.junk_stock where city = p_city and hour = h;
  perform public.admin_note_world(who, (select name from public.zones where id = p_city), 'junk', 'restocked the Junk Dealer');
  return n;
end $$;

revoke all on function public.admin_city_build(bigint, text, text) from public, anon;
revoke all on function public.admin_facility_cost(text, bigint, jsonb, int) from public, anon;
revoke all on function public.admin_junk_cities() from public, anon;
revoke all on function public.admin_junk_restock(text) from public, anon;
grant execute on function public.admin_city_build(bigint, text, text) to authenticated;
grant execute on function public.admin_facility_cost(text, bigint, jsonb, int) to authenticated;
grant execute on function public.admin_junk_cities() to authenticated;
grant execute on function public.admin_junk_restock(text) to authenticated;

-- ---------------------------------------------------------------------------
-- Cron: finish buildings every minute
-- ---------------------------------------------------------------------------
do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(jobid) from cron.job where jobname = 'tv-city-build';
    perform cron.schedule('tv-city-build', '* * * * *', 'select public.city_builds_settle()');
  end if;
end $$;

insert into public.migration_flags (id) values ('v0170_city_building') on conflict do nothing;
