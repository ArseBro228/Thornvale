-- v0.4.6: settlements, strategic points and garrisons (part 3 of guilds and land conquest).
--
-- A guild that holds a land can build in it, from its treasury: camps, mines and villages fill a stash
-- of gold over time, and a watchtower (a strategic point) makes the land's garrison tougher in the next
-- siege. Each shows on the World map as a small marker with its own icon in the guild's colour.
--
-- Plunder (Arsen, 2026-12-08: "Raid any time, guards fight"; raids are open to every player, guild or not,
-- at any time, no war needed): any hero who is not in the owning guild, standing in the land, can raid a
-- settlement. That starts a normal fight against its guards.
-- Win, and you carry off half its stash (a watchtower is burned instead), and the settlement rests for
-- 6 hours, safe from raids and, for a watchtower, giving no bonus.
--
-- Garrisons (Arsen: guilds deploy and pay for the garrison of everything they build): each settlement has
-- a number of hired soldiers, up to its type's limit. Each soldier makes its guards tougher and costs
-- upkeep every day, taken from the treasury. If the treasury can't pay, soldiers leave. With no soldiers
-- only a few settlers stand guard.
--
-- Members put gold into the guild treasury (guild_donate). Any member standing in the land can bring a
-- settlement's stash home to the treasury. Officers build and tear down.
--
-- If another guild takes the land, the settlements are theirs now. If the land goes back to its old
-- ruler (the guild disbanded), the settlements are burned.
--
-- Numbers are guesses awaiting Arsen (see settlement_types).

-- ---------------------------------------------------------------------------
-- Schema
-- ---------------------------------------------------------------------------

alter table public.guilds add column treasury bigint not null default 0 check (treasury >= 0);

create table public.settlement_types (
  id          text primary key,
  name        text not null,
  icon        text not null,
  kind        text not null check (kind in ('settlement', 'strategic')),
  blurb       text not null,
  cost        int  not null,
  gold_hour   int  not null default 0,    -- stash it fills per hour
  stash_cap   int  not null default 0,
  guard_mult  numeric not null default 1, -- guards' HP and attack x this with no soldiers
  max_soldiers int not null default 3,
  garrison_pct numeric not null default 0, -- extra garrison HP in a siege of the land
  max_per_land int not null default 4,
  sort        int  not null default 0
);

insert into public.settlement_types (id, name, icon, kind, blurb, cost, gold_hour, stash_cap, guard_mult, max_soldiers, garrison_pct, max_per_land, sort) values
('camp', 'Camp', '⛺', 'settlement',
 'Tents, a fire pit and a lookout. Cheap to raise, and the hunters bring in a little coin.', 1500, 20, 480, 0.5, 2, 0, 4, 1),
('mine', 'Mine', '⛏', 'settlement',
 'Pick and lamp in the hillside. Steady ore money, and a prize for raiders.', 4000, 50, 1200, 0.6, 4, 0, 2, 2),
('village', 'Village', '🏠', 'settlement',
 'Settlers back on the land: fields, a well, a tithe. The richest holding.', 8000, 90, 2160, 0.6, 6, 0, 1, 3),
('watchtower', 'Watchtower', '🏹', 'strategic',
 'A strategic point. Makes the land''s garrison 15% tougher when it is besieged, unless raiders have burned it.', 3000, 0, 0, 0.6, 4, 0.15, 2, 4),
('castle', 'Castle', '🏰', 'strategic',
 'A strategic point with stone walls. Makes the land''s garrison 35% tougher when it is besieged, and holds the biggest garrison.', 15000, 0, 0, 0.8, 10, 0.35, 1, 5);

create table public.settlements (
  id          bigint generated always as identity primary key,
  region      text not null references public.regions(id),
  guild_id    uuid not null references public.guilds(id) on delete cascade,
  type        text not null references public.settlement_types(id),
  name        text not null,
  x           numeric not null,         -- world map position, in map steps like regions.x
  y           numeric not null,
  stash       bigint not null default 0,
  stash_at    timestamptz not null default now(),
  rest_until  timestamptz,              -- raided: no raids, no tower bonus, no stash until then
  soldiers    int not null default 0 check (soldiers >= 0),
  upkeep_at   timestamptz not null default now(),  -- upkeep is paid up to here
  raids       int not null default 0,
  built_by    uuid references public.characters(id) on delete set null,
  built_at    timestamptz not null default now()
);
create index settlements_region on public.settlements (region);

-- Guards: one monster per land, fought when raiding (scaled by the settlement type).
alter table public.monsters drop constraint monsters_kind_check;
alter table public.monsters add constraint monsters_kind_check check (kind in ('normal', 'aggressive', 'boss', 'guard'));
insert into public.monsters (id, zone_id, name, level, hp, atk, kind, heavy_every, flavor, dmg_type)
select 'guard_' || r.id, r.entry, 'Settlement guards', s.lvl, round(s.hp * 2)::int, round(s.atk * 1.1)::int, 'guard', 4,
       'Hired swords and stubborn settlers. They know the ground better than you.', 'physical'
  from public.regions r
  join (select z.region, max(m.level) lvl, avg(m.hp) hp, avg(m.atk) atk
          from public.monsters m join public.zones z on z.id = m.zone_id where m.kind in ('normal', 'aggressive') group by z.region) s
    on s.region = r.id
 where r.contestable;

alter table public.battles add column settlement_id bigint references public.settlements(id) on delete set null;

alter table public.settlement_types enable row level security;
alter table public.settlements      enable row level security;
create policy "content is public"     on public.settlement_types for select using (true);
create policy "settlements are public" on public.settlements     for select to authenticated using (true);
grant select on public.settlement_types to anon, authenticated;
grant select on public.settlements to authenticated;

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------

create or replace function public.settlement_rest() returns interval language sql immutable as $$ select interval '6 hours' $$;
create or replace function public.settlement_max()  returns int      language sql immutable as $$ select 5 $$;
create or replace function public.soldier_upkeep()  returns int      language sql immutable as $$ select 60 $$;   -- gold per soldier per day
create or replace function public.soldier_power()   returns numeric  language sql immutable as $$ select 0.25 $$; -- guard x per soldier

-- Takes each guild's overdue garrison upkeep from its treasury, a day at a time. Soldiers it can't pay leave.
create or replace function public.settlement_upkeep() returns void
language plpgsql security definer set search_path = public as $$
declare s record; days int; owe bigint; have bigint; keep int;
begin
  for s in select * from public.settlements where upkeep_at + interval '1 day' <= now() for update skip locked loop
    days := floor(extract(epoch from now() - s.upkeep_at) / 86400)::int;
    if s.soldiers = 0 then
      update public.settlements set upkeep_at = upkeep_at + make_interval(days => days) where id = s.id;
      continue;
    end if;
    owe := s.soldiers::bigint * public.soldier_upkeep() * days;
    select treasury into have from public.guilds where id = s.guild_id for update;
    if have >= owe then
      update public.guilds set treasury = treasury - owe where id = s.guild_id;
      update public.settlements set upkeep_at = upkeep_at + make_interval(days => days) where id = s.id;
    else
      keep := floor(have / (public.soldier_upkeep()::numeric * days))::int;
      update public.guilds set treasury = treasury - keep::bigint * public.soldier_upkeep() * days where id = s.guild_id;
      update public.settlements set soldiers = keep, upkeep_at = upkeep_at + make_interval(days => days) where id = s.id;
      perform public.guild_note(s.guild_id, format('The treasury could not pay the garrison of %s. %s soldier%s left.',
        s.name, s.soldiers - keep, case when s.soldiers - keep = 1 then '' else 's' end));
    end if;
  end loop;
end $$;

-- Stash right now, counting gold gathered since stash_at (nothing while resting).
create or replace function public.settlement_stash(s public.settlements) returns bigint
language sql stable security definer set search_path = public as $$
  select least(t.stash_cap::bigint, s.stash + floor(t.gold_hour *
           greatest(0, extract(epoch from now() - greatest(s.stash_at, coalesce(s.rest_until, s.stash_at)))) / 3600.0)::bigint)
    from public.settlement_types t where t.id = s.type
$$;

-- A free spot inside the land for a new marker: around the land's centre, away from the others.
create or replace function public.settlement_spot(p_region text) returns numeric[]
language plpgsql volatile security definer set search_path = public as $$
declare r public.regions; best numeric[]; bestd numeric := -1; a numeric; rad numeric; px numeric; py numeric; d numeric; i int;
begin
  select * into r from public.regions where id = p_region;
  for i in 1..24 loop
    a := random() * 2 * pi();
    rad := 0.42 + random() * 0.33;
    px := round((r.x + cos(a) * rad)::numeric, 3);
    py := round((r.y + sin(a) * rad * 0.8)::numeric, 3);
    select coalesce(min(sqrt(power(s.x - px, 2) + power(s.y - py, 2))), 9) into d from public.settlements s where s.region = p_region;
    -- keep clear of the land's own node and name label (below it)
    if py > r.y + 0.15 and abs(px - r.x) < 0.55 then d := d * 0.3; end if;
    if d > bestd then bestd := d; best := array[px, py]; end if;
  end loop;
  return best;
end $$;

-- Watchtowers make the garrison tougher (redefines 0029's version).
create or replace function public.siege_garrison(p_region text, p_guild_held boolean) returns bigint
language sql stable security definer set search_path = public as $$
  select (greatest(5000, round(coalesce(avg(m.hp), 200) * case when p_guild_held then 40 else 60 end))
          * (1 + coalesce((select sum(t.garrison_pct) from public.settlements s join public.settlement_types t on t.id = s.type
                            where s.region = p_region and (s.rest_until is null or s.rest_until < now())), 0)))::bigint
    from public.monsters m join public.zones z on z.id = m.zone_id
   where z.region = p_region and m.kind not in ('boss', 'guard')
$$;

-- Lands changing hands take their settlements along; lands going back to a ruler burn them.
create or replace function public.land_set_owner(p_region text, p_guild uuid) returns void
language plpgsql security definer set search_path = public as $$
declare g public.guilds;
begin
  if p_guild is null then
    delete from public.settlements where region = p_region;
    update public.regions set owner_kind = coalesce(ruler_kind, 'none'), owner_name = ruler_name, owner_ref = ruler_ref,
      owner_note = ruler_note, owner_color = coalesce(ruler_color, '#8a8174'), owner_since = now()
     where id = p_region;
  else
    select * into g from public.guilds where id = p_guild;
    update public.settlements set stash = public.settlement_stash(settlements), stash_at = now(), guild_id = g.id
     where region = p_region;
    update public.regions set owner_kind = 'guild', owner_name = g.name, owner_ref = g.id::text,
      owner_note = format('Taken by %s [%s] in a siege.', g.name, g.tag), owner_color = g.color, owner_since = now()
     where id = p_region;
  end if;
end $$;

-- ---------------------------------------------------------------------------
-- Treasury and building
-- ---------------------------------------------------------------------------

create or replace function public.guild_donate(p_amount int) returns bigint
language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('member'); c public.characters; t bigint;
begin
  select * into c from public.characters where id = m.character_id for update;
  if p_amount is null or p_amount < 1 then raise exception 'Give at least 1 gold'; end if;
  if c.gold < p_amount then raise exception 'You only have % gold', c.gold; end if;
  update public.characters set gold = gold - p_amount where id = c.id;
  update public.guilds set treasury = treasury + p_amount where id = m.guild_id returning treasury into t;
  perform public.guild_note(m.guild_id, format('%s gave %s gold to the treasury.', c.name, p_amount));
  return t;
end $$;

create or replace function public.settlement_build(p_type text, p_name text default null) returns bigint
language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('officer'); c public.characters; g public.guilds; t public.settlement_types;
  r public.regions; here text; spot numeric[]; sid bigint; nm text := btrim(coalesce(p_name, ''));
begin
  select * into c from public.characters where id = m.character_id;
  select * into g from public.guilds where id = m.guild_id for update;
  select * into t from public.settlement_types where id = p_type;
  if t.id is null then raise exception 'Unknown building'; end if;
  select z.region into here from public.zones z where z.id = c.location;
  select * into r from public.regions where id = here;
  if r.owner_kind <> 'guild' or r.owner_ref <> g.id::text then raise exception 'Your guild must hold this land to build in it'; end if;
  if exists (select 1 from public.sieges where region = r.id and status = 'pending' and starts_at <= now()) then
    raise exception 'Not while the land is under assault';
  end if;
  if (select count(*) from public.settlements where region = r.id) >= public.settlement_max() then
    raise exception 'A land holds at most % settlements', public.settlement_max();
  end if;
  if (select count(*) from public.settlements where region = r.id and type = t.id) >= t.max_per_land then
    raise exception 'A land holds at most % × %', t.max_per_land, t.name;
  end if;
  if g.treasury < t.cost then raise exception 'The treasury needs % gold for a % (it has %)', t.cost, lower(t.name), g.treasury; end if;
  if nm = '' then nm := t.name || ' of ' || regexp_replace(r.name, '^The ', ''); end if;
  if nm !~ '^[A-Za-z][A-Za-z '' -]{2,31}$' then raise exception 'Name must be 3-32 letters (spaces, - and '' allowed)'; end if;
  spot := public.settlement_spot(r.id);
  update public.guilds set treasury = treasury - t.cost where id = g.id;
  insert into public.settlements (region, guild_id, type, name, x, y, built_by)
  values (r.id, g.id, t.id, nm, spot[1], spot[2], c.id) returning id into sid;
  perform public.guild_note(g.id, format('%s built %s (%s) in %s for %s gold from the treasury.', c.name, nm, lower(t.name), r.name, t.cost));
  perform public.system_chat(format('%s [%s] raised a %s in %s.', g.name, g.tag, lower(t.name), r.name));
  return sid;
end $$;

create or replace function public.settlement_demolish(p_id bigint) returns void
language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('officer'); s public.settlements; who text;
begin
  select * into s from public.settlements where id = p_id for update;
  if s.id is null or s.guild_id <> m.guild_id then raise exception 'That is not your guild''s'; end if;
  if exists (select 1 from public.battles where settlement_id = s.id and status = 'active') then raise exception 'Raiders are at the gate'; end if;
  select name into who from public.characters where id = m.character_id;
  -- whatever was in the stash goes home
  update public.guilds set treasury = treasury + public.settlement_stash(s) where id = s.guild_id;
  delete from public.settlements where id = s.id;
  perform public.guild_note(m.guild_id, format('%s tore down %s.', who, s.name));
end $$;

-- Bring a settlement's stash to the treasury (any member, standing in the land).
create or replace function public.settlement_collect(p_id bigint) returns bigint
language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('member'); c public.characters; s public.settlements; here text; amt bigint;
begin
  select * into c from public.characters where id = m.character_id;
  select * into s from public.settlements where id = p_id for update;
  if s.id is null or s.guild_id <> m.guild_id then raise exception 'That is not your guild''s'; end if;
  select z.region into here from public.zones z where z.id = c.location;
  if here is distinct from s.region then raise exception 'Go to that land to collect'; end if;
  amt := public.settlement_stash(s);
  if amt < 1 then raise exception 'Nothing to collect yet'; end if;
  update public.settlements set stash = 0, stash_at = now() where id = s.id;
  update public.guilds set treasury = treasury + amt where id = s.guild_id;
  perform public.guild_note(s.guild_id, format('%s brought %s gold home from %s.', c.name, amt, s.name));
  return amt;
end $$;

-- Hire or dismiss soldiers (officers, from anywhere). Hiring pays the first day of upkeep at once.
create or replace function public.settlement_garrison(p_id bigint, p_soldiers int) returns int
language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('officer'); s public.settlements; t public.settlement_types; who text;
  extra int; cost bigint;
begin
  perform public.settlement_upkeep();
  select * into s from public.settlements where id = p_id for update;
  if s.id is null or s.guild_id <> m.guild_id then raise exception 'That is not your guild''s'; end if;
  select * into t from public.settlement_types where id = s.type;
  if p_soldiers is null or p_soldiers < 0 or p_soldiers > t.max_soldiers then
    raise exception 'A % holds 0 to % soldiers', lower(t.name), t.max_soldiers;
  end if;
  if exists (select 1 from public.battles where settlement_id = s.id and status = 'active') then raise exception 'Raiders are at the gate'; end if;
  extra := p_soldiers - s.soldiers;
  select name into who from public.characters where id = m.character_id;
  if extra > 0 then
    cost := extra::bigint * public.soldier_upkeep();
    if (select treasury from public.guilds where id = s.guild_id) < cost then
      raise exception 'Hiring % soldier% costs % gold from the treasury', extra, case when extra = 1 then '' else 's' end, cost;
    end if;
    update public.guilds set treasury = treasury - cost where id = s.guild_id;
  end if;
  update public.settlements set soldiers = p_soldiers where id = s.id;
  if extra <> 0 then
    perform public.guild_note(s.guild_id, format('%s set the garrison of %s to %s soldier%s.', who, s.name, p_soldiers,
      case when p_soldiers = 1 then '' else 's' end));
  end if;
  return p_soldiers;
end $$;

-- ---------------------------------------------------------------------------
-- Raids
-- ---------------------------------------------------------------------------

create or replace function public.settlement_raid(p_id bigint) returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters; s public.settlements; t public.settlement_types; r public.regions; here text; b public.battles;
  mine uuid;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if c.auto_monster is not null then raise exception 'Stop auto-combat first'; end if;
  if c.action is not null then raise exception 'You are already busy'; end if;
  select * into s from public.settlements where id = p_id for update;
  if s.id is null then raise exception 'That settlement is gone'; end if;
  select * into t from public.settlement_types where id = s.type;
  select * into r from public.regions where id = s.region;
  select guild_id into mine from public.guild_members where character_id = c.id;
  if mine = s.guild_id then raise exception 'You cannot raid your own guild'; end if;
  select z.region into here from public.zones z where z.id = c.location;
  if here is distinct from s.region then raise exception 'Go to % to raid it', r.name; end if;
  if c.level < r.min_level then raise exception 'You need level %', r.min_level; end if;
  perform public.settlement_upkeep();
  select * into s from public.settlements where id = p_id;
  if s.rest_until is not null and s.rest_until > now() then raise exception '% was raided recently. Its guards are on alert', s.name; end if;
  if exists (select 1 from public.battles where settlement_id = s.id and status = 'active') then
    raise exception 'Someone is already raiding %', s.name;
  end if;
  if public.current_hp(c.id) < 1 then raise exception 'You are too wounded. Rest a moment.'; end if;
  update public.characters set action = 'fight', action_zone = c.location, action_ends_at = null where id = c.id;
  b := public.battle_new(c.id, 'guard_' || s.region, 'manual');
  update public.battles set settlement_id = s.id,
         monster_name = case when s.soldiers = 0 then format('Settlers of %s', s.name)
                             else format('Garrison of %s (%s)', s.name, s.soldiers) end,
         monster_hp = round(monster_hp * (t.guard_mult + s.soldiers * public.soldier_power())),
         monster_max_hp = round(monster_max_hp * (t.guard_mult + s.soldiers * public.soldier_power())),
         monster_atk = round(monster_atk * (t.guard_mult + s.soldiers * public.soldier_power()), 2)
   where id = b.id returning * into b;
  if (select guild_id from public.settlements where id = s.id) is not null then
    perform public.guild_note(s.guild_id, format('%s is raiding %s in %s!', c.name, s.name, r.name));
  end if;
  return public.battle_json(b);
end $$;

create or replace function public.battle_raid_result() returns trigger
language plpgsql security definer set search_path = public as $$
declare s public.settlements; t public.settlement_types; who text; amt bigint;
begin
  if new.settlement_id is null or old.status <> 'active' or new.status = 'active' then return new; end if;
  select * into s from public.settlements where id = new.settlement_id for update;
  if s.id is null then return new; end if;
  select * into t from public.settlement_types where id = s.type;
  select name into who from public.characters where id = new.character_id;
  if new.status = 'won' then
    amt := floor(public.settlement_stash(s) * 0.5);
    update public.settlements set stash = public.settlement_stash(s) - amt, stash_at = now(),
           rest_until = now() + public.settlement_rest(), raids = raids + 1 where id = s.id;
    if amt > 0 then update public.characters set gold = gold + amt where id = new.character_id; end if;
    if t.kind = 'strategic' then
      perform public.write_log(new.character_id, 'loot', format('You burned %s. It gives its land no help for 6 hours.', s.name));
      perform public.guild_note(s.guild_id, format('%s burned %s! It is out for 6 hours.', who, s.name));
    else
      perform public.write_log(new.character_id, 'loot', format('You plundered %s and carried off %s gold.', s.name, amt));
      perform public.guild_note(s.guild_id, format('%s plundered %s and took %s gold.', who, s.name, amt));
    end if;
    perform public.system_chat(format('%s plundered %s in %s.', who, s.name, (select name from public.regions where id = s.region)));
  else
    perform public.guild_note(s.guild_id, format('The guards of %s drove off %s.', s.name, who));
  end if;
  return new;
end $$;
create trigger battle_raid_result after update of status on public.battles
  for each row execute function public.battle_raid_result();

-- ---------------------------------------------------------------------------
-- Reading
-- ---------------------------------------------------------------------------

create or replace function public.settlement_state() returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare c public.characters := public.my_character(); m public.guild_members;
begin
  perform public.settlement_upkeep();
  select * into m from public.guild_members where character_id = c.id;
  return jsonb_build_object(
    'server_time', now(), 'max_per_land', public.settlement_max(),
    'upkeep', public.soldier_upkeep(), 'soldier_power', public.soldier_power(), 'rest_secs', extract(epoch from public.settlement_rest())::int,
    'treasury', (select treasury from public.guilds where id = m.guild_id),
    'types', (select jsonb_agg(to_jsonb(t) order by t.sort) from public.settlement_types t),
    'settlements', (select coalesce(jsonb_agg(jsonb_build_object(
        'id', s.id, 'region', s.region, 'guild_id', s.guild_id, 'guild_name', g.name, 'guild_tag', g.tag, 'color', g.color,
        'type', s.type, 'name', s.name, 'x', s.x, 'y', s.y, 'rest_until', s.rest_until, 'raids', s.raids, 'built_at', s.built_at,
        'stash', public.settlement_stash(s), 'soldiers', s.soldiers, 'upkeep_at', s.upkeep_at,
        'raided_now', exists (select 1 from public.battles b where b.settlement_id = s.id and b.status = 'active')
      ) order by s.region, s.id), '[]'::jsonb)
      from public.settlements s join public.guilds g on g.id = s.guild_id));
end $$;

-- ---------------------------------------------------------------------------
-- Permissions
-- ---------------------------------------------------------------------------

revoke execute on function public.settlement_stash(public.settlements), public.settlement_spot(text), public.settlement_upkeep(),
  public.battle_raid_result()
  from public, anon, authenticated;
revoke execute on function public.guild_donate(int), public.settlement_build(text, text), public.settlement_demolish(bigint),
  public.settlement_collect(bigint), public.settlement_raid(bigint), public.settlement_state(),
  public.settlement_garrison(bigint, int)
  from public, anon;
grant execute on function public.guild_donate(int), public.settlement_build(text, text), public.settlement_demolish(bigint),
  public.settlement_collect(bigint), public.settlement_raid(bigint), public.settlement_state(),
  public.settlement_garrison(bigint, int)
  to authenticated;

do $$ begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table public.settlements;
  end if;
end $$;

select public.system_chat('Guilds that hold a land can now build camps, mines, villages, watchtowers and castles in it, and hire garrisons to guard them. Anyone else can try to plunder them.');
