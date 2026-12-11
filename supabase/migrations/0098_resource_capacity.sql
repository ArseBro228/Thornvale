-- v0.14.6: the Resource Bag's size depends on your backpack and your hero (Arsen's ask).
-- Numbers are guesses to tune. Safe to run again.
--
-- * Every backpack and every mount gets a second capacity number next to its bag slots:
--   resource capacity (item_templates.res_capacity). Backpacks: 200 per bag slot (800 for a Rope
--   Satchel, 6,000 for a Thornhide Trekker's Pack). Mounts: 100 per bag slot (900 to 3,300), plus
--   200 per Saddlebags training level. Quality scales it like the bag slots.
-- * Resource Bag size = 3,000 + 30 per Strength + 10 per Vitality + worn backpack + ridden mount
--   (it was a flat 10,000). Strength and Vitality count gear and the soft cap, as on the Hero tab.
-- * Nothing is taken away: a hero who holds more than the new size keeps it all, and simply cannot
--   add more until there is room.
-- * Admin cheat items stay uncapped; the sum is clamped at 1,000,000,000 so it cannot overflow.

alter table public.item_templates add column if not exists res_capacity int not null default 0;
do $$
begin
  if not exists (select 1 from public.migration_flags where id = 'v0146_res_capacity') then
    update public.item_templates set res_capacity = capacity * 200 where slot = 'backpack' and capacity > 0;
    update public.item_templates set res_capacity = capacity * 100 where slot = 'mount' and capacity > 0;
    insert into public.migration_flags (id) values ('v0146_res_capacity');
  end if;
end $$;

-- Backpacks added later get the number on their own.
create or replace function public.item_res_capacity_default() returns trigger
language plpgsql as $$
begin
  if new.res_capacity = 0 and new.capacity > 0 and new.slot in ('backpack', 'mount') then
    new.res_capacity := least(2000000000::bigint, new.capacity::bigint * case new.slot when 'backpack' then 200 else 100 end)::int;
  end if;
  return new;
end $$;
drop trigger if exists item_res_capacity_default on public.item_templates;
create trigger item_res_capacity_default before insert on public.item_templates
  for each row execute function public.item_res_capacity_default();

-- Where the Resource Bag's size comes from.
create or replace function public.res_cap_parts(cid uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare s_str numeric; s_vit numeric; pack numeric; mount numeric; total numeric;
begin
  select cs.str, cs.vit into s_str, s_vit from public.char_stats(cid) cs;
  select coalesce(sum(round(t.res_capacity::numeric * i.quality_mult)), 0) into pack
    from public.inventory i join public.item_templates t on t.id = i.item_id
   where i.character_id = cid and i.equipped and t.slot = 'backpack';
  select coalesce(sum(round(t.res_capacity::numeric * i.quality_mult) + 200 * public.mount_level(i, 'bags')), 0) into mount
    from public.inventory i join public.item_templates t on t.id = i.item_id
   where i.character_id = cid and i.equipped and t.slot = 'mount';
  s_str := 30 * greatest(0, coalesce(s_str, 0));
  s_vit := 10 * greatest(0, coalesce(s_vit, 0));
  total := least(1000000000, 3000 + s_str + s_vit + pack + mount);
  return jsonb_build_object('base', 3000, 'str', least(1000000000, s_str), 'vit', least(1000000000, s_vit),
                            'pack', least(1000000000, pack), 'mount', least(1000000000, mount), 'total', total);
end $$;
create or replace function public.res_cap(cid uuid) returns int
language sql stable security definer set search_path = public as $$
  select (public.res_cap_parts(cid) ->> 'total')::numeric::int
$$;

-- Everything that checked the flat 10,000 now asks for the hero's own size.
do $$
declare r record; src text;
begin
  for r in select * from (values
      ('public.res_add_v0129(uuid, text, integer)', 'cid'),
      ('public.gather_finish(uuid)', 'cid'),
      ('public.gather(integer)', 'c.id'),
      ('public.get_my_state_v087()', 'c.id'),
      ('public.junk_bid(bigint, integer, integer)', 'c.id'),
      ('public.dismantle_core(uuid, bigint, boolean)', 'cid')) v(fn, arg) loop
    src := pg_get_functiondef(r.fn::regprocedure);
    if position('public.res_cap()' in src) > 0 then
      execute replace(src, 'public.res_cap()', format('public.res_cap(%s)', r.arg));
    elsif position('public.res_cap(' || r.arg || ')' in src) = 0 then
      raise exception '% no longer checks res_cap: patch it by hand', r.fn;
    end if;
  end loop;
  if exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
              where n.nspname = 'public' and p.prosrc like '%res_cap()%') then
    raise exception 'A function still uses the flat res_cap()';
  end if;
end $$;

-- State: the breakdown for the Resource Bag panel.
do $$ begin
  if to_regproc('public.get_my_state_v0145') is null then
    alter function public.get_my_state() rename to get_my_state_v0145;
  end if;
end $$;
create or replace function public.get_my_state() returns json
language plpgsql stable security definer set search_path = public as $$
declare s jsonb; cid uuid;
begin
  s := public.get_my_state_v0145()::jsonb;
  if s is null then return null; end if;
  cid := (s -> 'character' ->> 'id')::uuid;
  return (s || jsonb_build_object('res_cap_parts', public.res_cap_parts(cid)))::json;
end $$;

revoke all on function public.res_cap_parts(uuid) from public, anon, authenticated;
revoke all on function public.res_cap(uuid) from public, anon, authenticated;
revoke all on function public.get_my_state_v0145() from public, anon, authenticated;
grant execute on function public.get_my_state() to anon, authenticated;
