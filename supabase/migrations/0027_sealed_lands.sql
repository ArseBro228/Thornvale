-- v0.4.3: lands are sealed regions. A local path (zone_paths) may only join two places of the same land;
-- the only way between lands is a long road on the world map (journey()). 0025 already removed the old
-- cross-land paths; this guard keeps future content from adding one back by accident.

create or replace function public.zone_path_same_land() returns trigger
language plpgsql set search_path = public as $$
declare ra text; rb text;
begin
  select region into ra from public.zones where id = new.a;
  select region into rb from public.zones where id = new.b;
  if ra is distinct from rb then
    raise exception 'Path % - % crosses from % to %. Lands are joined only by region_roads (the world map)', new.a, new.b, ra, rb;
  end if;
  return new;
end $$;

create trigger zone_path_same_land before insert or update on public.zone_paths
  for each row execute function public.zone_path_same_land();

-- Moving a place into another land must not leave a path crossing the border either.
create or replace function public.zone_region_keeps_paths() returns trigger
language plpgsql set search_path = public as $$
begin
  if new.region is distinct from old.region and exists (
    select 1 from public.zone_paths p join public.zones o on o.id = case when p.a = new.id then p.b else p.a end
     where (p.a = new.id or p.b = new.id) and o.region is distinct from new.region) then
    raise exception 'Place % still has paths into its old land. Remove them first', new.id;
  end if;
  return new;
end $$;

create trigger zone_region_keeps_paths before update of region on public.zones
  for each row execute function public.zone_region_keeps_paths();

revoke execute on function public.zone_path_same_land(), public.zone_region_keeps_paths() from public, anon, authenticated;

-- Sanity check: fails the migration if any crossing path is still there.
do $$
begin
  if exists (select 1 from public.zone_paths p join public.zones a on a.id = p.a join public.zones b on b.id = p.b
              where a.region is distinct from b.region) then
    raise exception 'A path still crosses between lands';
  end if;
end $$;
