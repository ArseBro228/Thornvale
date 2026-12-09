-- v0.6.7: faster horses (Arsen's ask). All numbers are guesses to tune.
--
-- Check first: horses DID work before this (travel between places, long roads, route legs and city
-- walks all used mount_speed). But the number was "share of travel time saved", capped at 75%,
-- and the game called it "X% faster", so a 40% horse felt weak. Now a horse's number is a real
-- SPEED bonus: +400% speed = 5x as fast = a journey takes 1/5 of the time.
--
--   Hill Pony        +75% speed   (was 10% time saved)   bag 9  (was 6)
--   Vale Cob        +150%         (was 20%)              bag 15 (was 10)
--   Fen Courser     +250%         (was 30%)              bag 22 (was 15)
--   Thornbred       +400%         (was 40%)              bag 33 (was 22)
--   Gait training   +10% speed per level (was +3%), 10 levels, no 75% cap any more.
--
-- mount_speed(cid) still returns the share of time saved (1 - 1/(1+bonus)), so every travel
-- function keeps working unchanged. get_my_state's mount.speed is now the speed bonus.

alter table public.mounts drop constraint if exists mounts_speed_check;
alter table public.mounts add constraint mounts_speed_check check (speed >= 0 and speed <= 20);

update public.mounts set speed = v.speed, bag = v.bag
  from (values ('hill_pony', 0.75, 9), ('vale_cob', 1.5, 15), ('fen_courser', 2.5, 22), ('thornbred', 4.0, 33))
       as v(id, speed, bag)
 where mounts.id = v.id;

update public.item_templates t set mount_speed = m.speed, capacity = m.bag
  from public.mounts m where t.id = m.id and t.slot = 'mount';

create or replace function public.mount_tracks() returns jsonb
language sql immutable as $$
  select '{"gait": {"max": 10, "per": 0.10}, "bags": {"max": 5, "per": 2}, "barding": {"max": 5, "per": 0.10}}'::jsonb
$$;

-- Speed bonus of the horse in the Mount slot (0 on foot).
create or replace function public.mount_bonus(cid uuid) returns numeric
language sql stable security definer set search_path = public as $$
  select coalesce((select greatest(0, t.mount_speed + 0.10 * public.mount_level(i, 'gait'))
                     from public.inventory i join public.item_templates t on t.id = i.item_id
                    where i.character_id = cid and i.equipped and t.slot = 'mount' limit 1), 0)
$$;

-- Share of travel time saved, used by every travel function: 1 - 1/(1 + bonus).
create or replace function public.mount_speed(cid uuid) returns numeric
language sql stable security definer set search_path = public as $$
  select 1 - 1 / (1 + public.mount_bonus(cid))
$$;

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

select pg_temp.patch('public.get_my_state()'::regprocedure,
  $a$'speed', least(0.75, t.mount_speed + 0.03 * public.mount_level(i, 'gait'))$a$,
  $b$'speed', greatest(0, t.mount_speed + 0.10 * public.mount_level(i, 'gait'))$b$);

revoke execute on function public.mount_speed(uuid), public.mount_bonus(uuid) from public, anon, authenticated;
