-- v0.8.0: long roads between lands (Arsen: 30 to 60 minutes on foot, a few minutes on horseback).
--
-- 1. Every long road between lands now takes 30 to 60 minutes on foot: the shortest road today
--    becomes 30 minutes, the longest 60, and the rest in between in the same order.
-- 2. On long roads a horse counts 5x its speed bonus (walks in a city and paths inside a land keep
--    the plain bonus, so those do not shrink to nothing). On a long road:
--      Hill Pony  +75%  -> +375%  : ~6-13 min      Vale Cob   +150% -> +750%  : ~3.5-7 min
--      Fen Courser +250% -> +1250%: ~2-4.5 min     Thornbred  +400% -> +2000% : ~1.5-3 min
--    Gait training adds +10% per level, so +50% per level on roads. Only a fully trained Thornbred
--    plus the skill tree's travel bonus touches the 1-minute floor on the shortest roads.
-- Journeys already under way keep their old times. All numbers are guesses to tune.

update public.region_roads r
   set seconds = round(1800 + (r.seconds - m.lo) * 1800.0 / greatest(1, m.hi - m.lo))
  from (select min(seconds) lo, max(seconds) hi from public.region_roads) m;

create or replace function public.mount_road_mult() returns numeric language sql immutable as $$ select 5::numeric $$;

-- Share of a long road's time saved by the horse: 1 - 1/(1 + 5 x bonus).
create or replace function public.mount_road_speed(cid uuid) returns numeric
language sql stable security definer set search_path = public as $$
  select 1 - 1 / (1 + public.mount_road_mult() * public.mount_bonus(cid))
$$;
revoke execute on function public.mount_road_speed(uuid) from public, anon, authenticated;

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

select pg_temp.patch('public.journey_leg_untolled(uuid, text, timestamptz)',
  'ms := public.mount_speed(cid);', 'ms := public.mount_road_speed(cid);');
