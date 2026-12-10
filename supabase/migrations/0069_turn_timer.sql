-- 0069 (v0.10.5): party fight turn timer depends on how many fight.
-- Participants = heroes in the fight + their companions/summons + the monster.
-- Up to 6 -> 15 s; 20 or more -> 120 s; straight line in between (7.5 s per extra participant).
-- Re-runnable.

create or replace function public.party_participants(p_group bigint) returns int
language sql stable security definer set search_path = public as $$
  select 1 + coalesce(sum(1 + coalesce(jsonb_array_length(b.pets), 0)), 0)::int
    from public.battles b where b.group_id = p_group
$$;

create or replace function public.party_turn_secs(n int) returns int
language sql immutable as $$
  select case when n <= 6 then 15 when n >= 20 then 120 else round(15 + (n - 6) * 7.5)::int end
$$;

-- Whenever a fight's code starts a new turn (turn_ends_at moves), use the size-based length instead.
create or replace function public.party_fights_turn_len() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.status = 'active' and new.turn_ends_at is distinct from old.turn_ends_at then
    new.turn_ends_at := now() + make_interval(secs => public.party_turn_secs(public.party_participants(new.id)));
  end if;
  return new;
end $$;
drop trigger if exists party_fights_turn_len on public.party_fights;
create trigger party_fights_turn_len before update on public.party_fights
  for each row execute function public.party_fights_turn_len();

-- The first turn is set before the heroes' battles exist: fix it once each battle joins.
create or replace function public.battles_group_turn_len() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  update public.party_fights
     set turn_ends_at = now() + make_interval(secs => public.party_turn_secs(public.party_participants(id)))
   where id = new.group_id and status = 'active' and turn = 1;
  return null;
end $$;
drop trigger if exists battles_group_turn_len on public.battles;
create trigger battles_group_turn_len after insert or update of group_id on public.battles
  for each row when (new.group_id is not null) execute function public.battles_group_turn_len();

revoke all on function public.party_participants(bigint) from public, anon, authenticated;
revoke all on function public.party_fights_turn_len() from public, anon, authenticated;
revoke all on function public.battles_group_turn_len() from public, anon, authenticated;
