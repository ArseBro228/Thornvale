-- v0.7.1: settlement economy (Arsen's ask, stage 5 of the second big update). All numbers are guesses to tune.
--
-- Lands held by a guild now have an economy:
-- * POPULATION lives in camps, villages, castles and cities (their housing). People eat FOOD
--   (0.5 an hour each), grown by farms and gardens and stored in the land's granary. Fed people move in
--   (up to the housing); hungry people leave.
-- * WORKERS: farms, mines, sawmills and gardens need hands. If the land has fewer people than jobs,
--   everything there works slower (efficiency = people / jobs, at most 100%).
-- * STABILITY (0-100): 50 to start, +20 when everyone is fed, -30 when they starve, gardens and cities
--   add to it, heavy city taxes and fresh raids take from it. Output and taxes x (0.5 + stability/100).
-- * Every resident pays 0.6 gold an hour in land taxes, into the stash of the building they live in.
--   A small land with a village, a farm and a mine is worth holding on its own.
-- * MINES no longer make gold: they dig ore (and some gems) of the land's tier for the GUILD STOREHOUSE.
--   SAWMILLS cut logs, GARDENS grow herbs. Bring the goods home with Collect, like gold.
--   Officers hand goods from the storehouse to members' Resource Bags; any member can give to it.
-- * NO MAXIMUM LEVEL: each level costs more than the last (cost x level x 1.2^(level-1)).
-- * Each building also has its own IMPROVEMENTS (two per type, no maximum), e.g. Irrigation and Granary
--   on a farm, Deeper shafts and Ore carts on a mine.
-- * DEFENCE: CASTLES raise the HP of the land's garrison (raid guards and the siege garrison).
--   ARCHER TOWERS (were Watchtowers) raise the garrison's damage (raid guards, and the walls striking
--   back at besiegers).
-- * CITIES: one per land, the economic hub. A city is a real town with a gate, shops, an apothecary,
--   a smithy, an auction house and a workshop. Its guild sets its policies: a toll on the land's roads,
--   taxes on shop purchases, auction purchases and crafting, a share for the governor, and whether
--   outsiders may trade there. Guild members never pay. Taxes fill the city treasury (its stash), which
--   Collect brings home: the governor's share to the governor, the rest to the guild treasury.

-- ---------------------------------------------------------------------------
-- Schema
-- ---------------------------------------------------------------------------

alter table public.settlement_types
  add column housing int not null default 0,
  add column workers int not null default 0,
  add column food_hour numeric not null default 0,
  add column res_kind text,
  add column res_hour numeric not null default 0,
  add column stability int not null default 0,
  add column tower_dmg numeric not null default 0,
  add column tracks jsonb not null default '{}'::jsonb;

update public.settlement_types set
  gold_hour = 40, stash_cap = 960, housing = 15, workers = 0,
  blurb = 'Tents, a fire pit and a lookout. Cheap to raise: hunters bring in coin and a few settlers live here.',
  tracks = '{"hunters": {"name": "Hunters", "eff": "gold", "per": 0.25, "blurb": "+25% gold an hour"},
             "palisade": {"name": "Palisade", "eff": "guard", "per": 0.15, "blurb": "+15% to its guards"}}'
 where id = 'camp';
update public.settlement_types set
  gold_hour = 0, stash_cap = 0, housing = 0, workers = 12, res_kind = 'ore', res_hour = 14, cost = 5000,
  blurb = 'Pick and lamp in the hillside. Digs ore (and now and then a gem) of the land''s tier for the guild storehouse.',
  tracks = '{"shafts": {"name": "Deeper shafts", "eff": "out", "per": 0.20, "blurb": "+20% ore"},
             "carts": {"name": "Ore carts", "eff": "store", "per": 0.50, "blurb": "+50% storage"}}'
 where id = 'mine';
update public.settlement_types set
  gold_hour = 30, stash_cap = 1500, housing = 60, workers = 0, stability = 5, max_per_land = 2,
  blurb = 'Houses, a well and a chapel. Home to 60 settlers who pay land taxes and work your farms, mines and mills.',
  tracks = '{"houses": {"name": "More houses", "eff": "housing", "per": 0.25, "blurb": "+25% housing"},
             "market": {"name": "Village market", "eff": "tax", "per": 0.20, "blurb": "+20% land taxes"}}'
 where id = 'village';
update public.settlement_types set
  name = 'Archer Tower', icon = '🏹', garrison_pct = 0, tower_dmg = 0.20, cost = 4000, max_soldiers = 4,
  blurb = 'A strategic point. Archers on the tower: the land''s garrison deals 20% more damage, to raiders and to besiegers alike.',
  tracks = '{"bows": {"name": "Longbows", "eff": "tower", "per": 0.10, "blurb": "+10% garrison damage"},
             "barracks": {"name": "Barracks", "eff": "soldiers", "per": 2, "blurb": "+2 soldiers"}}'
 where id = 'watchtower';
update public.settlement_types set
  garrison_pct = 0.35, housing = 10, cost = 15000,
  blurb = 'A strategic point with stone walls. The land''s garrison has 35% more HP, against raiders and in sieges, and it holds the biggest garrison.',
  tracks = '{"walls": {"name": "Thicker walls", "eff": "castle", "per": 0.15, "blurb": "+15% garrison HP"},
             "barracks": {"name": "Barracks", "eff": "soldiers", "per": 2, "blurb": "+2 soldiers"}}'
 where id = 'castle';

insert into public.settlement_types (id, name, icon, kind, blurb, cost, gold_hour, stash_cap, guard_mult, max_soldiers,
  garrison_pct, max_per_land, sort, housing, workers, food_hour, res_kind, res_hour, stability, tower_dmg, tracks) values
('farm', 'Farm', '🌾', 'settlement',
 'Fields and a barn. Grows food for the land''s people (40 an hour); without food they leave.',
 3000, 0, 0, 0.5, 2, 0, 3, 6, 5, 8, 40, null, 0, 0, 0,
 '{"irrigation": {"name": "Irrigation", "eff": "out", "per": 0.20, "blurb": "+20% food"},
   "granary": {"name": "Granary", "eff": "granary", "per": 0.50, "blurb": "+50% food storage in the land"}}'),
('sawmill', 'Sawmill', '🪚', 'settlement',
 'A water wheel and a saw pit. Cuts logs of the land''s tier for the guild storehouse.',
 4000, 0, 0, 0.5, 3, 0, 2, 7, 0, 10, 0, 'wood', 14, 0, 0,
 '{"saws": {"name": "Better saws", "eff": "out", "per": 0.20, "blurb": "+20% logs"},
   "yard": {"name": "Lumber yard", "eff": "store", "per": 0.50, "blurb": "+50% storage"}}'),
('garden', 'Garden', '🌷', 'settlement',
 'Herb beds, fruit trees and a fountain. Grows herbs for the storehouse and a little food, and the people like it there (+5 stability).',
 2500, 0, 0, 0.5, 2, 0, 2, 8, 0, 6, 10, 'herb', 10, 5, 0,
 '{"beds": {"name": "Herb beds", "eff": "out", "per": 0.20, "blurb": "+20% herbs and food"},
   "fountains": {"name": "Fountains", "eff": "stab", "per": 3, "blurb": "+3 stability"}}'),
('city', 'City', '🏙', 'settlement',
 'A walled town and the land''s economic hub: shops, an apothecary, a smithy, an auction house and a workshop that anyone can visit. Its guild sets tolls and taxes. Houses 120 people.',
 25000, 0, 0, 1.0, 8, 0, 1, 9, 120, 0, 0, null, 0, 5, 0,
 '{"hall": {"name": "Guild hall", "eff": "tax", "per": 0.15, "blurb": "+15% land taxes"},
   "walls": {"name": "City walls", "eff": "guard", "per": 0.20, "blurb": "+20% to its guards"}}');

create or replace function public.settlement_max() returns int language sql immutable as $$ select 8 $$;
-- No maximum level any more.
create or replace function public.settlement_level_max() returns int language sql immutable as $$ select 1000000 $$;
create or replace function public.settlement_upgrade_cost(s public.settlements) returns bigint
language sql stable security definer set search_path = public as $$
  select least(4e18, t.cost::numeric * s.level * power(1.2, least(s.level - 1, 200)))::bigint
    from public.settlement_types t where t.id = s.type
$$;

alter table public.settlements
  add column upgrades jsonb not null default '{}'::jsonb,
  add column res_stash jsonb not null default '{}'::jsonb,
  add column policy jsonb,
  add column governor uuid references public.characters(id) on delete set null;
alter table public.settlements drop constraint if exists settlements_level_check;
alter table public.settlements add constraint settlements_level_check check (level >= 1);

create table public.land_economy (
  region     text primary key references public.regions(id) on delete cascade,
  population numeric not null default 10,
  food       numeric not null default 200,
  stability  numeric not null default 50,
  updated_at timestamptz not null default now()
);
alter table public.land_economy enable row level security;
create policy "land economy is public" on public.land_economy for select using (true);
grant select on public.land_economy to anon, authenticated;

create table public.guild_resources (
  guild_id    uuid not null references public.guilds(id) on delete cascade,
  resource_id text not null references public.resources(id),
  qty         bigint not null default 0 check (qty >= 0),
  primary key (guild_id, resource_id)
);
alter table public.guild_resources enable row level security;
create policy "guild storehouse is public" on public.guild_resources for select using (true);
grant select on public.guild_resources to anon, authenticated;

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------

-- Level of one improvement on a building.
create or replace function public.stl_track(s public.settlements, k text) returns int
language sql immutable as $$ select coalesce((s.upgrades ->> k)::int, 0) $$;

-- Sum of an improvement effect on a building (e.g. 'out' = +20% per level of its output track).
create or replace function public.stl_eff(s public.settlements, t public.settlement_types, e text) returns numeric
language sql immutable as $$
  select coalesce(sum((v ->> 'per')::numeric * public.stl_track(s, k)), 0)
    from jsonb_each(t.tracks) as x(k, v) where v ->> 'eff' = e
$$;

create or replace function public.stl_active(s public.settlements) returns boolean
language sql stable as $$ select s.rest_until is null or s.rest_until < now() $$;

-- What a building gives at its level and improvements.
create or replace function public.stl_numbers(s public.settlements) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'housing', floor(t.housing * public.settlement_mult(s.level) * (1 + public.stl_eff(s, t, 'housing'))),
    'workers', t.workers * s.level,
    'food', round(t.food_hour * public.settlement_mult(s.level) * (1 + public.stl_eff(s, t, 'out')), 1),
    'res', round(t.res_hour * public.settlement_mult(s.level) * (1 + public.stl_eff(s, t, 'out')), 1),
    'res_cap', floor(t.res_hour * 24 * public.settlement_mult(s.level) * (1 + public.stl_eff(s, t, 'store'))),
    'granary', t.food_hour * 24 * public.settlement_mult(s.level) * public.stl_eff(s, t, 'granary'),
    'stability', t.stability + public.stl_eff(s, t, 'stab'),
    'tax', public.stl_eff(s, t, 'tax'),
    'castle', case when t.garrison_pct > 0 then t.garrison_pct * (1 + 0.25 * (s.level - 1)) + public.stl_eff(s, t, 'castle') else 0 end,
    'tower', case when t.tower_dmg > 0 then t.tower_dmg * (1 + 0.25 * (s.level - 1)) + public.stl_eff(s, t, 'tower') else 0 end)
    from public.settlement_types t where t.id = s.type
$$;

-- Garrisons are much stronger: each soldier adds 0.6x to the guards (was 0.25x).
create or replace function public.soldier_power() returns numeric language sql immutable as $$ select 0.6 $$;
create or replace function public.settlement_soldiers_max(s public.settlements) returns int
language sql stable security definer set search_path = public as $$
  select t.max_soldiers + floor(t.max_soldiers * 0.5 * (s.level - 1))::int + floor(public.stl_eff(s, t, 'soldiers'))::int
    from public.settlement_types t where t.id = s.type
$$;
create or replace function public.settlement_guard(s public.settlements) returns numeric
language sql stable security definer set search_path = public as $$
  select (t.guard_mult + 0.15 * (s.level - 1) + s.soldiers * public.soldier_power()) * (1 + public.stl_eff(s, t, 'guard'))
    from public.settlement_types t where t.id = s.type
$$;
-- Gold stash: hunters (camps) fill faster; land taxes are added by the economy tick.
create or replace function public.settlement_stash(s public.settlements) returns bigint
language sql stable security definer set search_path = public as $$
  select case when t.id = 'city' then s.stash else
    least(greatest(s.stash, floor(t.stash_cap * public.settlement_mult(s.level))::bigint),
          s.stash + floor(t.gold_hour * public.settlement_mult(s.level) * (1 + public.stl_eff(s, t, 'gold')) *
           greatest(0, extract(epoch from now() - greatest(s.stash_at, coalesce(s.rest_until, s.stash_at)))) / 3600.0)::bigint) end
    from public.settlement_types t where t.id = s.type
$$;

-- Defence of a whole land: castles add HP, archer towers add damage (burned ones give nothing).
create or replace function public.land_castle_mult(p_region text) returns numeric
language sql stable security definer set search_path = public as $$
  select 1 + coalesce(sum((public.stl_numbers(s) ->> 'castle')::numeric), 0)
    from public.settlements s where s.region = p_region and public.stl_active(s)
$$;
create or replace function public.land_tower_mult(p_region text) returns numeric
language sql stable security definer set search_path = public as $$
  select 1 + coalesce(sum((public.stl_numbers(s) ->> 'tower')::numeric), 0)
    from public.settlements s where s.region = p_region and public.stl_active(s)
$$;

create or replace function public.siege_garrison(p_region text, p_guild_held boolean) returns bigint
language sql stable security definer set search_path = public as $$
  select (greatest(5000, round(coalesce(avg(m.hp), 200) * case when p_guild_held then 40 else 60 end))
          * public.land_castle_mult(p_region))::bigint
    from public.monsters m join public.zones z on z.id = m.zone_id
   where z.region = p_region and m.kind not in ('boss', 'guard')
$$;

-- City policy with defaults filled in. Rates are fractions.
create or replace function public.city_policy(s public.settlements) returns jsonb
language sql immutable as $$
  select '{"toll": 0, "shop_tax": 0.05, "auction_tax": 0.05, "craft_tax": 0.05, "governor_share": 0, "open": true}'::jsonb
         || coalesce(s.policy, '{}'::jsonb)
$$;

-- ---------------------------------------------------------------------------
-- The economy tick of one land
-- ---------------------------------------------------------------------------

create or replace function public.economy_tick(p_region text) returns public.land_economy
language plpgsql security definer set search_path = public as $$
declare e public.land_economy; s public.settlements; rk text; n jsonb; tier int; hours numeric; dt numeric; left_h numeric;
  housing numeric := 0; jobs numeric := 0; food_make numeric := 0; granary numeric := 0; stab_bonus numeric := 0;
  tax_bonus numeric := 0; eff numeric; sf numeric; eaten numeric; target numeric; taxes numeric; per_house numeric;
  burden numeric := 0; raided int; pol jsonb; amt numeric; rid text; cnt int;
begin
  select * into e from public.land_economy where region = p_region for update;
  if e.region is null then
    insert into public.land_economy (region) values (p_region) on conflict do nothing;
    select * into e from public.land_economy where region = p_region for update;
  end if;
  select count(*) into cnt from public.settlements where region = p_region;
  hours := least(72, extract(epoch from now() - e.updated_at) / 3600.0);
  if cnt = 0 or hours < 0.02 then
    if cnt = 0 then update public.land_economy set updated_at = now() where region = p_region returning * into e; end if;
    return e;
  end if;
  select public.level_tier(r.min_level) into tier from public.regions r where r.id = p_region;

  for s in select st.* from public.settlements st where st.region = p_region loop
    n := public.stl_numbers(s);
    housing := housing + (n ->> 'housing')::numeric;
    if public.stl_active(s) then
      jobs := jobs + (n ->> 'workers')::numeric;
      food_make := food_make + (n ->> 'food')::numeric;
      stab_bonus := stab_bonus + (n ->> 'stability')::numeric;
    end if;
    granary := granary + (n ->> 'granary')::numeric;
    tax_bonus := tax_bonus + (n ->> 'tax')::numeric;
    if s.type = 'city' then
      pol := public.city_policy(s);
      burden := burden + ((pol ->> 'shop_tax')::numeric + (pol ->> 'auction_tax')::numeric + (pol ->> 'craft_tax')::numeric) * 100 / 3
                + least(20, (pol ->> 'toll')::numeric / 10);
    end if;
  end loop;
  select count(*) into raided from public.settlements where region = p_region and rest_until > now();
  granary := 500 + food_make * 24 + granary;

  -- Step the land forward an hour at a time.
  left_h := hours; taxes := 0;
  while left_h > 0.0001 loop
    dt := least(1, left_h);
    left_h := left_h - dt;
    eff := case when jobs <= 0 then 1 else least(1, e.population / jobs) end;
    sf := 0.5 + e.stability / 100;
    eaten := e.population * 0.5;
    e.food := least(granary, greatest(0, e.food + (food_make * eff * sf - eaten) * dt));
    if e.food > 0 or food_make * eff * sf >= eaten then
      e.population := least(housing, e.population + greatest(1, housing * 0.05) * dt);
      target := 70;
    else
      e.population := greatest(0, e.population - greatest(1, e.population * 0.10) * dt);
      target := 20;
    end if;
    target := least(100, greatest(0, target + stab_bonus - burden - raided * 10));
    e.stability := case when e.stability < target then least(target, e.stability + 10 * dt)
                        else greatest(target, e.stability - 10 * dt) end;
    taxes := taxes + e.population * 0.6 * (1 + tax_bonus) * sf * dt;

    -- Producers fill their storage with goods of the land's tier.
    for s in select st.* from public.settlements st join public.settlement_types t on t.id = st.type
              where st.region = p_region and t.res_kind is not null and (st.rest_until is null or st.rest_until < now()) loop
      select res_kind into rk from public.settlement_types where id = s.type;
      n := public.stl_numbers(s);
      amt := (n ->> 'res')::numeric * eff * sf * dt;
      rid := rk || '_' || tier;
      update public.settlements set res_stash = res_stash || jsonb_build_object(rid,
          round(least((n ->> 'res_cap')::numeric, coalesce((res_stash ->> rid)::numeric, 0) + amt), 3))
       where id = s.id;
      -- Mines turn up a gem now and then (1 for every 12 ore).
      if rk = 'ore' then
        update public.settlements set res_stash = res_stash || jsonb_build_object('gem_' || tier,
            round(least((n ->> 'res_cap')::numeric / 6, coalesce((res_stash ->> ('gem_' || tier))::numeric, 0) + amt / 12), 3))
         where id = s.id;
      end if;
    end loop;
  end loop;

  -- Land taxes go to the stashes of the buildings people live in, by housing.
  if housing > 0 and taxes > 0 then
    for s in select st.* from public.settlements st join public.settlement_types t on t.id = st.type
              where st.region = p_region and t.housing > 0 loop
      per_house := floor(taxes * (public.stl_numbers(s) ->> 'housing')::numeric / housing);
      if per_house > 0 then
        update public.settlements set stash = public.settlement_stash(settlements) + per_house, stash_at = now() where id = s.id;
      end if;
    end loop;
  end if;
  e.food := round(e.food, 2); e.population := round(e.population, 2); e.stability := round(e.stability, 2);
  update public.land_economy set population = e.population, food = e.food, stability = e.stability, updated_at = now()
   where region = p_region returning * into e;
  return e;
end $$;

-- Every land with buildings (called from settlement_state; cheap when nothing is due).
create or replace function public.economy_tick_all() returns void
language plpgsql security definer set search_path = public as $$
declare r text;
begin
  for r in select distinct region from public.settlements loop
    perform public.economy_tick(r);
  end loop;
end $$;

-- What a land looks like right now, for the client.
create or replace function public.land_economy_json(p_region text) returns jsonb
language sql stable security definer set search_path = public as $$
  with b as (
    select public.stl_numbers(s) n, public.stl_active(s) act from public.settlements s where s.region = p_region
  )
  select jsonb_build_object('region', e.region, 'population', floor(e.population), 'food', floor(e.food),
           'stability', round(e.stability),
           'housing', (select coalesce(sum((n ->> 'housing')::numeric), 0) from b),
           'jobs', (select coalesce(sum((n ->> 'workers')::numeric), 0) from b where act),
           'food_hour', (select coalesce(sum((n ->> 'food')::numeric), 0) from b where act),
           'eats', round(e.population * 0.5, 1),
           'castle', public.land_castle_mult(p_region), 'tower', public.land_tower_mult(p_region))
    from public.land_economy e where e.region = p_region
$$;

-- ---------------------------------------------------------------------------
-- Guild storehouse
-- ---------------------------------------------------------------------------

create or replace function public.guild_res_add(p_guild uuid, p_res text, p_qty bigint) returns void
language sql security definer set search_path = public as $$
  insert into public.guild_resources (guild_id, resource_id, qty) values (p_guild, p_res, greatest(0, p_qty))
  on conflict (guild_id, resource_id) do update set qty = guild_resources.qty + greatest(0, p_qty)
$$;

-- An officer hands goods from the storehouse to a member (or themselves). Goes to the Resource Bag.
create or replace function public.guild_res_give_member(p_res text, p_qty int, p_member uuid default null) returns int
language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('officer'); who uuid := coalesce(p_member, m.character_id);
  have bigint; n int; nm text;
begin
  if not exists (select 1 from public.guild_members where character_id = who and guild_id = m.guild_id) then
    raise exception 'That hero is not in your guild';
  end if;
  if p_qty is null or p_qty < 1 then raise exception 'Pick an amount'; end if;
  select qty into have from public.guild_resources where guild_id = m.guild_id and resource_id = p_res for update;
  if coalesce(have, 0) < p_qty then raise exception 'The storehouse has only %', coalesce(have, 0); end if;
  n := public.res_add(who, p_res, p_qty);
  if n < 1 then raise exception 'Their Resource Bag is full'; end if;
  update public.guild_resources set qty = qty - n where guild_id = m.guild_id and resource_id = p_res;
  select name into nm from public.characters where id = who;
  perform public.guild_note(m.guild_id, format('%s took %s × %s from the storehouse for %s.',
    (select name from public.characters where id = m.character_id), n, (select name from public.resources where id = p_res), nm));
  return n;
end $$;

-- Any member gives goods from their Resource Bag to the storehouse.
create or replace function public.guild_res_donate(p_res text, p_qty int) returns int
language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('member');
begin
  if p_qty is null or p_qty < 1 then raise exception 'Pick an amount'; end if;
  perform public.res_take(m.character_id, p_res, p_qty);
  perform public.guild_res_add(m.guild_id, p_res, p_qty);
  return p_qty;
end $$;

-- ---------------------------------------------------------------------------
-- Building, collecting, upgrading, improving
-- ---------------------------------------------------------------------------

-- A city is a town: give its place a gate and the trades.
create or replace function public.city_make_town(s public.settlements) returns void
language plpgsql security definer set search_path = public as $$
declare z text := s.zone; p text := 'c' || s.id || '_';
begin
  if z is null then return; end if;
  update public.zones set city = true where id = z;
  insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort) values
    (p || 'gate', z, 'City gate', 'gate', null, 'town', 50, 92, 'Where the land''s roads meet the walls.', 1),
    (p || 'apothecary', z, 'Apothecary', 'apothecary', null, 'town', 30, 70, 'Medicine, potions and oils.', 2),
    (p || 'smithy', z, 'Smithy', 'smith', null, 'town', 70, 70, 'Repairs and upgrades.', 3),
    (p || 'auction', z, 'Auction house', 'auction', null, 'market', 50, 55, 'The same auction house as every city: one market for the whole world.', 4),
    (p || 'weapons', z, 'Weaponsmith', 'shop', 'weaponsmith', 'market', 25, 40, 'Plain blades, bows and staves.', 5),
    (p || 'armorer', z, 'Armorer', 'shop', 'armorer', 'market', 75, 40, 'Plain armor of every kind.', 6),
    (p || 'fletcher', z, 'Fletcher', 'shop', 'fletcher', 'market', 40, 30, 'Bows and arrows.', 7),
    (p || 'curios', z, 'Curio shop', 'shop', 'curios', 'market', 60, 30, 'Wands, grimoires, and a buyer for materials.', 8),
    (p || 'workshop', z, 'Workshop', 'craft', 'tilda', 'town', 50, 15, 'Benches and tools for any crafter.', 9)
  on conflict (id) do nothing;
end $$;

create or replace function public.settlement_city_on_insert() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.type = 'city' and new.zone is not null and (tg_op = 'INSERT' or old.zone is distinct from new.zone) then
    perform public.city_make_town(new);
  end if;
  return new;
end $$;
create trigger settlement_city_on_zone after update of zone on public.settlements
  for each row execute function public.settlement_city_on_insert();

-- City spots go when the city goes (zones are deleted by settlement_place_on_delete).
create or replace function public.settlement_city_on_delete() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if old.zone is not null then
    update public.characters set city_spot = null, walk_to = null where city_spot in (select id from public.city_spots where city = old.zone);
    delete from public.city_spots where city = old.zone;
  end if;
  return old;
end $$;
create trigger settlement_city_on_delete before delete on public.settlements
  for each row execute function public.settlement_city_on_delete();

-- Collect: gold to the treasury (a city's to its governor and guild), goods to the storehouse.
create or replace function public.settlement_collect(p_id bigint) returns bigint
language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('member'); c public.characters; s public.settlements; amt bigint;
  share bigint := 0; k text; v numeric; goods int := 0; gov uuid;
begin
  select * into c from public.characters where id = m.character_id;
  select region into k from public.settlements where id = p_id;
  if k is not null then perform public.economy_tick(k); end if;
  select * into s from public.settlements where id = p_id for update;
  if s.id is null or s.guild_id <> m.guild_id then raise exception 'That is not your guild''s'; end if;
  if c.location is distinct from s.zone then raise exception 'Go to % to collect', s.name; end if;
  if c.action is not null then raise exception 'You are busy'; end if;
  amt := public.settlement_stash(s);
  for k, v in select key, value::numeric from jsonb_each_text(s.res_stash) loop
    if floor(v) >= 1 then
      perform public.guild_res_add(s.guild_id, k, floor(v)::bigint);
      goods := goods + floor(v)::int;
    end if;
  end loop;
  if amt < 1 and goods < 1 then raise exception 'Nothing to collect yet'; end if;
  update public.settlements set stash = 0, stash_at = now(),
         res_stash = coalesce((select jsonb_object_agg(key, value::numeric - floor(value::numeric)) from jsonb_each_text(s.res_stash)), '{}'::jsonb)
   where id = s.id;
  if s.type = 'city' and amt > 0 then
    gov := s.governor;
    if gov is not null and exists (select 1 from public.guild_members where character_id = gov and guild_id = s.guild_id) then
      share := floor(amt * least(1, greatest(0, (public.city_policy(s) ->> 'governor_share')::numeric)));
      if share > 0 then
        update public.characters set gold = gold + share where id = gov;
        perform public.write_log(gov, 'loot', format('Your share as governor of %s: %s gold.', s.name, share));
      end if;
    end if;
  end if;
  if amt - share > 0 then update public.guilds set treasury = treasury + (amt - share) where id = s.guild_id; end if;
  perform public.guild_note(s.guild_id, format('%s brought home %s from %s.', c.name,
    concat_ws(' and ', case when amt > 0 then format('%s gold', amt) end, case when goods > 0 then format('%s goods', goods) end), s.name));
  return amt;
end $$;

-- Main level: no maximum.
create or replace function public.settlement_upgrade(p_id bigint) returns int
language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('officer'); c public.characters; s public.settlements; cost bigint;
begin
  select * into c from public.characters where id = m.character_id;
  perform public.economy_tick((select region from public.settlements where id = p_id));
  select * into s from public.settlements where id = p_id for update;
  if s.id is null or s.guild_id <> m.guild_id then raise exception 'That is not your guild''s'; end if;
  if c.location is distinct from s.zone then raise exception 'Go to % to oversee the work', s.name; end if;
  if exists (select 1 from public.battles where settlement_id = s.id and status = 'active') then raise exception 'Raiders are at the gate'; end if;
  cost := public.settlement_upgrade_cost(s);
  if (select treasury from public.guilds where id = s.guild_id for update) < cost then
    raise exception 'The treasury needs % gold for that', cost;
  end if;
  update public.guilds set treasury = treasury - cost where id = s.guild_id;
  update public.settlements set stash = public.settlement_stash(s), stash_at = now(), level = level + 1 where id = s.id;
  perform public.guild_note(s.guild_id, format('%s raised %s to level %s for %s gold.', c.name, s.name, s.level + 1, cost));
  return s.level + 1;
end $$;

create or replace function public.settlement_improve_cost(s public.settlements, p_track text) returns bigint
language sql stable security definer set search_path = public as $$
  select least(4e18, t.cost::numeric * 0.4 * power(1.45, least(public.stl_track(s, p_track), 200)))::bigint
    from public.settlement_types t where t.id = s.type and t.tracks ? p_track
$$;

create or replace function public.settlement_improve(p_id bigint, p_track text) returns int
language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('officer'); c public.characters; s public.settlements;
  t public.settlement_types; cost bigint; lvl int;
begin
  select * into c from public.characters where id = m.character_id;
  perform public.economy_tick((select region from public.settlements where id = p_id));
  select * into s from public.settlements where id = p_id for update;
  if s.id is null or s.guild_id <> m.guild_id then raise exception 'That is not your guild''s'; end if;
  select * into t from public.settlement_types where id = s.type;
  if not (t.tracks ? p_track) then raise exception 'A % cannot be improved that way', lower(t.name); end if;
  if c.location is distinct from s.zone then raise exception 'Go to % to oversee the work', s.name; end if;
  if exists (select 1 from public.battles where settlement_id = s.id and status = 'active') then raise exception 'Raiders are at the gate'; end if;
  cost := public.settlement_improve_cost(s, p_track);
  if (select treasury from public.guilds where id = s.guild_id for update) < cost then
    raise exception 'The treasury needs % gold for that', cost;
  end if;
  lvl := public.stl_track(s, p_track) + 1;
  update public.guilds set treasury = treasury - cost where id = s.guild_id;
  update public.settlements set stash = public.settlement_stash(s), stash_at = now(),
         upgrades = upgrades || jsonb_build_object(p_track, lvl) where id = s.id;
  perform public.guild_note(s.guild_id, format('%s improved %s: %s %s for %s gold.', c.name, s.name,
    t.tracks -> p_track ->> 'name', lvl, cost));
  return lvl;
end $$;

-- City policies: officers of the guild, or the governor.
create or replace function public.city_set_policy(p_id bigint, p_policy jsonb, p_governor uuid default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); m public.guild_members; s public.settlements; p jsonb; k text;
begin
  select * into m from public.guild_members where character_id = c.id;
  select * into s from public.settlements where id = p_id for update;
  if s.id is null or s.type <> 'city' then raise exception 'That is not a city'; end if;
  if m.guild_id is distinct from s.guild_id or (m.rank = 'member' and s.governor is distinct from c.id) then
    raise exception 'Only the city''s guild officers and its governor set its laws';
  end if;
  p := public.city_policy(s);
  for k in select jsonb_object_keys(coalesce(p_policy, '{}'::jsonb)) loop
    if k in ('shop_tax', 'auction_tax', 'craft_tax') then
      p := p || jsonb_build_object(k, round(least(0.25, greatest(0, (p_policy ->> k)::numeric)), 3));
    elsif k = 'governor_share' then
      p := p || jsonb_build_object(k, round(least(1, greatest(0, (p_policy ->> k)::numeric)), 2));
    elsif k = 'toll' then
      p := p || jsonb_build_object(k, least(1000, greatest(0, (p_policy ->> k)::int)));
    elsif k = 'open' then
      p := p || jsonb_build_object(k, (p_policy ->> k)::boolean);
    end if;
  end loop;
  if p_governor is not null then
    if m.rank = 'member' then raise exception 'Only officers appoint a governor'; end if;
    if not exists (select 1 from public.guild_members where character_id = p_governor and guild_id = s.guild_id) then
      raise exception 'The governor must be in your guild';
    end if;
  end if;
  update public.settlements set policy = p, governor = coalesce(p_governor, governor, c.id) where id = s.id;
  perform public.guild_note(s.guild_id, format('%s set the laws of %s: toll %s gold, shop tax %s%%, auction tax %s%%, craft tax %s%%, governor %s%%, %s.',
    c.name, s.name, p ->> 'toll', round((p ->> 'shop_tax')::numeric * 100, 1), round((p ->> 'auction_tax')::numeric * 100, 1),
    round((p ->> 'craft_tax')::numeric * 100, 1), round((p ->> 'governor_share')::numeric * 100), case when (p ->> 'open')::boolean then 'open to all' else 'closed to outsiders' end));
  return p;
end $$;

-- ---------------------------------------------------------------------------
-- City taxes and tolls
-- ---------------------------------------------------------------------------

-- The guild city the hero stands in, if any, and whether they are an outsider.
create or replace function public.city_here(cid uuid) returns public.settlements
language sql stable security definer set search_path = public as $$
  select s.* from public.characters c join public.settlements s on s.zone = c.location and s.type = 'city' where c.id = cid
$$;

-- Before a trade: closed cities turn outsiders away.
create or replace function public.city_gate_check(cid uuid) returns void
language plpgsql security definer set search_path = public as $$
declare s public.settlements := public.city_here(cid);
begin
  if s.id is null then return; end if;
  if not (public.city_policy(s) ->> 'open')::boolean
     and not exists (select 1 from public.guild_members where character_id = cid and guild_id = s.guild_id) then
    raise exception 'The traders of % deal only with its guild', s.name;
  end if;
end $$;

-- After a trade: tax the gold spent (outsiders only). Not enough gold for the tax = the trade is undone.
create or replace function public.city_tax(cid uuid, spent bigint, p_kind text) returns bigint
language plpgsql security definer set search_path = public as $$
declare s public.settlements := public.city_here(cid); rate numeric; tax bigint; g bigint;
begin
  if s.id is null or spent <= 0 then return 0; end if;
  if exists (select 1 from public.guild_members where character_id = cid and guild_id = s.guild_id) then return 0; end if;
  rate := coalesce((public.city_policy(s) ->> p_kind)::numeric, 0);
  tax := ceil(spent * rate)::bigint;
  if tax <= 0 then return 0; end if;
  select gold into g from public.characters where id = cid for update;
  if g < tax then raise exception 'You also owe % gold in city tax (% %%)', tax, round(rate * 100, 1); end if;
  update public.characters set gold = gold - tax where id = cid;
  update public.settlements set stash = stash + tax where id = s.id;
  return tax;
end $$;

-- Wrap the trades: rename each to *_untaxed and put a taxing wrapper in its place.
alter function public.buy_item(text, integer) rename to buy_item_untaxed;
create function public.buy_item(p_item text, p_count integer default 1) returns integer
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); g0 bigint; r int;
begin
  perform public.city_gate_check(c.id);
  g0 := c.gold;
  r := public.buy_item_untaxed(p_item, p_count);
  perform public.city_tax(c.id, g0 - (select gold from public.characters where id = c.id), 'shop_tax');
  return r;
end $$;

alter function public.buy_consumable(text, integer) rename to buy_consumable_untaxed;
create function public.buy_consumable(p_id text, p_qty integer) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); g0 bigint;
begin
  perform public.city_gate_check(c.id);
  g0 := c.gold;
  perform public.buy_consumable_untaxed(p_id, p_qty);
  perform public.city_tax(c.id, g0 - (select gold from public.characters where id = c.id), 'shop_tax');
end $$;

alter function public.auction_buy(bigint) rename to auction_buy_untaxed;
create function public.auction_buy(p_listing bigint) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); g0 bigint;
begin
  perform public.city_gate_check(c.id);
  g0 := c.gold;
  perform public.auction_buy_untaxed(p_listing);
  perform public.city_tax(c.id, g0 - (select gold from public.characters where id = c.id), 'auction_tax');
end $$;

alter function public.craft(text, integer) rename to craft_untaxed;
create function public.craft(p_recipe text, p_times integer default 1) returns integer
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); g0 bigint; r int; n int := greatest(1, coalesce(p_times, 1));
begin
  perform public.city_gate_check(c.id);
  g0 := c.gold;
  r := public.craft_untaxed(p_recipe, p_times);
  -- Craft tax: on the gold spent, and at least 5 gold a piece, so free patterns are taxed too.
  perform public.city_tax(c.id, greatest(g0 - (select gold from public.characters where id = c.id), 5 * n), 'craft_tax');
  return r;
end $$;

-- Tolls: entering a land with a city costs outsiders its toll (what they can pay, never a debt,
-- so a planned route never gets stuck).
alter function public.journey_leg(uuid, text, timestamptz) rename to journey_leg_untolled;
create function public.journey_leg(cid uuid, p_region text, p_at timestamptz) returns timestamptz
language plpgsql security definer set search_path = public as $$
declare ends timestamptz; s public.settlements; toll bigint; g bigint;
begin
  ends := public.journey_leg_untolled(cid, p_region, p_at);
  select * into s from public.settlements where region = p_region and type = 'city' limit 1;
  if s.id is not null and not exists (select 1 from public.guild_members where character_id = cid and guild_id = s.guild_id) then
    toll := (public.city_policy(s) ->> 'toll')::bigint;
    if toll > 0 then
      select gold into g from public.characters where id = cid for update;
      toll := least(toll, g);
      if toll > 0 then
        update public.characters set gold = gold - toll where id = cid;
        update public.settlements set stash = stash + toll where id = s.id;
        perform public.write_log(cid, 'info', format('You pay %s gold toll on the roads of %s.', toll, s.name));
      end if;
    end if;
  end if;
  return ends;
end $$;

-- ---------------------------------------------------------------------------
-- Raids: the land's castles and archer towers make the guards tougher; raiders take goods too
-- ---------------------------------------------------------------------------

create or replace function public.settlement_raid(p_id bigint) returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters; s public.settlements; r public.regions; b public.battles; mine uuid; k numeric;
  hpm numeric; dmg numeric;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if c.auto_monster is not null then raise exception 'Stop auto-combat first'; end if;
  if c.action is not null then raise exception 'You are already busy'; end if;
  select * into s from public.settlements where id = p_id for update;
  if s.id is null then raise exception 'That settlement is gone'; end if;
  select * into r from public.regions where id = s.region;
  select guild_id into mine from public.guild_members where character_id = c.id;
  if mine = s.guild_id then raise exception 'You cannot raid your own guild'; end if;
  if c.location is distinct from s.zone then raise exception 'Go to % to raid it', s.name; end if;
  perform public.settlement_upkeep();
  perform public.economy_tick(s.region);
  select * into s from public.settlements where id = p_id;
  if s.rest_until is not null and s.rest_until > now() then raise exception '% was raided recently. Its guards are on alert', s.name; end if;
  if exists (select 1 from public.battles where settlement_id = s.id and status = 'active') then
    raise exception 'Someone is already raiding %', s.name;
  end if;
  if public.current_hp(c.id) < 1 then raise exception 'You are too wounded. Rest a moment.'; end if;
  k := public.settlement_guard(s);
  hpm := public.land_castle_mult(s.region);
  dmg := public.land_tower_mult(s.region);
  update public.characters set action = 'fight', action_zone = c.location, action_ends_at = null where id = c.id;
  b := public.battle_new(c.id, 'guard_' || s.region, 'manual');
  update public.battles set settlement_id = s.id,
         monster_name = case when s.soldiers = 0 then format('Settlers of %s', s.name)
                             else format('Garrison of %s (%s)', s.name, s.soldiers) end,
         monster_hp = round(monster_hp * k * hpm), monster_max_hp = round(monster_max_hp * k * hpm),
         monster_atk = round(monster_atk * k * dmg, 2)
   where id = b.id returning * into b;
  perform public.guild_note(s.guild_id, format('%s is raiding %s in %s!', c.name, s.name, r.name));
  return public.battle_json(b);
end $$;

create or replace function public.battle_raid_result() returns trigger
language plpgsql security definer set search_path = public as $$
declare s public.settlements; t public.settlement_types; who text; amt bigint; k text; v numeric; got int := 0; n int;
begin
  if new.settlement_id is null or old.status <> 'active' or new.status = 'active' then return new; end if;
  select * into s from public.settlements where id = new.settlement_id for update;
  if s.id is null then return new; end if;
  select * into t from public.settlement_types where id = s.type;
  select name into who from public.characters where id = new.character_id;
  if new.status = 'won' then
    amt := floor(public.settlement_stash(s) * 0.5);
    -- Half the goods in storage too, as far as the raider's Resource Bag holds.
    for k, v in select key, value::numeric from jsonb_each_text(s.res_stash) loop
      if floor(v / 2) >= 1 then
        n := public.res_add(new.character_id, k, floor(v / 2)::int);
        got := got + n;
        s.res_stash := s.res_stash || jsonb_build_object(k, v - n);
      end if;
    end loop;
    update public.settlements set stash = public.settlement_stash(s) - amt, stash_at = now(), res_stash = s.res_stash,
           rest_until = now() + public.settlement_rest(), raids = raids + 1 where id = s.id;
    if amt > 0 then update public.characters set gold = gold + amt where id = new.character_id; end if;
    if t.kind = 'strategic' then
      perform public.write_log(new.character_id, 'loot', format('You burned %s. It gives its land no help for 6 hours.', s.name));
      perform public.guild_note(s.guild_id, format('%s burned %s! It is out for 6 hours.', who, s.name));
    else
      perform public.write_log(new.character_id, 'loot', format('You plundered %s and carried off %s gold%s.', s.name, amt,
        case when got > 0 then format(' and %s goods', got) else '' end));
      perform public.guild_note(s.guild_id, format('%s plundered %s and took %s gold%s.', who, s.name, amt,
        case when got > 0 then format(' and %s goods', got) else '' end));
    end if;
    perform public.system_chat(format('%s plundered %s in %s.', who, s.name, (select name from public.regions where id = s.region)));
  else
    perform public.guild_note(s.guild_id, format('The guards of %s drove off %s.', s.name, who));
  end if;
  return new;
end $$;

-- Sieges: archer towers make the walls strike back harder.
create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;
select pg_temp.patch('public.siege_strike()'::regprocedure,
  $a$taken := greatest(1, round(lvl * 3 * (1 - $a$,
  $b$taken := greatest(1, round(lvl * 3 * public.land_tower_mult(s.region) * (1 - $b$);

-- Tearing down: the stash and stored goods go home; a guild that loses its land keeps nothing.
create or replace function public.settlement_demolish(p_id bigint) returns void
language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('officer'); s public.settlements; who text; k text; v numeric;
begin
  select * into s from public.settlements where id = p_id for update;
  if s.id is null or s.guild_id <> m.guild_id then raise exception 'That is not your guild''s'; end if;
  if exists (select 1 from public.battles where settlement_id = s.id and status = 'active') then raise exception 'Raiders are at the gate'; end if;
  select name into who from public.characters where id = m.character_id;
  update public.guilds set treasury = treasury + public.settlement_stash(s) where id = s.guild_id;
  for k, v in select key, value::numeric from jsonb_each_text(s.res_stash) loop
    if floor(v) >= 1 then perform public.guild_res_add(s.guild_id, k, floor(v)::bigint); end if;
  end loop;
  delete from public.settlements where id = s.id;
  perform public.guild_note(m.guild_id, format('%s tore down %s.', who, s.name));
end $$;

-- ---------------------------------------------------------------------------
-- State for the client
-- ---------------------------------------------------------------------------

create or replace function public.settlement_state() returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare c public.characters := public.my_character(); m public.guild_members;
begin
  perform public.settlement_upkeep();
  perform public.economy_tick_all();
  select * into m from public.guild_members where character_id = c.id;
  return jsonb_build_object(
    'server_time', now(), 'max_per_land', public.settlement_max(), 'level_max', public.settlement_level_max(),
    'upkeep', public.soldier_upkeep(), 'soldier_power', public.soldier_power(), 'rest_secs', extract(epoch from public.settlement_rest())::int,
    'treasury', (select treasury from public.guilds where id = m.guild_id),
    'storehouse', (select coalesce(jsonb_object_agg(resource_id, qty), '{}'::jsonb) from public.guild_resources where guild_id = m.guild_id and qty > 0),
    'types', (select jsonb_agg(to_jsonb(t) order by t.sort) from public.settlement_types t),
    'lands', (select coalesce(jsonb_object_agg(r, public.land_economy_json(r)), '{}'::jsonb)
                from (select distinct region r from public.settlements) x),
    'settlements', (select coalesce(jsonb_agg(jsonb_build_object(
        'id', s.id, 'region', s.region, 'guild_id', s.guild_id, 'guild_name', g.name, 'guild_tag', g.tag, 'color', g.color,
        'type', s.type, 'name', s.name, 'x', s.x, 'y', s.y, 'rest_until', s.rest_until, 'raids', s.raids, 'built_at', s.built_at,
        'stash', public.settlement_stash(s), 'soldiers', s.soldiers, 'upkeep_at', s.upkeep_at,
        'raided_now', exists (select 1 from public.battles b where b.settlement_id = s.id and b.status = 'active'),
        'level', s.level, 'zone', s.zone, 'max_soldiers', public.settlement_soldiers_max(s), 'guard', public.settlement_guard(s),
        'gold_hour', floor(t.gold_hour * public.settlement_mult(s.level) * (1 + public.stl_eff(s, t, 'gold'))),
        'stash_cap', case when t.id = 'city' then null else floor(t.stash_cap * public.settlement_mult(s.level)) end,
        'garrison_pct', (public.stl_numbers(s) ->> 'castle')::numeric, 'upgrade_cost', public.settlement_upgrade_cost(s),
        'numbers', public.stl_numbers(s), 'upgrades', s.upgrades,
        'res_stash', (select coalesce(jsonb_object_agg(key, floor(value::numeric)), '{}'::jsonb) from jsonb_each_text(s.res_stash)),
        'improve_costs', (select coalesce(jsonb_object_agg(k, public.settlement_improve_cost(s, k)), '{}'::jsonb) from jsonb_object_keys(t.tracks) k),
        'policy', case when t.id = 'city' then public.city_policy(s) end,
        'governor', s.governor, 'governor_name', (select name from public.characters where id = s.governor)
      ) order by s.region, s.id), '[]'::jsonb)
      from public.settlements s join public.guilds g on g.id = s.guild_id join public.settlement_types t on t.id = s.type));
end $$;

-- Existing towers become archer towers; existing settlements start their lands' economies.
insert into public.land_economy (region, population)
select distinct region, 10 from public.settlements on conflict do nothing;

revoke execute on function public.stl_track(public.settlements, text), public.stl_eff(public.settlements, public.settlement_types, text),
  public.stl_numbers(public.settlements), public.land_castle_mult(text), public.land_tower_mult(text), public.economy_tick(text),
  public.economy_tick_all(), public.land_economy_json(text), public.guild_res_add(uuid, text, bigint),
  public.city_make_town(public.settlements), public.city_here(uuid), public.city_gate_check(uuid), public.city_tax(uuid, bigint, text),
  public.buy_item_untaxed(text, integer), public.buy_consumable_untaxed(text, integer), public.auction_buy_untaxed(bigint),
  public.craft_untaxed(text, integer), public.journey_leg_untolled(uuid, text, timestamptz), public.journey_leg(uuid, text, timestamptz),
  public.settlement_improve_cost(public.settlements, text), public.stl_active(public.settlements), public.city_policy(public.settlements)
  from public, anon, authenticated;
revoke execute on function public.buy_item(text, integer), public.buy_consumable(text, integer), public.auction_buy(bigint),
  public.craft(text, integer), public.settlement_improve(bigint, text), public.city_set_policy(bigint, jsonb, uuid),
  public.guild_res_give_member(text, integer, uuid), public.guild_res_donate(text, integer) from public, anon;
grant execute on function public.buy_item(text, integer), public.buy_consumable(text, integer), public.auction_buy(bigint),
  public.craft(text, integer), public.settlement_improve(bigint, text), public.city_set_policy(bigint, jsonb, uuid),
  public.guild_res_give_member(text, integer, uuid), public.guild_res_donate(text, integer) to authenticated;

select public.system_chat('Lands now have an economy: people, food, farms, sawmills, gardens and mines that fill the guild storehouse. Castles toughen a land''s garrison, archer towers sharpen it, and a guild can raise a City with its own shops, tolls and taxes.');
