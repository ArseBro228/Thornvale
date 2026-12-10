-- 0083 (v0.12.8): Call for help and Join fight.
-- A hero in a manual fight can call for help. A solo fight then becomes a group fight (the party fight engine
-- takes over, same rules: shared monster, turn timer, 75% gold each). Heroes standing in the same area see
-- the call in "Here now" and can join, up to 4 heroes. Each joiner adds +75% of the monster's base HP, and
-- from 3 heroes the monster strikes twice a turn (same as a party fight).
-- Re-runnable.

alter table public.party_fights add column if not exists open_help boolean not null default false;
alter table public.party_fights add column if not exists zone_id text references public.zones(id);
alter table public.party_fights add column if not exists called_by uuid references public.characters(id) on delete set null;
create index if not exists party_fights_open_help on public.party_fights (zone_id) where open_help and status = 'active';

create or replace function public.help_max() returns int language sql immutable as $$ select 4 $$;

-- Turn my current manual fight into one that others in this area can join.
create or replace function public.call_for_help() returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters; b public.battles; g public.party_fights; m public.monsters;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  select * into b from public.battles where character_id = c.id and status = 'active' for update;
  if b.id is null then raise exception 'You are not in a fight'; end if;
  if b.mode <> 'manual' then raise exception 'Only manual fights can call for help'; end if;
  if b.settlement_id is not null then raise exception 'Nobody comes to help a raid'; end if;
  if b.ambush and c.road_from is not null then raise exception 'No one hears you out on the road. Win this one alone.'; end if;
  select * into m from public.monsters where id = b.monster_id;
  if m.kind not in ('normal', 'aggressive', 'boss') then raise exception 'You cannot call for help here'; end if;

  if b.group_id is not null then
    select * into g from public.party_fights where id = b.group_id for update;
    if g.status <> 'active' then raise exception 'The fight is over'; end if;
    update public.party_fights set open_help = true, zone_id = coalesce(zone_id, c.location),
                                   called_by = coalesce(called_by, c.id),
                                   log = log || public.log_entry(g.turn, 'info', format('%s calls for help!', c.name))
     where id = g.id;
    return public.battle_json((select x from public.battles x where x.id = b.id));
  end if;

  -- A solo fight: hand the monster to the group engine as it stands now.
  insert into public.party_fights (party_id, monster_id, monster_name, monster_level, kind, monster_hp, monster_max_hp,
                                   monster_heavy, m_dmg_type, m_res, strikes, stunned, m_weak_turns, m_weak_pct,
                                   dot_dmg, dot_turns, dot_type, turn, turn_ends_at, log, open_help, zone_id, called_by)
  values (public.party_of(c.id), b.monster_id, b.monster_name, b.monster_level, b.kind, b.monster_hp, b.monster_max_hp,
          b.monster_heavy, b.m_dmg_type, b.m_res, 1, b.stunned, b.m_weak_turns, b.m_weak_pct,
          b.dot_dmg, b.dot_turns, b.dot_type, b.turn,
          now() + make_interval(secs => public.party_turn_secs(2 + coalesce(jsonb_array_length(b.pets), 0))),
          b.log || public.log_entry(b.turn, 'info', format('%s calls for help!', c.name)), true, c.location, c.id)
  returning * into g;
  update public.battles set group_id = g.id, distance = 0, log = g.log where id = b.id;
  return public.battle_json((select x from public.battles x where x.id = b.id));
end $$;

-- Join a fight someone called help for, in the area where I stand.
create or replace function public.join_fight(p_fight bigint) returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters; g public.party_fights; m public.monsters; b public.battles; n int; add int;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  select * into g from public.party_fights where id = p_fight for update;
  if g.id is null or g.status <> 'active' then raise exception 'That fight is over'; end if;
  if not g.open_help then raise exception 'Nobody asked for help there'; end if;
  if g.zone_id is distinct from c.location then raise exception 'That fight is not where you stand'; end if;
  if exists (select 1 from public.battles where group_id = g.id and character_id = c.id) then
    raise exception 'You are already in that fight';
  end if;
  if c.auto_monster is not null then raise exception 'Stop auto-combat first'; end if;
  if c.action is not null then raise exception 'You are busy'; end if;
  if exists (select 1 from public.battles where character_id = c.id and status = 'active') then raise exception 'You are already fighting'; end if;
  if public.current_hp(c.id) < 1 then raise exception 'You are too wounded. Rest a moment.'; end if;
  select * into m from public.monsters where id = g.monster_id;
  if m.kind = 'boss' and exists (select 1 from public.monster_records r where r.character_id = c.id and r.monster_id = m.id
                                   and r.last_win_at > now() - public.boss_cooldown()) then
    raise exception '% is not back yet for you', m.name;
  end if;
  select count(*) into n from public.battles where group_id = g.id and status = 'active';
  if n >= public.help_max() then raise exception 'That fight is full'; end if;

  -- The monster grows with every hero, as in a party fight.
  add := least(2000000000::bigint - g.monster_max_hp, round(m.hp * 0.75))::int;
  g.monster_hp := g.monster_hp + add;
  g.monster_max_hp := g.monster_max_hp + add;
  g.strikes := case when n + 1 >= 3 then 2 else 1 end;
  g.log := g.log || public.log_entry(g.turn, 'info', format('%s answers the call and joins the fight!', c.name));
  update public.party_fights set monster_hp = g.monster_hp, monster_max_hp = g.monster_max_hp, strikes = g.strikes,
                                 log = g.log, open_help = (n + 1 < public.help_max())
   where id = g.id;

  update public.characters set action = 'fight', action_zone = c.location, action_ends_at = null where id = c.id;
  b := public.battle_new(c.id, m.id, 'manual');
  update public.battles set group_id = g.id, distance = 0, monster_hp = g.monster_hp, monster_max_hp = g.monster_max_hp,
                            stunned = g.stunned, m_weak_turns = g.m_weak_turns, m_weak_pct = g.m_weak_pct,
                            dot_dmg = g.dot_dmg, dot_turns = g.dot_turns, dot_type = g.dot_type, turn = g.turn, log = g.log
   where id = b.id;
  -- Everybody now shares like a party: full XP, 75% gold.
  update public.battles set xp_share = 1, gold_share = 0.75, log = g.log where group_id = g.id and status = 'active';
  if g.called_by is not null and g.called_by <> c.id then perform public.write_log(g.called_by, 'info', format('%s joins your fight against %s.', c.name, g.monster_name)); end if;
  return public.battle_json((select x from public.battles x where x.id = b.id));
end $$;

-- Calls for help in the area where I stand (newest first).
create or replace function public.help_calls() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(x order by (x ->> 'id')::bigint desc), '[]'::jsonb) from (
    select jsonb_build_object(
      'id', g.id, 'monster', g.monster_name, 'monster_id', g.monster_id, 'level', g.monster_level, 'kind', g.kind,
      'hp', g.monster_hp, 'max_hp', g.monster_max_hp, 'turn', g.turn,
      'by', (select name from public.characters where id = g.called_by),
      'heroes', (select coalesce(jsonb_agg(b.hero ->> 'name' order by b.id), '[]'::jsonb)
                   from public.battles b where b.group_id = g.id and b.status = 'active'),
      'mine', exists (select 1 from public.battles b where b.group_id = g.id and b.character_id = me.id)) as x
    from public.party_fights g, public.characters me
   where me.id = (public.my_character()).id and g.status = 'active' and g.open_help and g.zone_id = me.location
     and exists (select 1 from public.battles b where b.group_id = g.id and b.status = 'active')
  ) s
$$;

-- nearby() also lists calls for help.
do $$ begin
  if not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  where n.nspname = 'public' and p.proname = 'nearby_v0127') then
    alter function public.nearby() rename to nearby_v0127;
  end if;
end $$;
create or replace function public.nearby() returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare r jsonb;
begin
  r := public.nearby_v0127();
  if r is null then return r; end if;
  return r || jsonb_build_object('help', public.help_calls());
end $$;

-- A finished fight stops asking.
create or replace function public.party_fights_close_help() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.status <> 'active' then new.open_help := false; end if;
  return new;
end $$;
drop trigger if exists party_fights_close_help on public.party_fights;
create trigger party_fights_close_help before update of status on public.party_fights
  for each row execute function public.party_fights_close_help();

revoke all on function public.nearby_v0127() from public, anon, authenticated;
revoke all on function public.help_calls() from public, anon;
revoke all on function public.party_fights_close_help() from public, anon, authenticated;
revoke all on function public.call_for_help() from public, anon;
revoke all on function public.join_fight(bigint) from public, anon;
grant execute on function public.nearby() to authenticated;
grant execute on function public.help_calls() to authenticated;
grant execute on function public.call_for_help() to authenticated;
grant execute on function public.join_fight(bigint) to authenticated;
