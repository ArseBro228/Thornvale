-- v0.5.9: longer journeys, and horses trained at the Stables (Arsen's ask, stage 5 of the overhaul).
-- All numbers are guesses to tune.
--
-- * Every path between places and every long road between lands takes 1.5x as long.
-- * Hobb Tanner trains the horse in your Mount slot along three tracks, stored on that horse
--   (inventory.mount_train, so a trained horse keeps its training when sold or traded):
--     gait      +3% travel speed per level, 10 levels (a horse's total saving is capped at 75%)
--     saddlebags +2 bag slots per level, 5 levels
--     barding   -10% chance of road ambushes per level, 5 levels (used by road ambushes, next stage)
--   Cost per level = 6% of the horse's price x 1.6^(levels already trained on that track).
-- * The Smith no longer upgrades horses; training replaces it.

alter table public.inventory add column mount_train jsonb not null default '{}'::jsonb;

update public.region_roads set seconds = round(seconds * 1.5);
update public.zone_paths set seconds = round(seconds * 1.5);

create or replace function public.mount_tracks() returns jsonb
language sql immutable as $$
  select '{"gait": {"max": 10, "per": 0.03}, "bags": {"max": 5, "per": 2}, "barding": {"max": 5, "per": 0.10}}'::jsonb
$$;

create or replace function public.mount_level(i public.inventory, track text) returns int
language sql immutable as $$ select coalesce((i.mount_train ->> track)::int, 0) $$;

create or replace function public.mount_speed(cid uuid) returns numeric
language sql stable security definer set search_path = public as $$
  select coalesce((select least(0.75, t.mount_speed + 0.03 * public.mount_level(i, 'gait'))
                     from public.inventory i join public.item_templates t on t.id = i.item_id
                    where i.character_id = cid and i.equipped and t.slot = 'mount' limit 1), 0)
$$;

-- Share of road ambushes your horse's barding turns away (0..0.5).
create or replace function public.mount_barding(cid uuid) returns numeric
language sql stable security definer set search_path = public as $$
  select coalesce((select 0.10 * public.mount_level(i, 'barding')
                     from public.inventory i join public.item_templates t on t.id = i.item_id
                    where i.character_id = cid and i.equipped and t.slot = 'mount' limit 1), 0)
$$;

create or replace function public.bag_capacity(cid uuid) returns int
language sql stable security definer set search_path = public as $$
  select 20 + (select s.str from public.char_stats(cid) s) / 5
       + coalesce((select round(t.capacity * i.quality_mult)::int
                     from public.inventory i join public.item_templates t on t.id = i.item_id
                    where i.character_id = cid and i.equipped and t.slot = 'backpack' limit 1), 0)
       + coalesce((select round(t.capacity * i.quality_mult)::int + 2 * public.mount_level(i, 'bags')
                     from public.inventory i join public.item_templates t on t.id = i.item_id
                    where i.character_id = cid and i.equipped and t.slot = 'mount' limit 1), 0)
$$;

create or replace function public.mount_train_cost(i public.inventory, track text) returns int
language sql stable security definer set search_path = public as $$
  select least(2000000000, round(coalesce((select m.price from public.mounts m where m.id = i.item_id), 10000)
                                 * 0.06 * power(1.6, public.mount_level(i, track))))::int
$$;

create or replace function public.train_mount(p_track text) returns int
language plpgsql security definer set search_path = public as $$
declare c public.characters; i public.inventory; t public.item_templates; lvl int; mx int; cost int;
begin
  c := public.city_require('stable', 'hobb');
  if not (public.mount_tracks() ? p_track) then raise exception 'Hobb does not know that kind of training'; end if;
  select i2.* into i from public.inventory i2 join public.item_templates t2 on t2.id = i2.item_id
   where i2.character_id = c.id and i2.equipped and t2.slot = 'mount' for update of i2;
  if i.id is null then raise exception 'Saddle a horse first: Hobb trains the horse in your Mount slot'; end if;
  select * into t from public.item_templates where id = i.item_id;
  lvl := public.mount_level(i, p_track);
  mx := (public.mount_tracks() -> p_track ->> 'max')::int;
  if lvl >= mx then raise exception 'Your % has learned all Hobb can teach there', t.name; end if;
  cost := public.mount_train_cost(i, p_track);
  if c.gold < cost then raise exception 'That training costs % gold. You have %', cost, c.gold; end if;
  update public.characters set gold = gold - cost where id = c.id;
  update public.inventory set mount_train = mount_train || jsonb_build_object(p_track, lvl + 1) where id = i.id;
  perform public.write_log(c.id, 'info', format('Hobb trains your %s: %s %s for %s gold.', t.name,
    case p_track when 'gait' then 'gait' when 'bags' then 'saddlebags' else 'barding' end, lvl + 1, cost));
  return lvl + 1;
end $$;
revoke execute on function public.train_mount(text) from public, anon;
grant execute on function public.train_mount(text) to authenticated;

-- The hero's horse in get_my_state: real speed and bag, plus its training and next costs.
create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

select pg_temp.patch('public.get_my_state()'::regprocedure,
  $a$'mount', (select jsonb_build_object('id', t.id, 'name', t.name, 'speed', t.mount_speed,
                                                     'bag', round(t.capacity * i.quality_mult)::int, 'inventory_id', i.id)$a$,
  $b$'mount', (select jsonb_build_object('id', t.id, 'name', t.name,
                                                     'speed', least(0.75, t.mount_speed + 0.03 * public.mount_level(i, 'gait')),
                                                     'bag', round(t.capacity * i.quality_mult)::int + 2 * public.mount_level(i, 'bags'),
                                                     'inventory_id', i.id, 'train', i.mount_train,
                                                     'barding', 0.10 * public.mount_level(i, 'barding'),
                                                     'costs', jsonb_build_object('gait', public.mount_train_cost(i, 'gait'),
                                                                                 'bags', public.mount_train_cost(i, 'bags'),
                                                                                 'barding', public.mount_train_cost(i, 'barding')))$b$);

select pg_temp.patch('public.upgrade_item_core(bigint)'::regprocedure,
  $a$if t.slot = 'tome' then raise exception 'Tomes cannot be upgraded'; end if;$a$,
  $b$if t.slot = 'tome' then raise exception 'Tomes cannot be upgraded'; end if;
  if t.slot = 'mount' then raise exception 'The smith does not shoe that kind of upgrade. Hobb trains horses at the Stables'; end if;$b$);

revoke execute on function public.mount_speed(uuid), public.mount_barding(uuid) from public, anon, authenticated;
