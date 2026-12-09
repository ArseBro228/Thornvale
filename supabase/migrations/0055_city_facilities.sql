-- v0.7.8: guild cities can grow into full towns.
--
-- A new city starts with a gate, the apothecary, smithy, auction house, four shops and the workshop.
-- Its guild can now add everything else Hearthmoor has:
-- * BUILDINGS (paid from the treasury plus planks and ingots from the storehouse):
--   bounty board, stables, guild hall.
-- * FACTION LEADERS (the three class trainers): HIRE one for a fee from the treasury, or INVITE them
--   for free when the land is doing well (population and stability high enough).
-- Officers and the leader do it while standing in the city. All numbers are guesses to tune.

create table public.city_facilities (
  id        text primary key,
  name      text not null,
  kind      text not null,          -- city_spots.kind
  npc       text,                   -- city_spots.npc
  area      text not null,          -- city_spots.area
  x         numeric not null,
  y         numeric not null,
  blurb     text not null,
  leader    boolean not null default false,  -- a faction leader: hire for gold or invite for free
  cost      bigint not null,                 -- gold from the guild treasury
  res       jsonb not null default '{}',     -- goods from the guild storehouse
  inv_pop   int,                             -- invite: land population needed
  inv_stab  int,                             -- invite: land stability needed
  sort      int not null
);
alter table public.city_facilities enable row level security;
create policy "content is public" on public.city_facilities for select using (true);
grant select on public.city_facilities to anon, authenticated;

insert into public.city_facilities (id, name, kind, npc, area, x, y, blurb, leader, cost, res, inv_pop, inv_stab, sort) values
  ('board', 'Bounty board', 'quests', 'board', 'town', 38, 82, 'Bounties on the worst things in the wilds, paid by the city.',
     false, 3000, '{"plank_1": 20}', null, null, 20),
  ('stable', 'Stables', 'stable', 'hobb', 'town', 82, 86, 'Horses for sale and a yard to train them.',
     false, 8000, '{"plank_1": 60, "ingot_1": 20}', null, null, 21),
  ('guildhall', 'Guild hall', 'guild', 'guildmaster', 'town', 18, 86, 'Found guilds and ask to join them.',
     false, 6000, '{"plank_1": 80, "ingot_1": 30}', null, null, 22),
  ('warden', 'Warden trainer', 'trainer', 'warden', 'class_hall', 25, 50, 'A Warden of the old watch, come to teach.',
     true, 12000, '{}', 120, 60, 30),
  ('arcanist', 'Arcanist trainer', 'trainer', 'arcanist', 'class_hall', 50, 40, 'An Arcanist who took the city''s offer of a tower.',
     true, 12000, '{}', 120, 60, 31),
  ('ranger', 'Ranger trainer', 'trainer', 'ranger', 'class_hall', 75, 50, 'A Ranger who knows the roads of this land.',
     true, 12000, '{}', 120, 60, 32);

-- What a city has and what it could add, for the City screen.
create or replace function public.city_works(p_id bigint) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.settlements; e public.land_economy;
begin
  select * into s from public.settlements where id = p_id and type = 'city';
  if s.id is null or s.zone is null then raise exception 'No such city'; end if;
  e := public.economy_tick(s.region);
  return jsonb_build_object(
    'population', round(e.population), 'stability', round(e.stability),
    'treasury', (select treasury from public.guilds where id = s.guild_id),
    'facilities', coalesce((select jsonb_agg(jsonb_build_object(
        'id', f.id, 'name', f.name, 'kind', f.kind, 'npc', f.npc, 'blurb', f.blurb, 'leader', f.leader,
        'cost', f.cost, 'res', f.res, 'inv_pop', f.inv_pop, 'inv_stab', f.inv_stab,
        'built', exists (select 1 from public.city_spots cs where cs.id = 'c' || s.id || '_' || f.id),
        'invite_ok', f.leader and e.population >= f.inv_pop and e.stability >= f.inv_stab,
        'have', (select coalesce(jsonb_object_agg(r.key, coalesce(g.qty, 0)), '{}') from jsonb_each(f.res) r
                   left join public.guild_resources g on g.guild_id = s.guild_id and g.resource_id = r.key)
      ) order by f.sort) from public.city_facilities f), '[]'));
end $$;
grant execute on function public.city_works(bigint) to authenticated;

-- Build a building, hire a leader (p_invite false) or invite one for free (p_invite true).
create or replace function public.city_add_facility(p_id bigint, p_fac text, p_invite boolean default false) returns text
language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('officer'); c public.characters; s public.settlements;
  f public.city_facilities; e public.land_economy; r record; spot text;
begin
  select * into c from public.characters where id = m.character_id;
  select * into s from public.settlements where id = p_id and type = 'city' for update;
  if s.id is null or s.zone is null then raise exception 'No such city'; end if;
  if s.guild_id <> m.guild_id then raise exception 'That is not your guild''s city'; end if;
  if c.location is distinct from s.zone then raise exception 'Go to % to oversee the work', s.name; end if;
  if exists (select 1 from public.battles where settlement_id = s.id and status = 'active') then raise exception 'Raiders are at the gate'; end if;
  select * into f from public.city_facilities where id = p_fac;
  if f.id is null then raise exception 'Unknown building'; end if;
  spot := 'c' || s.id || '_' || f.id;
  if exists (select 1 from public.city_spots where id = spot) then raise exception '% already has a %', s.name, lower(f.name); end if;
  e := public.economy_tick(s.region);
  if p_invite then
    if not f.leader then raise exception 'Buildings must be built, not invited'; end if;
    if e.population < f.inv_pop or e.stability < f.inv_stab then
      raise exception 'The % will only come when the land has % people and % stability (now % and %)',
        lower(f.name), f.inv_pop, f.inv_stab, round(e.population), round(e.stability);
    end if;
  else
    if (select treasury from public.guilds where id = s.guild_id for update) < f.cost then
      raise exception 'The treasury needs % gold for that', f.cost;
    end if;
    for r in select key, value::bigint as n from jsonb_each_text(f.res) loop
      if coalesce((select qty from public.guild_resources where guild_id = s.guild_id and resource_id = r.key for update), 0) < r.n then
        raise exception 'The storehouse needs % %', r.n, (select name from public.resources where id = r.key);
      end if;
    end loop;
    update public.guilds set treasury = treasury - f.cost where id = s.guild_id;
    for r in select key, value::bigint as n from jsonb_each_text(f.res) loop
      update public.guild_resources set qty = qty - r.n where guild_id = s.guild_id and resource_id = r.key;
    end loop;
  end if;
  insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort)
    values (spot, s.zone, f.name, f.kind, f.npc, f.area, f.x, f.y, f.blurb, f.sort);
  perform public.guild_note(s.guild_id, case
    when p_invite then format('%s invited a %s to %s. They came gladly.', c.name, lower(f.name), s.name)
    when f.leader then format('%s hired a %s for %s for %s gold.', c.name, lower(f.name), s.name, f.cost)
    else format('%s built a %s in %s for %s gold.', c.name, lower(f.name), s.name, f.cost) end);
  return spot;
end $$;
grant execute on function public.city_add_facility(bigint, text, boolean) to authenticated;
